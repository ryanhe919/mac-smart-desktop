// 扩展 RustPluginHost 提供 SQLite plugins 表与历史状态文件回退持久化、目录定位与摘要排序广播能力。
import Foundation
import SmartDesktopCore

/// 为 RustPluginHost 扩展插件状态持久化、哈希读取、路径解析与摘要广播辅助方法。
extension RustPluginHost {
    /// 向事件总线广播最新插件摘要列表与本机 Rust 工具链状态。
    func broadcastStateChanged() {
        let payload = PluginStateChangedPayload(plugins: sortedSummaries(), rustToolchain: toolchainStatus)
        signalBus.publish(.pluginStateChanged(payload))
    }

    /// 返回按创建时间与插件标识稳定排序的插件摘要数组。
    func sortedSummaries() -> [RustPluginSummary] {
        summariesById.values.sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt < rhs.createdAt
            }
            return lhs.id < rhs.id
        }
    }

    /// 返回目标插件目录地址。
    func pluginDirectoryURL(for id: String) -> URL {
        pluginsDirectoryURL.appendingPathComponent(id, isDirectory: true)
    }

    /// 返回目标插件原生编译产物可执行文件地址。
    func binaryFileURL(for id: String) -> URL {
        pluginDirectoryURL(for: id)
            .appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
            .appendingPathComponent(id, isDirectory: false)
    }

    /// 返回目标插件 WASM 字节码编译产物文件地址。
    func wasmFileURL(for id: String) -> URL {
        RustPluginCompiler.wasmArtifactURL(
            in: pluginDirectoryURL(for: id)
                .appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true),
            pluginId: id
        )
    }

    /// 依据磁盘产物与清单偏好解析指定插件当前生效的执行引擎（WASM 沙箱或原生进程）。
    func resolvedExecutionEngine(for id: String, manifest: RustPluginManifest) -> PluginExecutionEngine {
        if fileSystem.fileExists(atPath: wasmFileURL(for: id).path) {
            return .wasm
        }
        if manifest.executionEngine == .wasm {
            return .wasm
        }
        return .native
    }

    /// 校验目标插件对应执行引擎所需的编译产物是否已完备落盘。
    func hasCompiledArtifact(for id: String, manifest: RustPluginManifest) -> Bool {
        if resolvedExecutionEngine(for: id, manifest: manifest) == .wasm {
            return fileSystem.fileExists(atPath: wasmFileURL(for: id).path)
        }
        return FileManager.default.isExecutableFile(atPath: binaryFileURL(for: id).path)
    }

    /// 构造绑定 FIFO 事件流、只读目录白名单与代际号校验回调的 WASM 沙箱运行器实例。
    func makeWasmRunner(
        id: String,
        generation: UInt64,
        startedAtMs: Int64,
        manifest: RustPluginManifest,
        intervalMs: Int,
        eventContinuation: AsyncStream<PluginRunnerEvent>.Continuation
    ) -> WasmPluginRunner {
        let sandboxConfig = WasmSandboxConfiguration(
            readFilesystemPaths: manifest.permissions.readFilesystemPaths
        )
        return WasmPluginRunner(
            pluginId: id,
            generation: generation,
            startedAtMs: startedAtMs,
            wasmURL: wasmFileURL(for: id),
            allowedTopics: Set(manifest.topics),
            intervalMs: intervalMs,
            sandboxConfiguration: sandboxConfig,
            homeDirectoryPath: homeDirectoryPath,
            clock: clock,
            onSignal: { frame in
                eventContinuation.yield(.signal(frame))
            },
            onFrame: { inbound in
                eventContinuation.yield(.frame(inbound))
            },
            onDropWarning: { message in
                eventContinuation.yield(.dropWarning(message))
            },
            onExit: { exitedGen, exitCode, errorText, wasIntentional in
                eventContinuation.yield(
                    .exit(
                        generation: exitedGen,
                        exitCode: exitCode,
                        stderr: errorText,
                        wasIntentional: wasIntentional
                    )
                )
                eventContinuation.finish()
            }
        )
    }

    /// 读取指定插件目录的 manifest.json（解码失败回退内存缓存）与 src/main.rs 源码包。
    public func readPluginSourceBundle(id: String) async -> RustPluginSourceBundle? {
        guard PluginSignalTopicValidator.isValidPluginId(id) else {
            return nil
        }
        let dir = pluginDirectoryURL(for: id)
        let manifestURL = dir.appendingPathComponent(CollectorsConstants.pluginManifestFileName)
        let decodedManifest = (try? Data(contentsOf: manifestURL))
            .flatMap { try? JSONDecoder().decode(RustPluginManifest.self, from: $0) }
        guard let manifest = decodedManifest ?? manifestsById[id] else {
            return nil
        }
        let sourceURL = dir
            .appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.pluginMainSourceFileName, isDirectory: false)
        guard let rawSource = try? String(contentsOf: sourceURL, encoding: .utf8),
              !rawSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return RustPluginSourceBundle(manifest: manifest, rustSource: rawSource)
    }

    /// 读取插件目录中的 source.sha256 哈希文本并校验其合法性。
    func readRecordedSourceHash(in dir: URL) -> String? {
        let hashURL = dir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName)
        guard let raw = try? String(contentsOf: hashURL, encoding: .utf8) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return PluginSignalTopicValidator.isValidSHA256Hex(trimmed) ? trimmed : nil
    }

    /// 优先从 SQLite plugins 表加载插件持久化状态，未注入仓储时回退读取 plugin-state.json。
    func loadPersistedState(pluginId: String, in dir: URL, fallbackNowMs: Int64) -> PersistedPluginState {
        if let repository = pluginRepository, let record = try? repository.fetch(id: pluginId) {
            configJSONById[pluginId] = record.configJSON
            if let overrideMs = record.intervalOverride {
                intervalOverrideById[pluginId] = overrideMs
            }
            if let snapshotId = record.activeSnapshotId {
                activeSnapshotIdById[pluginId] = snapshotId
            }
            return PersistedPluginState(
                approvalState: record.approvalState,
                enabled: record.enabled,
                createdAt: record.createdAt,
                updatedAt: record.updatedAt
            )
        }
        return readLegacyStateFile(in: dir) ?? PersistedPluginState(
            approvalState: .pending,
            enabled: false,
            createdAt: fallbackNowMs,
            updatedAt: fallbackNowMs
        )
    }

    /// 将当前插件摘要状态持久化至 SQLite plugins 表，未注入仓储时回退写回 plugin-state.json。
    func persistSummaryState(_ summary: RustPluginSummary) throws {
        if let repository = pluginRepository {
            let record = PluginPersistedRecord(
                id: summary.id,
                approvalState: summary.approvalState,
                enabled: summary.enabled,
                configJSON: configJSONById[summary.id] ?? CoreConstants.pluginDefaultConfigJSON,
                intervalOverride: intervalOverrideById[summary.id],
                approvedSHA256: summary.approvalState == .approved ? summary.sourceHash : nil,
                activeSnapshotId: activeSnapshotIdById[summary.id],
                lastError: summary.lastError,
                lastSignalAt: summary.lastSignalAt,
                createdAt: summary.createdAt,
                updatedAt: summary.updatedAt
            )
            try repository.upsert(record)
            return
        }
        let state = PersistedPluginState(
            approvalState: summary.approvalState,
            enabled: summary.enabled,
            createdAt: summary.createdAt,
            updatedAt: summary.updatedAt
        )
        let data = try JSONEncoder().encode(state)
        let stateURL = pluginDirectoryURL(for: summary.id)
            .appendingPathComponent(CollectorsConstants.pluginStateFileName)
        try data.write(to: stateURL, options: .atomic)
    }

    /// 读取历史磁盘目录中的 plugin-state.json 文件。
    private func readLegacyStateFile(in dir: URL) -> PersistedPluginState? {
        let stateURL = dir.appendingPathComponent(CollectorsConstants.pluginStateFileName)
        guard let data = try? Data(contentsOf: stateURL) else {
            return nil
        }
        return try? JSONDecoder().decode(PersistedPluginState.self, from: data)
    }

    /// 构造未批准态（待审核或编译失败）插件摘要对象。
    func makeUnapprovedSummary(
        manifest: RustPluginManifest,
        status: PluginRuntimeStatus,
        sourceHash: String,
        sourcePreview: String?,
        lastError: String?,
        createdAt: Int64,
        updatedAt: Int64
    ) -> RustPluginSummary {
        var summary = RustPluginSummary(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            source: manifest.source,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            approvalState: .pending,
            enabled: false,
            status: status,
            sourceHash: sourceHash,
            sourcePreview: sourcePreview,
            lastError: lastError,
            lastSignalAt: nil,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
        enrichSummary(&summary, manifest: manifest)
        return summary
    }
}

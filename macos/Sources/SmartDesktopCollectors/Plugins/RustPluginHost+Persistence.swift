// 扩展 RustPluginHost 提供 SQLite plugins 表状态持久化、防篡改哈希核验、目录定位与摘要广播能力。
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

    /// 计算目标插件当前磁盘编译产物与清单组合的完整性 SHA-256 摘要。
    func computeCurrentArtifactHash(for pluginId: String, manifest: RustPluginManifest) -> String? {
        let engine = resolvedExecutionEngine(for: pluginId, manifest: manifest)
        return try? RustPluginCompiler.computeArtifactHash(
            pluginDir: pluginDirectoryURL(for: pluginId),
            pluginId: pluginId,
            executionEngine: engine
        )
    }

    /// 计算并记录已批准插件的源码哈希与编译产物哈希以供启动前与重启后防篡改校验。
    func recordApprovedIntegrityHashes(
        pluginId: String,
        manifest: RustPluginManifest,
        sourceHash: String
    ) throws {
        let engine = resolvedExecutionEngine(for: pluginId, manifest: manifest)
        let artifactHash: String
        do {
            artifactHash = try RustPluginCompiler.computeArtifactHash(
                pluginDir: pluginDirectoryURL(for: pluginId),
                pluginId: pluginId,
                executionEngine: engine
            )
        } catch {
            throw SmartDesktopError.pluginCompileFailed("插件 '\(pluginId)' 无法校验编译产物完整性：\(error.localizedDescription)")
        }
        approvedSourceHashById[pluginId] = sourceHash
        approvedArtifactHashById[pluginId] = artifactHash
    }

    /// 清除指定插件在宿主内存中缓存的已批准源码与编译产物完整性摘要。
    func clearApprovedIntegrityHashes(id: String) {
        approvedSourceHashById.removeValue(forKey: id)
        approvedArtifactHashById.removeValue(forKey: id)
    }

    /// 核对持久化已批准记录的源码与产物 SHA-256，校验通过才保留批准态否则降级为待批准。
    func resolveVerifiedPersistedState(
        pluginId: String,
        manifest: RustPluginManifest,
        savedRecord: PluginPersistedRecord,
        currentHash: String,
        nowMs: Int64
    ) -> (record: PluginPersistedRecord, wasDowngraded: Bool) {
        guard savedRecord.approvalState == .approved else {
            clearApprovedIntegrityHashes(id: pluginId)
            return (savedRecord, false)
        }
        let decodedHashes = decodeApprovedIntegrityToken(savedRecord.approvedSHA256)
        let currentArtifactHash = computeCurrentArtifactHash(for: pluginId, manifest: manifest)
        if let approvedSource = decodedHashes.sourceHash,
           let approvedArtifact = decodedHashes.artifactHash,
           let currentArtifactHash,
           approvedSource == currentHash,
           approvedArtifact == currentArtifactHash {
            approvedSourceHashById[pluginId] = approvedSource
            approvedArtifactHashById[pluginId] = approvedArtifact
            return (savedRecord, false)
        }
        clearApprovedIntegrityHashes(id: pluginId)
        var downgraded = savedRecord
        downgraded.approvalState = .pending
        downgraded.enabled = false
        downgraded.approvedSHA256 = nil
        downgraded.lastError = nil
        downgraded.updatedAt = nowMs
        return (downgraded, true)
    }

    /// 核验已批准插件的当前源码哈希、编译产物及清单摘要是否与宿主记录的批准基线完全一致。
    func verifyApprovedIntegrityMatches(
        pluginId: String,
        manifest: RustPluginManifest,
        computedSourceHash: String
    ) -> Bool {
        guard let expectedSource = approvedSourceHashById[pluginId],
              expectedSource == computedSourceHash,
              let expectedArtifact = approvedArtifactHashById[pluginId],
              let currentArtifact = computeCurrentArtifactHash(for: pluginId, manifest: manifest) else {
            return false
        }
        return currentArtifact == expectedArtifact
    }

    /// 将检测到篡改的插件强制降级为待批准状态、清空批准摘要并持久化广播。
    func demoteTamperedPlugin(pluginId: String, summary: inout RustPluginSummary) {
        summary.approvalState = .pending
        summary.enabled = false
        summary.status = .pendingApproval
        summary.updatedAt = clock.nowTimestampMs()
        clearApprovedIntegrityHashes(id: pluginId)
        summariesById[pluginId] = summary
        try? persistSummaryState(summary)
        broadcastStateChanged()
    }

    /// 将已批准插件的源码摘要与产物摘要编码为单列 SQLite approved_sha256 持久化令牌。
    func encodeApprovedIntegrityToken(for summary: RustPluginSummary) -> String? {
        guard summary.approvalState == .approved,
              PluginSignalTopicValidator.isValidSHA256Hex(summary.sourceHash),
              let artifactHash = approvedArtifactHashById[summary.id],
              PluginSignalTopicValidator.isValidSHA256Hex(artifactHash) else {
            return nil
        }
        return "\(summary.sourceHash)\(CollectorsConstants.pluginApprovedHashSeparator)\(artifactHash)"
    }

    /// 解码 SQLite approved_sha256 字段中的源码哈希与可选产物哈希。
    func decodeApprovedIntegrityToken(_ raw: String?) -> (sourceHash: String?, artifactHash: String?) {
        guard let raw else {
            return (nil, nil)
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(
            separator: Character(CollectorsConstants.pluginApprovedHashSeparator),
            omittingEmptySubsequences: false
        )
        if parts.count == 2 {
            let source = String(parts[0])
            let artifact = String(parts[1])
            if PluginSignalTopicValidator.isValidSHA256Hex(source),
               PluginSignalTopicValidator.isValidSHA256Hex(artifact) {
                return (source, artifact)
            }
            return (nil, nil)
        }
        if parts.count == 1, PluginSignalTopicValidator.isValidSHA256Hex(trimmed) {
            return (trimmed, nil)
        }
        return (nil, nil)
    }

    /// 从 SQLite plugins 表加载插件持久化状态、配置、采样间隔覆盖与运行诊断字段，未记录时返回待批准默认记录。
    func loadPersistedState(pluginId: String, fallbackNowMs: Int64) -> PluginPersistedRecord {
        if let record = try? pluginRepository.fetch(id: pluginId) {
            configJSONById[pluginId] = record.configJSON
            if let overrideMs = record.intervalOverride {
                intervalOverrideById[pluginId] = overrideMs
            }
            return record
        }
        return PluginPersistedRecord(
            id: pluginId,
            approvalState: .pending,
            enabled: false,
            createdAt: fallbackNowMs,
            updatedAt: fallbackNowMs
        )
    }

    /// 将当前插件摘要状态与可选活动快照标识持久化至 SQLite plugins 表。
    func persistSummaryState(_ summary: RustPluginSummary, activeSnapshotId: String? = nil) throws {
        let resolvedSnapshotId = activeSnapshotId ?? (try? pluginRepository.fetch(id: summary.id))?.activeSnapshotId
        let record = PluginPersistedRecord(
            id: summary.id,
            approvalState: summary.approvalState,
            enabled: summary.enabled,
            configJSON: configJSONById[summary.id] ?? CoreConstants.pluginDefaultConfigJSON,
            intervalOverride: intervalOverrideById[summary.id],
            approvedSHA256: encodeApprovedIntegrityToken(for: summary),
            activeSnapshotId: resolvedSnapshotId,
            lastError: summary.lastError,
            lastSignalAt: summary.lastSignalAt,
            createdAt: summary.createdAt,
            updatedAt: summary.updatedAt
        )
        try pluginRepository.upsert(record)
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

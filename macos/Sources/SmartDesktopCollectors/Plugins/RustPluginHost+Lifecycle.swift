// 扩展 RustPluginHost 实现本地目录加载编译、源码防篡改校验、子进程启停与指数退避熔断。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 RustPluginHost 扩展本地扫描编译、进程运行监督、崩溃熔断与持久化状态读写辅助逻辑。
extension RustPluginHost {
    /// 加载单个插件目录的清单、哈希与本地状态，源码变更或二进制缺失时按需重编并强制重置授权。
    func loadOrCompilePluginDirectory(_ dir: URL, pluginId: String) async -> Bool {
        let manifestURL = dir.appendingPathComponent(CollectorsConstants.pluginManifestFileName)
        guard let manifestData = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(RustPluginManifest.self, from: manifestData),
              manifest.id == pluginId else {
            return false
        }
        let nowMs = clock.nowTimestampMs()
        let savedState = readPersistedState(in: dir) ?? PersistedPluginState(
            approvalState: .pending,
            enabled: false,
            createdAt: nowMs,
            updatedAt: nowMs
        )
        let recordedHash = readRecordedSourceHash(in: dir)
        let currentHash = try? RustPluginCompiler.computeSourceHash(pluginDir: dir, buildKind: manifest.buildKind)
        let binaryExists = FileManager.default.isExecutableFile(atPath: binaryFileURL(for: pluginId).path)
        let hashMatched = recordedHash != nil && currentHash != nil && recordedHash == currentHash
        if !hashMatched || !binaryExists {
            await handleModifiedOrUnbuiltLocalPlugin(
                manifest: manifest,
                savedState: savedState,
                dir: dir,
                currentHash: currentHash
            )
            return true
        }
        return await registerVerifiedLocalPlugin(
            manifest: manifest,
            savedState: savedState,
            dir: dir,
            currentHash: currentHash ?? ""
        )
    }

    /// 注册已通过源码哈希与二进制校验的本地插件并在已批准且启用时按需拉起。
    private func registerVerifiedLocalPlugin(
        manifest: RustPluginManifest,
        savedState: PersistedPluginState,
        dir: URL,
        currentHash: String
    ) async -> Bool {
        let preview = RustPluginCompiler.readSourcePreview(pluginDir: dir)
        manifestsById[manifest.id] = manifest
        let shouldRun = savedState.approvalState == .approved && savedState.enabled && !isPaused
        let resolvedStatus: PluginRuntimeStatus = savedState.approvalState == .approved
            ? (shouldRun ? .running : .stopped)
            : .pendingApproval
        summariesById[manifest.id] = RustPluginSummary(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            source: manifest.source,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            approvalState: savedState.approvalState,
            enabled: savedState.enabled,
            status: resolvedStatus,
            sourceHash: currentHash,
            sourcePreview: preview,
            lastError: nil,
            lastSignalAt: summariesById[manifest.id]?.lastSignalAt,
            createdAt: savedState.createdAt,
            updatedAt: savedState.updatedAt
        )
        if shouldRun, runnersById[manifest.id] == nil {
            try? await startPluginProcess(id: manifest.id)
        }
        return true
    }

    /// 处理源码被篡改或尚未编译的本地插件：停止旧进程、按需编译并强制重置为待批准状态。
    private func handleModifiedOrUnbuiltLocalPlugin(
        manifest: RustPluginManifest,
        savedState: PersistedPluginState,
        dir: URL,
        currentHash: String?
    ) async {
        await stopPluginProcess(id: manifest.id)
        let nowMs = clock.nowTimestampMs()
        manifestsById[manifest.id] = manifest
        let resetState = PersistedPluginState(
            approvalState: .pending,
            enabled: false,
            createdAt: savedState.createdAt,
            updatedAt: nowMs
        )
        try? writePersistedState(resetState, to: dir)
        let preview = RustPluginCompiler.readSourcePreview(pluginDir: dir)
        do {
            let output = try await compiler.compile(RustPluginCompileRequest(manifest: manifest, rustSource: nil))
            summariesById[manifest.id] = makeUnapprovedSummary(
                manifest: manifest,
                status: .pendingApproval,
                sourceHash: output.sourceHash,
                sourcePreview: output.sourcePreview ?? preview,
                lastError: nil,
                createdAt: savedState.createdAt,
                updatedAt: nowMs
            )
        } catch {
            let message = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            let fallbackHash = currentHash ?? String(repeating: "0", count: CoreConstants.pluginSHA256HexLength)
            summariesById[manifest.id] = makeUnapprovedSummary(
                manifest: manifest,
                status: .compileError,
                sourceHash: fallbackHash,
                sourcePreview: preview,
                lastError: String(message.prefix(CoreConstants.pluginMaxLastErrorLength)),
                createdAt: savedState.createdAt,
                updatedAt: nowMs
            )
        }
    }

    /// 构造未批准态（待审核或编译失败）插件摘要对象。
    private func makeUnapprovedSummary(
        manifest: RustPluginManifest,
        status: PluginRuntimeStatus,
        sourceHash: String,
        sourcePreview: String?,
        lastError: String?,
        createdAt: Int64,
        updatedAt: Int64
    ) -> RustPluginSummary {
        RustPluginSummary(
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
    }

    /// 清理磁盘目录已被外部手工删除的残留内存插件与进程。
    func pruneRemovedDirectories(keeping discoveredIds: Set<String>) async {
        let staleIds = summariesById.keys.filter { !discoveredIds.contains($0) }
        for staleId in staleIds {
            await stopPluginProcess(id: staleId)
            manifestsById.removeValue(forKey: staleId)
            summariesById.removeValue(forKey: staleId)
            restartCountsById.removeValue(forKey: staleId)
        }
    }

    /// 启动前强校验 source.sha256 防篡改与可执行二进制存在性。
    func verifySourceIntegrityAndBinary(
        pluginId: String,
        manifest: RustPluginManifest,
        summary: inout RustPluginSummary
    ) throws {
        let dir = pluginDirectoryURL(for: pluginId)
        let recorded = readRecordedSourceHash(in: dir)
        let computed = try? RustPluginCompiler.computeSourceHash(pluginDir: dir, buildKind: manifest.buildKind)
        guard let recorded, let computed, recorded == computed else {
            summary.approvalState = .pending
            summary.enabled = false
            summary.status = .pendingApproval
            summary.updatedAt = clock.nowTimestampMs()
            summariesById[pluginId] = summary
            try? persistSummaryState(summary)
            broadcastStateChanged()
            throw SmartDesktopError.pluginAuditFailed("插件 '\(pluginId)' 源码已被修改，请重新扫描编译并审核后再批准")
        }
        let binaryURL = binaryFileURL(for: pluginId)
        guard FileManager.default.isExecutableFile(atPath: binaryURL.path) else {
            throw SmartDesktopError.pluginCompileFailed("插件 '\(pluginId)' 缺少可执行产物，请先重新编译")
        }
    }

    /// 创建并启动目标插件的子进程运行器并更新运行状态为 running。
    func startPluginProcess(id: String) async throws {
        guard let manifest = manifestsById[id], var summary = summariesById[id] else {
            throw SmartDesktopError.pluginNotFound("未找到插件 '\(id)'")
        }
        try verifySourceIntegrityAndBinary(pluginId: id, manifest: manifest, summary: &summary)
        await stopPluginProcess(id: id)
        let runner = RustPluginProcessRunner(
            pluginId: id,
            binaryURL: binaryFileURL(for: id),
            workingDirectory: pluginDirectoryURL(for: id),
            allowedTopics: Set(manifest.topics),
            intervalMs: manifest.intervalMs,
            homeDirectoryPath: homeDirectoryPath,
            onSignal: { [weak self] frame in
                Task { await self?.handlePluginSignal(frame, pluginId: id) }
            },
            onExit: { [weak self] exitCode, stderrText, wasIntentional in
                Task {
                    await self?.handlePluginExit(
                        id: id,
                        exitCode: exitCode,
                        stderr: stderrText,
                        wasIntentional: wasIntentional
                    )
                }
            }
        )
        do {
            try runner.start()
            runnersById[id] = runner
            summariesById[id]?.status = .running
            summariesById[id]?.lastError = nil
            summariesById[id]?.updatedAt = clock.nowTimestampMs()
        } catch {
            summariesById[id]?.status = .runtimeError
            summariesById[id]?.lastError = String(error.localizedDescription.prefix(CoreConstants.pluginMaxLastErrorLength))
            summariesById[id]?.updatedAt = clock.nowTimestampMs()
            throw SmartDesktopError.actionFailed("启动插件 '\(id)' 失败：\(error.localizedDescription)")
        }
    }

    /// 取消待执行重启任务并优雅停止指定插件子进程。
    func stopPluginProcess(id: String) async {
        restartTasksById[id]?.cancel()
        restartTasksById.removeValue(forKey: id)
        guard let runner = runnersById.removeValue(forKey: id) else {
            return
        }
        await runner.stopGracefully()
    }

    /// 处理经单一信任边界校验的插件 NDJSON 信号帧并经 SignalBus 广播。
    private func handlePluginSignal(_ frame: PluginSignalData, pluginId: String) {
        summariesById[pluginId]?.lastSignalAt = frame.ts
        restartCountsById[pluginId] = 0
        signalBus.publish(.pluginSignalUpdated(frame))
    }

    /// 处理插件子进程异常退出，按指数退避最多重启三次后熔断至 runtime_error。
    private func handlePluginExit(id: String, exitCode: Int32, stderr: String?, wasIntentional: Bool) {
        runnersById.removeValue(forKey: id)
        guard !wasIntentional, !isPaused, var summary = summariesById[id], summary.enabled else {
            return
        }
        let message = stderr ?? "插件进程意外退出（exit=\(exitCode)）"
        let attempt = (restartCountsById[id] ?? 0) + 1
        restartCountsById[id] = attempt
        summary.lastError = String(message.prefix(CoreConstants.pluginMaxLastErrorLength))
        summary.updatedAt = clock.nowTimestampMs()
        if attempt > CollectorsConstants.pluginMaxRestartAttempts {
            summary.status = .runtimeError
            summariesById[id] = summary
            broadcastStateChanged()
            return
        }
        summary.status = .stopped
        summariesById[id] = summary
        broadcastStateChanged()
        scheduleExponentialRestart(id: id, attempt: attempt)
    }

    /// 安排指数退避延迟重启任务并在取消时自动放弃。
    private func scheduleExponentialRestart(id: String, attempt: Int) {
        let delaySeconds = CollectorsConstants.pluginRestartBaseDelaySeconds * pow(2.0, Double(attempt - 1))
        let delayNanos = UInt64(delaySeconds * Double(CollectorsConstants.nanosecondsPerSecond))
        restartTasksById[id]?.cancel()
        restartTasksById[id] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            guard !Task.isCancelled else {
                return
            }
            await self?.attemptAutoRestart(id: id)
        }
    }

    /// 在退避计时结束后尝试自动重启仍处于启用状态的已批准插件。
    private func attemptAutoRestart(id: String) async {
        restartTasksById.removeValue(forKey: id)
        guard !isPaused, let summary = summariesById[id], summary.approvalState == .approved, summary.enabled else {
            return
        }
        do {
            try await startPluginProcess(id: id)
        } catch {
            summariesById[id]?.status = .runtimeError
            summariesById[id]?.lastError = String(error.localizedDescription.prefix(CoreConstants.pluginMaxLastErrorLength))
        }
        broadcastStateChanged()
    }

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

    /// 返回目标插件编译产物可执行文件地址。
    func binaryFileURL(for id: String) -> URL {
        pluginDirectoryURL(for: id)
            .appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
            .appendingPathComponent(id, isDirectory: false)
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

    /// 读取插件目录中的本地持久化授权与启停状态文件。
    func readPersistedState(in dir: URL) -> PersistedPluginState? {
        let stateURL = dir.appendingPathComponent(CollectorsConstants.pluginStateFileName)
        guard let data = try? Data(contentsOf: stateURL) else {
            return nil
        }
        return try? JSONDecoder().decode(PersistedPluginState.self, from: data)
    }

    /// 将当前插件摘要对应的授权与启停状态写回 plugin-state.json。
    func persistSummaryState(_ summary: RustPluginSummary) throws {
        let state = PersistedPluginState(
            approvalState: summary.approvalState,
            enabled: summary.enabled,
            createdAt: summary.createdAt,
            updatedAt: summary.updatedAt
        )
        try writePersistedState(state, to: pluginDirectoryURL(for: summary.id))
    }

    /// 将持久化状态原子写入目标插件目录。
    func writePersistedState(_ state: PersistedPluginState, to dir: URL) throws {
        let data = try JSONEncoder().encode(state)
        let stateURL = dir.appendingPathComponent(CollectorsConstants.pluginStateFileName)
        try data.write(to: stateURL, options: .atomic)
    }
}

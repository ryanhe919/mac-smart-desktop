// 作为 Rust 插件运行时唯一宿主管理插件注册、授权、启停、删除、休眠与 SQLite 持久化状态。
import Foundation
import OSLog
import SmartDesktopCore

/// 实现 RustPluginHosting 协议并作为 Rust 插件全生命周期与单一信任边界的并发安全宿主。
public actor RustPluginHost: RustPluginHosting {
    public nonisolated let pluginsDirectoryURL: URL

    let compiler: any RustPluginCompiling
    let signalBus: SignalBus
    let fileSystem: any FileSystemProtocol
    let clock: any ClockProtocol
    let homeDirectoryPath: String
    let pluginRepository: PluginRepository
    let stableWindowMs: Int64
    let logger = AppLogger.logger(for: .collectors)

    var manifestsById: [String: RustPluginManifest] = [:]
    var summariesById: [String: RustPluginSummary] = [:]
    var runnersById: [String: any PluginExecutingRunner] = [:]
    var nextGeneration: UInt64 = 0
    var restartCountsById: [String: Int] = [:]
    var restartTasksById: [String: Task<Void, Never>] = [:]
    var configJSONById: [String: String] = [:]
    var intervalOverrideById: [String: Int] = [:]
    var approvedSourceHashById: [String: String] = [:]
    var approvedArtifactHashById: [String: String] = [:]
    var protocolVersionById: [String: Int] = [:]
    var kvStoreById: [String: [String: JSONValue]] = [:]
    var kvFlushTasksById: [String: Task<Void, Never>] = [:]
    var logRateById: [String: (secondBucket: Int64, count: Int)] = [:]
    var toolchainStatus: RustToolchainStatus = .unavailable()
    var isPaused: Bool = false

    /// 使用插件目录、编译器、事件总线、文件系统、时钟与必填 SQLite 插件仓储初始化宿主。
    public init(
        pluginsDirectoryURL: URL = RustPluginCompiler.defaultPluginsDirectoryURL(),
        compiler: (any RustPluginCompiling)? = nil,
        signalBus: SignalBus = SignalBus(),
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        clock: any ClockProtocol = SystemClock(),
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        pluginRepository: PluginRepository,
        stableWindowSeconds: TimeInterval = CollectorsConstants.pluginStableWindowSeconds
    ) {
        self.pluginsDirectoryURL = pluginsDirectoryURL
        self.compiler = compiler ?? RustPluginCompiler(
            pluginsDirectoryURL: pluginsDirectoryURL,
            fileSystem: fileSystem,
            homeDirectoryPath: homeDirectoryPath,
            clock: clock
        )
        self.signalBus = signalBus
        self.fileSystem = fileSystem
        self.clock = clock
        self.homeDirectoryPath = homeDirectoryPath
        self.pluginRepository = pluginRepository
        stableWindowMs = Int64(max(0, stableWindowSeconds) * CoreConstants.millisecondsPerSecond)
    }

    /// 返回当前缓存的本机 Rust 工具链探测状态。
    public func currentToolchainStatus() async -> RustToolchainStatus {
        toolchainStatus
    }

    /// 返回按创建时间与标识稳定排序的全部已注册 Rust 插件摘要列表。
    public func listPlugins() async -> [RustPluginSummary] {
        sortedSummaries()
    }

    /// 扫描本地插件目录、迁移历史状态文件、探测工具链并校验已发现本地插件的源码与产物状态。
    public func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        toolchainStatus = await compiler.detectToolchain()
        try? fileSystem.createDirectory(at: pluginsDirectoryURL)
        _ = try? pluginRepository.migrateLegacyStateFiles(in: pluginsDirectoryURL)
        let entries = (try? fileSystem.contentsOfDirectory(at: pluginsDirectoryURL, includingHidden: false)) ?? []
        var discoveredIds: Set<String> = []
        for entry in entries.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard fileSystem.directoryExists(atPath: entry.path) else {
                continue
            }
            let pluginId = entry.lastPathComponent
            guard PluginSignalTopicValidator.isValidPluginId(pluginId) else {
                continue
            }
            if await loadOrCompilePluginDirectory(entry, pluginId: pluginId) {
                discoveredIds.insert(pluginId)
            }
        }
        await pruneRemovedDirectories(keeping: discoveredIds)
        let list = sortedSummaries()
        broadcastStateChanged()
        return (list, toolchainStatus)
    }

    /// 注册 AI 或本地刚编译完成的插件，按自动批准偏好保持待批准或立即授权运行。
    public func registerCompiledPlugin(
        _ output: RustPluginCompileOutput,
        autoApprove: Bool
    ) async throws -> RustPluginSummary {
        let nowMs = clock.nowTimestampMs()
        let existingCreatedAt = summariesById[output.manifest.id]?.createdAt ?? nowMs
        let approval: PluginApprovalState = autoApprove ? .approved : .pending
        let summary = makeRegisteredSummary(
            output: output,
            approval: approval,
            autoApprove: autoApprove,
            createdAt: existingCreatedAt,
            updatedAt: nowMs
        )
        await stopPluginProcess(id: output.manifest.id, reason: CollectorsConstants.pluginShutdownReasonRestart)
        manifestsById[output.manifest.id] = output.manifest
        summariesById[output.manifest.id] = summary
        if autoApprove {
            try recordApprovedIntegrityHashes(
                pluginId: output.manifest.id,
                manifest: output.manifest,
                sourceHash: output.sourceHash
            )
        } else {
            clearApprovedIntegrityHashes(id: output.manifest.id)
        }
        try persistSummaryState(summary)
        if autoApprove, !isPaused {
            try await startPluginProcess(id: output.manifest.id)
        }
        broadcastStateChanged()
        guard let finalSummary = summariesById[output.manifest.id] else {
            throw SmartDesktopError.pluginNotFound("Plugin '\(output.manifest.id)' not found after registration")
        }
        return finalSummary
    }

    /// 启动前强校验源码哈希并按需首次编译延迟插件，批准后记录防篡改基线并立即拉起采集。
    public func approvePlugin(id: String) async throws -> RustPluginSummary {
        guard var manifest = manifestsById[id], var summary = summariesById[id] else {
            throw SmartDesktopError.pluginNotFound("未找到插件 '\(id)'")
        }
        try await compileDeferredPluginIfNeeded(id: id, manifest: &manifest, summary: &summary)
        try verifySourceIntegrityAndBinary(pluginId: id, manifest: manifest, summary: &summary)
        let nowMs = clock.nowTimestampMs()
        try recordApprovedIntegrityHashes(pluginId: id, manifest: manifest, sourceHash: summary.sourceHash)
        let snapshotId = try? RustPluginCompiler.createSnapshotIfExisting(
            pluginDir: pluginDirectoryURL(for: id),
            pluginId: id,
            timestampMs: nowMs
        )
        summary.approvalState = .approved
        summary.enabled = true
        summary.lastError = nil
        summary.updatedAt = nowMs
        enrichSummary(&summary, manifest: manifest)
        summariesById[id] = summary
        restartCountsById[id] = 0
        try persistSummaryState(summary, activeSnapshotId: snapshotId)
        if !isPaused {
            try await startPluginProcess(id: id)
        } else {
            summariesById[id]?.status = .stopped
        }
        broadcastStateChanged()
        return summariesById[id] ?? summary
    }

    /// 切换已批准插件的启停状态并同步启动或优雅终止其子进程。
    public func setPluginEnabled(id: String, enabled: Bool) async throws -> RustPluginSummary {
        guard let manifest = manifestsById[id], var summary = summariesById[id] else {
            throw SmartDesktopError.pluginNotFound("未找到插件 '\(id)'")
        }
        if enabled, summary.approvalState != .approved {
            throw SmartDesktopError.capabilityDenied("插件 '\(id)' 尚未获得人工批准，无法启用")
        }
        let nowMs = clock.nowTimestampMs()
        if enabled {
            try await enableApprovedPlugin(id: id, manifest: manifest, summary: &summary, nowMs: nowMs)
        } else {
            await stopPluginProcess(id: id, reason: CollectorsConstants.pluginShutdownReasonDisabled)
            summary.enabled = false
            summary.status = summary.approvalState == .approved ? .stopped : .pendingApproval
            summary.updatedAt = nowMs
            summariesById[id] = summary
            try persistSummaryState(summary)
        }
        broadcastStateChanged()
        return summariesById[id] ?? summary
    }

    /// 优雅停止插件子进程并彻底删除本地插件目录、SQLite 记录与内存注册信息。
    public func removePlugin(id: String) async throws {
        guard summariesById[id] != nil || fileSystem.directoryExists(atPath: pluginDirectoryURL(for: id).path) else {
            throw SmartDesktopError.pluginNotFound("未找到待移除插件 '\(id)'")
        }
        await stopPluginProcess(id: id, reason: CollectorsConstants.pluginShutdownReasonDisabled)
        clearPluginTransientState(id: id)
        let dir = pluginDirectoryURL(for: id)
        if fileSystem.directoryExists(atPath: dir.path) {
            try FileManager.default.removeItem(at: dir)
        }
        try? pluginRepository.delete(id: id)
        broadcastStateChanged()
    }

    /// 响应系统休眠或全局暂停开关，向插件发送 shutdown 帧等待刷盘后暂停或唤醒后核验哈希恢复运行。
    public func setPaused(_ paused: Bool) async {
        guard paused != isPaused else {
            return
        }
        isPaused = paused
        if paused {
            for pluginId in Array(runnersById.keys) {
                await stopPluginProcess(id: pluginId, reason: CollectorsConstants.pluginShutdownReasonSleep)
                if summariesById[pluginId]?.status == .running {
                    summariesById[pluginId]?.status = .stopped
                }
            }
            flushAllPluginKVNow()
            broadcastStateChanged()
            return
        }
        for (pluginId, summary) in summariesById where summary.approvalState == .approved && summary.enabled {
            do {
                try await startPluginProcess(id: pluginId)
            } catch {
                logger.warning("Failed resuming plugin '\(pluginId, privacy: .public)': \(error.localizedDescription, privacy: .public)")
            }
        }
        broadcastStateChanged()
    }

    /// 在应用退出时取消全部重启任务、发送优雅退出帧并刷盘 KV 回收全部运行中的插件子进程。
    public func stopAll() async {
        for task in restartTasksById.values {
            task.cancel()
        }
        restartTasksById.removeAll()
        let activeRunners = Array(runnersById.values)
        runnersById.removeAll()
        for runner in activeRunners {
            await runner.stopGracefully(reason: CollectorsConstants.pluginShutdownReasonAppExit)
        }
        flushAllPluginKVNow()
    }

    /// 清理指定插件在宿主内存中的所有状态缓存与待执行任务句柄。
    func clearPluginTransientState(id: String) {
        kvFlushTasksById[id]?.cancel()
        kvFlushTasksById.removeValue(forKey: id)
        manifestsById.removeValue(forKey: id)
        summariesById.removeValue(forKey: id)
        restartCountsById.removeValue(forKey: id)
        configJSONById.removeValue(forKey: id)
        intervalOverrideById.removeValue(forKey: id)
        clearApprovedIntegrityHashes(id: id)
        protocolVersionById.removeValue(forKey: id)
        kvStoreById.removeValue(forKey: id)
        logRateById.removeValue(forKey: id)
    }

    /// 为延迟至人工批准后才编译的本地插件执行防篡改校验并在批准瞬间触发首次构建。
    private func compileDeferredPluginIfNeeded(
        id: String,
        manifest: inout RustPluginManifest,
        summary: inout RustPluginSummary
    ) async throws {
        let dir = pluginDirectoryURL(for: id)
        let recorded = readRecordedSourceHash(in: dir)
        let computed = try? RustPluginCompiler.computeSourceHash(pluginDir: dir, buildKind: manifest.buildKind)
        if let recorded, let computed,
           recorded == computed,
           computed == summary.sourceHash,
           hasCompiledArtifact(for: id, manifest: manifest) {
            return
        }
        guard let computed, computed == summary.sourceHash else {
            resetTamperedDeferredSummary(id: id, dir: dir, computedHash: computed, summary: &summary)
            throw SmartDesktopError.pluginAuditFailed("插件 '\(id)' 源码在审核后已变更，请重新核对源码后再批准")
        }
        do {
            let output = try await compiler.compile(RustPluginCompileRequest(manifest: manifest, rustSource: nil))
            manifest = output.manifest
            manifestsById[id] = output.manifest
            summary.sourceHash = output.sourceHash
            summary.sourcePreview = output.sourcePreview ?? summary.sourcePreview
        } catch {
            let message = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            summary.status = .compileError
            summary.lastError = String(message.prefix(CoreConstants.pluginMaxLastErrorLength))
            summary.updatedAt = clock.nowTimestampMs()
            summariesById[id] = summary
            try? persistSummaryState(summary)
            broadcastStateChanged()
            throw error
        }
    }

    /// 当延迟编译的插件源码在批准前被篡改时刷新哈希与源码预览并维持待批准状态。
    private func resetTamperedDeferredSummary(
        id: String,
        dir: URL,
        computedHash: String?,
        summary: inout RustPluginSummary
    ) {
        summary.approvalState = .pending
        summary.enabled = false
        summary.status = .pendingApproval
        if let computedHash {
            summary.sourceHash = computedHash
        }
        summary.sourcePreview = RustPluginCompiler.readSourcePreview(pluginDir: dir)
        summary.updatedAt = clock.nowTimestampMs()
        clearApprovedIntegrityHashes(id: id)
        summariesById[id] = summary
        try? persistSummaryState(summary)
        broadcastStateChanged()
    }

    /// 校验完整性并拉起已批准插件子进程。
    private func enableApprovedPlugin(
        id: String,
        manifest: RustPluginManifest,
        summary: inout RustPluginSummary,
        nowMs: Int64
    ) async throws {
        try verifySourceIntegrityAndBinary(pluginId: id, manifest: manifest, summary: &summary)
        summary.enabled = true
        summary.lastError = nil
        summary.updatedAt = nowMs
        summariesById[id] = summary
        restartCountsById[id] = 0
        try persistSummaryState(summary)
        if !isPaused {
            try await startPluginProcess(id: id)
        } else {
            summariesById[id]?.status = .stopped
        }
    }

    /// 基于编译产物与授权标志构造初始注册的插件摘要对象并填充 v2 元数据与样本载荷。
    private func makeRegisteredSummary(
        output: RustPluginCompileOutput,
        approval: PluginApprovalState,
        autoApprove: Bool,
        createdAt: Int64,
        updatedAt: Int64
    ) -> RustPluginSummary {
        var summary = RustPluginSummary(
            id: output.manifest.id,
            name: output.manifest.name,
            description: output.manifest.description,
            version: output.manifest.version,
            buildKind: output.manifest.buildKind,
            source: output.manifest.source,
            topics: output.manifest.topics,
            permissions: output.manifest.permissions,
            intervalMs: intervalOverrideById[output.manifest.id] ?? output.manifest.intervalMs,
            approvalState: approval,
            enabled: autoApprove,
            status: autoApprove ? .stopped : .pendingApproval,
            sourceHash: output.sourceHash,
            sourcePreview: output.sourcePreview,
            lastError: nil,
            lastSignalAt: nil,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
        enrichSummary(&summary, manifest: output.manifest)
        return summary
    }
}

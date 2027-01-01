// 扩展 RustPluginHost 实现目录扫描、源码防篡改校验、代际防竞态监督、60s 稳定窗口熔断与 SQLite 状态持久化。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 RustPluginHost 扩展本地扫描编译、进程运行监督、崩溃熔断与持久化状态读写辅助逻辑。
extension RustPluginHost {
    /// 加载单个插件目录的清单、哈希与持久化状态，源码变更或二进制缺失时按需重编并强制重置授权。
    func loadOrCompilePluginDirectory(_ dir: URL, pluginId: String) async -> Bool {
        let manifestURL = dir.appendingPathComponent(CollectorsConstants.pluginManifestFileName)
        guard let manifestData = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(RustPluginManifest.self, from: manifestData),
              manifest.id == pluginId else {
            return false
        }
        let nowMs = clock.nowTimestampMs()
        let savedState = loadPersistedState(pluginId: pluginId, in: dir, fallbackNowMs: nowMs)
        let recordedHash = readRecordedSourceHash(in: dir)
        let currentHash = try? RustPluginCompiler.computeSourceHash(pluginDir: dir, buildKind: manifest.buildKind)
        let artifactExists = hasCompiledArtifact(for: pluginId, manifest: manifest)
        let hashMatched = recordedHash != nil && currentHash != nil && recordedHash == currentHash
        if !hashMatched || !artifactExists {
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
        var summary = RustPluginSummary(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            source: manifest.source,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: intervalOverrideById[manifest.id] ?? manifest.intervalMs,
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
        enrichSummary(&summary, manifest: manifest)
        summariesById[manifest.id] = summary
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
        await stopPluginProcess(id: manifest.id, reason: CollectorsConstants.pluginShutdownReasonRestart)
        let nowMs = clock.nowTimestampMs()
        manifestsById[manifest.id] = manifest
        let preview = RustPluginCompiler.readSourcePreview(pluginDir: dir)
        do {
            let output = try await compiler.compile(RustPluginCompileRequest(manifest: manifest, rustSource: nil))
            manifestsById[manifest.id] = output.manifest
            let updated = makeUnapprovedSummary(
                manifest: output.manifest,
                status: .pendingApproval,
                sourceHash: output.sourceHash,
                sourcePreview: output.sourcePreview ?? preview,
                lastError: nil,
                createdAt: savedState.createdAt,
                updatedAt: nowMs
            )
            summariesById[manifest.id] = updated
            try? persistSummaryState(updated)
        } catch {
            let message = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            AppLogger.error(category: .plugin, "Plugin '\(manifest.id)' compile failed", detail: message)
            let fallbackHash = currentHash ?? String(repeating: "0", count: CoreConstants.pluginSHA256HexLength)
            let failed = makeUnapprovedSummary(
                manifest: manifest,
                status: .compileError,
                sourceHash: fallbackHash,
                sourcePreview: preview,
                lastError: String(message.prefix(CoreConstants.pluginMaxLastErrorLength)),
                createdAt: savedState.createdAt,
                updatedAt: nowMs
            )
            summariesById[manifest.id] = failed
            try? persistSummaryState(failed)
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

    /// 清理磁盘目录已被外部手工删除的残留内存插件、进程与数据库记录。
    func pruneRemovedDirectories(keeping discoveredIds: Set<String>) async {
        let staleIds = summariesById.keys.filter { !discoveredIds.contains($0) }
        for staleId in staleIds {
            await stopPluginProcess(id: staleId, reason: CollectorsConstants.pluginShutdownReasonDisabled)
            clearPluginTransientState(id: staleId)
            try? pluginRepository?.delete(id: staleId)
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
        guard hasCompiledArtifact(for: pluginId, manifest: manifest) else {
            throw SmartDesktopError.pluginCompileFailed("插件 '\(pluginId)' 缺少编译产物，请先重新编译")
        }
    }

    /// 分配单调递增代际号按执行引擎启动原生子进程或 WASM 沙箱运行器并发送 v2 init 帧。
    func startPluginProcess(id: String) async throws {
        guard let manifest = manifestsById[id], var summary = summariesById[id] else {
            throw SmartDesktopError.pluginNotFound("未找到插件 '\(id)'")
        }
        try verifySourceIntegrityAndBinary(pluginId: id, manifest: manifest, summary: &summary)
        await stopPluginProcess(id: id, reason: CollectorsConstants.pluginShutdownReasonRestart)
        nextGeneration += 1
        let generation = nextGeneration
        let startedAtMs = clock.nowTimestampMs()
        let effectiveInterval = intervalOverrideById[id] ?? manifest.intervalMs
        let (eventStream, eventContinuation) = AsyncStream<PluginRunnerEvent>.makeStream()
        let engine = resolvedExecutionEngine(for: id, manifest: manifest)
        let runner: any PluginExecutingRunner = engine == .wasm
            ? makeWasmRunner(
                id: id,
                generation: generation,
                startedAtMs: startedAtMs,
                manifest: manifest,
                intervalMs: effectiveInterval,
                eventContinuation: eventContinuation
            )
            : makeProcessRunner(
                id: id,
                generation: generation,
                startedAtMs: startedAtMs,
                manifest: manifest,
                intervalMs: effectiveInterval,
                eventContinuation: eventContinuation
            )
        do {
            try runner.start()
            runnersById[id] = runner
            startRunnerEventConsumer(stream: eventStream, pluginId: id, generation: generation)
            sendInitialV2Handshake(to: runner, pluginId: id, intervalMs: effectiveInterval)
            summariesById[id]?.status = .running
            summariesById[id]?.executionEngine = engine
            summariesById[id]?.lastError = nil
            summariesById[id]?.updatedAt = startedAtMs
        } catch {
            eventContinuation.finish()
            AppLogger.error(category: .plugin, "Plugin '\(id)' failed to start", detail: error.localizedDescription)
            summariesById[id]?.status = .runtimeError
            summariesById[id]?.lastError = String(error.localizedDescription.prefix(CoreConstants.pluginMaxLastErrorLength))
            summariesById[id]?.updatedAt = clock.nowTimestampMs()
            throw SmartDesktopError.actionFailed("启动插件 '\(id)' 失败：\(error.localizedDescription)")
        }
    }

    /// 构造绑定 FIFO 事件流与代际号校验回调的插件子进程运行器实例。
    private func makeProcessRunner(
        id: String,
        generation: UInt64,
        startedAtMs: Int64,
        manifest: RustPluginManifest,
        intervalMs: Int,
        eventContinuation: AsyncStream<PluginRunnerEvent>.Continuation
    ) -> RustPluginProcessRunner {
        RustPluginProcessRunner(
            pluginId: id,
            generation: generation,
            startedAtMs: startedAtMs,
            binaryURL: binaryFileURL(for: id),
            workingDirectory: pluginDirectoryURL(for: id),
            allowedTopics: Set(manifest.topics),
            intervalMs: intervalMs,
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
            onHeartbeatStall: { stalledGen, missedCount in
                eventContinuation.yield(.heartbeatStall(generation: stalledGen, missedCount: missedCount))
            },
            onExit: { exitedGen, exitCode, stderrText, wasIntentional in
                eventContinuation.yield(
                    .exit(
                        generation: exitedGen,
                        exitCode: exitCode,
                        stderr: stderrText,
                        wasIntentional: wasIntentional
                    )
                )
                eventContinuation.finish()
            }
        )
    }

    /// 向新拉起的插件运行器下发包含持久化配置与托管 KV 快照的 v2 init 帧。
    private func sendInitialV2Handshake(
        to runner: any PluginExecutingRunner,
        pluginId: String,
        intervalMs: Int
    ) {
        let kv = loadPluginKV(id: pluginId)
        let configObj = decodeConfigObject(configJSONById[pluginId])
        _ = runner.sendFrame(.initFrame(pluginId: pluginId, intervalMs: intervalMs, config: configObj, kv: kv))
    }

    /// 取消待执行重启任务并优雅停止指定插件子进程。
    func stopPluginProcess(
        id: String,
        reason: String = CollectorsConstants.pluginShutdownReasonDisabled
    ) async {
        restartTasksById[id]?.cancel()
        restartTasksById.removeValue(forKey: id)
        guard let runner = runnersById.removeValue(forKey: id) else {
            return
        }
        await runner.stopGracefully(reason: reason)
        flushPluginKVNow(pluginId: id)
    }

    /// 处理经单一信任边界校验的插件信号帧，仅在连续稳定运行满稳定窗口后清零重启计数。
    func handlePluginSignal(_ frame: PluginSignalData, pluginId: String, generation: UInt64) {
        guard let activeRunner = runnersById[pluginId], activeRunner.generation == generation else {
            return
        }
        summariesById[pluginId]?.lastSignalAt = frame.ts
        if protocolVersionById[pluginId] == nil, !activeRunner.isV2Ready {
            protocolVersionById[pluginId] = CoreConstants.pluginProtocolVersionV1
            summariesById[pluginId]?.protocolVersion = CoreConstants.pluginProtocolVersionV1
        }
        if clock.nowTimestampMs() - activeRunner.startedAtMs >= stableWindowMs {
            restartCountsById[pluginId] = 0
        }
        signalBus.publish(.pluginSignalUpdated(frame))
    }

    /// 分派处理插件子进程通过 stdout 上报的 v2 控制帧（ready、kv、log、pong、response）。
    func handlePluginFrame(_ frame: PluginInboundFrame, pluginId: String, generation: UInt64) {
        guard runnersById[pluginId]?.generation == generation else {
            return
        }
        switch frame {
        case let .ready(protocolVersion, _):
            protocolVersionById[pluginId] = protocolVersion
            summariesById[pluginId]?.protocolVersion = protocolVersion
            broadcastStateChanged()
        case let .kvSet(key, value):
            handleKVSet(pluginId: pluginId, key: key, value: value)
        case let .kvDelete(key):
            handleKVDelete(pluginId: pluginId, key: key)
        case let .log(level, message, ts):
            appendPluginLog(pluginId: pluginId, level: level, message: message, ts: ts)
        case .pong, .response, .signal:
            break
        }
    }

    /// 将 runner 限流后的非法或超长丢帧告警同步记录至插件轮转运行日志文件与全局运行日志。
    func handleDropWarning(pluginId: String, message: String) {
        appendPluginLog(pluginId: pluginId, level: "warn", message: message, ts: clock.nowTimestampMs())
        AppLogger.warning(category: .plugin, "Plugin '\(pluginId)' dropped frame", detail: message)
    }

    /// 校验代际号防旧进程竞态，结合 60s 稳定窗口按指数退避最多重启三次后熔断至 runtime_error。
    func handlePluginExit(
        id: String,
        generation: UInt64,
        exitCode: Int32,
        stderr: String?,
        wasIntentional: Bool
    ) {
        guard let activeRunner = runnersById[id], activeRunner.generation == generation else {
            return
        }
        runnersById.removeValue(forKey: id)
        guard !wasIntentional, !isPaused, var summary = summariesById[id], summary.enabled else {
            return
        }
        if clock.nowTimestampMs() - activeRunner.startedAtMs >= stableWindowMs {
            restartCountsById[id] = 0
        }
        let message = stderr ?? "插件进程意外退出（exit=\(exitCode)）"
        let attempt = (restartCountsById[id] ?? 0) + 1
        restartCountsById[id] = attempt
        summary.lastError = String(message.prefix(CoreConstants.pluginMaxLastErrorLength))
        summary.updatedAt = clock.nowTimestampMs()
        if attempt > CollectorsConstants.pluginMaxRestartAttempts {
            AppLogger.error(category: .plugin, "Plugin '\(id)' crashed and tripped circuit breaker", detail: message)
            summary.status = .runtimeError
            summariesById[id] = summary
            try? persistSummaryState(summary)
            broadcastStateChanged()
            return
        }
        AppLogger.warning(category: .plugin, "Plugin '\(id)' exited unexpectedly (attempt \(attempt))", detail: message)
        summary.status = .stopped
        summariesById[id] = summary
        try? persistSummaryState(summary)
        broadcastStateChanged()
        scheduleExponentialRestart(id: id, attempt: attempt)
    }

    /// 安排指数退避延迟重启任务（1s → 2s → 4s）并在取消时自动放弃。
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
}

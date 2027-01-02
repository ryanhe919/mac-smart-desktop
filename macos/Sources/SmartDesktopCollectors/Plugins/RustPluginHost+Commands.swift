// 扩展 RustPluginHost 实现 v2 双向命令调用、配置热更新、日志读取、FIFO 运行器事件流与摘要字段富化。
import Foundation
import OSLog
import SmartDesktopCore

/// 表示单个插件子进程运行器按产生顺序串行投递给宿主的事件载体。
enum PluginRunnerEvent: Sendable {
    case signal(PluginSignalData)
    case frame(PluginInboundFrame)
    case dropWarning(String)
    case heartbeatStall(generation: UInt64, missedCount: Int)
    case exit(generation: UInt64, exitCode: Int32, stderr: String?, wasIntentional: Bool)
}

/// 为 RustPluginHost 扩展双向命令校验派发、热配置落盘推送、日志查询与完整摘要字段填充能力。
extension RustPluginHost {
    /// 校验插件运行态、v2 就绪态、manifest 指令白名单与声明式参数规格后派发双向指令并记录诊断耗时。
    public func invokeCommand(
        pluginId: String,
        command: String,
        params: JSONObject,
        timeoutMs: Int?
    ) async throws -> PluginInvokeCommandResult {
        guard let manifest = manifestsById[pluginId], let summary = summariesById[pluginId] else {
            throw SmartDesktopError.pluginNotFound("未找到插件 '\(pluginId)'")
        }
        guard summary.status == .running, let runner = runnersById[pluginId], runner.isV2Ready else {
            throw SmartDesktopError.pluginNotRunning("插件 '\(pluginId)' 未处于运行状态或不支持 v2 双向协议")
        }
        guard let commandSpec = manifest.commands?.first(where: { $0.name == command }) else {
            throw SmartDesktopError.pluginCommandFailed("插件 '\(pluginId)' 未声明指令 '\(command)'")
        }
        try validateCommandParams(params, schema: commandSpec.paramsSchema)
        let effectiveTimeout = resolveCommandTimeoutMs(requested: timeoutMs, specTimeout: commandSpec.timeoutMs)
        let outcome = try await runner.sendCommand(command: command, params: params, timeoutMs: effectiveTimeout)
        appendPluginLog(
            pluginId: pluginId,
            level: "info",
            message: "Command '\(command)' completed in \(outcome.durationMs)ms",
            ts: clock.nowTimestampMs()
        )
        return PluginInvokeCommandResult(
            pluginId: pluginId,
            command: command,
            data: outcome.data,
            durationMs: outcome.durationMs
        )
    }

    /// 校验配置与采样间隔覆盖、持久化至 SQLite plugins 表并在运行中且 v2 就绪时免重启热推送配置帧。
    public func updatePluginConfig(
        id: String,
        config: JSONObject,
        intervalMs: Int?
    ) async throws -> RustPluginSummary {
        guard let manifest = manifestsById[id], var summary = summariesById[id] else {
            throw SmartDesktopError.pluginNotFound("未找到插件 '\(id)'")
        }
        if let schema = manifest.configSchema, !schema.isEmpty {
            try PluginFieldValidator.validate(values: config, against: schema)
        }
        if let intervalMs {
            guard intervalMs >= CoreConstants.pluginMinIntervalMs,
                  intervalMs <= CoreConstants.pluginMaxIntervalMs else {
                throw SmartDesktopError.invalidParams(
                    "intervalMs must be between \(CoreConstants.pluginMinIntervalMs) and \(CoreConstants.pluginMaxIntervalMs)"
                )
            }
        }
        let encodedConfig = try encodeConfigObject(config)
        let nowMs = clock.nowTimestampMs()
        configJSONById[id] = encodedConfig
        if let intervalMs {
            intervalOverrideById[id] = intervalMs
        } else {
            intervalOverrideById.removeValue(forKey: id)
        }
        let effectiveInterval = intervalOverrideById[id] ?? manifest.intervalMs
        summary.intervalMs = effectiveInterval
        summary.updatedAt = nowMs
        enrichSummary(&summary, manifest: manifest)
        summariesById[id] = summary
        try persistSummaryState(summary)
        if let runner = runnersById[id], runner.isV2Ready {
            _ = runner.sendConfigUpdate(config: config, intervalMs: effectiveInterval)
        }
        broadcastStateChanged()
        return summary
    }

    /// 钳制日志条数在 1...200 范围内并返回指定插件的最新轮转运行日志与截断标记。
    public func getPluginLogs(
        id: String,
        limit: Int = CoreConstants.pluginLogsDefaultLimit
    ) async throws -> PluginGetLogsResult {
        let clampedLimit = max(CoreConstants.pluginLogsMinLimit, min(limit, CoreConstants.pluginLogsMaxLimit))
        let result = try await readPluginLogs(id: id, limit: clampedLimit)
        return PluginGetLogsResult(pluginId: id, lines: result.lines, truncated: result.truncated)
    }

    /// 启动单个 FIFO 事件消费任务以严格保证同插件 signal/frame 事件先于 exit 事件送达宿主。
    func startRunnerEventConsumer(
        stream: AsyncStream<PluginRunnerEvent>,
        pluginId: String,
        generation: UInt64
    ) {
        Task { [weak self] in
            for await event in stream {
                await self?.handleRunnerEvent(event, pluginId: pluginId, generation: generation)
            }
        }
    }

    /// 按 FIFO 顺序将单条运行器事件分派给对应宿主处理函数。
    private func handleRunnerEvent(_ event: PluginRunnerEvent, pluginId: String, generation: UInt64) async {
        switch event {
        case let .signal(frame):
            handlePluginSignal(frame, pluginId: pluginId, generation: generation)
        case let .frame(inbound):
            handlePluginFrame(inbound, pluginId: pluginId, generation: generation)
        case let .dropWarning(message):
            handleDropWarning(pluginId: pluginId, message: message)
        case let .heartbeatStall(stalledGen, missedCount):
            await handleHeartbeatStall(pluginId: pluginId, generation: stalledGen, missedCount: missedCount)
        case let .exit(exitedGen, exitCode, stderrText, wasIntentional):
            handlePluginExit(
                id: pluginId,
                generation: exitedGen,
                exitCode: exitCode,
                stderr: stderrText,
                wasIntentional: wasIntentional
            )
        }
    }

    /// 响应运行器连续两次心跳超时告警，记录诊断日志并尝试对已启用插件执行优雅重启。
    func handleHeartbeatStall(pluginId: String, generation: UInt64, missedCount: Int) async {
        guard runnersById[pluginId]?.generation == generation else {
            return
        }
        let nowMs = clock.nowTimestampMs()
        let diagnostic = "插件 '\(pluginId)' 心跳连续 \(missedCount) 次超时无响应，已触发诊断重启"
        logger.warning("\(diagnostic, privacy: .public)")
        appendPluginLog(pluginId: pluginId, level: "warn", message: diagnostic, ts: nowMs)
        await stopPluginProcess(id: pluginId, reason: CollectorsConstants.pluginShutdownReasonRestart)
        guard !isPaused, var summary = summariesById[pluginId], summary.approvalState == .approved, summary.enabled else {
            return
        }
        summary.lastError = String(diagnostic.prefix(CoreConstants.pluginMaxLastErrorLength))
        summary.updatedAt = nowMs
        summariesById[pluginId] = summary
        do {
            try await startPluginProcess(id: pluginId)
        } catch {
            summariesById[pluginId]?.status = .runtimeError
            summariesById[pluginId]?.lastError = String(
                error.localizedDescription.prefix(CoreConstants.pluginMaxLastErrorLength)
            )
            try? persistSummaryState(summariesById[pluginId] ?? summary)
        }
        broadcastStateChanged()
    }

    /// 统一填充 RustPluginSummary 的 protocolVersion、commands、configSchema、config、snapshotCount、samplePayloads 与 executionEngine。
    func enrichSummary(_ summary: inout RustPluginSummary, manifest: RustPluginManifest) {
        let pluginId = manifest.id
        summary.protocolVersion = protocolVersionById[pluginId]
        let normalizedCommands = PluginContractNormalizer.normalizeCommands(manifest.commands, pluginId: pluginId)
        summary.commands = (normalizedCommands?.isEmpty == false) ? normalizedCommands : nil
        let normalizedConfigSchema = PluginContractNormalizer.normalizeFieldSpecs(
            manifest.configSchema,
            pluginId: pluginId,
            fieldPath: CoreConstants.pluginContractFieldConfigSchema
        )
        summary.configSchema = (normalizedConfigSchema?.isEmpty == false) ? normalizedConfigSchema : nil
        let decodedConfig = decodeConfigObject(configJSONById[pluginId])
        if !decodedConfig.isEmpty || summary.configSchema != nil {
            summary.config = decodedConfig
        } else {
            summary.config = nil
        }
        let count = min(CoreConstants.pluginSnapshotCountMax, listPluginSnapshots(id: pluginId).count)
        summary.snapshotCount = count
        summary.samplePayloads = (manifest.samplePayloads?.isEmpty == false) ? manifest.samplePayloads : nil
        summary.executionEngine = resolvedExecutionEngine(for: pluginId, manifest: manifest)
    }

    /// 按声明式 paramsSchema 校验指令入参并将校验失败统一映射为 pluginCommandFailed 领域错误。
    private func validateCommandParams(_ params: JSONObject, schema: [PluginFieldSpec]?) throws {
        guard let schema, !schema.isEmpty else {
            return
        }
        do {
            try PluginFieldValidator.validate(values: params, against: schema)
        } catch let domainError as SmartDesktopError {
            throw SmartDesktopError.pluginCommandFailed(domainError.userMessage)
        }
    }

    /// 结合调用方覆写、指令声明与默认值计算并钳制单次双向指令超时毫秒数。
    private func resolveCommandTimeoutMs(requested: Int?, specTimeout: Int?) -> Int {
        let raw = requested ?? specTimeout ?? CollectorsConstants.pluginCommandTimeoutDefaultMs
        return max(
            CollectorsConstants.pluginCommandTimeoutMinMs,
            min(raw, CollectorsConstants.pluginCommandTimeoutMaxMs)
        )
    }

    /// 将强类型配置字典按稳定键序序列化为 UTF-8 JSON 文本供 SQLite 持久化。
    private func encodeConfigObject(_ config: JSONObject) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(config)
        guard let text = String(data: data, encoding: .utf8) else {
            throw SmartDesktopError.internalError("Failed encoding plugin config JSON")
        }
        return text
    }
}

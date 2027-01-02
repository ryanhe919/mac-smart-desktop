// 扩展 BridgeRouter 在单一信任边界路由 plugin.invokeCommand、plugin.updateConfig、plugin.getLogs 与 plugin.rollback。
import Foundation
import SmartDesktopCore

/// 为 BridgeRouter 扩展四条 v2 Rust 插件双向指令调用、配置热更新、日志查询与版本回滚 RPC 处理器。
extension BridgeRouter {
    /// 异步处理 plugin.invokeCommand 请求，在唯一边界校验组件绑定与指令白名单后派发给插件宿主。
    func dispatchPluginInvokeCommandRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchPluginRequest(
            request,
            startMs: startMs,
            decode: decodeAndValidateInvokeCommandParams
        ) { [weak self] host, params in
            guard let self else {
                throw SmartDesktopError.internalError("BridgeRouter deallocated")
            }
            let pluginId = try resolveAuthorizedPluginId(for: params.widgetId, command: params.command)
            let result = try await host.invokeCommand(
                pluginId: pluginId,
                command: params.command,
                params: params.params ?? [:],
                timeoutMs: params.timeoutMs
            )
            performHapticFeedback(.generic)
            return result
        }
    }

    /// 异步处理 plugin.updateConfig 请求，持久化配置并在运行中热推送至插件后同步快照与事件。
    func dispatchPluginUpdateConfigRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchPluginRequest(
            request,
            startMs: startMs,
            decode: decodeAndValidateUpdateConfigParams
        ) { [weak self] host, params in
            let plugin = try await host.updatePluginConfig(
                id: params.pluginId,
                config: params.config,
                intervalMs: params.intervalMs
            )
            let allPlugins = await host.listPlugins()
            let toolchain = await host.currentToolchainStatus()
            guard let self else {
                throw SmartDesktopError.internalError("BridgeRouter deallocated")
            }
            if let payload = store.updatePluginStateIfChanged(plugins: allPlugins, rustToolchain: toolchain) {
                pushPluginStateChanged(payload)
            }
            performHapticFeedback(.generic)
            return PluginUpdateConfigResult(plugin: plugin, snapshot: store.currentSnapshot())
        }
    }

    /// 异步处理 plugin.getLogs 请求并返回目标插件最近脱敏运行日志行与截断标记。
    func dispatchPluginGetLogsRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchPluginRequest(
            request,
            startMs: startMs,
            decode: decodeAndValidateGetLogsParams
        ) { host, params in
            let limit = params.limit ?? CoreConstants.pluginLogsDefaultLimit
            return try await host.getPluginLogs(id: params.pluginId, limit: limit)
        }
    }

    /// 异步处理 plugin.rollback 请求，零编译原子回滚目标快照并同步插件状态与权威快照。
    func dispatchPluginRollbackRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchPluginRequest(
            request,
            startMs: startMs,
            decode: decodeAndValidateRollbackParams
        ) { [weak self] host, params in
            let plugin = try await host.rollbackPlugin(id: params.pluginId, snapshotId: params.snapshotId)
            let allPlugins = await host.listPlugins()
            let toolchain = await host.currentToolchainStatus()
            guard let self else {
                throw SmartDesktopError.internalError("BridgeRouter deallocated")
            }
            if let payload = store.updatePluginStateIfChanged(plugins: allPlugins, rustToolchain: toolchain) {
                pushPluginStateChanged(payload)
            }
            performHapticFeedback(.levelChange)
            return PluginRollbackResult(plugin: plugin, snapshot: store.currentSnapshot())
        }
    }

    /// 反查活跃组件权威绑定关系并校验 widget.capabilities.pluginCommands 白名单，未授权一律拒绝。
    private func resolveAuthorizedPluginId(for widgetId: String, command: String) throws -> String {
        guard let widget = store.widget(id: widgetId) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        guard let pluginId = widget.pluginId, PluginSignalTopicValidator.isValidPluginId(pluginId) else {
            throw SmartDesktopError.capabilityDenied("Widget '\(widgetId)' is not bound to a Rust plugin")
        }
        guard widget.capabilities.pluginCommands.contains(command) else {
            throw SmartDesktopError.capabilityDenied(
                "Widget '\(widgetId)' is not authorized to invoke plugin command '\(command)'"
            )
        }
        return pluginId
    }

    /// 在单一信任边界解码并校验 plugin.invokeCommand 的组件标识、指令名与可选超时范围。
    private func decodeAndValidateInvokeCommandParams(_ rawParams: JSONObject?) throws -> PluginInvokeCommandParams {
        let params: PluginInvokeCommandParams = try decodeRequiredParams(rawParams)
        try validateWidgetId(params.widgetId)
        guard PluginSignalTopicValidator.isValidPluginCommandName(params.command) else {
            throw SmartDesktopError.invalidParams("Invalid plugin command name format")
        }
        if let timeoutMs = params.timeoutMs {
            guard timeoutMs >= CoreConstants.pluginCommandMinTimeoutMs,
                  timeoutMs <= CoreConstants.pluginCommandMaxTimeoutMs else {
                throw SmartDesktopError.invalidParams("timeoutMs must be between 500 and 30000")
            }
        }
        return params
    }

    /// 在单一信任边界解码并校验 plugin.updateConfig 的插件标识与可选采样间隔范围。
    private func decodeAndValidateUpdateConfigParams(_ rawParams: JSONObject?) throws -> PluginUpdateConfigParams {
        let params: PluginUpdateConfigParams = try decodeRequiredParams(rawParams)
        try validatePluginId(params.pluginId)
        if let intervalMs = params.intervalMs {
            guard intervalMs >= CoreConstants.pluginMinIntervalMs,
                  intervalMs <= CoreConstants.pluginMaxIntervalMs else {
                throw SmartDesktopError.invalidParams("intervalMs must be between 500 and 3600000")
            }
        }
        return params
    }

    /// 在单一信任边界解码并校验 plugin.getLogs 的插件标识与可选行数限制范围。
    private func decodeAndValidateGetLogsParams(_ rawParams: JSONObject?) throws -> PluginGetLogsParams {
        let params: PluginGetLogsParams = try decodeRequiredParams(rawParams)
        try validatePluginId(params.pluginId)
        if let limit = params.limit {
            guard limit >= CoreConstants.pluginLogsMinLimit, limit <= CoreConstants.pluginLogsMaxLimit else {
                throw SmartDesktopError.invalidParams("limit must be between 1 and 200")
            }
        }
        return params
    }

    /// 在单一信任边界解码并校验 plugin.rollback 的插件标识与可选快照标识长度边界。
    private func decodeAndValidateRollbackParams(_ rawParams: JSONObject?) throws -> PluginRollbackParams {
        let params: PluginRollbackParams = try decodeRequiredParams(rawParams)
        try validatePluginId(params.pluginId)
        if let snapshotId = params.snapshotId {
            guard !snapshotId.isEmpty, snapshotId.count <= CoreConstants.pluginSnapshotIdMaxLength else {
                throw SmartDesktopError.invalidParams("snapshotId length out of bounds")
            }
        }
        return params
    }
}

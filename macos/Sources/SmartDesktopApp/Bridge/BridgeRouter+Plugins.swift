// 扩展 BridgeRouter 在单一信任边界校验并异步路由九条 plugin.* Rust 插件管理与双向交互 RPC 方法。
import Foundation
import SmartDesktopCore

/// 为 BridgeRouter 扩展 Rust 插件生命周期管理与双向交互 RPC 的异步路由能力。
extension BridgeRouter {
    /// 识别并异步分发全部九条 plugin.* RPC 方法，命中时返回 true 避免阻塞主线程。
    func handlePluginMethodAsync(_ request: BridgeRequest, startMs: Int64) -> Bool {
        switch request.method {
        case BridgeMethod.pluginList.rawValue:
            dispatchPluginListRPC(request, startMs: startMs)
            return true
        case BridgeMethod.pluginApprove.rawValue:
            dispatchPluginApproveRPC(request, startMs: startMs)
            return true
        case BridgeMethod.pluginSetEnabled.rawValue:
            dispatchPluginSetEnabledRPC(request, startMs: startMs)
            return true
        case BridgeMethod.pluginRemove.rawValue:
            dispatchPluginRemoveRPC(request, startMs: startMs)
            return true
        case BridgeMethod.pluginScanLocal.rawValue:
            dispatchPluginScanLocalRPC(request, startMs: startMs)
            return true
        case BridgeMethod.pluginInvokeCommand.rawValue:
            dispatchPluginInvokeCommandRPC(request, startMs: startMs)
            return true
        case BridgeMethod.pluginUpdateConfig.rawValue:
            dispatchPluginUpdateConfigRPC(request, startMs: startMs)
            return true
        case BridgeMethod.pluginGetLogs.rawValue:
            dispatchPluginGetLogsRPC(request, startMs: startMs)
            return true
        case BridgeMethod.pluginRollback.rawValue:
            dispatchPluginRollbackRPC(request, startMs: startMs)
            return true
        default:
            return false
        }
    }

    /// 异步处理 plugin.list 请求并返回插件摘要列表与本机 Rust 工具链状态。
    private func dispatchPluginListRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchPluginRequest(
            request,
            startMs: startMs,
            decode: decodeEmptyPluginParams
        ) { host, _ in
            let plugins = await host.listPlugins()
            let toolchain = await host.currentToolchainStatus()
            return PluginListResult(plugins: plugins, rustToolchain: toolchain)
        }
    }

    /// 异步处理 plugin.approve 请求，核验哈希批准启动并同步权威状态快照与状态事件。
    private func dispatchPluginApproveRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchPluginRequest(
            request,
            startMs: startMs,
            decode: decodeAndValidateApproveParams
        ) { [weak self] host, params in
            let plugin = try await host.approvePlugin(id: params.pluginId)
            let allPlugins = await host.listPlugins()
            let toolchain = await host.currentToolchainStatus()
            guard let self else {
                throw SmartDesktopError.internalError("BridgeRouter deallocated")
            }
            if let payload = store.updatePluginStateIfChanged(plugins: allPlugins, rustToolchain: toolchain) {
                pushPluginStateChanged(payload)
            }
            performHapticFeedback(.levelChange)
            return PluginApproveResult(plugin: plugin, snapshot: store.currentSnapshot())
        }
    }

    /// 异步处理 plugin.setEnabled 请求，切换已批准插件启停并同步快照与状态事件。
    private func dispatchPluginSetEnabledRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchPluginRequest(
            request,
            startMs: startMs,
            decode: decodeAndValidateSetEnabledParams
        ) { [weak self] host, params in
            let plugin = try await host.setPluginEnabled(id: params.pluginId, enabled: params.enabled)
            let allPlugins = await host.listPlugins()
            let toolchain = await host.currentToolchainStatus()
            guard let self else {
                throw SmartDesktopError.internalError("BridgeRouter deallocated")
            }
            if let payload = store.updatePluginStateIfChanged(plugins: allPlugins, rustToolchain: toolchain) {
                pushPluginStateChanged(payload)
            }
            performHapticFeedback(.generic)
            return PluginSetEnabledResult(plugin: plugin, snapshot: store.currentSnapshot())
        }
    }

    /// 异步处理 plugin.remove 请求，停止并删除插件，先清理绑定组件再按需广播最新权威状态。
    private func dispatchPluginRemoveRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchPluginRequest(
            request,
            startMs: startMs,
            decode: decodeAndValidateRemoveParams
        ) { [weak self] host, params in
            try await host.removePlugin(id: params.pluginId)
            let allPlugins = await host.listPlugins()
            let toolchain = await host.currentToolchainStatus()
            guard let self else {
                throw SmartDesktopError.internalError("BridgeRouter deallocated")
            }
            let hadPlugin = store.currentSnapshot().plugins.contains { $0.id == params.pluginId }
            _ = try store.removePluginData(pluginId: params.pluginId, removeBoundWidgets: true)
            let changedPayload = store.updatePluginStateIfChanged(plugins: allPlugins, rustToolchain: toolchain)
            let snapshot = store.currentSnapshot()
            if let payload = changedPayload ?? (hadPlugin ? PluginStateChangedPayload(plugins: allPlugins, rustToolchain: toolchain) : nil) {
                pushPluginStateChanged(payload)
            }
            performHapticFeedback(.generic)
            return PluginRemoveResult(snapshot: snapshot)
        }
    }

    /// 异步处理 plugin.scanLocal 请求，重新探测工具链与本地插件目录并按需广播权威状态。
    private func dispatchPluginScanLocalRPC(_ request: BridgeRequest, startMs: Int64) {
        dispatchPluginRequest(
            request,
            startMs: startMs,
            decode: decodeEmptyPluginParams
        ) { [weak self] host, _ in
            let scan = await host.scanLocalPlugins()
            guard let self else {
                throw SmartDesktopError.internalError("BridgeRouter deallocated")
            }
            if let payload = store.updatePluginStateIfChanged(plugins: scan.plugins, rustToolchain: scan.toolchain) {
                pushPluginStateChanged(payload)
            }
            let snapshot = store.currentSnapshot()
            return PluginScanLocalResult(
                plugins: scan.plugins,
                rustToolchain: scan.toolchain,
                snapshot: snapshot
            )
        }
    }

    /// 在单一信任边界解码插件 RPC 参数、校验宿主可用性并启动异步执行协程。
    func dispatchPluginRequest<Params: Sendable, ResultPayload: Encodable & Sendable>(
        _ request: BridgeRequest,
        startMs: Int64,
        decode: (JSONObject?) throws -> Params,
        execute: @escaping @MainActor (any RustPluginHosting, Params) async throws -> ResultPayload
    ) {
        let params: Params
        do {
            params = try decode(request.params)
        } catch let domainError as SmartDesktopError {
            sendError(id: request.id, error: domainError.bridgeError, methodName: request.method, startMs: startMs)
            return
        } catch {
            let invalid = SmartDesktopError.invalidParams("Invalid plugin RPC params").bridgeError
            sendError(id: request.id, error: invalid, methodName: request.method, startMs: startMs)
            return
        }
        guard let host = pluginHost else {
            let unavailable = SmartDesktopError.internalError(AppConstants.bridgePluginHostUnavailableMessage)
            sendError(id: request.id, error: unavailable.bridgeError, methodName: request.method, startMs: startMs)
            return
        }
        runPluginTask(
            requestId: request.id,
            methodName: request.method,
            startMs: startMs,
            host: host,
            params: params,
            execute: execute
        )
    }

    /// 在主线程异步协程中执行插件管理操作并回写成功或标准领域错误响应封包。
    private func runPluginTask<Params: Sendable, ResultPayload: Encodable & Sendable>(
        requestId: String,
        methodName: String,
        startMs: Int64,
        host: any RustPluginHosting,
        params: Params,
        execute: @escaping @MainActor (any RustPluginHosting, Params) async throws -> ResultPayload
    ) {
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                let result = try await execute(host, params)
                sendSuccess(id: requestId, payload: result, methodName: methodName, startMs: startMs)
            } catch let domainError as SmartDesktopError {
                sendError(id: requestId, error: domainError.bridgeError, methodName: methodName, startMs: startMs)
            } catch {
                let fallback = SmartDesktopError.internalError("Plugin request failed")
                sendError(id: requestId, error: fallback.bridgeError, methodName: methodName, startMs: startMs)
            }
        }
    }

    /// 在单一信任边界校验空参数插件 RPC 请求并返回空参数占位对象。
    private func decodeEmptyPluginParams(_ rawParams: JSONObject?) throws -> EmptyObject {
        try validateEmptyParams(rawParams)
        return EmptyObject()
    }

    /// 在单一信任边界解码并校验 plugin.approve 的插件标识格式。
    private func decodeAndValidateApproveParams(_ rawParams: JSONObject?) throws -> PluginApproveParams {
        let params: PluginApproveParams = try decodeRequiredParams(rawParams)
        try validatePluginId(params.pluginId)
        return params
    }

    /// 在单一信任边界解码并校验 plugin.setEnabled 的插件标识格式。
    private func decodeAndValidateSetEnabledParams(_ rawParams: JSONObject?) throws -> PluginSetEnabledParams {
        let params: PluginSetEnabledParams = try decodeRequiredParams(rawParams)
        try validatePluginId(params.pluginId)
        return params
    }

    /// 在单一信任边界解码并校验 plugin.remove 的插件标识格式。
    private func decodeAndValidateRemoveParams(_ rawParams: JSONObject?) throws -> PluginRemoveParams {
        let params: PluginRemoveParams = try decodeRequiredParams(rawParams)
        try validatePluginId(params.pluginId)
        return params
    }

    /// 校验插件唯一标识是否严格满足小写标识符正则契约。
    func validatePluginId(_ pluginId: String) throws {
        guard PluginSignalTopicValidator.isValidPluginId(pluginId) else {
            throw SmartDesktopError.invalidParams("Invalid pluginId format")
        }
    }
}

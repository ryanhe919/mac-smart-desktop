// 实现 BridgeRouter 面向画布控制、组件生命周期、信号刷新与受控安全动作的 RPC 处理器。
import Foundation
import SmartDesktopActions
import SmartDesktopCollectors
import SmartDesktopCore

/// 为 BridgeRouter 扩展各类跨端 RPC 方法的分发与具体业务处理逻辑。
extension BridgeRouter {
    /// 匹配并处理画布生命周期、热区同步、HUD 退出与信号刷新类请求，命中时返回 true。
    func routeCanvasOrSignal(_ request: BridgeRequest, startMs: Int64) throws -> Bool {
        switch request.method {
        case BridgeMethod.canvasReady.rawValue:
            try handleCanvasReady(request, startMs: startMs)
        case BridgeMethod.canvasUpdateHitRegions.rawValue:
            try handleUpdateHitRegions(request, startMs: startMs)
        case BridgeMethod.canvasEnterHUD.rawValue:
            try handleEnterHUD(request, startMs: startMs)
        case BridgeMethod.canvasDismissHUD.rawValue:
            try handleDismissHUD(request, startMs: startMs)
        case BridgeMethod.canvasClearPlannerStatus.rawValue:
            try handleClearPlannerStatus(request, startMs: startMs)
        case BridgeMethod.canvasReportLog.rawValue:
            try handleCanvasReportLog(request, startMs: startMs)
        case BridgeMethod.signalRefresh.rawValue:
            try handleSignalRefresh(request, startMs: startMs)
        default:
            return false
        }
        return true
    }

    /// 匹配并处理组件锁定、位置、私有状态、归档恢复删除与受控安全动作请求，命中时返回 true。
    func routeWidgetOrAction(_ request: BridgeRequest, startMs: Int64) throws -> Bool {
        switch request.method {
        case BridgeMethod.widgetSetLocked.rawValue:
            try handleSetLocked(request, startMs: startMs)
        case BridgeMethod.widgetUpdatePlacement.rawValue:
            try handleUpdatePlacement(request, startMs: startMs)
        case BridgeMethod.widgetUpdateState.rawValue:
            try handleUpdateState(request, startMs: startMs)
        case BridgeMethod.widgetArchive.rawValue:
            try handleArchiveWidget(request, startMs: startMs)
        case BridgeMethod.widgetRestore.rawValue:
            try handleRestoreWidget(request, startMs: startMs)
        case BridgeMethod.widgetDelete.rawValue:
            try handleDeleteWidget(request, startMs: startMs)
        case BridgeMethod.actionInvoke.rawValue:
            try handleActionInvoke(request, startMs: startMs)
        case BridgeMethod.presetExportWidgets.rawValue:
            try handlePresetExportWidgets(request, startMs: startMs)
        default:
            return false
        }
        return true
    }

    /// 校验入参并在异步任务中执行一句话组件生成或微调，全程不阻塞主线程。
    func handleSubmitPromptAsync(_ request: BridgeRequest, startMs: Int64) {
        let params: WidgetSubmitPromptParams
        do {
            params = try decodeAndValidateSubmitPrompt(request.params)
        } catch let domainError as SmartDesktopError {
            sendError(id: request.id, error: domainError.bridgeError, methodName: request.method, startMs: startMs)
            return
        } catch {
            let invalid = SmartDesktopError.invalidParams("Invalid params").bridgeError
            sendError(id: request.id, error: invalid, methodName: request.method, startMs: startMs)
            return
        }
        guard let handler = promptHandler else {
            let unavailable = SmartDesktopError.llmUnavailable(AppConstants.bridgeLLMUnavailableMessage)
            sendError(id: request.id, error: unavailable.bridgeError, methodName: request.method, startMs: startMs)
            return
        }
        dispatchPromptTask(requestId: request.id, methodName: request.method, startMs: startMs, params: params, handler: handler)
    }

    /// 在主线程异步任务中执行组件生成处理器并推送实时进度与最终响应封包。
    private func dispatchPromptTask(
        requestId: String,
        methodName: String,
        startMs: Int64,
        params: WidgetSubmitPromptParams,
        handler: any WidgetPromptHandling
    ) {
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            do {
                let result = try await handler.handlePrompt(
                    requestId: requestId,
                    params: params
                ) { [weak self] status in
                    self?.pushPlannerStatus(status)
                }
                sendSuccess(id: requestId, payload: result, methodName: methodName, startMs: startMs)
                performHapticFeedback(.levelChange)
            } catch let domainError as SmartDesktopError {
                sendError(id: requestId, error: domainError.bridgeError, methodName: methodName, startMs: startMs)
            } catch {
                let fallback = SmartDesktopError.internalError("Widget generation failed")
                sendError(id: requestId, error: fallback.bridgeError, methodName: methodName, startMs: startMs)
            }
        }
    }

    /// 在单一信任边界解码并校验 widget.submitPrompt 的文本长度与目标组件标识。
    private func decodeAndValidateSubmitPrompt(_ rawParams: JSONObject?) throws -> WidgetSubmitPromptParams {
        let params: WidgetSubmitPromptParams = try decodeRequiredParams(rawParams)
        let trimmed = params.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= CoreConstants.maxPromptLength else {
            throw SmartDesktopError.invalidParams("prompt length must be between 1 and 1000 characters")
        }
        if let targetId = params.targetWidgetId {
            try validateWidgetId(targetId)
        }
        return WidgetSubmitPromptParams(prompt: trimmed, targetWidgetId: params.targetWidgetId)
    }

    /// 处理 canvas.ready 请求、回传当前权威状态快照并触发画布就绪回调。
    private func handleCanvasReady(_ request: BridgeRequest, startMs: Int64) throws {
        try validateEmptyParams(request.params)
        sendSuccess(id: request.id, payload: store.currentSnapshot(), methodName: request.method, startMs: startMs)
        onCanvasReady?()
    }

    /// 处理 canvas.updateHitRegions 请求并更新桌面窗口点击穿透热区与玻璃底座。
    private func handleUpdateHitRegions(_ request: BridgeRequest, startMs: Int64) throws {
        let params: CanvasUpdateHitRegionsParams = try decodeRequiredParams(request.params)
        onUpdateHitRegions?(params.regions, params.isDragging)
        sendSuccess(id: request.id, payload: EmptyObject(), methodName: request.method, startMs: startMs)
    }

    /// 处理 canvas.enterHUD 请求并通知窗口控制器平滑切入 HUD 浮现态。
    private func handleEnterHUD(_ request: BridgeRequest, startMs: Int64) throws {
        try validateEmptyParams(request.params)
        onEnterHUD?()
        sendSuccess(id: request.id, payload: EmptyObject(), methodName: request.method, startMs: startMs)
    }

    /// 处理 canvas.dismissHUD 请求并通知窗口控制器退回桌面层。
    private func handleDismissHUD(_ request: BridgeRequest, startMs: Int64) throws {
        try validateEmptyParams(request.params)
        onDismissHUD?()
        sendSuccess(id: request.id, payload: EmptyObject(), methodName: request.method, startMs: startMs)
    }

    /// 处理 canvas.clearPlannerStatus 请求并重置权威规划器状态为空闲以防旧横幅复活。
    private func handleClearPlannerStatus(_ request: BridgeRequest, startMs: Int64) throws {
        try validateEmptyParams(request.params)
        _ = store.clearPlannerStatus()
        sendSuccess(id: request.id, payload: EmptyObject(), methodName: request.method, startMs: startMs)
    }

    /// 校验并记录画布上报的脱敏运行日志至统一持久化运行日志存储。
    private func handleCanvasReportLog(_ request: BridgeRequest, startMs: Int64) throws {
        let params: CanvasReportLogParams = try decodeRequiredParams(request.params)
        let scope = params.scope.trimmingCharacters(in: .whitespacesAndNewlines)
        let message = params.message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !scope.isEmpty, scope.count <= CoreConstants.appLogMaxCanvasScopeLength else {
            throw SmartDesktopError.invalidParams("scope length must be between 1 and 64 characters")
        }
        guard !message.isEmpty, message.count <= CoreConstants.appLogMaxCanvasMessageLength else {
            throw SmartDesktopError.invalidParams("message length must be between 1 and 1024 characters")
        }
        if let detail = params.detail, detail.count > CoreConstants.appLogMaxCanvasDetailLength {
            throw SmartDesktopError.invalidParams("detail length exceeds 2048 characters")
        }
        AppLogger.record(
            params.level,
            category: .canvas,
            message: "[\(scope)] \(message)",
            detail: params.detail
        )
        sendSuccess(id: request.id, payload: CanvasReportLogResult(recorded: true), methodName: request.method, startMs: startMs)
    }

    /// 处理 signal.refresh 请求，触发采集器刷新并推送最新系统时间信号事件。
    private func handleSignalRefresh(_ request: BridgeRequest, startMs: Int64) throws {
        let params: SignalRefreshParams = try decodeOptionalParams(request.params) ?? SignalRefreshParams()
        if let requested = params.topics, requested.isEmpty {
            throw SmartDesktopError.invalidParams("topics must contain at least one item when provided")
        }
        let shouldRefreshTime = params.topics == nil || (params.topics?.contains(.systemTime) ?? false)
        var refreshed: [SignalTopic] = []
        if shouldRefreshTime {
            let systemTime = store.refreshSystemTime()
            pushSignalUpdated(.systemTime(systemTime))
            refreshed.append(.systemTime)
        }
        if let onRefreshSignals {
            for topic in onRefreshSignals(params.topics) where !refreshed.contains(topic) {
                refreshed.append(topic)
            }
        }
        sendSuccess(
            id: request.id,
            payload: SignalRefreshResult(refreshedTopics: refreshed),
            methodName: request.method,
            startMs: startMs
        )
    }

    /// 处理 widget.setLocked 请求并回写组件锁定状态。
    private func handleSetLocked(_ request: BridgeRequest, startMs: Int64) throws {
        let params: WidgetSetLockedParams = try decodeRequiredParams(request.params)
        try validateWidgetId(params.widgetId)
        let updated = try store.setLocked(widgetId: params.widgetId, locked: params.locked)
        sendSuccess(id: request.id, payload: WidgetMutationResult(widget: updated), methodName: request.method, startMs: startMs)
        performHapticFeedback(.generic)
    }

    /// 处理 widget.updatePlacement 请求，先回传 RPC 响应，仅在邻居发生局部重排让位时再推送全量快照。
    private func handleUpdatePlacement(_ request: BridgeRequest, startMs: Int64) throws {
        let params: WidgetUpdatePlacementParams = try decodeRequiredParams(request.params)
        try validateWidgetId(params.widgetId)
        let beforeWidgets = store.currentSnapshot().widgets
        let updated = try store.updatePlacement(
            widgetId: params.widgetId,
            grid: params.grid,
            locked: params.locked
        )
        sendSuccess(id: request.id, payload: WidgetMutationResult(widget: updated), methodName: request.method, startMs: startMs)
        let afterSnapshot = store.currentSnapshot()
        if Self.didReflowSiblingWidgets(
            before: beforeWidgets,
            after: afterSnapshot.widgets,
            excluding: params.widgetId
        ) {
            pushStateSnapshot(afterSnapshot)
        }
        performHapticFeedback(.alignment)
    }

    /// 比较拖拽或调位前后除目标组件外其余活跃组件的网格位置是否发生局部重排让位。
    private static func didReflowSiblingWidgets(
        before: [WidgetInstance],
        after: [WidgetInstance],
        excluding widgetId: String
    ) -> Bool {
        if let fastResult = sameOrderSiblingReflow(before: before, after: after, excluding: widgetId) {
            return fastResult
        }
        let beforeRects = Dictionary(
            uniqueKeysWithValues: before.filter { $0.id != widgetId }.map { ($0.id, $0.grid) }
        )
        let afterRects = Dictionary(
            uniqueKeysWithValues: after.filter { $0.id != widgetId }.map { ($0.id, $0.grid) }
        )
        return beforeRects != afterRects
    }

    /// 在组件序列顺序未变时以零字典分配的线性扫描判定邻居组件是否发生网格位移。
    private static func sameOrderSiblingReflow(
        before: [WidgetInstance],
        after: [WidgetInstance],
        excluding widgetId: String
    ) -> Bool? {
        guard before.count == after.count else {
            return nil
        }
        for idx in before.indices {
            guard before[idx].id == after[idx].id else {
                return nil
            }
            if before[idx].id != widgetId, before[idx].grid != after[idx].grid {
                return true
            }
        }
        return false
    }

    /// 处理 widget.updateState 请求并校验存储权限后回写组件私有状态。
    private func handleUpdateState(_ request: BridgeRequest, startMs: Int64) throws {
        let params: WidgetUpdateStateParams = try decodeRequiredParams(request.params)
        try validateWidgetId(params.widgetId)
        let result = try store.updateState(widgetId: params.widgetId, state: params.state)
        sendSuccess(id: request.id, payload: result, methodName: request.method, startMs: startMs)
    }

    /// 处理 widget.archive 请求并将目标组件收纳至历史抽屉，同时异步清理无引用孤儿插件。
    private func handleArchiveWidget(_ request: BridgeRequest, startMs: Int64) throws {
        let params: WidgetArchiveParams = try decodeRequiredParams(request.params)
        try validateWidgetId(params.widgetId)
        let snapshot = try store.archiveWidget(widgetId: params.widgetId)
        scheduleOrphanPluginCleanup(using: snapshot)
        sendSuccess(id: request.id, payload: WidgetArchiveResult(snapshot: snapshot), methodName: request.method, startMs: startMs)
        performHapticFeedback(.generic)
    }

    /// 处理 widget.restore 请求并将历史抽屉组件按目标锁定状态恢复至桌面。
    private func handleRestoreWidget(_ request: BridgeRequest, startMs: Int64) throws {
        let params: WidgetRestoreParams = try decodeRequiredParams(request.params)
        try validateWidgetId(params.widgetId)
        let snapshot = try store.restoreWidget(widgetId: params.widgetId, locked: params.locked)
        sendSuccess(
            id: request.id,
            payload: WidgetRestoreResult(widgetId: params.widgetId, snapshot: snapshot),
            methodName: request.method,
            startMs: startMs
        )
        performHapticFeedback(.generic)
    }

    /// 处理 widget.delete 请求并永久删除指定组件，同时异步清理孤儿插件与背景图资产。
    private func handleDeleteWidget(_ request: BridgeRequest, startMs: Int64) throws {
        let params: WidgetDeleteParams = try decodeRequiredParams(request.params)
        try validateWidgetId(params.widgetId)
        let snapshot = try store.deleteWidget(widgetId: params.widgetId)
        scheduleOrphanPluginCleanup(using: snapshot)
        scheduleOrphanAssetCleanup()
        sendSuccess(id: request.id, payload: WidgetDeleteResult(snapshot: snapshot), methodName: request.method, startMs: startMs)
    }

    /// 汇总剩余活跃与归档组件引用的插件标识集合并异步暂停无引用的 AI 生成孤儿插件。
    private func scheduleOrphanPluginCleanup(using snapshot: StateSnapshot) {
        guard let concreteHost = pluginHost as? RustPluginHost else {
            return
        }
        let referencedIds = Set((snapshot.widgets + snapshot.archivedWidgets).compactMap(\.pluginId))
        Task {
            _ = await concreteHost.pauseOrphanPluginsIfNeeded(referencedPluginIds: referencedIds)
        }
    }

    /// 在唯一信任边界校验组件动作白名单与路径协议守卫后执行原生安全动作。
    private func handleActionInvoke(_ request: BridgeRequest, startMs: Int64) throws {
        let params: ActionInvokeParams = try decodeRequiredParams(request.params)
        try validateWidgetId(params.widgetId)
        do {
            let capabilities = try store.capabilities(for: params.widgetId)
            let validated = try actionGuard.validate(action: params.action, capabilities: capabilities)
            try actionExecutor.execute(validated)
        } catch let domainError as SmartDesktopError {
            AppLogger.error(
                category: .actions,
                "Action '\(params.action.actionType.rawValue)' failed for widget '\(params.widgetId)'",
                detail: domainError.userMessage
            )
            throw domainError
        } catch {
            AppLogger.error(
                category: .actions,
                "Action '\(params.action.actionType.rawValue)' threw unexpected error",
                detail: error.localizedDescription
            )
            throw error
        }
        onActionExecuted?(params.widgetId, params.action)
        sendSuccess(id: request.id, payload: ActionInvokeResult(), methodName: request.method, startMs: startMs)
        performHapticFeedback(.generic)
    }

    /// 在单一信任边界校验可选导出组件标识集合后回调打开原生方案导出弹窗。
    private func handlePresetExportWidgets(_ request: BridgeRequest, startMs: Int64) throws {
        if let rawParams = request.params {
            for (key, value) in rawParams {
                guard key == AppConstants.presetBridgeExportWidgetIdsKey else {
                    throw SmartDesktopError.invalidParams("Unknown parameter '\(key)' for preset.exportWidgets")
                }
                if case .null = value {
                    throw SmartDesktopError.invalidParams("widgetIds must be an array of strings, not null")
                }
            }
        }
        let params = try decodeOptionalParams(request.params) ?? PresetExportWidgetsParams()
        if let widgetIds = params.widgetIds {
            guard widgetIds.count >= CoreConstants.presetMinWidgetsCount,
                  widgetIds.count <= CoreConstants.presetMaxWidgetsCount else {
                throw SmartDesktopError.invalidParams("widgetIds must contain between 1 and 64 items")
            }
            var seen: Set<String> = []
            for widgetId in widgetIds {
                try validateWidgetId(widgetId)
                guard seen.insert(widgetId).inserted else {
                    throw SmartDesktopError.invalidParams("widgetIds must not contain duplicates")
                }
            }
        }
        guard let handler = onExportPresetWidgets else {
            throw SmartDesktopError.internalError(AppConstants.presetBridgeExportUnavailableMessage)
        }
        handler(params.widgetIds)
        sendSuccess(id: request.id, payload: PresetExportWidgetsResult(opened: true), methodName: request.method, startMs: startMs)
    }

    /// 读取当前主题减弱动效开关并按档位触发原生触控板微震反馈。
    func performHapticFeedback(_ kind: NativeHapticKind) {
        NativeHapticFeedback.perform(kind, reducedMotion: store.currentSnapshot().theme.reducedMotion)
    }
}

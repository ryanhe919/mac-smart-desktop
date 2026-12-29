// 作为唯一信任边界解码校验 Web 入站 RPC 请求并向画布推送强类型响应与事件。
import Foundation
import OSLog
import SmartDesktopCore
import WebKit

/// 抽象向 Web 画布投递已序列化 Bridge JSON 字符串的传输出口。
@MainActor
public protocol BridgeMessageSink: AnyObject {
    /// 将序列化后的响应或事件 JSON 投递到画布运行环境。
    func sendBridgeJSON(_ json: String)
}

/// 负责在单一边界校验并路由 M0 阶段双向 Bridge RPC 与事件推送。
@MainActor
public final class BridgeRouter: NSObject, WKScriptMessageHandler {
    public weak var messageSink: (any BridgeMessageSink)?
    public var onUpdateHitRegions: (([HitRegion], Bool) -> Void)?
    public var onDismissHUD: (() -> Void)?

    private let store: M0SnapshotStore
    private let nowProvider: @Sendable () -> Date
    private let logger = AppLogger.logger(for: .bridge)
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    /// 使用 M0 状态存储与可注入时钟初始化双向 Bridge 路由器。
    public init(store: M0SnapshotStore, nowProvider: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.nowProvider = nowProvider
        super.init()
    }

    /// 接收 WKWebView 发来的脚本消息并交由统一 JSON 边界入口处理。
    public func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let rawJSON = message.body as? String else {
            logger.warning("Dropped non-string bridge script message")
            return
        }
        handleIncomingJSON(rawJSON)
    }

    /// 在唯一信任边界解码校验入站请求 JSON、分发业务并回写响应封包。
    public func handleIncomingJSON(_ rawJSON: String) {
        guard let data = rawJSON.data(using: .utf8) else {
            logger.warning("Dropped non-UTF8 bridge message")
            return
        }
        let request: BridgeRequest
        do {
            request = try decoder.decode(BridgeRequest.self, from: data)
        } catch {
            logger.warning("Rejected invalid bridge request: \(error.localizedDescription, privacy: .public)")
            if let fallbackId = extractRequestId(from: data) {
                let errorPayload = SmartDesktopError.invalidParams("Invalid request envelope").bridgeError
                sendResponse(.failure(id: fallbackId, error: errorPayload))
            }
            return
        }
        let response = route(request)
        sendResponse(response)
    }

    /// 向画布推送全量桌面状态快照事件。
    public func pushStateSnapshot(_ snapshot: StateSnapshot) {
        sendEvent(topic: .stateSnapshot, payload: snapshot)
    }

    /// 向画布推送单主题增量本地信号更新事件。
    public func pushSignalUpdated(_ payload: SignalUpdatedPayload) {
        sendEvent(topic: .signalUpdated, payload: payload)
    }

    /// 向画布推送窗口双态模式切换事件。
    public func pushWindowModeChanged(_ mode: WindowMode) {
        sendEvent(topic: .windowModeChanged, payload: WindowModeChangedPayload(mode: mode))
    }

    /// 向画布推送系统外观、强调色与壁纸亮度更新事件。
    public func pushThemeUpdated(_ theme: ThemeState) {
        sendEvent(topic: .themeUpdated, payload: theme)
    }

    /// 向画布推送规划器执行进度状态事件。
    public func pushPlannerStatus(_ status: PlannerStatusPayload) {
        sendEvent(topic: .plannerStatus, payload: status)
    }

    /// 对 JSON 字符串转义 U+2028 与 U+2029 后生成安全的前端接收调用脚本。
    public static func makeDispatchScript(forJSON json: String) -> String {
        let escaped = json
            .replacingOccurrences(of: AppConstants.jsLineSeparator, with: AppConstants.jsEscapedLineSeparator)
            .replacingOccurrences(of: AppConstants.jsParagraphSeparator, with: AppConstants.jsEscapedParagraphSeparator)
        return "\(CoreConstants.bridgeReceiveFunction)(\(escaped))"
    }

    /// 按方法名分发已校验的 Bridge 请求并捕获领域错误转换为标准失败响应。
    private func route(_ request: BridgeRequest) -> BridgeResponse {
        do {
            switch request.method {
            case BridgeMethod.canvasReady.rawValue:
                return try handleCanvasReady(request)
            case BridgeMethod.canvasUpdateHitRegions.rawValue:
                return try handleUpdateHitRegions(request)
            case BridgeMethod.canvasDismissHUD.rawValue:
                return try handleDismissHUD(request)
            case BridgeMethod.widgetSetLocked.rawValue:
                return try handleSetLocked(request)
            case BridgeMethod.widgetUpdatePlacement.rawValue:
                return try handleUpdatePlacement(request)
            case BridgeMethod.signalRefresh.rawValue:
                return try handleSignalRefresh(request)
            default:
                let error = SmartDesktopError.unknownMethod("Method '\(request.method)' is not supported in M0")
                return .failure(id: request.id, error: error.bridgeError)
            }
        } catch let domainError as SmartDesktopError {
            return .failure(id: request.id, error: domainError.bridgeError)
        } catch {
            let reason = error.localizedDescription
            logger.error("Bridge request '\(request.method, privacy: .public)' failed: \(reason, privacy: .public)")
            let fallback = SmartDesktopError.internalError("Internal bridge failure")
            return .failure(id: request.id, error: fallback.bridgeError)
        }
    }

    /// 处理 canvas.ready 请求并返回当前权威状态快照。
    private func handleCanvasReady(_ request: BridgeRequest) throws -> BridgeResponse {
        try validateEmptyParams(request.params)
        return try .success(id: request.id, payload: store.currentSnapshot())
    }

    /// 处理 canvas.updateHitRegions 请求并更新桌面窗口点击穿透热区。
    private func handleUpdateHitRegions(_ request: BridgeRequest) throws -> BridgeResponse {
        let params: CanvasUpdateHitRegionsParams = try decodeRequiredParams(request.params)
        onUpdateHitRegions?(params.regions, params.isDragging)
        return try .success(id: request.id, payload: EmptyObject())
    }

    /// 处理 canvas.dismissHUD 请求并通知窗口控制器退回桌面层。
    private func handleDismissHUD(_ request: BridgeRequest) throws -> BridgeResponse {
        try validateEmptyParams(request.params)
        onDismissHUD?()
        return try .success(id: request.id, payload: EmptyObject())
    }

    /// 处理 widget.setLocked 请求并回写组件锁定状态。
    private func handleSetLocked(_ request: BridgeRequest) throws -> BridgeResponse {
        let params: WidgetSetLockedParams = try decodeRequiredParams(request.params)
        guard !params.widgetId.isEmpty else {
            throw SmartDesktopError.invalidParams("widgetId must not be empty")
        }
        let updated = try store.setLocked(widgetId: params.widgetId, locked: params.locked)
        return try .success(id: request.id, payload: WidgetMutationResult(widget: updated))
    }

    /// 处理 widget.updatePlacement 请求并回写组件网格位置与锁定状态。
    private func handleUpdatePlacement(_ request: BridgeRequest) throws -> BridgeResponse {
        let params: WidgetUpdatePlacementParams = try decodeRequiredParams(request.params)
        guard !params.widgetId.isEmpty else {
            throw SmartDesktopError.invalidParams("widgetId must not be empty")
        }
        let updated = try store.updatePlacement(
            widgetId: params.widgetId,
            grid: params.grid,
            locked: params.locked
        )
        return try .success(id: request.id, payload: WidgetMutationResult(widget: updated))
    }

    /// 处理 signal.refresh 请求并刷新系统时间信号后同步增量事件。
    private func handleSignalRefresh(_ request: BridgeRequest) throws -> BridgeResponse {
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
        return try .success(id: request.id, payload: SignalRefreshResult(refreshedTopics: refreshed))
    }

    /// 校验无参 RPC 方法未携带多余非空参数字段。
    private func validateEmptyParams(_ params: JSONObject?) throws {
        if let params, !params.isEmpty {
            throw SmartDesktopError.invalidParams("Method does not accept parameters")
        }
    }

    /// 将必填的请求参数对象解码为目标强类型参数模型。
    private func decodeRequiredParams<T: Decodable>(_ params: JSONObject?) throws -> T {
        guard let params else {
            throw SmartDesktopError.invalidParams("Missing required params object")
        }
        do {
            return try JSONValue.decodeObject(T.self, from: params)
        } catch {
            throw SmartDesktopError.invalidParams("Invalid method params")
        }
    }

    /// 将可选的请求参数对象解码为目标强类型参数模型。
    private func decodeOptionalParams<T: Decodable>(_ params: JSONObject?) throws -> T? {
        guard let params else {
            return nil
        }
        do {
            return try JSONValue.decodeObject(T.self, from: params)
        } catch {
            throw SmartDesktopError.invalidParams("Invalid method params")
        }
    }

    /// 序列化并向消息出口投递单条 Bridge 响应封包。
    private func sendResponse(_ response: BridgeResponse) {
        encodeAndDispatch(response)
    }

    /// 封装时间戳并向消息出口投递单条强类型 Bridge 事件封包。
    private func sendEvent<T: Encodable>(topic: BridgeEventTopic, payload: T) {
        let ts = max(0, Int64((nowProvider().timeIntervalSince1970 * CoreConstants.millisecondsPerSecond).rounded()))
        do {
            let event = try BridgeEvent.make(topic: topic, payload: payload, ts: ts)
            encodeAndDispatch(event)
        } catch {
            let reason = error.localizedDescription
            let topicName = topic.rawValue
            logger.error("Failed encoding event '\(topicName, privacy: .public)': \(reason, privacy: .public)")
        }
    }

    /// 将可编码封包序列化为 UTF-8 JSON 字符串并交给消息出口发送。
    private func encodeAndDispatch<T: Encodable>(_ envelope: T) {
        do {
            let data = try encoder.encode(envelope)
            guard let json = String(data: data, encoding: .utf8) else {
                logger.error("Failed converting encoded bridge envelope to UTF-8")
                return
            }
            messageSink?.sendBridgeJSON(json)
        } catch {
            logger.error("Failed encoding bridge envelope: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 尝试从格式受损的请求 JSON 中提取请求标识以便返回关联错误响应。
    private func extractRequestId(from data: Data) -> String? {
        guard let partial = try? decoder.decode(PartialBridgeRequestId.self, from: data),
              !partial.id.isEmpty,
              partial.id.count <= CoreConstants.maxRequestIdLength else {
            return nil
        }
        return partial.id
    }
}

/// 仅用于从格式受损的入站封包中尽力提取关联请求标识的轻量解码结构。
private struct PartialBridgeRequestId: Decodable {
    let id: String
}

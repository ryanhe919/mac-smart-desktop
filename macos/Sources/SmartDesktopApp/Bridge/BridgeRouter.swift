// 作为唯一信任边界解码校验 Web 入站 RPC 请求并向画布推送强类型响应与事件。
import Foundation
import OSLog
import SmartDesktopActions
import SmartDesktopCore
import SmartDesktopLLM
import WebKit

/// 抽象向 Web 画布投递已序列化 Bridge JSON 字符串的传输出口。
@MainActor
public protocol BridgeMessageSink: AnyObject {
    /// 将序列化后的响应或事件 JSON 投递到画布运行环境。
    func sendBridgeJSON(_ json: String)
}

/// 负责在单一边界校验并路由双向 Bridge RPC、安全动作与事件推送。
@MainActor
public final class BridgeRouter: NSObject, WKScriptMessageHandler {
    public weak var messageSink: (any BridgeMessageSink)?
    public var onUpdateHitRegions: (([HitRegion], Bool) -> Void)?
    public var onEnterHUD: (() -> Void)?
    public var onDismissHUD: (() -> Void)?
    public var onCanvasReady: (() -> Void)?
    public var onRestoreCanvasFocus: (() -> Void)?
    public var onRefreshSignals: (([SignalTopic]?) -> [SignalTopic])?
    public var onActionExecuted: ((String, SafeAction) -> Void)?
    public var onExportPresetWidgets: (([String]?) -> Void)?
    public var promptHandler: (any WidgetPromptHandling)?
    public var assistantHandler: (any DesktopAssistantHandling)?
    public var pluginHost: (any RustPluginHosting)?
    public var assetStore: (any WidgetAssetStoring)?
    public var llmGateway: LLMGateway?
    public var extraReferencedAssetRefsProvider: (@Sendable () async -> Set<String>)?
    public var diagnosticsRecorder: DiagnosticsRecorder?

    let store: any SnapshotStoring
    var actionGuard: ActionPathGuard
    let actionExecutor: any SafeActionExecuting
    private let nowProvider: @Sendable () -> Date
    private let logger = AppLogger.logger(for: .bridge)
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    /// 使用状态存储、安全动作守卫与执行器、提示词与对话助手处理器、插件宿主、资产库、生图网关、时钟与诊断记录器初始化路由器。
    public init(
        store: any SnapshotStoring,
        actionGuard: ActionPathGuard = ActionPathGuard(),
        actionExecutor: any SafeActionExecuting = SafeActionExecutor(),
        promptHandler: (any WidgetPromptHandling)? = nil,
        assistantHandler: (any DesktopAssistantHandling)? = nil,
        pluginHost: (any RustPluginHosting)? = nil,
        assetStore: (any WidgetAssetStoring)? = nil,
        llmGateway: LLMGateway? = nil,
        extraReferencedAssetRefsProvider: (@Sendable () async -> Set<String>)? = nil,
        nowProvider: @escaping @Sendable () -> Date = Date.init,
        diagnosticsRecorder: DiagnosticsRecorder? = nil
    ) {
        self.store = store
        self.actionGuard = actionGuard
        self.actionExecutor = actionExecutor
        self.promptHandler = promptHandler
        self.assistantHandler = assistantHandler
        self.pluginHost = pluginHost
        self.assetStore = assetStore
        self.llmGateway = llmGateway
        self.extraReferencedAssetRefsProvider = extraReferencedAssetRefsProvider
        self.nowProvider = nowProvider
        self.diagnosticsRecorder = diagnosticsRecorder
        super.init()
    }

    /// 动态替换路径守卫实例以实时同步用户最新授权的工作区与收件目录边界。
    public func updateActionGuard(_ guardChecker: ActionPathGuard) {
        actionGuard = guardChecker
    }

    /// 接收 WKWebView 发来的脚本消息并交由统一 JSON 边界入口处理。
    public func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let rawJSON = message.body as? String else {
            AppLogger.warning(category: .bridge, "Dropped non-string bridge script message")
            return
        }
        handleIncomingJSON(rawJSON)
    }

    /// 在唯一信任边界解码校验入站请求 JSON、分发业务并回写响应封包。
    public func handleIncomingJSON(_ rawJSON: String) {
        guard let data = rawJSON.data(using: .utf8) else {
            AppLogger.warning(category: .bridge, "Dropped non-UTF8 bridge message")
            return
        }
        let startMs = currentTimestampMs()
        let request: BridgeRequest
        do {
            request = try decoder.decode(BridgeRequest.self, from: data)
        } catch {
            handleInvalidIncomingEnvelope(error: error, data: data, startMs: startMs)
            return
        }
        diagnosticsRecorder?.recordBridgeMessage(
            direction: .incoming,
            kind: CoreConstants.bridgeEnvelopeRequestKind,
            name: request.method,
            ok: true,
            timestampMs: startMs
        )
        dispatchValidatedRequest(request, startMs: startMs)
    }

    /// 记录非法入站请求封包诊断并在可提取关联标识时返回参数错误响应。
    private func handleInvalidIncomingEnvelope(error: any Error, data: Data, startMs: Int64) {
        AppLogger.warning(
            category: .bridge,
            "Rejected invalid bridge request",
            detail: error.localizedDescription
        )
        diagnosticsRecorder?.recordBridgeMessage(
            direction: .incoming,
            kind: CoreConstants.bridgeEnvelopeRequestKind,
            name: AppConstants.diagnosticsInvalidBridgeName,
            ok: false,
            timestampMs: startMs
        )
        if let fallbackId = extractRequestId(from: data) {
            let errorPayload = SmartDesktopError.invalidParams("Invalid request envelope").bridgeError
            sendResponse(.failure(id: fallbackId, error: errorPayload))
        }
    }

    /// 将已通过信封校验的入站请求按同步或异步 RPC 路径分发执行。
    private func dispatchValidatedRequest(_ request: BridgeRequest, startMs: Int64) {
        if request.method == BridgeMethod.widgetSubmitPrompt.rawValue {
            handleSubmitPromptAsync(request, startMs: startMs)
            return
        }
        if handleAssistantMethodAsync(request, startMs: startMs) {
            return
        }
        if handlePluginMethodAsync(request, startMs: startMs) {
            return
        }
        if handleAppearanceMethodAsync(request, startMs: startMs) {
            return
        }
        let response = route(request)
        sendResponse(response, methodName: request.method, startMs: startMs)
        if request.method == BridgeMethod.canvasReady.rawValue, case .success = response {
            onCanvasReady?()
        }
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

    /// 向画布推送对话式桌面助手步级与工具级实时进度事件。
    public func pushAssistantProgress(_ payload: AssistantProgressPayload) {
        sendEvent(topic: .assistantProgress, payload: payload)
    }

    /// 向画布推送原生菜单栏触发的闭合 UI 控制指令事件。
    public func pushCanvasCommand(_ command: CanvasCommandName) {
        sendEvent(topic: .canvasCommand, payload: CanvasCommandPayload(command: command))
    }

    /// 向画布推送经单一信任边界校验的 Rust 插件实时遥测信号帧。
    public func pushPluginSignalUpdated(_ signal: PluginSignalData) {
        sendEvent(topic: .pluginSignalUpdated, payload: signal)
    }

    /// 向画布推送 Rust 插件列表与本机工具链最新运行态摘要事件。
    public func pushPluginStateChanged(_ payload: PluginStateChangedPayload) {
        sendEvent(topic: .pluginStateChanged, payload: payload)
    }

    /// 对 JSON 字符串转义 U+2028 与 U+2029 后生成安全的前端接收调用脚本。
    public static func makeDispatchScript(forJSON json: String) -> String {
        let escaped = json
            .replacingOccurrences(of: AppConstants.jsLineSeparator, with: AppConstants.jsEscapedLineSeparator)
            .replacingOccurrences(of: AppConstants.jsParagraphSeparator, with: AppConstants.jsEscapedParagraphSeparator)
        return "\(CoreConstants.bridgeReceiveFunction)(\(escaped))"
    }

    /// 校验无参 RPC 方法未携带多余非空参数字段。
    func validateEmptyParams(_ params: JSONObject?) throws {
        if let params, !params.isEmpty {
            throw SmartDesktopError.invalidParams("Method does not accept parameters")
        }
    }

    /// 校验组件标识非空且未超过协议规定的最大长度。
    func validateWidgetId(_ widgetId: String) throws {
        guard !widgetId.isEmpty, widgetId.count <= CoreConstants.maxRequestIdLength else {
            throw SmartDesktopError.invalidParams("widgetId length out of bounds")
        }
    }

    /// 将必填的请求参数对象解码为目标强类型参数模型。
    func decodeRequiredParams<T: Decodable>(_ params: JSONObject?) throws -> T {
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
    func decodeOptionalParams<T: Decodable>(_ params: JSONObject?) throws -> T? {
        guard let params else {
            return nil
        }
        do {
            return try JSONValue.decodeObject(T.self, from: params)
        } catch {
            throw SmartDesktopError.invalidParams("Invalid method params")
        }
    }

    /// 按方法名分发已校验的 Bridge 请求并将领域错误转换为标准失败响应。
    private func route(_ request: BridgeRequest) -> BridgeResponse {
        do {
            if let response = try routeCanvasOrSignal(request) {
                return response
            }
            if let response = try routeWidgetOrAction(request) {
                return response
            }
            let error = SmartDesktopError.unknownMethod("Method '\(request.method)' is not supported")
            return .failure(id: request.id, error: error.bridgeError)
        } catch let domainError as SmartDesktopError {
            return .failure(id: request.id, error: domainError.bridgeError)
        } catch {
            let reason = error.localizedDescription
            AppLogger.error(category: .bridge, "Bridge request '\(request.method)' failed", detail: reason)
            let fallback = SmartDesktopError.internalError("Internal bridge failure")
            return .failure(id: request.id, error: fallback.bridgeError)
        }
    }

    /// 序列化并向消息出口投递单条 Bridge 响应封包，同时可选写入脱敏耗时诊断记录。
    func sendResponse(_ response: BridgeResponse, methodName: String? = nil, startMs: Int64? = nil) {
        encodeAndDispatch(response)
        if let methodName {
            let endMs = currentTimestampMs()
            let duration = startMs.map { Int(max(0, endMs - $0)) }
            let succeeded = switch response {
            case .success:
                true
            case .failure:
                false
            }
            diagnosticsRecorder?.recordBridgeMessage(
                direction: .outgoing,
                kind: CoreConstants.bridgeEnvelopeResponseKind,
                name: methodName,
                ok: succeeded,
                durationMs: duration,
                timestampMs: endMs
            )
        }
    }

    /// 返回当前注入时钟对应的非负 Unix 毫秒时间戳。
    func currentTimestampMs() -> Int64 {
        max(0, Int64((nowProvider().timeIntervalSince1970 * CoreConstants.millisecondsPerSecond).rounded()))
    }

    /// 封装时间戳并向消息出口投递单条强类型 Bridge 事件封包。
    private func sendEvent(topic: BridgeEventTopic, payload: some Encodable) {
        let ts = currentTimestampMs()
        do {
            let event = try BridgeEvent.make(topic: topic, payload: payload, ts: ts)
            encodeAndDispatch(event)
            diagnosticsRecorder?.recordBridgeMessage(
                direction: .outgoing,
                kind: CoreConstants.bridgeEnvelopeEventKind,
                name: topic.rawValue,
                ok: true,
                timestampMs: ts
            )
        } catch {
            let reason = error.localizedDescription
            let topicName = topic.rawValue
            logger.error("Failed encoding event '\(topicName, privacy: .public)': \(reason, privacy: .public)")
        }
    }

    /// 将可编码封包序列化为 UTF-8 JSON 字符串并交给消息出口发送。
    private func encodeAndDispatch(_ envelope: some Encodable) {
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
              partial.id.count <= CoreConstants.maxRequestIdLength
        else {
            return nil
        }
        return partial.id
    }
}

/// 仅用于从格式受损的入站封包中尽力提取关联请求标识的轻量解码结构。
private struct PartialBridgeRequestId: Decodable {
    let id: String
}

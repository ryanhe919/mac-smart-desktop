// 定义 Bridge 响应与事件封包以及画布级基础 RPC 方法契约模型。
import Foundation

/// 枚举跨端 Bridge 协议定义的全部 Web 到 Native RPC 方法名。
public enum BridgeMethod: String, Codable, Sendable, CaseIterable, Equatable {
    case canvasReady = "canvas.ready"
    case canvasUpdateHitRegions = "canvas.updateHitRegions"
    case canvasEnterHUD = "canvas.enterHUD"
    case canvasDismissHUD = "canvas.dismissHUD"
    case canvasClearPlannerStatus = "canvas.clearPlannerStatus"
    case canvasReportLog = "canvas.reportLog"
    case widgetSubmitPrompt = "widget.submitPrompt"
    case widgetUpdatePlacement = "widget.updatePlacement"
    case widgetSetLocked = "widget.setLocked"
    case widgetUpdateState = "widget.updateState"
    case widgetUpdateAppearance = "widget.updateAppearance"
    case widgetPickBackdropAsset = "widget.pickBackdropAsset"
    case widgetArchive = "widget.archive"
    case widgetRestore = "widget.restore"
    case widgetDelete = "widget.delete"
    case signalRefresh = "signal.refresh"
    case actionInvoke = "action.invoke"
    case assistantSendMessage = "assistant.sendMessage"
    case assistantUndoTurn = "assistant.undoTurn"
    case assistantResetSession = "assistant.resetSession"
    case pluginList = "plugin.list"
    case pluginApprove = "plugin.approve"
    case pluginSetEnabled = "plugin.setEnabled"
    case pluginRemove = "plugin.remove"
    case pluginScanLocal = "plugin.scanLocal"
    case pluginInvokeCommand = "plugin.invokeCommand"
    case pluginUpdateConfig = "plugin.updateConfig"
    case pluginGetLogs = "plugin.getLogs"
    case pluginRollback = "plugin.rollback"
    case presetExportWidgets = "preset.exportWidgets"
}

/// 枚举跨端 Bridge 协议定义的全部 Native 到 Web 事件主题名。
public enum BridgeEventTopic: String, Codable, Sendable, CaseIterable, Equatable {
    case stateSnapshot = "state.snapshot"
    case signalUpdated = "signal.updated"
    case plannerStatus = "planner.status"
    case windowModeChanged = "window.modeChanged"
    case themeUpdated = "theme.updated"
    case assistantProgress = "assistant.progress"
    case canvasCommand = "canvas.command"
    case pluginSignalUpdated = "plugin.signalUpdated"
    case pluginStateChanged = "plugin.stateChanged"
}

/// 表示成功与失败严格互斥的 Bridge RPC 响应封包。
public enum BridgeResponse: Codable, Sendable, Equatable {
    case success(id: String, result: JSONObject)
    case failure(id: String, error: BridgeErrorPayload)

    /// 将任意可编码结果对象包装为成功的 Bridge 响应封包。
    public static func success(id: String, payload: some Encodable) throws -> BridgeResponse {
        try .success(id: id, result: JSONValue.encodeToObject(payload))
    }

    /// 从 JSON 容器解码并校验 ok 布尔值与 result 或 error 的互斥性。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .kind)
        guard kind == CoreConstants.bridgeEnvelopeResponseKind else {
            throw DecodingError.dataCorruptedError(
                forKey: .kind,
                in: container,
                debugDescription: "BridgeResponse kind must be 'response'"
            )
        }
        let id = try container.decode(String.self, forKey: .id)
        let ok = try container.decode(Bool.self, forKey: .ok)
        if ok {
            guard !container.contains(.error) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .error,
                    in: container,
                    debugDescription: "Success response must not contain error"
                )
            }
            self = try .success(id: id, result: container.decode(JSONObject.self, forKey: .result))
        } else {
            guard !container.contains(.result) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .result,
                    in: container,
                    debugDescription: "Error response must not contain result"
                )
            }
            self = try .failure(id: id, error: container.decode(BridgeErrorPayload.self, forKey: .error))
        }
    }

    /// 将成功或失败响应编码为不包含多余空字段的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(CoreConstants.bridgeEnvelopeResponseKind, forKey: .kind)
        switch self {
        case let .success(id, result):
            try container.encode(id, forKey: .id)
            try container.encode(true, forKey: .ok)
            try container.encode(result, forKey: .result)
        case let .failure(id, error):
            try container.encode(id, forKey: .id)
            try container.encode(false, forKey: .ok)
            try container.encode(error, forKey: .error)
        }
    }

    /// 定义 Bridge 响应封包编解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case kind
        case id
        case ok
        case result
        case error
    }
}

/// 表示由原生侧主动推送给 Web 画布的 Bridge 事件封包。
public struct BridgeEvent: Codable, Sendable, Equatable {
    public let kind: String
    public let topic: String
    public let payload: JSONObject
    public let ts: Int64

    /// 使用事件主题、通用对象负载与毫秒时间戳初始化事件封包。
    public init(topic: String, payload: JSONObject, ts: Int64) {
        kind = CoreConstants.bridgeEnvelopeEventKind
        self.topic = topic
        self.payload = payload
        self.ts = ts
    }

    /// 将强类型事件负载编码并构造标准 Bridge 事件封包。
    public static func make(
        topic: BridgeEventTopic,
        payload: some Encodable,
        ts: Int64
    ) throws -> BridgeEvent {
        try BridgeEvent(topic: topic.rawValue, payload: JSONValue.encodeToObject(payload), ts: ts)
    }

    /// 解码并校验事件封包的类型标记与非负时间戳约束。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedKind = try container.decode(String.self, forKey: .kind)
        let decodedTs = try container.decode(Int64.self, forKey: .ts)
        guard decodedKind == CoreConstants.bridgeEnvelopeEventKind, decodedTs >= 0 else {
            throw DecodingError.dataCorruptedError(
                forKey: .kind,
                in: container,
                debugDescription: "Invalid BridgeEvent kind or timestamp"
            )
        }
        kind = decodedKind
        topic = try container.decode(String.self, forKey: .topic)
        payload = try container.decode(JSONObject.self, forKey: .payload)
        ts = decodedTs
    }
}

/// 表示契约中不含字段的空 JSON 对象参数或返回值。
public struct EmptyObject: Codable, Sendable, Equatable {
    /// 初始化空 JSON 对象占位模型。
    public init() {}
}

/// 封装 canvas.updateHitRegions 方法的入参模型。
public struct CanvasUpdateHitRegionsParams: Codable, Sendable, Equatable {
    public let regions: [HitRegion]
    public let isDragging: Bool

    /// 使用交互热区列表与拖拽状态标志初始化热区同步参数。
    public init(regions: [HitRegion], isDragging: Bool) {
        self.regions = regions
        self.isDragging = isDragging
    }
}

/// 枚举原生菜单栏向 Web 画布推送的闭合 UI 控制指令白名单。
public enum CanvasCommandName: String, Codable, Sendable, CaseIterable, Equatable {
    case openDrawer = "open_drawer"
    case enterEditMode = "enter_edit_mode"
}

/// 封装 canvas.command 事件向画布推送的强类型 UI 指令负载。
public struct CanvasCommandPayload: Codable, Sendable, Equatable {
    public let command: CanvasCommandName

    /// 使用目标画布指令枚举值初始化事件负载。
    public init(command: CanvasCommandName) {
        self.command = command
    }
}

/// 封装 canvas.reportLog 方法的前端画布运行日志上报参数模型。
public struct CanvasReportLogParams: Codable, Sendable, Equatable {
    public let level: AppLogLevel
    public let scope: String
    public let message: String
    public let detail: String?

    /// 使用严重级别、前端作用域、主消息与可选详情初始化画布日志上报参数。
    public init(
        level: AppLogLevel,
        scope: String,
        message: String,
        detail: String? = nil
    ) {
        self.level = level
        self.scope = scope
        self.message = message
        self.detail = detail
    }
}

/// 封装 canvas.reportLog 方法的日志落盘确认结果模型。
public struct CanvasReportLogResult: Codable, Sendable, Equatable {
    public let recorded: Bool

    /// 使用记录成功标志初始化画布日志上报结果。
    public init(recorded: Bool = true) {
        self.recorded = recorded
    }
}

/// 表示可直接单次序列化为 Bridge 成功响应 JSON 的强类型泛型封包。
public struct BridgeTypedResponse<Payload: Encodable & Sendable>: Encodable, Sendable {
    public let kind: String
    public let id: String
    public let ok: Bool
    public let result: Payload

    /// 使用请求关联标识与强类型结果负载初始化单遍编码成功响应封包。
    public init(id: String, result: Payload) {
        kind = CoreConstants.bridgeEnvelopeResponseKind
        self.id = id
        ok = true
        self.result = result
    }
}

/// 表示可直接单次序列化为 Bridge 推送事件 JSON 的强类型泛型封包。
public struct BridgeTypedEvent<Payload: Encodable & Sendable>: Encodable, Sendable {
    public let kind: String
    public let topic: String
    public let payload: Payload
    public let ts: Int64

    /// 使用事件主题枚举、强类型事件负载与毫秒时间戳初始化单遍编码事件封包。
    public init(topic: BridgeEventTopic, payload: Payload, ts: Int64) {
        kind = CoreConstants.bridgeEnvelopeEventKind
        self.topic = topic.rawValue
        self.payload = payload
        self.ts = ts
    }
}

/// 表示仅提取并校验入站 Bridge 请求头部元数据的轻量解码封包。
public struct BridgeRequestHeader: Decodable, Sendable, Equatable {
    public let kind: String
    public let id: String
    public let method: String

    /// 使用封包类型、请求标识与方法名初始化入站请求头模型。
    public init(
        kind: String = CoreConstants.bridgeEnvelopeRequestKind,
        id: String,
        method: String
    ) {
        self.kind = kind
        self.id = id
        self.method = method
    }

    /// 解码并校验入站 Bridge 请求头部的协议类型、标识长度与方法名格式。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedKind = try container.decode(String.self, forKey: .kind)
        guard decodedKind == CoreConstants.bridgeEnvelopeRequestKind else {
            throw DecodingError.dataCorruptedError(
                forKey: .kind,
                in: container,
                debugDescription: "BridgeRequestHeader kind must be 'request'"
            )
        }
        let decodedId = try container.decode(String.self, forKey: .id)
        guard !decodedId.isEmpty, decodedId.count <= CoreConstants.maxRequestIdLength else {
            throw DecodingError.dataCorruptedError(
                forKey: .id,
                in: container,
                debugDescription: "BridgeRequestHeader id length out of bounds"
            )
        }
        let decodedMethod = try container.decode(String.self, forKey: .method)
        guard decodedMethod.range(
            of: CoreConstants.bridgeMethodRegexPattern,
            options: .regularExpression
        ) != nil else {
            throw DecodingError.dataCorruptedError(
                forKey: .method,
                in: container,
                debugDescription: "BridgeRequestHeader method has invalid format"
            )
        }
        kind = decodedKind
        id = decodedId
        method = decodedMethod
    }

    /// 定义入站请求头解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case kind
        case id
        case method
    }
}

/// 表示可直接单次解码强类型入参对象的泛型 Bridge 请求封包。
public struct BridgeTypedRequest<Params: Decodable>: Decodable {
    public let kind: String
    public let id: String
    public let method: String
    public let params: Params
}

/// 当泛型参数满足并发安全约束时为强类型请求封包条件扩展 Sendable 协议。
extension BridgeTypedRequest: Sendable where Params: Sendable {}

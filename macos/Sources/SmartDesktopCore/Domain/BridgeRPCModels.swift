// 定义 Bridge 响应与事件封包以及 M0 阶段 RPC 方法的参数与返回值契约模型。
import Foundation

/// 枚举跨端 Bridge 协议定义的全部 Web 到 Native RPC 方法名。
public enum BridgeMethod: String, Codable, Sendable, CaseIterable, Equatable {
    case canvasReady = "canvas.ready"
    case canvasUpdateHitRegions = "canvas.updateHitRegions"
    case canvasDismissHUD = "canvas.dismissHUD"
    case widgetSubmitPrompt = "widget.submitPrompt"
    case widgetUpdatePlacement = "widget.updatePlacement"
    case widgetSetLocked = "widget.setLocked"
    case widgetUpdateState = "widget.updateState"
    case widgetArchive = "widget.archive"
    case widgetRestore = "widget.restore"
    case widgetDelete = "widget.delete"
    case signalRefresh = "signal.refresh"
    case actionInvoke = "action.invoke"
}

/// 枚举跨端 Bridge 协议定义的全部 Native 到 Web 事件主题名。
public enum BridgeEventTopic: String, Codable, Sendable, CaseIterable, Equatable {
    case stateSnapshot = "state.snapshot"
    case signalUpdated = "signal.updated"
    case plannerStatus = "planner.status"
    case windowModeChanged = "window.modeChanged"
    case themeUpdated = "theme.updated"
}

/// 表示成功与失败严格互斥的 Bridge RPC 响应封包。
public enum BridgeResponse: Codable, Sendable, Equatable {
    case success(id: String, result: JSONObject)
    case failure(id: String, error: BridgeErrorPayload)

    /// 将任意可编码结果对象包装为成功的 Bridge 响应封包。
    public static func success<T: Encodable>(id: String, payload: T) throws -> BridgeResponse {
        .success(id: id, result: try JSONValue.encodeToObject(payload))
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
            self = .success(id: id, result: try container.decode(JSONObject.self, forKey: .result))
        } else {
            guard !container.contains(.result) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .result,
                    in: container,
                    debugDescription: "Error response must not contain result"
                )
            }
            self = .failure(id: id, error: try container.decode(BridgeErrorPayload.self, forKey: .error))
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
    public static func make<T: Encodable>(
        topic: BridgeEventTopic,
        payload: T,
        ts: Int64
    ) throws -> BridgeEvent {
        BridgeEvent(topic: topic.rawValue, payload: try JSONValue.encodeToObject(payload), ts: ts)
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

/// 封装 widget.setLocked 方法的入参模型。
public struct WidgetSetLockedParams: Codable, Sendable, Equatable {
    public let widgetId: String
    public let locked: Bool

    /// 使用组件标识与目标锁定状态初始化锁定切换参数。
    public init(widgetId: String, locked: Bool) {
        self.widgetId = widgetId
        self.locked = locked
    }
}

/// 封装 widget.updatePlacement 方法的入参模型。
public struct WidgetUpdatePlacementParams: Codable, Sendable, Equatable {
    public let widgetId: String
    public let grid: GridRect
    public let locked: Bool

    /// 使用组件标识、目标网格坐标与锁定状态初始化位置更新参数。
    public init(widgetId: String, grid: GridRect, locked: Bool) {
        self.widgetId = widgetId
        self.grid = grid
        self.locked = locked
    }
}

/// 封装单组件变更类 RPC 返回的最新组件实例结果模型。
public struct WidgetMutationResult: Codable, Sendable, Equatable {
    public let widget: WidgetInstance

    /// 使用更新后的组件实例初始化单组件变更结果。
    public init(widget: WidgetInstance) {
        self.widget = widget
    }
}

/// 封装 signal.refresh 方法的可选主题子集入参模型。
public struct SignalRefreshParams: Codable, Sendable, Equatable {
    public let topics: [SignalTopic]?

    /// 使用可选信号主题列表初始化手动刷新参数。
    public init(topics: [SignalTopic]? = nil) {
        self.topics = topics
    }
}

/// 封装 signal.refresh 方法返回的已刷新信号主题列表结果模型。
public struct SignalRefreshResult: Codable, Sendable, Equatable {
    public let refreshedTopics: [SignalTopic]

    /// 使用实际刷新的信号主题列表初始化刷新结果。
    public init(refreshedTopics: [SignalTopic]) {
        self.refreshedTopics = refreshedTopics
    }
}

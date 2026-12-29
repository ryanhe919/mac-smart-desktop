// 定义 Native 与 Web 双向 Bridge 封包、主题状态、窗口模式与全量快照模型。
import Foundation

/// 标识桌面画布窗口当前所处的双态工作模式。
public enum WindowMode: String, Codable, Sendable, Equatable {
    case desktop = "desktop"
    case hud = "hud"
}

/// 标识 macOS 系统当前生效的明暗外观模式。
public enum AppearanceMode: String, Codable, Sendable, Equatable {
    case dark = "dark"
    case light = "light"
}

/// 标识桌面壁纸经采样分类后的视觉色调档位。
public enum WallpaperTone: String, Codable, Sendable, Equatable {
    case dark = "dark"
    case light = "light"
    case vibrant = "vibrant"
}

/// 封装原生外观监听模块采集并同步给画布的主题与无障碍状态。
public struct ThemeState: Codable, Sendable, Equatable {
    public let appearance: AppearanceMode
    public let accentColor: String
    public let wallpaperTone: WallpaperTone
    public let wallpaperLuminance: Double
    public let reducedTransparency: Bool
    public let reducedMotion: Bool

    /// 使用外观、强调色、壁纸感知结果与无障碍状态初始化主题状态。
    public init(
        appearance: AppearanceMode,
        accentColor: String,
        wallpaperTone: WallpaperTone,
        wallpaperLuminance: Double,
        reducedTransparency: Bool,
        reducedMotion: Bool
    ) {
        self.appearance = appearance
        self.accentColor = accentColor
        self.wallpaperTone = wallpaperTone
        self.wallpaperLuminance = wallpaperLuminance
        self.reducedTransparency = reducedTransparency
        self.reducedMotion = reducedMotion
    }

    /// 返回适用于暗色桌面的默认初始主题状态。
    public static var defaultDark: ThemeState {
        ThemeState(
            appearance: .dark,
            accentColor: CoreConstants.defaultDarkAccentHex,
            wallpaperTone: .dark,
            wallpaperLuminance: CoreConstants.defaultWallpaperLuminance,
            reducedTransparency: false,
            reducedMotion: false
        )
    }
}

/// 表示画布上报给原生点击穿透层的相对视口左上角矩形热区。
public struct HitRegion: Codable, Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    /// 使用视口坐标与非负宽高初始化交互热区。
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// 解码并校验交互热区的宽高均为非负有限数值。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedX = try container.decode(Double.self, forKey: .x)
        let decodedY = try container.decode(Double.self, forKey: .y)
        let decodedWidth = try container.decode(Double.self, forKey: .width)
        let decodedHeight = try container.decode(Double.self, forKey: .height)
        guard decodedX.isFinite, decodedY.isFinite,
              decodedWidth.isFinite, decodedHeight.isFinite,
              decodedWidth >= 0, decodedHeight >= 0 else {
            throw DecodingError.dataCorruptedError(
                forKey: .width,
                in: container,
                debugDescription: "HitRegion requires finite coordinates and non-negative dimensions"
            )
        }
        x = decodedX
        y = decodedY
        width = decodedWidth
        height = decodedHeight
    }
}

/// 描述桌面弹性网格的列数、行数、间距、安全边距与覆盖率上限。
public struct GridConfig: Codable, Sendable, Equatable {
    public let columns: Int
    public let rows: Int
    public let cellGapPx: Int
    public let safePaddingPx: Int
    public let maxCoverageRatio: Double

    /// 使用网格维度、间距与覆盖率上限初始化网格配置。
    public init(
        columns: Int,
        rows: Int,
        cellGapPx: Int,
        safePaddingPx: Int,
        maxCoverageRatio: Double
    ) {
        self.columns = columns
        self.rows = rows
        self.cellGapPx = cellGapPx
        self.safePaddingPx = safePaddingPx
        self.maxCoverageRatio = maxCoverageRatio
    }

    /// 返回标准显示器使用的默认桌面网格配置。
    public static var defaultConfig: GridConfig {
        GridConfig(
            columns: CoreConstants.defaultGridColumns,
            rows: CoreConstants.defaultGridRows,
            cellGapPx: CoreConstants.defaultCellGapPx,
            safePaddingPx: CoreConstants.defaultSafePaddingPx,
            maxCoverageRatio: CoreConstants.defaultMaxCoverageRatio
        )
    }
}

/// 标识自动规划器与 AI 生成管线的当前执行阶段。
public enum PlannerState: String, Codable, Sendable, Equatable {
    case idle = "idle"
    case thinking = "thinking"
    case generating = "generating"
    case ready = "ready"
    case error = "error"
}

/// 封装同步给画布的规划器执行进度与可选错误诊断信息。
public struct PlannerStatusPayload: Codable, Sendable, Equatable {
    public let state: PlannerState
    public let requestId: String?
    public let targetWidgetId: String?
    public let message: String?
    public let errorCode: BridgeErrorCode?

    /// 使用规划阶段与可选关联上下文初始化规划器状态负载。
    public init(
        state: PlannerState,
        requestId: String? = nil,
        targetWidgetId: String? = nil,
        message: String? = nil,
        errorCode: BridgeErrorCode? = nil
    ) {
        self.state = state
        self.requestId = requestId
        self.targetWidgetId = targetWidgetId
        self.message = message
        self.errorCode = errorCode
    }

    /// 返回表示空闲状态的默认规划器状态负载。
    public static var idle: PlannerStatusPayload {
        PlannerStatusPayload(state: .idle)
    }

    /// 将规划器状态编码为显式保留必填可空键的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(state, forKey: .state)
        try container.encode(requestId, forKey: .requestId)
        try container.encode(targetWidgetId, forKey: .targetWidgetId)
        try container.encode(message, forKey: .message)
        try container.encode(errorCode, forKey: .errorCode)
    }
}

/// 表示由原生侧权威维护并同步给画布的完整桌面状态快照。
public struct StateSnapshot: Codable, Sendable, Equatable {
    public var grid: GridConfig
    public var windowMode: WindowMode
    public var theme: ThemeState
    public var plannerStatus: PlannerStatusPayload
    public var widgets: [WidgetInstance]
    public var archivedWidgets: [WidgetInstance]
    public var signals: SignalsMap
    public var generatedAt: Int64

    /// 使用网格、窗口模式、主题、规划器、组件与信号集合初始化全量快照。
    public init(
        grid: GridConfig,
        windowMode: WindowMode,
        theme: ThemeState,
        plannerStatus: PlannerStatusPayload,
        widgets: [WidgetInstance],
        archivedWidgets: [WidgetInstance],
        signals: SignalsMap,
        generatedAt: Int64
    ) {
        self.grid = grid
        self.windowMode = windowMode
        self.theme = theme
        self.plannerStatus = plannerStatus
        self.widgets = widgets
        self.archivedWidgets = archivedWidgets
        self.signals = signals
        self.generatedAt = generatedAt
    }
}

/// 封装窗口双态切换事件携带的目标窗口模式负载。
public struct WindowModeChangedPayload: Codable, Sendable, Equatable {
    public let mode: WindowMode

    /// 使用目标窗口模式初始化窗口模式变更负载。
    public init(mode: WindowMode) {
        self.mode = mode
    }
}

/// 表示从 Web 画布发送到原生边界的统一 Bridge RPC 请求封包。
public struct BridgeRequest: Codable, Sendable, Equatable {
    public let kind: String
    public let id: String
    public let method: String
    public let params: JSONObject?

    /// 使用请求关联标识、方法名与可选参数对象初始化请求封包。
    public init(id: String, method: String, params: JSONObject? = nil) {
        kind = CoreConstants.bridgeEnvelopeRequestKind
        self.id = id
        self.method = method
        self.params = params
    }

    /// 解码并校验入站 Bridge 请求封包的协议格式合法性。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedKind = try container.decode(String.self, forKey: .kind)
        guard decodedKind == CoreConstants.bridgeEnvelopeRequestKind else {
            throw DecodingError.dataCorruptedError(
                forKey: .kind,
                in: container,
                debugDescription: "BridgeRequest kind must be 'request'"
            )
        }
        let decodedId = try container.decode(String.self, forKey: .id)
        guard !decodedId.isEmpty, decodedId.count <= CoreConstants.maxRequestIdLength else {
            throw DecodingError.dataCorruptedError(
                forKey: .id,
                in: container,
                debugDescription: "BridgeRequest id length out of bounds"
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
                debugDescription: "BridgeRequest method has invalid format"
            )
        }
        let decodedParams: JSONObject? = container.contains(.params)
            ? try container.decode(JSONObject.self, forKey: .params)
            : nil
        kind = decodedKind
        id = decodedId
        method = decodedMethod
        params = decodedParams
    }

    /// 将 Bridge 请求封包编码为符合契约的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(id, forKey: .id)
        try container.encode(method, forKey: .method)
        try container.encodeIfPresent(params, forKey: .params)
    }

    /// 定义 Bridge 请求封包编解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case kind
        case id
        case method
        case params
    }
}

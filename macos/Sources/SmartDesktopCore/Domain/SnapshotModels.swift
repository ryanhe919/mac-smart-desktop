// 定义桌面网格配置、规划器状态、全量状态快照与窗口模式事件负载模型。
import Foundation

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
    case idle
    case thinking
    case generating
    case ready
    case error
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
    public var plugins: [RustPluginSummary]
    public var pluginSignals: [String: PluginSignalData]
    public var rustToolchain: RustToolchainStatus
    public var generatedAt: Int64

    /// 使用网格、窗口模式、主题、规划器、组件、信号与插件状态初始化全量快照。
    public init(
        grid: GridConfig,
        windowMode: WindowMode,
        theme: ThemeState,
        plannerStatus: PlannerStatusPayload,
        widgets: [WidgetInstance],
        archivedWidgets: [WidgetInstance],
        signals: SignalsMap,
        plugins: [RustPluginSummary] = [],
        pluginSignals: [String: PluginSignalData] = [:],
        rustToolchain: RustToolchainStatus = .unavailable(),
        generatedAt: Int64
    ) {
        self.grid = grid
        self.windowMode = windowMode
        self.theme = theme
        self.plannerStatus = plannerStatus
        self.widgets = widgets
        self.archivedWidgets = archivedWidgets
        self.signals = signals
        self.plugins = plugins
        self.pluginSignals = pluginSignals
        self.rustToolchain = rustToolchain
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

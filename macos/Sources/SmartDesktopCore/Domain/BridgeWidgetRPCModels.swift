// 定义组件生命周期、状态持久化、信号刷新与安全动作调用的 RPC 参数及返回值模型。
import Foundation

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

/// 封装 widget.updateState 方法的入参模型。
public struct WidgetUpdateStateParams: Codable, Sendable, Equatable {
    public let widgetId: String
    public let state: JSONObject

    /// 使用组件标识与私有状态字典初始化状态回写参数。
    public init(widgetId: String, state: JSONObject) {
        self.widgetId = widgetId
        self.state = state
    }
}

/// 封装 widget.updateState 方法返回的状态更新结果模型。
public struct WidgetUpdateStateResult: Codable, Sendable, Equatable {
    public let widgetId: String
    public let updatedAt: Int64

    /// 使用组件标识与最新更新毫秒时间戳初始化状态回写结果。
    public init(widgetId: String, updatedAt: Int64) {
        self.widgetId = widgetId
        self.updatedAt = updatedAt
    }
}

/// 封装 widget.archive 方法的入参模型。
public struct WidgetArchiveParams: Codable, Sendable, Equatable {
    public let widgetId: String

    /// 使用目标组件标识初始化归档收纳参数。
    public init(widgetId: String) {
        self.widgetId = widgetId
    }
}

/// 封装 widget.archive 方法返回的最新全量快照结果模型。
public struct WidgetArchiveResult: Codable, Sendable, Equatable {
    public let snapshot: StateSnapshot

    /// 使用归档后的最新桌面状态快照初始化归档结果。
    public init(snapshot: StateSnapshot) {
        self.snapshot = snapshot
    }
}

/// 封装 widget.restore 方法的入参模型。
public struct WidgetRestoreParams: Codable, Sendable, Equatable {
    public let widgetId: String
    public let locked: Bool

    /// 使用组件标识与恢复后的锁定状态初始化历史抽屉恢复参数。
    public init(widgetId: String, locked: Bool) {
        self.widgetId = widgetId
        self.locked = locked
    }
}

/// 封装 widget.restore 方法返回的恢复组件标识与最新快照结果模型。
public struct WidgetRestoreResult: Codable, Sendable, Equatable {
    public let widgetId: String
    public let snapshot: StateSnapshot

    /// 使用已恢复组件标识与最新桌面状态快照初始化恢复结果。
    public init(widgetId: String, snapshot: StateSnapshot) {
        self.widgetId = widgetId
        self.snapshot = snapshot
    }
}

/// 封装 widget.delete 方法的入参模型。
public struct WidgetDeleteParams: Codable, Sendable, Equatable {
    public let widgetId: String

    /// 使用目标组件标识初始化永久删除参数。
    public init(widgetId: String) {
        self.widgetId = widgetId
    }
}

/// 封装 widget.delete 方法返回的最新全量快照结果模型。
public struct WidgetDeleteResult: Codable, Sendable, Equatable {
    public let snapshot: StateSnapshot

    /// 使用删除后的最新桌面状态快照初始化删除结果。
    public init(snapshot: StateSnapshot) {
        self.snapshot = snapshot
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

/// 封装 action.invoke 方法携带组件标识与强类型安全动作的入参模型。
public struct ActionInvokeParams: Codable, Sendable, Equatable {
    public let widgetId: String
    public let action: SafeAction

    /// 使用发起组件标识与受控安全动作初始化动作调用参数。
    public init(widgetId: String, action: SafeAction) {
        self.widgetId = widgetId
        self.action = action
    }
}

/// 封装 action.invoke 方法成功执行后的布尔确认结果模型。
public struct ActionInvokeResult: Codable, Sendable, Equatable {
    public let executed: Bool

    /// 初始化表示受控安全动作已执行的确认结果。
    public init(executed: Bool = true) {
        self.executed = executed
    }
}

/// 封装 widget.submitPrompt 方法携带的一句话需求文本与可选微调目标组件标识。
public struct WidgetSubmitPromptParams: Codable, Sendable, Equatable {
    public let prompt: String
    public let targetWidgetId: String?

    /// 使用自然语言需求文本与可选目标组件标识初始化提示词提交参数。
    public init(prompt: String, targetWidgetId: String? = nil) {
        self.prompt = prompt
        self.targetWidgetId = targetWidgetId
    }
}

/// 封装 widget.submitPrompt 异步完成后返回的生成组件标识与最新权威快照。
public struct WidgetSubmitPromptResult: Codable, Sendable, Equatable {
    public let widgetId: String
    public let snapshot: StateSnapshot

    /// 使用生成或更新后的组件标识及最新状态快照初始化提示词提交结果。
    public init(widgetId: String, snapshot: StateSnapshot) {
        self.widgetId = widgetId
        self.snapshot = snapshot
    }
}

/// 封装 widget.updateAppearance 方法的入参模型。
public struct WidgetUpdateAppearanceParams: Codable, Sendable, Equatable {
    public let widgetId: String
    public let appearance: WidgetAppearance?
    public let applyToAll: Bool?
    public let setAsDefault: Bool?

    /// 使用目标组件标识、可选外观配置及批量与默认开关初始化外观更新参数。
    public init(
        widgetId: String,
        appearance: WidgetAppearance?,
        applyToAll: Bool? = nil,
        setAsDefault: Bool? = nil
    ) {
        self.widgetId = widgetId
        self.appearance = appearance
        self.applyToAll = applyToAll
        self.setAsDefault = setAsDefault
    }
}

/// 封装 widget.updateAppearance 方法返回的目标组件与最新权威桌面快照。
public struct WidgetUpdateAppearanceResult: Codable, Sendable, Equatable {
    public let widget: WidgetInstance
    public let snapshot: StateSnapshot

    /// 使用更新后的组件实例与最新桌面状态快照初始化外观更新结果。
    public init(widget: WidgetInstance, snapshot: StateSnapshot) {
        self.widget = widget
        self.snapshot = snapshot
    }
}

/// 标识原生受控组件背景图资产摄取的三种运行模式。
public enum WidgetBackdropPickMode: String, Codable, Sendable, Equatable {
    case filePicker = "file_picker"
    case aiGenerate = "ai_generate"
    case inlineData = "inline_data"
}

/// 封装 widget.pickBackdropAsset 方法的入参模型。
public struct WidgetPickBackdropAssetParams: Codable, Sendable, Equatable {
    public let widgetId: String
    public let mode: WidgetBackdropPickMode
    public let prompt: String?
    public let blurRadiusPx: Double?
    public let imageDataBase64: String?
    public let fileName: String?

    /// 使用目标组件标识、摄取模式、可选氛围提示词、模糊半径与直传图片载荷初始化选图参数。
    public init(
        widgetId: String,
        mode: WidgetBackdropPickMode,
        prompt: String? = nil,
        blurRadiusPx: Double? = nil,
        imageDataBase64: String? = nil,
        fileName: String? = nil
    ) {
        self.widgetId = widgetId
        self.mode = mode
        self.prompt = prompt
        self.blurRadiusPx = blurRadiusPx
        self.imageDataBase64 = imageDataBase64
        self.fileName = fileName
    }
}

/// 封装 widget.pickBackdropAsset 方法返回的资产引用、光学元数据、更新组件与权威快照。
public struct WidgetPickBackdropAssetResult: Codable, Sendable, Equatable {
    public let cancelled: Bool
    public let assetRef: String?
    public let dominantColor: String?
    public let avgLuminance: Double?
    public let p90Luminance: Double?
    public let widget: WidgetInstance?
    public let snapshot: StateSnapshot?

    /// 使用取消标记、受控资产引用、一次性光学元数据及可选组件与快照初始化选图结果。
    public init(
        cancelled: Bool,
        assetRef: String? = nil,
        dominantColor: String? = nil,
        avgLuminance: Double? = nil,
        p90Luminance: Double? = nil,
        widget: WidgetInstance? = nil,
        snapshot: StateSnapshot? = nil
    ) {
        self.cancelled = cancelled
        self.assetRef = assetRef
        self.dominantColor = dominantColor
        self.avgLuminance = avgLuminance
        self.p90Luminance = p90Luminance
        self.widget = widget
        self.snapshot = snapshot
    }

    /// 显式编码含可空字段的选图结果以对齐跨端契约定义。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(cancelled, forKey: .cancelled)
        try container.encode(assetRef, forKey: .assetRef)
        try container.encode(dominantColor, forKey: .dominantColor)
        try container.encode(avgLuminance, forKey: .avgLuminance)
        try container.encode(p90Luminance, forKey: .p90Luminance)
        try container.encode(widget, forKey: .widget)
        try container.encode(snapshot, forKey: .snapshot)
    }
}

/// 封装 preset.exportWidgets 方法的可选导出目标小组件标识列表入参模型。
public struct PresetExportWidgetsParams: Codable, Sendable, Equatable {
    public let widgetIds: [String]?

    /// 使用可选的目标导出组件标识数组初始化方案导出弹窗参数。
    public init(widgetIds: [String]? = nil) {
        self.widgetIds = widgetIds
    }
}

/// 封装 preset.exportWidgets 方法成功唤起原生导出窗口后的确认结果模型。
public struct PresetExportWidgetsResult: Codable, Sendable, Equatable {
    public let opened: Bool

    /// 使用导出弹窗打开确认状态初始化方案导出弹窗确认结果。
    public init(opened: Bool = true) {
        self.opened = opened
    }

    /// 将方案导出确认结果编码为包含实际 opened 字段值的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(opened, forKey: .opened)
    }
}

/// 抽象异步处理一句话新建或微调桌面小组件请求并上报规划状态的领域服务协议。
public protocol WidgetPromptHandling: Sendable {
    /// 异步执行组件生成或微调流程、推送实时进度并返回最新桌面快照。
    func handlePrompt(
        requestId: String,
        params: WidgetSubmitPromptParams,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult
}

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

/// 抽象异步处理一句话新建或微调桌面小组件请求并上报规划状态的领域服务协议。
public protocol WidgetPromptHandling: Sendable {
    /// 异步执行组件生成或微调流程、推送实时进度并返回最新桌面快照。
    func handlePrompt(
        requestId: String,
        params: WidgetSubmitPromptParams,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult
}

// 定义对话式桌面助手的十七个原子工具枚举、进度负载、锁定确认、检查点与领域协议。
import Foundation

/// 枚举对话式桌面 Agent 可调用的十七个正交原子工具唯一标识。
public enum AssistantToolName: String, Codable, Sendable, CaseIterable, Equatable {
    case listWidgets = "list_widgets"
    case getWidgetDetail = "get_widget_detail"
    case captureWidgetSnapshot = "capture_widget_snapshot"
    case captureDesktopSnapshot = "capture_desktop_snapshot"
    case archiveWidgets = "archive_widgets"
    case restoreWidgets = "restore_widgets"
    case deleteWidgets = "delete_widgets"
    case setWidgetLock = "set_widget_lock"
    case moveResizeWidgets = "move_resize_widgets"
    case arrangeDesktopLayout = "arrange_desktop_layout"
    case designWidget = "design_widget"
    case beautifyOrEditWidget = "beautify_or_edit_widget"
    case generateAndApplyWallpaper = "generate_and_apply_wallpaper"
    case designRustPluginWidget = "design_rust_plugin_widget"
    case editRustPluginWidget = "edit_rust_plugin_widget"
    case saveUserPreference = "save_user_preference"
    case styleWidget = "style_widget"
}

/// 标识对话式桌面助手在单轮推理与工具执行过程中推送的八个实时阶段。
public enum AssistantProgressPhase: String, Codable, Sendable, CaseIterable, Equatable {
    case thinking
    case thinkingDelta = "thinking_delta"
    case toolRunning = "tool_running"
    case toolDone = "tool_done"
    case toolSkipped = "tool_skipped"
    case toolError = "tool_error"
    case ready
    case error
}

/// 封装通过 assistant.progress 事件推送给画布的步级、流式思考与工具级执行进度负载。
public struct AssistantProgressPayload: Codable, Sendable, Equatable {
    public let sessionId: String
    public let turnId: String
    public let phase: AssistantProgressPhase
    public let stepIndex: Int
    public let tool: AssistantToolName?
    public let callId: String?
    public let message: String
    public let thinking: String?
    public let errorCode: BridgeErrorCode?

    /// 使用会话与轮次标识、执行阶段、步骤序号及可选工具、思考片段与错误码初始化助手进度负载。
    public init(
        sessionId: String,
        turnId: String,
        phase: AssistantProgressPhase,
        stepIndex: Int,
        tool: AssistantToolName? = nil,
        callId: String? = nil,
        message: String,
        thinking: String? = nil,
        errorCode: BridgeErrorCode? = nil
    ) {
        self.sessionId = sessionId
        self.turnId = turnId
        self.phase = phase
        self.stepIndex = min(max(0, stepIndex), CoreConstants.assistantMaxStepIndex)
        self.tool = tool
        self.callId = callId
        self.message = message
        self.thinking = Self.normalizedOptionalThinking(thinking)
        self.errorCode = errorCode
    }

    /// 从 JSON 容器解码进度负载并在入口边界单次完成步骤索引与思考文本钳制。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            sessionId: container.decode(String.self, forKey: .sessionId),
            turnId: container.decode(String.self, forKey: .turnId),
            phase: container.decode(AssistantProgressPhase.self, forKey: .phase),
            stepIndex: container.decode(Int.self, forKey: .stepIndex),
            tool: container.decodeIfPresent(AssistantToolName.self, forKey: .tool),
            callId: container.decodeIfPresent(String.self, forKey: .callId),
            message: container.decode(String.self, forKey: .message),
            thinking: container.decodeIfPresent(String.self, forKey: .thinking),
            errorCode: container.decodeIfPresent(BridgeErrorCode.self, forKey: .errorCode)
        )
    }

    /// 将已钳制的进度负载编码为显式保留必填可空键并按需省略空思考字段的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(sessionId, forKey: .sessionId)
        try container.encode(turnId, forKey: .turnId)
        try container.encode(phase, forKey: .phase)
        try container.encode(stepIndex, forKey: .stepIndex)
        try container.encode(tool, forKey: .tool)
        try container.encode(callId, forKey: .callId)
        try container.encode(message, forKey: .message)
        try container.encodeIfPresent(thinking, forKey: .thinking)
        try container.encode(errorCode, forKey: .errorCode)
    }

    /// 规范化可选非空思考文本并按协议最大字符上限截断，空串归约为空值。
    private static func normalizedOptionalThinking(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else {
            return nil
        }
        return String(raw.prefix(CoreConstants.assistantMaxThinkingLength))
    }

    /// 定义助手实时进度负载编解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case sessionId
        case turnId
        case phase
        case stepIndex
        case tool
        case callId
        case message
        case thinking
        case errorCode
    }
}

/// 标识单次对话工具调用执行结束后的三种结果状态。
public enum AssistantToolCallStatus: String, Codable, Sendable, CaseIterable, Equatable {
    case completed
    case skippedLocked = "skipped_locked"
    case failed
}

/// 封装单次对话工具调用的执行状态、可读摘要与受影响组件标识列表。
public struct AssistantToolCallSummary: Codable, Sendable, Equatable {
    public let callId: String
    public let tool: AssistantToolName
    public let status: AssistantToolCallStatus
    public let summary: String
    public let affectedWidgetIds: [String]

    /// 使用调用标识、工具名、执行状态、简短摘要与受影响组件列表初始化工具调用摘要。
    public init(
        callId: String,
        tool: AssistantToolName,
        status: AssistantToolCallStatus,
        summary: String,
        affectedWidgetIds: [String]
    ) {
        self.callId = callId
        self.tool = tool
        self.status = status
        self.summary = summary
        self.affectedWidgetIds = affectedWidgetIds
    }
}

/// 封装单轮对话中单个推理执行步骤的标题、完整脱敏思考、状态、耗时、工具调用与子步骤日志。
public struct AssistantExecutionStep: Codable, Sendable, Equatable {
    public let stepIndex: Int
    public let title: String?
    public let thinking: String?
    public let status: AssistantToolCallStatus
    public let durationMs: Int?
    public let toolCalls: [AssistantToolCallSummary]
    public let logs: [String]?

    /// 使用步骤索引、可选标题与脱敏思考、状态、可选耗时、工具摘要列表及可选日志初始化步骤轨迹。
    public init(
        stepIndex: Int,
        title: String? = nil,
        thinking: String? = nil,
        status: AssistantToolCallStatus,
        durationMs: Int? = nil,
        toolCalls: [AssistantToolCallSummary] = [],
        logs: [String]? = nil
    ) {
        self.stepIndex = min(max(0, stepIndex), CoreConstants.assistantMaxStepIndex)
        self.title = Self.normalizedOptionalText(title, maxLength: CoreConstants.assistantMaxProgressMessageLength)
        self.thinking = Self.normalizedOptionalText(thinking, maxLength: CoreConstants.assistantMaxThinkingLength)
        self.status = status
        self.durationMs = durationMs.map { min(max(0, $0), CoreConstants.assistantMaxStepDurationMs) }
        self.toolCalls = toolCalls
        self.logs = Self.normalizedOptionalLogs(logs)
    }

    /// 从 JSON 容器解码步骤执行轨迹并在入口边界单次完成全字段范围与长度钳制。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            stepIndex: container.decode(Int.self, forKey: .stepIndex),
            title: container.decodeIfPresent(String.self, forKey: .title),
            thinking: container.decodeIfPresent(String.self, forKey: .thinking),
            status: container.decode(AssistantToolCallStatus.self, forKey: .status),
            durationMs: container.decodeIfPresent(Int.self, forKey: .durationMs),
            toolCalls: container.decode([AssistantToolCallSummary].self, forKey: .toolCalls),
            logs: container.decodeIfPresent([String].self, forKey: .logs)
        )
    }

    /// 定义步骤执行轨迹编解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case stepIndex
        case title
        case thinking
        case status
        case durationMs
        case toolCalls
        case logs
    }

    /// 规范化可选非空文本并按协议最大字符上限截断，空串归约为空值。
    private static func normalizedOptionalText(_ raw: String?, maxLength: Int) -> String? {
        guard let raw, !raw.isEmpty else {
            return nil
        }
        return String(raw.prefix(maxLength))
    }

    /// 过滤空日志、截断单条长度并限制最大条数，空数组归约为空值。
    private static func normalizedOptionalLogs(_ raw: [String]?) -> [String]? {
        guard let raw, !raw.isEmpty else {
            return nil
        }
        let cleaned = raw
            .filter { !$0.isEmpty }
            .prefix(CoreConstants.assistantMaxStepLogs)
            .map { String($0.prefix(CoreConstants.assistantMaxProgressMessageLength)) }
        return cleaned.isEmpty ? nil : cleaned
    }
}

/// 枚举受锁定组件二次确认代码守卫强制保护的四类写操作类型。
public enum AssistantLockedOperation: String, Codable, Sendable, CaseIterable, Equatable {
    case archive
    case delete
    case moveResize = "move_resize"
    case arrangeLayout = "arrange_layout"
}

/// 封装因命中已锁定组件而跳过待用户次轮显式确认的锁定项提示模型。
public struct AssistantLockedConfirmation: Codable, Sendable, Equatable {
    public let operation: AssistantLockedOperation
    public let widgetIds: [String]
    public let widgetTitles: [String]
    public let promptText: String

    /// 使用受保护操作类型、受影响锁定组件标识与标题及中文提示文案初始化锁定确认负载。
    public init(
        operation: AssistantLockedOperation,
        widgetIds: [String],
        widgetTitles: [String],
        promptText: String
    ) {
        self.operation = operation
        self.widgetIds = widgetIds
        self.widgetTitles = widgetTitles
        self.promptText = promptText
    }
}

/// 封装单轮对话写操作前捕获的桌面活跃组件、历史抽屉与原壁纸路径完整可回滚检查点。
public struct DesktopCheckpoint: Sendable, Equatable {
    public let activeWidgets: [WidgetInstance]
    public let archivedWidgets: [WidgetInstance]
    public let capturedAtMs: Int64
    public let previousWallpaperPath: String?

    /// 使用变更前的活跃组件数组、历史抽屉数组、捕获毫秒时间戳与可选原壁纸路径初始化检查点。
    public init(
        activeWidgets: [WidgetInstance],
        archivedWidgets: [WidgetInstance],
        capturedAtMs: Int64,
        previousWallpaperPath: String? = nil
    ) {
        self.activeWidgets = activeWidgets
        self.archivedWidgets = archivedWidgets
        self.capturedAtMs = capturedAtMs
        self.previousWallpaperPath = previousWallpaperPath
    }
}

/// 抽象异步处理对话式桌面助手消息、整轮撤销与会话重置的领域服务协议。
public protocol DesktopAssistantHandling: Sendable {
    /// 异步执行单轮对话式 Agent 编排并实时回调工具进度与权威状态快照刷新。
    func handleMessage(
        requestId: String,
        params: AssistantSendMessageParams,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async throws -> AssistantSendMessageResult

    /// 撤回指定会话的最近或指定变更轮次并恢复桌面检查点状态快照。
    func undoTurn(params: AssistantUndoTurnParams) async throws -> AssistantUndoTurnResult

    /// 清空指定会话的多轮对话历史、待确认锁定态与内存撤销检查点栈。
    func resetSession(params: AssistantResetSessionParams) async throws -> AssistantResetSessionResult
}

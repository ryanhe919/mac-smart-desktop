// 定义 assistant.sendMessage、assistant.undoTurn 与 assistant.resetSession 的 RPC 参数与结果模型。
import Foundation

/// 封装 assistant.sendMessage 方法携带的会话标识、用户消息与可选上下文及锁定确认项。
public struct AssistantSendMessageParams: Codable, Sendable, Equatable {
    public let sessionId: String
    public let message: String
    public let focusedWidgetId: String?
    public let confirmLockedIds: [String]?

    /// 使用会话标识、自然语言消息、可选聚焦组件标识与显式锁定确认列表初始化消息参数。
    public init(
        sessionId: String,
        message: String,
        focusedWidgetId: String? = nil,
        confirmLockedIds: [String]? = nil
    ) {
        self.sessionId = sessionId
        self.message = message
        self.focusedWidgetId = focusedWidgetId
        self.confirmLockedIds = confirmLockedIds
    }
}

/// 封装助手回复气泡内展示的单条可一键点击发起创造或跟进执行的创意提案。
public struct AssistantSuggestedAction: Codable, Sendable, Equatable {
    public let label: String
    public let prompt: String

    /// 使用胶囊短标签与点击发送的完整指令文本初始化创意跟进提案模型。
    public init(label: String, prompt: String) {
        self.label = label
        self.prompt = prompt
    }
}

/// 封装 assistant.sendMessage 收敛后返回的回复文本、工具摘要、视觉分、锁定确认、可选提案、步进轨迹与最新快照。
public struct AssistantSendMessageResult: Codable, Sendable, Equatable {
    public let sessionId: String
    public let turnId: String
    public let reply: String
    public let toolCalls: [AssistantToolCallSummary]
    public let canUndo: Bool
    public let visualScore: Int?
    public let pendingConfirmation: AssistantLockedConfirmation?
    public let suggestions: [AssistantSuggestedAction]?
    public let steps: [AssistantExecutionStep]?
    public let snapshot: StateSnapshot

    /// 使用会话轮次、回复文案、工具执行列表、撤销标志、视觉分、待确认锁定项、可选提案、步进轨迹与快照初始化结果。
    public init(
        sessionId: String,
        turnId: String,
        reply: String,
        toolCalls: [AssistantToolCallSummary],
        canUndo: Bool,
        visualScore: Int?,
        pendingConfirmation: AssistantLockedConfirmation?,
        suggestions: [AssistantSuggestedAction]? = nil,
        steps: [AssistantExecutionStep]? = nil,
        snapshot: StateSnapshot
    ) {
        self.sessionId = sessionId
        self.turnId = turnId
        self.reply = reply
        self.toolCalls = toolCalls
        self.canUndo = canUndo
        self.visualScore = visualScore
        self.pendingConfirmation = pendingConfirmation
        self.suggestions = (suggestions?.isEmpty == false) ? suggestions : nil
        if let steps, !steps.isEmpty {
            self.steps = Array(steps.prefix(CoreConstants.assistantMaxSteps))
        } else {
            self.steps = nil
        }
        self.snapshot = snapshot
    }

    /// 从 JSON 容器解码对话响应并在入口边界单次规范化可选建议与步骤数量上限。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            sessionId: container.decode(String.self, forKey: .sessionId),
            turnId: container.decode(String.self, forKey: .turnId),
            reply: container.decode(String.self, forKey: .reply),
            toolCalls: container.decode([AssistantToolCallSummary].self, forKey: .toolCalls),
            canUndo: container.decode(Bool.self, forKey: .canUndo),
            visualScore: container.decodeIfPresent(Int.self, forKey: .visualScore),
            pendingConfirmation: container.decodeIfPresent(
                AssistantLockedConfirmation.self,
                forKey: .pendingConfirmation
            ),
            suggestions: container.decodeIfPresent([AssistantSuggestedAction].self, forKey: .suggestions),
            steps: container.decodeIfPresent([AssistantExecutionStep].self, forKey: .steps),
            snapshot: container.decode(StateSnapshot.self, forKey: .snapshot)
        )
    }

    /// 将已钳制的对话响应编码为显式保留必填可空键并按需省略空可选字段的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(sessionId, forKey: .sessionId)
        try container.encode(turnId, forKey: .turnId)
        try container.encode(reply, forKey: .reply)
        try container.encode(toolCalls, forKey: .toolCalls)
        try container.encode(canUndo, forKey: .canUndo)
        try container.encode(visualScore, forKey: .visualScore)
        try container.encode(pendingConfirmation, forKey: .pendingConfirmation)
        try container.encodeIfPresent(suggestions, forKey: .suggestions)
        try container.encodeIfPresent(steps, forKey: .steps)
        try container.encode(snapshot, forKey: .snapshot)
    }

    /// 定义助手对话响应编解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case sessionId
        case turnId
        case reply
        case toolCalls
        case canUndo
        case visualScore
        case pendingConfirmation
        case suggestions
        case steps
        case snapshot
    }
}

/// 封装 assistant.undoTurn 方法携带的会话标识与可选目标撤销轮次标识。
public struct AssistantUndoTurnParams: Codable, Sendable, Equatable {
    public let sessionId: String
    public let turnId: String?

    /// 使用会话标识与可选轮次标识初始化整轮撤销请求参数。
    public init(sessionId: String, turnId: String? = nil) {
        self.sessionId = sessionId
        self.turnId = turnId
    }
}

/// 封装 assistant.undoTurn 原子恢复检查点后返回的撤销结果与权威快照。
public struct AssistantUndoTurnResult: Codable, Sendable, Equatable {
    public let sessionId: String
    public let undoneTurnId: String
    public let reply: String
    public let canUndo: Bool
    public let snapshot: StateSnapshot

    /// 使用会话标识、已撤销轮次标识、中文反馈文案、剩余可撤销标记与权威快照初始化结果。
    public init(
        sessionId: String,
        undoneTurnId: String,
        reply: String,
        canUndo: Bool,
        snapshot: StateSnapshot
    ) {
        self.sessionId = sessionId
        self.undoneTurnId = undoneTurnId
        self.reply = reply
        self.canUndo = canUndo
        self.snapshot = snapshot
    }
}

/// 封装 assistant.resetSession 方法携带的目标会话标识参数。
public struct AssistantResetSessionParams: Codable, Sendable, Equatable {
    public let sessionId: String

    /// 使用待清空的会话标识初始化会话重置请求参数。
    public init(sessionId: String) {
        self.sessionId = sessionId
    }
}

/// 封装 assistant.resetSession 成功清空上下文与撤销栈后的确认结果。
public struct AssistantResetSessionResult: Codable, Sendable, Equatable {
    public let sessionId: String
    public let cleared: Bool

    /// 使用已重置会话标识初始化会话清空结果。
    public init(sessionId: String, cleared: Bool = true) {
        self.sessionId = sessionId
        self.cleared = cleared
    }
}

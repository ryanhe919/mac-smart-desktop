// 定义对话式桌面 Agent 步进决策、十七工具强类型参数、锁定挂起态与会话历史模型。
import Foundation
import SmartDesktopCore

/// 表示单次移动或缩放工具调用指定的目标组件标识与期望网格矩形。
public struct AgentGridPlacement: Sendable, Equatable {
    public let widgetId: String
    public let rect: GridRect

    /// 使用目标组件标识与网格矩形初始化单条移动缩放条目。
    public init(widgetId: String, rect: GridRect) {
        self.widgetId = widgetId
        self.rect = rect
    }
}

/// 封装第十六号轻量外观换肤工具 style_widget 经单边界校验后的强类型参数集合。
public struct AgentStyleWidgetArguments: Sendable, Equatable {
    public let widgetId: String
    public let preset: WidgetStylePreset?
    public let backdropKind: WidgetBackdropKind?
    public let aiBackdropPrompt: String?
    public let builtinAssetId: String?
    public let blurRadiusPx: Double?
    public let opacity: Double?
    public let scrimStrength: WidgetBackdropScrimStrength?
    public let scrimOpacityFloor: Double?
    public let inkMode: WidgetInkMode?
    public let accentOverride: String?
    public let borderStyle: WidgetBorderStyle?
    public let cornerStyle: WidgetCornerStyle?
    public let density: WidgetDensity?
    public let decorations: WidgetDecorationsConfig?
    public let clearBackdrop: Bool?

    /// 使用目标组件标识与各项可选视觉预设、背景图及细节修饰参数初始化外观调整入参。
    public init(
        widgetId: String,
        preset: WidgetStylePreset? = nil,
        backdropKind: WidgetBackdropKind? = nil,
        aiBackdropPrompt: String? = nil,
        builtinAssetId: String? = nil,
        blurRadiusPx: Double? = nil,
        opacity: Double? = nil,
        scrimStrength: WidgetBackdropScrimStrength? = nil,
        scrimOpacityFloor: Double? = nil,
        inkMode: WidgetInkMode? = nil,
        accentOverride: String? = nil,
        borderStyle: WidgetBorderStyle? = nil,
        cornerStyle: WidgetCornerStyle? = nil,
        density: WidgetDensity? = nil,
        decorations: WidgetDecorationsConfig? = nil,
        clearBackdrop: Bool? = nil
    ) {
        self.widgetId = widgetId
        self.preset = preset
        self.backdropKind = backdropKind
        self.aiBackdropPrompt = aiBackdropPrompt
        self.builtinAssetId = builtinAssetId
        self.blurRadiusPx = blurRadiusPx
        self.opacity = opacity
        self.scrimStrength = scrimStrength
        self.scrimOpacityFloor = scrimOpacityFloor
        self.inkMode = inkMode
        self.accentOverride = accentOverride
        self.borderStyle = borderStyle
        self.cornerStyle = cornerStyle
        self.density = density
        self.decorations = decorations
        self.clearBackdrop = clearBackdrop
    }
}

/// 封装十七个正交原子工具在单一信任边界校验解码后的强类型入参枚举。
public enum AgentToolArguments: Sendable, Equatable {
    case listWidgets(includeArchived: Bool)
    case getWidgetDetail(widgetId: String)
    case captureWidgetSnapshot(widgetId: String)
    case captureDesktopSnapshot
    case archiveWidgets(widgetIds: [String])
    case restoreWidgets(widgetIds: [String], locked: Bool)
    case deleteWidgets(widgetIds: [String])
    case setWidgetLock(widgetIds: [String], locked: Bool)
    case moveResizeWidgets(placements: [AgentGridPlacement])
    case arrangeDesktopLayout(instruction: String?, includeLocked: Bool)
    case designWidget(prompt: String, preferredGrid: GridRect?)
    case beautifyOrEditWidget(widgetId: String, prompt: String, targetGrid: GridRect?)
    case generateAndApplyWallpaper(prompt: String, styleHint: String?, aspectRatio: String?)
    case designRustPluginWidget(prompt: String, preferredGrid: GridRect?)
    case editRustPluginWidget(widgetId: String, prompt: String, targetGrid: GridRect?)
    case saveUserPreference(action: UserMemoryMutationAction, key: String?, value: String?)
    case styleWidget(AgentStyleWidgetArguments)

    /// 返回当前强类型参数对应的规范工具名称枚举。
    public var toolName: AssistantToolName {
        switch self {
        case .listWidgets:
            .listWidgets
        case .getWidgetDetail:
            .getWidgetDetail
        case .captureWidgetSnapshot:
            .captureWidgetSnapshot
        case .captureDesktopSnapshot:
            .captureDesktopSnapshot
        case .archiveWidgets:
            .archiveWidgets
        case .restoreWidgets:
            .restoreWidgets
        case .deleteWidgets:
            .deleteWidgets
        case .setWidgetLock:
            .setWidgetLock
        case .moveResizeWidgets:
            .moveResizeWidgets
        case .arrangeDesktopLayout:
            .arrangeDesktopLayout
        case .designWidget:
            .designWidget
        case .beautifyOrEditWidget:
            .beautifyOrEditWidget
        case .generateAndApplyWallpaper:
            .generateAndApplyWallpaper
        case .designRustPluginWidget:
            .designRustPluginWidget
        case .editRustPluginWidget:
            .editRustPluginWidget
        case .saveUserPreference:
            .saveUserPreference
        case .styleWidget:
            .styleWidget
        }
    }
}

/// 表示模型在单步决策中规划执行的一条强类型工具调用计划。
public struct AgentPlannedToolCall: Sendable, Equatable {
    public let callId: String
    public let tool: AssistantToolName
    public let arguments: AgentToolArguments

    /// 使用调用标识、工具名称与强类型工具参数初始化计划调用模型。
    public init(callId: String, tool: AssistantToolName, arguments: AgentToolArguments) {
        self.callId = callId
        self.tool = tool
        self.arguments = arguments
    }
}

/// 封装单步 Agent 推理经单一边界解码校验后的强类型步进决策结果。
public struct AgentStepDecision: Sendable, Equatable {
    public let thoughtSummary: String
    public let toolCalls: [AgentPlannedToolCall]
    public let finishAfterTools: Bool
    public let finalReply: String?
    public let suggestions: [AssistantSuggestedAction]

    /// 使用步骤意图摘要、规划工具调用列表、快路径收敛标记、可选回复与创意提案初始化决策模型。
    public init(
        thoughtSummary: String,
        toolCalls: [AgentPlannedToolCall],
        finishAfterTools: Bool,
        finalReply: String?,
        suggestions: [AssistantSuggestedAction] = []
    ) {
        self.thoughtSummary = thoughtSummary
        self.toolCalls = toolCalls
        self.finishAfterTools = finishAfterTools
        self.finalReply = finalReply
        self.suggestions = suggestions
    }
}

/// 保存在会话内存中待次轮用户二次确认后精准续作的锁定操作上下文。
public struct PendingLockedAction: Sendable, Equatable {
    public let confirmation: AssistantLockedConfirmation
    public let pendingPlacements: [String: GridRect]
    public let pendingLayoutPrompt: String?
    public let createdAtMs: Int64

    /// 使用锁定确认载荷、可选挂起移动坐标、布局指令与时间戳初始化挂起锁定动作。
    public init(
        confirmation: AssistantLockedConfirmation,
        pendingPlacements: [String: GridRect] = [:],
        pendingLayoutPrompt: String? = nil,
        createdAtMs: Int64
    ) {
        self.confirmation = confirmation
        self.pendingPlacements = pendingPlacements
        self.pendingLayoutPrompt = pendingLayoutPrompt
        self.createdAtMs = createdAtMs
    }
}

/// 封装单个产生写操作的对话轮次与其操作前桌面检查点的绑定记录。
public struct AgentTurnCheckpointRecord: Sendable, Equatable {
    public let turnId: String
    public let checkpoint: DesktopCheckpoint

    /// 使用轮次标识与变更前桌面检查点初始化撤销栈记录。
    public init(turnId: String, checkpoint: DesktopCheckpoint) {
        self.turnId = turnId
        self.checkpoint = checkpoint
    }
}

/// 封装保存在会话多轮历史中的单轮精简问答与工具执行摘要记录（绝不含截图）。
public struct AgentConversationTurn: Sendable, Equatable {
    public let turnId: String
    public let userMessage: String
    public let assistantReply: String
    public let toolSummaries: [String]
    public let timestampMs: Int64

    /// 使用轮次标识、用户消息、助手回复、工具摘要列表与时间戳初始化历史记录。
    public init(
        turnId: String,
        userMessage: String,
        assistantReply: String,
        toolSummaries: [String],
        timestampMs: Int64
    ) {
        self.turnId = turnId
        self.userMessage = userMessage
        self.assistantReply = assistantReply
        self.toolSummaries = toolSummaries
        self.timestampMs = timestampMs
    }
}

/// 封装单次原子工具执行产生的摘要、模型观测文本、快照变更、临时截图与锁定挂起态。
public struct AgentToolExecutionOutput: Sendable, Equatable {
    public let summary: AssistantToolCallSummary
    public let observationForModel: String
    public let mutatedSnapshot: StateSnapshot?
    public let capturedImage: LLMImageAttachment?
    public let capturedWidgetId: String?
    public let visualScore: Int?
    public let pendingLockedAction: PendingLockedAction?
    public let errorKind: String?

    /// 使用工具摘要、模型观测文本及可选快照变更、多模态截图、视觉分与错误类型初始化输出。
    public init(
        summary: AssistantToolCallSummary,
        observationForModel: String,
        mutatedSnapshot: StateSnapshot? = nil,
        capturedImage: LLMImageAttachment? = nil,
        capturedWidgetId: String? = nil,
        visualScore: Int? = nil,
        pendingLockedAction: PendingLockedAction? = nil,
        errorKind: String? = nil
    ) {
        self.summary = summary
        self.observationForModel = observationForModel
        self.mutatedSnapshot = mutatedSnapshot
        self.capturedImage = capturedImage
        self.capturedWidgetId = capturedWidgetId
        self.visualScore = visualScore
        self.pendingLockedAction = pendingLockedAction
        self.errorKind = errorKind
    }
}

/// 封装单步推理结束后合并得到的强类型决策、脱敏完整思考文本与步骤标题。
struct AgentStepDecisionResult {
    let decision: AgentStepDecision
    let thinking: String?
    let title: String?
}

/// 保存单轮 ReAct 编排迭代期间的累计工具摘要、步进轨迹、观测、瞬时截图、视觉分与熔断状态。
struct AgentLoopState {
    var context: AgentTurnExecutionContext
    var toolSummaries: [AssistantToolCallSummary] = []
    var executionSteps: [AssistantExecutionStep] = []
    var observations: [String] = []
    var nextStepAttachments: [LLMImageAttachment] = []
    var latestVisualScore: Int?
    var latestPendingAction: PendingLockedAction?
    var latestSuggestions: [AssistantSuggestedAction] = []
    var consecutiveFailureKey: String?
    var consecutiveFailureCount: Int = 0
}

/// 汇总单步内所有工具执行后用于步进轨迹记录、快路径收敛与熔断决策的结果。
struct AgentStepBatchOutcome {
    var hadFailure: Bool = false
    var hadSkippedLocked: Bool = false
    var hasCapturedImage: Bool = false
    var circuitBreakerReply: String?
    var stepToolCalls: [AssistantToolCallSummary] = []
    var stepLogs: [String] = []
}

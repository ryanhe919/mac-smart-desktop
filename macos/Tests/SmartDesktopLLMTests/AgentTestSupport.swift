// 提供对话式桌面 Agent 测试共用的离屏取图记录桩、进度收集器、五组件桌面夹具与决策 JSON 构造器。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM

/// 记录按目标组件标识发起的单组件与整桌离屏截图调用并按序返回预设捕获结果的测试桩。
final class RecordingAgentVisualVerifier: VisualVerifying, @unchecked Sendable {
    private let lock = NSLock()
    private var widgetResult: VisualCaptureResult
    private var desktopResult: VisualCaptureResult
    private var requestedTargets: [String?] = []

    /// 使用单组件与整桌预设离屏捕获结果初始化记录型验证器桩。
    init(
        widgetResult: VisualCaptureResult = VisualCaptureResult(
            pngData: Data(LLMTestConstants.agentWidgetPNGBytes),
            domIssues: [],
            captureLatencyMs: LLMTestConstants.agentCaptureLatencyMs
        ),
        desktopResult: VisualCaptureResult = VisualCaptureResult(
            pngData: Data(LLMTestConstants.agentDesktopPNGBytes),
            domIssues: [],
            captureLatencyMs: LLMTestConstants.agentCaptureLatencyMs
        )
    ) {
        self.widgetResult = widgetResult
        self.desktopResult = desktopResult
    }

    /// 转发整桌离屏验证至带可选目标组件标识的统一方法。
    func verify(snapshot: StateSnapshot) async -> VisualCaptureResult {
        await verify(snapshot: snapshot, targetWidgetId: nil)
    }

    /// 记录目标组件标识并按是否指定单组件返回对应模拟截图结果。
    func verify(snapshot: StateSnapshot, targetWidgetId: String?) async -> VisualCaptureResult {
        lock.withLock {
            requestedTargets.append(targetWidgetId)
            return targetWidgetId == nil ? desktopResult : widgetResult
        }
    }

    /// 返回迄今记录的全部目标组件标识调用序列。
    func targets() -> [String?] {
        lock.withLock { requestedTargets }
    }
}

/// 在主线程收集对话 Agent 推送的全部实时进度事件与快照刷新回调。
@MainActor
final class AgentEventCollector {
    private(set) var progressEvents: [AssistantProgressPayload] = []
    private(set) var snapshots: [StateSnapshot] = []

    /// 追加单条助手进度负载。
    func recordProgress(_ payload: AssistantProgressPayload) {
        progressEvents.append(payload)
    }

    /// 追加单次快照变更回调。
    func recordSnapshot(_ snapshot: StateSnapshot) {
        snapshots.append(snapshot)
    }
}

/// 构造包含五个默认种子组件（显式锁定项目舱与速记便签锚点）且可选附带既有模拟时钟的内存 SQLite 桌面状态服务。
@MainActor
func makeAgentDesktopService(includeExistingClock: Bool) throws -> DesktopStateService {
    let database = try SQLiteDatabase.inMemory()
    guard let utc = TimeZone(identifier: LLMTestConstants.utcTimeZoneIdentifier) else {
        throw SmartDesktopError.internalError("Missing UTC timezone")
    }
    let service = try DesktopStateService(database: database, timeZoneProvider: { utc })
    _ = try service.setLocked(widgetId: M1SeedConstants.projectPodsId, locked: true)
    _ = try service.setLocked(widgetId: M1SeedConstants.quickNoteId, locked: true)
    if includeExistingClock {
        let clockWidget = makeAgentClockWidget()
        _ = try service.upsertGeneratedWidget(clockWidget, isNew: true)
    }
    return service
}

/// 构造带表盘的模拟时钟沙箱组件夹具（默认未锁定且可验证不重复新建）。
func makeAgentClockWidget(locked: Bool = false) -> WidgetInstance {
    let html = LLMTestConstants.agentClockHTML
    let bundle = SandboxMetadata(
        bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
        html: html,
        cspProfile: CoreConstants.sandboxStrictCSPProfile,
        auditedAt: LLMTestConstants.auditTimestampMs,
        contentHash: String(repeating: "a", count: LLMTestConstants.expectedSHA256Length)
    )
    return WidgetInstance(
        id: LLMTestConstants.agentClockWidgetId,
        title: LLMTestConstants.agentClockWidgetTitle,
        source: .userPrompt,
        status: .active,
        locked: locked,
        sizeHint: .small,
        grid: GridRect(x: 4, y: 0, w: 2, h: 2),
        priorityScore: 0.9,
        userPrompt: LLMTestConstants.agentClockPrompt,
        capabilities: WidgetCapabilities(subscriptions: [.systemTime], actions: [], storage: false),
        state: ["dialStyle": .string("minimal")],
        version: LLMTestConstants.initialWidgetVersion,
        createdAt: LLMTestConstants.auditTimestampMs,
        updatedAt: LLMTestConstants.auditTimestampMs,
        lastInteractedAt: LLMTestConstants.auditTimestampMs,
        payload: .sandbox(bundle)
    )
}

/// 使用指定单步决策与可选专职生成脚本队列构造离线隔离的大模型网关。
func makeAgentGateway(
    stepOutputs: [Result<String, SmartDesktopError>],
    generationOutputs: [Result<String, SmartDesktopError>] = []
) -> (gateway: LLMGateway, provider: TaskScriptedProvider) {
    var queues: [LLMTaskKind: [Result<String, SmartDesktopError>]] = [.agentStep: stepOutputs]
    if !generationOutputs.isEmpty {
        queues[.widgetSchemaGen] = generationOutputs
        queues[.widgetSandboxCodeGen] = generationOutputs
    }
    let provider = TaskScriptedProvider(id: LLMConstants.providerIdAntigravity, queues: queues)
    let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
    let gateway = LLMGateway(
        preferences: AIProviderPreferences(routeMode: .cliOnly, primaryCLI: .antigravity),
        antigravityProvider: provider,
        codexProvider: unused,
        localProvider: unused,
        geminiProvider: unused
    )
    return (gateway, provider)
}

/// 将单步工具调用列表、可选创意提案与收敛参数编码为合法的 AgentStepDecision JSON 字符串。
func encodeAgentStepJSON(
    toolCalls: [[String: Any]] = [],
    finishAfterTools: Bool = false,
    finalReply: String? = nil,
    thoughtSummary: String = "plan",
    suggestions: [[String: Any]]? = nil
) throws -> String {
    var payload: [String: Any] = [
        "thoughtSummary": thoughtSummary,
        "toolCalls": toolCalls,
        "finishAfterTools": finishAfterTools,
        "finalReply": finalReply ?? NSNull(),
    ]
    if let suggestions {
        payload["suggestions"] = suggestions
    }
    let data = try JSONSerialization.data(withJSONObject: payload)
    guard let text = String(data: data, encoding: .utf8) else {
        throw SmartDesktopError.internalError("Failed encoding agent step JSON")
    }
    return text
}

/// 构造单条带强类型默认空参数位的原子工具调用字典。
func makeAgentToolCallDict(
    callId: String,
    tool: AssistantToolName,
    arguments: [String: Any] = [:]
) -> [String: Any] {
    [
        "callId": callId,
        "tool": tool.rawValue,
        "arguments": arguments,
    ]
}

/// 封装向 DesktopAgentService 发送单轮消息并收集事件返回结果的便捷调用器。
@MainActor
func sendAgentTurn(
    service: DesktopAgentService,
    sessionId: String = LLMTestConstants.agentSessionPrimary,
    message: String,
    focusedWidgetId: String? = nil,
    confirmLockedIds: [String]? = nil
) async throws -> (result: AssistantSendMessageResult, collector: AgentEventCollector) {
    let collector = AgentEventCollector()
    let params = AssistantSendMessageParams(
        sessionId: sessionId,
        message: message,
        focusedWidgetId: focusedWidgetId,
        confirmLockedIds: confirmLockedIds
    )
    let result = try await service.handleMessage(
        requestId: LLMTestConstants.agentRequestId,
        params: params,
        onProgress: { payload in collector.recordProgress(payload) },
        onSnapshotChanged: { snapshot in collector.recordSnapshot(snapshot) }
    )
    return (result, collector)
}

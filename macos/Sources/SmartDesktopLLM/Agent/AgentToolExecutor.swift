// 负责分发十七个正交原子工具、维护轮次检查点触发状态并强制执行锁定守卫与反绕过复锁。
import Foundation
import OSLog
import SmartDesktopCore

/// 保存单轮对话工具执行期间共享的锁定守卫、工作态、轮次截止时间、检查点标记与本轮单组件特写截图上下文。
public struct AgentTurnExecutionContext: Sendable {
    public let sessionId: String
    public let turnId: String
    public let userMessage: String
    public let lockedGuard: LockedWidgetGuard
    public let workContextDescription: String?
    public let turnDeadlineMs: Int64?
    public var hasSavedCheckpoint: Bool
    public var lastCapturedWidgetImage: (widgetId: String, image: LLMImageAttachment)?

    /// 使用会话轮次标识、用户原文、锁定守卫、可选工作态描述与轮次截止时间戳初始化单轮工具执行上下文。
    public init(
        sessionId: String,
        turnId: String,
        userMessage: String,
        lockedGuard: LockedWidgetGuard,
        workContextDescription: String? = nil,
        turnDeadlineMs: Int64? = nil
    ) {
        self.sessionId = sessionId
        self.turnId = turnId
        self.userMessage = userMessage
        self.lockedGuard = lockedGuard
        self.workContextDescription = workContextDescription
        self.turnDeadlineMs = turnDeadlineMs
        hasSavedCheckpoint = false
        lastCapturedWidgetImage = nil
    }
}

/// 协调执行十七个正交原子工具并统一封装摘要、模型观测、快照变更与锁定挂起状态。
public final class AgentToolExecutor: Sendable {
    let store: DesktopStateService
    let gateway: LLMGateway
    let sessionStore: AgentSessionStore
    let visualVerifier: (any VisualVerifying)?
    let critiqueService: VisualCritiqueService
    let singleWidgetRefiner: SingleWidgetVisualRefiner
    let promptBuilder: PromptTemplateBuilder
    let auditor: SandboxCodeAuditor
    let layoutSolver: LayoutSolver
    let aestheticEvaluator: LayoutAestheticEvaluator
    let wallpaperManager: (any WallpaperManaging)?
    let rustPluginGenerationService: RustPluginGenerationService?
    let assetStore: (any WidgetAssetStoring)?
    let diagnosticsRecorder: DiagnosticsRecorder?
    let redactor: PrivacyRedactor
    let clock: any ClockProtocol
    let logger = AppLogger.logger(for: .llm)

    /// 使用权威存储、大模型网关、会话存储、可选离屏验证与视觉精修器、壁纸管理器、Rust 插件服务、背景图资产库与诊断记录器初始化工具执行器。
    public init(
        store: DesktopStateService,
        gateway: LLMGateway,
        sessionStore: AgentSessionStore,
        visualVerifier: (any VisualVerifying)? = nil,
        visualCritiqueService: VisualCritiqueService? = nil,
        singleWidgetRefiner: SingleWidgetVisualRefiner? = nil,
        promptBuilder: PromptTemplateBuilder = PromptTemplateBuilder(),
        auditor: SandboxCodeAuditor = SandboxCodeAuditor(),
        layoutSolver: LayoutSolver = LayoutSolver(),
        aestheticEvaluator: LayoutAestheticEvaluator = LayoutAestheticEvaluator(),
        redactor: PrivacyRedactor = PrivacyRedactor(),
        clock: any ClockProtocol = SystemClock(),
        wallpaperManager: (any WallpaperManaging)? = nil,
        rustPluginGenerationService: RustPluginGenerationService? = nil,
        assetStore: (any WidgetAssetStoring)? = nil,
        diagnosticsRecorder: DiagnosticsRecorder? = nil
    ) {
        self.store = store
        self.gateway = gateway
        self.sessionStore = sessionStore
        self.visualVerifier = visualVerifier
        let resolvedCritique = visualCritiqueService ?? VisualCritiqueService(
            gateway: gateway,
            visualVerifier: visualVerifier,
            clock: clock,
            redactor: redactor
        )
        critiqueService = resolvedCritique
        self.singleWidgetRefiner = singleWidgetRefiner ?? SingleWidgetVisualRefiner(
            gateway: gateway,
            visualVerifier: visualVerifier,
            critiqueService: resolvedCritique,
            promptBuilder: promptBuilder,
            auditor: auditor,
            layoutSolver: layoutSolver,
            diagnosticsRecorder: diagnosticsRecorder,
            clock: clock
        )
        self.promptBuilder = promptBuilder
        self.auditor = auditor
        self.layoutSolver = layoutSolver
        self.aestheticEvaluator = aestheticEvaluator
        self.wallpaperManager = wallpaperManager
        self.rustPluginGenerationService = rustPluginGenerationService
        self.assetStore = assetStore
        self.diagnosticsRecorder = diagnosticsRecorder
        self.redactor = redactor
        self.clock = clock
    }

    /// 按强类型工具参数分发执行单个原子工具并返回结构化执行结果，支持透传工具内部进度。
    public func execute(
        call: AgentPlannedToolCall,
        context: inout AgentTurnExecutionContext,
        onProgress: (@Sendable (String) async -> Void)? = nil
    ) async -> AgentToolExecutionOutput {
        do {
            return try await executeCancellable(call: call, context: &context, onProgress: onProgress)
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindCancelled,
                summary: LLMConstants.agentToolCancelledSummary
            )
        }
    }

    /// 按强类型工具参数分发执行单个原子工具，在协作任务取消时直接传播 CancellationError。
    func executeCancellable(
        call: AgentPlannedToolCall,
        context: inout AgentTurnExecutionContext,
        onProgress: (@Sendable (String) async -> Void)? = nil
    ) async throws -> AgentToolExecutionOutput {
        try Task.checkCancellation()
        if let readOutput = await executeReadToolIfMatched(call: call, context: &context) {
            return readOutput
        }
        if let lifecycleOutput = await executeLifecycleOrLayoutToolIfMatched(call: call, context: &context) {
            return lifecycleOutput
        }
        if let wallpaperOutput = try await executeWallpaperToolIfMatched(call: call, context: &context) {
            return wallpaperOutput
        }
        if let memoryOutput = await executeMemoryToolIfMatched(call: call, context: &context) {
            return memoryOutput
        }
        if let styleOutput = try await executeStyleToolIfMatched(call: call, context: &context) {
            return styleOutput
        }
        return try await executeDesignTool(call: call, context: &context, onProgress: onProgress)
    }

    /// 在本轮首次产生纯小组件写变更前保存活跃组件与历史抽屉检查点且绝不记录壁纸路径。
    func ensureCheckpointSaved(context: inout AgentTurnExecutionContext) async {
        guard !context.hasSavedCheckpoint else {
            return
        }
        await pushWidgetCheckpoint(sessionId: context.sessionId, turnId: context.turnId)
        context.hasSavedCheckpoint = true
    }

    /// 构造供异步落盘前钩子复用的延迟检查点保存闭包及认领状态，避免失败生成污染撤销栈。
    func makeDeferredCheckpointAction(
        for context: AgentTurnExecutionContext
    ) -> (claim: DeferredCheckpointClaim, onBeforePersist: @Sendable () async -> Void) {
        let claim = DeferredCheckpointClaim(alreadySaved: context.hasSavedCheckpoint)
        let sessionId = context.sessionId
        let turnId = context.turnId
        let action: @Sendable () async -> Void = { [weak self] in
            guard let self, claim.claimOnce() else {
                return
            }
            await self.pushWidgetCheckpoint(sessionId: sessionId, turnId: turnId)
        }
        return (claim, action)
    }

    /// 采集当前桌面活跃组件与历史抽屉快照并压入指定会话撤销栈。
    private func pushWidgetCheckpoint(sessionId: String, turnId: String) async {
        let snapshot = await loadSnapshot()
        let checkpoint = DesktopCheckpoint(
            activeWidgets: snapshot.widgets,
            archivedWidgets: snapshot.archivedWidgets,
            capturedAtMs: clock.nowTimestampMs(),
            previousWallpaperPath: nil
        )
        await sessionStore.pushCheckpoint(
            AgentTurnCheckpointRecord(turnId: turnId, checkpoint: checkpoint),
            for: sessionId
        )
    }

    /// 若本轮初始锁定组件在同轮被解锁后又遭拦截，强制恢复其锁定标记彻底阻断绕过。
    func restoreBypassedLocksIfNeeded(
        skippedIds: [String],
        context: AgentTurnExecutionContext
    ) async -> StateSnapshot? {
        let bypassed = skippedIds.filter { context.lockedGuard.initiallyLockedIds.contains($0) }
        guard !bypassed.isEmpty else {
            return nil
        }
        return await relockBypassedWidgetsOnMain(ids: bypassed)
    }

    /// 在主线程检查并重新锁定在同轮内曾被静默解锁的受保护组件。
    @MainActor
    private func relockBypassedWidgetsOnMain(ids: [String]) -> StateSnapshot? {
        var didRelock = false
        for widgetId in ids {
            if let widget = store.widget(id: widgetId), !widget.locked {
                _ = try? store.setLocked(widgetId: widgetId, locked: true)
                didRelock = true
            }
        }
        return didRelock ? store.currentSnapshot() : nil
    }

    /// 在主线程读取当前桌面权威状态快照。
    @MainActor
    func loadSnapshot() -> StateSnapshot {
        store.currentSnapshot()
    }

    /// 在主线程读取当前持久化缓存的本地用户偏好记忆列表。
    @MainActor
    func loadUserMemories() -> [UserMemoryItem] {
        store.currentUserMemories()
    }

    /// 构造受协议长度约束的工具调用摘要并去重受影响组件标识。
    func makeSummary(
        callId: String,
        tool: AssistantToolName,
        status: AssistantToolCallStatus,
        summary: String,
        affectedWidgetIds: [String]
    ) -> AssistantToolCallSummary {
        var seen: Set<String> = []
        let uniqueIds = affectedWidgetIds.filter { !$0.isEmpty && seen.insert($0).inserted }
        let safeText = String(summary.prefix(CoreConstants.assistantMaxToolSummaryLength))
        return AssistantToolCallSummary(
            callId: String(callId.prefix(CoreConstants.assistantMaxCallIdLength)),
            tool: tool,
            status: status,
            summary: safeText.isEmpty ? tool.rawValue : safeText,
            affectedWidgetIds: uniqueIds
        )
    }

    /// 构造工具执行失败时的标准化结果、可选视觉分、模型观测明细与工具错误类别。
    func makeFailedOutput(
        call: AgentPlannedToolCall,
        errorKind: String,
        summary: String,
        affectedWidgetIds: [String] = [],
        visualScore: Int? = nil,
        observationDetail: String? = nil
    ) -> AgentToolExecutionOutput {
        let detailSuffix = observationDetail.flatMap { text -> String? in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : " | \(trimmed)"
        } ?? ""
        let observation = clampedObservation(
            "[\(call.callId) \(call.tool.rawValue) FAILED(\(errorKind))] \(summary)\(detailSuffix)"
        )
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .failed,
                summary: summary,
                affectedWidgetIds: affectedWidgetIds
            ),
            observationForModel: observation,
            visualScore: visualScore,
            errorKind: errorKind
        )
    }

    /// 将回传给下一推理步的工具观测文本裁剪至上限长度以内。
    func clampedObservation(_ text: String) -> String {
        String(text.prefix(LLMConstants.agentMaxToolResultChars))
    }
}

/// 线程安全记录延迟检查点钩子是否已真正落盘以便调用方同步更新轮次上下文标记。
final class DeferredCheckpointClaim: @unchecked Sendable {
    private let lock = NSLock()
    private var alreadySaved: Bool
    private var savedDuringHook = false

    /// 使用当前轮次是否已存在检查点的初始状态初始化延迟检查点认领器。
    init(alreadySaved: Bool) {
        self.alreadySaved = alreadySaved
    }

    /// 原子认领唯一一次检查点写入权，仅在尚未保存过检查点时返回 true。
    func claimOnce() -> Bool {
        lock.withLock {
            guard !alreadySaved else {
                return false
            }
            alreadySaved = true
            savedDuringHook = true
            return true
        }
    }

    /// 返回本次延迟钩子是否实际向撤销栈写入了新检查点。
    var didSave: Bool {
        lock.withLock { savedDuringHook }
    }
}

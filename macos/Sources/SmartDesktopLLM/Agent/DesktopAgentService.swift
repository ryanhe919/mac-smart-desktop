// 实现四通道统一结构化 ReAct 对话式桌面 Agent 服务、八步上限、两次熔断与十轮撤销闭环。
import Foundation
import OSLog
import SmartDesktopCore

/// 协调多轮对话会话、十六个原子工具调度、锁定二次确认守卫、实时进度推送与整轮撤销的核心服务。
public final class DesktopAgentService: DesktopAssistantHandling, Sendable {
    let store: any SnapshotStoring
    let gateway: LLMGateway
    let sessionStore: AgentSessionStore
    let toolExecutor: AgentToolExecutor
    let promptBuilder: AgentPromptBuilder
    let stepCodec: AgentStepCodec
    let wallpaperManager: (any WallpaperManaging)?
    let autoReplaceWallpaperEnabled: @Sendable () async -> Bool
    let workContextProvider: @Sendable () async -> String?
    let diagnosticsRecorder: DiagnosticsRecorder?
    let clock: any ClockProtocol
    let logger = AppLogger.logger(for: .llm)

    /// 使用状态存储、大模型网关、会话存储、可选离屏验证器、壁纸管理器、工作态提供器、Rust 插件生成服务、背景图资产库与诊断记录器初始化对话 Agent 服务。
    public init(
        store: any SnapshotStoring,
        gateway: LLMGateway,
        sessionStore: AgentSessionStore = AgentSessionStore(),
        visualVerifier: (any VisualVerifying)? = nil,
        layoutDesignService: AILayoutDesignService? = nil,
        promptBuilder: AgentPromptBuilder = AgentPromptBuilder(),
        stepCodec: AgentStepCodec = AgentStepCodec(),
        diagnosticsRecorder: DiagnosticsRecorder? = nil,
        clock: any ClockProtocol = SystemClock(),
        wallpaperManager: (any WallpaperManaging)? = nil,
        autoReplaceWallpaperEnabled: @escaping @Sendable () async -> Bool = { true },
        workContextProvider: @escaping @Sendable () async -> String? = { nil },
        rustPluginGenerationService: RustPluginGenerationService? = nil,
        assetStore: (any WidgetAssetStoring)? = nil
    ) {
        self.store = store
        self.gateway = gateway
        self.sessionStore = sessionStore
        self.wallpaperManager = wallpaperManager
        self.autoReplaceWallpaperEnabled = autoReplaceWallpaperEnabled
        self.workContextProvider = workContextProvider
        toolExecutor = AgentToolExecutor(
            store: store,
            gateway: gateway,
            sessionStore: sessionStore,
            visualVerifier: visualVerifier,
            layoutDesignService: layoutDesignService,
            clock: clock,
            wallpaperManager: wallpaperManager,
            rustPluginGenerationService: rustPluginGenerationService,
            assetStore: assetStore,
            diagnosticsRecorder: diagnosticsRecorder
        )
        self.promptBuilder = promptBuilder
        self.stepCodec = stepCodec
        self.diagnosticsRecorder = diagnosticsRecorder
        self.clock = clock
    }

    /// 异步执行单轮对话式桌面 Agent 编排并推送实时进度与画布刷新事件。
    public func handleMessage(
        requestId: String,
        params: AssistantSendMessageParams,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async throws -> AssistantSendMessageResult {
        let turnId = makeTurnId()
        let initialSnapshot = await loadSnapshot()
        let previousPending = await sessionStore.awaitingConfirmation(for: params.sessionId)
        await sessionStore.setAwaitingConfirmation(nil, for: params.sessionId)
        let lockedGuard = LockedWidgetGuard(
            initialSnapshot: initialSnapshot,
            previousPending: previousPending,
            params: params
        )
        do {
            return try await runTurnPipeline(
                turnId: turnId,
                params: params,
                previousPending: previousPending,
                lockedGuard: lockedGuard,
                onProgress: onProgress,
                onSnapshotChanged: onSnapshotChanged
            )
        } catch {
            throw await reportTurnError(
                error,
                requestId: requestId,
                sessionId: params.sessionId,
                turnId: turnId,
                onProgress: onProgress
            )
        }
    }

    /// 撤回指定会话的最近或指定变更轮次并原子恢复组件检查点与原桌面壁纸。
    public func undoTurn(params: AssistantUndoTurnParams) async throws -> AssistantUndoTurnResult {
        guard let record = await sessionStore.popCheckpoint(for: params.sessionId, turnId: params.turnId) else {
            throw SmartDesktopError.invalidParams("当前会话没有可撤回的桌面变更检查点")
        }
        await sessionStore.setAwaitingConfirmation(nil, for: params.sessionId)
        var restored = try await restoreCheckpointOnMain(record.checkpoint)
        if let previousPath = record.checkpoint.previousWallpaperPath,
           !previousPath.isEmpty,
           let wallpaperManager {
            do {
                try await wallpaperManager.applyWallpaper(atPath: previousPath)
                restored = await loadSnapshot()
            } catch {
                let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
                logger.warning("Failed restoring previous wallpaper on undo: \(reason, privacy: .public)")
            }
        }
        let canUndo = await sessionStore.hasCheckpoint(for: params.sessionId)
        return AssistantUndoTurnResult(
            sessionId: params.sessionId,
            undoneTurnId: record.turnId,
            reply: LLMConstants.agentUndoReply,
            canUndo: canUndo,
            snapshot: restored
        )
    }

    /// 清空指定会话的多轮上下文历史、挂起锁定确认态与内存撤销检查点栈。
    public func resetSession(params: AssistantResetSessionParams) async throws -> AssistantResetSessionResult {
        await sessionStore.reset(sessionId: params.sessionId)
        return AssistantResetSessionResult(sessionId: params.sessionId, cleared: true)
    }

    /// 返回当前全部会话撤销检查点栈中仍引用的组件背景图资产标识集合。
    public func referencedWidgetAssetRefs() async -> Set<String> {
        await sessionStore.referencedWidgetAssetRefs()
    }

    /// 优先尝试显式二次确认快路径，否则进入最多六步结构化 ReAct 循环。
    private func runTurnPipeline(
        turnId: String,
        params: AssistantSendMessageParams,
        previousPending: PendingLockedAction?,
        lockedGuard: LockedWidgetGuard,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async throws -> AssistantSendMessageResult {
        if let quickResult = try await tryRunQuickConfirmPath(
            turnId: turnId,
            params: params,
            previousPending: previousPending,
            lockedGuard: lockedGuard,
            onProgress: onProgress,
            onSnapshotChanged: onSnapshotChanged
        ) {
            return quickResult
        }
        let workContext = await workContextProvider()
        let turnDeadlineMs = computeTurnDeadlineMs()
        let context = AgentTurnExecutionContext(
            sessionId: params.sessionId,
            turnId: turnId,
            userMessage: params.message,
            lockedGuard: lockedGuard,
            workContextDescription: workContext,
            turnDeadlineMs: turnDeadlineMs
        )
        return try await runBoundedReActSteps(
            params: params,
            previousPending: previousPending,
            initialState: AgentLoopState(context: context),
            onProgress: onProgress,
            onSnapshotChanged: onSnapshotChanged
        )
    }

    /// 在八步上限与单轮总预算约束内执行结构化 ReAct 迭代，超限或预算不足时安全收口返回。
    private func runBoundedReActSteps(
        params: AssistantSendMessageParams,
        previousPending: PendingLockedAction?,
        initialState: AgentLoopState,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async throws -> AssistantSendMessageResult {
        var state = initialState
        let turnDeadlineMs = state.context.turnDeadlineMs ?? computeTurnDeadlineMs()
        for stepIndex in 0 ..< LLMConstants.agentMaxSteps {
            if stepIndex > 0, isTurnBudgetLow(deadlineMs: turnDeadlineMs) {
                logTurnBudgetConverged(turnId: state.context.turnId, stepIndex: stepIndex, deadlineMs: turnDeadlineMs)
                return await finalizeTurn(
                    params: params,
                    reply: LLMConstants.agentTurnBudgetExceededReply,
                    stepIndex: stepIndex,
                    state: state,
                    onProgress: onProgress
                )
            }
            if let finished = try await runSingleReActStep(
                stepIndex: stepIndex,
                params: params,
                previousPending: previousPending,
                state: &state,
                onProgress: onProgress,
                onSnapshotChanged: onSnapshotChanged
            ) {
                return finished
            }
        }
        return await finalizeTurn(
            params: params,
            reply: LLMConstants.agentMaxStepsReply,
            stepIndex: LLMConstants.agentMaxSteps,
            state: state,
            onProgress: onProgress
        )
    }

    /// 按当前时钟与单轮总预算秒数计算本轮对话的硬截止 Unix 毫秒时间戳。
    private func computeTurnDeadlineMs() -> Int64 {
        let budgetMs = Int64((LLMConstants.agentTurnBudgetSeconds * CoreConstants.millisecondsPerSecond).rounded())
        return clock.nowTimestampMs() + budgetMs
    }

    /// 判断当前剩余轮次时间是否已低于开启下一推理步所需的最小预算门槛。
    private func isTurnBudgetLow(deadlineMs: Int64) -> Bool {
        let remainingMs = deadlineMs - clock.nowTimestampMs()
        let remainingSeconds = TimeInterval(remainingMs) / CoreConstants.millisecondsPerSecond
        return remainingSeconds < LLMConstants.agentMinStepRemainingSeconds
    }

    /// 记录因单轮总预算不足而提前安全收口的结构化日志。
    private func logTurnBudgetConverged(turnId: String, stepIndex: Int, deadlineMs: Int64) {
        let remainingMs = deadlineMs - clock.nowTimestampMs()
        let remainingSec = Int(max(0, (TimeInterval(remainingMs) / CoreConstants.millisecondsPerSecond).rounded(.down)))
        logger.info(
            """
            Agent turn stopped by turn budget: \
            turn=\(turnId, privacy: .public) \
            nextStep=\(stepIndex, privacy: .public) \
            remaining=\(remainingSec, privacy: .public)s
            """
        )
    }

    /// 执行单步模型决策、记录步进轨迹、批量工具调用与熔断及快路径判定，收敛时返回最终对话结果。
    private func runSingleReActStep(
        stepIndex: Int,
        params: AssistantSendMessageParams,
        previousPending: PendingLockedAction?,
        state: inout AgentLoopState,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async throws -> AssistantSendMessageResult? {
        let stepStartMs = clock.nowTimestampMs()
        let stepResult = try await requestStepDecision(
            stepIndex: stepIndex,
            params: params,
            previousPending: previousPending,
            state: &state,
            onProgress: onProgress
        )
        let decision = stepResult.decision
        if !decision.suggestions.isEmpty {
            state.latestSuggestions = decision.suggestions
        }
        if decision.toolCalls.isEmpty {
            appendExecutionStep(
                stepIndex: stepIndex, title: stepResult.title, thinking: stepResult.thinking,
                toolCalls: [], logs: [], stepStartMs: stepStartMs, into: &state
            )
            let reply = decision.finalReply ?? LLMConstants.agentFallbackReplyDone
            return await finalizeTurn(
                params: params, reply: reply, stepIndex: stepIndex, state: state, onProgress: onProgress
            )
        }
        let outcome = await executeStepToolCalls(
            decision.toolCalls,
            stepIndex: stepIndex,
            params: params,
            state: &state,
            onProgress: onProgress,
            onSnapshotChanged: onSnapshotChanged
        )
        appendExecutionStep(
            stepIndex: stepIndex, title: stepResult.title, thinking: stepResult.thinking,
            toolCalls: outcome.stepToolCalls, logs: outcome.stepLogs, stepStartMs: stepStartMs, into: &state
        )
        guard let finalReply = resolveStepCompletionReply(decision: decision, outcome: outcome, state: state) else {
            return nil
        }
        return await finalizeTurn(
            params: params, reply: finalReply, stepIndex: stepIndex, state: state, onProgress: onProgress
        )
    }

    /// 按熔断结果或快路径条件解析本步收敛回复，需继续下一步推理时返回 nil。
    private func resolveStepCompletionReply(
        decision: AgentStepDecision,
        outcome: AgentStepBatchOutcome,
        state: AgentLoopState
    ) -> String? {
        if let breakerReply = outcome.circuitBreakerReply {
            return breakerReply
        }
        guard shouldFinishViaFastPath(decision: decision, outcome: outcome) else {
            return nil
        }
        return decision.finalReply ?? buildFallbackSummaryReply(state.toolSummaries)
    }

    /// 推送思考进度、流式调用四通道模型获取本步决策、异常时排空思考流并融合脱敏思考与标题。
    private func requestStepDecision(
        stepIndex: Int,
        params: AssistantSendMessageParams,
        previousPending: PendingLockedAction?,
        state: inout AgentLoopState,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void
    ) async throws -> AgentStepDecisionResult {
        await emitStepThinkingStart(
            stepIndex: stepIndex,
            sessionId: params.sessionId,
            turnId: state.context.turnId,
            onProgress: onProgress
        )
        let request = await buildStepRequest(
            stepIndex: stepIndex,
            params: params,
            previousPending: previousPending,
            state: &state
        )
        let redactor = PrivacyRedactor()
        let coordinator = AgentThinkingStreamCoordinator(
            sessionId: params.sessionId,
            turnId: state.context.turnId,
            stepIndex: stepIndex,
            redactor: redactor,
            clock: clock,
            onProgress: onProgress
        )
        let gatewayDeadlineMs = await gateway.resolvedDeadlineMs(from: state.context.turnDeadlineMs, localClock: clock)
        let (response, decision, streamed) = try await runDecisionStreamingCall(
            request: request,
            deadlineMs: gatewayDeadlineMs,
            coordinator: coordinator
        )
        return await finalizeStepDecisionThinking(
            decision: decision,
            streamed: streamed,
            responseThinking: response.thinking,
            stepIndex: stepIndex,
            params: params,
            turnId: state.context.turnId,
            redactor: redactor,
            onProgress: onProgress
        )
    }

    /// 执行单步流式模型请求与决策解码，发生任意错误时先排空取消思考流再重抛。
    private func runDecisionStreamingCall(
        request: LLMRequest,
        deadlineMs: Int64?,
        coordinator: AgentThinkingStreamCoordinator
    ) async throws -> (LLMResponse, AgentStepDecision, AgentStreamedThinkingResult) {
        do {
            let response = try await gateway.complete(request, deadlineMs: deadlineMs) { event in
                coordinator.handle(event)
            }
            let decision = try stepCodec.decodeDecision(from: response.content)
            let streamed = await coordinator.finishAndCollect()
            return (response, decision, streamed)
        } catch {
            await coordinator.cancelAndDrain()
            throw error
        }
    }
}

// 扩展 DesktopAgentService 实现显式锁定二次确认快路径、单步批量工具调度与连续失败熔断。
import Foundation
import SmartDesktopCore

/// 为 DesktopAgentService 扩展显式二次确认续作路径与批量工具执行逻辑。
extension DesktopAgentService {
    /// 当请求携带有效 confirmLockedIds 且命中上一轮挂起操作时直接确定性续作无需再调模型。
    func tryRunQuickConfirmPath(
        turnId: String,
        params: AssistantSendMessageParams,
        previousPending: PendingLockedAction?,
        lockedGuard: LockedWidgetGuard,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async throws -> AssistantSendMessageResult? {
        guard let confirmIds = params.confirmLockedIds, !confirmIds.isEmpty, let previousPending else {
            return nil
        }
        let confirmedOrder = previousPending.confirmation.widgetIds.filter { confirmIds.contains($0) }
        guard !confirmedOrder.isEmpty,
              let call = buildQuickConfirmToolCall(
                  pending: previousPending,
                  confirmedIds: confirmedOrder,
                  fallbackMessage: params.message
              ) else {
            return nil
        }
        return await executeQuickConfirmCall(
            call: call,
            turnId: turnId,
            params: params,
            lockedGuard: lockedGuard,
            onProgress: onProgress,
            onSnapshotChanged: onSnapshotChanged
        )
    }

    /// 顺序执行单步规划的全部原子工具、实时推送进度与快照并检查连续两次同类失败熔断。
    func executeStepToolCalls(
        _ calls: [AgentPlannedToolCall],
        stepIndex: Int,
        params: AssistantSendMessageParams,
        state: inout AgentLoopState,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async -> AgentStepBatchOutcome {
        var outcome = AgentStepBatchOutcome()
        let logCollector = AgentStepLogCollector()
        for call in calls {
            let output = await runSingleToolWithProgress(
                call: call,
                stepIndex: stepIndex,
                params: params,
                context: &state.context,
                logCollector: logCollector,
                onProgress: onProgress,
                onSnapshotChanged: onSnapshotChanged
            )
            recordToolOutput(output, into: &state, stepOutcome: &outcome)
            if let breakerReply = updateCircuitBreaker(output: output, call: call, state: &state) {
                outcome.circuitBreakerReply = breakerReply
                outcome.stepLogs = logCollector.snapshot()
                return outcome
            }
        }
        outcome.stepLogs = logCollector.snapshot()
        return outcome
    }

    /// 推送运行中进度、执行单条原子工具、收集去重子步骤日志并在快照变化时实时回调画布刷新。
    func runSingleToolWithProgress(
        call: AgentPlannedToolCall,
        stepIndex: Int,
        params: AssistantSendMessageParams,
        context: inout AgentTurnExecutionContext,
        logCollector: AgentStepLogCollector? = nil,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async -> AgentToolExecutionOutput {
        let sessionId = params.sessionId
        let turnId = context.turnId
        let runningMsg = LLMConstants.agentToolRunningMessageMap[call.tool.rawValue] ?? call.tool.rawValue
        await emitToolProgress(
            sessionId: sessionId, turnId: turnId, phase: .toolRunning,
            stepIndex: stepIndex, call: call, message: runningMsg, onProgress: onProgress
        )
        let output = await toolExecutor.execute(call: call, context: &context) { message in
            let recorded = logCollector?.record(message)
                ?? String(message.prefix(CoreConstants.assistantMaxProgressMessageLength))
            guard !recorded.isEmpty else {
                return
            }
            await self.emitToolProgress(
                sessionId: sessionId, turnId: turnId, phase: .toolRunning,
                stepIndex: stepIndex, call: call, message: recorded, onProgress: onProgress
            )
        }
        if let mutated = output.mutatedSnapshot {
            await notifySnapshotChanged(mutated, onSnapshotChanged: onSnapshotChanged)
        }
        await emitToolProgress(
            sessionId: sessionId, turnId: turnId, phase: progressPhase(for: output.summary.status),
            stepIndex: stepIndex, call: call, message: output.summary.summary, onProgress: onProgress
        )
        return output
    }

    /// 构造单条工具级进度负载并投递至主线程进度回调。
    private func emitToolProgress(
        sessionId: String,
        turnId: String,
        phase: AssistantProgressPhase,
        stepIndex: Int,
        call: AgentPlannedToolCall,
        message: String,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void
    ) async {
        await emitProgress(
            AssistantProgressPayload(
                sessionId: sessionId,
                turnId: turnId,
                phase: phase,
                stepIndex: stepIndex,
                tool: call.tool,
                callId: call.callId,
                message: message
            ),
            onProgress: onProgress
        )
    }

    /// 判断本步是否满足单步批量快路径收敛条件从而省去额外终结大模型调用。
    func shouldFinishViaFastPath(
        decision: AgentStepDecision,
        outcome: AgentStepBatchOutcome
    ) -> Bool {
        decision.finishAfterTools && !outcome.hadFailure && !outcome.hadSkippedLocked && !outcome.hasCapturedImage
    }

    /// 执行显式二次确认快路径构造的单条原子工具调用、记录步进轨迹并完成轮次收敛。
    private func executeQuickConfirmCall(
        call: AgentPlannedToolCall,
        turnId: String,
        params: AssistantSendMessageParams,
        lockedGuard: LockedWidgetGuard,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async -> AssistantSendMessageResult {
        let stepStartMs = clock.nowTimestampMs()
        await emitProgress(
            AssistantProgressPayload(
                sessionId: params.sessionId, turnId: turnId, phase: .thinking,
                stepIndex: 0, message: LLMConstants.agentProgressConfirmQuick
            ),
            onProgress: onProgress
        )
        let context = AgentTurnExecutionContext(
            sessionId: params.sessionId, turnId: turnId, userMessage: params.message, lockedGuard: lockedGuard
        )
        var state = AgentLoopState(context: context)
        let logCollector = AgentStepLogCollector()
        let output = await runSingleToolWithProgress(
            call: call, stepIndex: 0, params: params, context: &state.context,
            logCollector: logCollector, onProgress: onProgress, onSnapshotChanged: onSnapshotChanged
        )
        state.toolSummaries.append(output.summary)
        state.latestVisualScore = output.visualScore
        state.latestPendingAction = output.pendingLockedAction
        appendExecutionStep(
            stepIndex: 0, title: LLMConstants.agentQuickConfirmStepTitle, thinking: nil,
            toolCalls: [output.summary], logs: logCollector.snapshot(), stepStartMs: stepStartMs, into: &state
        )
        return await finalizeTurn(
            params: params, reply: output.summary.summary, stepIndex: 0, state: state, onProgress: onProgress
        )
    }

    /// 将单条工具执行结果合并至轮次状态与本步快路径判定标记。
    private func recordToolOutput(
        _ output: AgentToolExecutionOutput,
        into state: inout AgentLoopState,
        stepOutcome: inout AgentStepBatchOutcome
    ) {
        state.toolSummaries.append(output.summary)
        stepOutcome.stepToolCalls.append(output.summary)
        state.observations.append(output.observationForModel)
        if let score = output.visualScore {
            state.latestVisualScore = score
        }
        if let pending = output.pendingLockedAction {
            state.latestPendingAction = pending
        }
        if let image = output.capturedImage {
            state.nextStepAttachments = [image]
            stepOutcome.hasCapturedImage = true
        }
        if output.summary.status == .failed {
            stepOutcome.hadFailure = true
        } else if output.summary.status == .skippedLocked {
            stepOutcome.hadSkippedLocked = true
        }
    }

    /// 更新同类工具错误连续失败计数器并在达到两次上限时立即返回熔断文案。
    private func updateCircuitBreaker(
        output: AgentToolExecutionOutput,
        call: AgentPlannedToolCall,
        state: inout AgentLoopState
    ) -> String? {
        guard output.summary.status == .failed else {
            state.consecutiveFailureKey = nil
            state.consecutiveFailureCount = 0
            return nil
        }
        let key = "\(call.tool.rawValue):\(output.errorKind ?? "error")"
        state.consecutiveFailureCount = (key == state.consecutiveFailureKey) ? state.consecutiveFailureCount + 1 : 1
        state.consecutiveFailureKey = key
        guard state.consecutiveFailureCount >= LLMConstants.agentMaxConsecutiveFailures else {
            return nil
        }
        AppLogger.warning(
            category: .llm,
            "Agent circuit breaker tripped",
            detail: "key=\(key) count=\(state.consecutiveFailureCount)"
        )
        return String(format: LLMConstants.agentCircuitBreakerReplyFormat, call.tool.rawValue)
    }

    /// 根据上一轮挂起的锁定操作与交集确认标识构造直接续作的强类型原子工具调用。
    private func buildQuickConfirmToolCall(
        pending: PendingLockedAction,
        confirmedIds: [String],
        fallbackMessage: String
    ) -> AgentPlannedToolCall? {
        let callId = LLMConstants.agentQuickConfirmCallId
        switch pending.confirmation.operation {
        case .archive:
            return AgentPlannedToolCall(
                callId: callId,
                tool: .archiveWidgets,
                arguments: .archiveWidgets(widgetIds: confirmedIds)
            )
        case .delete:
            return AgentPlannedToolCall(
                callId: callId,
                tool: .deleteWidgets,
                arguments: .deleteWidgets(widgetIds: confirmedIds)
            )
        case .moveResize:
            let placements = confirmedIds.compactMap { id in
                pending.pendingPlacements[id].map { AgentGridPlacement(widgetId: id, rect: $0) }
            }
            guard !placements.isEmpty else {
                return nil
            }
            return AgentPlannedToolCall(
                callId: callId,
                tool: .moveResizeWidgets,
                arguments: .moveResizeWidgets(placements: placements)
            )
        case .arrangeLayout:
            let prompt = pending.pendingLayoutPrompt ?? fallbackMessage
            return AgentPlannedToolCall(
                callId: callId,
                tool: .arrangeDesktopLayout,
                arguments: .arrangeDesktopLayout(instruction: prompt, includeLocked: true)
            )
        }
    }

    /// 将工具执行结果状态映射为对应的助手进度阶段枚举。
    private func progressPhase(for status: AssistantToolCallStatus) -> AssistantProgressPhase {
        switch status {
        case .completed:
            .toolDone
        case .skippedLocked:
            .toolSkipped
        case .failed:
            .toolError
        }
    }
}

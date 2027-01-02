// 扩展 DesktopAgentService 实现轮次收敛、异常进度上报、诊断记录与主线程状态桥接。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 DesktopAgentService 扩展轮次收尾、回复规范化、诊断写入与主线程状态读写辅助方法。
extension DesktopAgentService {
    /// 持久化会话历史与挂起锁定态、记录脱敏诊断、推送就绪事件并组装权威对话返回结果。
    func finalizeTurn(
        params: AssistantSendMessageParams,
        reply: String,
        stepIndex: Int,
        state: AgentLoopState,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void
    ) async -> AssistantSendMessageResult {
        await sessionStore.setAwaitingConfirmation(state.latestPendingAction, for: params.sessionId)
        let finalizedReply = normalizeFinalReply(reply, pendingConfirmation: state.latestPendingAction?.confirmation)
        let turnRecord = AgentConversationTurn(
            turnId: state.context.turnId,
            userMessage: params.message,
            assistantReply: finalizedReply,
            toolSummaries: state.toolSummaries.map(\.summary),
            timestampMs: clock.nowTimestampMs()
        )
        await sessionStore.appendTurn(turnRecord, for: params.sessionId)
        let canUndo = await sessionStore.hasCheckpoint(for: params.sessionId)
        let snapshot = await loadSnapshot()
        recordTurnDiagnostics(state: state, snapshot: snapshot)
        await emitProgress(
            AssistantProgressPayload(
                sessionId: params.sessionId,
                turnId: state.context.turnId,
                phase: .ready,
                stepIndex: stepIndex,
                message: LLMConstants.agentProgressReady
            ),
            onProgress: onProgress
        )
        return AssistantSendMessageResult(
            sessionId: params.sessionId,
            turnId: state.context.turnId,
            reply: finalizedReply,
            toolCalls: state.toolSummaries,
            canUndo: canUndo,
            visualScore: state.latestVisualScore,
            pendingConfirmation: state.latestPendingAction?.confirmation,
            suggestions: state.latestSuggestions.isEmpty ? nil : state.latestSuggestions,
            steps: state.executionSteps.isEmpty ? nil : state.executionSteps,
            snapshot: snapshot
        )
    }

    /// 推送单步 ReAct 推理开始的思考阶段状态提示事件。
    func emitStepThinkingStart(
        stepIndex: Int,
        sessionId: String,
        turnId: String,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void
    ) async {
        let thinkingText = stepIndex == 0
            ? LLMConstants.agentProgressThinking
            : String(format: LLMConstants.agentProgressNextStepFormat, stepIndex + 1)
        await emitProgress(
            AssistantProgressPayload(
                sessionId: sessionId,
                turnId: turnId,
                phase: .thinking,
                stepIndex: stepIndex,
                message: thinkingText
            ),
            onProgress: onProgress
        )
    }

    /// 收集当前桌面上下文、对话历史与瞬时附件并构建单步推理请求。
    func buildStepRequest(
        stepIndex: Int,
        params: AssistantSendMessageParams,
        previousPending: PendingLockedAction?,
        state: inout AgentLoopState
    ) async -> LLMRequest {
        let snapshot = await loadSnapshot()
        let history = await sessionStore.history(for: params.sessionId)
        let userMemories = await loadUserMemories()
        let autoReplaceWallpaper = await autoReplaceWallpaperEnabled()
        let attachments = state.nextStepAttachments
        state.nextStepAttachments = []
        return promptBuilder.buildStepRequest(
            snapshot: snapshot,
            params: params,
            history: history,
            previousPending: previousPending,
            lockedGuard: state.context.lockedGuard,
            stepObservations: state.observations,
            stepIndex: stepIndex,
            attachments: attachments,
            autoReplaceWallpaper: autoReplaceWallpaper,
            workContextDescription: state.context.workContextDescription,
            userMemories: userMemories
        )
    }

    /// 脱敏决策摘要与响应直出思考回退、按需补发思考进度事件并组装步骤思考与标题。
    func finalizeStepDecisionThinking(
        decision: AgentStepDecision,
        streamed: AgentStreamedThinkingResult,
        responseThinking: String?,
        stepIndex: Int,
        params: AssistantSendMessageParams,
        turnId: String,
        redactor: PrivacyRedactor,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void
    ) async -> AgentStepDecisionResult {
        let fallbackResponseThinking = resolvedFallbackResponseThinking(
            streamed: streamed,
            rawResponseThinking: responseThinking,
            redactor: redactor
        )
        let redactedSummary = redactor.redactText(decision.thoughtSummary)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !streamed.hadNativeThinking, let fallbackResponseThinking {
            await emitProgress(
                AssistantProgressPayload(
                    sessionId: params.sessionId,
                    turnId: turnId,
                    phase: .thinkingDelta,
                    stepIndex: stepIndex,
                    message: LLMConstants.agentThinkingStreamMessage,
                    thinking: fallbackResponseThinking
                ),
                onProgress: onProgress
            )
        } else if !streamed.hadNativeThinking, !redactedSummary.isEmpty {
            let boundedMsg = String(redactedSummary.prefix(CoreConstants.assistantMaxProgressMessageLength))
            let boundedThinking = String(redactedSummary.prefix(CoreConstants.assistantMaxThinkingLength))
            await emitProgress(
                AssistantProgressPayload(
                    sessionId: params.sessionId,
                    turnId: turnId,
                    phase: .thinking,
                    stepIndex: stepIndex,
                    message: boundedMsg,
                    thinking: boundedThinking
                ),
                onProgress: onProgress
            )
        }
        let effectiveThinking = streamed.thinking ?? fallbackResponseThinking
        let mergedThinking = mergeRedactedThinking(streamed: effectiveThinking, summary: redactedSummary)
        let stepTitle = resolveStepTitle(summary: redactedSummary, toolCalls: decision.toolCalls, stepIndex: stepIndex)
        return AgentStepDecisionResult(decision: decision, thinking: mergedThinking, title: stepTitle)
    }

    /// 在流式未捕获思考但模型响应直出思考文本时执行脱敏截断并返回回退思考文本。
    private func resolvedFallbackResponseThinking(
        streamed: AgentStreamedThinkingResult,
        rawResponseThinking: String?,
        redactor: PrivacyRedactor
    ) -> String? {
        guard streamed.thinking == nil, let rawResponseThinking else {
            return nil
        }
        let redacted = redactor.redactText(rawResponseThinking).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !redacted.isEmpty else {
            return nil
        }
        return String(redacted.prefix(CoreConstants.assistantMaxThinkingLength))
    }

    /// 汇总本步耗时、状态、脱敏思考与工具日志并追加至轮次步进轨迹数组。
    func appendExecutionStep(
        stepIndex: Int,
        title: String?,
        thinking: String?,
        toolCalls: [AssistantToolCallSummary],
        logs: [String],
        stepStartMs: Int64,
        into state: inout AgentLoopState
    ) {
        let elapsed = Int(clamping: clock.nowTimestampMs() - stepStartMs)
        let status = resolveStepStatus(for: toolCalls)
        let step = AssistantExecutionStep(
            stepIndex: stepIndex,
            title: title,
            thinking: thinking,
            status: status,
            durationMs: elapsed,
            toolCalls: toolCalls,
            logs: logs.isEmpty ? nil : logs
        )
        state.executionSteps.append(step)
    }

    /// 去重合并原生流式思考与决策摘要并截断至协议上限 4000 字符。
    func mergeRedactedThinking(streamed: String?, summary: String) -> String? {
        let primary = (streamed ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let secondary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if primary.isEmpty, secondary.isEmpty {
            return nil
        }
        let combined: String
        if primary.isEmpty {
            combined = secondary
        } else if secondary.isEmpty || primary.contains(secondary) {
            combined = primary
        } else {
            combined = "\(primary)\n\n\(secondary)"
        }
        return String(combined.prefix(CoreConstants.assistantMaxThinkingLength))
    }

    /// 提取脱敏决策首行、首个工具提示或默认步骤编号作为步骤轨迹标题。
    func resolveStepTitle(
        summary: String,
        toolCalls: [AgentPlannedToolCall],
        stepIndex: Int
    ) -> String {
        if let firstLine = summary.components(separatedBy: .newlines)
            .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            .first(where: { !$0.isEmpty }) {
            return String(firstLine.prefix(CoreConstants.assistantMaxProgressMessageLength))
        }
        if let firstTool = toolCalls.first,
           let label = LLMConstants.agentToolRunningMessageMap[firstTool.tool.rawValue] {
            return String(label.prefix(CoreConstants.assistantMaxProgressMessageLength))
        }
        return String(format: LLMConstants.agentDefaultStepTitleFormat, stepIndex + 1)
    }

    /// 按本步全部工具执行结果汇总单步状态（失败优先，其次锁定跳过，其余完成）。
    private func resolveStepStatus(for toolCalls: [AssistantToolCallSummary]) -> AssistantToolCallStatus {
        if toolCalls.contains(where: { $0.status == .failed }) {
            return .failed
        }
        if toolCalls.contains(where: { $0.status == .skippedLocked }) {
            return .skippedLocked
        }
        return .completed
    }

    /// 记录脱敏轮次异常日志、向画布广播脱敏错误态进度并返回规范化领域错误。
    func reportTurnError(
        _ error: any Error,
        requestId: String,
        sessionId: String,
        turnId: String,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void
    ) async -> SmartDesktopError {
        let redactor = toolExecutor.redactor
        let domainError = (error as? SmartDesktopError)
            ?? .internalError(redactor.redactText(error.localizedDescription))
        let reason = redactor.redactText(domainError.userMessage)
        AppLogger.error(category: .llm, "Agent turn failed (req=\(requestId))", detail: reason)
        await emitProgress(
            AssistantProgressPayload(
                sessionId: sessionId,
                turnId: turnId,
                phase: .error,
                stepIndex: 0,
                message: String(reason.prefix(CoreConstants.assistantMaxProgressMessageLength)),
                errorCode: domainError.code
            ),
            onProgress: onProgress
        )
        return redactedDomainError(domainError, redactedMessage: reason)
    }

    /// 当原错误消息含脱敏变更时按同错误码替换为脱敏后消息，防止调用方泄露敏感错误明细。
    private func redactedDomainError(_ error: SmartDesktopError, redactedMessage: String) -> SmartDesktopError {
        guard redactedMessage != error.userMessage else {
            return error
        }
        switch error {
        case .llmUnavailable:
            return .llmUnavailable(redactedMessage)
        case .llmInvalidOutput:
            return .llmInvalidOutput(redactedMessage)
        case .internalError:
            return .internalError(redactedMessage)
        default:
            return error
        }
    }

    /// 基于本轮工具执行摘要生成简短确定性兜底中文回复。
    func buildFallbackSummaryReply(_ summaries: [AssistantToolCallSummary]) -> String {
        let joined = summaries.map(\.summary).joined(separator: "；")
        return joined.isEmpty ? LLMConstants.agentFallbackReplyDone : joined
    }

    /// 生成全局唯一的对话轮次标识。
    func makeTurnId() -> String {
        let suffix = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
            .prefix(LLMConstants.agentTurnIdHexLength)
        return "\(LLMConstants.agentTurnIdPrefix)\(suffix)"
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

    /// 在主线程原子恢复桌面检查点至权威存储与 SQLite。
    @MainActor
    func restoreCheckpointOnMain(_ checkpoint: DesktopCheckpoint) throws -> StateSnapshot {
        try store.restoreCheckpoint(checkpoint, updatedAtMs: clock.nowTimestampMs())
    }

    /// 在主线程回调推送助手实时进度事件。
    @MainActor
    func emitProgress(
        _ payload: AssistantProgressPayload,
        onProgress: @MainActor @Sendable (AssistantProgressPayload) -> Void
    ) {
        onProgress(payload)
    }

    /// 在主线程回调推送桌面快照即时刷新事件。
    @MainActor
    func notifySnapshotChanged(
        _ snapshot: StateSnapshot,
        onSnapshotChanged: @MainActor @Sendable (StateSnapshot) -> Void
    ) {
        onSnapshotChanged(snapshot)
    }

    /// 规范化最终中文回复并在存在未确认锁定项且回复遗漏确认提示时自动补全提示语。
    private func normalizeFinalReply(
        _ rawReply: String,
        pendingConfirmation: AssistantLockedConfirmation?
    ) -> String {
        var text = rawReply.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            text = LLMConstants.agentFallbackReplyDone
        }
        if let confirmation = pendingConfirmation,
           !text.contains(LLMConstants.agentReplyConfirmToken),
           !text.contains(LLMConstants.agentReplyLockedToken) {
            text = "\(text)\n\(confirmation.promptText)"
        }
        return String(text.prefix(CoreConstants.assistantMaxReplyLength))
    }

    /// 向可选诊断记录器写入本轮脱敏桌面布局与工具执行摘要。
    private func recordTurnDiagnostics(state: AgentLoopState, snapshot: StateSnapshot) {
        guard let diagnosticsRecorder, !state.toolSummaries.isEmpty else {
            return
        }
        let toolNames = state.toolSummaries.map(\.tool.rawValue).joined(separator: ",")
        let scorePart = state.latestVisualScore.map { " score=\($0)/100" } ?? ""
        diagnosticsRecorder.recordLayoutDecision(
            trigger: LLMConstants.agentDecisionTrigger,
            activeCount: snapshot.widgets.count,
            archivedCount: snapshot.archivedWidgets.count,
            lockedCount: snapshot.widgets.filter(\.locked).count,
            summary: "tools=[\(toolNames)]\(scorePart)",
            timestampMs: clock.nowTimestampMs()
        )
    }
}

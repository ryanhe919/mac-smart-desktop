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
        let boundedStep = min(stepIndex, CoreConstants.assistantMaxStepIndex)
        await emitProgress(
            AssistantProgressPayload(
                sessionId: params.sessionId,
                turnId: state.context.turnId,
                phase: .ready,
                stepIndex: boundedStep,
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
            snapshot: snapshot
        )
    }

    /// 记录轮次异常日志、向画布广播错误态进度并返回规范化领域错误。
    func reportTurnError(
        _ error: any Error,
        requestId: String,
        sessionId: String,
        turnId: String,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void
    ) async -> SmartDesktopError {
        let domainError = (error as? SmartDesktopError) ?? .internalError(error.localizedDescription)
        let reason = domainError.userMessage
        logger.error("Agent turn failed req=\(requestId, privacy: .public): \(reason, privacy: .public)")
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
        return domainError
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

// 扩展 AgentToolExecutor 实现受锁定守卫与五维美学评估保护的桌面 Bento 重排工具。
import Foundation
import SmartDesktopCore

/// 为 AgentToolExecutor 扩展桌面全局与局部 Bento 重排原子工具。
extension AgentToolExecutor {
    /// 工具 10：经锁定守卫拦截后执行 Bento 美学重排并输出五维视觉评分。
    func executeArrangeDesktopLayout(
        call: AgentPlannedToolCall,
        instruction: String?,
        includeLocked: Bool,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        guard !snapshot.widgets.isEmpty else {
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .completed,
                    summary: "当前桌面暂无活跃组件，无需重排",
                    affectedWidgetIds: []
                ),
                observationForModel: "[\(call.callId) arrange_desktop_layout OK] empty desktop",
                visualScore: CoreConstants.aestheticMaxTotalScore
            )
        }
        let effectivePrompt = instruction ?? context.userMessage
        let allLocked = snapshot.widgets.allSatisfy { context.lockedGuard.isProtectedLocked($0) }
        let wantsLocked = includeLocked
            || layoutDesignService.shouldAllowMovingLocked(prompt: effectivePrompt, activeWidgets: snapshot.widgets)
        if allLocked || wantsLocked {
            return await executeGuardedArrangeLayout(
                call: call,
                snapshot: snapshot,
                instruction: effectivePrompt,
                context: &context
            )
        }
        return await executeUnlockedOnlyArrangeLayout(
            call: call,
            snapshot: snapshot,
            instruction: effectivePrompt,
            context: &context
        )
    }

    /// 在全桌重排或全锁定场景下执行锁定守卫拦截并对放行子集求解最优 Bento 布局。
    private func executeGuardedArrangeLayout(
        call: AgentPlannedToolCall,
        snapshot: StateSnapshot,
        instruction: String,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let decision = context.lockedGuard.evaluate(operation: .arrangeLayout, targets: snapshot.widgets)
        let relockedSnapshot = await restoreBypassedLocksIfNeeded(
            skippedIds: decision.skippedLockedIds,
            context: context
        )
        let workingSnapshot = relockedSnapshot ?? snapshot
        if decision.allowedIds.isEmpty, let confirmation = decision.confirmation {
            let pending = PendingLockedAction(
                confirmation: confirmation,
                pendingLayoutPrompt: instruction,
                createdAtMs: clock.nowTimestampMs()
            )
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .skippedLocked,
                    summary: "桌面全部组件均已锁定，需二次确认后方可重排",
                    affectedWidgetIds: []
                ),
                observationForModel: "[\(call.callId) arrange_desktop_layout SKIPPED_LOCKED] "
                    + "prompt=\"\(confirmation.promptText)\"",
                mutatedSnapshot: relockedSnapshot,
                pendingLockedAction: pending
            )
        }
        return await solveAndCommitArrange(
            call: call,
            snapshot: workingSnapshot,
            instruction: instruction,
            decision: decision,
            context: &context
        )
    }

    /// 仅对未锁定活跃组件求解 Bento 美学排布并保持已锁定锚点纹丝不动。
    private func executeUnlockedOnlyArrangeLayout(
        call: AgentPlannedToolCall,
        snapshot: StateSnapshot,
        instruction: String,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let unlockedIds = snapshot.widgets.filter { !context.lockedGuard.isProtectedLocked($0) }.map(\.id)
        let decision = LockedGuardDecision(
            allowedIds: unlockedIds,
            skippedLockedIds: [],
            skippedLockedTitles: [],
            confirmation: nil
        )
        return await solveAndCommitArrange(
            call: call,
            snapshot: snapshot,
            instruction: instruction,
            decision: decision,
            context: &context
        )
    }

    /// 为放行组件集合求解最优 Bento 排布、原子落盘并计算最新五维视觉评分。
    private func solveAndCommitArrange(
        call: AgentPlannedToolCall,
        snapshot: StateSnapshot,
        instruction: String,
        decision: LockedGuardDecision,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let allowedSet = Set(decision.allowedIds)
        let hasConfirmedLocked = decision.allowedIds.contains {
            context.lockedGuard.isConfirmed(widgetId: $0, for: .arrangeLayout)
        }
        let solved = solveConstrainedBentoPlacements(snapshot: snapshot, movableIds: allowedSet)
        await ensureCheckpointSaved(context: &context)
        do {
            let updated = try await applyLayoutOnMain(placements: solved, allowMovingLocked: hasConfirmedLocked)
            let originalArea = snapshot.widgets.reduce(0) { $0 + $1.grid.w * $1.grid.h }
            let report = aestheticEvaluator.evaluate(
                grid: updated.grid,
                widgets: updated.widgets,
                maxAllowedAreaOverride: originalArea
            )
            return buildArrangeLayoutOutput(
                call: call,
                decision: decision,
                instruction: instruction,
                updated: updated,
                score: report.overallScore
            )
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindPlacementConflict,
                summary: "重排桌面布局失败：\(error.localizedDescription)"
            )
        }
    }

    /// 在仅允许移动指定子集的前提下借助 Bento 求解器计算高美学分且零重叠坐标映射。
    private func solveConstrainedBentoPlacements(
        snapshot: StateSnapshot,
        movableIds: Set<String>
    ) -> [String: GridRect] {
        let virtualWidgets = snapshot.widgets.map { widget -> WidgetInstance in
            var copy = widget
            copy.locked = !movableIds.contains(widget.id)
            return copy
        }
        let solved = layoutSolver.solveBentoPlacements(
            grid: snapshot.grid,
            widgets: virtualWidgets,
            allowMovingLocked: false
        )
        return Dictionary(uniqueKeysWithValues: snapshot.widgets.compactMap { widget in
            guard movableIds.contains(widget.id), let target = solved[widget.id] else {
                return nil
            }
            return (widget.id, target)
        })
    }

    /// 构造桌面重排工具的完成或带锁定确认的综合结果。
    private func buildArrangeLayoutOutput(
        call: AgentPlannedToolCall,
        decision: LockedGuardDecision,
        instruction: String,
        updated: StateSnapshot,
        score: Int
    ) -> AgentToolExecutionOutput {
        if let confirmation = decision.confirmation {
            let pending = PendingLockedAction(
                confirmation: confirmation,
                pendingLayoutPrompt: instruction,
                createdAtMs: clock.nowTimestampMs()
            )
            let summaryText = "已重排 \(decision.allowedIds.count) 个未锁定组件（评分 \(score)/100），"
                + "已跳过 \(decision.skippedLockedIds.count) 个锁定项待确认"
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .skippedLocked,
                    summary: summaryText,
                    affectedWidgetIds: decision.allowedIds
                ),
                observationForModel: "[\(call.callId) arrange_desktop_layout SKIPPED_LOCKED] "
                    + "visualScore=\(score)/100 prompt=\"\(confirmation.promptText)\"",
                mutatedSnapshot: updated,
                visualScore: score,
                pendingLockedAction: pending
            )
        }
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: "已完成桌面 Bento 重排（美学评分 \(score)/100）",
                affectedWidgetIds: decision.allowedIds
            ),
            observationForModel: "[\(call.callId) arrange_desktop_layout OK] visualScore=\(score)/100",
            mutatedSnapshot: updated,
            visualScore: score
        )
    }
}

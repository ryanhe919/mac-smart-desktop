// 扩展 AgentToolExecutor 实现精准移动缩放原子工具与共享网格边界校验能力。
import Foundation
import SmartDesktopCore

/// 为 AgentToolExecutor 扩展受锁定守卫与零重叠校验保护的精准移动缩放工具。
extension AgentToolExecutor {
    /// 工具 9：校验边界、最小尺寸、零重叠与锁定守卫后精确移动或缩放目标组件。
    func executeMoveResizeWidgets(
        call: AgentPlannedToolCall,
        placements: [AgentGridPlacement],
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        if let boundsError = validatePlacementBounds(placements, grid: snapshot.grid) {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindInvalidPlacement,
                summary: boundsError
            )
        }
        let activeById = Dictionary(uniqueKeysWithValues: snapshot.widgets.map { ($0.id, $0) })
        let requestedMap = Dictionary(placements.map { ($0.widgetId, $0.rect) }) { _, latest in latest }
        let matchedWidgets = placements.compactMap { activeById[$0.widgetId] }
        guard !matchedWidgets.isEmpty else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "未在活跃桌面中找到待移动或缩放的目标组件"
            )
        }
        let decision = context.lockedGuard.evaluate(operation: .moveResize, targets: matchedWidgets)
        let relockedSnapshot = await restoreBypassedLocksIfNeeded(
            skippedIds: decision.skippedLockedIds,
            context: context
        )
        return await commitMoveResizeDecision(
            call: call,
            decision: decision,
            requestedMap: requestedMap,
            relockedSnapshot: relockedSnapshot,
            context: &context
        )
    }

    /// 提交经锁定守卫分流的精准移动坐标变更并封装挂起坐标供次轮确认精准续作。
    private func commitMoveResizeDecision(
        call: AgentPlannedToolCall,
        decision: LockedGuardDecision,
        requestedMap: [String: GridRect],
        relockedSnapshot: StateSnapshot?,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let allowedPlacements = Dictionary(
            uniqueKeysWithValues: decision.allowedIds.compactMap { id in requestedMap[id].map { (id, $0) } }
        )
        let skippedPlacements = Dictionary(
            uniqueKeysWithValues: decision.skippedLockedIds.compactMap { id in requestedMap[id].map { (id, $0) } }
        )
        let confirmedLockedIds = decision.allowedIds.filter {
            context.lockedGuard.initiallyLockedIds.contains($0)
                && context.lockedGuard.isConfirmed(widgetId: $0, for: .moveResize)
        }
        var latestSnapshot = relockedSnapshot
        if !allowedPlacements.isEmpty {
            await ensureCheckpointSaved(context: &context)
            do {
                latestSnapshot = try await applyLocalReflowOnMain(
                    placements: allowedPlacements,
                    allowMovingLocked: !confirmedLockedIds.isEmpty
                )
            } catch {
                return makeFailedOutput(
                    call: call,
                    errorKind: LLMConstants.agentErrorKindPlacementConflict,
                    summary: "目标坐标与锁定组件冲突或桌面无合法空位：\(error.localizedDescription)"
                )
            }
        }
        return buildMoveResizeOutput(
            call: call,
            decision: decision,
            skippedPlacements: skippedPlacements,
            mutatedSnapshot: latestSnapshot
        )
    }

    /// 构造精准移动缩放工具的完成或跳过锁定结果。
    private func buildMoveResizeOutput(
        call: AgentPlannedToolCall,
        decision: LockedGuardDecision,
        skippedPlacements: [String: GridRect],
        mutatedSnapshot: StateSnapshot?
    ) -> AgentToolExecutionOutput {
        if let confirmation = decision.confirmation {
            let pending = PendingLockedAction(
                confirmation: confirmation,
                pendingPlacements: skippedPlacements,
                createdAtMs: clock.nowTimestampMs()
            )
            let summaryText = decision.allowedIds.isEmpty
                ? "已跳过 \(decision.skippedLockedIds.count) 个已锁定组件的移动缩放（需二次确认）"
                : "已调整 \(decision.allowedIds.count) 个未锁定组件，并跳过 \(decision.skippedLockedIds.count) 个锁定项"
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .skippedLocked,
                    summary: summaryText,
                    affectedWidgetIds: decision.allowedIds
                ),
                observationForModel: "[\(call.callId) move_resize_widgets SKIPPED_LOCKED] "
                    + "prompt=\"\(confirmation.promptText)\"",
                mutatedSnapshot: mutatedSnapshot,
                pendingLockedAction: pending
            )
        }
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: "已调整 \(decision.allowedIds.count) 个组件的位置与尺寸",
                affectedWidgetIds: decision.allowedIds
            ),
            observationForModel: "[\(call.callId) move_resize_widgets OK] "
                + "moved=[\(decision.allowedIds.joined(separator: ","))]",
            mutatedSnapshot: mutatedSnapshot
        )
    }

    /// 校验全部待移动缩放矩形满足最小 2x2 尺寸且完整落在画布网格边界内。
    func validatePlacementBounds(_ placements: [AgentGridPlacement], grid: GridConfig) -> String? {
        for item in placements {
            let rect = item.rect
            guard rect.w >= CoreConstants.layoutMinWidgetDimension,
                  rect.h >= CoreConstants.layoutMinWidgetDimension else {
                return "组件 \(item.widgetId) 尺寸不得小于 2×2 网格"
            }
            guard rect.x >= 0, rect.y >= 0,
                  rect.x + rect.w <= grid.columns,
                  rect.y + rect.h <= grid.rows else {
                return "组件 \(item.widgetId) 目标坐标超出 \(grid.columns)×\(grid.rows) 画布边界"
            }
        }
        return nil
    }

    /// 在主线程通过锚点安全局部重排提交目标坐标变更，自动轻推碰撞未锁定邻居并保留原有锁定标记。
    @MainActor
    func applyLocalReflowOnMain(
        placements: [String: GridRect],
        allowMovingLocked: Bool
    ) throws -> StateSnapshot {
        try store.applyPlacementWithLocalReflow(
            placements: placements,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: clock.nowTimestampMs()
        )
    }

    /// 在主线程通过权威状态存储原子提交经校验的网格坐标变更，并按需为二次确认移动的锁定项保留锁态。
    @MainActor
    func applyLayoutOnMain(
        placements: [String: GridRect],
        allowMovingLocked: Bool,
        preserveLockedIds: [String] = []
    ) throws -> StateSnapshot {
        let latest = try store.applyAILayout(
            placements: placements,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: clock.nowTimestampMs()
        )
        guard !preserveLockedIds.isEmpty else {
            return latest
        }
        for widgetId in preserveLockedIds {
            _ = try store.setLocked(widgetId: widgetId, locked: true)
        }
        return store.currentSnapshot()
    }
}

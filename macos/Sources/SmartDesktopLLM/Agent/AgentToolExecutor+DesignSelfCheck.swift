// 扩展 AgentToolExecutor 实现设计后三轮看图自愈闭环、质量拒收构造与美化落盘及安全缩放逻辑。
import Foundation
import OSLog
import SmartDesktopCore

/// 封装设计工具单组件离屏审校与多轮精修后的最终组件、审校报告、准入判定及视觉评分。
struct AgentDesignSelfCheckOutcome {
    let widget: WidgetInstance
    let report: VisualCritiqueReport?
    let accepted: Bool
    let visualScore: Int?
}

/// 为 AgentToolExecutor 扩展创建美化后三轮多模态自愈闭环、拒收门禁与美化落盘缩放辅助方法。
extension AgentToolExecutor {
    /// 当注入离屏验证器时执行最多三轮带实渲染截图的审校与自愈精修，受组件硬预算与可选轮次截止时间共同约束。
    func verifyAndSelfHealDesignedWidget(
        initialWidget: WidgetInstance,
        genContext: WidgetPromptContext,
        baseSnapshot: StateSnapshot,
        existing: WidgetInstance?,
        preferredGrid: GridRect?,
        allowMovingLocked: Bool = false,
        startedAtMs: Int64,
        deadlineMs: Int64? = nil,
        onProgress: (@Sendable (String) async -> Void)? = nil
    ) async -> AgentDesignSelfCheckOutcome {
        let promptText = genContext.userPrompt
        let forcedId = initialWidget.id
        let outcome = await makeSingleWidgetRefiner().refine(
            SingleWidgetRefinementInput(
                initialWidget: initialWidget,
                genContext: genContext,
                baseSnapshot: baseSnapshot,
                existing: existing,
                preferredGrid: preferredGrid,
                allowMovingLocked: allowMovingLocked,
                startedAtMs: startedAtMs,
                deadlineMs: deadlineMs,
                firstRoundVerifyingMessage: nil,
                assembleWidget: { [clock] verifiedDraft in
                    AgentWidgetAssembler.assemble(
                        verified: verifiedDraft,
                        prompt: promptText,
                        existing: existing,
                        grid: baseSnapshot.grid,
                        timestampMs: clock.nowTimestampMs(),
                        forcedId: forcedId
                    )
                },
                onProgress: onProgress
            )
        )
        return AgentDesignSelfCheckOutcome(
            widget: outcome.widget,
            report: outcome.report,
            accepted: outcome.accepted,
            visualScore: outcome.report?.overallScore
        )
    }

    /// 构造复用单组件三轮看图自愈引擎所需的共享执行器实例。
    private func makeSingleWidgetRefiner() -> SingleWidgetVisualRefiner {
        SingleWidgetVisualRefiner(
            gateway: gateway,
            visualVerifier: visualVerifier,
            critiqueService: critiqueService,
            promptBuilder: promptBuilder,
            auditor: auditor,
            layoutSolver: layoutSolver,
            diagnosticsRecorder: diagnosticsRecorder,
            clock: clock,
            logger: logger
        )
    }

    /// 构造单组件未通过严格质量门禁被拒收落盘时的标准化工具失败结果与缺陷观测明细。
    func makeQualityRejectedOutput(
        call: AgentPlannedToolCall,
        report: VisualCritiqueReport?,
        affectedWidgetIds: [String]
    ) -> AgentToolExecutionOutput {
        let score = report?.overallScore ?? 0
        let reason = report?.summary ?? LLMConstants.visualCritiqueFallbackSummary
        let summary = String(
            format: LLMConstants.widgetVisualRejectedSummaryFormat,
            score,
            CoreConstants.widgetQualityMinAcceptScore,
            reason
        )
        let defectSummary = formatUnresolvedDefects(report?.defects ?? [])
        return makeFailedOutput(
            call: call,
            errorKind: LLMConstants.agentErrorKindQualityRejected,
            summary: summary,
            affectedWidgetIds: affectedWidgetIds,
            visualScore: report?.overallScore,
            observationDetail: defectSummary
        )
    }

    /// 持久化原地美化改造后的组件内容，并在额外请求尺寸调整时执行锁定守卫与安全缩放。
    func persistEditedWidgetAndOptionalResize(
        call: AgentPlannedToolCall,
        existing: WidgetInstance,
        updatedWidget: WidgetInstance,
        targetGrid: GridRect?,
        visualScore: Int?,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let latest: StateSnapshot
        do {
            latest = try await upsertWidgetOnMain(updatedWidget, isNew: false)
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "更新组件内容失败：\(error.localizedDescription)",
                affectedWidgetIds: [existing.id]
            )
        }
        guard let targetGrid, targetGrid != existing.grid else {
            return makeBeautifyCompletedOutput(
                call: call,
                widget: updatedWidget,
                snapshot: latest,
                visualScore: visualScore
            )
        }
        return await applyOptionalEditResize(
            call: call,
            existing: existing,
            updatedWidget: updatedWidget,
            targetGrid: targetGrid,
            visualScore: visualScore,
            currentSnapshot: latest,
            context: context
        )
    }

    /// 将未修复的视觉与运行期缺陷列表压缩格式化为供上层 Agent 透明反馈的观测明细。
    private func formatUnresolvedDefects(_ defects: [VisualCritiqueDefect]) -> String? {
        guard !defects.isEmpty else {
            return nil
        }
        let items = defects.map { defect in
            "[\(defect.severity)] (\(defect.category)) \(defect.description) -> \(defect.suggestion)"
        }
        return "Unresolved defects: " + items.joined(separator: "; ")
    }

    /// 对美化改造附带的尺寸变更请求执行锁定守卫与锚点安全局部重排，严禁静默吞错。
    private func applyOptionalEditResize(
        call: AgentPlannedToolCall,
        existing: WidgetInstance,
        updatedWidget: WidgetInstance,
        targetGrid: GridRect,
        visualScore: Int?,
        currentSnapshot: StateSnapshot,
        context: AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let decision = context.lockedGuard.evaluate(operation: .moveResize, targets: [existing])
        if let confirmation = decision.confirmation {
            return makeBeautifyLockedOutput(
                call: call,
                existing: existing,
                updatedWidget: updatedWidget,
                targetGrid: targetGrid,
                confirmation: confirmation,
                snapshot: currentSnapshot,
                visualScore: visualScore
            )
        }
        let placement = AgentGridPlacement(widgetId: existing.id, rect: targetGrid)
        if let boundsError = validatePlacementBounds([placement], grid: currentSnapshot.grid) {
            return makeBeautifyResizeConflictOutput(
                call: call,
                widget: updatedWidget,
                snapshot: currentSnapshot,
                reason: boundsError,
                visualScore: visualScore
            )
        }
        let allowLocked = context.lockedGuard.isConfirmed(widgetId: existing.id, for: .moveResize)
        do {
            let resized = try await applyLocalReflowOnMain(
                placements: [existing.id: targetGrid],
                allowMovingLocked: allowLocked
            )
            return makeBeautifyCompletedOutput(
                call: call,
                widget: updatedWidget,
                snapshot: resized,
                visualScore: visualScore
            )
        } catch {
            return makeBeautifyResizeConflictOutput(
                call: call,
                widget: updatedWidget,
                snapshot: currentSnapshot,
                reason: error.localizedDescription,
                visualScore: visualScore
            )
        }
    }

    /// 构造内容已升级但目标尺寸因锁定守卫待确认而跳过的标准化工具输出。
    private func makeBeautifyLockedOutput(
        call: AgentPlannedToolCall,
        existing: WidgetInstance,
        updatedWidget: WidgetInstance,
        targetGrid: GridRect,
        confirmation: AssistantLockedConfirmation,
        snapshot: StateSnapshot,
        visualScore: Int?
    ) -> AgentToolExecutionOutput {
        let pending = PendingLockedAction(
            confirmation: confirmation,
            pendingPlacements: [existing.id: targetGrid],
            createdAtMs: clock.nowTimestampMs()
        )
        let actualRect = snapshot.widgets.first { $0.id == existing.id }?.grid ?? existing.grid
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .skippedLocked,
                summary: "已升级「\(updatedWidget.title)」样式内容，但组件已锁定未调整尺寸（待确认）",
                affectedWidgetIds: [existing.id]
            ),
            observationForModel: "[\(call.callId) beautify_or_edit_widget PARTIAL_LOCKED] "
                + "content updated; grid=(\(actualRect.x),\(actualRect.y),\(actualRect.w),\(actualRect.h)); "
                + "resize skipped: \(confirmation.promptText)",
            mutatedSnapshot: snapshot,
            visualScore: visualScore,
            pendingLockedAction: pending
        )
    }

    /// 构造内容升级成功但目标尺寸因锁定冲突或无空位未能应用的诚实反馈结果。
    private func makeBeautifyResizeConflictOutput(
        call: AgentPlannedToolCall,
        widget: WidgetInstance,
        snapshot: StateSnapshot,
        reason: String,
        visualScore: Int?
    ) -> AgentToolExecutionOutput {
        let actualRect = snapshot.widgets.first { $0.id == widget.id }?.grid ?? widget.grid
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: "已升级「\(widget.title)」内容，但目标尺寸未生效：\(reason)",
                affectedWidgetIds: [widget.id]
            ),
            observationForModel: "[\(call.callId) beautify_or_edit_widget PARTIAL_RESIZE_CONFLICT] "
                + "id=\(widget.id) title=\"\(widget.title)\" content updated; "
                + "actual grid=(\(actualRect.x),\(actualRect.y),\(actualRect.w),\(actualRect.h)); "
                + "resize failed: \(reason)",
            mutatedSnapshot: snapshot,
            visualScore: visualScore
        )
    }

    /// 构造美化改造组件顺利落盘后附带真实最终网格坐标与质量评分的标准化工具输出。
    private func makeBeautifyCompletedOutput(
        call: AgentPlannedToolCall,
        widget: WidgetInstance,
        snapshot: StateSnapshot,
        visualScore: Int?
    ) -> AgentToolExecutionOutput {
        let actualRect = snapshot.widgets.first { $0.id == widget.id }?.grid ?? widget.grid
        let scoreSuffix = visualScore.map { " visualScore=\($0)/100" } ?? ""
        let summaryText = visualScore.map {
            String(format: LLMConstants.agentBeautifyCompletedWithScoreFormat, widget.title, $0)
        } ?? "已美化升级组件「\(widget.title)」"
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: summaryText,
                affectedWidgetIds: [widget.id]
            ),
            observationForModel: "[\(call.callId) beautify_or_edit_widget OK] id=\(widget.id) "
                + "title=\"\(widget.title)\" mode=\(widget.renderMode.rawValue) "
                + "grid=(\(actualRect.x),\(actualRect.y),\(actualRect.w),\(actualRect.h))\(scoreSuffix)",
            mutatedSnapshot: snapshot,
            visualScore: visualScore
        )
    }
}

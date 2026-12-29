// 扩展 WidgetGenerationService 在注入离屏验证器时执行单组件视觉自检与带错精修。
import Foundation
import OSLog
import SmartDesktopCore

/// 封装单组件可视化自检择优后的最终组件实例与可选审校报告。
struct WidgetVisualCheckOutcome {
    let widget: WidgetInstance
    let report: VisualCritiqueReport?
}

/// 为 WidgetGenerationService 扩展布局意图路由、单组件离屏审校精修与诊断记录能力。
extension WidgetGenerationService {
    /// 判定无指定目标组件时的自然语言指令是否命中桌面整体排版或布局美化意图。
    public static func isLayoutDesignIntent(_ prompt: String) -> Bool {
        let lowercased = prompt.lowercased()
        let asksNewWidget = LLMConstants.widgetCreationExcludeKeywords.contains { lowercased.contains($0) }
        if asksNewWidget {
            return false
        }
        if LLMConstants.layoutIntentStrongKeywords.contains(where: { lowercased.contains($0) }) {
            return true
        }
        return LLMConstants.layoutIntentBroadKeywords.contains { lowercased.contains($0) }
    }

    /// 将命中的桌面排版意图交由 AI 布局设计闭环执行并在异常时统一上报规划器错误态。
    func routeToLayoutDesign(
        requestId: String,
        prompt: String,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        do {
            return try await layoutDesignService.designLayout(
                requestId: requestId,
                prompt: prompt,
                onStatus: onStatus
            )
        } catch {
            let domainError = (error as? SmartDesktopError) ?? .internalError(error.localizedDescription)
            logger.error("AI layout design failed: \(domainError.userMessage, privacy: .public)")
            await emitStatus(
                PlannerStatusPayload(
                    state: .error,
                    requestId: requestId,
                    targetWidgetId: CoreConstants.layoutPlanTargetWidgetId,
                    message: domainError.userMessage,
                    errorCode: domainError.code
                ),
                onStatus: onStatus
            )
            throw domainError
        }
    }

    /// 当注入离屏验证器时对新建或微调单组件执行渲染审校并在预算允许且不达标时触发一轮精修。
    func verifyAndRefineWidgetIfEnabled(
        requestId: String,
        initialWidget: WidgetInstance,
        context: WidgetPromptContext,
        snapshot: StateSnapshot,
        targetWidget: WidgetInstance?,
        pipelineStartMs: Int64,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> WidgetVisualCheckOutcome {
        guard visualVerifier != nil else {
            return WidgetVisualCheckOutcome(widget: initialWidget, report: nil)
        }
        await emitStatus(
            PlannerStatusPayload(
                state: .generating,
                requestId: requestId,
                targetWidgetId: initialWidget.id,
                message: LLMConstants.widgetStatusVisualVerifying
            ),
            onStatus: onStatus
        )
        let candidate1 = buildCandidateSnapshot(base: snapshot, widget: initialWidget, isNew: targetWidget == nil)
        let report1 = await critiqueService.critique(snapshot: candidate1, focusWidgetId: initialWidget.id, round: 1)
        let final = await refineIfNeededAndWithinBudget(
            requestId: requestId,
            initialWidget: initialWidget,
            report1: report1,
            context: context,
            snapshot: snapshot,
            targetWidget: targetWidget,
            pipelineStartMs: pipelineStartMs,
            onStatus: onStatus
        )
        recordWidgetVisualReview(widgetId: final.widget.id, report: final.report, rounds: final.rounds)
        return WidgetVisualCheckOutcome(widget: final.widget, report: final.report)
    }

    /// 在首轮审校未达标且耗时未触及双层熔断预算时执行次轮精修并单调择优返回更高分方案。
    private func refineIfNeededAndWithinBudget(
        requestId: String,
        initialWidget: WidgetInstance,
        report1: VisualCritiqueReport,
        context: WidgetPromptContext,
        snapshot: StateSnapshot,
        targetWidget: WidgetInstance?,
        pipelineStartMs: Int64,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> (widget: WidgetInstance, report: VisualCritiqueReport, rounds: Int) {
        guard !report1.passed,
              !shouldSkipRefinementForBudget(since: pipelineStartMs, report: report1, widgetId: initialWidget.id) else {
            return (initialWidget, report1, 1)
        }
        guard let refined = await attemptVisualRefinement(
            requestId: requestId,
            initialWidget: initialWidget,
            report1: report1,
            context: context,
            snapshot: snapshot,
            targetWidget: targetWidget,
            onStatus: onStatus
        ) else {
            return (initialWidget, report1, 1)
        }
        if isBetterWidgetReview(candidate: refined.report, than: report1) {
            return (refined.widget, refined.report, 2)
        }
        return (initialWidget, report1, 2)
    }

    /// 按硬上限与无 P0 DOM 硬缺陷软预算双层守卫判定是否跳过可选二轮视觉精修。
    private func shouldSkipRefinementForBudget(
        since pipelineStartMs: Int64,
        report: VisualCritiqueReport,
        widgetId: String
    ) -> Bool {
        let elapsedMs = Int(max(0, clock.nowTimestampMs() - pipelineStartMs))
        let elapsedSeconds = TimeInterval(elapsedMs) / CoreConstants.millisecondsPerSecond
        if elapsedSeconds >= LLMConstants.widgetVisualRefineBudgetSeconds {
            let budget = Int(LLMConstants.widgetVisualRefineBudgetSeconds)
            logger.info(
                """
                Widget visual refinement skipped by hard budget: \
                widget=\(widgetId, privacy: .public) \
                elapsedMs=\(elapsedMs, privacy: .public) \
                budget=\(budget, privacy: .public)s \
                score=\(report.overallScore, privacy: .public)
                """
            )
            return true
        }
        if elapsedSeconds >= LLMConstants.maxRefineElapsedBudgetSeconds
            && !VisualCritiqueService.hasDOMHardDefect(in: report) {
            let budget = Int(LLMConstants.maxRefineElapsedBudgetSeconds)
            logger.info(
                """
                Widget visual refinement skipped by soft budget: \
                widget=\(widgetId, privacy: .public) \
                elapsedMs=\(elapsedMs, privacy: .public) \
                budget=\(budget, privacy: .public)s \
                score=\(report.overallScore, privacy: .public)
                """
            )
            return true
        }
        return false
    }

    /// 携带首轮视觉缺陷反馈触发一轮重新生成、安全审计与二次离屏视觉审校。
    private func attemptVisualRefinement(
        requestId: String,
        initialWidget: WidgetInstance,
        report1: VisualCritiqueReport,
        context: WidgetPromptContext,
        snapshot: StateSnapshot,
        targetWidget: WidgetInstance?,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> (widget: WidgetInstance, report: VisualCritiqueReport)? {
        await emitStatus(
            PlannerStatusPayload(
                state: .generating,
                requestId: requestId,
                targetWidgetId: initialWidget.id,
                message: String(format: LLMConstants.widgetStatusVisualRefiningFormat, report1.overallScore)
            ),
            onStatus: onStatus
        )
        let feedback = VisualCritiqueService.formatFeedback(for: report1)
        do {
            let refinedDraft = try await gateway.generateVerifiedDraft(
                context: context.withRetryFeedback(feedback),
                promptBuilder: promptBuilder,
                auditor: auditor,
                auditedAtProvider: { [clock] in clock.nowTimestampMs() }
            )
            let refinedWidget = assembleWidgetInstance(
                verified: refinedDraft,
                prompt: context.userPrompt,
                existing: targetWidget,
                timestampMs: clock.nowTimestampMs(),
                forcedId: initialWidget.id
            )
            let candidate2 = buildCandidateSnapshot(base: snapshot, widget: refinedWidget, isNew: targetWidget == nil)
            let report2 = await critiqueService.critique(
                snapshot: candidate2,
                focusWidgetId: refinedWidget.id,
                round: 2
            )
            return (refinedWidget, report2)
        } catch {
            let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            logger.warning("Widget visual refinement failed, keeping round 1: \(reason, privacy: .public)")
            return nil
        }
    }

    /// 构造包含候选新建或微调单组件的内存桌面快照供离屏渲染验证使用。
    private func buildCandidateSnapshot(
        base: StateSnapshot,
        widget: WidgetInstance,
        isNew: Bool
    ) -> StateSnapshot {
        var copy = base
        if !isNew {
            if let index = copy.widgets.firstIndex(where: { $0.id == widget.id }) {
                copy.widgets[index] = widget
            }
            return copy
        }
        var placed = widget
        if let resolution = try? LayoutSolver().findPlacement(
            forSize: widget.sizeHint,
            grid: base.grid,
            existingActive: base.widgets
        ) {
            let evictedIds = Set(resolution.evictedWidgetIds)
            copy.widgets.removeAll { evictedIds.contains($0.id) }
            placed.grid = resolution.rect
        }
        copy.widgets.append(placed)
        return copy
    }

    /// 判断二次精修后的单组件视觉审校结果是否严格优于首轮结果。
    private func isBetterWidgetReview(candidate: VisualCritiqueReport, than incumbent: VisualCritiqueReport) -> Bool {
        if candidate.passed != incumbent.passed {
            return candidate.passed
        }
        return candidate.overallScore > incumbent.overallScore
    }

    /// 将单组件最终可视化审校评分摘要写入诊断环形缓冲。
    private func recordWidgetVisualReview(widgetId: String, report: VisualCritiqueReport, rounds: Int) {
        diagnosticsRecorder?.recordVisualReview(
            target: widgetId,
            rounds: rounds,
            overallScore: report.overallScore,
            geometryScore: report.geometryScore,
            visionScore: report.visionScore,
            passed: report.passed,
            providerUsed: report.providerUsed,
            summary: report.summary,
            timestampMs: clock.nowTimestampMs()
        )
    }
}

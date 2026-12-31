// 实现单组件最多三轮带实渲染截图的多模态自愈精修闭环、局部重排仿真与严格准入判定。
import Foundation
import OSLog
import SmartDesktopCore

/// 封装单组件多轮视觉与运行期审校精修后的最终组件实例、审校报告、准入结论与执行轮数。
struct SingleWidgetRefinementOutcome: Sendable {
    let widget: WidgetInstance
    let report: VisualCritiqueReport?
    let accepted: Bool
    let executedRounds: Int
}

/// 封装单轮单组件多模态精修闭环所需的上下文、既有目标、首选网格与组装回调配置。
struct SingleWidgetRefinementInput: Sendable {
    let initialWidget: WidgetInstance
    let genContext: WidgetPromptContext
    let baseSnapshot: StateSnapshot
    let existing: WidgetInstance?
    let preferredGrid: GridRect?
    let allowMovingLocked: Bool
    let startedAtMs: Int64
    let firstRoundVerifyingMessage: String?
    let assembleWidget: @Sendable (VerifiedWidgetDraft) -> WidgetInstance
    let onProgress: (@Sendable (String) async -> Void)?
}

/// 封装单次审校落位后的候选组件、审校报告与模拟落位网格矩形。
private struct ReviewedWidgetCandidate {
    let widget: WidgetInstance
    let report: VisualCritiqueReport
    let placedRect: GridRect
}

/// 协调单组件离屏审校、局部重排仿真、多模态看图精修、溢出尺寸晋升与严格准入判定的复用引擎。
struct SingleWidgetVisualRefiner: Sendable {
    let gateway: LLMGateway
    let visualVerifier: (any VisualVerifying)?
    let critiqueService: VisualCritiqueService
    let promptBuilder: PromptTemplateBuilder
    let auditor: SandboxCodeAuditor
    let layoutSolver: LayoutSolver
    let diagnosticsRecorder: DiagnosticsRecorder?
    let clock: any ClockProtocol
    let logger: Logger

    /// 当注入离屏验证器时执行最多三轮带实渲染截图的自愈精修，未达准入底线时标记拒收。
    func refine(_ input: SingleWidgetRefinementInput) async -> SingleWidgetRefinementOutcome {
        guard visualVerifier != nil else {
            return SingleWidgetRefinementOutcome(
                widget: input.initialWidget,
                report: nil,
                accepted: true,
                executedRounds: 0
            )
        }
        let round1Message = input.firstRoundVerifyingMessage ?? String(
            format: LLMConstants.widgetVisualRoundVerifyingFormat,
            1,
            LLMConstants.widgetVisualMaxRounds
        )
        await input.onProgress?(round1Message)
        let round1 = await critiqueCandidate(widget: input.initialWidget, input: input, round: 1)
        let final = await runIterativeRefinement(initialBest: round1, input: input)
        recordVisualReview(widgetId: final.best.widget.id, report: final.best.report, rounds: final.executedRounds)
        let accepted = VisualCritiqueService.meetsWidgetAcceptanceGate(final.best.report)
        return SingleWidgetRefinementOutcome(
            widget: final.best.widget,
            report: final.best.report,
            accepted: accepted,
            executedRounds: final.executedRounds
        )
    }

    /// 在首轮未达标且耗时未触及软硬预算时迭代执行第 2 至第 3 轮看图精修并单调择优。
    private func runIterativeRefinement(
        initialBest: ReviewedWidgetCandidate,
        input: SingleWidgetRefinementInput
    ) async -> (best: ReviewedWidgetCandidate, executedRounds: Int) {
        var best = initialBest
        var executedRounds = 1
        var consecutiveOverflows = VisualCritiqueService.hasOverflowDefect(in: best.report) ? 1 : 0
        guard LLMConstants.widgetVisualMaxRounds >= 2 else {
            return (best, executedRounds)
        }
        for nextRound in 2 ... LLMConstants.widgetVisualMaxRounds {
            if best.report.passed
                || shouldStopForBudget(since: input.startedAtMs, bestReport: best.report, widgetId: best.widget.id) {
                break
            }
            guard let candidate = await runRefinementRound(
                nextRound: nextRound,
                executedRounds: executedRounds,
                consecutiveOverflows: consecutiveOverflows,
                best: best,
                input: input
            ) else {
                break
            }
            executedRounds = nextRound
            consecutiveOverflows = VisualCritiqueService.hasOverflowDefect(in: candidate.report)
                ? (consecutiveOverflows + 1)
                : 0
            if VisualCritiqueService.isBetterWidgetReport(candidate.report, than: best.report) {
                best = candidate
            }
        }
        return (best, executedRounds)
    }

    /// 构造局部重排无假重叠的候选桌面内存快照供离屏渲染审校使用。
    func buildCandidateSnapshot(
        base: StateSnapshot,
        widget: WidgetInstance,
        isNew: Bool,
        preferredGrid: GridRect?,
        allowMovingLocked: Bool
    ) -> (snapshot: StateSnapshot, placedRect: GridRect) {
        let validPreferred = isValidPreferredGrid(preferredGrid, grid: base.grid) ? preferredGrid : nil
        if !isNew {
            return buildEditedCandidateSnapshot(
                base: base,
                widget: widget,
                validPreferred: validPreferred,
                allowMovingLocked: allowMovingLocked
            )
        }
        return buildNewCandidateSnapshot(base: base, widget: widget, validPreferred: validPreferred)
    }

    /// 执行单轮携带实渲染截图的精修生成、安全审计与离屏复检，生成失败时记录日志并中止后续轮次。
    private func runRefinementRound(
        nextRound: Int,
        executedRounds: Int,
        consecutiveOverflows: Int,
        best: ReviewedWidgetCandidate,
        input: SingleWidgetRefinementInput
    ) async -> ReviewedWidgetCandidate? {
        let refiningMessage = String(
            format: LLMConstants.widgetVisualRoundRefiningFormat,
            executedRounds,
            best.report.overallScore,
            nextRound,
            LLMConstants.widgetVisualMaxRounds
        )
        await input.onProgress?(refiningMessage)
        let promotedSize = resolvePromotedSizeHint(
            nextRound: nextRound,
            existing: input.existing,
            preferredGrid: input.preferredGrid,
            consecutiveOverflows: consecutiveOverflows,
            currentSize: best.widget.sizeHint
        )
        let refinedContext = buildRefinementContext(
            best: best,
            genContext: input.genContext,
            promotedSize: promotedSize
        )
        guard let verifiedDraft = await generateRefinedDraft(context: refinedContext, round: nextRound) else {
            return nil
        }
        let refinedWidget = applyPromotedSizeIfNeeded(
            input.assembleWidget(verifiedDraft),
            promotedSize: promotedSize
        )
        let verifyingMessage = String(
            format: LLMConstants.widgetVisualRoundVerifyingFormat,
            nextRound,
            LLMConstants.widgetVisualMaxRounds
        )
        await input.onProgress?(verifyingMessage)
        return await critiqueCandidate(widget: refinedWidget, input: input, round: nextRound)
    }

    /// 对指定候选组件构造仿真快照并调用 VisualCritiqueService 执行单组件特写审校。
    private func critiqueCandidate(
        widget: WidgetInstance,
        input: SingleWidgetRefinementInput,
        round: Int
    ) async -> ReviewedWidgetCandidate {
        let simulated = buildCandidateSnapshot(
            base: input.baseSnapshot,
            widget: widget,
            isNew: input.existing == nil,
            preferredGrid: input.preferredGrid,
            allowMovingLocked: input.allowMovingLocked
        )
        let report = await critiqueService.critique(
            snapshot: simulated.snapshot,
            focusWidgetId: widget.id,
            round: round
        )
        return ReviewedWidgetCandidate(widget: widget, report: report, placedRect: simulated.placedRect)
    }

    /// 构造附带最新实渲染截图、目标网格尺寸、可选晋升指令与当前源码的精修上下文。
    private func buildRefinementContext(
        best: ReviewedWidgetCandidate,
        genContext: WidgetPromptContext,
        promotedSize: SizeHint?
    ) -> WidgetPromptContext {
        let targetRect = resolveFeedbackRect(placedRect: best.placedRect, promotedSize: promotedSize)
        let feedback = VisualCritiqueService.formatFeedback(
            for: best.report,
            targetGrid: targetRect,
            promotedSizeHint: promotedSize
        )
        let attachments = best.report.capturedPNGData.map { png in
            [LLMImageAttachment(data: png, filename: LLMConstants.agentWidgetSnapshotFilename)]
        } ?? []
        var widgetForPrompt = best.widget
        widgetForPrompt.grid = targetRect
        if let promotedSize {
            widgetForPrompt.sizeHint = promotedSize
        }
        return genContext.withVisualRefinement(
            feedback: feedback,
            attachments: attachments,
            currentWidget: widgetForPrompt
        )
    }

    /// 调用网关生成并审计精修草稿，失败时记录脱敏警告并返回空值。
    private func generateRefinedDraft(context: WidgetPromptContext, round: Int) async -> VerifiedWidgetDraft? {
        do {
            return try await gateway.generateVerifiedDraft(
                context: context,
                promptBuilder: promptBuilder,
                auditor: auditor,
                auditedAtProvider: { [clock] in clock.nowTimestampMs() }
            )
        } catch {
            let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            logger.warning("Widget visual refinement round \(round) failed: \(reason, privacy: .public)")
            return nil
        }
    }

    /// 按 180 秒硬预算与达 80 分且零 P0 时的 120 秒软预算判断是否应提前收口。
    private func shouldStopForBudget(
        since startedAtMs: Int64,
        bestReport: VisualCritiqueReport,
        widgetId: String
    ) -> Bool {
        let elapsedMs = Int(max(0, clock.nowTimestampMs() - startedAtMs))
        let elapsedSeconds = TimeInterval(elapsedMs) / CoreConstants.millisecondsPerSecond
        if elapsedSeconds >= LLMConstants.widgetVisualRefineBudgetSeconds {
            let hardLimit = Int(LLMConstants.widgetVisualRefineBudgetSeconds)
            logger.info(
                """
                Widget refinement stopped by hard budget: \
                widget=\(widgetId, privacy: .public) \
                elapsedMs=\(elapsedMs, privacy: .public) \
                budget=\(hardLimit, privacy: .public)s \
                score=\(bestReport.overallScore, privacy: .public)
                """
            )
            return true
        }
        if elapsedSeconds >= LLMConstants.widgetVisualSoftBudgetSeconds,
           VisualCritiqueService.meetsWidgetAcceptanceGate(bestReport) {
            let softLimit = Int(LLMConstants.widgetVisualSoftBudgetSeconds)
            logger.info(
                """
                Widget refinement converged early by soft budget: \
                widget=\(widgetId, privacy: .public) \
                elapsedMs=\(elapsedMs, privacy: .public) \
                budget=\(softLimit, privacy: .public)s \
                score=\(bestReport.overallScore, privacy: .public)
                """
            )
            return true
        }
        return false
    }

    /// 仅在第 3 轮对无首选坐标的新建组件因前两轮持续溢出裁切时计算晋升一档后的语义尺寸。
    private func resolvePromotedSizeHint(
        nextRound: Int,
        existing: WidgetInstance?,
        preferredGrid: GridRect?,
        consecutiveOverflows: Int,
        currentSize: SizeHint
    ) -> SizeHint? {
        guard nextRound >= LLMConstants.widgetVisualPromotionMinRound,
              existing == nil,
              preferredGrid == nil,
              consecutiveOverflows >= LLMConstants.widgetVisualOverflowPromotionThreshold else {
            return nil
        }
        switch currentSize {
        case .small:
            return .medium
        case .medium:
            return .large
        case .large:
            return nil
        }
    }

    /// 若本轮启用尺寸晋升且模型仍保留旧尺寸，则将组装后的组件升级至晋升档位及对应网格尺寸。
    private func applyPromotedSizeIfNeeded(_ widget: WidgetInstance, promotedSize: SizeHint?) -> WidgetInstance {
        guard let promotedSize, sizeRank(widget.sizeHint) < sizeRank(promotedSize) else {
            return widget
        }
        let dims = LayoutSolver.dimensions(for: promotedSize)
        var upgraded = widget
        upgraded.sizeHint = promotedSize
        upgraded.grid = GridRect(x: widget.grid.x, y: widget.grid.y, w: dims.w, h: dims.h)
        return upgraded
    }

    /// 为新建候选组件优先执行锚点安全局部重排仿真，碰撞锁定锚点时回退至默认空位求解器。
    private func buildNewCandidateSnapshot(
        base: StateSnapshot,
        widget: WidgetInstance,
        validPreferred: GridRect?
    ) -> (snapshot: StateSnapshot, placedRect: GridRect) {
        if let validPreferred {
            var seeded = widget
            seeded.grid = validPreferred
            seeded.sizeHint = LayoutSolver.inferredSizeHint(for: validPreferred)
            if let reflow = try? layoutSolver.resolvePlacementWithLocalReflow(
                targetPlacements: [seeded.id: validPreferred],
                activeWidgets: base.widgets + [seeded],
                grid: base.grid,
                allowMovingLocked: false,
                updatedAtMs: base.generatedAt
            ) {
                var copy = base
                copy.widgets = reflow.updated
                let actualRect = reflow.updated.first { $0.id == seeded.id }?.grid ?? validPreferred
                return (copy, actualRect)
            }
        }
        let dims = validPreferred.map { (w: $0.w, h: $0.h) } ?? LayoutSolver.dimensions(for: widget.sizeHint)
        var copy = base
        var placed = widget
        if let resolution = try? layoutSolver.findPlacement(
            w: dims.w,
            h: dims.h,
            grid: base.grid,
            existingActive: base.widgets,
            preferredRect: validPreferred
        ) {
            let evictedIds = Set(resolution.evictedWidgetIds)
            copy.widgets.removeAll { evictedIds.contains($0.id) }
            placed.grid = resolution.rect
            placed.sizeHint = LayoutSolver.inferredSizeHint(for: resolution.rect)
        }
        copy.widgets.append(placed)
        return (copy, placed.grid)
    }

    /// 为美化改造的既有组件优先执行锚点安全局部重排仿真以避免构造虚假重叠快照。
    private func buildEditedCandidateSnapshot(
        base: StateSnapshot,
        widget: WidgetInstance,
        validPreferred: GridRect?,
        allowMovingLocked: Bool
    ) -> (snapshot: StateSnapshot, placedRect: GridRect) {
        var copy = base
        guard let index = copy.widgets.firstIndex(where: { $0.id == widget.id }) else {
            return (copy, widget.grid)
        }
        copy.widgets[index] = widget
        guard let validPreferred, validPreferred != widget.grid else {
            return (copy, widget.grid)
        }
        if let reflow = try? layoutSolver.resolvePlacementWithLocalReflow(
            targetPlacements: [widget.id: validPreferred],
            activeWidgets: copy.widgets,
            grid: base.grid,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: base.generatedAt
        ) {
            copy.widgets = reflow.updated
            let actualRect = reflow.updated.first { $0.id == widget.id }?.grid ?? validPreferred
            return (copy, actualRect)
        }
        return (copy, widget.grid)
    }

    /// 校验候选网格矩形是否满足最小尺寸且完整位于当前桌面网格边界内。
    private func isValidPreferredGrid(_ rect: GridRect?, grid: GridConfig) -> Bool {
        guard let rect else {
            return false
        }
        return rect.w >= CoreConstants.layoutMinWidgetDimension
            && rect.h >= CoreConstants.layoutMinWidgetDimension
            && rect.x >= 0
            && rect.y >= 0
            && rect.x + rect.w <= grid.columns
            && rect.y + rect.h <= grid.rows
    }

    /// 依据可选晋升尺寸计算回传给精修提示词的目标网格尺寸矩形。
    private func resolveFeedbackRect(placedRect: GridRect, promotedSize: SizeHint?) -> GridRect {
        guard let promotedSize else {
            return placedRect
        }
        let dims = LayoutSolver.dimensions(for: promotedSize)
        return GridRect(x: placedRect.x, y: placedRect.y, w: dims.w, h: dims.h)
    }

    /// 将三档语义尺寸映射为单调递增序数以便比较尺寸晋升结果。
    private func sizeRank(_ size: SizeHint) -> Int {
        switch size {
        case .small:
            0
        case .medium:
            1
        case .large:
            2
        }
    }

    /// 将最终单组件可视化审校摘要写入诊断环形缓冲。
    private func recordVisualReview(widgetId: String, report: VisualCritiqueReport, rounds: Int) {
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

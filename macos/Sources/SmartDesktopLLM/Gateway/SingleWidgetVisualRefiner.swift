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

/// 表示单组件精修候选草稿附加校验的通过结果或需回馈模型的违规说明。
enum RefinedWidgetValidationResult: Sendable {
    case valid(WidgetInstance)
    case invalid(String)
}

/// 封装单轮单组件多模态精修闭环所需的上下文、既有目标、首选网格、外部截止时间与组装回调配置。
struct SingleWidgetRefinementInput: Sendable {
    let initialWidget: WidgetInstance
    let genContext: WidgetPromptContext
    let baseSnapshot: StateSnapshot
    let existing: WidgetInstance?
    let preferredGrid: GridRect?
    let allowMovingLocked: Bool
    let startedAtMs: Int64
    let deadlineMs: Int64?
    let firstRoundVerifyingMessage: String?
    let assembleWidget: @Sendable (VerifiedWidgetDraft) -> WidgetInstance
    let validateRefinedDraft: (@Sendable (VerifiedWidgetDraft) -> RefinedWidgetValidationResult)?
    let onProgress: (@Sendable (String) async -> Void)?

    /// 使用单组件精修上下文、快照、组装回调及可选候选校验回调初始化精修输入配置。
    init(
        initialWidget: WidgetInstance,
        genContext: WidgetPromptContext,
        baseSnapshot: StateSnapshot,
        existing: WidgetInstance?,
        preferredGrid: GridRect?,
        allowMovingLocked: Bool,
        startedAtMs: Int64,
        deadlineMs: Int64?,
        firstRoundVerifyingMessage: String?,
        assembleWidget: @escaping @Sendable (VerifiedWidgetDraft) -> WidgetInstance,
        validateRefinedDraft: (@Sendable (VerifiedWidgetDraft) -> RefinedWidgetValidationResult)? = nil,
        onProgress: (@Sendable (String) async -> Void)?
    ) {
        self.initialWidget = initialWidget
        self.genContext = genContext
        self.baseSnapshot = baseSnapshot
        self.existing = existing
        self.preferredGrid = preferredGrid
        self.allowMovingLocked = allowMovingLocked
        self.startedAtMs = startedAtMs
        self.deadlineMs = deadlineMs
        self.firstRoundVerifyingMessage = firstRoundVerifyingMessage
        self.assembleWidget = assembleWidget
        self.validateRefinedDraft = validateRefinedDraft
        self.onProgress = onProgress
    }
}

/// 封装单次审校落位后的候选组件、审校报告与模拟落位网格矩形。
private struct ReviewedWidgetCandidate {
    let widget: WidgetInstance
    let report: VisualCritiqueReport
    let placedRect: GridRect
}

/// 协调单组件离屏审校、局部重排仿真、多模态看图精修、溢出尺寸晋升与严格准入判定的复用引擎。
public struct SingleWidgetVisualRefiner: Sendable {
    let gateway: LLMGateway
    let visualVerifier: (any VisualVerifying)?
    let critiqueService: VisualCritiqueService
    let promptBuilder: PromptTemplateBuilder
    let auditor: SandboxCodeAuditor
    let layoutSolver: LayoutSolver
    let diagnosticsRecorder: DiagnosticsRecorder?
    let clock: any ClockProtocol
    let logger: Logger

    /// 使用网关、可选离屏验证器、视觉审校服务、提示词构建器、审计器、求解器与时钟初始化复用精修引擎。
    public init(
        gateway: LLMGateway,
        visualVerifier: (any VisualVerifying)?,
        critiqueService: VisualCritiqueService? = nil,
        promptBuilder: PromptTemplateBuilder = PromptTemplateBuilder(),
        auditor: SandboxCodeAuditor = SandboxCodeAuditor(),
        layoutSolver: LayoutSolver = LayoutSolver(),
        diagnosticsRecorder: DiagnosticsRecorder? = nil,
        clock: any ClockProtocol = SystemClock(),
        logger: Logger = AppLogger.logger(for: .llm)
    ) {
        self.gateway = gateway
        self.visualVerifier = visualVerifier
        self.critiqueService = critiqueService ?? VisualCritiqueService(
            gateway: gateway,
            visualVerifier: visualVerifier
        )
        self.promptBuilder = promptBuilder
        self.auditor = auditor
        self.layoutSolver = layoutSolver
        self.diagnosticsRecorder = diagnosticsRecorder
        self.clock = clock
        self.logger = logger
    }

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
        let hardDeadlineMs = resolveHardDeadlineMs(for: input)
        let round1Message = input.firstRoundVerifyingMessage ?? String(
            format: LLMConstants.widgetVisualRoundVerifyingFormat,
            1,
            LLMConstants.widgetVisualMaxRounds
        )
        await input.onProgress?(round1Message)
        let round1 = await critiqueCandidate(widget: input.initialWidget, input: input, round: 1)
        let final = await runIterativeRefinement(
            initialBest: round1,
            input: input,
            hardDeadlineMs: hardDeadlineMs
        )
        recordVisualReview(widgetId: final.best.widget.id, report: final.best.report, rounds: final.executedRounds)
        let accepted = VisualCritiqueService.meetsWidgetAcceptanceGate(final.best.report)
        return SingleWidgetRefinementOutcome(
            widget: final.best.widget,
            report: final.best.report,
            accepted: accepted,
            executedRounds: final.executedRounds
        )
    }

    /// 在首轮未达标且剩余预算足以完成下一轮时迭代执行第 2 至第 3 轮看图精修并单调择优。
    private func runIterativeRefinement(
        initialBest: ReviewedWidgetCandidate,
        input: SingleWidgetRefinementInput,
        hardDeadlineMs: Int64
    ) async -> (best: ReviewedWidgetCandidate, executedRounds: Int) {
        var best = initialBest
        var executedRounds = 1
        var consecutiveOverflows = VisualCritiqueService.hasOverflowDefect(in: best.report) ? 1 : 0
        guard LLMConstants.widgetVisualMaxRounds >= 2 else {
            return (best, executedRounds)
        }
        for nextRound in 2 ... LLMConstants.widgetVisualMaxRounds {
            if best.report.passed
                || shouldStopForBudget(
                    since: input.startedAtMs,
                    hardDeadlineMs: hardDeadlineMs,
                    bestReport: best.report,
                    widgetId: best.widget.id
                ) {
                break
            }
            guard let candidate = await runRefinementRound(
                nextRound: nextRound,
                executedRounds: executedRounds,
                consecutiveOverflows: consecutiveOverflows,
                best: best,
                input: input,
                hardDeadlineMs: hardDeadlineMs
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

    /// 执行单轮携带实渲染截图的精修生成、安全审计与离屏复检，生成失败时记录日志并中止后续轮次。
    private func runRefinementRound(
        nextRound: Int,
        executedRounds: Int,
        consecutiveOverflows: Int,
        best: ReviewedWidgetCandidate,
        input: SingleWidgetRefinementInput,
        hardDeadlineMs: Int64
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
        guard let verifiedDraft = await generateRefinedDraft(
                  context: refinedContext,
                  round: nextRound,
                  hardDeadlineMs: hardDeadlineMs,
                  onProgress: input.onProgress
              ),
              let assembled = await resolveValidatedWidget(
                  initialDraft: verifiedDraft,
                  refinedContext: refinedContext,
                  round: nextRound,
                  hardDeadlineMs: hardDeadlineMs,
                  input: input
              ) else {
            return nil
        }
        let refinedWidget = applyPromotedSizeIfNeeded(assembled, promotedSize: promotedSize)
        let verifyingMessage = String(
            format: LLMConstants.widgetVisualRoundVerifyingFormat,
            nextRound,
            LLMConstants.widgetVisualMaxRounds
        )
        await input.onProgress?(verifyingMessage)
        return await critiqueCandidate(widget: refinedWidget, input: input, round: nextRound)
    }

    /// 校验候选精修草稿并在可选契约复检失败时携带违规说明自动重修一次，仍失败则放弃本轮。
    private func resolveValidatedWidget(
        initialDraft: VerifiedWidgetDraft,
        refinedContext: WidgetPromptContext,
        round: Int,
        hardDeadlineMs: Int64,
        input: SingleWidgetRefinementInput
    ) async -> WidgetInstance? {
        guard let validator = input.validateRefinedDraft else {
            return input.assembleWidget(initialDraft)
        }
        switch validator(initialDraft) {
        case let .valid(widget):
            return widget
        case let .invalid(reason):
            logger.warning("Refined widget failed extra validation in round \(round): \(reason, privacy: .public)")
            let mergedFeedback = [refinedContext.retryFeedback, reason]
                .compactMap(\.self)
                .filter { !$0.isEmpty }
                .joined(separator: "\n\n")
            guard let retriedDraft = await generateRefinedDraft(
                context: refinedContext.withRetryFeedback(mergedFeedback),
                round: round,
                hardDeadlineMs: hardDeadlineMs,
                onProgress: input.onProgress
            ) else {
                return nil
            }
            if case let .valid(widget) = validator(retriedDraft) {
                return widget
            }
            return nil
        }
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

    /// 调用网关在剩余硬预算内生成并审计精修草稿，透传重试进度并在失败时记录脱敏警告。
    private func generateRefinedDraft(
        context: WidgetPromptContext,
        round: Int,
        hardDeadlineMs: Int64,
        onProgress: (@Sendable (String) async -> Void)?
    ) async -> VerifiedWidgetDraft? {
        let gatewayDeadlineMs = await gateway.resolvedDeadlineMs(from: hardDeadlineMs, localClock: clock)
        do {
            return try await gateway.generateVerifiedDraft(
                context: context,
                promptBuilder: promptBuilder,
                auditor: auditor,
                auditedAtProvider: { [clock] in clock.nowTimestampMs() },
                deadlineMs: gatewayDeadlineMs,
                onProgress: onProgress
            )
        } catch {
            let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
            logger.warning("Widget visual refinement round \(round) failed: \(reason, privacy: .public)")
            return nil
        }
    }

    /// 取单组件自身硬预算与可选外部轮次截止时间中的较早时刻作为最终硬截止时间戳。
    private func resolveHardDeadlineMs(for input: SingleWidgetRefinementInput) -> Int64 {
        let budgetMs = Int64(
            (LLMConstants.widgetVisualRefineBudgetSeconds * CoreConstants.millisecondsPerSecond).rounded()
        )
        let widgetDeadlineMs = input.startedAtMs + budgetMs
        guard let outerDeadlineMs = input.deadlineMs else {
            return widgetDeadlineMs
        }
        return min(widgetDeadlineMs, outerDeadlineMs)
    }

    /// 按硬预算、下一轮最小剩余预算与达准入底线软预算判断是否应提前收口。
    private func shouldStopForBudget(
        since startedAtMs: Int64,
        hardDeadlineMs: Int64,
        bestReport: VisualCritiqueReport,
        widgetId: String
    ) -> Bool {
        let nowMs = clock.nowTimestampMs()
        let elapsedMs = Int(max(0, nowMs - startedAtMs))
        let elapsedSeconds = TimeInterval(elapsedMs) / CoreConstants.millisecondsPerSecond
        let remainingSeconds = TimeInterval(hardDeadlineMs - nowMs) / CoreConstants.millisecondsPerSecond
        if elapsedSeconds >= LLMConstants.widgetVisualRefineBudgetSeconds
            || remainingSeconds < LLMConstants.widgetVisualMinNextRoundSeconds {
            let hardLimit = Int(LLMConstants.widgetVisualRefineBudgetSeconds)
            let remainSec = Int(max(0, remainingSeconds.rounded(.down)))
            logger.info(
                """
                Widget refinement stopped by hard budget: \
                widget=\(widgetId, privacy: .public) \
                elapsedMs=\(elapsedMs, privacy: .public) \
                remaining=\(remainSec, privacy: .public)s \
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
}

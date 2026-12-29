// 实现最多两轮生成、离屏审校、带错精修与严格择优落盘的 AI 桌面布局设计闭环服务。
import Foundation
import OSLog
import SmartDesktopCore

/// 协调 AI 桌面 Bento 布局生成、可视化审校精修、确定性回退与原子落盘的核心服务。
public final class AILayoutDesignService: Sendable {
    let store: any SnapshotStoring
    let gateway: LLMGateway
    let critiqueService: VisualCritiqueService
    let solver: LayoutSolver
    let diagnosticsRecorder: DiagnosticsRecorder?
    let redactor: PrivacyRedactor
    let clock: any ClockProtocol
    let wallpaperManager: (any WallpaperManaging)?
    let autoReplaceWallpaperEnabled: @Sendable () async -> Bool
    let pendingWallpaperTaskBox = PendingWallpaperTaskBox()
    let logger = AppLogger.logger(for: .llm)

    /// 使用状态存储、大模型网关、视觉审校服务、排版求解器、诊断与可选壁纸管理器初始化布局服务。
    public init(
        store: any SnapshotStoring,
        gateway: LLMGateway,
        critiqueService: VisualCritiqueService,
        solver: LayoutSolver = LayoutSolver(),
        diagnosticsRecorder: DiagnosticsRecorder? = nil,
        redactor: PrivacyRedactor = PrivacyRedactor(),
        clock: any ClockProtocol = SystemClock(),
        wallpaperManager: (any WallpaperManaging)? = nil,
        autoReplaceWallpaperEnabled: @escaping @Sendable () async -> Bool = { true }
    ) {
        self.store = store
        self.gateway = gateway
        self.critiqueService = critiqueService
        self.solver = solver
        self.diagnosticsRecorder = diagnosticsRecorder
        self.redactor = redactor
        self.clock = clock
        self.wallpaperManager = wallpaperManager
        self.autoReplaceWallpaperEnabled = autoReplaceWallpaperEnabled
    }

    /// 判定当前自然语言布局指令是否允许重排已锁定组件。
    public func shouldAllowMovingLocked(prompt: String, activeWidgets: [WidgetInstance]) -> Bool {
        guard !activeWidgets.isEmpty else {
            return false
        }
        if activeWidgets.allSatisfy(\.locked) {
            return true
        }
        let lowercased = prompt.lowercased()
        return LLMConstants.fullDesktopMoveLockedKeywords.contains { lowercased.contains($0) }
    }

    /// 执行最多两轮可视化验证闭环的 AI 桌面布局设计并原子提交最高分合法方案。
    public func designLayout(
        requestId: String,
        prompt: String,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        pendingWallpaperTaskBox.cancelAndClear()
        let startMs = clock.nowTimestampMs()
        let targetId = CoreConstants.layoutPlanTargetWidgetId
        let snapshot = await loadCurrentSnapshot()
        guard !snapshot.widgets.isEmpty else {
            return await finishEmptyDesktop(requestId: requestId, targetId: targetId, onStatus: onStatus)
        }
        let allowMovingLocked = shouldAllowMovingLocked(prompt: prompt, activeWidgets: snapshot.widgets)
        let originalArea = snapshot.widgets.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        logDesignStart(
            requestId: requestId,
            count: snapshot.widgets.count,
            area: originalArea,
            moveLocked: allowMovingLocked
        )
        await emitPhase(
            .thinking,
            requestId: requestId,
            targetId: targetId,
            message: LLMConstants.layoutStatusThinking,
            onStatus: onStatus
        )
        let outcome = await runVerificationLoop(
            requestId: requestId,
            targetId: targetId,
            prompt: prompt,
            snapshot: snapshot,
            originalArea: originalArea,
            allowMovingLocked: allowMovingLocked,
            startMs: startMs,
            onStatus: onStatus
        )
        return try await commitAndReport(
            requestId: requestId,
            targetId: targetId,
            outcome: outcome,
            allowMovingLocked: allowMovingLocked,
            startMs: startMs,
            onStatus: onStatus
        )
    }

    /// 顺序执行首轮生成审校与必要时的第二轮缺陷精修，严格保留得分最高合法方案。
    private func runVerificationLoop(
        requestId: String,
        targetId: String,
        prompt: String,
        snapshot: StateSnapshot,
        originalArea: Int,
        allowMovingLocked: Bool,
        startMs: Int64,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> LayoutLoopOutcome {
        let round1 = await resolveRound1Proposal(
            prompt: prompt,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked
        )
        await emitPhase(
            .generating,
            requestId: requestId,
            targetId: targetId,
            message: LLMConstants.layoutStatusVerifying,
            onStatus: onStatus
        )
        let simulated = simulateSnapshot(snapshot, proposal: round1.proposal, allowMovingLocked: allowMovingLocked)
        let report = await critiqueService.critique(snapshot: simulated, round: 1, maxAllowedAreaOverride: originalArea)
        let initial = LayoutLoopOutcome(proposal: round1.proposal, report: report, rounds: 1)
        guard !report.passed, round1.usedModel, LLMConstants.layoutDesignMaxRounds >= 2 else {
            return initial
        }
        let elapsed = elapsedMs(since: startMs)
        if VisualCritiqueService.shouldSkipRefinementForElapsedBudget(elapsedMs: elapsed, report: report) {
            logRound2SkippedByBudget(elapsedMs: elapsed, score: report.overallScore)
            return initial
        }
        return await runRefinementRound(
            requestId: requestId,
            targetId: targetId,
            prompt: prompt,
            snapshot: snapshot,
            originalArea: originalArea,
            allowMovingLocked: allowMovingLocked,
            incumbent: initial,
            onStatus: onStatus
        )
    }

    /// 请求首轮大模型布局与收纳提案并在通道不可用时回退至确定性 Bento 求解器。
    private func resolveRound1Proposal(
        prompt: String,
        snapshot: StateSnapshot,
        allowMovingLocked: Bool
    ) async -> (proposal: AILayoutProposal, usedModel: Bool) {
        let proposalStartMs = clock.nowTimestampMs()
        let modelProposal = await requestModelProposal(
            prompt: prompt,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked,
            previousProposal: nil,
            critiqueFeedback: nil
        )
        logRound1Proposal(usedModel: modelProposal != nil, durationMs: elapsedMs(since: proposalStartMs))
        if let modelProposal {
            return (modelProposal, true)
        }
        let fallback = AILayoutProposal(
            placements: solver.solveBentoPlacements(
                grid: snapshot.grid,
                widgets: snapshot.widgets,
                allowMovingLocked: allowMovingLocked
            ),
            archiveWidgetIds: []
        )
        return (fallback, false)
    }

    /// 携带首轮视觉缺陷反馈向大模型发起第二轮布局精修并单调择优返回更高分方案。
    private func runRefinementRound(
        requestId: String,
        targetId: String,
        prompt: String,
        snapshot: StateSnapshot,
        originalArea: Int,
        allowMovingLocked: Bool,
        incumbent: LayoutLoopOutcome,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> LayoutLoopOutcome {
        let refineStartMs = clock.nowTimestampMs()
        let refineMsg = String(format: LLMConstants.layoutStatusRefiningFormat, incumbent.report.overallScore)
        await emitPhase(.generating, requestId: requestId, targetId: targetId, message: refineMsg, onStatus: onStatus)
        let feedback = VisualCritiqueService.formatFeedback(for: incumbent.report)
        guard let refined = await requestModelProposal(
            prompt: prompt,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked,
            previousProposal: incumbent.proposal,
            critiqueFeedback: feedback
        ) else {
            logger.info("AI layout round 2 proposal skipped or failed; keeping round 1")
            return incumbent
        }
        let refinedSnapshot = simulateSnapshot(snapshot, proposal: refined, allowMovingLocked: allowMovingLocked)
        let refinedReport = await critiqueService.critique(
            snapshot: refinedSnapshot,
            focusWidgetId: nil,
            round: 2,
            maxAllowedAreaOverride: originalArea
        )
        let adopted = isBetter(candidate: refinedReport, than: incumbent.report)
        logRound2Outcome(
            adopted: adopted,
            r1Score: incumbent.report.overallScore,
            r2Score: refinedReport.overallScore,
            durationMs: elapsedMs(since: refineStartMs)
        )
        if adopted {
            return LayoutLoopOutcome(proposal: refined, report: refinedReport, rounds: 2)
        }
        return LayoutLoopOutcome(proposal: incumbent.proposal, report: incumbent.report, rounds: 2)
    }

    /// 原子提交最优布局至权威存储、记录诊断日志，并按需非阻断调度后台换壁纸或即时广播就绪。
    private func commitAndReport(
        requestId: String,
        targetId: String,
        outcome: LayoutLoopOutcome,
        allowMovingLocked: Bool,
        startMs: Int64,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        let nowMs = clock.nowTimestampMs()
        let updated = try await persistLayout(
            proposal: outcome.proposal,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: nowMs
        )
        recordDiagnostics(outcome: outcome, snapshot: updated, timestampMs: nowMs)
        logCommitOutcome(requestId: requestId, outcome: outcome, totalMs: elapsedMs(since: startMs))
        guard wallpaperManager != nil,
              Self.shouldReplaceWallpaper(report: outcome.report),
              await autoReplaceWallpaperEnabled()
        else {
            let readyMessage = buildReadyMessage(report: outcome.report, replacedWallpaper: false)
            await emitPhase(.ready, requestId: requestId, targetId: targetId, message: readyMessage, onStatus: onStatus)
            return await WidgetSubmitPromptResult(widgetId: targetId, snapshot: loadCurrentSnapshot())
        }
        await emitPhase(
            .generating,
            requestId: requestId,
            targetId: targetId,
            message: LLMConstants.wallpaperStatusGenerating,
            onStatus: onStatus
        )
        scheduleBackgroundWallpaperReplacement(
            requestId: requestId,
            targetId: targetId,
            report: outcome.report,
            theme: updated.theme,
            onStatus: onStatus
        )
        return await WidgetSubmitPromptResult(widgetId: targetId, snapshot: loadCurrentSnapshot())
    }

    /// 在无活跃组件桌面场景下直接发射就绪状态并返回当前快照。
    private func finishEmptyDesktop(
        requestId: String,
        targetId: String,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> WidgetSubmitPromptResult {
        let maxScore = CoreConstants.aestheticMaxTotalScore
        let readyMessage = String(format: LLMConstants.layoutStatusReadyPassedFormat, maxScore)
        await emitStatus(
            PlannerStatusPayload(
                state: .ready,
                requestId: requestId,
                targetWidgetId: targetId,
                message: readyMessage
            ),
            onStatus: onStatus
        )
        return await WidgetSubmitPromptResult(widgetId: targetId, snapshot: loadCurrentSnapshot())
    }

    /// 判定新候选审校报告是否严格优于当前已记录的最优方案。
    private func isBetter(candidate: VisualCritiqueReport, than incumbent: VisualCritiqueReport) -> Bool {
        if candidate.passed != incumbent.passed {
            return candidate.passed
        }
        return candidate.overallScore > incumbent.overallScore
    }

    /// 计算相对起始时刻的非负毫秒耗时。
    private func elapsedMs(since startMs: Int64) -> Int {
        Int(max(0, clock.nowTimestampMs() - startMs))
    }

    /// 输出布局设计任务启动时的组件数量、存量面积与锁点策略脱敏日志。
    private func logDesignStart(requestId: String, count: Int, area: Int, moveLocked: Bool) {
        logger.info(
            """
            AI layout started: id=\(requestId, privacy: .public) \
            widgets=\(count, privacy: .public) \
            area=\(area, privacy: .public) \
            moveLocked=\(moveLocked, privacy: .public)
            """
        )
    }

    /// 输出首轮布局提案来源与推理耗时日志。
    private func logRound1Proposal(usedModel: Bool, durationMs: Int) {
        let source = usedModel ? "llm" : "bento_fallback"
        logger.info(
            "AI layout round 1 proposal: source=\(source, privacy: .public) durationMs=\(durationMs, privacy: .public)"
        )
    }

    /// 输出次轮视觉精修采纳结论、双轮分差与耗时日志。
    private func logRound2Outcome(adopted: Bool, r1Score: Int, r2Score: Int, durationMs: Int) {
        logger.info(
            """
            AI layout round 2: adopted=\(adopted, privacy: .public) \
            r1=\(r1Score, privacy: .public) \
            r2=\(r2Score, privacy: .public) \
            durationMs=\(durationMs, privacy: .public)
            """
        )
    }

    /// 输出首轮布局后因总耗时超出预算且无 P0 DOM 硬缺陷而熔断跳过次轮精修的日志。
    private func logRound2SkippedByBudget(elapsedMs: Int, score: Int) {
        logger.info(
            """
            AI layout round 2 skipped by elapsed budget: \
            elapsedMs=\(elapsedMs, privacy: .public) \
            score=\(score, privacy: .public)
            """
        )
    }

    /// 输出最终布局原子落盘后的轮次、综合分、归档数、通道与总耗时日志。
    private func logCommitOutcome(requestId: String, outcome: LayoutLoopOutcome, totalMs: Int) {
        let report = outcome.report
        let archivedCount = outcome.proposal.archiveWidgetIds.count
        logger.info(
            """
            AI layout committed: id=\(requestId, privacy: .public) \
            rounds=\(outcome.rounds, privacy: .public) \
            archived=\(archivedCount, privacy: .public) \
            score=\(report.overallScore, privacy: .public) \
            passed=\(report.passed, privacy: .public) \
            provider=\(report.providerUsed, privacy: .public) \
            totalMs=\(totalMs, privacy: .public)
            """
        )
    }

    /// 构造规划器阶段载荷并同步至权威快照与前端状态推送器。
    @MainActor
    func emitPhase(
        _ state: PlannerState,
        requestId: String,
        targetId: String,
        message: String,
        onStatus: @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) {
        emitStatus(
            PlannerStatusPayload(state: state, requestId: requestId, targetWidgetId: targetId, message: message),
            onStatus: onStatus
        )
    }

    /// 向诊断记录器写入脱敏可视化审校摘要与排版决策记录。
    private func recordDiagnostics(outcome: LayoutLoopOutcome, snapshot: StateSnapshot, timestampMs: Int64) {
        diagnosticsRecorder?.recordVisualReview(
            target: CoreConstants.layoutPlanTargetWidgetId,
            rounds: outcome.rounds,
            overallScore: outcome.report.overallScore,
            geometryScore: outcome.report.geometryScore,
            visionScore: outcome.report.visionScore,
            passed: outcome.report.passed,
            providerUsed: outcome.report.providerUsed,
            summary: outcome.report.summary,
            timestampMs: timestampMs
        )
        diagnosticsRecorder?.recordLayoutDecision(
            trigger: LLMConstants.layoutDecisionTriggerAI,
            activeCount: snapshot.widgets.count,
            archivedCount: snapshot.archivedWidgets.count,
            lockedCount: snapshot.widgets.filter(\.locked).count,
            summary: "score=\(outcome.report.overallScore)/100 rounds=\(outcome.rounds) \(outcome.report.summary)",
            timestampMs: timestampMs
        )
    }

    /// 在主线程读取最新权威状态快照。
    @MainActor
    func loadCurrentSnapshot() -> StateSnapshot {
        store.currentSnapshot()
    }

    /// 在主线程将择优布局坐标与可选归档列表原子提交至权威状态存储。
    @MainActor
    private func persistLayout(
        proposal: AILayoutProposal,
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> StateSnapshot {
        try store.applyAILayout(
            placements: proposal.placements,
            archiveWidgetIds: proposal.archiveWidgetIds,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: updatedAtMs
        )
    }

    /// 在主线程同步规划器阶段进度至快照并回调前端状态推送器。
    @MainActor
    private func emitStatus(
        _ payload: PlannerStatusPayload,
        onStatus: @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) {
        _ = store.updatePlannerStatus(payload)
        onStatus(payload)
    }
}

/// 封装 AI 单轮布局规划产出的组件坐标映射与待安全收纳的冗余组件标识列表。
struct AILayoutProposal {
    let placements: [String: GridRect]
    let archiveWidgetIds: [String]
}

/// 封装 AI 桌面布局闭环最终择优选出的布局提案、审校报告与迭代轮次。
private struct LayoutLoopOutcome {
    let proposal: AILayoutProposal
    let report: VisualCritiqueReport
    let rounds: Int
}

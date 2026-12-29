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
    let logger = AppLogger.logger(for: .llm)

    /// 使用状态存储、大模型网关、视觉审校服务、排版求解器与诊断记录器初始化布局服务。
    public init(
        store: any SnapshotStoring,
        gateway: LLMGateway,
        critiqueService: VisualCritiqueService,
        solver: LayoutSolver = LayoutSolver(),
        diagnosticsRecorder: DiagnosticsRecorder? = nil,
        redactor: PrivacyRedactor = PrivacyRedactor(),
        clock: any ClockProtocol = SystemClock()
    ) {
        self.store = store
        self.gateway = gateway
        self.critiqueService = critiqueService
        self.solver = solver
        self.diagnosticsRecorder = diagnosticsRecorder
        self.redactor = redactor
        self.clock = clock
    }

    /// 判定当前自然语言布局指令是否允许移动已锁定锚点并完整保留其原有锁定标记。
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
        let targetId = CoreConstants.layoutPlanTargetWidgetId
        let snapshot = await loadCurrentSnapshot()
        guard !snapshot.widgets.isEmpty else {
            return await finishEmptyDesktop(requestId: requestId, targetId: targetId, onStatus: onStatus)
        }
        let allowMovingLocked = shouldAllowMovingLocked(prompt: prompt, activeWidgets: snapshot.widgets)
        await emitStatus(
            PlannerStatusPayload(
                state: .thinking,
                requestId: requestId,
                targetWidgetId: targetId,
                message: LLMConstants.layoutStatusThinking
            ),
            onStatus: onStatus
        )
        let outcome = await runVerificationLoop(
            requestId: requestId,
            targetId: targetId,
            prompt: prompt,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked,
            onStatus: onStatus
        )
        return try await commitAndReport(
            requestId: requestId,
            targetId: targetId,
            outcome: outcome,
            allowMovingLocked: allowMovingLocked,
            onStatus: onStatus
        )
    }

    /// 顺序执行首轮生成审校与必要时的第二轮缺陷精修，严格保留得分最高合法方案。
    private func runVerificationLoop(
        requestId: String,
        targetId: String,
        prompt: String,
        snapshot: StateSnapshot,
        allowMovingLocked: Bool,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> LayoutLoopOutcome {
        let proposal = await requestModelPlacements(
            prompt: prompt,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked,
            previousPlacements: nil,
            critiqueFeedback: nil
        )
        let placements = proposal ?? solver.solveBentoPlacements(
            grid: snapshot.grid,
            widgets: snapshot.widgets,
            allowMovingLocked: allowMovingLocked
        )
        let verifying = PlannerStatusPayload(
            state: .generating,
            requestId: requestId,
            targetWidgetId: targetId,
            message: LLMConstants.layoutStatusVerifying
        )
        await emitStatus(verifying, onStatus: onStatus)
        let simulated = simulateSnapshot(snapshot, placements: placements, allowMovingLocked: allowMovingLocked)
        let report = await critiqueService.critique(snapshot: simulated, focusWidgetId: nil, round: 1)
        let initial = LayoutLoopOutcome(placements: placements, report: report, rounds: 1)
        guard !report.passed, proposal != nil, LLMConstants.layoutDesignMaxRounds >= 2 else {
            return initial
        }
        return await runRefinementRound(
            requestId: requestId,
            targetId: targetId,
            prompt: prompt,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked,
            incumbent: initial,
            onStatus: onStatus
        )
    }

    /// 携带首轮视觉缺陷反馈向大模型发起第二轮布局精修并单调择优返回更高分方案。
    private func runRefinementRound(
        requestId: String,
        targetId: String,
        prompt: String,
        snapshot: StateSnapshot,
        allowMovingLocked: Bool,
        incumbent: LayoutLoopOutcome,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> LayoutLoopOutcome {
        let refineMsg = String(format: LLMConstants.layoutStatusRefiningFormat, incumbent.report.overallScore)
        await emitStatus(
            PlannerStatusPayload(
                state: .generating,
                requestId: requestId,
                targetWidgetId: targetId,
                message: refineMsg
            ),
            onStatus: onStatus
        )
        let feedback = VisualCritiqueService.formatFeedback(for: incumbent.report)
        guard let refined = await requestModelPlacements(
            prompt: prompt,
            snapshot: snapshot,
            allowMovingLocked: allowMovingLocked,
            previousPlacements: incumbent.placements,
            critiqueFeedback: feedback
        ) else {
            return incumbent
        }
        let refinedSnapshot = simulateSnapshot(snapshot, placements: refined, allowMovingLocked: allowMovingLocked)
        let refinedReport = await critiqueService.critique(snapshot: refinedSnapshot, focusWidgetId: nil, round: 2)
        if isBetter(candidate: refinedReport, than: incumbent.report) {
            return LayoutLoopOutcome(placements: refined, report: refinedReport, rounds: 2)
        }
        return LayoutLoopOutcome(placements: incumbent.placements, report: incumbent.report, rounds: 2)
    }

    /// 原子提交最优布局至权威存储、记录诊断日志并向画布广播就绪评分结果。
    private func commitAndReport(
        requestId: String,
        targetId: String,
        outcome: LayoutLoopOutcome,
        allowMovingLocked: Bool,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        let nowMs = clock.nowTimestampMs()
        let updated = try await persistLayout(
            placements: outcome.placements,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: nowMs
        )
        recordDiagnostics(outcome: outcome, snapshot: updated, timestampMs: nowMs)
        let format = outcome.report.passed
            ? LLMConstants.layoutStatusReadyPassedFormat
            : LLMConstants.layoutStatusReadyBestFormat
        let readyMessage = String(format: format, outcome.report.overallScore)
        await emitStatus(
            PlannerStatusPayload(
                state: .ready,
                requestId: requestId,
                targetWidgetId: targetId,
                message: readyMessage
            ),
            onStatus: onStatus
        )
        return WidgetSubmitPromptResult(widgetId: targetId, snapshot: await loadCurrentSnapshot())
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
        return WidgetSubmitPromptResult(widgetId: targetId, snapshot: await loadCurrentSnapshot())
    }

    /// 判定新候选审校报告是否严格优于当前已记录的最优方案。
    private func isBetter(candidate: VisualCritiqueReport, than incumbent: VisualCritiqueReport) -> Bool {
        if candidate.passed != incumbent.passed {
            return candidate.passed
        }
        return candidate.overallScore > incumbent.overallScore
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
    private func loadCurrentSnapshot() -> StateSnapshot {
        store.currentSnapshot()
    }

    /// 在主线程将择优布局坐标原子提交至权威状态存储。
    @MainActor
    private func persistLayout(
        placements: [String: GridRect],
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> StateSnapshot {
        try store.applyAILayout(
            placements: placements,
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

/// 封装 AI 桌面布局闭环最终择优选出的坐标映射、审校报告与迭代轮次。
private struct LayoutLoopOutcome {
    let placements: [String: GridRect]
    let report: VisualCritiqueReport
    let rounds: Int
}

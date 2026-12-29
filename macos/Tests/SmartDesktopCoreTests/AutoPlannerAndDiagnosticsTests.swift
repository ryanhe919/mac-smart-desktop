// 验证 AutoPlanner 热度评分、节律状态机与绕锁重排、Chrome 链接落盘、偏好兼容与诊断环形缓冲。
import Foundation
import SmartDesktopCore
import Testing

/// 提供可推进固定时间戳的领域时钟测试桩以验证版本与落盘时序。
private final class AutoPlanTestClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var currentMs: Int64

    /// 使用初始毫秒时间戳初始化可控测试时钟。
    init(initialMs: Int64) {
        currentMs = initialMs
    }

    /// 返回当前测试时刻对应的 Date 实例。
    func now() -> Date {
        let ms = lock.withLock { currentMs }
        return Date(timeIntervalSince1970: Double(ms) / CoreConstants.millisecondsPerSecond)
    }

    /// 推进测试时钟至目标毫秒时间戳。
    func advance(to nextMs: Int64) {
        lock.withLock { currentMs = nextMs }
    }
}

/// 覆盖 AutoPlanner、DesktopStateService 链接落盘、旧版偏好兼容与 DiagnosticsRecorder 的测试套件。
@Suite
@MainActor
struct AutoPlannerAndDiagnosticsTests {
    /// 验证 computeProjectHeat 随近期度、脏文件、端口、iTerm2 与交互单调递增并钳制在 [0, 1]。
    @Test
    func projectHeatScoreIsMonotonicAndClampedToUnitInterval() {
        let nowMs = CoreTestConstants.autoPlanBaseTimeMs
        let oldMs = nowMs - CoreTestConstants.autoPlanOneDayMs * 4
        let baseline = AutoPlanner.computeProjectHeat(
            lastActiveAt: oldMs, nowMs: nowMs, dirtyCount: 0,
            hasActivePort: false, hasITermSession: false, recentInteractionCount: 0
        )
        let fresher = AutoPlanner.computeProjectHeat(
            lastActiveAt: nowMs, nowMs: nowMs, dirtyCount: 0,
            hasActivePort: false, hasITermSession: false, recentInteractionCount: 0
        )
        let dirty = AutoPlanner.computeProjectHeat(
            lastActiveAt: nowMs, nowMs: nowMs, dirtyCount: 3,
            hasActivePort: false, hasITermSession: false, recentInteractionCount: 0
        )
        let withPort = AutoPlanner.computeProjectHeat(
            lastActiveAt: nowMs, nowMs: nowMs, dirtyCount: 3,
            hasActivePort: true, hasITermSession: false, recentInteractionCount: 0
        )
        let fullActive = AutoPlanner.computeProjectHeat(
            lastActiveAt: nowMs, nowMs: nowMs, dirtyCount: 3,
            hasActivePort: true, hasITermSession: true, recentInteractionCount: 4
        )
        let clampedMax = AutoPlanner.computeProjectHeat(
            lastActiveAt: nowMs + CoreTestConstants.autoPlanOneDayMs,
            nowMs: nowMs,
            dirtyCount: CoreTestConstants.autoPlanExtremeDirtyCount,
            hasActivePort: true,
            hasITermSession: true,
            recentInteractionCount: CoreTestConstants.autoPlanExtremeInteractions
        )

        #expect(baseline >= CoreConstants.autoPlanMinScore && baseline < fresher)
        #expect(fresher < dirty && dirty < withPort && withPort < fullActive)
        #expect(fullActive <= CoreConstants.autoPlanMaxScore)
        #expect(clampedMax == CoreConstants.autoPlanMaxScore)
    }

    /// 验证 computeWidgetPriority 随交互时效与信号活跃度单调递增且始终钳制在 [0, 1]。
    @Test
    func widgetPriorityScoreIsMonotonicAndClampedToUnitInterval() {
        let nowMs = CoreTestConstants.autoPlanBaseTimeMs
        let oldMs = nowMs - CoreTestConstants.autoPlanOneDayMs * 4
        let staleWidget = makeTestWidget(id: "w-stale", locked: false, priority: 0.2, lastInteractedAt: oldMs)
        let freshWidget = makeTestWidget(id: "w-fresh", locked: false, priority: 0.6, lastInteractedAt: nowMs)

        let lowPrio = AutoPlanner.computeWidgetPriority(widget: staleWidget, nowMs: nowMs, hasActiveSignals: false)
        let midPrio = AutoPlanner.computeWidgetPriority(widget: freshWidget, nowMs: nowMs, hasActiveSignals: false)
        let highPrio = AutoPlanner.computeWidgetPriority(widget: freshWidget, nowMs: nowMs, hasActiveSignals: true)
        let extremeLow = AutoPlanner.computeWidgetPriority(
            widget: makeTestWidget(id: "w-neg", locked: false, priority: -5.0, lastInteractedAt: 0),
            nowMs: nowMs,
            hasActiveSignals: false
        )
        let extremeHigh = AutoPlanner.computeWidgetPriority(
            widget: makeTestWidget(id: "w-over", locked: false, priority: 9.9, lastInteractedAt: nowMs),
            nowMs: nowMs,
            hasActiveSignals: true
        )

        #expect(lowPrio < midPrio && midPrio < highPrio)
        #expect(extremeLow >= CoreConstants.autoPlanMinScore && extremeLow <= CoreConstants.autoPlanMaxScore)
        #expect(extremeHigh == CoreConstants.autoPlanMaxScore)
    }

    /// 验证 evaluateTrigger 立即放行开机与手动触发并严格执行 2 小时休眠门槛。
    @Test
    func evaluateTriggerHandlesStartupManualAndLongSleepThreshold() {
        let planner = AutoPlanner()
        let t0 = CoreTestConstants.autoPlanBaseTimeMs
        let projectA = CoreTestConstants.autoPlanProjectAId

        #expect(planner.evaluateTrigger(reason: .startup, nowMs: t0, topProjectId: projectA))
        #expect(planner.evaluateTrigger(reason: .manual, nowMs: t0 + 1_000, topProjectId: projectA))
        #expect(planner.evaluateTrigger(
            reason: .wakeAfterLongSleep,
            nowMs: t0 + 10_000,
            topProjectId: projectA,
            sleepDurationMs: CoreTestConstants.autoPlanShortSleepMs
        ) == false)
        #expect(planner.evaluateTrigger(
            reason: .wakeAfterLongSleep,
            nowMs: t0 + 20_000,
            topProjectId: projectA,
            sleepDurationMs: CoreTestConstants.autoPlanLongSleepMs
        ) == true)
    }

    /// 验证 Top 项目切换同时受 5 分钟防抖稳定窗与 30 分钟冷却窗双重节律约束。
    @Test
    func evaluateTriggerSuppressesTopProjectJitterAndEnforcesCooldown() {
        let planner = AutoPlanner()
        let t0 = CoreTestConstants.autoPlanBaseTimeMs
        let projectA = CoreTestConstants.autoPlanProjectAId
        let projectB = CoreTestConstants.autoPlanProjectBId
        let projectC = CoreTestConstants.autoPlanProjectCId

        #expect(planner.evaluateTrigger(reason: .startup, nowMs: t0, topProjectId: projectA))
        #expect(planner.evaluateTrigger(reason: .topProjectChanged, nowMs: t0 + 1_000, topProjectId: projectA) == false)

        let switchStart = t0 + 5_000
        #expect(planner.evaluateTrigger(reason: .topProjectChanged, nowMs: switchStart, topProjectId: projectB) == false)
        #expect(planner.evaluateTrigger(
            reason: .topProjectChanged,
            nowMs: switchStart + CoreTestConstants.autoPlanUnderStabilityMs,
            topProjectId: projectB
        ) == false)
        #expect(planner.evaluateTrigger(
            reason: .topProjectChanged,
            nowMs: switchStart + CoreConstants.topProjectStabilityMs,
            topProjectId: projectB
        ) == false)

        let jitterStart = t0 + CoreTestConstants.autoPlanUnderCooldownMs
        #expect(planner.evaluateTrigger(reason: .topProjectChanged, nowMs: jitterStart, topProjectId: projectC) == false)
        #expect(planner.evaluateTrigger(
            reason: .topProjectChanged,
            nowMs: t0 + CoreConstants.autoPlanCooldownMs + 10_000,
            topProjectId: projectC
        ) == false)

        let eligibleTime = jitterStart + CoreConstants.topProjectStabilityMs
        #expect(planner.evaluateTrigger(reason: .topProjectChanged, nowMs: eligibleTime, topProjectId: projectC) == true)
        #expect(planner.evaluateTrigger(
            reason: .topProjectChanged,
            nowMs: eligibleTime + CoreConstants.topProjectStabilityMs,
            topProjectId: projectB
        ) == false)
    }

    /// 验证 planDesktop 与 applyAutoPlan 在全自动溢出重排下 100% 零改动已锁定组件并归档低热度项。
    @Test
    func planDesktopAndApplyAutoPlanNeverMutateLockedWidgetsAndArchiveLowHeatOverflow() throws {
        let db = try SQLiteDatabase.inMemory()
        let clock = AutoPlanTestClock(initialMs: CoreTestConstants.autoPlanBaseTimeMs)
        let service = try DesktopStateService(database: db, clock: clock)
        let recorder = DiagnosticsRecorder()
        let planner = AutoPlanner(diagnosticsRecorder: recorder)

        _ = try service.setLocked(widgetId: M1SeedConstants.projectPodsId, locked: true)
        _ = try service.setLocked(widgetId: M1SeedConstants.quickNoteId, locked: true)
        let lockedBefore = service.currentSnapshot().widgets.filter(\.locked)
        #expect(lockedBefore.count == CoreTestConstants.layoutLockedCount)

        let overflowWidgets = makeOverflowUnlockedWidgets(baseMs: CoreTestConstants.autoPlanBaseTimeMs)
        let allWidgets = service.currentSnapshot().widgets + service.currentSnapshot().archivedWidgets + overflowWidgets
        let planTimeMs = CoreTestConstants.autoPlanBaseTimeMs + CoreConstants.autoPlanCooldownMs
        clock.advance(to: planTimeMs)

        let outcome = planner.planDesktop(
            grid: service.currentSnapshot().grid,
            widgets: allWidgets,
            nowMs: planTimeMs,
            activeSignalTopics: [.projectsRecent],
            trigger: .manual
        )
        #expect(outcome.overflowCount > 0)
        #expect(outcome.archivedCount >= outcome.overflowCount)
        #expect(outcome.lockedCount == lockedBefore.count)

        let updatedSnapshot = try service.applyAutoPlan(outcome)
        for original in lockedBefore {
            #expect(try #require(outcome.plan.activeWidgets.first { $0.id == original.id }) == original)
            #expect(try #require(updatedSnapshot.widgets.first { $0.id == original.id }) == original)
            #expect(try #require(try service.widgetRepository.fetch(id: original.id)) == original)
        }
        #expect(updatedSnapshot.archivedWidgets.allSatisfy { $0.status == .archived && !$0.locked })
        #expect(recorder.snapshot().layoutDecisions.count == 1)
    }

    /// 验证 updateChromeSignal 最多持久化 4 条去重链接且后续 updateProjectsSignal 不覆写已关联链接。
    @Test
    func updateChromeSignalPersistsMaxFourLinkedURLsAndSurvivesProjectsRefresh() throws {
        let db = try SQLiteDatabase.inMemory()
        let clock = AutoPlanTestClock(initialMs: CoreTestConstants.autoPlanBaseTimeMs)
        let service = try DesktopStateService(database: db, clock: clock)
        let initialProject = makeLinkedTestProject(branch: "main", dirtyCount: 1, aheadCount: 0)
        _ = service.updateProjectsSignal([initialProject])

        let chromeTabs = CoreTestConstants.chromeLinkedURLBatch.enumerated().map { idx, url in
            ChromeTabSignalItem(
                id: "tab-\(idx)",
                title: "Doc \(idx)",
                url: url,
                domain: "example.com",
                projectId: initialProject.id,
                lastVisitedAt: CoreTestConstants.autoPlanBaseTimeMs
            )
        }
        let chromeUpdate = service.updateChromeSignal(chromeTabs)
        let expectedTopFour = Array(CoreTestConstants.chromeLinkedURLBatch.prefix(CoreConstants.maxProjectLinkedUrls))
        #expect(chromeUpdate.projects.items.first?.linkedUrls == expectedTopFour)
        #expect(try service.projectRepository.fetchAllSortedByHeat().first?.linkedUrls == expectedTopFour)

        let refreshedProject = makeLinkedTestProject(branch: "feat/m3-qa", dirtyCount: 2, aheadCount: 1)
        let afterProjectsRefresh = service.updateProjectsSignal([refreshedProject])
        #expect(afterProjectsRefresh.projects.items.first?.linkedUrls == expectedTopFour)
        #expect(try service.projectRepository.fetchAllSortedByHeat().first?.linkedUrls == expectedTopFour)
    }

    /// 验证旧版 M1 与 M2 持久化 UserPreferences JSON 可无损向后兼容解码新字段默认值。
    @Test
    func legacyM1AndM2PreferencesDecodeWithSafeM3Defaults() throws {
        let m1 = try JSONDecoder().decode(UserPreferences.self, from: Data(CoreTestConstants.legacyM1PrefsJSON.utf8))
        #expect(m1.ai == .defaultPreferences)
        #expect(m1.enableChrome == false)
        #expect(m1.hasCompletedOnboarding == false)

        let m2 = try JSONDecoder().decode(UserPreferences.self, from: Data(CoreTestConstants.legacyM2PrefsJSON.utf8))
        #expect(m2.ai.routeMode == .localOnly)
        #expect(m2.ai.primaryCLI == .codex)
        #expect(m2.enableChrome == false)
        #expect(m2.hasCompletedOnboarding == false)
        #expect(m2.enableITerm2 == true)
    }

    /// 验证 DiagnosticsRecorder 严格裁剪 Bridge 50、LLM 30 与 Layout 30 环形缓冲上限。
    @Test
    func diagnosticsRecorderEnforcesBridgeFiftyLLMThirtyAndLayoutThirtyCaps() {
        let recorder = DiagnosticsRecorder()
        let baseTs = CoreTestConstants.autoPlanBaseTimeMs

        for idx in 1 ... CoreTestConstants.diagnosticsBridgeOverflowCount {
            recorder.recordBridgeMessage(
                direction: .incoming, kind: CoreConstants.bridgeEnvelopeRequestKind,
                name: "method.\(idx)", ok: true, durationMs: idx, timestampMs: baseTs + Int64(idx)
            )
        }
        for idx in 1 ... CoreTestConstants.diagnosticsLLMOverflowCount {
            recorder.recordLLMRoute(
                taskKind: "context_summarize", providerId: "local_llm", model: "qwen-\(idx)",
                succeeded: true, durationMs: idx * 10, usedFallback: false, timestampMs: baseTs + Int64(idx)
            )
        }
        for idx in 1 ... CoreTestConstants.diagnosticsLayoutOverflowCount {
            recorder.recordLayoutDecision(
                trigger: "manual", activeCount: 5, archivedCount: 2, lockedCount: 2,
                summary: "decision-\(idx)", timestampMs: baseTs + Int64(idx)
            )
        }

        let snap = recorder.snapshot()
        let bridgeStart = CoreTestConstants.diagnosticsBridgeOverflowCount - CoreConstants.diagnosticsMaxBridgeMessages + 1
        let llmStart = CoreTestConstants.diagnosticsLLMOverflowCount - CoreConstants.diagnosticsMaxLLMRoutes + 1
        let layoutStart = CoreTestConstants.diagnosticsLayoutOverflowCount - CoreConstants.diagnosticsMaxLayoutDecisions + 1
        #expect(snap.bridgeMessages.count == CoreConstants.diagnosticsMaxBridgeMessages)
        #expect(snap.bridgeMessages.first?.name == "method.\(bridgeStart)")
        #expect(snap.bridgeMessages.last?.name == "method.\(CoreTestConstants.diagnosticsBridgeOverflowCount)")
        #expect(snap.llmRoutes.count == CoreConstants.diagnosticsMaxLLMRoutes)
        #expect(snap.llmRoutes.first?.model == "qwen-\(llmStart)")
        #expect(snap.layoutDecisions.count == CoreConstants.diagnosticsMaxLayoutDecisions)
        #expect(snap.layoutDecisions.first?.summary == "decision-\(layoutStart)")
    }

    /// 验证 DiagnosticsRecorder 多线程并发写入无竞态崩溃且脱敏导出摘要不含敏感信息。
    @Test
    func diagnosticsRecorderSupportsConcurrentWritesAndRedactedSummaryExport() async {
        let recorder = DiagnosticsRecorder()
        let baseTs = CoreTestConstants.autoPlanBaseTimeMs

        await withTaskGroup(of: Void.self) { group in
            for worker in 0 ..< CoreTestConstants.diagnosticsConcurrentTasks {
                group.addTask {
                    Self.writeConcurrentDiagnosticsBatch(recorder: recorder, worker: worker, baseTs: baseTs)
                }
            }
        }

        let snap = recorder.snapshot()
        #expect(snap.collectors.count == CoreTestConstants.diagnosticsConcurrentTasks)
        #expect(snap.bridgeMessages.count == CoreConstants.diagnosticsMaxBridgeMessages)
        #expect(snap.llmRoutes.count == CoreConstants.diagnosticsMaxLLMRoutes)
        #expect(snap.layoutDecisions.count == CoreConstants.diagnosticsMaxLayoutDecisions)

        let summary = recorder.exportRedactedSummary()
        #expect(summary.contains("[Collectors (\(CoreTestConstants.diagnosticsConcurrentTasks))]"))
        #expect(summary.contains("[Bridge Messages (\(CoreConstants.diagnosticsMaxBridgeMessages))]"))
        #expect(summary.contains("[LLM Routing (\(CoreConstants.diagnosticsMaxLLMRoutes))]"))
        #expect(summary.contains("[Layout Decisions (\(CoreConstants.diagnosticsMaxLayoutDecisions))]"))
        #expect(!summary.contains("AIza"))
        #expect(!summary.contains("Bearer "))
        #expect(!summary.contains("password="))
    }

    /// 在独立后台并发任务中交替写入四类诊断记录并执行只读快照读取。
    private nonisolated static func writeConcurrentDiagnosticsBatch(
        recorder: DiagnosticsRecorder,
        worker: Int,
        baseTs: Int64
    ) {
        for step in 0 ..< CoreTestConstants.diagnosticsConcurrentOpsPerTask {
            let ts = baseTs + Int64(worker * 100 + step)
            recorder.updateCollectorHealth(
                CollectorHealthSnapshot(
                    collectorId: "collector.worker.\(worker)",
                    enabled: true,
                    status: .running,
                    lastRefreshMs: ts,
                    itemCount: step
                )
            )
            recorder.recordBridgeMessage(
                direction: .outgoing, kind: CoreConstants.bridgeEnvelopeEventKind,
                name: "signal.updated", ok: true, timestampMs: ts
            )
            recorder.recordLLMRoute(
                taskKind: "widget_schema_gen", providerId: "antigravity_cli",
                model: "agy-default", succeeded: true, durationMs: step, usedFallback: false, timestampMs: ts
            )
            recorder.recordLayoutDecision(
                trigger: "top_project_changed", activeCount: 5, archivedCount: 1,
                lockedCount: 2, summary: "concurrent-\(worker)-\(step)", timestampMs: ts
            )
            _ = recorder.snapshot()
        }
    }

    /// 构造十个低热度未锁定活跃组件以触发覆盖率预算溢出归档。
    private func makeOverflowUnlockedWidgets(baseMs: Int64) -> [WidgetInstance] {
        (0 ..< CoreTestConstants.autoPlanOverflowUnlockedCount).map { idx in
            let priority = 0.05 + Double(idx) * 0.04
            let ageMs = baseMs - Int64(idx + 1) * CoreTestConstants.autoPlanOneDayMs
            return makeTestWidget(
                id: "w-overflow-\(idx)",
                locked: false,
                priority: priority,
                lastInteractedAt: ageMs,
                grid: GridRect(x: (idx % 3) * 4, y: ((idx / 3) % 4) * 2, w: 4, h: 2)
            )
        }
    }

    /// 构造用于 Chrome 关联链接落盘与覆盖保护测试的项目信号模型。
    private func makeLinkedTestProject(branch: String, dirtyCount: Int, aheadCount: Int) -> ProjectSignalItem {
        ProjectSignalItem(
            id: CoreTestConstants.repoProjectAlphaId,
            name: "SmartDesktop",
            rootPath: CoreTestConstants.repoProjectAlphaPath,
            gitBranch: branch,
            dirtyCount: dirtyCount,
            aheadCount: aheadCount,
            lastCommitMsg: "feat: m3",
            lastCommitAt: CoreTestConstants.autoPlanBaseTimeMs,
            lastActiveAt: CoreTestConstants.autoPlanBaseTimeMs,
            heatScore: CoreTestConstants.repoProjectHeatHigh,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }

    /// 构造用于自动规划热度、优先级与溢出测试的轻量 Schema 组件实例。
    private func makeTestWidget(
        id: String,
        locked: Bool,
        priority: Double,
        lastInteractedAt: Int64,
        grid: GridRect = GridRect(x: 0, y: 0, w: 4, h: 2)
    ) -> WidgetInstance {
        WidgetInstance(
            id: id,
            title: id,
            source: .auto,
            status: .active,
            locked: locked,
            sizeHint: .medium,
            grid: grid,
            priorityScore: priority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [.projectsRecent], actions: [], storage: false),
            state: [:],
            version: 1,
            createdAt: lastInteractedAt,
            updatedAt: lastInteractedAt,
            lastInteractedAt: lastInteractedAt,
            payload: .schema(.quickNote(QuickNoteConfig(placeholder: "", monospace: false, copyable: false)))
        )
    }
}

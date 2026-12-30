// 验证项目热度衰减模型、DesktopStateService 跨信号重排与交互归因以及 WorkContextTracker 追踪。
import Foundation
import SmartDesktopCore
import Testing

/// 支持测试推进当前时刻的可变时钟桩。
private final class SensingMutableClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var currentSeconds: TimeInterval

    /// 使用起始秒级时间戳初始化可变时钟桩。
    init(startSeconds: TimeInterval) {
        currentSeconds = startSeconds
    }

    /// 返回当前模拟时钟对应的日期对象。
    func now() -> Date {
        lock.withLock { Date(timeIntervalSince1970: currentSeconds) }
    }

    /// 将模拟时钟向前推进指定秒数。
    func advance(by seconds: TimeInterval) {
        lock.withLock { currentSeconds += seconds }
    }
}

/// 覆盖热度衰减、跨信号融合重排、动作项目归因与实时工作上下文追踪的单元测试套件。
@Suite
struct SensingHeatAndWorkContextTests {
    /// 验证三十天前多脏文件沉睡仓库热度显著低于两天前活跃干净仓库。
    @Test
    func projectHeatDecaysDormantDirtyRepoBelowRecentCleanRepo() {
        let nowMs = CoreTestConstants.sensingNowMs
        let dormantDirtyHeat = AutoPlanner.computeProjectHeat(
            lastActiveAt: nowMs - CoreTestConstants.sensingThirtyDaysMs,
            nowMs: nowMs,
            dirtyCount: CoreTestConstants.sensingDormantDirtyCount,
            hasActivePort: false,
            hasITermSession: false,
            recentInteractionCount: 0,
            aheadCount: CoreTestConstants.sensingDormantAheadCount,
            hasLinkedUrls: false
        )
        let freshCleanHeat = AutoPlanner.computeProjectHeat(
            lastActiveAt: nowMs - CoreTestConstants.sensingTwoDaysMs,
            nowMs: nowMs,
            dirtyCount: 0,
            hasActivePort: false,
            hasITermSession: false,
            recentInteractionCount: 0
        )
        #expect(dormantDirtyHeat < freshCleanHeat)
        #expect(dormantDirtyHeat >= CoreConstants.autoPlanMinScore)
    }

    /// 验证同一时间点下叠加变更与实时信号单调递增且极端输入严格钳制在零到一。
    @Test
    func projectHeatRemainsMonotonicAtSameTimestampAndClampsBounds() {
        let nowMs = CoreTestConstants.sensingNowMs
        let activeMs = nowMs - CoreTestConstants.sensingOneHourMs
        let base = AutoPlanner.computeProjectHeat(
            lastActiveAt: activeMs,
            nowMs: nowMs,
            dirtyCount: 0,
            hasActivePort: false,
            hasITermSession: false,
            recentInteractionCount: 0
        )
        let withChanges = AutoPlanner.computeProjectHeat(
            lastActiveAt: activeMs,
            nowMs: nowMs,
            dirtyCount: 3,
            hasActivePort: false,
            hasITermSession: false,
            recentInteractionCount: 0,
            aheadCount: 2
        )
        let withLiveSignals = AutoPlanner.computeProjectHeat(
            lastActiveAt: activeMs,
            nowMs: nowMs,
            dirtyCount: 3,
            hasActivePort: true,
            hasITermSession: true,
            recentInteractionCount: 2,
            aheadCount: 2,
            hasLinkedUrls: true
        )
        let extremeMax = AutoPlanner.computeProjectHeat(
            lastActiveAt: nowMs,
            nowMs: nowMs,
            dirtyCount: CoreTestConstants.sensingDormantDirtyCount,
            hasActivePort: true,
            hasITermSession: true,
            recentInteractionCount: CoreTestConstants.sensingExtremeInteractionCount,
            aheadCount: CoreTestConstants.sensingDormantAheadCount,
            hasLinkedUrls: true
        )
        #expect(base < withChanges)
        #expect(withChanges < withLiveSignals)
        #expect(extremeMax <= CoreConstants.autoPlanMaxScore)
    }

    /// 验证端口、iTerm2 与 Chrome 信号更新会触发跨信号热度重算并将活跃项目提升至首位。
    @Test
    @MainActor
    func stateServiceRecomputesHeatAndReordersProjectsAcrossPortsITermAndChrome() throws {
        let clock = SensingMutableClock(startSeconds: CoreTestConstants.sensingNowSeconds)
        let service = try DesktopStateService(database: SQLiteDatabase.inMemory(), clock: clock)
        let alpha = makeProject(
            id: CoreTestConstants.sensingProjectAlphaId,
            name: CoreTestConstants.sensingProjectAlphaName,
            root: CoreTestConstants.sensingProjectAlphaRoot,
            lastActiveAt: CoreTestConstants.sensingNowMs - CoreTestConstants.sensingOneHourMs
        )
        let beta = makeProject(
            id: CoreTestConstants.sensingProjectBetaId,
            name: CoreTestConstants.sensingProjectBetaName,
            root: CoreTestConstants.sensingProjectBetaRoot,
            lastActiveAt: CoreTestConstants.sensingNowMs - CoreTestConstants.sensingTwoDaysMs
        )
        let initial = service.updateProjectsSignal([alpha, beta])
        #expect(initial.projects.items.first?.id == CoreTestConstants.sensingProjectAlphaId)

        let afterPorts = service.updatePortsSignal([makeBetaPort()])
        #expect(afterPorts.ports.items.first?.projectId == CoreTestConstants.sensingProjectBetaId)
        let betaAfterPort = try #require(
            afterPorts.projects.items.first { $0.id == CoreTestConstants.sensingProjectBetaId }
        )
        #expect(betaAfterPort.activePorts == [CoreTestConstants.sensingBetaPort])

        let afterITerm = try #require(service.updateITermSessions([CoreTestConstants.sensingProjectBetaChildPath]))
        let betaAfterITerm = try #require(
            afterITerm.items.first { $0.id == CoreTestConstants.sensingProjectBetaId }
        )
        #expect(betaAfterITerm.hasITermSession)
        #expect(betaAfterITerm.heatScore > betaAfterPort.heatScore)

        let afterChrome = service.updateChromeSignal([makeBetaTab()])
        #expect(afterChrome.projects.items.first?.id == CoreTestConstants.sensingProjectBetaId)
        #expect(afterChrome.projects.items.first?.linkedUrls.contains(CoreTestConstants.sensingBetaDocURL) == true)
    }

    /// 验证 projectIdMatching 对五类路径与链接动作精准归因并驱动近期点击交互热度加权。
    @Test
    @MainActor
    func projectIdMatchingAttributesActionsAndDrivesRecentInteractionWeighting() throws {
        let clock = SensingMutableClock(startSeconds: CoreTestConstants.sensingNowSeconds)
        let service = try DesktopStateService(database: SQLiteDatabase.inMemory(), clock: clock)
        let (alpha, beta) = makeEqualAgeProjectPair()
        _ = service.updateProjectsSignal([alpha, beta])
        let beforeBetaHeat = try #require(
            service.currentSnapshot().signals.projectsRecent.items
                .first { $0.id == CoreTestConstants.sensingProjectBetaId }?.heatScore
        )
        assertAllActionAttributions(in: service)

        for index in 0 ..< CoreTestConstants.sensingInteractionBoostRepeats {
            service.recordActivity(
                source: CoreConstants.activitySourceWidgetClick,
                entityKey: CoreTestConstants.sensingProjectBetaId,
                summary: "click-\(index)"
            )
        }
        let refreshed = service.updateProjectsSignal([alpha, beta])
        let afterBetaHeat = try #require(
            refreshed.projects.items.first { $0.id == CoreTestConstants.sensingProjectBetaId }?.heatScore
        )
        #expect(afterBetaHeat > beforeBetaHeat)
        #expect(refreshed.projects.items.first?.id == CoreTestConstants.sensingProjectBetaId)
    }

    /// 验证 WorkContextTracker 正确映射七类工作模式、累计同模式专注分钟并在切换模式时重置计时。
    @Test
    func workContextTrackerClassifiesModesTracksFocusMinutesAndFormatsSummary() {
        #expect(WorkContextTracker.classifyMode(bundleId: CoreTestConstants.workContextXcodeBundleId, appName: "Xcode") == .coding)
        #expect(WorkContextTracker.classifyMode(bundleId: CoreTestConstants.workContextITermBundleId, appName: "iTerm2") == .terminal)
        #expect(WorkContextTracker.classifyMode(bundleId: CoreTestConstants.workContextChromeBundleId, appName: "Chrome") == .browsing)
        #expect(WorkContextTracker.classifyMode(bundleId: CoreTestConstants.workContextFigmaBundleId, appName: "Figma") == .design)
        #expect(WorkContextTracker.classifyMode(bundleId: CoreTestConstants.workContextSlackBundleId, appName: "Slack") == .communication)
        #expect(WorkContextTracker.classifyMode(bundleId: CoreTestConstants.workContextNotionBundleId, appName: "Notion") == .docs)
        #expect(WorkContextTracker.classifyMode(bundleId: CoreTestConstants.workContextOtherBundleId, appName: "Calc") == .other)

        let tracker = WorkContextTracker()
        let startMs = CoreTestConstants.sensingNowMs
        #expect(tracker.currentSnapshot(atMs: startMs) == nil)
        let initial = tracker.recordActiveApp(
            bundleId: CoreTestConstants.workContextXcodeBundleId,
            appName: "Xcode",
            atMs: startMs
        )
        #expect(initial.focusedMinutes == 0 && initial.summaryText == "编码中（Xcode）")

        let sameModeLater = tracker.recordActiveApp(
            bundleId: CoreTestConstants.workContextCursorBundleId,
            appName: "Cursor",
            atMs: startMs + CoreTestConstants.sensingFifteenMinutesMs
        )
        #expect(sameModeLater.mode == .coding)
        #expect(sameModeLater.focusedMinutes == CoreTestConstants.workContextExpectedFocusMinutes)
        #expect(sameModeLater.summaryText.contains("Cursor") && sameModeLater.summaryText.contains("15 分钟"))

        let switched = tracker.recordActiveApp(
            bundleId: CoreTestConstants.workContextChromeBundleId,
            appName: "Google Chrome",
            atMs: startMs + CoreTestConstants.sensingFifteenMinutesMs + CoreTestConstants.sensingThirtySecondsMs
        )
        #expect(switched.mode == .browsing && switched.focusedMinutes == 0)
        #expect(switched.summaryText == "浏览检索（Google Chrome）")
    }

    /// 断言各类路径与链接安全动作均能准确归因到乙项目且剪贴板动作返回空值。
    @MainActor
    private func assertAllActionAttributions(in service: DesktopStateService) {
        let childPath = CoreTestConstants.sensingProjectBetaChildPath
        let betaId = CoreTestConstants.sensingProjectBetaId
        #expect(service.projectIdMatching(action: .openProjectEditor(projectPath: childPath, editorId: nil)) == betaId)
        #expect(service.projectIdMatching(action: .openInITerm2(directoryPath: childPath)) == betaId)
        #expect(service.projectIdMatching(action: .revealInFinder(filePath: childPath)) == betaId)
        #expect(service.projectIdMatching(action: .quickLookFile(filePath: childPath)) == betaId)
        #expect(service.projectIdMatching(action: .openInChrome(url: CoreTestConstants.sensingBetaDocURL)) == betaId)
        #expect(service.projectIdMatching(action: .copyText(text: "hello")) == nil)
    }

    /// 构造同活跃时刻的甲乙双项目用于交互归因热度对比。
    private func makeEqualAgeProjectPair() -> (ProjectSignalItem, ProjectSignalItem) {
        let activeAt = CoreTestConstants.sensingNowMs - CoreTestConstants.sensingOneHourMs
        let alpha = makeProject(
            id: CoreTestConstants.sensingProjectAlphaId,
            name: CoreTestConstants.sensingProjectAlphaName,
            root: CoreTestConstants.sensingProjectAlphaRoot,
            lastActiveAt: activeAt
        )
        let beta = makeProject(
            id: CoreTestConstants.sensingProjectBetaId,
            name: CoreTestConstants.sensingProjectBetaName,
            root: CoreTestConstants.sensingProjectBetaRoot,
            lastActiveAt: activeAt,
            activePorts: [CoreTestConstants.sensingBetaPort],
            linkedUrls: [CoreTestConstants.sensingBetaDocURL]
        )
        return (alpha, beta)
    }

    /// 构造归属乙项目子目录的测试端口信号项。
    private func makeBetaPort() -> DevPortSignalItem {
        DevPortSignalItem(
            port: CoreTestConstants.sensingBetaPort,
            pid: CoreTestConstants.sensingBetaPid,
            processName: "node",
            framework: "Vite",
            url: CoreTestConstants.sensingBetaURL,
            cwd: CoreTestConstants.sensingProjectBetaChildPath,
            projectId: nil,
            projectName: nil
        )
    }

    /// 构造归属乙项目的测试浏览器标签信号项。
    private func makeBetaTab() -> ChromeTabSignalItem {
        ChromeTabSignalItem(
            id: "tab-beta-doc",
            title: "Beta PR",
            url: CoreTestConstants.sensingBetaDocURL,
            domain: "github.com",
            projectId: CoreTestConstants.sensingProjectBetaId,
            lastVisitedAt: CoreTestConstants.sensingNowMs
        )
    }

    /// 构造用于跨信号热度与归因测试的标准项目信号模型。
    private func makeProject(
        id: String,
        name: String,
        root: String,
        lastActiveAt: Int64,
        activePorts: [Int] = [],
        linkedUrls: [String] = []
    ) -> ProjectSignalItem {
        ProjectSignalItem(
            id: id,
            name: name,
            rootPath: root,
            gitBranch: "main",
            dirtyCount: 0,
            aheadCount: 0,
            lastCommitMsg: "feat: sample",
            lastCommitAt: lastActiveAt,
            lastActiveAt: lastActiveAt,
            heatScore: 0.5,
            activePorts: activePorts,
            hasITermSession: false,
            linkedUrls: linkedUrls,
            preferredIde: nil
        )
    }
}

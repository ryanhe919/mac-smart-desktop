// 验证简报保鲜淘汰、规则去臃肿与 LayoutSolver 锚点安全局部重排及存量覆屏兼容。
import Foundation
import SmartDesktopCore
import Testing

/// 支持步进推进时刻以验证简报 TTL 与跨自然日淘汰逻辑的可变时钟桩。
private final class ReflowTestClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var currentSeconds: TimeInterval

    /// 使用初始 Unix 秒数初始化测试时钟桩。
    init(startSeconds: TimeInterval) {
        currentSeconds = startSeconds
    }

    /// 返回当前时刻对应的日期值。
    func now() -> Date {
        lock.withLock { Date(timeIntervalSince1970: currentSeconds) }
    }

    /// 将当前测试时钟向前推进指定秒数。
    func advance(by seconds: TimeInterval) {
        lock.withLock { currentSeconds += seconds }
    }
}

/// 覆盖上下文简报保鲜与去臃肿、快照裁剪以及锚点安全局部重排硬不变量的单元测试套件。
@Suite
struct BriefFreshnessAndLocalReflowTests {
    /// 验证三十分钟内新鲜 AI 简报无重大切换时不被规则覆写，规则未变时不改时间戳且不重复写库。
    @Test
    @MainActor
    func stateServiceProtectsFreshAIBriefAndDeduplicatesUnchangedRuleBrief() throws {
        let clock = ReflowTestClock(startSeconds: CoreTestConstants.sensingNowSeconds)
        let db = try SQLiteDatabase.inMemory()
        let service = try DesktopStateService(database: db, clock: clock)
        let freshProject = makeProject(
            id: CoreTestConstants.sensingProjectBetaId,
            name: CoreTestConstants.sensingProjectBetaName,
            root: CoreTestConstants.sensingProjectBetaRoot,
            lastActiveAt: CoreTestConstants.sensingNowMs - CoreTestConstants.sensingOneHourMs
        )
        let firstRule = service.updateProjectsSignal([freshProject]).brief
        let countAfterFirst = try countContextSnapshots(in: db)

        clock.advance(by: CoreTestConstants.sensingTenMinutesSeconds)
        let secondRule = service.updateProjectsSignal([freshProject]).brief
        #expect(secondRule.generatedAt == firstRule.generatedAt)
        #expect(try countContextSnapshots(in: db) == countAfterFirst)

        let aiBrief = ContextBriefData(
            summary: CoreTestConstants.briefAISummarySample,
            workstreams: [],
            sourceMode: .localLLM,
            generatedAt: clock.nowTimestampMs()
        )
        _ = service.updateContextBrief(aiBrief)
        clock.advance(by: CoreTestConstants.sensingTenMinutesSeconds)
        let afterMinor = service.updateProjectsSignal([freshProject]).brief
        #expect(afterMinor.sourceMode == .localLLM && afterMinor.summary == CoreTestConstants.briefAISummarySample)

        let afterMajor = service.updatePortsSignal([makeExtraPort()]).brief
        #expect(afterMajor.sourceMode == .rule)
        #expect(afterMajor.summary.contains("\(CoreTestConstants.sensingExtraPort)"))
    }

    /// 验证启动加载超过两小时或跨自然日的旧快照被淘汰重建。
    @Test
    @MainActor
    func bootstrapEvictsStaleAndCrossDayContextSnapshots() throws {
        let shanghai = try #require(TimeZone(identifier: CoreTestConstants.testTimeZoneIdentifier))
        let staleDb = try SQLiteDatabase.inMemory()
        let staleTimeMs = Int64(CoreTestConstants.sensingNowSeconds * 1000.0)
        try seedAIBriefSnapshot(in: staleDb, generatedAt: staleTimeMs)
        let threeHoursLater = ReflowTestClock(
            startSeconds: CoreTestConstants.sensingNowSeconds + CoreTestConstants.sensingThreeHoursSeconds
        )
        let afterThreeHours = try DesktopStateService(
            database: staleDb,
            clock: threeHoursLater,
            timeZoneProvider: { shanghai }
        )
        #expect(afterThreeHours.currentSnapshot().signals.contextBrief.sourceMode == .rule)

        let crossDayDb = try SQLiteDatabase.inMemory()
        let beforeMidnightMs = Int64(CoreTestConstants.sensingCrossDayBeforeMidnightSeconds * 1000.0)
        try seedAIBriefSnapshot(in: crossDayDb, generatedAt: beforeMidnightMs)
        let afterMidnightClock = ReflowTestClock(
            startSeconds: CoreTestConstants.sensingCrossDayAfterMidnightSeconds
        )
        let afterMidnight = try DesktopStateService(
            database: crossDayDb,
            clock: afterMidnightClock,
            timeZoneProvider: { shanghai }
        )
        #expect(afterMidnight.currentSnapshot().signals.contextBrief.sourceMode == .rule)
    }

    /// 验证 ActivityRepository.pruneContextSnapshots 精确裁剪保留最新 N 条简报快照。
    @Test
    func activityRepositoryPrunesContextSnapshotsToKeepLatest() throws {
        let db = try SQLiteDatabase.inMemory()
        let repo = ActivityRepository(database: db)
        let baseMs = CoreTestConstants.sensingNowMs
        for idx in 0 ..< CoreTestConstants.briefPruneSeedCount {
            try repo.saveContextSnapshot(
                ContextBriefData(
                    summary: "snap-\(idx)",
                    workstreams: [],
                    sourceMode: .rule,
                    generatedAt: baseMs + Int64(idx * 1000)
                )
            )
        }
        let deleted = try repo.pruneContextSnapshots(keepLatest: CoreTestConstants.briefPruneKeepCount)
        #expect(deleted == CoreTestConstants.briefPruneExpectedDeleted)
        #expect(try countContextSnapshots(in: db) == CoreTestConstants.briefPruneKeepCount)
        #expect(try repo.fetchLatestContextSnapshot()?.summary == "snap-\(CoreTestConstants.briefPruneSeedCount - 1)")
    }

    /// 验证规则简报排除超七十二小时无端口终端沉睡项目与超二十四小时老收件，全沉睡态回退清爽空闲提示。
    @Test
    func ruleBriefExcludesDormantProjectsAndOldInboxAndFallsBackToIdle() {
        let nowMs = CoreTestConstants.sensingNowMs
        let dormantProject = makeProject(
            id: CoreTestConstants.sensingProjectAlphaId,
            name: CoreTestConstants.sensingProjectAlphaName,
            root: CoreTestConstants.sensingProjectAlphaRoot,
            lastActiveAt: nowMs - CoreTestConstants.sensingFourDaysMs
        )
        let oldInbox = InboxSignalItem(
            id: "inbox-old",
            name: "old-archive.zip",
            path: "/tmp/old-archive.zip",
            kind: .download,
            sizeBytes: 1024,
            fileExtension: "zip",
            thumbnailUrl: nil,
            addedAt: nowMs - CoreTestConstants.sensingThirtyHoursMs
        )
        let idleBrief = RuleContextBriefBuilder().build(
            projects: [dormantProject],
            ports: [],
            inbox: [oldInbox],
            generatedAt: nowMs
        )
        #expect(idleBrief.summary == CoreConstants.idleBriefSummary)
        #expect(idleBrief.workstreams.isEmpty)
    }

    /// 验证 resolvePlacementWithLocalReflow 保持非碰撞组件原位不动并将碰撞未锁定邻居同侧就近让位。
    @Test
    func localReflowKeepsNonCollidingStaticAndNudgesUnlockedSameSide() throws {
        let solver = LayoutSolver()
        let leftStatic = makeWidget(
            id: CoreTestConstants.reflowLeftStationaryId,
            rect: GridRect(x: 0, y: 0, w: 4, h: 3),
            locked: false,
            priority: 0.9
        )
        let target = makeWidget(
            id: CoreTestConstants.reflowTargetId,
            rect: GridRect(x: 8, y: 0, w: 4, h: 2),
            locked: false,
            priority: 0.8
        )
        let unlockedNeighbor = makeWidget(
            id: CoreTestConstants.reflowNeighborId,
            rect: GridRect(x: 8, y: 2, w: 4, h: 2),
            locked: false,
            priority: 0.7
        )
        let reflowed = try solver.resolvePlacementWithLocalReflow(
            targetPlacements: [CoreTestConstants.reflowTargetId: GridRect(x: 8, y: 0, w: 4, h: 3)],
            activeWidgets: [leftStatic, target, unlockedNeighbor],
            grid: .defaultConfig,
            allowMovingLocked: false,
            updatedAtMs: CoreTestConstants.reflowUpdatedAtMs
        )
        let leftAfter = try #require(reflowed.updated.first { $0.id == CoreTestConstants.reflowLeftStationaryId })
        let targetAfter = try #require(reflowed.updated.first { $0.id == CoreTestConstants.reflowTargetId })
        let neighborAfter = try #require(reflowed.updated.first { $0.id == CoreTestConstants.reflowNeighborId })
        #expect(leftAfter.grid == leftStatic.grid)
        #expect(targetAfter.grid == GridRect(x: 8, y: 0, w: 4, h: 3) && targetAfter.sizeHint == .large)
        #expect(targetAfter.locked == false && neighborAfter.locked == false)
        #expect(reflowed.nudgedWidgetIds == [CoreTestConstants.reflowNeighborId])
        #expect(neighborAfter.grid.x >= CoreTestConstants.aestheticRightRailX)
        #expect(!rectsOverlap(targetAfter.grid, neighborAfter.grid))
    }

    /// 验证 resolvePlacementWithLocalReflow 撞锁定锚点或满屏无空位时直接抛错且零静默归档。
    @Test
    func localReflowThrowsOnLockedCollisionOrNoSpace() {
        let solver = LayoutSolver()
        let target = makeWidget(
            id: CoreTestConstants.reflowTargetId,
            rect: GridRect(x: 8, y: 0, w: 4, h: 2),
            locked: false,
            priority: 0.8
        )
        let lockedAnchor = makeWidget(
            id: CoreTestConstants.reflowLockedAnchorId,
            rect: GridRect(x: 8, y: 2, w: 4, h: 2),
            locked: true,
            priority: 0.9
        )
        #expect(throws: SmartDesktopError.self) {
            _ = try solver.resolvePlacementWithLocalReflow(
                targetPlacements: [CoreTestConstants.reflowTargetId: GridRect(x: 8, y: 0, w: 4, h: 3)],
                activeWidgets: [target, lockedAnchor],
                grid: .defaultConfig,
                allowMovingLocked: false,
                updatedAtMs: CoreTestConstants.reflowUpdatedAtMs
            )
        }

        let fillerA = makeWidget(id: "w-fill-a", rect: GridRect(x: 0, y: 0, w: 8, h: 8), locked: false, priority: 0.9)
        let fillerB = makeWidget(id: "w-fill-b", rect: GridRect(x: 8, y: 4, w: 4, h: 4), locked: false, priority: 0.9)
        let neighbor = makeWidget(
            id: CoreTestConstants.reflowNeighborId,
            rect: GridRect(x: 8, y: 2, w: 4, h: 2),
            locked: false,
            priority: 0.7
        )
        #expect(throws: SmartDesktopError.self) {
            _ = try solver.resolvePlacementWithLocalReflow(
                targetPlacements: [CoreTestConstants.reflowTargetId: GridRect(x: 8, y: 0, w: 4, h: 3)],
                activeWidgets: [fillerA, fillerB, target, neighbor],
                grid: .defaultConfig,
                allowMovingLocked: false,
                updatedAtMs: CoreTestConstants.reflowUpdatedAtMs
            )
        }
    }

    /// 验证存量活跃组件超 36 格后 AutoPlanner 不误归档未锁定组件，且 AI 移动锁卡保留原锁定标记。
    @Test
    @MainActor
    func solvePreservesOverBudgetExistingWidgetsAndAILayoutRetainsLockFlag() throws {
        let solver = LayoutSolver()
        let seeded = makeOverBudgetDefaultWidgets()
        let totalCells = seeded.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        #expect(totalCells == CoreTestConstants.reflowExtraOverBudgetCells)

        let outcome = AutoPlanner(layoutSolver: solver).planDesktop(
            grid: .defaultConfig,
            widgets: seeded,
            nowMs: CoreTestConstants.sensingNowMs,
            activeSignalTopics: [.projectsRecent, .portsListening, .contextBrief, .inboxRecent],
            trigger: .manual
        )
        #expect(outcome.activeCount == seeded.count && outcome.archivedCount == 0)

        let lockedCard = makeWidget(
            id: CoreTestConstants.reflowLockedAnchorId,
            rect: GridRect(x: 0, y: 0, w: 4, h: 2),
            locked: true,
            priority: 0.9
        )
        let unlockedCard = makeWidget(
            id: CoreTestConstants.reflowNeighborId,
            rect: GridRect(x: 8, y: 0, w: 4, h: 2),
            locked: false,
            priority: 0.7
        )
        let applied = try LayoutSolver.applyValidatedPlacements(
            placements: [
                CoreTestConstants.reflowLockedAnchorId: GridRect(x: 8, y: 0, w: 4, h: 2),
                CoreTestConstants.reflowNeighborId: GridRect(x: 0, y: 0, w: 4, h: 2),
            ],
            to: [lockedCard, unlockedCard],
            grid: .defaultConfig,
            allowMovingLocked: true,
            updatedAtMs: CoreTestConstants.reflowUpdatedAtMs
        )
        let movedLocked = try #require(applied.updated.first { $0.id == CoreTestConstants.reflowLockedAnchorId })
        let movedUnlocked = try #require(applied.updated.first { $0.id == CoreTestConstants.reflowNeighborId })
        #expect(movedLocked.grid == GridRect(x: 8, y: 0, w: 4, h: 2) && movedLocked.locked == true)
        #expect(movedUnlocked.locked == false)
    }

    /// 构造默认组件扩容至大尺寸后总面积达四十格的存量桌面测试列表。
    @MainActor
    private func makeOverBudgetDefaultWidgets() -> [WidgetInstance] {
        var seeded = DesktopStateService.makeDefaultSeedWidgets(timestampMs: CoreTestConstants.sensingNowMs)
        if let idx = seeded.firstIndex(where: { $0.id == M1SeedConstants.devPortsId }) {
            seeded[idx].grid = GridRect(x: 8, y: 0, w: 4, h: 3)
            seeded[idx].sizeHint = .large
        }
        if let idx = seeded.firstIndex(where: { $0.id == M1SeedConstants.inboxDockId }) {
            seeded[idx].grid = GridRect(x: 8, y: 3, w: 2, h: 2)
        }
        if let idx = seeded.firstIndex(where: { $0.id == M1SeedConstants.quickNoteId }) {
            seeded[idx].grid = GridRect(x: 10, y: 3, w: 2, h: 2)
        }
        return seeded
    }

    /// 向指定内存数据库写入一条 AI 上下文简报快照用于启动淘汰测试。
    private func seedAIBriefSnapshot(in db: SQLiteDatabase, generatedAt: Int64) throws {
        try ActivityRepository(database: db).saveContextSnapshot(
            ContextBriefData(
                summary: CoreTestConstants.briefAISummarySample,
                workstreams: [],
                sourceMode: .localLLM,
                generatedAt: generatedAt
            ),
            modelUsed: CoreConstants.contextBriefLocalModelId
        )
    }

    /// 构造触发重大上下文切换的新增本地端口信号项。
    private func makeExtraPort() -> DevPortSignalItem {
        DevPortSignalItem(
            port: CoreTestConstants.sensingExtraPort,
            pid: CoreTestConstants.sensingExtraPid,
            processName: "node",
            framework: "Vite",
            url: "http://localhost:\(CoreTestConstants.sensingExtraPort)",
            cwd: CoreTestConstants.sensingProjectBetaRoot,
            projectId: CoreTestConstants.sensingProjectBetaId,
            projectName: CoreTestConstants.sensingProjectBetaName
        )
    }

    /// 统计 SQLite 数据库中 context_snapshots 表的当前记录行数。
    private func countContextSnapshots(in db: SQLiteDatabase) throws -> Int {
        let counts = try db.query("SELECT COUNT(*) FROM context_snapshots;") { row in
            Int(row.requiredInt64(at: 0))
        }
        return counts.first ?? 0
    }

    /// 构造用于简报新鲜度测试的标准项目信号实例。
    private func makeProject(id: String, name: String, root: String, lastActiveAt: Int64) -> ProjectSignalItem {
        ProjectSignalItem(
            id: id,
            name: name,
            rootPath: root,
            gitBranch: "main",
            dirtyCount: 1,
            aheadCount: 0,
            lastCommitMsg: "feat: brief",
            lastCommitAt: lastActiveAt,
            lastActiveAt: lastActiveAt,
            heatScore: 0.8,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }

    /// 构造用于局部重排测试的轻量小组件实例。
    private func makeWidget(id: String, rect: GridRect, locked: Bool, priority: Double) -> WidgetInstance {
        let config = QuickNoteConfig(placeholder: "note", monospace: true, copyable: true)
        return WidgetInstance(
            id: id,
            title: id,
            source: .auto,
            status: .active,
            locked: locked,
            sizeHint: LayoutSolver.inferredSizeHint(for: rect),
            grid: rect,
            priorityScore: priority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: true),
            state: [:],
            version: 1,
            createdAt: CoreTestConstants.sensingNowMs,
            updatedAt: CoreTestConstants.sensingNowMs,
            lastInteractedAt: CoreTestConstants.sensingNowMs,
            payload: .schema(.quickNote(config))
        )
    }

    /// 判断两个网格矩形是否存在面积交集。
    private func rectsOverlap(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        lhs.x < rhs.x + rhs.w && rhs.x < lhs.x + lhs.w && lhs.y < rhs.y + rhs.h && rhs.y < lhs.y + lhs.h
    }
}

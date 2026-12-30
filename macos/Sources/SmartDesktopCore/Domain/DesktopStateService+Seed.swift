// 提供 M1 五个默认桌面组件首次种入逻辑与项目端口终端信号交叉归属辅助函数。
import Foundation

/// 为 DesktopStateService 扩展初始快照引导、默认种子构造与信号交叉关联能力。
extension DesktopStateService {
    /// 从持久化仓储引导初始桌面状态快照，淘汰过期旧简报并对持久化项目重算实时衰减热度。
    static func bootstrapSnapshot(
        widgetRepository: WidgetRepository,
        projectRepository: ProjectRepository,
        activityRepository: ActivityRepository,
        briefBuilder: RuleContextBriefBuilder,
        theme: ThemeState,
        windowMode: WindowMode,
        nowDate: Date,
        timeZone: TimeZone,
        timestampMs: Int64
    ) throws -> StateSnapshot {
        let allWidgets = try loadOrSeedWidgets(using: widgetRepository, timestampMs: timestampMs)
        let persistedProjects = try loadRescoredBootstrapProjects(
            projectRepository: projectRepository,
            activityRepository: activityRepository,
            timestampMs: timestampMs
        )
        let systemTime = M0SnapshotStore.makeSystemTimeData(nowDate: nowDate, timeZone: timeZone)
        let brief = resolveBootstrapBrief(
            loaded: try? activityRepository.fetchLatestContextSnapshot(),
            projects: persistedProjects,
            briefBuilder: briefBuilder,
            nowDate: nowDate,
            timeZone: timeZone,
            timestampMs: timestampMs
        )
        let signals = SignalsMap(
            projectsRecent: ProjectsRecentData(items: persistedProjects, updatedAt: timestampMs),
            portsListening: PortsListeningData(items: [], updatedAt: timestampMs),
            contextBrief: brief,
            inboxRecent: InboxRecentData(items: [], updatedAt: timestampMs),
            chromeRecent: ChromeRecentData(items: [], updatedAt: timestampMs),
            systemTime: systemTime
        )
        return StateSnapshot(
            grid: .defaultConfig,
            windowMode: windowMode,
            theme: theme,
            plannerStatus: .idle,
            widgets: allWidgets.filter { $0.status == .active },
            archivedWidgets: allWidgets.filter { $0.status == .archived },
            signals: signals,
            generatedAt: timestampMs
        )
    }

    /// 读取持久化项目列表并结合近期交互次数按当前时刻重算衰减热度并重新排序。
    private static func loadRescoredBootstrapProjects(
        projectRepository: ProjectRepository,
        activityRepository: ActivityRepository,
        timestampMs: Int64
    ) throws -> [ProjectSignalItem] {
        let rawProjects = try projectRepository.fetchAllSortedByHeat().map { $0.toSignalItem() }
        let sinceMs = max(0, timestampMs - CoreConstants.recentInteractionWindowMs)
        let interactions = (try? activityRepository.fetchEntityCounts(
            source: CoreConstants.activitySourceWidgetClick,
            sinceMs: sinceMs
        )) ?? [:]
        return enrichProjects(
            rawProjects,
            ports: [],
            iTermPaths: [],
            nowMs: timestampMs,
            interactionCounts: interactions
        )
    }

    /// 校验启动读取的持久化上下文简报是否在两小时且同一自然日有效期内，过期则即时重建当前简报。
    static func resolveBootstrapBrief(
        loaded: ContextBriefData?,
        projects: [ProjectSignalItem],
        briefBuilder: RuleContextBriefBuilder,
        nowDate: Date,
        timeZone: TimeZone,
        timestampMs: Int64
    ) -> ContextBriefData {
        if let loaded,
           isSnapshotFreshOnStartup(loaded: loaded, nowDate: nowDate, timeZone: timeZone, timestampMs: timestampMs) {
            return loaded
        }
        return briefBuilder.build(
            projects: projects,
            ports: [],
            inbox: [],
            generatedAt: timestampMs
        )
    }

    /// 判断持久化上下文简报是否未超过两小时 TTL 且仍与当前时间位于同一自然日。
    private static func isSnapshotFreshOnStartup(
        loaded: ContextBriefData,
        nowDate: Date,
        timeZone: TimeZone,
        timestampMs: Int64
    ) -> Bool {
        guard loaded.generatedAt > 0 else {
            return false
        }
        let ageMs = timestampMs - loaded.generatedAt
        guard ageMs >= 0, ageMs <= CoreConstants.briefStartupSnapshotTTLMs else {
            return false
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let loadedDate = Date(timeIntervalSince1970: Double(loaded.generatedAt) / CoreConstants.millisecondsPerSecond)
        return calendar.isDate(loadedDate, inSameDayAs: nowDate)
    }

    /// 读取已有组件或在首次空库时原子种入五个零重叠默认核心组件。
    static func loadOrSeedWidgets(
        using repository: WidgetRepository,
        timestampMs: Int64
    ) throws -> [WidgetInstance] {
        let existing = try repository.fetchAll()
        if !existing.isEmpty {
            return existing
        }
        let seeded = makeDefaultSeedWidgets(timestampMs: timestampMs)
        try repository.upsertBatch(seeded)
        return seeded
    }

    /// 构造 12×8 网格总占比 37.5% 且留出中央壁纸呼吸区的五个默认核心小组件。
    public static func makeDefaultSeedWidgets(timestampMs: Int64) -> [WidgetInstance] {
        [
            makeProjectPodsWidget(timestampMs: timestampMs),
            makeDevPortsWidget(timestampMs: timestampMs),
            makeContextBriefWidget(timestampMs: timestampMs),
            makeInboxDockWidget(timestampMs: timestampMs),
            makeQuickNoteWidget(timestampMs: timestampMs),
        ]
    }

    /// 构造默认不锁定的活跃项目舱小组件实例。
    private static func makeProjectPodsWidget(timestampMs: Int64) -> WidgetInstance {
        let config = ProjectPodsConfig(
            maxItems: M1SeedConstants.projectPodsMaxItems,
            showGitDiff: true,
            showPorts: true,
            showITermBadge: true,
            actions: [.openProjectEditor, .openInITerm2, .openInChrome]
        )
        let rect = GridRect(
            x: M1SeedConstants.projectPodsX,
            y: M1SeedConstants.projectPodsY,
            w: M1SeedConstants.projectPodsW,
            h: M1SeedConstants.projectPodsH
        )
        return WidgetInstance(
            id: M1SeedConstants.projectPodsId,
            title: M1SeedConstants.projectPodsTitle,
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: .large,
            grid: rect,
            priorityScore: M1SeedConstants.projectPodsPriority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(
                subscriptions: [.projectsRecent, .portsListening],
                actions: [.openProjectEditor, .openInITerm2, .openInChrome, .revealInFinder, .copyText],
                storage: false
            ),
            state: [:],
            version: M1SeedConstants.initialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .schema(.projectPods(config))
        )
    }

    /// 构造默认自动排版的本地服务端口雷达小组件实例。
    private static func makeDevPortsWidget(timestampMs: Int64) -> WidgetInstance {
        let config = DevPortsConfig(
            maxItems: M1SeedConstants.devPortsMaxItems,
            showFramework: true,
            showProjectLink: true,
            actions: [.openInChrome, .copyText, .openInITerm2]
        )
        let rect = GridRect(
            x: M1SeedConstants.devPortsX,
            y: M1SeedConstants.devPortsY,
            w: M1SeedConstants.devPortsW,
            h: M1SeedConstants.devPortsH
        )
        return WidgetInstance(
            id: M1SeedConstants.devPortsId,
            title: M1SeedConstants.devPortsTitle,
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: rect,
            priorityScore: M1SeedConstants.devPortsPriority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(
                subscriptions: [.portsListening],
                actions: [.openInChrome, .copyText, .openInITerm2],
                storage: false
            ),
            state: [:],
            version: M1SeedConstants.initialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .schema(.devPorts(config))
        )
    }

    /// 构造默认自动排版的上下文简报小组件实例。
    private static func makeContextBriefWidget(timestampMs: Int64) -> WidgetInstance {
        let config = ContextBriefConfig(
            maxWorkstreams: M1SeedConstants.contextBriefMaxWorkstreams,
            showRefreshButton: true
        )
        let rect = GridRect(
            x: M1SeedConstants.contextBriefX,
            y: M1SeedConstants.contextBriefY,
            w: M1SeedConstants.contextBriefW,
            h: M1SeedConstants.contextBriefH
        )
        return WidgetInstance(
            id: M1SeedConstants.contextBriefId,
            title: M1SeedConstants.contextBriefTitle,
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: rect,
            priorityScore: M1SeedConstants.contextBriefPriority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(
                subscriptions: [.contextBrief],
                actions: [.openProjectEditor, .revealInFinder],
                storage: false
            ),
            state: [:],
            version: M1SeedConstants.initialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .schema(.contextBrief(config))
        )
    }

    /// 构造默认自动排版的临时收件浮岛小组件实例。
    private static func makeInboxDockWidget(timestampMs: Int64) -> WidgetInstance {
        let config = InboxDockConfig(
            maxItems: M1SeedConstants.inboxDockMaxItems,
            kinds: [.download, .screenshot],
            showThumbnails: true,
            actions: [.quickLookFile, .revealInFinder, .copyText]
        )
        let rect = GridRect(
            x: M1SeedConstants.inboxDockX,
            y: M1SeedConstants.inboxDockY,
            w: M1SeedConstants.inboxDockW,
            h: M1SeedConstants.inboxDockH
        )
        return WidgetInstance(
            id: M1SeedConstants.inboxDockId,
            title: M1SeedConstants.inboxDockTitle,
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: rect,
            priorityScore: M1SeedConstants.inboxDockPriority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(
                subscriptions: [.inboxRecent],
                actions: [.quickLookFile, .revealInFinder, .copyText],
                storage: false
            ),
            state: [:],
            version: M1SeedConstants.initialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .schema(.inboxDock(config))
        )
    }

    /// 构造默认不锁定的调试命令速记便签小组件实例。
    private static func makeQuickNoteWidget(timestampMs: Int64) -> WidgetInstance {
        let config = QuickNoteConfig(
            placeholder: M1SeedConstants.quickNotePlaceholder,
            monospace: true,
            copyable: true
        )
        let rect = GridRect(
            x: M1SeedConstants.quickNoteX,
            y: M1SeedConstants.quickNoteY,
            w: M1SeedConstants.quickNoteW,
            h: M1SeedConstants.quickNoteH
        )
        return WidgetInstance(
            id: M1SeedConstants.quickNoteId,
            title: M1SeedConstants.quickNoteTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: rect,
            priorityScore: M1SeedConstants.quickNotePriority,
            userPrompt: M1SeedConstants.quickNotePrompt,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [.copyText], storage: true),
            state: [M0SeedConstants.quickNoteStateKey: .string(M1SeedConstants.quickNoteInitialContent)],
            version: M1SeedConstants.initialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .schema(.quickNote(config))
        )
    }
}

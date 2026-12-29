// 构造桌面壳初始化阶段使用的种子小组件、初始信号集合与时间格式化数据。
import Foundation

/// 为 M0SnapshotStore 提供初始桌面快照、种子组件与系统时间构造辅助方法。
extension M0SnapshotStore {
    /// 构造符合全量契约的初始桌面快照与种子组件。
    static func makeInitialSnapshot(
        theme: ThemeState,
        windowMode: WindowMode,
        nowDate: Date,
        timeZone: TimeZone,
        workspaceRoot: URL?
    ) -> StateSnapshot {
        let systemTime = makeSystemTimeData(nowDate: nowDate, timeZone: timeZone)
        let timestampMs = systemTime.now
        let widgets = [
            makeProjectsWidget(timestampMs: timestampMs),
            makeQuickNoteWidget(timestampMs: timestampMs),
        ]
        let signals = makeInitialSignals(
            systemTime: systemTime,
            timestampMs: timestampMs,
            workspaceRoot: workspaceRoot
        )
        return StateSnapshot(
            grid: .defaultConfig,
            windowMode: windowMode,
            theme: theme,
            plannerStatus: .idle,
            widgets: widgets,
            archivedWidgets: [],
            signals: signals,
            generatedAt: timestampMs
        )
    }

    /// 将当前日期与时区格式化为符合契约的系统时间信号数据。
    static func makeSystemTimeData(nowDate: Date, timeZone: TimeZone) -> SystemTimeData {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: CoreConstants.posixLocaleIdentifier)
        formatter.timeZone = timeZone
        formatter.dateFormat = CoreConstants.isoDateFormat
        return SystemTimeData(
            now: timestampMs(from: nowDate),
            timezone: timeZone.identifier,
            isoDate: formatter.string(from: nowDate)
        )
    }

    /// 将日期对象转换为非负 Unix 毫秒整数时间戳。
    static func timestampMs(from date: Date) -> Int64 {
        max(0, Int64((date.timeIntervalSince1970 * CoreConstants.millisecondsPerSecond).rounded()))
    }

    /// 构造默认活跃项目舱小组件实例并声明完整项目交互动作白名单。
    private static func makeProjectsWidget(timestampMs: Int64) -> WidgetInstance {
        let config = ProjectPodsConfig(
            maxItems: M0SeedConstants.projectsMaxItems,
            showGitDiff: true,
            showPorts: true,
            showITermBadge: true,
            actions: [.openProjectEditor, .openInITerm2, .openInChrome]
        )
        let grid = GridRect(
            x: M0SeedConstants.projectsGridX,
            y: M0SeedConstants.projectsGridY,
            w: M0SeedConstants.projectsGridW,
            h: M0SeedConstants.projectsGridH
        )
        return WidgetInstance(
            id: M0SeedConstants.projectsWidgetId,
            title: M0SeedConstants.projectsWidgetTitle,
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: .large,
            grid: grid,
            priorityScore: M0SeedConstants.projectsPriorityScore,
            userPrompt: nil,
            capabilities: makeProjectsCapabilities(),
            state: [:],
            version: M0SeedConstants.initialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .schema(.projectPods(config))
        )
    }

    /// 构造默认活跃项目舱小组件的只读订阅与受控安全动作能力白名单。
    private static func makeProjectsCapabilities() -> WidgetCapabilities {
        WidgetCapabilities(
            subscriptions: [.projectsRecent, .portsListening],
            actions: [.openProjectEditor, .openInITerm2, .openInChrome, .revealInFinder, .copyText],
            storage: false
        )
    }

    /// 构造液态玻璃验证便签小组件实例。
    private static func makeQuickNoteWidget(timestampMs: Int64) -> WidgetInstance {
        let config = QuickNoteConfig(
            placeholder: M0SeedConstants.quickNotePlaceholder,
            monospace: true,
            copyable: true
        )
        return WidgetInstance(
            id: M0SeedConstants.quickNoteWidgetId,
            title: M0SeedConstants.quickNoteWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: GridRect(
                x: M0SeedConstants.quickNoteGridX,
                y: M0SeedConstants.quickNoteGridY,
                w: M0SeedConstants.quickNoteGridW,
                h: M0SeedConstants.quickNoteGridH
            ),
            priorityScore: M0SeedConstants.quickNotePriorityScore,
            userPrompt: M0SeedConstants.quickNotePrompt,
            capabilities: WidgetCapabilities(
                subscriptions: [],
                actions: [.copyText],
                storage: true
            ),
            state: [M0SeedConstants.quickNoteStateKey: .string(M0SeedConstants.quickNoteInitialContent)],
            version: M0SeedConstants.initialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .schema(.quickNote(config))
        )
    }

    /// 构造全量六类标准初始本地信号集合。
    private static func makeInitialSignals(
        systemTime: SystemTimeData,
        timestampMs: Int64,
        workspaceRoot: URL?
    ) -> SignalsMap {
        let projects = discoverInitialProjects(in: workspaceRoot, fallbackTimestampMs: timestampMs)
        let port = DevPortSignalItem(
            port: M0SeedConstants.devPortNumber,
            pid: M0SeedConstants.devPortPid,
            processName: M0SeedConstants.devPortProcessName,
            framework: M0SeedConstants.devPortFramework,
            url: M0SeedConstants.devPortURL,
            cwd: projects.first?.rootPath ?? M0SeedConstants.projectRootPath,
            projectId: projects.first?.id ?? M0SeedConstants.projectId,
            projectName: projects.first?.name ?? M0SeedConstants.projectName
        )
        return SignalsMap(
            projectsRecent: ProjectsRecentData(items: projects, updatedAt: timestampMs),
            portsListening: PortsListeningData(items: [port], updatedAt: timestampMs),
            contextBrief: ContextBriefData(
                summary: M0SeedConstants.contextBriefSummary,
                workstreams: [],
                sourceMode: .rule,
                generatedAt: timestampMs
            ),
            inboxRecent: InboxRecentData(items: [], updatedAt: timestampMs),
            chromeRecent: ChromeRecentData(items: [], updatedAt: timestampMs),
            systemTime: systemTime
        )
    }
}

// 维护 M0 阶段桌面壳联调与验证使用的内存权威状态快照存储。
import Foundation

/// 管理 M0 桌面状态快照并支持锁定、位置调整、主题、窗口模式与时间刷新。
@MainActor
public final class M0SnapshotStore {
    private var snapshot: StateSnapshot
    private let nowProvider: @Sendable () -> Date
    private let timeZoneProvider: @Sendable () -> TimeZone

    /// 使用初始主题、窗口模式与可注入时钟初始化 M0 内存状态存储。
    public init(
        initialTheme: ThemeState = .defaultDark,
        initialWindowMode: WindowMode = .desktop,
        nowProvider: @escaping @Sendable () -> Date = Date.init,
        timeZoneProvider: @escaping @Sendable () -> TimeZone = { .current }
    ) {
        self.nowProvider = nowProvider
        self.timeZoneProvider = timeZoneProvider
        let nowDate = nowProvider()
        let timeZone = timeZoneProvider()
        snapshot = Self.makeInitialSnapshot(
            theme: initialTheme,
            windowMode: initialWindowMode,
            nowDate: nowDate,
            timeZone: timeZone
        )
    }

    /// 返回当前内存持有的完整桌面状态快照。
    public func currentSnapshot() -> StateSnapshot {
        snapshot
    }

    /// 按唯一标识查找当前桌面活跃组件实例。
    public func widget(id: String) -> WidgetInstance? {
        snapshot.widgets.first { $0.id == id }
    }

    /// 切换指定活跃小组件的锁定锚点状态并返回更新后的实例。
    public func setLocked(widgetId: String, locked: Bool) throws -> WidgetInstance {
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        let timestampMs = Self.timestampMs(from: nowProvider())
        snapshot.widgets[index].locked = locked
        snapshot.widgets[index].updatedAt = timestampMs
        snapshot.widgets[index].lastInteractedAt = timestampMs
        snapshot.widgets[index].version += 1
        snapshot.generatedAt = timestampMs
        return snapshot.widgets[index]
    }

    /// 更新指定活跃小组件的网格坐标与锁定状态并返回更新后的实例。
    public func updatePlacement(widgetId: String, grid: GridRect, locked: Bool) throws -> WidgetInstance {
        guard grid.x + grid.w <= snapshot.grid.columns,
              grid.y + grid.h <= snapshot.grid.rows else {
            throw SmartDesktopError.invalidParams("Grid placement exceeds canvas grid boundaries")
        }
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        let timestampMs = Self.timestampMs(from: nowProvider())
        snapshot.widgets[index].grid = grid
        snapshot.widgets[index].locked = locked
        snapshot.widgets[index].updatedAt = timestampMs
        snapshot.widgets[index].lastInteractedAt = timestampMs
        snapshot.widgets[index].version += 1
        snapshot.generatedAt = timestampMs
        return snapshot.widgets[index]
    }

    /// 更新快照中的主题与无障碍状态并返回生效的主题模型。
    @discardableResult
    public func updateTheme(_ theme: ThemeState) -> ThemeState {
        snapshot.theme = theme
        snapshot.generatedAt = Self.timestampMs(from: nowProvider())
        return theme
    }

    /// 更新快照中的窗口双态模式并返回生效的窗口模式。
    @discardableResult
    public func updateWindowMode(_ mode: WindowMode) -> WindowMode {
        snapshot.windowMode = mode
        snapshot.generatedAt = Self.timestampMs(from: nowProvider())
        return mode
    }

    /// 使用当前时钟重新生成并写入系统时间信号负载。
    @discardableResult
    public func refreshSystemTime() -> SystemTimeData {
        let systemTime = Self.makeSystemTimeData(nowDate: nowProvider(), timeZone: timeZoneProvider())
        snapshot.signals.systemTime = systemTime
        snapshot.generatedAt = systemTime.now
        return systemTime
    }

    /// 构造符合全量契约的 M0 初始桌面快照与种子组件。
    private static func makeInitialSnapshot(
        theme: ThemeState,
        windowMode: WindowMode,
        nowDate: Date,
        timeZone: TimeZone
    ) -> StateSnapshot {
        let systemTime = makeSystemTimeData(nowDate: nowDate, timeZone: timeZone)
        let timestampMs = systemTime.now
        let widgets = [
            makeProjectsWidget(timestampMs: timestampMs),
            makeQuickNoteWidget(timestampMs: timestampMs),
        ]
        let signals = makeInitialSignals(systemTime: systemTime, timestampMs: timestampMs)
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

    /// 构造 M0 默认活跃项目舱小组件实例。
    private static func makeProjectsWidget(timestampMs: Int64) -> WidgetInstance {
        let actions: [ActionType] = [.openProjectEditor, .openInITerm2, .openInChrome]
        let config = ProjectPodsConfig(
            maxItems: M0SeedConstants.projectsMaxItems,
            showGitDiff: true,
            showPorts: true,
            showITermBadge: true,
            actions: actions
        )
        return WidgetInstance(
            id: M0SeedConstants.projectsWidgetId,
            title: M0SeedConstants.projectsWidgetTitle,
            source: .auto,
            status: .active,
            locked: true,
            sizeHint: .large,
            grid: GridRect(
                x: M0SeedConstants.projectsGridX,
                y: M0SeedConstants.projectsGridY,
                w: M0SeedConstants.projectsGridW,
                h: M0SeedConstants.projectsGridH
            ),
            priorityScore: M0SeedConstants.projectsPriorityScore,
            userPrompt: nil,
            capabilities: WidgetCapabilities(
                subscriptions: [.projectsRecent, .portsListening],
                actions: actions,
                storage: false
            ),
            state: [:],
            version: M0SeedConstants.initialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .schema(.projectPods(config))
        )
    }

    /// 构造 M0 液态玻璃验证便签小组件实例。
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

    /// 构造 M0 全量六类标准初始本地信号集合。
    private static func makeInitialSignals(systemTime: SystemTimeData, timestampMs: Int64) -> SignalsMap {
        let project = ProjectSignalItem(
            id: M0SeedConstants.projectId,
            name: M0SeedConstants.projectName,
            rootPath: M0SeedConstants.projectRootPath,
            gitBranch: M0SeedConstants.projectBranch,
            dirtyCount: M0SeedConstants.projectDirtyCount,
            aheadCount: M0SeedConstants.projectAheadCount,
            lastCommitMsg: M0SeedConstants.projectLastCommitMsg,
            lastCommitAt: timestampMs,
            lastActiveAt: timestampMs,
            heatScore: M0SeedConstants.projectHeatScore,
            activePorts: [M0SeedConstants.devPortNumber],
            hasITermSession: true,
            linkedUrls: [M0SeedConstants.devPortURL],
            preferredIde: nil
        )
        let port = DevPortSignalItem(
            port: M0SeedConstants.devPortNumber,
            pid: M0SeedConstants.devPortPid,
            processName: M0SeedConstants.devPortProcessName,
            framework: M0SeedConstants.devPortFramework,
            url: M0SeedConstants.devPortURL,
            cwd: M0SeedConstants.projectRootPath,
            projectId: M0SeedConstants.projectId,
            projectName: M0SeedConstants.projectName
        )
        return SignalsMap(
            projectsRecent: ProjectsRecentData(items: [project], updatedAt: timestampMs),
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

    /// 将当前日期与时区格式化为符合契约的系统时间信号数据。
    private static func makeSystemTimeData(nowDate: Date, timeZone: TimeZone) -> SystemTimeData {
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
    private static func timestampMs(from date: Date) -> Int64 {
        max(0, Int64((date.timeIntervalSince1970 * CoreConstants.millisecondsPerSecond).rounded()))
    }
}

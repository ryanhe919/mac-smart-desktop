// 统一按用户偏好编排五个本地感知采集器的启停、暂停恢复、热重载与按需刷新。
import Foundation
import SmartDesktopCore

/// 协调全部本地感知采集器生命周期并将采集事件统一汇入 SignalBus。
public final class CollectorCoordinator: @unchecked Sendable {
    public let signalBus: SignalBus
    public let projectGitCollector: ProjectGitCollector
    public let devPortCollector: DevPortCollector
    public let inboxCollector: InboxCollector
    public let activeAppCollector: ActiveAppCollector
    public let iTerm2Collector: ITerm2Collector

    private let lock = NSLock()
    private var activePreferences: UserPreferences
    private var runningIds: Set<String> = []
    private var isPaused: Bool = false

    /// 使用事件总线、初始用户偏好与可注入外部系统依赖初始化采集协调器。
    public init(
        signalBus: SignalBus = SignalBus(),
        initialPreferences: UserPreferences = .defaultPreferences(),
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        clock: any ClockProtocol = SystemClock()
    ) {
        self.signalBus = signalBus
        self.activePreferences = initialPreferences
        let initialRoots = initialPreferences.workspaceRoots.map { URL(fileURLWithPath: $0, isDirectory: true) }
        self.projectGitCollector = ProjectGitCollector(
            workspaceRoots: initialRoots,
            processRunner: processRunner,
            fileSystem: fileSystem,
            clock: clock
        )
        self.devPortCollector = DevPortCollector(processRunner: processRunner)
        self.inboxCollector = InboxCollector(fileSystem: fileSystem, clock: clock)
        self.activeAppCollector = ActiveAppCollector()
        self.iTerm2Collector = ITerm2Collector(processRunner: processRunner)
    }

    /// 按当前配置启动已启用的本地采集器并在热更新偏好时动态开关或重载工作区目录。
    public func applyPreferences(_ preferences: UserPreferences) async {
        let previous = lock.withLock { () -> UserPreferences in
            let old = activePreferences
            activePreferences = preferences
            return old
        }
        let nextRoots = preferences.workspaceRoots.map { URL(fileURLWithPath: $0, isDirectory: true) }
        let rootsChanged = previous.workspaceRoots != preferences.workspaceRoots
        await reconcile(projectGitCollector, enabled: preferences.enableProjectGit)
        if preferences.enableProjectGit && rootsChanged {
            await projectGitCollector.updateWorkspaceRoots(nextRoots)
        }
        await reconcile(devPortCollector, enabled: preferences.enableDevPorts)
        await reconcile(inboxCollector, enabled: preferences.enableInbox)
        await reconcile(activeAppCollector, enabled: preferences.enableActiveApp)
        await reconcile(iTerm2Collector, enabled: preferences.enableITerm2)
        if !preferences.enableITerm2 {
            signalBus.publish(.iTermSessionsUpdated(paths: []))
        }
    }

    /// 联动暂停或恢复事件总线及全部底层采集器的后台轮询与监听处理。
    public func setPaused(_ paused: Bool) async {
        lock.withLock { isPaused = paused }
        signalBus.setPaused(paused)
        projectGitCollector.setPaused(paused)
        devPortCollector.setPaused(paused)
        inboxCollector.setPaused(paused)
        activeAppCollector.setPaused(paused)
        iTerm2Collector.setPaused(paused)
        if !paused {
            _ = await refreshAllNow(topics: nil)
        }
    }

    /// 向端口雷达同步最新项目列表以实时维护端口到项目的目录归属。
    public func updateKnownProjects(_ projects: [ProjectSignalItem]) {
        devPortCollector.updateKnownProjects(projects)
    }

    /// 同步计算指定主题子集下当前将触发刷新的已启用本地信号主题列表。
    public func scheduledTopics(for requestedTopics: [SignalTopic]?) -> [SignalTopic] {
        let prefs = lock.withLock { activePreferences }
        let targets = requestedTopics ?? SignalTopic.allCases
        var topics: [SignalTopic] = []
        if targets.contains(.projectsRecent) && prefs.enableProjectGit {
            topics.append(.projectsRecent)
        }
        if targets.contains(.portsListening) && prefs.enableDevPorts {
            topics.append(.portsListening)
        }
        if targets.contains(.inboxRecent) && prefs.enableInbox {
            topics.append(.inboxRecent)
        }
        if targets.contains(.contextBrief) && (prefs.enableProjectGit || prefs.enableDevPorts || prefs.enableInbox) {
            topics.append(.contextBrief)
        }
        return topics
    }

    /// 并发触发与目标主题匹配的已启用采集器立即刷新并返回实际刷新的主题列表。
    @discardableResult
    public func refreshAllNow(topics: [SignalTopic]?) async -> [SignalTopic] {
        let state = lock.withLock { (prefs: activePreferences, paused: isPaused) }
        guard !state.paused else {
            return []
        }
        let targetTopics = topics ?? SignalTopic.allCases
        let refreshProjects = state.prefs.enableProjectGit
            && (targetTopics.contains(.projectsRecent) || targetTopics.contains(.contextBrief))
        let refreshPorts = state.prefs.enableDevPorts
            && (targetTopics.contains(.portsListening) || targetTopics.contains(.contextBrief))
        let refreshInbox = state.prefs.enableInbox
            && (targetTopics.contains(.inboxRecent) || targetTopics.contains(.contextBrief))
        let refreshITerm = state.prefs.enableITerm2 && refreshProjects

        await withTaskGroup(of: Void.self) { group in
            if refreshProjects {
                group.addTask { await self.projectGitCollector.refreshNow() }
            }
            if refreshPorts {
                group.addTask { await self.devPortCollector.refreshNow() }
            }
            if refreshInbox {
                group.addTask { await self.inboxCollector.refreshNow() }
            }
            if refreshITerm {
                group.addTask { await self.iTerm2Collector.refreshNow() }
            }
        }
        return scheduledTopics(for: topics)
    }

    /// 停止全部运行中的采集器并关闭事件总线订阅流以安全退出应用。
    public func stopAll() async {
        await projectGitCollector.stop()
        await devPortCollector.stop()
        await inboxCollector.stop()
        await activeAppCollector.stop()
        await iTerm2Collector.stop()
        lock.withLock { runningIds.removeAll() }
        signalBus.finishAll()
    }

    /// 根据期望开关状态启动尚未运行的采集器或停止已被禁用的采集器。
    private func reconcile(_ collector: any SignalCollector, enabled: Bool) async {
        let currentlyRunning = lock.withLock { runningIds.contains(collector.collectorId) }
        if enabled && !currentlyRunning {
            lock.withLock { _ = runningIds.insert(collector.collectorId) }
            let bus = signalBus
            await collector.start { signal in
                bus.publish(signal)
            }
        } else if !enabled && currentlyRunning {
            lock.withLock { _ = runningIds.remove(collector.collectorId) }
            await collector.stop()
        }
    }
}

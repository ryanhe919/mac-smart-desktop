// 统一按用户偏好编排六个本地感知采集器的启停、暂停恢复、热重载、刷新与健康诊断上报。
import Foundation
import SmartDesktopCore

/// 协调全部本地感知采集器生命周期、信号汇总与诊断健康上报的协调器。
public final class CollectorCoordinator: @unchecked Sendable {
    public let signalBus: SignalBus
    public let projectGitCollector: ProjectGitCollector
    public let devPortCollector: DevPortCollector
    public let inboxCollector: InboxCollector
    public let activeAppCollector: ActiveAppCollector
    public let iTerm2Collector: ITerm2Collector
    public let chromeCollector: ChromeCollector
    public let diagnosticsRecorder: DiagnosticsRecorder?

    private let clock: any ClockProtocol
    private let lock = NSLock()
    private var activePreferences: UserPreferences
    private var runningIds: Set<String> = []
    private var lastCountsById: [String: Int] = [:]
    private var lastRefreshById: [String: Int64] = [:]
    private var isPaused: Bool = false

    /// 使用事件总线、初始用户偏好、外部系统依赖与可选诊断记录器初始化采集协调器。
    public init(
        signalBus: SignalBus = SignalBus(),
        initialPreferences: UserPreferences = .defaultPreferences(),
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        clock: any ClockProtocol = SystemClock(),
        diagnosticsRecorder: DiagnosticsRecorder? = nil
    ) {
        self.signalBus = signalBus
        activePreferences = initialPreferences
        self.clock = clock
        self.diagnosticsRecorder = diagnosticsRecorder
        let initialRoots = initialPreferences.workspaceRoots.map { URL(fileURLWithPath: $0, isDirectory: true) }
        projectGitCollector = ProjectGitCollector(
            workspaceRoots: initialRoots,
            processRunner: processRunner,
            fileSystem: fileSystem,
            clock: clock
        )
        devPortCollector = DevPortCollector(processRunner: processRunner)
        inboxCollector = InboxCollector(fileSystem: fileSystem, clock: clock)
        activeAppCollector = ActiveAppCollector()
        iTerm2Collector = ITerm2Collector(processRunner: processRunner)
        chromeCollector = ChromeCollector(processRunner: processRunner, clock: clock)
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
        if preferences.enableProjectGit, rootsChanged {
            await projectGitCollector.updateWorkspaceRoots(nextRoots)
        }
        await reconcile(devPortCollector, enabled: preferences.enableDevPorts)
        await reconcile(inboxCollector, enabled: preferences.enableInbox)
        await reconcile(activeAppCollector, enabled: preferences.enableActiveApp)
        await reconcile(iTerm2Collector, enabled: preferences.enableITerm2)
        await reconcile(chromeCollector, enabled: preferences.enableChrome)
        if !preferences.enableITerm2 {
            signalBus.publish(.iTermSessionsUpdated(paths: []))
        }
        if !preferences.enableChrome {
            signalBus.publish(.chromeTabsUpdated([]))
        }
    }

    /// 联动暂停或恢复事件总线及全部底层采集器的后台轮询与监听处理。
    public func setPaused(_ paused: Bool) async {
        let prefs = lock.withLock { () -> UserPreferences in
            isPaused = paused
            return activePreferences
        }
        signalBus.setPaused(paused)
        projectGitCollector.setPaused(paused)
        devPortCollector.setPaused(paused)
        inboxCollector.setPaused(paused)
        activeAppCollector.setPaused(paused)
        iTerm2Collector.setPaused(paused)
        chromeCollector.setPaused(paused)
        publishAllCollectorHealths(preferences: prefs, paused: paused)
        if !paused {
            _ = await refreshAllNow(topics: nil)
        }
    }

    /// 向端口雷达与 Chrome 采集器同步最新项目列表以实时维护端口与标签归属。
    public func updateKnownProjects(_ projects: [ProjectSignalItem]) {
        devPortCollector.updateKnownProjects(projects)
        chromeCollector.updateKnownProjects(projects)
    }

    /// 同步计算指定主题子集下当前将触发刷新的已启用本地信号主题列表，暂停态直接返回空列表。
    public func scheduledTopics(for requestedTopics: [SignalTopic]?) -> [SignalTopic] {
        let state = lock.withLock { (prefs: activePreferences, paused: isPaused) }
        guard !state.paused else {
            return []
        }
        let prefs = state.prefs
        let targets = requestedTopics ?? SignalTopic.allCases
        var topics: [SignalTopic] = []
        if targets.contains(.projectsRecent), prefs.enableProjectGit {
            topics.append(.projectsRecent)
        }
        if targets.contains(.portsListening), prefs.enableDevPorts {
            topics.append(.portsListening)
        }
        if targets.contains(.inboxRecent), prefs.enableInbox {
            topics.append(.inboxRecent)
        }
        if targets.contains(.chromeRecent), prefs.enableChrome {
            topics.append(.chromeRecent)
        }
        if targets.contains(.contextBrief), hasContextSource(prefs) {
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
        let refreshProjects = shouldRefresh(enabled: state.prefs.enableProjectGit, topic: .projectsRecent, targetTopics: targetTopics)
        let refreshPorts = shouldRefresh(enabled: state.prefs.enableDevPorts, topic: .portsListening, targetTopics: targetTopics)
        let refreshInbox = shouldRefresh(enabled: state.prefs.enableInbox, topic: .inboxRecent, targetTopics: targetTopics)
        let refreshChrome = shouldRefresh(enabled: state.prefs.enableChrome, topic: .chromeRecent, targetTopics: targetTopics)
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
            if refreshChrome {
                group.addTask { await self.chromeCollector.refreshNow() }
            }
            if refreshITerm {
                group.addTask { await self.iTerm2Collector.refreshNow() }
            }
        }
        return scheduledTopics(for: topics)
    }

    /// 判断指定采集器在当前偏好开关与目标刷新主题下是否需要立即执行刷新。
    private func shouldRefresh(
        enabled: Bool,
        topic: SignalTopic,
        targetTopics: [SignalTopic]
    ) -> Bool {
        enabled && (targetTopics.contains(topic) || targetTopics.contains(.contextBrief))
    }

    /// 停止全部运行中的采集器并关闭事件总线订阅流以安全退出应用。
    public func stopAll() async {
        await projectGitCollector.stop()
        await devPortCollector.stop()
        await inboxCollector.stop()
        await activeAppCollector.stop()
        await iTerm2Collector.stop()
        await chromeCollector.stop()
        lock.withLock { runningIds.removeAll() }
        signalBus.finishAll()
    }

    /// 根据期望开关状态启动尚未运行的采集器或停止已被禁用的采集器并同步诊断状态。
    private func reconcile(_ collector: any SignalCollector, enabled: Bool) async {
        let state = lock.withLock { (running: runningIds.contains(collector.collectorId), paused: isPaused) }
        if enabled, !state.running {
            lock.withLock { _ = runningIds.insert(collector.collectorId) }
            reportHealth(collectorId: collector.collectorId, enabled: true, paused: state.paused)
            let collectorId = collector.collectorId
            await collector.start { [weak self] signal in
                self?.handleEmittedSignal(signal, from: collectorId)
            }
        } else if !enabled, state.running {
            lock.withLock { _ = runningIds.remove(collector.collectorId) }
            await collector.stop()
            reportHealth(collectorId: collector.collectorId, enabled: false, paused: state.paused)
        } else {
            reportHealth(collectorId: collector.collectorId, enabled: enabled, paused: state.paused)
        }
    }

    /// 记录单次采集事件刷新时间与条目数并将其广播至事件总线。
    private func handleEmittedSignal(_ signal: CollectorSignal, from collectorId: String) {
        let count = Self.itemCount(for: signal)
        let nowMs = clock.nowTimestampMs()
        let paused = lock.withLock { () -> Bool in
            lastCountsById[collectorId] = count
            lastRefreshById[collectorId] = nowMs
            return isPaused
        }
        reportHealth(collectorId: collectorId, enabled: true, paused: paused)
        signalBus.publish(signal)
    }

    /// 批量同步六个采集器的启用或暂停状态至可选诊断记录器。
    private func publishAllCollectorHealths(preferences: UserPreferences, paused: Bool) {
        let entries: [(String, Bool)] = [
            (projectGitCollector.collectorId, preferences.enableProjectGit),
            (devPortCollector.collectorId, preferences.enableDevPorts),
            (inboxCollector.collectorId, preferences.enableInbox),
            (activeAppCollector.collectorId, preferences.enableActiveApp),
            (iTerm2Collector.collectorId, preferences.enableITerm2),
            (chromeCollector.collectorId, preferences.enableChrome),
        ]
        for (id, enabled) in entries {
            reportHealth(collectorId: id, enabled: enabled, paused: paused)
        }
    }

    /// 按采集器当前开关与暂停态向诊断记录器写入健康快照。
    private func reportHealth(collectorId: String, enabled: Bool, paused: Bool) {
        guard let diagnosticsRecorder else {
            return
        }
        let metrics = lock.withLock { (lastRefreshById[collectorId], lastCountsById[collectorId] ?? 0) }
        let status: CollectorHealthStatus = !enabled ? .disabled : (paused ? .paused : .running)
        diagnosticsRecorder.updateCollectorHealth(
            CollectorHealthSnapshot(
                collectorId: collectorId,
                enabled: enabled,
                status: status,
                lastRefreshMs: metrics.0,
                itemCount: metrics.1,
                lastError: nil
            )
        )
    }

    /// 判断当前偏好是否启用了任意可驱动上下文简报刷新的本地信号源。
    private func hasContextSource(_ prefs: UserPreferences) -> Bool {
        prefs.enableProjectGit || prefs.enableDevPorts || prefs.enableInbox || prefs.enableChrome
    }

    /// 提取单条采集器发布信号对应的条目数量用于健康诊断统计。
    private static func itemCount(for signal: CollectorSignal) -> Int {
        switch signal {
        case let .projectsUpdated(items):
            items.count
        case let .portsUpdated(items):
            items.count
        case let .inboxUpdated(items):
            items.count
        case let .chromeTabsUpdated(items):
            items.count
        case let .iTermSessionsUpdated(paths):
            paths.count
        case .activeAppChanged:
            1
        case .pluginSignalUpdated:
            1
        case let .pluginStateChanged(payload):
            payload.plugins.count
        }
    }
}

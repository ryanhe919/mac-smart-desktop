// 作为应用组合根组装 SQLite 状态服务、实时采集协调器、双态窗口、Bridge 与设置面板。
import AppKit
import OSLog
import SmartDesktopActions
import SmartDesktopCollectors
import SmartDesktopCore

/// 协调 SmartDesktop macOS 应用启动装配、双向实时信号流连接与退出清理。
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    public private(set) var stateService: DesktopStateService?
    public private(set) var collectorCoordinator: CollectorCoordinator?
    public private(set) var actionExecutor: SafeActionExecutor?
    public private(set) var appearanceMonitor: AppearanceMonitor?
    public private(set) var bridgeRouter: BridgeRouter?
    public private(set) var webViewHost: WKWebViewHost?
    public private(set) var windowController: DesktopWindowController?
    public private(set) var hotKeyController: GlobalHotKeyController?
    public private(set) var statusBarController: StatusBarController?
    public private(set) var settingsWindowController: SettingsWindowController?

    private var signalConsumerTask: Task<Void, Never>?
    private let logger = AppLogger.logger(for: .core)

    /// 初始化应用生命周期代理。
    override public init() {
        super.init()
    }

    /// 完成无 Dock 常驻策略设置并启动全部 M1 持久化、采集器与原生桌面模块。
    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        assembleModules()
        bindInteractions()
        startRuntimeServices()
        logger.info("SmartDesktop M1 native runtime launched")
    }

    /// 在应用退出前安全停止采集流、注销全局热键、监听器与 WebView 脚本通道。
    public func applicationWillTerminate(_ notification: Notification) {
        signalConsumerTask?.cancel()
        signalConsumerTask = nil
        let coordinator = collectorCoordinator
        Task {
            await coordinator?.stopAll()
        }
        hotKeyController?.unregister()
        windowController?.stopMonitoring()
        appearanceMonitor?.stopMonitoring()
        webViewHost?.teardown()
        logger.info("SmartDesktop M1 native runtime terminated cleanly")
    }

    /// 按单向依赖顺序实例化 SQLite 状态服务、采集协调器、安全执行器与外壳控制器。
    private func assembleModules() {
        let monitor = AppearanceMonitor()
        let initialTheme = monitor.currentTheme
        guard let service = buildStateService(initialTheme: initialTheme) else {
            logger.fault("Failed initializing SQLite state service")
            return
        }
        let preferences = service.currentPreferences()
        let guardChecker = makeActionGuard(for: preferences)
        let executor = SafeActionExecutor(
            actionGuard: guardChecker,
            defaultPreferredEditorId: preferences.preferredEditorId
        )
        let router = BridgeRouter(store: service, actionGuard: guardChecker, actionExecutor: executor)
        let host = WKWebViewHost(router: router)
        router.messageSink = host
        let controller = DesktopWindowController(contentView: host.webView)
        controller.updateThemeState(initialTheme)
        stateService = service
        actionExecutor = executor
        appearanceMonitor = monitor
        bridgeRouter = router
        webViewHost = host
        windowController = controller
        assembleControllers(service: service, preferences: preferences, initialTheme: initialTheme)
    }

    /// 组装采集协调器、全局热键、菜单栏与原生设置窗口控制器。
    private func assembleControllers(
        service: DesktopStateService,
        preferences: UserPreferences,
        initialTheme: ThemeState
    ) {
        let coordinator = CollectorCoordinator(initialPreferences: preferences)
        coordinator.updateKnownProjects(service.currentSnapshot().signals.projectsRecent.items)
        let statusBar = StatusBarController()
        statusBar.updateHotKeyDisplay(preferences.hudHotKeyPreset.displayName)
        collectorCoordinator = coordinator
        hotKeyController = GlobalHotKeyController()
        statusBarController = statusBar
        settingsWindowController = SettingsWindowController(
            theme: initialTheme,
            windowMode: .desktop,
            preferences: preferences
        )
    }

    /// 打开默认磁盘状态库并创建权威桌面状态服务，磁盘不可写时安全回退至内存库。
    private func buildStateService(initialTheme: ThemeState) -> DesktopStateService? {
        let dbURL = SQLiteDatabase.defaultDatabaseURL()
        do {
            let database = try SQLiteDatabase(url: dbURL)
            return try DesktopStateService(database: database, initialTheme: initialTheme, initialWindowMode: .desktop)
        } catch {
            let reason = error.localizedDescription
            logger.error("Disk SQLite init failed, falling back to memory DB: \(reason, privacy: .public)")
            guard let memoryDB = try? SQLiteDatabase.inMemory() else {
                return nil
            }
            return try? DesktopStateService(database: memoryDB, initialTheme: initialTheme, initialWindowMode: .desktop)
        }
    }

    /// 连接窗口双态、热键、外观主题、菜单栏、设置面板、采集器与 Bridge 双向数据流。
    private func bindInteractions() {
        bridgeRouter?.onUpdateHitRegions = { [weak self] regions, isDragging in
            self?.windowController?.updateHitRegions(regions, isDragging: isDragging)
        }
        bridgeRouter?.onDismissHUD = { [weak self] in
            self?.windowController?.exitHUDMode()
        }
        bridgeRouter?.onRefreshSignals = { [weak self] topics in
            self?.handleSignalRefreshRequest(topics: topics) ?? []
        }
        bridgeRouter?.onActionExecuted = { [weak self] widgetId, action in
            self?.stateService?.recordActivity(
                source: CoreConstants.activitySourceWidgetClick,
                entityKey: widgetId,
                summary: action.actionType.rawValue
            )
        }
        windowController?.onWindowModeChanged = { [weak self] mode in
            self?.handleWindowModeChanged(mode)
        }
        appearanceMonitor?.onThemeChanged = { [weak self] theme in
            self?.handleThemeChanged(theme)
        }
        hotKeyController?.onHotKeyTriggered = { [weak self] in
            self?.windowController?.toggleHUD()
        }
        settingsWindowController?.onPreferencesChanged = { [weak self] updated in
            self?.handlePreferencesChanged(updated)
        }
        bindStatusBarActions()
    }

    /// 绑定系统菜单栏各操作项到窗口控制、采集暂停、设置面板与退出动作。
    private func bindStatusBarActions() {
        statusBarController?.onToggleHUD = { [weak self] in
            self?.windowController?.toggleHUD()
        }
        statusBarController?.onToggleVisibility = { [weak self] in
            guard let controller = self?.windowController else {
                return
            }
            let visible = controller.toggleVisibility()
            self?.statusBarController?.updateCanvasVisibility(visible)
        }
        statusBarController?.onToggleSensingPaused = { [weak self] paused in
            self?.settingsWindowController?.updateSensingPaused(paused)
            Task { [weak self] in
                await self?.collectorCoordinator?.setPaused(paused)
            }
        }
        statusBarController?.onOpenSettings = { [weak self] in
            self?.settingsWindowController?.showWindow()
        }
        statusBarController?.onQuit = {
            NSApplication.shared.terminate(nil)
        }
    }

    /// 启动系统监听、按持久化偏好注册全局热键、拉起实时采集流并加载画布。
    private func startRuntimeServices() {
        let preferences = stateService?.currentPreferences() ?? .defaultPreferences()
        appearanceMonitor?.startMonitoring()
        windowController?.startMonitoring()
        hotKeyController?.registerHotKey(preset: preferences.hudHotKeyPreset)
        windowController?.showInitialDesktop()
        webViewHost?.loadCanvas()
        startSignalConsumer()
        Task { [weak self] in
            await self?.collectorCoordinator?.applyPreferences(preferences)
        }
    }

    /// 订阅 SignalBus 异步信号流并将实时采集更新增量推送至状态服务与画布。
    private func startSignalConsumer() {
        guard let coordinator = collectorCoordinator else {
            return
        }
        let stream = coordinator.signalBus.subscribe()
        signalConsumerTask?.cancel()
        signalConsumerTask = Task { @MainActor [weak self] in
            for await signal in stream {
                guard !Task.isCancelled, let self else {
                    break
                }
                self.handleCollectorSignal(signal)
            }
        }
    }

    /// 将单条后台采集信号落入状态服务并推送受影响主题的增量更新事件。
    private func handleCollectorSignal(_ signal: CollectorSignal) {
        guard let service = stateService, let router = bridgeRouter else {
            return
        }
        switch signal {
        case let .projectsUpdated(items):
            let updated = service.updateProjectsSignal(items)
            collectorCoordinator?.updateKnownProjects(updated.projects.items)
            router.pushSignalUpdated(.projectsRecent(updated.projects))
            router.pushSignalUpdated(.contextBrief(updated.brief))
        case let .portsUpdated(items):
            let updated = service.updatePortsSignal(items)
            router.pushSignalUpdated(.portsListening(updated.ports))
            router.pushSignalUpdated(.projectsRecent(updated.projects))
            router.pushSignalUpdated(.contextBrief(updated.brief))
        case let .inboxUpdated(items):
            let updated = service.updateInboxSignal(items)
            router.pushSignalUpdated(.inboxRecent(updated.inbox))
            router.pushSignalUpdated(.contextBrief(updated.brief))
        case let .iTermSessionsUpdated(paths):
            if let updatedProjects = service.updateITermSessions(paths) {
                router.pushSignalUpdated(.projectsRecent(updatedProjects))
            }
        case let .activeAppChanged(bundleId, appName):
            service.recordActivity(source: CoreConstants.activitySourceApp, entityKey: bundleId, summary: appName)
            _ = service.pruneExpiredActivities()
        }
    }

    /// 响应画布主动刷新请求并异步驱动对应已启用采集器立即重新采集。
    private func handleSignalRefreshRequest(topics: [SignalTopic]?) -> [SignalTopic] {
        guard let coordinator = collectorCoordinator else {
            return []
        }
        let scheduled = coordinator.scheduledTopics(for: topics)
        Task {
            _ = await coordinator.refreshAllNow(topics: topics)
        }
        return scheduled
    }

    /// 持久化用户偏好变更并即时热重载动作守卫、默认编辑器、热键与采集器配置。
    private func handlePreferencesChanged(_ updated: UserPreferences) {
        guard let service = stateService else {
            return
        }
        do {
            let persisted = try service.updatePreferences(updated)
            actionExecutor?.defaultPreferredEditorId = persisted.preferredEditorId
            bridgeRouter?.updateActionGuard(makeActionGuard(for: persisted))
            hotKeyController?.registerHotKey(preset: persisted.hudHotKeyPreset)
            statusBarController?.updateHotKeyDisplay(persisted.hudHotKeyPreset.displayName)
            settingsWindowController?.updatePreferences(persisted)
            Task { [weak self] in
                await self?.collectorCoordinator?.applyPreferences(persisted)
            }
        } catch {
            logger.error("Failed persisting updated preferences: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 将窗口双态切换同步至状态服务、菜单栏、设置窗与 Web 画布。
    private func handleWindowModeChanged(_ mode: WindowMode) {
        stateService?.updateWindowMode(mode)
        statusBarController?.updateWindowMode(mode)
        settingsWindowController?.updateWindowMode(mode)
        bridgeRouter?.pushWindowModeChanged(mode)
    }

    /// 将系统主题与壁纸变化同步至状态服务、窗口玻璃背板、设置窗与 Web 画布。
    private func handleThemeChanged(_ theme: ThemeState) {
        stateService?.updateTheme(theme)
        windowController?.updateThemeState(theme)
        settingsWindowController?.updateTheme(theme)
        bridgeRouter?.pushThemeUpdated(theme)
    }

    /// 基于当前授权工作区目录与收件箱目录列表构建动作路径边界守卫。
    private func makeActionGuard(for preferences: UserPreferences) -> ActionPathGuard {
        var roots = preferences.workspaceRoots.map { URL(fileURLWithPath: $0, isDirectory: true) }
        roots.append(InboxCollector.defaultDownloadsDirectory())
        roots.append(InboxCollector.defaultScreenshotDirectory())
        return ActionPathGuard(authorizedRoots: roots)
    }
}

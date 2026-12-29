// 作为应用组合根组装 SQLite 状态服务、实时采集协调器、AI 网关、双态窗口、Bridge 与设置面板。
import AppKit
import OSLog
import SmartDesktopActions
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM

/// 协调 SmartDesktop macOS 应用启动装配、双向实时信号流连接、AI 生成管线与退出清理。
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    public internal(set) var stateService: DesktopStateService?
    public internal(set) var collectorCoordinator: CollectorCoordinator?
    public internal(set) var actionExecutor: SafeActionExecutor?
    public internal(set) var credentialStore: KeychainCredentialStore?
    public internal(set) var llmGateway: LLMGateway?
    public internal(set) var visualVerifier: OffscreenVisualVerifier?
    public internal(set) var widgetGenerationService: WidgetGenerationService?
    public internal(set) var contextBriefService: ContextBriefService?
    public internal(set) var autoPlanner: AutoPlanner?
    public internal(set) var diagnosticsRecorder: DiagnosticsRecorder?
    public internal(set) var appearanceMonitor: AppearanceMonitor?
    public internal(set) var bridgeRouter: BridgeRouter?
    public internal(set) var webViewHost: WKWebViewHost?
    public internal(set) var windowController: DesktopWindowController?
    public internal(set) var hotKeyController: GlobalHotKeyController?
    public internal(set) var statusBarController: StatusBarController?
    public internal(set) var settingsWindowController: SettingsWindowController?
    public internal(set) var onboardingWindowController: OnboardingWindowController?

    private var signalConsumerTask: Task<Void, Never>?
    var workspaceSleepObservers: [any NSObjectProtocol] = []
    var sleepStartedAtMs: Int64?
    var startupPlanTask: Task<Void, Never>?
    var topProjectStabilityTask: Task<Void, Never>?
    var contextBriefTask: Task<Void, Never>?
    let logger = AppLogger.logger(for: .core)

    /// 初始化应用生命周期代理。
    override public init() {
        super.init()
    }

    /// 完成无 Dock 常驻策略设置并启动全部原生持久化、采集器、规划器与桌面模块。
    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        assembleModules()
        bindInteractions()
        startRuntimeServices()
        logger.info("SmartDesktop native runtime launched")
    }

    /// 在应用退出前安全停止采集流、自动规划任务、系统监听、热键与 WebView 脚本通道。
    public func applicationWillTerminate(_ notification: Notification) {
        signalConsumerTask?.cancel()
        signalConsumerTask = nil
        teardownM3Runtime()
        let coordinator = collectorCoordinator
        Task {
            await coordinator?.stopAll()
        }
        hotKeyController?.unregister()
        windowController?.stopMonitoring()
        appearanceMonitor?.stopMonitoring()
        settingsWindowController?.teardown()
        visualVerifier?.teardown()
        webViewHost?.teardown()
        logger.info("SmartDesktop native runtime terminated cleanly")
    }

    /// 将状态服务、诊断记录器、规划器、双态窗口、AI 网关与设置向导一次性装配完成。
    private func assembleModules() {
        let monitor = AppearanceMonitor()
        let initialTheme = monitor.currentTheme
        guard let service = buildStateService(initialTheme: initialTheme) else {
            logger.fault("Failed initializing SQLite state service")
            return
        }
        let diagnostics = DiagnosticsRecorder()
        let preferences = service.currentPreferences()
        let guardChecker = makeActionGuard(for: preferences)
        let executor = SafeActionExecutor(
            actionGuard: guardChecker,
            defaultPreferredEditorId: preferences.preferredEditorId
        )
        let aiRuntime = buildAIRuntime(
            service: service,
            preferences: preferences.ai,
            diagnosticsRecorder: diagnostics
        )
        let router = BridgeRouter(
            store: service,
            actionGuard: guardChecker,
            actionExecutor: executor,
            promptHandler: aiRuntime.generationService,
            diagnosticsRecorder: diagnostics
        )
        let host = WKWebViewHost(router: router)
        router.messageSink = host
        let controller = DesktopWindowController(contentView: host.webView)
        controller.updateThemeState(initialTheme)
        diagnosticsRecorder = diagnostics
        autoPlanner = AutoPlanner(diagnosticsRecorder: diagnostics)
        storeCoreModules(service: service, executor: executor, aiRuntime: aiRuntime)
        storeShellModules(monitor: monitor, router: router, host: host, controller: controller)
        assembleControllers(
            service: service,
            preferences: preferences,
            initialTheme: initialTheme,
            hasGeminiAPIKey: aiRuntime.credentialStore.hasGeminiAPIKey(),
            diagnosticsRecorder: diagnostics
        )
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
        bindAISettingsCallbacks()
        bindM3Callbacks()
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
        startM3Runtime(preferences: preferences)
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
            observeTopProjectChange(topProjectId: updated.projects.items.first?.id)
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
        case let .chromeTabsUpdated(items):
            let updated = service.updateChromeSignal(items)
            collectorCoordinator?.updateKnownProjects(updated.projects.items)
            router.pushSignalUpdated(.chromeRecent(updated.chrome))
            router.pushSignalUpdated(.projectsRecent(updated.projects))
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
    func handlePreferencesChanged(_ updated: UserPreferences) {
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
            hotReloadLLMGateway(with: persisted.ai)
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
}

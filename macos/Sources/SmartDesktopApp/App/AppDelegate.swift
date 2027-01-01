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
    public internal(set) var wallpaperManager: (any WallpaperManaging)?
    public internal(set) var widgetAssetStore: WidgetAssetStore?
    public internal(set) var rustToolchainDetector: RustToolchainDetector?
    public internal(set) var managedToolchainInstaller: ManagedToolchainInstaller?
    public internal(set) var rustPluginCompiler: RustPluginCompiler?
    public internal(set) var rustPluginHost: RustPluginHost?
    public internal(set) var rustPluginGenerationService: RustPluginGenerationService?
    public internal(set) var widgetGenerationService: WidgetGenerationService?
    public internal(set) var desktopAgentService: DesktopAgentService?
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
    public internal(set) var updateService: AppUpdateService?

    private var signalConsumerTask: Task<Void, Never>?
    var workspaceSleepObservers: [any NSObjectProtocol] = []
    var sleepStartedAtMs: Int64?
    var startupPlanTask: Task<Void, Never>?
    var topProjectStabilityTask: Task<Void, Never>?
    var pendingStabilityProjectId: String?
    var contextBriefTask: Task<Void, Never>?
    var debouncedBriefTask: Task<Void, Never>?
    var periodicBriefTask: Task<Void, Never>?
    var hasReceivedInitialSignal: Bool = false
    var lastAIBriefRefreshAtMs: Int64 = 0
    var isSensingPaused: Bool = false
    var isCanvasVisible: Bool = true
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
        let version = Bundle.main.object(forInfoDictionaryKey: SettingsText.bundleShortVersionKey) as? String
            ?? SettingsText.defaultAppVersion
        let pid = ProcessInfo.processInfo.processIdentifier
        AppLogger.info(category: .core, "SmartDesktop native runtime launched", detail: "v\(version) pid=\(pid)")
    }

    /// 在应用退出前安全停止采集流、自动规划任务、系统监听、热键与 WebView 脚本通道。
    public func applicationWillTerminate(_ notification: Notification) {
        signalConsumerTask?.cancel()
        signalConsumerTask = nil
        teardownUpdateRuntime()
        teardownM3Runtime()
        teardownPluginRuntime()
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
        AppLogger.info(category: .core, "SmartDesktop native runtime terminated cleanly")
        AppLogStore.shared.flush()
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
            defaultPreferredEditorId: preferences.preferredEditorId,
            reuseITerm2Tabs: preferences.enableITerm2,
            reuseChromeTabs: preferences.enableChrome
        )
        let pluginRuntime = buildRustPluginRuntime(database: service.database)
        let aiRuntime = buildAIRuntime(
            service: service,
            preferences: preferences.ai,
            diagnosticsRecorder: diagnostics,
            pluginCompiler: pluginRuntime.compiler,
            pluginHost: pluginRuntime.host
        )
        assembleShellAndStoreModules(
            service: service,
            monitor: monitor,
            initialTheme: initialTheme,
            guardChecker: guardChecker,
            executor: executor,
            aiRuntime: aiRuntime,
            pluginRuntime: pluginRuntime,
            diagnostics: diagnostics,
            preferences: preferences
        )
        assembleUpdateService()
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
            let entityKey = self?.stateService?.projectIdMatching(action: action) ?? widgetId
            self?.stateService?.recordActivity(
                source: CoreConstants.activitySourceWidgetClick,
                entityKey: entityKey,
                summary: action.actionType.rawValue
            )
        }
        bindWindowAndHotKeyCallbacks()
        bindAISettingsCallbacks()
        bindPluginSettingsCallbacks()
        bindM3Callbacks()
        bindStatusBarActions()
        bindUpdateCallbacks()
    }

    /// 绑定桌面窗口状态、屏幕拓扑、外观监听、双全局热键与设置页偏好回调。
    private func bindWindowAndHotKeyCallbacks() {
        windowController?.onWindowModeChanged = { [weak self] mode in
            self?.handleWindowModeChanged(mode)
        }
        windowController?.onCanvasVisibilityChanged = { [weak self] visible in
            self?.isCanvasVisible = visible
            self?.statusBarController?.updateCanvasVisibility(visible)
        }
        windowController?.onScreensChanged = { [weak self] screens in
            self?.settingsWindowController?.updateAvailableDisplays(screens)
        }
        appearanceMonitor?.onThemeChanged = { [weak self] theme in
            self?.handleThemeChanged(theme)
        }
        hotKeyController?.onHotKeyTriggered = { [weak self] in
            self?.windowController?.toggleHUD()
        }
        hotKeyController?.onStealthHotKeyTriggered = { [weak self] in
            self?.windowController?.toggleVisibility()
        }
        settingsWindowController?.onPreferencesChanged = { [weak self] updated in
            self?.handlePreferencesChanged(updated)
        }
        settingsWindowController?.onFetchAvailableDisplays = { [weak self] in
            self?.windowController?.availableDisplayItems() ?? []
        }
    }

    /// 绑定系统菜单栏各操作项到窗口控制、画布指令、采集暂停、设置面板与退出动作。
    private func bindStatusBarActions() {
        statusBarController?.onToggleHUD = { [weak self] in
            self?.windowController?.toggleHUD()
        }
        statusBarController?.onToggleVisibility = { [weak self] in
            self?.windowController?.toggleVisibility()
        }
        statusBarController?.onOpenDrawer = { [weak self] in
            self?.handleOpenDrawerCommand()
        }
        statusBarController?.onEnterEditMode = { [weak self] in
            self?.handleEnterEditModeCommand()
        }
        statusBarController?.onToggleSensingPaused = { [weak self] paused in
            self?.isSensingPaused = paused
            self?.settingsWindowController?.updateSensingPaused(paused)
            Task { [weak self] in
                await self?.collectorCoordinator?.setPaused(paused)
                await self?.rustPluginHost?.setPaused(paused)
            }
        }
        statusBarController?.onOpenSettings = { [weak self] in
            self?.settingsWindowController?.showWindow()
        }
        statusBarController?.onQuit = {
            NSApplication.shared.terminate(nil)
        }
    }

    /// 直接呼出 HUD 浮层后向前端推送打开历史收纳抽屉指令，避免隐身态先在桌面屏闪烁。
    private func handleOpenDrawerCommand() {
        guard let controller = windowController else {
            return
        }
        controller.enterHUDMode()
        bridgeRouter?.pushCanvasCommand(.openDrawer)
    }

    /// 准备可见且具备键盘焦点的桌面画布窗口后向前端推送进入桌面布局编辑模式指令。
    private func handleEnterEditModeCommand() {
        guard let controller = windowController else {
            return
        }
        controller.prepareForDesktopEditMode()
        bridgeRouter?.pushCanvasCommand(.enterEditMode)
    }

    /// 启动系统监听、按持久化偏好注册双全局热键、拉起实时采集流并加载画布。
    private func startRuntimeServices() {
        let preferences = stateService?.currentPreferences() ?? .defaultPreferences()
        appearanceMonitor?.startMonitoring()
        windowController?.startMonitoring()
        hotKeyController?.registerHotKey(preset: preferences.hudHotKeyPreset)
        hotKeyController?.registerStealthHotKey(preset: preferences.stealthHotKeyPreset)
        windowController?.showInitialDesktop()
        webViewHost?.loadCanvas()
        startSignalConsumer()
        startPluginRuntime()
        startM3Runtime(preferences: preferences)
        startUpdateRuntime()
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
                handleCollectorSignal(signal)
            }
        }
    }

    /// 将单条后台采集信号落入状态服务并按需推送受影响主题及调度上下文简报刷新。
    private func handleCollectorSignal(_ signal: CollectorSignal) {
        guard let service = stateService, let router = bridgeRouter else {
            return
        }
        switch signal {
        case let .projectsUpdated(items):
            handleProjectsUpdated(items, service: service, router: router)
        case let .portsUpdated(items):
            handlePortsUpdated(items, service: service, router: router)
        case let .inboxUpdated(items):
            handleInboxUpdated(items, service: service, router: router)
        case let .iTermSessionsUpdated(paths):
            if let updatedProjects = service.updateITermSessions(paths) {
                router.pushSignalUpdated(.projectsRecent(updatedProjects))
                observeTopProjectChange(topProjectId: updatedProjects.items.first?.id)
            }
        case let .chromeTabsUpdated(items):
            let updated = service.updateChromeSignal(items)
            collectorCoordinator?.updateKnownProjects(updated.projects.items)
            router.pushSignalUpdated(.chromeRecent(updated.chrome))
            router.pushSignalUpdated(.projectsRecent(updated.projects))
            observeTopProjectChange(topProjectId: updated.projects.items.first?.id)
        case let .activeAppChanged(bundleId, appName):
            service.updateWorkContext(bundleId: bundleId, appName: appName)
            service.recordActivity(source: CoreConstants.activitySourceApp, entityKey: bundleId, summary: appName)
            _ = service.pruneExpiredActivitiesIfNeeded()
        case let .pluginSignalUpdated(signal):
            let updated = service.updatePluginSignal(signal)
            router.pushPluginSignalUpdated(updated)
        case let .pluginStateChanged(payload):
            syncPluginStateToStoreAndCanvas(
                plugins: payload.plugins,
                toolchain: payload.rustToolchain
            )
        }
    }

    /// 处理项目信号更新、同步已知项目表、仅在简报变化时推送并调度自动规划与 AI 简报。
    private func handleProjectsUpdated(
        _ items: [ProjectSignalItem],
        service: DesktopStateService,
        router: BridgeRouter
    ) {
        let beforeSnapshot = service.currentSnapshot()
        let beforeTop = beforeSnapshot.signals.projectsRecent.items.first?.id
        let updated = service.updateProjectsSignal(items)
        collectorCoordinator?.updateKnownProjects(updated.projects.items)
        router.pushSignalUpdated(.projectsRecent(updated.projects))
        if updated.brief != beforeSnapshot.signals.contextBrief {
            router.pushSignalUpdated(.contextBrief(updated.brief))
        }
        let afterTop = updated.projects.items.first?.id
        observeTopProjectChange(topProjectId: afterTop)
        noteInitialOrSignificantSignal(hasMajorShift: afterTop != nil && afterTop != beforeTop)
    }

    /// 处理监听端口信号更新、同步回填已知项目表以便 Chrome 关联新端口并按需推送简报。
    private func handlePortsUpdated(
        _ items: [DevPortSignalItem],
        service: DesktopStateService,
        router: BridgeRouter
    ) {
        let beforeSnapshot = service.currentSnapshot()
        let beforePorts = Set(beforeSnapshot.signals.portsListening.items.map(\.port))
        let updated = service.updatePortsSignal(items)
        collectorCoordinator?.updateKnownProjects(updated.projects.items)
        router.pushSignalUpdated(.portsListening(updated.ports))
        router.pushSignalUpdated(.projectsRecent(updated.projects))
        if updated.brief != beforeSnapshot.signals.contextBrief {
            router.pushSignalUpdated(.contextBrief(updated.brief))
        }
        observeTopProjectChange(topProjectId: updated.projects.items.first?.id)
        let afterPorts = Set(updated.ports.items.map(\.port))
        noteInitialOrSignificantSignal(hasMajorShift: !afterPorts.subtracting(beforePorts).isEmpty)
    }

    /// 处理收件箱信号更新并在简报或当日新增文件变化时推送与调度 AI 简报刷新。
    private func handleInboxUpdated(
        _ items: [InboxSignalItem],
        service: DesktopStateService,
        router: BridgeRouter
    ) {
        let nowMs = SystemClock().nowTimestampMs()
        let beforeSnapshot = service.currentSnapshot()
        let beforeFreshIds = Set(
            beforeSnapshot.signals.inboxRecent.items
                .filter { RuleContextBriefBuilder.isFreshInboxItem($0, nowMs: nowMs) }
                .map(\.id)
        )
        let updated = service.updateInboxSignal(items)
        router.pushSignalUpdated(.inboxRecent(updated.inbox))
        if updated.brief != beforeSnapshot.signals.contextBrief {
            router.pushSignalUpdated(.contextBrief(updated.brief))
        }
        let afterFreshIds = Set(
            updated.inbox.items
                .filter { RuleContextBriefBuilder.isFreshInboxItem($0, nowMs: nowMs) }
                .map(\.id)
        )
        noteInitialOrSignificantSignal(hasMajorShift: !afterFreshIds.subtracting(beforeFreshIds).isEmpty)
    }

    /// 响应画布主动刷新请求并异步驱动对应已启用采集器刷新，含简报主题时强制刷新 AI 简报。
    private func handleSignalRefreshRequest(topics: [SignalTopic]?) -> [SignalTopic] {
        guard let coordinator = collectorCoordinator else {
            return []
        }
        let scheduled = coordinator.scheduledTopics(for: topics)
        let wantsBrief = topics == nil || (topics?.contains(.contextBrief) ?? false)
        Task { @MainActor [weak self] in
            _ = await coordinator.refreshAllNow(topics: topics)
            if wantsBrief {
                self?.scheduleAIContextBriefRefresh(force: true)
            }
        }
        return scheduled
    }

    /// 持久化用户偏好变更并即时热重载动作守卫、标签页复用、双热键、多屏镜像、采集器与 AI 简报。
    func handlePreferencesChanged(_ updated: UserPreferences) {
        guard let service = stateService else {
            return
        }
        let previous = service.currentPreferences()
        do {
            let persisted = try service.updatePreferences(updated)
            actionExecutor?.defaultPreferredEditorId = persisted.preferredEditorId
            actionExecutor?.reuseITerm2Tabs = persisted.enableITerm2
            actionExecutor?.reuseChromeTabs = persisted.enableChrome
            bridgeRouter?.updateActionGuard(makeActionGuard(for: persisted))
            hotKeyController?.registerHotKey(preset: persisted.hudHotKeyPreset)
            hotKeyController?.registerStealthHotKey(preset: persisted.stealthHotKeyPreset)
            statusBarController?.updateHotKeyDisplay(persisted.hudHotKeyPreset.displayName)
            statusBarController?.updateStealthHotKeyPreset(persisted.stealthHotKeyPreset)
            windowController?.applyDisplayPreferences(
                preferredDisplayId: persisted.preferredDisplayId,
                hudFollowsMouseScreen: persisted.hudFollowsMouseScreen,
                autoHideOnMirroring: persisted.autoHideOnMirroring
            )
            settingsWindowController?.updatePreferences(persisted)
            hotReloadLLMGateway(with: persisted.ai)
            let shouldRefreshBrief = previous.workspaceRoots != persisted.workspaceRoots
                || previous.ai != persisted.ai
            Task { [weak self] in
                await self?.collectorCoordinator?.applyPreferences(persisted)
                if shouldRefreshBrief {
                    await MainActor.run {
                        self?.scheduleAIContextBriefRefresh(force: true)
                    }
                }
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

    /// 将系统主题与壁纸变化同步至状态服务、视觉背景缓存、窗口玻璃背板、设置窗与 Web 画布。
    private func handleThemeChanged(_ theme: ThemeState) {
        visualVerifier?.invalidateBackdropCache()
        stateService?.updateTheme(theme)
        windowController?.updateThemeState(theme)
        settingsWindowController?.updateTheme(theme)
        bridgeRouter?.pushThemeUpdated(theme)
    }
}

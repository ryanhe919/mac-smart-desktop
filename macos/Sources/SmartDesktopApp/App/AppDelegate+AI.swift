// 扩展 AppDelegate 组装 Keychain、LLMGateway、WidgetGenerationService 并绑定 AI 设置页回调。
import Foundation
import OSLog
import SmartDesktopActions
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM

/// 封装启动期初始化完成的 AI 凭据库、大模型网关、可视化审校与布局生成服务集合。
struct AIRuntimeComponents {
    let credentialStore: KeychainCredentialStore
    let gateway: LLMGateway
    let visualVerifier: OffscreenVisualVerifier?
    let critiqueService: VisualCritiqueService
    let layoutDesignService: AILayoutDesignService
    let generationService: WidgetGenerationService
    let contextBriefService: ContextBriefService
}

/// 为 AppDelegate 扩展四通道 AI 网关装配、设置面板回调连接与配置热重载能力。
extension AppDelegate {
    /// 构建隔离 Keychain 凭据存储、四通道 LLMGateway、离屏可视化审校与组件生成服务。
    func buildAIRuntime(
        service: DesktopStateService,
        preferences: AIProviderPreferences,
        diagnosticsRecorder: DiagnosticsRecorder?,
        visualVerifierOverride: (any VisualVerifying)? = nil
    ) -> AIRuntimeComponents {
        let keyStore = KeychainCredentialStore()
        let gateway = LLMGateway(
            preferences: preferences,
            credentialStore: keyStore,
            diagnosticsRecorder: diagnosticsRecorder
        )
        let ownedVerifier: OffscreenVisualVerifier? = (visualVerifierOverride == nil
            && !Self.isRunningInHeadlessTestEnvironment())
            ? OffscreenVisualVerifier()
            : nil
        let activeVerifier: (any VisualVerifying)? = visualVerifierOverride ?? ownedVerifier
        let critiqueService = VisualCritiqueService(gateway: gateway, visualVerifier: activeVerifier)
        let layoutDesignService = AILayoutDesignService(
            store: service,
            gateway: gateway,
            critiqueService: critiqueService,
            diagnosticsRecorder: diagnosticsRecorder
        )
        let generationService = WidgetGenerationService(
            store: service,
            gateway: gateway,
            visualVerifier: activeVerifier,
            critiqueService: critiqueService,
            layoutDesignService: layoutDesignService,
            diagnosticsRecorder: diagnosticsRecorder
        )
        let briefService = ContextBriefService(gateway: gateway)
        return AIRuntimeComponents(
            credentialStore: keyStore,
            gateway: gateway,
            visualVerifier: ownedVerifier,
            critiqueService: critiqueService,
            layoutDesignService: layoutDesignService,
            generationService: generationService,
            contextBriefService: briefService
        )
    }

    /// 连接设置窗口中的 Keychain 密钥读写删、通道连通性检测与本地模型拉取回调。
    func bindAISettingsCallbacks() {
        settingsWindowController?.onSaveGeminiAPIKey = { [weak self] apiKey in
            try self?.credentialStore?.saveGeminiAPIKey(apiKey)
            self?.settingsWindowController?.updateHasGeminiAPIKey(
                self?.credentialStore?.hasGeminiAPIKey() ?? false
            )
        }
        settingsWindowController?.onDeleteGeminiAPIKey = { [weak self] in
            try self?.credentialStore?.deleteGeminiAPIKey()
            self?.settingsWindowController?.updateHasGeminiAPIKey(false)
        }
        settingsWindowController?.onTestConnections = { [weak self] in
            guard let gateway = self?.llmGateway else {
                return []
            }
            return await gateway.healthCheckAll()
        }
        settingsWindowController?.onFetchLocalModels = { [weak self] aiPrefs in
            guard let gateway = self?.llmGateway else {
                return []
            }
            return try await gateway.listLocalModels(using: aiPrefs)
        }
    }

    /// 在 AI 偏好变更后异步热更新大模型网关的路由与通道配置。
    func hotReloadLLMGateway(with preferences: AIProviderPreferences) {
        let gateway = llmGateway
        Task {
            await gateway?.updatePreferences(preferences)
        }
    }

    /// 基于当前授权工作区目录与收件箱目录列表构建动作路径边界守卫。
    func makeActionGuard(for preferences: UserPreferences) -> ActionPathGuard {
        var roots = preferences.workspaceRoots.map { URL(fileURLWithPath: $0, isDirectory: true) }
        roots.append(InboxCollector.defaultDownloadsDirectory())
        roots.append(InboxCollector.defaultScreenshotDirectory())
        return ActionPathGuard(authorizedRoots: roots)
    }

    /// 组装采集协调器、全局热键、菜单栏、原生设置窗口与首次启动引导窗口控制器。
    func assembleControllers(
        service: DesktopStateService,
        preferences: UserPreferences,
        initialTheme: ThemeState,
        hasGeminiAPIKey: Bool,
        diagnosticsRecorder: DiagnosticsRecorder?
    ) {
        let coordinator = CollectorCoordinator(
            initialPreferences: preferences,
            diagnosticsRecorder: diagnosticsRecorder
        )
        coordinator.updateKnownProjects(service.currentSnapshot().signals.projectsRecent.items)
        let statusBar = StatusBarController()
        statusBar.updateHotKeyDisplay(preferences.hudHotKeyPreset.displayName)
        collectorCoordinator = coordinator
        hotKeyController = GlobalHotKeyController()
        statusBarController = statusBar
        settingsWindowController = SettingsWindowController(
            theme: initialTheme,
            windowMode: .desktop,
            preferences: preferences,
            hasGeminiAPIKey: hasGeminiAPIKey
        )
        onboardingWindowController = OnboardingWindowController(preferences: preferences)
    }

    /// 打开默认磁盘状态库并创建权威桌面状态服务，磁盘不可写时安全回退至内存库。
    func buildStateService(initialTheme: ThemeState) -> DesktopStateService? {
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

    /// 保存已装配的核心状态、安全执行与 AI 运行时模块引用。
    func storeCoreModules(
        service: DesktopStateService,
        executor: SafeActionExecutor,
        aiRuntime: AIRuntimeComponents
    ) {
        stateService = service
        actionExecutor = executor
        credentialStore = aiRuntime.credentialStore
        llmGateway = aiRuntime.gateway
        visualVerifier = aiRuntime.visualVerifier
        widgetGenerationService = aiRuntime.generationService
        contextBriefService = aiRuntime.contextBriefService
    }

    /// 保存已装配的外观监控、双向 Bridge、WebView 与双态窗口控制器引用。
    func storeShellModules(
        monitor: AppearanceMonitor,
        router: BridgeRouter,
        host: WKWebViewHost,
        controller: DesktopWindowController
    ) {
        appearanceMonitor = monitor
        bridgeRouter = router
        webViewHost = host
        windowController = controller
    }
}

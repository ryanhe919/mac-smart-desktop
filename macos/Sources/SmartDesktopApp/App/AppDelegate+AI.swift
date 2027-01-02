// 扩展 AppDelegate 组装 Keychain、LLMGateway、WidgetGenerationService 并绑定 AI 设置页回调。
import Foundation
import OSLog
import SmartDesktopActions
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM
import WebKit

/// 封装启动期初始化完成的 AI 凭据库、大模型网关、可视化审校、壁纸管理、布局生成与对话助手服务集合。
struct AIRuntimeComponents {
    let credentialStore: KeychainCredentialStore
    let gateway: LLMGateway
    let visualVerifier: OffscreenVisualVerifier?
    let wallpaperManager: (any WallpaperManaging)?
    let assetStore: WidgetAssetStore
    let critiqueService: VisualCritiqueService
    let layoutDesignService: AILayoutDesignService
    let rustPluginGenerationService: RustPluginGenerationService?
    let generationService: WidgetGenerationService
    let agentService: DesktopAgentService
    let contextBriefService: ContextBriefService
}

/// 为 AppDelegate 扩展四通道 AI 网关装配、设置面板回调连接与配置热重载能力。
extension AppDelegate {
    /// 构建隔离 Keychain 凭据存储、四通道 LLMGateway、离屏可视化审校、壁纸管理与组件及对话助手服务。
    func buildAIRuntime(
        service: DesktopStateService,
        preferences: AIProviderPreferences,
        diagnosticsRecorder: DiagnosticsRecorder?,
        visualVerifierOverride: (any VisualVerifying)? = nil,
        wallpaperManagerOverride: (any WallpaperManaging)? = nil,
        assetStoreOverride: WidgetAssetStore? = nil,
        pluginCompiler: (any RustPluginCompiling)? = nil,
        pluginHost: (any RustPluginHosting)? = nil
    ) -> AIRuntimeComponents {
        let keyStore = KeychainCredentialStore()
        let gateway = LLMGateway(
            preferences: preferences,
            credentialStore: keyStore,
            diagnosticsRecorder: diagnosticsRecorder
        )
        let assetStore = assetStoreOverride ?? WidgetAssetStore()
        let (ownedVerifier, activeVerifier) = resolveVisualVerifiers(
            override: visualVerifierOverride,
            assetsRootDirectory: assetStore.storageDirectory
        )
        let activeWallpaperManager = resolveWallpaperManager(override: wallpaperManagerOverride)
        let critiqueService = VisualCritiqueService(gateway: gateway, visualVerifier: activeVerifier)
        let rustPluginRefiner = activeVerifier.map { verifier in
            SingleWidgetVisualRefiner(
                gateway: gateway,
                visualVerifier: verifier,
                critiqueService: critiqueService,
                diagnosticsRecorder: diagnosticsRecorder
            )
        }
        let rustPluginService = buildRustPluginGenerationService(
            service: service,
            gateway: gateway,
            pluginCompiler: pluginCompiler,
            pluginHost: pluginHost,
            visualRefiner: rustPluginRefiner
        )
        let services = buildGenerationAndAgentServices(
            service: service,
            gateway: gateway,
            activeVerifier: activeVerifier,
            critiqueService: critiqueService,
            wallpaperManager: activeWallpaperManager,
            rustPluginGenerationService: rustPluginService,
            assetStore: assetStore,
            diagnosticsRecorder: diagnosticsRecorder
        )
        return AIRuntimeComponents(
            credentialStore: keyStore,
            gateway: gateway,
            visualVerifier: ownedVerifier,
            wallpaperManager: activeWallpaperManager,
            assetStore: assetStore,
            critiqueService: critiqueService,
            layoutDesignService: services.layoutDesign,
            rustPluginGenerationService: rustPluginService,
            generationService: services.generation,
            agentService: services.agent,
            contextBriefService: ContextBriefService(gateway: gateway)
        )
    }

    /// 按可选插件编译、宿主与实景离屏视觉精修器依赖构建自主 Rust 插件生成服务实例。
    private func buildRustPluginGenerationService(
        service: DesktopStateService,
        gateway: LLMGateway,
        pluginCompiler: (any RustPluginCompiling)?,
        pluginHost: (any RustPluginHosting)?,
        visualRefiner: SingleWidgetVisualRefiner?
    ) -> RustPluginGenerationService? {
        guard let pluginCompiler, let pluginHost else {
            return nil
        }
        let autoApprovePluginsEnabled: @Sendable () async -> Bool = { [weak service] in
            await MainActor.run {
                service?.currentPreferences().autoApproveAIPlugins ?? false
            }
        }
        return RustPluginGenerationService(
            store: service,
            gateway: gateway,
            compiler: pluginCompiler,
            host: pluginHost,
            autoApproveEnabled: autoApprovePluginsEnabled,
            visualRefiner: visualRefiner
        )
    }

    /// 组装布局设计、传统单轮组件生成与对话式桌面 Agent 服务集合。
    private func buildGenerationAndAgentServices(
        service: DesktopStateService,
        gateway: LLMGateway,
        activeVerifier: (any VisualVerifying)?,
        critiqueService: VisualCritiqueService,
        wallpaperManager: (any WallpaperManaging)?,
        rustPluginGenerationService: RustPluginGenerationService?,
        assetStore: WidgetAssetStore,
        diagnosticsRecorder: DiagnosticsRecorder?
    ) -> (
        layoutDesign: AILayoutDesignService,
        generation: WidgetGenerationService,
        agent: DesktopAgentService
    ) {
        let autoReplaceEnabled: @Sendable () async -> Bool = { [weak service] in
            await MainActor.run {
                service?.currentPreferences().autoReplaceWallpaperOnBeautify ?? true
            }
        }
        let layoutDesignService = AILayoutDesignService(
            store: service,
            gateway: gateway,
            critiqueService: critiqueService,
            diagnosticsRecorder: diagnosticsRecorder,
            wallpaperManager: wallpaperManager,
            autoReplaceWallpaperEnabled: autoReplaceEnabled
        )
        let generation = WidgetGenerationService(
            store: service,
            gateway: gateway,
            visualVerifier: activeVerifier,
            critiqueService: critiqueService,
            layoutDesignService: layoutDesignService,
            rustPluginGenerationService: rustPluginGenerationService,
            diagnosticsRecorder: diagnosticsRecorder
        )
        let agent = DesktopAgentService(
            store: service,
            gateway: gateway,
            visualVerifier: activeVerifier,
            layoutDesignService: layoutDesignService,
            diagnosticsRecorder: diagnosticsRecorder,
            wallpaperManager: wallpaperManager,
            autoReplaceWallpaperEnabled: autoReplaceEnabled,
            workContextProvider: { [weak service] in
                await MainActor.run {
                    service?.currentWorkContextSummary()
                }
            },
            rustPluginGenerationService: rustPluginGenerationService,
            assetStore: assetStore
        )
        return (layoutDesignService, generation, agent)
    }

    /// 装配 Bridge、WebView、双态窗口及辅助控制器并将全部运行时模块保存至组合根。
    func assembleShellAndStoreModules(
        service: DesktopStateService,
        monitor: AppearanceMonitor,
        initialTheme: ThemeState,
        guardChecker: ActionPathGuard,
        executor: SafeActionExecutor,
        aiRuntime: AIRuntimeComponents,
        pluginRuntime: RustPluginRuntimeComponents,
        diagnostics: DiagnosticsRecorder,
        preferences: UserPreferences
    ) {
        let agentService = aiRuntime.agentService
        let router = BridgeRouter(
            store: service,
            actionGuard: guardChecker,
            actionExecutor: executor,
            promptHandler: aiRuntime.generationService,
            assistantHandler: agentService,
            pluginHost: pluginRuntime.host,
            assetStore: aiRuntime.assetStore,
            llmGateway: aiRuntime.gateway,
            extraReferencedAssetRefsProvider: { [weak agentService] in
                await agentService?.referencedWidgetAssetRefs() ?? []
            },
            diagnosticsRecorder: diagnostics
        )
        let schemeHandler = SmartDesktopSchemeHandler(assetsRootDirectory: aiRuntime.assetStore.storageDirectory)
        let host = WKWebViewHost(router: router, schemeHandler: schemeHandler)
        router.messageSink = host
        let controller = DesktopWindowController(contentView: host.webView)
        controller.updateThemeState(initialTheme)
        controller.applyDisplayPreferences(
            preferredDisplayId: preferences.preferredDisplayId,
            hudFollowsMouseScreen: preferences.hudFollowsMouseScreen,
            autoHideOnMirroring: preferences.autoHideOnMirroring
        )
        diagnosticsRecorder = diagnostics
        autoPlanner = AutoPlanner(diagnosticsRecorder: diagnostics)
        storeCoreModules(service: service, executor: executor, aiRuntime: aiRuntime, pluginRuntime: pluginRuntime)
        storeShellModules(monitor: monitor, router: router, host: host, controller: controller)
        bindVisualVerifierLiveHooks()
        assembleControllers(
            service: service,
            signalBus: pluginRuntime.signalBus,
            preferences: preferences,
            initialTheme: initialTheme,
            hasGeminiAPIKey: aiRuntime.credentialStore.hasGeminiAPIKey(),
            diagnosticsRecorder: diagnostics
        )
    }

    /// 按运行环境与可选测试覆盖决议原生离屏视觉验证器实例并同步注入组件资产目录。
    private func resolveVisualVerifiers(
        override: (any VisualVerifying)?,
        assetsRootDirectory: URL
    ) -> (owned: OffscreenVisualVerifier?, active: (any VisualVerifying)?) {
        let owned: OffscreenVisualVerifier? = (override == nil && !Self.isRunningInHeadlessTestEnvironment())
            ? OffscreenVisualVerifier(
                schemeHandler: SmartDesktopSchemeHandler(assetsRootDirectory: assetsRootDirectory),
                backdropCapturer: SystemDesktopBackdropCapturer()
            )
            : nil
        return (owned, override ?? owned)
    }

    /// 按运行环境与可选测试覆盖决议原生桌面壁纸管理器，无头环境默认不触碰真实系统壁纸。
    private func resolveWallpaperManager(
        override: (any WallpaperManaging)?
    ) -> (any WallpaperManaging)? {
        if let override {
            return override
        }
        guard !Self.isRunningInHeadlessTestEnvironment() else {
            return nil
        }
        return DesktopWallpaperManager()
    }

    /// 将实机桌面上下文读取与在线画布只读 DOM 查询回调绑定至视觉验证器。
    private func bindVisualVerifierLiveHooks() {
        visualVerifier?.liveDesktopContextProvider = { [weak self] in
            guard let self,
                  let controller = windowController,
                  let service = stateService else {
                return nil
            }
            return controller.currentLiveCaptureContext(snapshot: service.currentSnapshot())
        }
        visualVerifier?.liveDOMScriptEvaluator = { [weak self] script in
            guard let webView = self?.webViewHost?.webView else {
                return nil
            }
            return await Self.evaluateLiveDOMScript(script, on: webView)
        }
    }

    /// 在在线桌面 WKWebView 中以硬超时守卫执行只读 DOM 查询脚本并返回字符串结果。
    private static func evaluateLiveDOMScript(_ script: String, on webView: WKWebView) async -> String? {
        await withCheckedContinuation { continuation in
            let box = OnceContinuationBox(continuation: continuation)
            box.armTimeout(milliseconds: AppConstants.offscreenScriptTimeoutMs) {
                box.resolve(with: nil)
            }
            webView.evaluateJavaScript(script) { raw, error in
                let text = error == nil ? (raw as? String) : nil
                Task { @MainActor in
                    box.resolve(with: text)
                }
            }
        }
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
        settingsWindowController?.onFetchUserMemories = { [weak self] in
            self?.stateService?.currentUserMemories() ?? []
        }
        settingsWindowController?.onDeleteUserMemory = { [weak self] key in
            try self?.stateService?.deleteUserMemory(key: key) ?? []
        }
        settingsWindowController?.onClearUserMemories = { [weak self] in
            try self?.stateService?.clearUserMemories() ?? []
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
        signalBus: SignalBus,
        preferences: UserPreferences,
        initialTheme: ThemeState,
        hasGeminiAPIKey: Bool,
        diagnosticsRecorder: DiagnosticsRecorder?
    ) {
        let coordinator = CollectorCoordinator(
            signalBus: signalBus,
            initialPreferences: preferences,
            diagnosticsRecorder: diagnosticsRecorder
        )
        coordinator.updateKnownProjects(service.currentSnapshot().signals.projectsRecent.items)
        let statusBar = StatusBarController()
        statusBar.updateHotKeyDisplay(preferences.hudHotKeyPreset.displayName)
        statusBar.updateStealthHotKeyPreset(preferences.stealthHotKeyPreset)
        collectorCoordinator = coordinator
        hotKeyController = GlobalHotKeyController()
        statusBarController = statusBar
        let folderDefaults: UserDefaults? = Self.isRunningInHeadlessTestEnvironment() ? nil : .standard
        settingsWindowController = SettingsWindowController(
            theme: initialTheme,
            windowMode: .desktop,
            preferences: preferences,
            hasGeminiAPIKey: hasGeminiAPIKey,
            availableDisplays: windowController?.availableDisplayItems() ?? [],
            persistedFolderDefaults: folderDefaults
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

    /// 保存已装配的核心状态、安全执行、AI 与 Rust 插件运行时模块引用。
    func storeCoreModules(
        service: DesktopStateService,
        executor: SafeActionExecutor,
        aiRuntime: AIRuntimeComponents,
        pluginRuntime: RustPluginRuntimeComponents
    ) {
        stateService = service
        actionExecutor = executor
        credentialStore = aiRuntime.credentialStore
        llmGateway = aiRuntime.gateway
        visualVerifier = aiRuntime.visualVerifier
        wallpaperManager = aiRuntime.wallpaperManager
        widgetAssetStore = aiRuntime.assetStore
        rustToolchainDetector = pluginRuntime.detector
        managedToolchainInstaller = pluginRuntime.managedToolchainInstaller
        rustPluginCompiler = pluginRuntime.compiler
        rustPluginHost = pluginRuntime.host
        rustPluginGenerationService = aiRuntime.rustPluginGenerationService
        widgetGenerationService = aiRuntime.generationService
        desktopAgentService = aiRuntime.agentService
        contextBriefService = aiRuntime.contextBriefService
    }

    /// 保存已装配的外观监控、双向 Bridge、WebView 与双态窗口控制器引用并绑定目标屏幕采样。
    func storeShellModules(
        monitor: AppearanceMonitor,
        router: BridgeRouter,
        host: WKWebViewHost,
        controller: DesktopWindowController
    ) {
        monitor.targetScreenProvider = { [weak controller] in
            controller?.desktopTargetScreen()
        }
        appearanceMonitor = monitor
        bridgeRouter = router
        webViewHost = host
        windowController = controller
    }
}

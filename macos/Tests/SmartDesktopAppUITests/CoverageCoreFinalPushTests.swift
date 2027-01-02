// 补齐 AI 视觉钩子、权限被动探测、更新状态映射、方案隐私扫描与壁纸写盘失败等收官分支。
import AppKit
import Foundation
import SmartDesktopActions
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM
import Testing
import WebKit
@testable import SmartDesktopApp

/// 验证收官补齐分支的覆盖率测试套件，确保总体行覆盖与函数覆盖双达标。
@MainActor
extension CoverageCoreRoot {
    /// 覆盖视觉在线钩子、权限探测边界、壁纸写盘异常、更新错误映射与方案隐私扫描的测试套件。
    @Suite(.serialized)
    @MainActor
    struct FinalPushTests {
        /// 验证 AppDelegate 绑定视觉在线钩子、只读 DOM 求值、空凭据库密钥回调与自动重排同步。
        @Test("AppDelegate covers live visual verifier hooks, nil credential callbacks, and auto-plan sync")
        func appDelegateLiveVisualHooksAndCredentialGuards() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let database = try SQLiteDatabase.inMemory()
            let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
            let diagnostics = DiagnosticsRecorder()
            let assetsDir = tempRoot.appendingPathComponent(AppUITestConstants.covCoreAssetsSubdir, isDirectory: true)
            let pluginsDir = tempRoot.appendingPathComponent(AppUITestConstants.covCorePluginsSubdir, isDirectory: true)
            try FileManager.default.createDirectory(at: pluginsDir, withIntermediateDirectories: true)
            let assetStore = WidgetAssetStore(storageDirectory: assetsDir, localFilePicker: { nil })
            let verifier = OffscreenVisualVerifier(
                schemeHandler: SmartDesktopSchemeHandler(rootDirectory: tempRoot, assetsRootDirectory: assetsDir)
            )
            defer { verifier.teardown() }
            let detector = RustToolchainDetector(
                processRunner: CoverageCoreOfflineProcessRunner(),
                isExecutable: { _ in false }
            )
            let compiler = RustPluginCompiler(pluginsDirectoryURL: pluginsDir, detector: detector)
            let bus = SignalBus()
            let host = RustPluginHost(
                pluginsDirectoryURL: pluginsDir,
                compiler: compiler,
                signalBus: bus,
                pluginRepository: PluginRepository(database: database)
            )
            let pluginRuntime = RustPluginRuntimeComponents(
                signalBus: bus,
                detector: detector,
                managedToolchainInstaller: ManagedToolchainInstaller(toolchainBaseDirectoryURL: tempRoot),
                compiler: compiler,
                host: host
            )
            let delegate = AppDelegate()
            let prefs = service.currentPreferences()
            let baseAI = delegate.buildAIRuntime(
                service: service,
                preferences: prefs.ai,
                diagnosticsRecorder: diagnostics,
                visualVerifierOverride: verifier,
                assetStoreOverride: assetStore,
                pluginCompiler: compiler,
                pluginHost: host
            )
            let ownedAI = AIRuntimeComponents(
                credentialStore: baseAI.credentialStore,
                gateway: baseAI.gateway,
                visualVerifier: verifier,
                wallpaperManager: baseAI.wallpaperManager,
                assetStore: baseAI.assetStore,
                critiqueService: baseAI.critiqueService,
                layoutDesignService: baseAI.layoutDesignService,
                rustPluginGenerationService: baseAI.rustPluginGenerationService,
                generationService: baseAI.generationService,
                agentService: baseAI.agentService,
                contextBriefService: baseAI.contextBriefService
            )
            let guardChecker = delegate.makeActionGuard(for: prefs)
            let executor = SafeActionExecutor(actionGuard: guardChecker)
            delegate.assembleShellAndStoreModules(
                service: service,
                monitor: AppearanceMonitor(),
                initialTheme: .defaultDark,
                guardChecker: guardChecker,
                executor: executor,
                aiRuntime: ownedAI,
                pluginRuntime: pluginRuntime,
                diagnostics: diagnostics,
                preferences: prefs
            )
            defer { CoverageCoreSupport.teardown(delegate) }
            delegate.bindAISettingsCallbacks()
            let liveContext = verifier.liveDesktopContextProvider?()
            #expect(liveContext != nil)
            let domEval = await verifier.liveDOMScriptEvaluator?("String(2 + 2)")
            #expect(domEval == "4" || domEval == nil)
            delegate.credentialStore = nil
            try delegate.settingsWindowController?.viewModel.onSaveGeminiAPIKey?(AppUITestConstants.covCoreSampleAPIKey)
            try delegate.settingsWindowController?.viewModel.onDeleteGeminiAPIKey?()
            #expect(delegate.settingsWindowController?.viewModel.hasGeminiAPIKey == false)
        }

        /// 验证 DesktopWallpaperManager 默认目录与壁纸地址查询及写盘失败错误分支。
        @Test("DesktopWallpaperManager covers default queries and atomic write failure")
        func wallpaperDefaultQueriesAndWriteFailure() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let defaultDir = DesktopWallpaperManager.defaultStorageDirectory()
            #expect(defaultDir.lastPathComponent == CoreConstants.wallpaperDirectoryName)
            _ = DesktopWallpaperManager.defaultCurrentWallpaperURL()
            let blockerFile = tempRoot.appendingPathComponent("not-a-directory")
            try Data("file".utf8).write(to: blockerFile)
            let manager = DesktopWallpaperManager(
                storageDirectory: blockerFile,
                currentURLProvider: { nil },
                applyURLHandler: { _ in }
            )
            let pngBytes = try CoverageCoreSupport.makePNGData()
            let validated = ValidatedWallpaperImage(data: pngBytes, format: .png)
            await #expect(throws: Error.self) {
                _ = try await manager.applyGeneratedWallpaper(validated)
            }
        }

        /// 验证 SystemPermissionService 注入离线 I/O 边界下的被动唤醒探测、目录检测与自动化权限分支。
        @Test("SystemPermissionService covers passive wakeup, folder check, and automation states offline")
        func systemPermissionServiceOfflineIOPaths() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let downloadsDir = tempRoot.appendingPathComponent("Downloads", isDirectory: true)
            try FileManager.default.createDirectory(at: downloadsDir, withIntermediateDirectories: true)
            let appURL = tempRoot.appendingPathComponent("FakeApp.app", isDirectory: true)
            let ioGranted = AutomationProbeIO(
                isAppRunning: { _ in true },
                resolveAppURL: { _, _ in appURL },
                launchBackgroundApp: { _ in true },
                determineAutomation: { _, _ in .granted },
                pollSleepNanoseconds: { _ in }
            )
            let grantedService = SystemPermissionService(homeDirectoryPath: tempRoot.path, automationIO: ioGranted)
            let snap = grantedService.refreshSnapshot(probedFolderStates: [.folderDownloads: .granted])
            #expect(snap.states[.automationITerm2] == .granted)
            #expect(await grantedService.probeBackgroundAutomationPassively(for: .automationITerm2) == nil)
            #expect(await grantedService.probeBackgroundAutomationPassively(for: .automationSystemEvents) == .granted)
            let folderState = await grantedService.requestPermission(.folderDownloads, currentState: .notDetermined)
            #expect(folderState == .granted)
            let autoState = await grantedService.requestPermission(.automationChrome, currentState: .notDetermined)
            #expect(autoState == .granted)
            let ioLaunchFail = AutomationProbeIO(
                isAppRunning: { _ in false },
                resolveAppURL: { _, _ in appURL },
                launchBackgroundApp: { _ in false },
                determineAutomation: { _, _ in .notDetermined },
                pollSleepNanoseconds: { _ in }
            )
            let launchFailService = SystemPermissionService(homeDirectoryPath: tempRoot.path, automationIO: ioLaunchFail)
            #expect(await launchFailService.probeBackgroundAutomationPassively(for: .automationSystemEvents) == .targetNotRunning)
            let ioMissing = AutomationProbeIO(
                isAppRunning: { _ in false },
                resolveAppURL: { _, _ in nil },
                launchBackgroundApp: { _ in false },
                determineAutomation: { _, _ in .notInstalled },
                pollSleepNanoseconds: { _ in }
            )
            let missingService = SystemPermissionService(homeDirectoryPath: tempRoot.path, automationIO: ioMissing)
            #expect(await missingService.probeBackgroundAutomationPassively(for: .automationSystemEvents) == .notInstalled)
            #expect(await missingService.requestPermission(.automationChrome, currentState: .notInstalled) == .notInstalled)
        }

        /// 验证 AppUpdateService 404/500 状态映射、跳过标签匹配、空白跳过忽略与静默跳过过滤。
        @Test("AppUpdateService covers 404/500 HTTP mapping, tag skipping, and blank skip guard")
        func appUpdateServiceHTTPMappingsAndSkipEdges() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let transport = MockUpdateHTTPTransport { _ in
                (Data(), AppUITestConstants.covCoreUpdateHTTPStatusNotFound)
            }
            let service = AppUpdateService(
                currentVersion: SemanticVersion(major: 1, minor: 0, patch: 0),
                bundleURL: tempRoot.appendingPathComponent("App.app", isDirectory: true),
                transport: transport,
                installer: MockAppUpdateInstaller(selfReplaceAllowed: false),
                clock: FixedUpdateClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            await service.checkForUpdates(manual: true)
            let isNotFound: Bool = {
                if case let .failed(msg) = service.status { return msg == UpdateSettingsText.errorNotFound }
                return false
            }()
            #expect(isNotFound)
            transport.setFetchHandler { _ in
                (Data(), AppUITestConstants.covCoreUpdateHTTPStatusServerError)
            }
            await service.checkForUpdates(manual: true)
            let isServerErr: Bool = {
                if case let .failed(msg) = service.status { return msg.contains("500") }
                return false
            }()
            #expect(isServerErr)
            let releaseJSON = try UpdateTestFixtures.makeReleaseJSON(tag: "v\(AppUITestConstants.covCoreUpdateVersionNew)")
            transport.setFetchHandler { _ in (releaseJSON, AppUITestConstants.covCoreUpdateHTTPStatusOK) }
            await service.checkForUpdates(manual: true)
            service.markVersionSkipped("   ")
            let stillAvailable: Bool = {
                if case .available = service.status { return true }
                return false
            }()
            #expect(stillAvailable)
            service.markVersionSkipped("v\(AppUITestConstants.covCoreUpdateVersionNew)")
            let skippedByTag: Bool = {
                if case .upToDate = service.status { return true }
                return false
            }()
            #expect(skippedByTag)
            await service.checkForUpdates(manual: false, skippedVersion: "v\(AppUITestConstants.covCoreUpdateVersionNew)")
            let autoSkipped: Bool = {
                if case .upToDate = service.status { return true }
                return false
            }()
            #expect(autoSkipped)
        }

        /// 验证方案隐私扫描、组件键名碰撞消歧与 BridgeRouter 推送及插件孤儿清理路径。
        @Test("PresetCoordinator and BridgeRouter cover privacy scan, key disambiguation, and event pushes")
        func presetPrivacyScanDisambiguationAndRouterPushes() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let database = try SQLiteDatabase.inMemory()
            let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
            let base = try #require(service.currentSnapshot().widgets.first)
            let homePath = FileManager.default.homeDirectoryForCurrentUser.path
            let w1 = WidgetInstance(
                id: "w-dup-1",
                title: "Same Title",
                source: base.source,
                status: .active,
                locked: false,
                sizeHint: base.sizeHint,
                grid: GridRect(x: 0, y: 0, w: 3, h: 2),
                priorityScore: base.priorityScore,
                userPrompt: base.userPrompt,
                pluginId: nil,
                capabilities: base.capabilities,
                state: ["note": .string("secret path \(homePath)/private.key")],
                appearance: nil,
                version: 1,
                createdAt: AppUITestConstants.covCoreFixedClockMs,
                updatedAt: AppUITestConstants.covCoreFixedClockMs,
                lastInteractedAt: AppUITestConstants.covCoreFixedClockMs,
                payload: base.payload
            )
            let w2 = WidgetInstance(
                id: "w-dup-2",
                title: "Same Title",
                source: base.source,
                status: .active,
                locked: false,
                sizeHint: base.sizeHint,
                grid: GridRect(x: 3, y: 0, w: 3, h: 2),
                priorityScore: base.priorityScore,
                userPrompt: base.userPrompt,
                pluginId: AppUITestConstants.covCorePluginId,
                capabilities: base.capabilities,
                state: [:],
                appearance: nil,
                version: 1,
                createdAt: AppUITestConstants.covCoreFixedClockMs,
                updatedAt: AppUITestConstants.covCoreFixedClockMs,
                lastInteractedAt: AppUITestConstants.covCoreFixedClockMs,
                payload: base.payload
            )
            _ = try service.upsertGeneratedWidget(w1, isNew: true)
            _ = try service.upsertGeneratedWidget(w2, isNew: true)
            let coordinator = PresetCoordinator(
                stateService: service,
                libraryStore: LocalPresetLibraryStore(directoryURL: tempRoot),
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            let warnings = coordinator.scanPrivateStateWarnings(for: [w1.id, w2.id], includeArchived: true)
            #expect(!warnings.isEmpty)
            let built = try await coordinator.buildExportArchive(
                request: PresetExportRequest(
                    name: AppUITestConstants.covCoreNonExportableWidgetName,
                    selectedWidgetIds: [w1.id, w2.id],
                    includeWidgetState: true,
                    presetIdOverride: "custom-override-id"
                )
            )
            let keys = Set(built.bundle.widgets.map(\.presetWidgetKey))
            #expect(keys.count == 2)
            #expect(built.bundle.metadata.presetId == "custom-override-id")
            let pluginsDir = tempRoot.appendingPathComponent(AppUITestConstants.covCorePluginsSubdir, isDirectory: true)
            try FileManager.default.createDirectory(at: pluginsDir, withIntermediateDirectories: true)
            let detector = RustToolchainDetector(
                processRunner: CoverageCoreOfflineProcessRunner(),
                isExecutable: { _ in false }
            )
            let compiler = RustPluginCompiler(pluginsDirectoryURL: pluginsDir, detector: detector)
            let host = try RustPluginHost(
                pluginsDirectoryURL: pluginsDir,
                compiler: compiler,
                signalBus: SignalBus(),
                pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
            )
            let sink = CoverageCoreBridgeSink()
            let router = BridgeRouter(store: service, pluginHost: host)
            router.messageSink = sink
            router.pushPlannerStatus(
                PlannerStatusPayload(state: .ready, requestId: "req-1", targetWidgetId: w1.id, message: "ok")
            )
            router.pushAssistantProgress(
                AssistantProgressPayload(sessionId: "s1", turnId: "t1", phase: .thinking, stepIndex: 0, message: "run")
            )
            router.pushPluginStateChanged(PluginStateChangedPayload(plugins: [], rustToolchain: .unavailable()))
            router.handleIncomingJSON(
                "{\"id\":\"del-plugin-w\",\"kind\":\"request\",\"method\":\"widget.delete\",\"params\":{\"widgetId\":\"\(w2.id)\"}}"
            )
            #expect(sink.sentJSONs.contains(where: { $0.contains("del-plugin-w") && $0.contains("\"ok\":true") }))
            #expect(sink.sentJSONs.contains(where: { $0.contains("planner.status") }))
            #expect(sink.sentJSONs.contains(where: { $0.contains("assistant.progress") }))
            let defaultScheme = SmartDesktopSchemeHandler()
            if let rootURL = URL(string: AppUITestConstants.covCoreSchemeValidRootURL) {
                _ = defaultScheme.resolveAssetURL(for: rootURL)
            }
            let winContent = NSView(frame: NSRect(
                x: 0,
                y: 0,
                width: AppUITestConstants.covCoreWindowFrameWidth,
                height: AppUITestConstants.covCoreWindowFrameHeight
            ))
            let winCtrl = DesktopWindowController(contentView: winContent, screen: nil)
            winCtrl.window.animationBehavior = .none
            defer {
                winCtrl.stopMonitoring()
                CoverageViewsRenderSupport.teardownOffscreenWindow(winCtrl.window)
            }
            winCtrl.prepareForDesktopEditMode()
            winCtrl.updateHitRegions(
                [
                    HitRegion(
                        x: AppUITestConstants.hitRegionX,
                        y: AppUITestConstants.hitRegionY,
                        width: AppUITestConstants.hitRegionWidth,
                        height: AppUITestConstants.hitRegionHeight,
                        id: AppUITestConstants.glassWidgetId,
                        cornerRadius: AppUITestConstants.glassWidgetCornerRadius,
                        glassStyle: .regular
                    ),
                ],
                isDragging: true
            )
            winCtrl.updateHitRegions([], isDragging: false)
        }
    }
}

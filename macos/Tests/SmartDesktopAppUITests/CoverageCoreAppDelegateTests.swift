// 覆盖 AppDelegate 核心装配、AI 回调、偏好热重载与 M3 自动规划及休眠保鲜链路。
import AppKit
import Foundation
import SmartDesktopActions
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM
import Testing
@testable import SmartDesktopApp

/// 验证 AppDelegate 主模块、AI 扩展与 M3 自动上下文大脑的全部正常与异常分支。
@MainActor
extension CoverageCoreRoot {
    /// 验证 AppDelegate 核心装配、AI 扩展与 M3 自动调度测试套件。
    @Suite(.serialized)
    @MainActor
    struct AppDelegateCoreAndM3Tests {
        /// 验证 buildAIRuntime 在有无插件依赖时正确装配服务并在无头环境跳过真实壁纸管理器。
        @Test("AppDelegate buildAIRuntime handles optional plugin deps and headless guards")
        func buildAIRuntimeOptionalDependencies() throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let database = try SQLiteDatabase.inMemory()
            let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
            let delegate = AppDelegate()
            let assetStore = WidgetAssetStore(storageDirectory: tempRoot, localFilePicker: { nil })
            let runtimeWithoutPlugins = delegate.buildAIRuntime(
                service: service,
                preferences: .defaultPreferences,
                diagnosticsRecorder: DiagnosticsRecorder(),
                assetStoreOverride: assetStore
            )
            #expect(AppDelegate.isRunningInHeadlessTestEnvironment())
            #expect(runtimeWithoutPlugins.rustPluginGenerationService == nil)
            #expect(runtimeWithoutPlugins.visualVerifier == nil)
            #expect(runtimeWithoutPlugins.wallpaperManager == nil)
            let detector = RustToolchainDetector(
                processRunner: CoverageCoreOfflineProcessRunner(),
                isExecutable: { _ in false }
            )
            let compiler = RustPluginCompiler(pluginsDirectoryURL: tempRoot, detector: detector)
            let host = RustPluginHost(
                pluginsDirectoryURL: tempRoot,
                compiler: compiler,
                signalBus: SignalBus(),
                pluginRepository: PluginRepository(database: database)
            )
            let runtimeWithPlugins = delegate.buildAIRuntime(
                service: service,
                preferences: .defaultPreferences,
                diagnosticsRecorder: nil,
                assetStoreOverride: assetStore,
                pluginCompiler: compiler,
                pluginHost: host
            )
            #expect(runtimeWithPlugins.rustPluginGenerationService != nil)
        }

        /// 验证 AI 设置回调覆盖用户记忆增删清、通道连通性与缺失网关时的安全降级路径。
        @Test("AppDelegate AI settings callbacks cover memories, health checks, and nil guards")
        func aiSettingsCallbacksAndNilGuards() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let (delegate, service, _) = try CoverageCoreSupport.makeIsolatedAppDelegate(tempRoot: tempRoot)
            defer { CoverageCoreSupport.teardown(delegate) }
            delegate.bindAISettingsCallbacks()
            _ = try service.upsertUserMemory(
                key: AppUITestConstants.covCoreMemoryKey,
                value: AppUITestConstants.covCoreMemoryValue
            )
            let fetched = delegate.settingsWindowController?.viewModel.onFetchUserMemories?() ?? []
            #expect(fetched.contains(where: { $0.key == AppUITestConstants.covCoreMemoryKey }))
            let afterDelete = try delegate.settingsWindowController?.viewModel.onDeleteUserMemory?(
                AppUITestConstants.covCoreMemoryKey
            ) ?? []
            #expect(afterDelete.isEmpty)
            _ = try service.upsertUserMemory(
                key: AppUITestConstants.covCoreMemoryKey,
                value: AppUITestConstants.covCoreMemoryValue
            )
            let afterClear = try delegate.settingsWindowController?.viewModel.onClearUserMemories?() ?? []
            #expect(afterClear.isEmpty)
            delegate.llmGateway = nil
            let emptyChecks = await delegate.settingsWindowController?.viewModel.onTestConnections?() ?? []
            let emptyModels = try await delegate.settingsWindowController?.viewModel.onFetchLocalModels?(.defaultPreferences) ?? []
            #expect(emptyChecks.isEmpty)
            #expect(emptyModels.isEmpty)
            delegate.stateService = nil
            let afterNilState = delegate.settingsWindowController?.viewModel.onFetchUserMemories?() ?? []
            #expect(afterNilState.isEmpty)
        }

        /// 验证偏好热重载同步更新动作守卫、热键、多屏设置与网关，并在状态服务缺失时安全早退。
        @Test("AppDelegate handlePreferencesChanged hot reloads services and guards nil state")
        func handlePreferencesChangedHotReload() throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let (delegate, service, _) = try CoverageCoreSupport.makeIsolatedAppDelegate(tempRoot: tempRoot)
            defer { CoverageCoreSupport.teardown(delegate) }
            var updated = service.currentPreferences()
            updated.workspaceRoots = [AppUITestConstants.covCoreWorkspacePath]
            updated.preferredEditorId = AppUITestConstants.sampleEditorId
            updated.enableITerm2 = false
            updated.enableChrome = false
            updated.hudHotKeyPreset = .commandShiftSpace
            updated.stealthHotKeyPreset = .disabled
            updated.autoHideOnMirroring = true
            delegate.handlePreferencesChanged(updated)
            let persisted = service.currentPreferences()
            #expect(persisted.workspaceRoots == [AppUITestConstants.covCoreWorkspacePath])
            #expect(delegate.actionExecutor?.defaultPreferredEditorId == AppUITestConstants.sampleEditorId)
            #expect(delegate.actionExecutor?.reuseITerm2Tabs == false)
            #expect(delegate.actionExecutor?.reuseChromeTabs == false)
            let emptyDelegate = AppDelegate()
            emptyDelegate.handlePreferencesChanged(updated)
            #expect(emptyDelegate.stateService == nil)
        }

        /// 验证 M3 回调绑定覆盖诊断快照导出、外观与信号刷新、引导窗口与壁纸恢复联动。
        @Test("AppDelegate M3 and wallpaper callbacks exercise diagnostics, onboarding, and restore")
        func m3AndWallpaperCallbacks() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let prevURL = tempRoot.appendingPathComponent("prev-wall.png")
            let pngBytes = try CoverageCoreSupport.makePNGData()
            try pngBytes.write(to: prevURL)
            let (delegate, _, _) = try CoverageCoreSupport.makeIsolatedAppDelegate(
                tempRoot: tempRoot,
                initialWallpaperPath: prevURL.path,
                includeAppearanceMonitor: true
            )
            defer { CoverageCoreSupport.teardown(delegate) }
            delegate.bindM3Callbacks()
            let diag = delegate.settingsWindowController?.viewModel.onFetchDiagnostics?()
            #expect(diag != nil)
            let summary = delegate.settingsWindowController?.viewModel.onExportDiagnosticsSummary?() ?? ""
            #expect(!summary.isEmpty)
            delegate.settingsWindowController?.viewModel.onRefreshAppearance?()
            delegate.settingsWindowController?.viewModel.onRefreshSignals?()
            delegate.presentOnboardingWindow()
            delegate.onboardingWindowController?.closeWindow()
            let beforeHasPrev = await delegate.settingsWindowController?.viewModel.onCheckPreviousWallpaper?() ?? true
            #expect(!beforeHasPrev)
            let validated = ValidatedWallpaperImage(data: pngBytes, format: .png)
            _ = try await delegate.wallpaperManager?.applyGeneratedWallpaper(validated)
            let afterHasPrev = await delegate.settingsWindowController?.viewModel.onCheckPreviousWallpaper?() ?? false
            #expect(afterHasPrev)
            let restored = try await delegate.settingsWindowController?.viewModel.onRestorePreviousWallpaper?() ?? false
            #expect(restored)
            delegate.wallpaperManager = nil
            #expect(await delegate.settingsWindowController?.viewModel.onCheckPreviousWallpaper?() == false)
            #expect(try await delegate.settingsWindowController?.viewModel.onRestorePreviousWallpaper?() == false)
            delegate.llmGateway = nil
            #expect(await delegate.onboardingWindowController?.onTestConnections?().isEmpty == true)
        }

        /// 验证 M3 自动规划、主项目稳定计时、AI 简报节流与休眠唤醒监听全路径闭环。
        @Test("AppDelegate M3 runtime covers auto-plan, brief throttling, and sleep wake cycle")
        func m3RuntimeAutoPlanBriefAndSleepWake() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let (delegate, _, sink) = try CoverageCoreSupport.makeIsolatedAppDelegate(tempRoot: tempRoot)
            defer { CoverageCoreSupport.teardown(delegate) }
            var prefs = delegate.stateService?.currentPreferences() ?? .defaultPreferences()
            prefs.hasCompletedOnboarding = true
            delegate.startM3Runtime(preferences: prefs)
            #expect(delegate.workspaceSleepObservers.count == 2)
            delegate.observeTopProjectChange(topProjectId: nil)
            delegate.observeTopProjectChange(topProjectId: "")
            delegate.observeTopProjectChange(topProjectId: "proj-alpha")
            delegate.observeTopProjectChange(topProjectId: "proj-alpha")
            let startupPlanned = delegate.triggerAutoPlanIfEligible(reason: .startup)
            #expect(startupPlanned)
            delegate.isSensingPaused = true
            delegate.noteInitialOrSignificantSignal(hasMajorShift: true)
            #expect(!delegate.hasReceivedInitialSignal)
            delegate.scheduleAIContextBriefRefresh(force: false)
            delegate.isSensingPaused = false
            delegate.noteInitialOrSignificantSignal(hasMajorShift: false)
            #expect(delegate.hasReceivedInitialSignal)
            delegate.noteInitialOrSignificantSignal(hasMajorShift: true)
            delegate.lastAIBriefRefreshAtMs = SystemClock().nowTimestampMs()
            delegate.scheduleAIContextBriefRefresh(force: false)
            delegate.scheduleAIContextBriefRefresh(force: true)
            let briefDelivered = await CoverageCoreSupport.waitUntil {
                sink.sentJSONs.contains(where: { $0.contains(SignalTopic.contextBrief.rawValue) })
            }
            #expect(briefDelivered)
            delegate.sleepStartedAtMs = SystemClock().nowTimestampMs() - AppUITestConstants.covCoreSleepDurationMs
            NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
            NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
            _ = await CoverageCoreSupport.waitUntil(maxAttempts: 5) { delegate.sleepStartedAtMs == nil }
            delegate.autoPlanner = nil
            #expect(!delegate.triggerAutoPlanIfEligible(reason: .startup))
            delegate.teardownM3Runtime()
            #expect(delegate.workspaceSleepObservers.isEmpty)
        }
    }
}

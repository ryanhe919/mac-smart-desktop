// 深化覆盖 AppDelegate、PresetCoordinator、BridgeRouter、WindowController 与 OffscreenVisualVerifier 边缘分支。
import AppKit
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM
import Testing
import WebKit
@testable import SmartDesktopApp

/// 验证第二波次收官深化边缘路径与高价值错误分支的覆盖率测试套件。
@MainActor
extension CoverageCoreRoot {
    /// 深化覆盖核心模块剩余错误、回滚、插件移除、保护资产与视觉降级分支的测试套件。
    @Suite(.serialized)
    @MainActor
    struct DeepEdgesTests {
        /// 验证 AppDelegate 的离线健康检查、本地模型拉取错误、向导重开、完成回调与空依赖早退。
        @Test("AppDelegate covers offline LLM checks, onboarding callbacks, and nil refresh guards")
        func appDelegateOfflineLLMAndOnboardingCallbacks() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let (delegate, service, _) = try CoverageCoreSupport.makeIsolatedAppDelegate(tempRoot: tempRoot)
            defer { CoverageCoreSupport.teardown(delegate) }
            delegate.llmGateway = LLMGateway(
                preferences: .defaultPreferences,
                credentialStore: CoverageCoreEmptyCredentialStore(),
                processRunner: CoverageCoreOfflineProcessRunner(),
                httpTransport: CoverageCoreOfflineHTTPTransport(),
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            delegate.bindAISettingsCallbacks()
            delegate.bindM3Callbacks()
            delegate.bindUpdateCallbacks()
            let healthResults = await delegate.settingsWindowController?.viewModel.onTestConnections?() ?? []
            #expect(healthResults.count == 4)
            let onboardingHealth = await delegate.onboardingWindowController?.onTestConnections?() ?? []
            #expect(onboardingHealth.count == 4)
            await #expect(throws: Error.self) {
                _ = try await delegate.settingsWindowController?.viewModel.onFetchLocalModels?(.defaultPreferences)
            }
            delegate.settingsWindowController?.viewModel.onReopenOnboarding?()
            delegate.onboardingWindowController?.closeWindow()
            var completedPrefs = service.currentPreferences()
            completedPrefs.hasCompletedOnboarding = true
            delegate.onboardingWindowController?.onCompleteOnboarding?(completedPrefs)
            #expect(service.currentPreferences().hasCompletedOnboarding)
            var openedReleaseURL: URL?
            delegate.updateService?.onOpenExternalURL = { openedReleaseURL = $0 }
            delegate.settingsWindowController?.viewModel.onOpenReleasePage?()
            #expect(openedReleaseURL != nil)
            delegate.collectorCoordinator = nil
            delegate.settingsWindowController?.viewModel.onRefreshSignals?()
            delegate.appearanceMonitor = nil
            delegate.settingsWindowController?.viewModel.onRefreshAppearance?()
            let verifier = OffscreenVisualVerifier(
                schemeHandler: SmartDesktopSchemeHandler(rootDirectory: tempRoot, assetsRootDirectory: tempRoot)
            )
            defer { verifier.teardown() }
            let aiWithVerifier = delegate.buildAIRuntime(
                service: service,
                preferences: .defaultPreferences,
                diagnosticsRecorder: DiagnosticsRecorder(),
                visualVerifierOverride: verifier,
                assetStoreOverride: WidgetAssetStore(storageDirectory: tempRoot, localFilePicker: { nil })
            )
            #expect(aiWithVerifier.visualVerifier == nil)
        }

        /// 验证 AppDelegate 插件运行时装配、本地插件移除联动清理以及方案运行时保护集扩展。
        @Test("AppDelegate covers plugin runtime build, seeded plugin removal, and preset runtime assembly")
        func appDelegatePluginRemovalAndPresetAssembly() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let (delegate, service, sink) = try CoverageCoreSupport.makeIsolatedAppDelegate(tempRoot: tempRoot)
            defer {
                delegate.presetWindowController?.closeActiveWindow()
                CoverageCoreSupport.teardown(delegate)
            }
            let defaultPluginRuntime = try delegate.buildRustPluginRuntime(database: SQLiteDatabase.inMemory())
            #expect(defaultPluginRuntime.host.pluginsDirectoryURL.lastPathComponent == CoreConstants.pluginsDirectoryName)
            delegate.bindPluginSettingsCallbacks()
            let pluginsDir = tempRoot.appendingPathComponent(AppUITestConstants.covCorePluginsSubdir, isDirectory: true)
            _ = try PresetUITestSupport.seedLocalPluginOnDisk(
                pluginsRoot: pluginsDir,
                pluginId: AppUITestConstants.covCorePluginId,
                rustSource: "fn main() { println!(\"{}\"); }"
            )
            let scan = await delegate.settingsWindowController?.viewModel.onScanLocalPlugins?()
            #expect(scan?.0.contains(where: { $0.id == AppUITestConstants.covCorePluginId }) == true)
            try await delegate.settingsWindowController?.viewModel.onRemovePlugin?(AppUITestConstants.covCorePluginId)
            #expect(sink.sentJSONs.contains(where: { $0.contains("plugin.stateChanged") }))
            delegate.rustPluginHost = nil
            delegate.teardownPluginRuntime()
            let emptyDelegate = AppDelegate()
            emptyDelegate.assemblePresetRuntime()
            #expect(emptyDelegate.presetWindowController == nil)
            emptyDelegate.drainPendingOpenedPresetURLs()
            let savedPresetController = delegate.presetWindowController
            delegate.assemblePresetRuntime()
            #expect(delegate.presetWindowController != nil)
            let protectedRefs = await delegate.bridgeRouter?.extraReferencedAssetRefsProvider?() ?? []
            #expect(protectedRefs.isEmpty)
            delegate.presetWindowController = savedPresetController
            delegate.bindPresetCallbacks()
            let allIds = service.currentSnapshot().widgets.map(\.id)
            let savedSummary = try await delegate.presetCoordinator?.exportToLocalLibrary(
                request: PresetExportRequest(
                    name: AppUITestConstants.covCoreNonExportableWidgetName,
                    selectedWidgetIds: allIds
                )
            )
            let summary = try #require(savedSummary)
            delegate.settingsWindowController?.viewModel.refreshLocalPresets()
            let fetchedState = delegate.settingsWindowController?.viewModel.localPresets.count ?? 0
            #expect(fetchedState >= 1)
            delegate.settingsWindowController?.viewModel.openExportPresetSheet(defaultName: "Custom")
            delegate.presetWindowController?.closeActiveWindow()
            delegate.settingsWindowController?.viewModel.applyLocalPreset(summary)
            delegate.presetWindowController?.closeActiveWindow()
            delegate.settingsWindowController?.viewModel.renameLocalPreset(id: summary.presetId, newName: "Renamed Desk")
            delegate.settingsWindowController?.viewModel.shareLocalPreset(summary)
            delegate.settingsWindowController?.viewModel.deleteLocalPreset(id: summary.presetId)
            delegate.settingsWindowController?.viewModel.undoLastPresetImport()
        }

        /// 验证 PresetCoordinator 重命名、删除、壁纸与插件回滚撤销分支。
        @Test("PresetCoordinator covers rename, delete, wallpaper restore, and plugin rollback on undo")
        func presetCoordinatorRenameDeleteAndUndoRollback() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let database = try SQLiteDatabase.inMemory()
            let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
            let allIds = service.currentSnapshot().widgets.map(\.id)
            let libraryStore = LocalPresetLibraryStore(directoryURL: tempRoot.appendingPathComponent("lib", isDirectory: true))
            let wallpaperStub = PresetStubWallpaperManager(
                initialWallpaperPath: tempRoot.appendingPathComponent("orig.png").path,
                outputDirectory: tempRoot
            )
            let pluginHost = PresetStubPluginHost(
                pluginsDirectoryURL: tempRoot.appendingPathComponent("plugins", isDirectory: true),
                toolchain: PresetUITestSupport.makeToolchain(available: true)
            )
            let coordinator = PresetCoordinator(
                stateService: service,
                libraryStore: libraryStore,
                wallpaperManager: wallpaperStub,
                rustPluginHost: pluginHost,
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            var libraryChangedCount = 0
            var pluginStateUpdatedCount = 0
            coordinator.onLibraryStateChanged = { libraryChangedCount += 1 }
            coordinator.onPluginStateUpdated = { _, _ in pluginStateUpdatedCount += 1 }
            let created = try await coordinator.exportToLocalLibrary(
                request: PresetExportRequest(
                    name: AppUITestConstants.covCoreNonExportableWidgetName,
                    selectedWidgetIds: allIds
                )
            )
            let renamed = try coordinator.renameLocalPreset(presetId: created.presetId, newName: "Updated Name")
            #expect(renamed.name == "Updated Name")
            coordinator.sharePresetFile(at: renamed.fileURL, relativeTo: nil)
            try coordinator.deleteLocalPreset(presetId: renamed.presetId)
            #expect(libraryChangedCount >= 3)
            let snap = service.currentSnapshot()
            coordinator.recordUndoSnapshot(
                PresetUndoSnapshot(
                    capturedAtMs: AppUITestConstants.covCoreFixedClockMs,
                    presetName: "Rollback Test",
                    activeWidgets: snap.widgets,
                    archivedWidgets: snap.archivedWidgets,
                    defaultWidgetAppearance: nil,
                    previousWallpaperPath: nil,
                    didReplaceWallpaper: true,
                    overwrittenPluginSnapshots: [AppUITestConstants.covCorePluginId: "snap-1"]
                )
            )
            let restored = try await coordinator.undoLastImport()
            #expect(restored != nil)
            #expect(pluginStateUpdatedCount == 1)
            let rollbacks = await pluginHost.rolledBackSnapshots
            #expect(rollbacks.count == 1)
        }

        /// 验证 BridgeRouter 领域错误响应、参数越界、外观相同模糊短路、插件遥测推送与孤儿暂停。
        @Test("BridgeRouter covers domain errors, widgetId bounds, same-blur short-circuit, and plugin signal push")
        func bridgeRouterDomainErrorsAndShortCircuits() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let database = try SQLiteDatabase.inMemory()
            let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
            let assetStore = WidgetAssetStore(storageDirectory: tempRoot, localFilePicker: { nil })
            let stored = try await assetStore.storeBackdropImage(
                data: CoverageCoreSupport.makePNGData(),
                blurRadiusPx: AppUITestConstants.covCoreAssetBlurRadius
            )
            let domainErr = SmartDesktopError.llmUnavailable("offline-test")
            let sink = CoverageCoreBridgeSink()
            let router = BridgeRouter(
                store: service,
                promptHandler: CoverageCoreThrowingPromptHandler(errorToThrow: domainErr),
                assistantHandler: CoverageCoreThrowingAssistantHandler(errorToThrow: domainErr),
                assetStore: assetStore
            )
            router.messageSink = sink
            router.handleIncomingJSON(
                "{\"id\":\"bad-wid\",\"kind\":\"request\",\"method\":\"widget.setLocked\",\"params\":{\"widgetId\":\"\",\"locked\":true}}"
            )
            #expect(sink.sentJSONs.last?.contains("INVALID_PARAMS") == true)
            router.handleIncomingJSON(
                "{\"id\":\"bad-prompt\",\"kind\":\"request\",\"method\":\"widget.submitPrompt\",\"params\":{\"prompt\":\"ok\",\"targetWidgetId\":\"\"}}"
            )
            #expect(sink.sentJSONs.last?.contains("INVALID_PARAMS") == true)
            router.handleIncomingJSON(
                "{\"id\":\"dom-prompt\",\"kind\":\"request\",\"method\":\"widget.submitPrompt\",\"params\":{\"prompt\":\"build\"}}"
            )
            let domPromptDone = await CoverageCoreSupport.waitUntil {
                sink.sentJSONs.contains(where: { $0.contains("dom-prompt") && $0.contains("LLM_UNAVAILABLE") })
            }
            #expect(domPromptDone)
            router.handleIncomingJSON(
                "{\"id\":\"bad-asst\",\"kind\":\"request\",\"method\":\"assistant.sendMessage\",\"params\":{\"sessionId\":\"s1\",\"message\":\"hi\",\"focusedWidgetId\":\"\"}}"
            )
            #expect(sink.sentJSONs.last?.contains("INVALID_PARAMS") == true)
            router.handleIncomingJSON(
                "{\"id\":\"dom-asst\",\"kind\":\"request\",\"method\":\"assistant.sendMessage\",\"params\":{\"sessionId\":\"s1\",\"message\":\"hi\",\"focusedWidgetId\":\"w1\"}}"
            )
            let domAsstDone = await CoverageCoreSupport.waitUntil {
                sink.sentJSONs.contains(where: { $0.contains("dom-asst") && $0.contains("LLM_UNAVAILABLE") })
            }
            #expect(domAsstDone)
            router.handleIncomingJSON(
                "{\"id\":\"dom-undo\",\"kind\":\"request\",\"method\":\"assistant.undoTurn\",\"params\":{\"sessionId\":\"s1\",\"turnId\":\"t1\"}}"
            )
            let domUndoDone = await CoverageCoreSupport.waitUntil {
                sink.sentJSONs.contains(where: { $0.contains("dom-undo") && $0.contains("LLM_UNAVAILABLE") })
            }
            #expect(domUndoDone)
            router.handleIncomingJSON(
                "{\"id\":\"bad-app\",\"kind\":\"request\",\"method\":\"widget.updateAppearance\",\"params\":{\"widgetId\":\"\"}}"
            )
            #expect(sink.sentJSONs.last?.contains("INVALID_PARAMS") == true)
            router.handleIncomingJSON(
                "{\"id\":\"bad-pick\",\"kind\":\"request\",\"method\":\"widget.pickBackdropAsset\",\"params\":{\"widgetId\":\"\"}}"
            )
            #expect(sink.sentJSONs.last?.contains("INVALID_PARAMS") == true)
            if let firstWidgetId = service.currentSnapshot().widgets.first?.id {
                let firstAppReq = "{\"id\":\"app-1\",\"kind\":\"request\",\"method\":\"widget.updateAppearance\",\"params\":{\"widgetId\":\"\(firstWidgetId)\",\"appearance\":{\"backdrop\":{\"kind\":\"image\",\"image\":{\"source\":\"user_file\",\"assetRef\":\"\(stored.assetRef)\",\"blurRadiusPx\":12}}}}}"
                router.handleIncomingJSON(firstAppReq)
                let app1Done = await CoverageCoreSupport.waitUntil {
                    sink.sentJSONs.contains(where: { $0.contains("app-1") && $0.contains("\"ok\":true") })
                }
                #expect(app1Done)
                let sameAppReq = "{\"id\":\"app-2\",\"kind\":\"request\",\"method\":\"widget.updateAppearance\",\"params\":{\"widgetId\":\"\(firstWidgetId)\",\"appearance\":{\"backdrop\":{\"kind\":\"image\",\"image\":{\"source\":\"user_file\",\"assetRef\":\"\(stored.assetRef)\",\"blurRadiusPx\":12}}}}}"
                router.handleIncomingJSON(sameAppReq)
                let app2Done = await CoverageCoreSupport.waitUntil {
                    sink.sentJSONs.contains(where: { $0.contains("app-2") && $0.contains("\"ok\":true") })
                }
                #expect(app2Done)
            }
            router.pushPluginSignalUpdated(
                PluginSignalData(
                    topic: "plugin.\(AppUITestConstants.covCorePluginId).cpu",
                    data: .object(["v": .int(1)]),
                    ts: AppUITestConstants.covCoreFixedClockMs
                )
            )
            #expect(sink.sentJSONs.last?.contains("plugin.signalUpdated") == true)
        }

        /// 验证 DesktopWindowController 重复双态短路、Escape 回调与 OffscreenVisualVerifier 降级与超时裁剪。
        @Test("DesktopWindowController and OffscreenVisualVerifier cover idempotent transitions and degraded results")
        func windowControllerIdempotencyAndVerifierDegradedPaths() async throws {
            CoverageViewsRenderSupport.preventAutomaticTermination()
            let content = NSView(frame: NSRect(
                x: 0,
                y: 0,
                width: AppUITestConstants.covCoreWindowFrameWidth,
                height: AppUITestConstants.covCoreWindowFrameHeight
            ))
            let controller = DesktopWindowController(contentView: content, screen: nil)
            controller.window.animationBehavior = .none
            defer {
                controller.stopMonitoring()
                CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
            }
            controller.startMonitoring()
            controller.exitHUDMode()
            #expect(controller.window.onEscapePressed?() == false)
            controller.enterHUDMode()
            controller.enterHUDMode()
            #expect(controller.window.onEscapePressed?() == true)
            #expect(controller.windowMode == .desktop)
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
            try? await Task.sleep(nanoseconds: 30_000_000)
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let verifier = OffscreenVisualVerifier(
                schemeHandler: SmartDesktopSchemeHandler(rootDirectory: tempRoot, assetsRootDirectory: tempRoot),
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            defer { verifier.teardown() }
            let degraded = verifier.makeDegradedResult(
                stage: "prepare",
                startMs: AppUITestConstants.covCoreOlderClockMs
            )
            #expect(degraded.pngData == nil)
            #expect(degraded.captureLatencyMs >= 0)
            let webView = WKWebView(frame: .zero)
            let cropFallback = await verifier.resolveWidgetCropRect(
                widgetId: "w-1",
                viewportSize: CGSize(
                    width: AppUITestConstants.covCoreBadCropViewportWidth,
                    height: AppUITestConstants.covCoreBadCropViewportHeight
                ),
                on: webView,
                startMs: AppUITestConstants.covCoreOlderClockMs
            )
            #expect(cropFallback.width == AppUITestConstants.covCoreBadCropViewportWidth)
            let rectNil = await verifier.queryWidgetRectInCanvas(
                widgetId: "w-1",
                on: webView,
                startMs: AppUITestConstants.covCoreOlderClockMs
            )
            #expect(rectNil == nil)
        }
    }
}

/// 始终返回无密钥状态的离线凭据存储桩以避免触碰真实钥匙串。
private struct CoverageCoreEmptyCredentialStore: CredentialStoring {
    /// 返回空密钥表示未配置凭据。
    func loadAPIKey(for account: String) throws -> String? {
        _ = account
        return nil
    }

    /// 忽略测试保存密钥请求。
    func saveAPIKey(_ apiKey: String, for account: String) throws {
        _ = apiKey
        _ = account
    }

    /// 忽略测试删除密钥请求。
    func deleteAPIKey(for account: String) throws {
        _ = account
    }
}

/// 始终立即返回失败退出码的离线子进程执行桩以避免真实拉起外部 CLI。
struct CoverageCoreOfflineProcessRunner: ProcessRunnerProtocol {
    /// 直接返回非零退出码结果而不启动外部进程。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        _ = (executablePath, arguments, currentDirectoryURL, timeoutSeconds)
        return ProcessOutput(exitCode: 1, stdout: "", stderr: "offline-stub", timedOut: false)
    }

    /// 直接返回非零退出码结果而不启动带标准输入的外部进程。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        _ = (executablePath, arguments, workingDirectory, stdinData, environment, timeoutSeconds)
        return ProcessOutput(exitCode: 1, stdout: "", stderr: "offline-stub", timedOut: false)
    }

    /// 直接返回非零退出码结果而不启动流式外部进程。
    func runStreaming(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval,
        onStdoutLine: @escaping @Sendable (String) -> Void
    ) async throws -> ProcessOutput {
        _ = (executablePath, arguments, workingDirectory, stdinData, environment, timeoutSeconds, onStdoutLine)
        return ProcessOutput(exitCode: 1, stdout: "", stderr: "offline-stub", timedOut: false)
    }
}

/// 始终立即抛出离线错误的 HTTP 传输桩以避免任何真实网络请求或超时等待。
private struct CoverageCoreOfflineHTTPTransport: HTTPTransportProtocol {
    /// 立即抛出离线测试错误。
    func send(_ request: URLRequest) async throws -> HTTPResponsePayload {
        _ = request
        throw SmartDesktopError.llmUnavailable("offline-http-stub")
    }

    /// 立即抛出流式离线测试错误。
    func sendStreaming(
        _ request: URLRequest,
        onLine: @escaping @Sendable (String) -> Void
    ) async throws -> HTTPResponsePayload {
        _ = (request, onLine)
        throw SmartDesktopError.llmUnavailable("offline-http-stub")
    }
}

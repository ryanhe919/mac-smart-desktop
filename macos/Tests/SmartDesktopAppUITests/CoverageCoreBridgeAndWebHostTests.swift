// 覆盖 WKWebViewHost、AppearanceMonitor、SmartDesktopSchemeHandler 与 BridgeRouter 异常边界。
import AppKit
import Foundation
import SmartDesktopCore
import Testing
import WebKit
@testable import SmartDesktopApp

/// 验证透明画布宿主、外观监听器、自定义协议处理器与 BridgeRouter 全分支行为。
@MainActor
extension CoverageCoreRoot {
    /// 验证桥接层、WebView 宿主、外观监听与自定义 Scheme 的核心覆盖率测试套件。
    @Suite(.serialized)
    @MainActor
    struct BridgeAndWebHostTests {
        /// 验证 WKWebViewHost 的开发/默认地址解析、安全协议拦截、加载、JS 投递与导航销毁。
        @Test("WKWebViewHost covers entry URL resolution, loading, JS dispatch, delegates, and teardown")
        func wkWebViewHostFullLifecycle() throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            try Data(AppUITestConstants.covCoreValidIndexHTML.utf8)
                .write(to: tempRoot.appendingPathComponent("index.html"))
            let database = try SQLiteDatabase.inMemory()
            let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
            let router = BridgeRouter(store: service)
            let schemeHandler = SmartDesktopSchemeHandler(rootDirectory: tempRoot, assetsRootDirectory: tempRoot)
            let host = WKWebViewHost(router: router, schemeHandler: schemeHandler)
            defer { host.teardown() }
            let defaultURL = host.resolveEntryURL(environment: [:])
            #expect(defaultURL?.scheme == CoreConstants.customSchemeName)
            #expect(defaultURL?.host == CoreConstants.customSchemeHost)
            let devHTTP = host.resolveEntryURL(environment: [
                CoreConstants.devURLEnvironmentKey: AppUITestConstants.covCoreDevHTTPURL,
            ])
            #expect(devHTTP?.absoluteString == AppUITestConstants.covCoreDevHTTPURL)
            let devHTTPS = host.resolveEntryURL(environment: [
                CoreConstants.devURLEnvironmentKey: AppUITestConstants.covCoreDevHTTPSURL,
            ])
            #expect(devHTTPS?.absoluteString == AppUITestConstants.covCoreDevHTTPSURL)
            let blockedDev = host.resolveEntryURL(environment: [
                CoreConstants.devURLEnvironmentKey: AppUITestConstants.covCoreDevForbiddenSchemeURL,
            ])
            #expect(blockedDev?.scheme == CoreConstants.customSchemeName)
            host.loadCanvas(environment: [:])
            host.sendBridgeJSON(AppUITestConstants.covCoreValidBridgeJSON)
            let navError = NSError(
                domain: AppUITestConstants.covCoreUnknownErrorDomain,
                code: AppUITestConstants.covCoreUnknownErrorCode
            )
            host.webView(host.webView, didFinish: nil)
            host.webView(host.webView, didFail: nil, withError: navError)
            host.webView(host.webView, didFailProvisionalNavigation: nil, withError: navError)
            host.teardown()
            #expect(host.webView.navigationDelegate == nil)
        }

        /// 验证 AppearanceMonitor 启停监听、系统通知响应、指定壁纸采样切换去重与缺失回退。
        @Test("AppearanceMonitor covers start/stop, notifications, override sampling, and deduplication")
        func appearanceMonitorLifecycleAndSampling() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let darkURL = tempRoot.appendingPathComponent("dark.png")
            let lightURL = tempRoot.appendingPathComponent("light.png")
            try CoverageCoreSupport.makePNGData(red: 12, green: 14, blue: 18).write(to: darkURL)
            try CoverageCoreSupport.makePNGData(red: 242, green: 245, blue: 248).write(to: lightURL)
            let monitor = AppearanceMonitor()
            defer { monitor.stopMonitoring() }
            var emitted: [ThemeState] = []
            monitor.onThemeChanged = { emitted.append($0) }
            monitor.startMonitoring()
            let missingURL = tempRoot.appendingPathComponent("nonexistent.png")
            let fallbackTheme = monitor.sampleCurrentTheme(screen: nil, overrideWallpaperURL: missingURL)
            #expect(fallbackTheme.wallpaperLuminance >= 0.0)
            monitor.refreshAndEmitIfNeeded(overrideWallpaperURL: darkURL)
            let countAfterDark = emitted.count
            monitor.refreshAndEmitIfNeeded(overrideWallpaperURL: darkURL)
            #expect(emitted.count == countAfterDark)
            monitor.refreshAndEmitIfNeeded(overrideWallpaperURL: lightURL)
            #expect(emitted.count > countAfterDark)
            #expect(monitor.currentTheme.wallpaperTone == .light)
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
            NotificationCenter.default.post(name: NSColor.systemColorsDidChangeNotification, object: nil)
            NSWorkspace.shared.notificationCenter.post(
                name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                object: nil
            )
            NSWorkspace.shared.notificationCenter.post(
                name: NSWorkspace.activeSpaceDidChangeNotification,
                object: nil
            )
            DistributedNotificationCenter.default().post(
                name: Notification.Name(AppConstants.appearanceThemeNotification),
                object: nil
            )
            try? await Task.sleep(nanoseconds: 50_000_000)
            monitor.stopMonitoring()
            monitor.stopMonitoring()
        }

        /// 验证 SmartDesktopSchemeHandler 双主机路径边界、穿越拦截、403/404/200 与缓存响应头。
        @Test("SmartDesktopSchemeHandler covers forbidden traversal, 404, 200, and asset symlinks")
        func schemeHandlerSecurityAndTaskServing() throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let canvasDir = tempRoot.appendingPathComponent(AppUITestConstants.covCoreCanvasSubdir, isDirectory: true)
            let assetsDir = tempRoot.appendingPathComponent(AppUITestConstants.covCoreAssetsSubdir, isDirectory: true)
            try FileManager.default.createDirectory(at: canvasDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: assetsDir, withIntermediateDirectories: true)
            try Data(AppUITestConstants.covCoreValidIndexHTML.utf8)
                .write(to: canvasDir.appendingPathComponent("index.html"))
            let validAssetName = AppUITestConstants.covCoreAssetMissingRef
            try CoverageCoreSupport.makePNGData().write(to: assetsDir.appendingPathComponent(validAssetName))
            let outsideFile = tempRoot.appendingPathComponent("secret.png")
            try CoverageCoreSupport.makePNGData().write(to: outsideFile)
            let escapeLinkName = "fedcba9876543210_b8.png"
            try FileManager.default.createSymbolicLink(
                at: assetsDir.appendingPathComponent(escapeLinkName),
                withDestinationURL: outsideFile
            )
            let handler = SmartDesktopSchemeHandler(rootDirectory: canvasDir, assetsRootDirectory: assetsDir)
            let invalidScheme = URL(string: AppUITestConstants.covCoreSchemeFallbackURL)
            let badHost = URL(string: AppUITestConstants.covCoreSchemeBadHostURL)
            let traversal = URL(string: AppUITestConstants.covCoreSchemeTraversalURL)
            let encodedTraversal = URL(string: AppUITestConstants.covCoreSchemeEncodedTraversalURL)
            let backslash = URL(string: AppUITestConstants.covCoreSchemeBackslashURL)
            let assetQuery = URL(string: AppUITestConstants.covCoreSchemeAssetQueryURL)
            let badAsset = URL(string: "smartdesktop://assets/\(AppUITestConstants.covCoreBadAssetFilename)")
            let escapeAsset = URL(string: "smartdesktop://assets/\(escapeLinkName)")
            let validRoot = URL(string: AppUITestConstants.covCoreSchemeValidRootURL)
            let validAsset = URL(string: "smartdesktop://assets/\(validAssetName)")
            let missingCanvas = URL(string: AppUITestConstants.covCoreSchemeMissingCanvasURL)
            #expect(invalidScheme.map { handler.resolveAssetURL(for: $0) } == .failure(.invalidRequest))
            #expect(badHost.map { handler.resolveAssetURL(for: $0) } == .failure(.invalidRequest))
            #expect(traversal.map { handler.resolveAssetURL(for: $0) } == .failure(.forbidden))
            #expect(encodedTraversal.map { handler.resolveAssetURL(for: $0) } == .failure(.forbidden))
            #expect(backslash.map { handler.resolveAssetURL(for: $0) } == .failure(.forbidden))
            #expect(assetQuery.map { handler.resolveAssetURL(for: $0) } == .failure(.forbidden))
            #expect(badAsset.map { handler.resolveAssetURL(for: $0) } == .failure(.forbidden))
            #expect(escapeAsset.map { handler.resolveAssetURL(for: $0) } == .failure(.forbidden))
            #expect(missingCanvas.map { handler.resolveAssetURL(for: $0) } == .failure(.notFound))
            let webView = WKWebView(frame: .zero)
            if let validRoot {
                let okTask = CoverageCoreSchemeTask(request: URLRequest(url: validRoot))
                handler.webView(webView, start: okTask)
                let httpResp = okTask.receivedResponses.first as? HTTPURLResponse
                #expect(httpResp?.statusCode == AppConstants.httpStatusOK)
                #expect(okTask.didFinishCount == 1)
                handler.webView(webView, stop: okTask)
            }
            if let validAsset {
                let assetTask = CoverageCoreSchemeTask(request: URLRequest(url: validAsset))
                handler.webView(webView, start: assetTask)
                let httpResp = assetTask.receivedResponses.first as? HTTPURLResponse
                #expect(httpResp?.statusCode == AppConstants.httpStatusOK)
                #expect(
                    SmartDesktopSchemeHandler.cacheControlHeader(for: validAsset)
                        == AppConstants.schemeImmutableCacheControl
                )
            }
            if let missingCanvas {
                let notFoundTask = CoverageCoreSchemeTask(request: URLRequest(url: missingCanvas))
                handler.webView(webView, start: notFoundTask)
                #expect((notFoundTask.receivedResponses.first as? HTTPURLResponse)?.statusCode == AppConstants.httpStatusNotFound)
            }
            if let badHost {
                let forbiddenTask = CoverageCoreSchemeTask(request: URLRequest(url: badHost))
                handler.webView(webView, start: forbiddenTask)
                #expect((forbiddenTask.receivedResponses.first as? HTTPURLResponse)?.statusCode == AppConstants.httpStatusForbidden)
            }
        }

        /// 验证 BridgeRouter 对畸形封包、未知方法、空主题数组与异步处理器抛错的完整错误处理。
        @Test("BridgeRouter covers malformed envelopes, throwing handlers, appearance and assistant errors")
        func bridgeRouterErrorBranchesAndPushes() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let database = try SQLiteDatabase.inMemory()
            let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
            let sink = CoverageCoreBridgeSink()
            let nonDomainError = NSError(
                domain: AppUITestConstants.covCoreUnknownErrorDomain,
                code: AppUITestConstants.covCoreUnknownErrorCode
            )
            let router = BridgeRouter(
                store: service,
                promptHandler: CoverageCoreThrowingPromptHandler(errorToThrow: nonDomainError),
                assistantHandler: CoverageCoreThrowingAssistantHandler(errorToThrow: nonDomainError),
                assetStore: nil,
                diagnosticsRecorder: DiagnosticsRecorder()
            )
            router.messageSink = sink
            router.onRefreshSignals = { _ in [.projectsRecent, .portsListening] }
            router.handleIncomingJSON("{\"id\":\"\(AppUITestConstants.covCoreUnknownRPCId)\",\"bad\":true}")
            #expect(sink.sentJSONs.last?.contains(AppUITestConstants.covCoreUnknownRPCId) == true)
            router.handleIncomingJSON(
                "{\"id\":\"r-empty\",\"kind\":\"request\",\"method\":\"signal.refresh\",\"params\":{\"topics\":[]}}"
            )
            #expect(sink.sentJSONs.last?.contains("INVALID_PARAMS") == true)
            router.handleIncomingJSON(
                "{\"id\":\"r-refresh\",\"kind\":\"request\",\"method\":\"signal.refresh\",\"params\":{\"topics\":[\"projects.recent\"]}}"
            )
            #expect(sink.sentJSONs.last?.contains("\"ok\":true") == true)
            router.handleIncomingJSON(
                "{\"id\":\"r-extra\",\"kind\":\"request\",\"method\":\"canvas.dismissHUD\",\"params\":{\"extra\":1}}"
            )
            #expect(sink.sentJSONs.last?.contains("INVALID_PARAMS") == true)
            router.handleIncomingJSON(
                "{\"id\":\"\(AppUITestConstants.covCorePromptRPCId)\",\"kind\":\"request\",\"method\":\"widget.submitPrompt\",\"params\":{\"prompt\":\"build clock\"}}"
            )
            let promptFailed = await CoverageCoreSupport.waitUntil {
                sink.sentJSONs.contains(where: { $0.contains(AppUITestConstants.covCorePromptRPCId) && $0.contains("INTERNAL_ERROR") })
            }
            #expect(promptFailed)
            router.handleIncomingJSON(
                "{\"id\":\"\(AppUITestConstants.covCoreAssistantRPCId)\",\"kind\":\"request\",\"method\":\"assistant.sendMessage\",\"params\":{\"sessionId\":\"s1\",\"message\":\"hi\"}}"
            )
            let assistantFailed = await CoverageCoreSupport.waitUntil {
                sink.sentJSONs.contains(where: { $0.contains(AppUITestConstants.covCoreAssistantRPCId) && $0.contains("INTERNAL_ERROR") })
            }
            #expect(assistantFailed)
            router.assistantHandler = nil
            router.handleIncomingJSON(
                "{\"id\":\"r-asst-nil\",\"kind\":\"request\",\"method\":\"assistant.resetSession\",\"params\":{\"sessionId\":\"s1\"}}"
            )
            #expect(sink.sentJSONs.last?.contains("LLM_UNAVAILABLE") == true)
            router.handleIncomingJSON(
                "{\"id\":\"\(AppUITestConstants.covCoreAppearanceRPCId)\",\"kind\":\"request\",\"method\":\"widget.updateAppearance\",\"params\":{\"widgetId\":\"missing-w\"}}"
            )
            let appearanceNotFound = await CoverageCoreSupport.waitUntil {
                sink.sentJSONs.contains(where: { $0.contains(AppUITestConstants.covCoreAppearanceRPCId) && $0.contains("WIDGET_NOT_FOUND") })
            }
            #expect(appearanceNotFound)
            if let firstWidgetId = service.currentSnapshot().widgets.first?.id {
                router.handleIncomingJSON(
                    "{\"id\":\"r-pick-nil\",\"kind\":\"request\",\"method\":\"widget.pickBackdropAsset\",\"params\":{\"widgetId\":\"\(firstWidgetId)\",\"mode\":\"file_picker\"}}"
                )
                let pickNoStore = await CoverageCoreSupport.waitUntil {
                    sink.sentJSONs.contains(where: { $0.contains("r-pick-nil") && $0.contains("INTERNAL_ERROR") })
                }
                #expect(pickNoStore)
            }
            router.pushThemeUpdated(CoverageCoreSupport.lightTheme)
            router.pushWindowModeChanged(.hud)
            router.pushCanvasCommand(.openDrawer)
            let escapedScript = BridgeRouter.makeDispatchScript(forJSON: "{\"t\":\"a\u{2028}b\u{2029}c\"}")
            #expect(escapedScript.contains("\\u2028"))
            #expect(escapedScript.contains("\\u2029"))
        }
    }
}

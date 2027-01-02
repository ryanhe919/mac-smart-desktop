// 回归验证 DF-08 WebView 预就绪闸门与调位回包顺序及 DF-10 引导延迟探测与壁纸缓存。
import AppKit
import Foundation
import SmartDesktopCore
import Testing
import WebKit
@testable import SmartDesktopApp

/// 在内存中按序捕获 BridgeRouter 投递的全部序列化响应与事件 JSON 字符串。
@MainActor
private final class Phase2BridgeSink: BridgeMessageSink {
    private(set) var messages: [String] = []

    /// 追加单条序列化 Bridge JSON 字符串。
    func sendBridgeJSON(_ json: String) {
        messages.append(json)
    }

    /// 清空已捕获的消息列表以便下一子场景独立断言。
    func reset() {
        messages.removeAll()
    }
}

/// 计数型权限探测服务桩，用于断言 OnboardingViewModel.init 不触发任何冷启动权限探测。
private final class Phase2CountingPermissionService: SystemPermissionProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var refreshCount: Int = 0

    /// 记录被动权限刷新调用次数并返回全部授权测试快照。
    func refreshSnapshot(
        probedFolderStates: [SystemPermissionID: SystemPermissionState]
    ) -> SystemPermissionSnapshot {
        _ = probedFolderStates
        lock.withLock { refreshCount += 1 }
        return SystemPermissionSnapshot(
            states: MockSystemPermissionService.allGrantedStates(),
            refreshedAtMs: AppUITestConstants.updateClockFixedMs
        )
    }

    /// 原样返回当前状态。
    func requestPermission(
        _ id: SystemPermissionID,
        currentState: SystemPermissionState
    ) async -> SystemPermissionState {
        _ = id
        return currentState
    }

    /// 空实现系统设置跳转。
    func openSystemSettings(for id: SystemPermissionID) {
        _ = id
    }

    /// 返回迄今累计的权限刷新调用次数。
    func recordedRefreshCount() -> Int {
        lock.withLock { refreshCount }
    }
}

/// 覆盖 DF-08 桥接预就绪缓冲与调位快照次序及 DF-10 延迟探测与壁纸采样缓存的测试套件。
@Suite(.serialized)
@MainActor
struct Phase2BridgeAndStartupDataflowTests {
    /// 验证 WKWebViewHost 就绪前丢弃普通事件、放行响应、缓冲 canvas.command 并在 markBridgeReady 后回放。
    @Test
    func wkWebViewHostDropsPreReadyEventsAllowsResponsesAndFlushesBufferedCommandsOnReady() async throws {
        let tempRoot = try CoverageCoreSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        try Data(AppUITestConstants.phase2WebHostProbeHTML.utf8)
            .write(to: tempRoot.appendingPathComponent("index.html"))

        let store = try DesktopStateService(database: SQLiteDatabase.inMemory())
        let router = BridgeRouter(store: store)
        let schemeHandler = SmartDesktopSchemeHandler(rootDirectory: tempRoot, assetsRootDirectory: tempRoot)
        let host = WKWebViewHost(router: router, schemeHandler: schemeHandler)
        defer { host.teardown() }

        host.loadCanvas(environment: [:])
        let probeReady = await waitUntilWebProbeReady(host.webView)
        try #require(probeReady)
        #expect(!host.isBridgeReady)

        let droppedEventJSON = encodeEnvelopeJSON(
            BridgeTypedEvent(
                topic: .windowModeChanged,
                payload: WindowModeChangedPayload(mode: .hud),
                ts: AppUITestConstants.updateClockFixedMs
            )
        )
        let responseJSON = encodeEnvelopeJSON(
            BridgeTypedResponse(id: AppUITestConstants.phase2WebHostResponseId, result: EmptyObject())
        )
        let commandJSON = encodeEnvelopeJSON(
            BridgeTypedEvent(
                topic: .canvasCommand,
                payload: CanvasCommandPayload(command: .openDrawer),
                ts: AppUITestConstants.updateClockFixedMs
            )
        )

        host.sendBridgeJSON(droppedEventJSON)
        #expect(host.pendingCommandCount == 0)

        host.sendBridgeJSON(responseJSON)
        #expect(host.pendingCommandCount == 0)

        host.sendBridgeJSON(commandJSON)
        #expect(host.pendingCommandCount == 1)

        let beforeReadyReceived = await waitForReceivedKinds(in: host.webView, expectedCount: 1)
        #expect(beforeReadyReceived == [CoreConstants.bridgeEnvelopeResponseKind])

        host.markBridgeReady()
        #expect(host.isBridgeReady)
        #expect(host.pendingCommandCount == 0)

        let afterReadyReceived = await waitForReceivedTopicsOrKinds(in: host.webView, expectedCount: 2)
        #expect(afterReadyReceived == [
            CoreConstants.bridgeEnvelopeResponseKind,
            BridgeEventTopic.canvasCommand.rawValue,
        ])
    }

    /// 验证 widget.updatePlacement 无邻居位移时省略 state.snapshot，发生邻居重排时先发 RPC 响应再发 state.snapshot。
    @Test
    func bridgeRouterUpdatePlacementOrdersResponseBeforeSnapshotAndOmitsSnapshotWhenNoSiblingMoved() throws {
        let store = try DesktopStateService(database: SQLiteDatabase.inMemory())
        let sink = Phase2BridgeSink()
        let router = BridgeRouter(store: store)
        router.messageSink = sink

        let movingWidget = try #require(store.widget(id: M1SeedConstants.quickNoteId))
        let siblingWidget = try #require(store.widget(id: M1SeedConstants.projectPodsId))

        let noReflowReq = """
        {"kind":"request","id":"\(AppUITestConstants.phase2PlacementReqNoReflow)","method":"widget.updatePlacement","params":{"widgetId":"\(movingWidget.id)","grid":{"x":\(AppUITestConstants.phase2PlacementEmptyGridX),"y":\(AppUITestConstants.phase2PlacementEmptyGridY),"w":\(movingWidget.grid.w),"h":\(movingWidget.grid.h)},"locked":true}}
        """
        router.handleIncomingJSON(noReflowReq)
        try #require(sink.messages.count == 1)
        let noReflowResp = try JSONDecoder().decode(BridgeResponse.self, from: Data(sink.messages[0].utf8))
        if case let .success(id, _) = noReflowResp {
            #expect(id == AppUITestConstants.phase2PlacementReqNoReflow)
        } else {
            Issue.record("Expected widget.updatePlacement success without sibling reflow")
        }

        sink.reset()
        let reflowReq = """
        {"kind":"request","id":"\(AppUITestConstants.phase2PlacementReqWithReflow)","method":"widget.updatePlacement","params":{"widgetId":"\(movingWidget.id)","grid":{"x":\(siblingWidget.grid.x),"y":\(siblingWidget.grid.y),"w":\(movingWidget.grid.w),"h":\(movingWidget.grid.h)},"locked":true}}
        """
        router.handleIncomingJSON(reflowReq)
        try #require(sink.messages.count == 2)
        let firstResp = try JSONDecoder().decode(BridgeResponse.self, from: Data(sink.messages[0].utf8))
        if case let .success(id, _) = firstResp {
            #expect(id == AppUITestConstants.phase2PlacementReqWithReflow)
        } else {
            Issue.record("Expected RPC response to precede state.snapshot")
        }
        let secondEvent = try JSONDecoder().decode(BridgeEvent.self, from: Data(sink.messages[1].utf8))
        #expect(secondEvent.topic == BridgeEventTopic.stateSnapshot.rawValue)
    }

    /// 验证 OnboardingViewModel.init 执行零权限与零 CLI 探测，直到 resetForPresentation 才按需触发。
    @Test
    func onboardingViewModelDefersPermissionAndCLIProbesUntilResetForPresentation() {
        let permissionStub = Phase2CountingPermissionService()
        var prefs = UserPreferences(workspaceRoots: [CoreConstants.preferencesRecordKey])
        prefs.ai.antigravityPath = AppUITestConstants.phase2OnboardingCLIPath
        prefs.ai.codexPath = AppUITestConstants.phase2OnboardingCLIPath

        let viewModel = OnboardingViewModel(preferences: prefs, permissionService: permissionStub)
        #expect(permissionStub.recordedRefreshCount() == 0)
        #expect(viewModel.permissions == .empty)
        #expect(viewModel.resolvedAntigravityPath == nil)
        #expect(viewModel.resolvedCodexPath == nil)

        viewModel.resetForPresentation(with: prefs)
        #expect(permissionStub.recordedRefreshCount() == 1)
        #expect(viewModel.permissions != .empty)
        #expect(viewModel.resolvedAntigravityPath == AppUITestConstants.phase2OnboardingCLIPath)
        #expect(viewModel.resolvedCodexPath == AppUITestConstants.phase2OnboardingCLIPath)
    }

    /// 验证 AppearanceMonitor 缓存重复壁纸采样并在未变化时返回 false，在文件变更后失效缓存并返回 true。
    @Test
    func appearanceMonitorCachesUnchangedWallpaperSampleAndReturnsFalseUntilFileChanges() throws {
        let tempDir = try CoverageCoreSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let wallpaperURL = tempDir.appendingPathComponent("wallpaper.png")
        let brightPNG = try CoverageCoreSupport.makePNGData(
            red: AppUITestConstants.phase2WallpaperBrightChannel,
            green: AppUITestConstants.phase2WallpaperBrightChannel,
            blue: AppUITestConstants.phase2WallpaperBrightChannel
        )
        try brightPNG.write(to: wallpaperURL)

        let monitor = AppearanceMonitor()
        var emittedThemes: [ThemeState] = []
        monitor.onThemeChanged = { emittedThemes.append($0) }

        let firstChanged = monitor.refreshAndEmitIfNeeded(overrideWallpaperURL: wallpaperURL)
        #expect(firstChanged)
        #expect(emittedThemes.count == 1)
        #expect(monitor.currentTheme.wallpaperTone == .light)

        let repeatChanged = monitor.refreshAndEmitIfNeeded(overrideWallpaperURL: wallpaperURL)
        #expect(!repeatChanged)
        #expect(emittedThemes.count == 1)

        let darkPNG = try CoverageCoreSupport.makePNGData(
            red: AppUITestConstants.phase2WallpaperDarkChannel,
            green: AppUITestConstants.phase2WallpaperDarkChannel,
            blue: AppUITestConstants.phase2WallpaperDarkChannel
        )
        try darkPNG.write(to: wallpaperURL)
        let bumpedDate = Date().addingTimeInterval(AppUITestConstants.phase2WallpaperMtimeBumpSeconds)
        try FileManager.default.setAttributes([.modificationDate: bumpedDate], ofItemAtPath: wallpaperURL.path)

        let mutatedChanged = monitor.refreshAndEmitIfNeeded(overrideWallpaperURL: wallpaperURL)
        #expect(mutatedChanged)
        #expect(emittedThemes.count == 2)
        #expect(monitor.currentTheme.wallpaperTone == .dark)

        let repeatDarkChanged = monitor.refreshAndEmitIfNeeded(overrideWallpaperURL: wallpaperURL)
        #expect(!repeatDarkChanged)
        #expect(emittedThemes.count == 2)
    }

    /// 将可编码封包序列化为 UTF-8 JSON 字符串。
    private func encodeEnvelopeJSON(_ value: some Encodable) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return json
    }

    /// 轮询等待自定义 Scheme 探针页面完成脚本注入。
    private func waitUntilWebProbeReady(_ webView: WKWebView) async -> Bool {
        for _ in 0 ..< AppUITestConstants.phase2WebHostPollMaxIterations {
            if let ready = try? await webView.evaluateJavaScript("window.__probeReady === true") as? Bool, ready {
                return true
            }
            try? await Task.sleep(nanoseconds: AppUITestConstants.phase2WebHostPollStepNanos)
        }
        return false
    }

    /// 轮询读取页面捕获封包的 kind 字段列表直至达到预期条数。
    private func waitForReceivedKinds(in webView: WKWebView, expectedCount: Int) async -> [String] {
        let script = "(window.__received || []).map(function(m){ return m.kind || ''; })"
        for _ in 0 ..< AppUITestConstants.phase2WebHostPollMaxIterations {
            if let values = try? await webView.evaluateJavaScript(script) as? [String], values.count >= expectedCount {
                return values
            }
            try? await Task.sleep(nanoseconds: AppUITestConstants.phase2WebHostPollStepNanos)
        }
        return await (try? webView.evaluateJavaScript(script) as? [String]) ?? []
    }

    /// 轮询读取页面捕获封包的事件主题或响应类型标识列表直至达到预期条数。
    private func waitForReceivedTopicsOrKinds(in webView: WKWebView, expectedCount: Int) async -> [String] {
        let script = "(window.__received || []).map(function(m){ return m.topic || m.kind || ''; })"
        for _ in 0 ..< AppUITestConstants.phase2WebHostPollMaxIterations {
            if let values = try? await webView.evaluateJavaScript(script) as? [String], values.count >= expectedCount {
                return values
            }
            try? await Task.sleep(nanoseconds: AppUITestConstants.phase2WebHostPollStepNanos)
        }
        return await (try? webView.evaluateJavaScript(script) as? [String]) ?? []
    }
}

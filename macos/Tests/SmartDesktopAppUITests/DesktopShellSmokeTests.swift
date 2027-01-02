// 覆盖 BridgeRouter、自定义 Scheme、外观纯函数与双态点击穿透窗口的原生冒烟测试。
import AppKit
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 在内存中记录 BridgeRouter 推送的全部原始 JSON 封包的测试消息出口。
@MainActor
private final class RecordingBridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 捕获路由器输出的序列化 JSON 字符串。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }

    /// 清空已捕获的历史消息便于单用例多步断言。
    func reset() {
        rawMessages.removeAll()
    }

    /// 将最后一条捕获消息解码为 BridgeResponse 封包。
    func decodeLastResponse() throws -> BridgeResponse {
        let last = try #require(rawMessages.last)
        return try JSONDecoder().decode(BridgeResponse.self, from: Data(last.utf8))
    }

    /// 将指定索引捕获消息解码为 BridgeEvent 封包。
    func decodeEvent(at index: Int) throws -> BridgeEvent {
        try #require(index < rawMessages.count)
        return try JSONDecoder().decode(BridgeEvent.self, from: Data(rawMessages[index].utf8))
    }
}

/// 覆盖 M0 原生桌面壳通信路由、静态资源安全、外观采样与双态窗口冒烟验证。
@Suite(.serialized)
@MainActor
struct DesktopShellSmokeTests {
    /// 验证 BridgeRouter 对全部 M0 正常 RPC 方法及 signal.updated 推送的端到端闭环。
    @Test
    func bridgeRouterHandlesAllM0SuccessMethodsAndPushesSignal() throws {
        let (router, sink, store) = try makeRouterHarness()
        var capturedRegions: [HitRegion] = []
        var capturedDragging = false
        var dismissCount = 0
        router.onUpdateHitRegions = { regions, dragging in
            capturedRegions = regions
            capturedDragging = dragging
        }
        router.onDismissHUD = { dismissCount += 1 }

        try sendRequest(router, id: AppUITestConstants.reqReadyId, method: .canvasReady)
        try assertSuccessResponse(sink, expectedId: AppUITestConstants.reqReadyId) { result in
            let snapshot = try JSONValue.decodeObject(StateSnapshot.self, from: result)
            #expect(snapshot == store.currentSnapshot())
        }

        let region = HitRegion(
            x: AppUITestConstants.hitRegionX,
            y: AppUITestConstants.hitRegionY,
            width: AppUITestConstants.hitRegionWidth,
            height: AppUITestConstants.hitRegionHeight
        )
        let hitParams = try JSONValue.encodeToObject(
            CanvasUpdateHitRegionsParams(regions: [region], isDragging: true)
        )
        try sendRequest(router, id: AppUITestConstants.reqHitRegionsId, method: .canvasUpdateHitRegions, params: hitParams)
        try assertSuccessResponse(sink, expectedId: AppUITestConstants.reqHitRegionsId) { _ in }
        #expect(capturedRegions == [region])
        #expect(capturedDragging == true)

        try sendRequest(router, id: AppUITestConstants.reqDismissId, method: .canvasDismissHUD)
        try assertSuccessResponse(sink, expectedId: AppUITestConstants.reqDismissId) { _ in }
        #expect(dismissCount == 1)

        try verifyWidgetMutationsAndSignalRefresh(router: router, sink: sink)
    }

    /// 验证 BridgeRouter 对畸形 JSON、缺参、未知方法报错封包以及 U+2028/U+2029 脚本转义。
    @Test
    func bridgeRouterHandlesErrorEnvelopesAndEscapesDispatchScript() throws {
        let (router, sink, _) = try makeRouterHarness()

        router.handleIncomingJSON(AppUITestConstants.malformedJSON)
        #expect(sink.rawMessages.isEmpty)

        let badEnvelope = """
        {"kind":"wrong","id":"\(AppUITestConstants.reqErrorId)","method":"canvas.ready"}
        """
        router.handleIncomingJSON(badEnvelope)
        try assertFailureCode(sink, expectedId: AppUITestConstants.reqErrorId, expectedCode: .invalidParams)

        try sendRequest(router, id: AppUITestConstants.reqSetLockedId, method: .widgetSetLocked)
        try assertFailureCode(sink, expectedId: AppUITestConstants.reqSetLockedId, expectedCode: .invalidParams)

        let unknownWidgetParams = try JSONValue.encodeToObject(
            WidgetSetLockedParams(widgetId: AppUITestConstants.unknownWidgetId, locked: true)
        )
        try sendRequest(router, id: AppUITestConstants.reqSetLockedId, method: .widgetSetLocked, params: unknownWidgetParams)
        try assertFailureCode(sink, expectedId: AppUITestConstants.reqSetLockedId, expectedCode: .widgetNotFound)

        let unknownRequest = BridgeRequest(
            id: AppUITestConstants.reqErrorId,
            method: AppUITestConstants.unknownMethodName
        )
        let unknownData = try JSONEncoder().encode(unknownRequest)
        try router.handleIncomingJSON(#require(String(data: unknownData, encoding: .utf8)))
        try assertFailureCode(sink, expectedId: AppUITestConstants.reqErrorId, expectedCode: .unknownMethod)

        let rawJSON = "{\"text\":\"a\(AppConstants.jsLineSeparator)b\(AppConstants.jsParagraphSeparator)c\"}"
        let script = BridgeRouter.makeDispatchScript(forJSON: rawJSON)
        #expect(script.hasPrefix("\(CoreConstants.bridgeReceiveFunction)("))
        #expect(script.contains(AppConstants.jsEscapedLineSeparator))
        #expect(script.contains(AppConstants.jsEscapedParagraphSeparator))
        #expect(!script.contains(AppConstants.jsLineSeparator))
        #expect(!script.contains(AppConstants.jsParagraphSeparator))
    }

    /// 验证 SmartDesktopSchemeHandler 资源解析、MIME 映射与路径穿越及越界安全拦截。
    @Test
    func schemeHandlerResolvesAssetsAndBlocksUnsafePaths() throws {
        let (tempParent, rootDir) = try createSchemeTestDirectory()
        defer { try? FileManager.default.removeItem(at: tempParent) }
        let handler = SmartDesktopSchemeHandler(rootDirectory: rootDir)

        let rootResult = try handler.resolveAssetURL(for: #require(URL(string: AppUITestConstants.validRootURL)))
        let indexResult = try handler.resolveAssetURL(for: #require(URL(string: AppUITestConstants.validIndexURL)))
        let assetResult = try handler.resolveAssetURL(for: #require(URL(string: AppUITestConstants.validAssetURL)))
        #expect(try rootResult.get().lastPathComponent == AppUITestConstants.indexFileName)
        #expect(try indexResult.get().lastPathComponent == AppUITestConstants.indexFileName)
        #expect(try assetResult.get().lastPathComponent == AppUITestConstants.assetScriptFileName)

        let missingResult = try handler.resolveAssetURL(for: #require(URL(string: AppUITestConstants.missingAssetURL)))
        #expect(missingResult == .failure(.notFound))

        let htmlURL = URL(fileURLWithPath: AppUITestConstants.htmlSamplePath)
        let cssURL = URL(fileURLWithPath: AppUITestConstants.cssSamplePath)
        let svgURL = URL(fileURLWithPath: AppUITestConstants.svgSamplePath)
        let unknownURL = URL(fileURLWithPath: AppUITestConstants.unknownExtensionPath)
        #expect(SmartDesktopSchemeHandler.mimeType(for: htmlURL) == AppUITestConstants.expectedHTMLMime)
        #expect(SmartDesktopSchemeHandler.mimeType(for: cssURL) == AppUITestConstants.expectedCSSMime)
        #expect(SmartDesktopSchemeHandler.mimeType(for: svgURL) == AppUITestConstants.expectedSVGMime)
        #expect(SmartDesktopSchemeHandler.mimeType(for: unknownURL) == AppConstants.defaultMimeType)

        try verifyBlockedSchemeRequests(handler: handler)
    }

    /// 验证 AppearanceMonitor 壁纸色调分类与 WCAG 相对亮度计算纯函数。
    @Test
    func appearanceMonitorClassifiesWallpapersAndComputesLuminance() {
        let tolerance = AppUITestConstants.luminanceTolerance
        let lowSat = AppUITestConstants.lowSaturation
        let highSat = AppUITestConstants.vibrantHighSaturation
        let darkL = AppUITestConstants.darkLuminanceSample
        let lightL = AppUITestConstants.lightLuminanceSample
        #expect(AppearanceMonitor.classifyWallpaper(luminance: darkL, averageSaturation: highSat) == .vibrant)
        #expect(AppearanceMonitor.classifyWallpaper(luminance: darkL, averageSaturation: lowSat) == .dark)
        #expect(AppearanceMonitor.classifyWallpaper(luminance: lightL, averageSaturation: lowSat) == .light)
        let neutralDark = AppUITestConstants.neutralDarkLuminanceSample
        let neutralLight = AppUITestConstants.neutralLightLuminanceSample
        #expect(AppearanceMonitor.classifyWallpaper(luminance: neutralDark, averageSaturation: lowSat) == .dark)
        #expect(AppearanceMonitor.classifyWallpaper(luminance: neutralLight, averageSaturation: lowSat) == .light)

        #expect(abs(AppearanceMonitor.relativeLuminance(red: 0, green: 0, blue: 0)) <= tolerance)
        #expect(abs(AppearanceMonitor.relativeLuminance(red: 1, green: 1, blue: 1) - 1.0) <= tolerance)
        #expect(abs(AppearanceMonitor.relativeLuminance(red: 1, green: 0, blue: 0) - AppConstants.wcagRedWeight) <= tolerance)
        #expect(abs(AppearanceMonitor.relativeLuminance(red: 0, green: 1, blue: 0) - AppConstants.wcagGreenWeight) <= tolerance)
        #expect(abs(AppearanceMonitor.relativeLuminance(red: 0, green: 0, blue: 1) - AppConstants.wcagBlueWeight) <= tolerance)

        let lowCh = AppUITestConstants.lowChannelSample
        let linearExpected = lowCh / AppConstants.sRGBLinearDivisor
        let lowLum = AppearanceMonitor.relativeLuminance(red: lowCh, green: lowCh, blue: lowCh)
        #expect(abs(lowLum - linearExpected) <= tolerance)
    }

    /// 验证 AppearanceMonitor 系统强调色 sRGB 十六进制转换与不可转换颜色回退逻辑。
    @Test
    func appearanceMonitorFormatsHexColorWithFallback() {
        let fallback = AppUITestConstants.fallbackAccentHex
        let accent = NSColor(
            srgbRed: AppUITestConstants.accentRedChannel,
            green: AppUITestConstants.accentGreenChannel,
            blue: AppUITestConstants.accentBlueChannel,
            alpha: 1.0
        )
        let black = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        let white = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        let patternSize = NSSize(
            width: AppUITestConstants.patternImageSize,
            height: AppUITestConstants.patternImageSize
        )
        let pattern = NSColor(patternImage: NSImage(size: patternSize))

        #expect(AppearanceMonitor.hexString(from: accent, fallback: fallback) == AppUITestConstants.expectedAccentHex)
        #expect(AppearanceMonitor.hexString(from: black, fallback: fallback) == AppUITestConstants.expectedBlackHex)
        #expect(AppearanceMonitor.hexString(from: white, fallback: fallback) == AppUITestConstants.expectedWhiteHex)
        #expect(AppearanceMonitor.hexString(from: pattern, fallback: fallback) == fallback)
    }

    /// 验证 DesktopWindowController 双态层级切换、点击穿透翻转、拖拽锁捕获与模式回调。
    @Test
    func desktopWindowControllerSmokeTestsDualModeAndClickThrough() {
        _ = NSApplication.shared
        let controller = DesktopWindowController(contentView: NSView())
        controller.window.animationBehavior = .none
        defer {
            controller.stopMonitoring()
            CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
        }

        var emittedModes: [WindowMode] = []
        controller.onWindowModeChanged = { emittedModes.append($0) }

        controller.showInitialDesktop()
        #expect(controller.windowMode == .desktop)
        #expect(controller.window.level == DesktopCanvasWindow.desktopLayerLevel)
        #expect(controller.window.canBecomeKey == false)
        #expect(controller.window.canBecomeMain == false)
        #expect(controller.window.acceptsMouseMovedEvents == true)

        verifyClickThroughAndDragCapture(controller: controller)

        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        #expect(controller.window.level == .floating)
        #expect(controller.window.canBecomeKey == true)
        #expect(controller.window.ignoresMouseEvents == false)

        controller.exitHUDMode()
        #expect(controller.windowMode == .desktop)
        #expect(controller.window.level == DesktopCanvasWindow.desktopLayerLevel)
        #expect(controller.window.canBecomeKey == false)
        #expect(emittedModes == [.hud, .desktop])
    }

    /// 验证原生应用资源 Info.plist 包含非空的 NSAppleEventsUsageDescription 权限说明。
    @Test
    func infoPlistContainsNonEmptyAppleEventsUsageDescription() throws {
        var current = URL(fileURLWithPath: #filePath)
        for _ in 0 ..< AppUITestConstants.repoRootParentDepth {
            current = current.deletingLastPathComponent()
        }
        let plistURL = current.appendingPathComponent(AppUITestConstants.infoPlistRelativePath)
        let data = try Data(contentsOf: plistURL)
        let parsed = try PropertyListSerialization.propertyList(from: data, format: nil)
        let dict = try #require(parsed as? [String: Any])
        let description = try #require(dict[AppUITestConstants.appleEventsUsageDescriptionKey] as? String)
        #expect(!description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    /// 核验热区命中、移出穿透及拖拽锁定期间强制捕获鼠标的状态翻转。
    private func verifyClickThroughAndDragCapture(controller: DesktopWindowController) {
        let region = HitRegion(
            x: AppUITestConstants.hitRegionX,
            y: AppUITestConstants.hitRegionY,
            width: AppUITestConstants.hitRegionWidth,
            height: AppUITestConstants.hitRegionHeight
        )
        let frame = controller.window.frame
        let insidePoint = NSPoint(
            x: frame.minX + AppUITestConstants.insideOffsetX,
            y: frame.maxY - AppUITestConstants.insideOffsetY
        )
        let outsidePoint = NSPoint(
            x: frame.minX + AppUITestConstants.outsideOffsetX,
            y: frame.maxY - AppUITestConstants.outsideOffsetY
        )

        controller.updateHitRegions([region], isDragging: false)
        controller.refreshMouseCapture(forScreenPoint: insidePoint)
        #expect(controller.window.ignoresMouseEvents == false)

        controller.refreshMouseCapture(forScreenPoint: outsidePoint)
        #expect(controller.window.ignoresMouseEvents == true)

        controller.updateHitRegions([region], isDragging: true)
        controller.refreshMouseCapture(forScreenPoint: outsidePoint)
        #expect(controller.window.ignoresMouseEvents == false)
    }

    /// 验证组件锁定、位置变更与系统时间信号刷新的 RPC 响应及伴随事件推送。
    private func verifyWidgetMutationsAndSignalRefresh(
        router: BridgeRouter,
        sink: RecordingBridgeSink
    ) throws {
        let lockParams = try JSONValue.encodeToObject(
            WidgetSetLockedParams(widgetId: M1SeedConstants.quickNoteId, locked: true)
        )
        try sendRequest(router, id: AppUITestConstants.reqSetLockedId, method: .widgetSetLocked, params: lockParams)
        try assertSuccessResponse(sink, expectedId: AppUITestConstants.reqSetLockedId) { result in
            let mutation = try JSONValue.decodeObject(WidgetMutationResult.self, from: result)
            #expect(mutation.widget.locked == true)
        }

        let grid = GridRect(
            x: AppUITestConstants.movedGridX,
            y: AppUITestConstants.movedGridY,
            w: AppUITestConstants.movedGridW,
            h: AppUITestConstants.movedGridH
        )
        let placementParams = try JSONValue.encodeToObject(
            WidgetUpdatePlacementParams(widgetId: M1SeedConstants.quickNoteId, grid: grid, locked: true)
        )
        try sendRequest(router, id: AppUITestConstants.reqPlacementId, method: .widgetUpdatePlacement, params: placementParams)
        try assertSuccessResponse(sink, expectedId: AppUITestConstants.reqPlacementId) { result in
            let mutation = try JSONValue.decodeObject(WidgetMutationResult.self, from: result)
            #expect(mutation.widget.grid == grid)
        }

        sink.reset()
        try sendRequest(router, id: AppUITestConstants.reqRefreshId, method: .signalRefresh)
        #expect(sink.rawMessages.count == AppUITestConstants.expectedRefreshMessageCount)
        let event = try sink.decodeEvent(at: 0)
        #expect(event.topic == BridgeEventTopic.signalUpdated.rawValue)
        let signalPayload = try JSONValue.decodeObject(SignalUpdatedPayload.self, from: event.payload)
        #expect(signalPayload.topic == .systemTime)
        try assertSuccessResponse(sink, expectedId: AppUITestConstants.reqRefreshId) { result in
            let refreshResult = try JSONValue.decodeObject(SignalRefreshResult.self, from: result)
            #expect(refreshResult.refreshedTopics == [.systemTime])
        }
    }

    /// 校验全部路径穿越、编码绕过、符号链接逃逸与错误 Host 或 Scheme 均被安全拦截。
    private func verifyBlockedSchemeRequests(handler: SmartDesktopSchemeHandler) throws {
        let forbiddenURLs = [
            AppUITestConstants.dotDotTraversalURL,
            AppUITestConstants.nestedDotDotURL,
            AppUITestConstants.encodedDotDotURL,
            AppUITestConstants.backslashEncodedURL,
            AppUITestConstants.nullByteEncodedURL,
            AppUITestConstants.symlinkEscapeURL,
        ]
        for raw in forbiddenURLs {
            let url = try #require(URL(string: raw))
            #expect(handler.resolveAssetURL(for: url) == .failure(.forbidden))
        }

        let invalidRequestURLs = [
            AppUITestConstants.wrongHostURL,
            AppUITestConstants.wrongSchemeURL,
        ]
        for raw in invalidRequestURLs {
            let url = try #require(URL(string: raw))
            #expect(handler.resolveAssetURL(for: url) == .failure(.invalidRequest))
        }
    }

    /// 构造连接内存消息出口与固定时钟存储的 BridgeRouter 测试夹具。
    private func makeRouterHarness() throws -> (BridgeRouter, RecordingBridgeSink, DesktopStateService) {
        let fixedDate = Date(timeIntervalSince1970: AppUITestConstants.clockSeconds)
        let utc = try #require(TimeZone(identifier: AppUITestConstants.utcTimeZoneIdentifier))
        let store = try DesktopStateService(
            database: SQLiteDatabase.inMemory(),
            clock: PresetFixedClock(timestampMs: SystemClock.timestampMs(from: fixedDate)),
            timeZoneProvider: { utc }
        )
        let router = BridgeRouter(store: store, nowProvider: { fixedDate })
        let sink = RecordingBridgeSink()
        router.messageSink = sink
        return (router, sink, store)
    }

    /// 序列化并向 BridgeRouter 注入一条标准 BridgeRequest JSON 消息。
    private func sendRequest(
        _ router: BridgeRouter,
        id: String,
        method: BridgeMethod,
        params: JSONObject? = nil
    ) throws {
        let request = BridgeRequest(id: id, method: method.rawValue, params: params)
        let data = try JSONEncoder().encode(request)
        let raw = try #require(String(data: data, encoding: .utf8))
        router.handleIncomingJSON(raw)
    }

    /// 断言最新响应为指定标识的成功封包并交给闭包继续校验 result 内容。
    private func assertSuccessResponse(
        _ sink: RecordingBridgeSink,
        expectedId: String,
        verify: (JSONObject) throws -> Void
    ) throws {
        let response = try sink.decodeLastResponse()
        switch response {
        case let .success(id, result):
            #expect(id == expectedId)
            try verify(result)
        case let .failure(id, error):
            Issue.record("Expected success for '\(expectedId)', got failure '\(id)': \(error.code.rawValue)")
        }
    }

    /// 断言最新响应为指定标识与目标错误码的失败封包。
    private func assertFailureCode(
        _ sink: RecordingBridgeSink,
        expectedId: String,
        expectedCode: BridgeErrorCode
    ) throws {
        let response = try sink.decodeLastResponse()
        switch response {
        case let .failure(id, error):
            #expect(id == expectedId)
            #expect(error.code == expectedCode)
        case let .success(id, _):
            Issue.record("Expected failure '\(expectedCode.rawValue)' for '\(expectedId)', got success '\(id)'")
        }
    }

    /// 创建用于自定义 Scheme 解析与越界逃逸测试的临时目录及测试文件。
    private func createSchemeTestDirectory() throws -> (URL, URL) {
        let fileManager = FileManager.default
        let parentDir = fileManager.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.tempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        let rootDir = parentDir.appendingPathComponent(AppConstants.canvasBundleSubdirectory, isDirectory: true)
        let assetsDir = rootDir.appendingPathComponent(AppUITestConstants.assetsSubdirectory, isDirectory: true)
        try fileManager.createDirectory(at: assetsDir, withIntermediateDirectories: true)

        let indexFile = rootDir.appendingPathComponent(AppUITestConstants.indexFileName)
        let assetFile = assetsDir.appendingPathComponent(AppUITestConstants.assetScriptFileName)
        let secretFile = parentDir.appendingPathComponent(AppUITestConstants.secretSiblingFileName)
        let symlinkFile = rootDir.appendingPathComponent(AppUITestConstants.symlinkEscapeFileName)

        try AppUITestConstants.sampleHTMLContent.write(to: indexFile, atomically: true, encoding: .utf8)
        try AppUITestConstants.sampleJSContent.write(to: assetFile, atomically: true, encoding: .utf8)
        try AppUITestConstants.sampleSecretContent.write(to: secretFile, atomically: true, encoding: .utf8)
        try fileManager.createSymbolicLink(at: symlinkFile, withDestinationURL: secretFile)
        return (parentDir, rootDir)
    }
}

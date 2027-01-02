// 验证 OffscreenVisualVerifier 的 Tier 1A 实景直截、四类降级保护、Tier 1B 真实桌面合成与缓存失效透传。
import AppKit
import CoreGraphics
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 提供可控实景桌面快照与纯净桌面背景快照并记录调用次数的测试捕获桩。
@MainActor
private final class MockDesktopBackdropCapturer: DesktopBackdropCapturing {
    var liveSnapshot: DesktopBackdropSnapshot?
    var cleanSnapshot: DesktopBackdropSnapshot?
    private(set) var liveCallCount = 0
    private(set) var cleanCallCount = 0
    private(set) var invalidateCallCount = 0

    /// 使用可选实景直截快照与纯净桌面背景快照初始化测试桩。
    init(liveSnapshot: DesktopBackdropSnapshot?, cleanSnapshot: DesktopBackdropSnapshot?) {
        self.liveSnapshot = liveSnapshot
        self.cleanSnapshot = cleanSnapshot
    }

    /// 记录调用并返回预设纯净桌面背景快照。
    func captureCleanDesktopBackdrop(
        theme: ThemeState,
        context: LiveDesktopCaptureContext?
    ) async -> DesktopBackdropSnapshot? {
        cleanCallCount += 1
        return cleanSnapshot
    }

    /// 记录调用并返回预设实景桌面合成快照。
    func captureLiveDesktopComposite(
        context: LiveDesktopCaptureContext
    ) async -> DesktopBackdropSnapshot? {
        liveCallCount += 1
        return liveSnapshot
    }

    /// 记录缓存失效通知调用次数。
    func invalidateCache() {
        invalidateCallCount += 1
    }
}

/// 将实景直截与离屏合成测试套件并入 CoverageCoreRoot 统一串行执行，避免并发 WKWebView 竞争主线程。
extension CoverageCoreRoot {
    /// 覆盖 OffscreenVisualVerifier 实景直截、条件降级、真实桌面离屏合成、HUD 遮罩根除与单组件特写的编排套件。
    @Suite(.serialized)
    @MainActor
    struct OffscreenDesktopCompositeTests {
        /// 验证干净桌面态命中 Tier 1A 实景直截返回整桌像素与在线 DOM 缺陷，单组件模式按 48px 留白裁剪并过滤缺陷。
        @Test
        func verifierUsesTier1ALiveCaptureForFullDesktopAndSingleWidgetCloseUp() async throws {
            let snapshot = try loadFiveWidgetSnapshot()
            let liveBackdrop = try makeMockBackdropSnapshot(
                source: .liveDesktopComposite,
                canvasRGBA: (0, 255, 0, 255),
                includeCanvasJPEG: false
            )
            let capturer = MockDesktopBackdropCapturer(liveSnapshot: liveBackdrop, cleanSnapshot: nil)
            let verifier = OffscreenVisualVerifier(schemeHandler: SmartDesktopSchemeHandler(), backdropCapturer: capturer)
            defer { verifier.teardown() }

            verifier.liveDesktopContextProvider = {
                self.makeLiveContext(snapshot: snapshot, windowMode: .desktop, hasActiveOverlay: false)
            }
            verifier.liveDOMScriptEvaluator = { script in
                script == AppConstants.offscreenDOMInspectScript
                    ? AppUITestConstants.mockLiveDOMIssuesJSON
                    : AppUITestConstants.mockLiveWidgetBoxJSON
            }

            let fullResult = await verifier.verify(snapshot: snapshot)
            #expect(capturer.liveCallCount == 1)
            #expect(capturer.cleanCallCount == 0)
            #expect(fullResult.domIssues.count == 2)
            let fullBitmap = try #require(fullResult.pngData.flatMap(NSBitmapImageRep.init(data:)))
            #expect(fullBitmap.pixelsWide == AppUITestConstants.mockDesktopWidth)
            #expect(fullBitmap.pixelsHigh == AppUITestConstants.mockDesktopHeight)
            try assertPrimaryColor(bitmap: fullBitmap, x: AppUITestConstants.mockCenterSampleX, y: AppUITestConstants.mockMenuBarSampleY, expect: (true, false, false))
            try assertPrimaryColor(bitmap: fullBitmap, x: AppUITestConstants.mockCenterSampleX, y: AppUITestConstants.mockCanvasSampleY, expect: (false, true, false))
            try assertPrimaryColor(bitmap: fullBitmap, x: AppUITestConstants.mockCenterSampleX, y: AppUITestConstants.mockDockSampleY, expect: (false, false, true))

            let widgetResult = await verifier.verify(snapshot: snapshot, targetWidgetId: M1SeedConstants.projectPodsId)
            #expect(capturer.liveCallCount == 2)
            #expect(capturer.cleanCallCount == 0)
            #expect(widgetResult.domIssues.count == 1)
            #expect(widgetResult.domIssues.first?.widgetId == M1SeedConstants.projectPodsId)
            let widgetBitmap = try #require(widgetResult.pngData.flatMap(NSBitmapImageRep.init(data:)))
            #expect(widgetBitmap.pixelsWide == AppUITestConstants.mockLiveExpectedCropW)
            #expect(widgetBitmap.pixelsHigh == AppUITestConstants.mockLiveExpectedCropH)
            #expect(widgetBitmap.pixelsWide > AppUITestConstants.mockLiveWidgetW)
            #expect(widgetBitmap.pixelsHigh > AppUITestConstants.mockLiveWidgetH)
        }

        /// 验证在线 DOM 失败、存在浮层、HUD 模式与快照指纹变更四类场景均跳过 Tier 1A 自动降级至 Tier 1B。
        @Test
        func verifierSkipsTier1AAndFallsBackToTier1BOnDegradationConditions() async throws {
            _ = NSApplication.shared
            let snapshot = try loadFiveWidgetSnapshot()
            let liveBackdrop = try makeMockBackdropSnapshot(source: .liveDesktopComposite, canvasRGBA: (0, 255, 0, 255), includeCanvasJPEG: false)
            let cleanBackdrop = try makeMockBackdropSnapshot(source: .screenCaptureDesktop, canvasRGBA: (16, 20, 32, 255), includeCanvasJPEG: true)
            let capturer = MockDesktopBackdropCapturer(liveSnapshot: liveBackdrop, cleanSnapshot: cleanBackdrop)
            let verifier = OffscreenVisualVerifier(schemeHandler: SmartDesktopSchemeHandler(), backdropCapturer: capturer)
            defer { verifier.teardown() }

            verifier.liveDesktopContextProvider = {
                self.makeLiveContext(snapshot: snapshot, windowMode: .desktop, hasActiveOverlay: false)
            }
            verifier.liveDOMScriptEvaluator = { _ in nil }
            _ = await verifier.verify(snapshot: snapshot)
            #expect(capturer.liveCallCount == 1)
            #expect(capturer.cleanCallCount == 1)

            verifier.liveDOMScriptEvaluator = { _ in AppUITestConstants.mockLiveDOMIssuesJSON }
            verifier.liveDesktopContextProvider = {
                self.makeLiveContext(snapshot: snapshot, windowMode: .desktop, hasActiveOverlay: true)
            }
            _ = await verifier.verify(snapshot: snapshot)
            #expect(capturer.liveCallCount == 1)
            #expect(capturer.cleanCallCount == 2)

            verifier.liveDesktopContextProvider = {
                self.makeLiveContext(snapshot: snapshot, windowMode: .hud, hasActiveOverlay: false)
            }
            _ = await verifier.verify(snapshot: snapshot)
            #expect(capturer.liveCallCount == 1)
            #expect(capturer.cleanCallCount == 3)

            var mutatedSnapshot = snapshot
            if !mutatedSnapshot.widgets.isEmpty {
                mutatedSnapshot.widgets[0].title = AppUITestConstants.mockMutatedWidgetTitle
            }
            verifier.liveDesktopContextProvider = {
                self.makeLiveContext(snapshot: snapshot, windowMode: .desktop, hasActiveOverlay: false)
            }
            _ = await verifier.verify(snapshot: mutatedSnapshot)
            #expect(capturer.liveCallCount == 1)
            #expect(capturer.cleanCallCount == 4)
        }

        /// 验证 Tier 1B 接收 HUD 模式快照时输出整桌合成图保留顶栏底栏、渲染双轨且无 HUD 遮罩，单组件特写含 48px 周边桌面。
        @Test
        func verifierTier1BCompositesRealBackdropWithoutHUDOverlayAndCapturesWidgetContext() async throws {
            _ = NSApplication.shared
            var hudSnapshot = try loadFiveWidgetSnapshot()
            hudSnapshot.windowMode = .hud
            let cleanBackdrop = try makeMockBackdropSnapshot(
                source: .screenCaptureDesktop,
                canvasRGBA: (16, 20, 32, 255),
                includeCanvasJPEG: true
            )
            let capturer = MockDesktopBackdropCapturer(liveSnapshot: nil, cleanSnapshot: cleanBackdrop)
            let verifier = OffscreenVisualVerifier(schemeHandler: SmartDesktopSchemeHandler(), backdropCapturer: capturer)
            defer { verifier.teardown() }

            let fullResult = await verifier.verify(snapshot: hudSnapshot)
            let isHeadlessCI = ProcessInfo.processInfo.environment[AppUITestConstants.ciEnvironmentKey] != nil
            if isHeadlessCI, fullResult.pngData == nil {
                return
            }
            let fullBitmap = try #require(fullResult.pngData.flatMap(NSBitmapImageRep.init(data:)))
            #expect(fullBitmap.pixelsWide == AppUITestConstants.mockDesktopWidth)
            #expect(fullBitmap.pixelsHigh == AppUITestConstants.mockDesktopHeight)
            try assertPrimaryColor(bitmap: fullBitmap, x: AppUITestConstants.mockCenterSampleX, y: AppUITestConstants.mockMenuBarSampleY, expect: (true, false, false))
            try assertPrimaryColor(bitmap: fullBitmap, x: AppUITestConstants.mockCenterSampleX, y: AppUITestConstants.mockDockSampleY, expect: (false, false, true))

            let canvasYRange = AppUITestConstants.mockMenuBarHeight ..< AppUITestConstants.mockDockStartY
            let leftBright = countBrightSamples(in: fullBitmap, xRange: 0 ..< AppUITestConstants.mockTier1BLeftRailMaxX, yRange: canvasYRange)
            let rightBright = countBrightSamples(
                in: fullBitmap,
                xRange: AppUITestConstants.mockTier1BRightRailMinX ..< AppUITestConstants.mockDesktopWidth,
                yRange: canvasYRange
            )
            let hudZoneBright = countBrightSamples(
                in: fullBitmap,
                xRange: AppUITestConstants.mockTier1BHUDZoneMinX ..< AppUITestConstants.mockTier1BHUDZoneMaxX,
                yRange: AppUITestConstants.mockTier1BHUDZoneMinY ..< AppUITestConstants.mockTier1BHUDZoneMaxY
            )
            #expect(leftBright >= AppUITestConstants.offscreenMinRailBrightSamples)
            #expect(rightBright >= AppUITestConstants.offscreenMinRailBrightSamples)
            #expect(hudZoneBright == 0)

            let closeUpResult = await verifier.verify(snapshot: hudSnapshot, targetWidgetId: M1SeedConstants.projectPodsId)
            let closeUpBitmap = try #require(closeUpResult.pngData.flatMap(NSBitmapImageRep.init(data:)))
            #expect(closeUpBitmap.pixelsWide < AppUITestConstants.mockDesktopWidth)
            #expect(closeUpBitmap.pixelsHigh < AppUITestConstants.mockDesktopHeight)
            #expect(closeUpBitmap.pixelsWide > AppUITestConstants.mockTier1BWidgetMinCropW)
            #expect(closeUpBitmap.pixelsHigh > AppUITestConstants.mockTier1BWidgetMinCropH)
            try assertPrimaryColor(bitmap: closeUpBitmap, x: closeUpBitmap.pixelsWide / 2, y: 4, expect: (true, false, false))
        }

        /// 验证 makeStaticOffscreenSnapshot 将 HUD、生成中规划状态与未减弱动效重置为静态桌面快照并保留其余主题项。
        @Test
        func makeStaticOffscreenSnapshotResetsWindowModePlannerStatusAndReducedMotion() throws {
            var snapshot = try loadFiveWidgetSnapshot()
            snapshot.windowMode = .hud
            snapshot.plannerStatus = PlannerStatusPayload(
                state: .generating,
                requestId: AppUITestConstants.staticResetRequestId,
                targetWidgetId: M1SeedConstants.projectPodsId,
                message: AppUITestConstants.staticResetMessage,
                errorCode: nil
            )
            snapshot.theme = ThemeState(
                appearance: .light,
                accentColor: AppUITestConstants.expectedAccentHex,
                wallpaperTone: .vibrant,
                wallpaperLuminance: AppUITestConstants.neutralLightLuminanceSample,
                reducedTransparency: true,
                reducedMotion: false
            )
            let verifier = OffscreenVisualVerifier(schemeHandler: SmartDesktopSchemeHandler())
            defer { verifier.teardown() }

            let staticCopy = verifier.makeStaticOffscreenSnapshot(from: snapshot)
            #expect(staticCopy.windowMode == .desktop)
            #expect(staticCopy.plannerStatus == .idle)
            #expect(staticCopy.theme.reducedMotion == true)
            #expect(staticCopy.theme.appearance == snapshot.theme.appearance)
            #expect(staticCopy.theme.accentColor == snapshot.theme.accentColor)
            #expect(staticCopy.theme.wallpaperTone == snapshot.theme.wallpaperTone)
            #expect(staticCopy.theme.wallpaperLuminance == snapshot.theme.wallpaperLuminance)
            #expect(staticCopy.theme.reducedTransparency == snapshot.theme.reducedTransparency)
        }

        /// 验证 invalidateBackdropCache 与 teardown 均准确透传调用底层捕获器的 invalidateCache 方法。
        @Test
        func verifierForwardsInvalidateBackdropCacheAndTeardownToCapturer() {
            let capturer = MockDesktopBackdropCapturer(liveSnapshot: nil, cleanSnapshot: nil)
            let verifier = OffscreenVisualVerifier(schemeHandler: SmartDesktopSchemeHandler(), backdropCapturer: capturer)

            #expect(capturer.invalidateCallCount == 0)
            verifier.invalidateBackdropCache()
            #expect(capturer.invalidateCallCount == 1)
            verifier.invalidateBackdropCache()
            #expect(capturer.invalidateCallCount == 2)
            verifier.teardown()
            #expect(capturer.invalidateCallCount == 3)
        }

        /// 构造带明显顶栏红、指定画布色与底栏蓝的模拟桌面背景快照。
        private func makeMockBackdropSnapshot(
            source: DesktopBackdropSource,
            canvasRGBA: (UInt8, UInt8, UInt8, UInt8),
            includeCanvasJPEG: Bool
        ) throws -> DesktopBackdropSnapshot {
            let width = AppUITestConstants.mockDesktopWidth
            let height = AppUITestConstants.mockDesktopHeight
            let image = try makeBandedDesktopCGImage(width: width, height: height, canvasRGBA: canvasRGBA)
            let canvasRect = CGRect(
                x: 0,
                y: AppUITestConstants.mockMenuBarHeight,
                width: width,
                height: AppUITestConstants.mockCanvasHeight
            )
            let geometry = DesktopCaptureGeometry(
                outputDesktopSize: CGSize(width: width, height: height),
                canvasRectInDesktop: canvasRect
            )
            let jpegData: Data? = if includeCanvasJPEG,
                                     let cropped = OffscreenVisualVerifier.cropCGImage(image, to: canvasRect) {
                OffscreenVisualVerifier.encodeJPEG(from: cropped, quality: AppConstants.desktopWallpaperJPEGQuality)
            } else {
                nil
            }
            return DesktopBackdropSnapshot(
                source: source,
                geometry: geometry,
                fullDesktopImage: image,
                canvasWallpaperJPEGData: jpegData
            )
        }

        /// 渲染包含顶部菜单栏红带、中间指定画布色与底部程序坞蓝带的整屏测试位图。
        private func makeBandedDesktopCGImage(
            width: Int,
            height: Int,
            canvasRGBA: (UInt8, UInt8, UInt8, UInt8)
        ) throws -> CGImage {
            let bytesPerRow = width * AppConstants.bytesPerPixelRGBA
            var buffer = [UInt8](repeating: 0, count: height * bytesPerRow)
            for y in 0 ..< height {
                let rgba: (UInt8, UInt8, UInt8, UInt8) = y < AppUITestConstants.mockMenuBarHeight
                    ? (255, 0, 0, 255)
                    : (y < AppUITestConstants.mockDockStartY ? canvasRGBA : (0, 0, 255, 255))
                for x in 0 ..< width {
                    let offset = y * bytesPerRow + x * AppConstants.bytesPerPixelRGBA
                    buffer[offset] = rgba.0
                    buffer[offset + 1] = rgba.1
                    buffer[offset + 2] = rgba.2
                    buffer[offset + 3] = rgba.3
                }
            }
            let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            return try buffer.withUnsafeMutableBytes { rawBuffer in
                let context = try #require(
                    CGContext(
                        data: rawBuffer.baseAddress,
                        width: width,
                        height: height,
                        bitsPerComponent: AppConstants.bitsPerComponentRGBA,
                        bytesPerRow: bytesPerRow,
                        space: colorSpace,
                        bitmapInfo: bitmapInfo
                    )
                )
                return try #require(context.makeImage())
            }
        }

        /// 构造与测试模拟整桌几何对应的实景桌面上下文对象。
        private func makeLiveContext(
            snapshot: StateSnapshot,
            windowMode: WindowMode,
            hasActiveOverlay: Bool
        ) -> LiveDesktopCaptureContext {
            let width = CGFloat(AppUITestConstants.mockDesktopWidth)
            let height = CGFloat(AppUITestConstants.mockDesktopHeight)
            let dockH = CGFloat(AppUITestConstants.mockDesktopHeight - AppUITestConstants.mockDockStartY)
            return LiveDesktopCaptureContext(
                windowNumber: AppUITestConstants.mockLiveWindowNumber,
                displayID: AppUITestConstants.mockLiveDisplayID,
                screenFrame: CGRect(x: 0, y: 0, width: width, height: height),
                visibleFrame: CGRect(x: 0, y: dockH, width: width, height: CGFloat(AppUITestConstants.mockCanvasHeight)),
                isCanvasVisible: true,
                windowMode: windowMode,
                hasActiveOverlay: hasActiveOverlay,
                snapshotSignature: LiveDesktopCaptureContext.snapshotSignature(for: snapshot)
            )
        }

        /// 从共享契约夹具解码标准五组件桌面状态快照。
        private func loadFiveWidgetSnapshot() throws -> StateSnapshot {
            var current = URL(fileURLWithPath: #filePath)
            for _ in 0 ..< AppUITestConstants.repoRootParentDepth {
                current = current.deletingLastPathComponent()
            }
            let fixtureURL = current.appendingPathComponent(AppUITestConstants.offscreenFixtureRelativePath)
            let data = try Data(contentsOf: fixtureURL)
            return try JSONDecoder().decode(StateSnapshot.self, from: data)
        }

        /// 统计指定矩形区域内高于亮度阈值的前景像素抽样个数。
        private func countBrightSamples(
            in bitmap: NSBitmapImageRep,
            xRange: Range<Int>,
            yRange: Range<Int>
        ) -> Int {
            var count = 0
            let step = AppUITestConstants.offscreenSampleStepPx
            let threshold = AppUITestConstants.offscreenBrightPixelThreshold
            for y in stride(from: yRange.lowerBound, to: min(yRange.upperBound, bitmap.pixelsHigh), by: step) {
                for x in stride(from: xRange.lowerBound, to: min(xRange.upperBound, bitmap.pixelsWide), by: step) {
                    guard let rgb = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
                        continue
                    }
                    if max(rgb.redComponent, max(rgb.greenComponent, rgb.blueComponent)) >= threshold {
                        count += 1
                    }
                }
            }
            return count
        }

        /// 断言指定像素在 sRGB 空间下的红绿蓝三通道强弱符合目标主色。
        private func assertPrimaryColor(
            bitmap: NSBitmapImageRep,
            x: Int,
            y: Int,
            expect: (red: Bool, green: Bool, blue: Bool)
        ) throws {
            let rgb = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
            let high = AppUITestConstants.compositeColorHighThreshold
            let low = AppUITestConstants.compositeColorLowThreshold
            if expect.red {
                #expect(rgb.redComponent >= high)
            } else {
                #expect(rgb.redComponent <= low)
            }
            if expect.green {
                #expect(rgb.greenComponent >= high)
            } else {
                #expect(rgb.greenComponent <= low)
            }
            if expect.blue {
                #expect(rgb.blueComponent >= high)
            } else {
                #expect(rgb.blueComponent <= low)
            }
        }
    }
}

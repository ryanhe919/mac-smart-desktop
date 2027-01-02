// 验证桌面实景上下文回退、精确浮层热区判定、壁纸变更清空缓存与损坏壁纸降级纯渐变保护。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SmartDesktopCore
import Testing
import UniformTypeIdentifiers
@testable import SmartDesktopApp

/// 记录纯净桌面背景获取与缓存清空次数的轻量背景捕获测试桩。
@MainActor
private final class SpyBackdropCapturer: DesktopBackdropCapturing {
    var cleanSnapshot: DesktopBackdropSnapshot?
    private(set) var invalidateCallCount = 0

    /// 使用可选纯净桌面背景快照初始化间谍捕获器。
    init(cleanSnapshot: DesktopBackdropSnapshot? = nil) {
        self.cleanSnapshot = cleanSnapshot
    }

    /// 返回预设纯净桌面背景快照。
    func captureCleanDesktopBackdrop(
        theme: ThemeState,
        context: LiveDesktopCaptureContext?
    ) async -> DesktopBackdropSnapshot? {
        cleanSnapshot
    }

    /// 始终返回空值以驱动验证器进入离屏合成或渐变回退路径。
    func captureLiveDesktopComposite(context: LiveDesktopCaptureContext) async -> DesktopBackdropSnapshot? {
        nil
    }

    /// 累加记录背景缓存失效回调次数。
    func invalidateCache() {
        invalidateCallCount += 1
    }
}

/// 将实景浮层与降级回归测试套件并入 CoverageCoreRoot 统一串行执行，避免并发 WKWebView 竞争主线程。
extension CoverageCoreRoot {
    /// 覆盖实景浮层热区、无屏多屏回退、壁纸同色调替换清缓存与损坏壁纸降级保护的回归套件。
    @Suite(.serialized)
    @MainActor
    struct DesktopLiveCaptureAndFallbackTests {
        /// 验证 hasActiveOverlay 对自定义小组件返回 false，对全部浮层热区、拖拽态与输入条聚焦返回 true。
        @Test
        func windowControllerHasActiveOverlayClassifiesWidgetsOverlaysDraggingAndPromptFocus() {
            _ = NSApplication.shared
            let controller = DesktopWindowController(contentView: NSView())
            controller.window.animationBehavior = .none
            defer { teardownController(controller) }

            let customRegion = makeHitRegion(id: AppUITestConstants.customWidgetHitRegionId)
            controller.updateHitRegions([customRegion], isDragging: false)
            #expect(controller.hasActiveOverlay == false)

            controller.updateHitRegions([customRegion], isDragging: true)
            #expect(controller.hasActiveOverlay == true)

            controller.updateHitRegions([customRegion], isDragging: false)
            #expect(controller.hasActiveOverlay == false)

            controller.isDesktopPromptFocused = true
            #expect(controller.hasActiveOverlay == true)
            controller.isDesktopPromptFocused = false
            #expect(controller.hasActiveOverlay == false)

            for overlayId in AppConstants.liveCaptureOverlayHitRegionIds.sorted() {
                controller.updateHitRegions([customRegion, makeHitRegion(id: overlayId)], isDragging: false)
                #expect(controller.hasActiveOverlay == true)
            }
            controller.updateHitRegions([customRegion], isDragging: false)
            #expect(controller.hasActiveOverlay == false)
        }

        /// 验证窗口脱离物理屏时 currentLiveCaptureContext 经 screensProvider 解析屏幕，且 displayId 为 0 时返回 nil。
        @Test
        func windowControllerLiveCaptureContextFallsBackToScreensProviderAndRejectsZeroDisplayId() throws {
            _ = NSApplication.shared
            let snapshot = try loadFiveWidgetSnapshot()
            let primary = makePrimaryScreenDescriptor(displayId: AppUITestConstants.primaryScreenId)
            let external = makeExternalScreenDescriptor(displayId: AppUITestConstants.externalScreenId)
            let controller = DesktopWindowController(contentView: NSView())
            controller.window.animationBehavior = .none
            defer { teardownController(controller) }

            controller.window.setFrameOrigin(
                NSPoint(x: AppUITestConstants.offscreenWindowCoord, y: AppUITestConstants.offscreenWindowCoord)
            )
            #expect(controller.window.screen == nil)

            controller.screensProvider = { [primary, external] }
            let primaryCtx = try #require(controller.currentLiveCaptureContext(snapshot: snapshot))
            #expect(primaryCtx.displayID == CGDirectDisplayID(primary.displayId))
            #expect(primaryCtx.screenFrame == cgRect(from: primary.frame))
            #expect(primaryCtx.visibleFrame == cgRect(from: primary.visibleFrame))

            controller.preferredDisplayId = external.displayId
            let externalCtx = try #require(controller.currentLiveCaptureContext(snapshot: snapshot))
            #expect(externalCtx.displayID == CGDirectDisplayID(external.displayId))
            #expect(externalCtx.screenFrame == cgRect(from: external.frame))
            #expect(externalCtx.visibleFrame == cgRect(from: external.visibleFrame))

            controller.preferredDisplayId = nil
            let zeroDisplay = makePrimaryScreenDescriptor(displayId: AppUITestConstants.fallbackZeroDisplayId)
            controller.screensProvider = { [zeroDisplay] }
            #expect(controller.currentLiveCaptureContext(snapshot: snapshot) == nil)
        }

        /// 验证 AppDelegate 的 onWallpaperChanged 回调即使在壁纸明暗主题未变化时也必定清空背景缓存。
        @Test
        func appDelegateOnWallpaperChangedInvalidatesBackdropCacheWhenThemeUnchanged() async throws {
            let dir = try makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: dir) }

            let spyCapturer = SpyBackdropCapturer()
            let verifier = OffscreenVisualVerifier(schemeHandler: SmartDesktopSchemeHandler(), backdropCapturer: spyCapturer)
            defer { verifier.teardown() }

            let monitor = AppearanceMonitor()
            var themeChangedCount = 0
            monitor.onThemeChanged = { _ in themeChangedCount += 1 }

            let manager = DesktopWallpaperManager(
                storageDirectory: dir,
                currentURLProvider: { nil },
                applyURLHandler: { _ in }
            )
            let delegate = AppDelegate()
            delegate.visualVerifier = verifier
            delegate.appearanceMonitor = monitor
            delegate.wallpaperManager = manager
            delegate.bindWallpaperCallbacks()
            let darkPNG = try makeDarkPNGData()
            await waitUntilCallbackRegistered(on: manager, spyCapturer: spyCapturer, pngData: darkPNG)

            themeChangedCount = 0
            let countBeforeSameTone = spyCapturer.invalidateCallCount
            let validated = try WallpaperImageValidator.validate(darkPNG)
            _ = try await manager.applyGeneratedWallpaper(validated)
            #expect(themeChangedCount == 0)
            #expect(spyCapturer.invalidateCallCount == countBeforeSameTone + 1)
        }

        /// 验证 resolveEffectiveBackdrop 按真实壁纸注入状态返回结果，且空或损坏 JPEG 端到端降级纯渐变不拼顶底栏。
        @Test
        func resolveEffectiveBackdropAndCorruptedJPEGDegradeToPureGradientWithoutDesktopBands() async throws {
            _ = NSApplication.shared
            let snapshot = try loadFiveWidgetSnapshot()
            let emptyBackdrop = try makeBandedBackdrop(canvasJPEG: Data())
            let corruptedBackdrop = try makeBandedBackdrop(
                canvasJPEG: Data(AppUITestConstants.corruptedJPEGPayloadText.utf8)
            )

            #expect(OffscreenVisualVerifier.resolveEffectiveBackdrop(emptyBackdrop, didApplyRealWallpaper: false) == nil)
            let retained = try #require(
                OffscreenVisualVerifier.resolveEffectiveBackdrop(emptyBackdrop, didApplyRealWallpaper: true)
            )
            #expect(retained.source == .screenCaptureDesktop)
            #expect(retained.geometry == emptyBackdrop.geometry)

            try await assertDegradesToGradientCanvas(backdrop: emptyBackdrop, snapshot: snapshot)
            try await assertDegradesToGradientCanvas(backdrop: corruptedBackdrop, snapshot: snapshot)
        }

        /// 校验给定缺失或损坏画布壁纸 JPEG 的背景在端到端验证时降级输出纯画布渐变而不拼接红蓝顶底栏。
        private func assertDegradesToGradientCanvas(
            backdrop: DesktopBackdropSnapshot,
            snapshot: StateSnapshot
        ) async throws {
            let capturer = SpyBackdropCapturer(cleanSnapshot: backdrop)
            let verifier = OffscreenVisualVerifier(schemeHandler: SmartDesktopSchemeHandler(), backdropCapturer: capturer)
            defer { verifier.teardown() }

            let result = await verifier.verify(snapshot: snapshot)
            let isHeadlessCI = ProcessInfo.processInfo.environment[AppUITestConstants.ciEnvironmentKey] != nil
            if isHeadlessCI, result.pngData == nil {
                return
            }
            let bitmap = try #require(result.pngData.flatMap(NSBitmapImageRep.init(data:)))
            #expect(bitmap.pixelsWide == AppUITestConstants.mockDesktopWidth)
            #expect(bitmap.pixelsHigh == AppUITestConstants.mockCanvasHeight)
            let topRGB = try #require(bitmap.colorAt(x: AppUITestConstants.mockCenterSampleX, y: 4)?.usingColorSpace(.sRGB))
            let bottomRGB = try #require(
                bitmap.colorAt(x: AppUITestConstants.mockCenterSampleX, y: bitmap.pixelsHigh - 5)?.usingColorSpace(.sRGB)
            )
            let isPureRedTop = topRGB.redComponent >= AppUITestConstants.compositeColorHighThreshold
                && topRGB.greenComponent <= AppUITestConstants.compositeColorLowThreshold
                && topRGB.blueComponent <= AppUITestConstants.compositeColorLowThreshold
            let isPureBlueBottom = bottomRGB.blueComponent >= AppUITestConstants.compositeColorHighThreshold
                && bottomRGB.redComponent <= AppUITestConstants.compositeColorLowThreshold
                && bottomRGB.greenComponent <= AppUITestConstants.compositeColorLowThreshold
            #expect(!isPureRedTop)
            #expect(!isPureBlueBottom)
        }

        /// 轮询直至 AppDelegate 异步绑定的壁纸变更回调就位并完成首轮主题基线落稳。
        private func waitUntilCallbackRegistered(
            on manager: DesktopWallpaperManager,
            spyCapturer: SpyBackdropCapturer,
            pngData: Data
        ) async {
            for _ in 0 ..< AppUITestConstants.wallpaperCallbackPollLimit {
                if let validated = try? WallpaperImageValidator.validate(pngData) {
                    _ = try? await manager.applyGeneratedWallpaper(validated)
                }
                if spyCapturer.invalidateCallCount > 0 {
                    return
                }
                try? await Task.sleep(nanoseconds: AppUITestConstants.wallpaperCallbackPollNanos)
            }
        }

        /// 构造带明显顶部红带与底部蓝带的模拟整屏桌面背景及指定画布 JPEG 数据。
        private func makeBandedBackdrop(canvasJPEG: Data?) throws -> DesktopBackdropSnapshot {
            let width = AppUITestConstants.mockDesktopWidth
            let height = AppUITestConstants.mockDesktopHeight
            let bytesPerRow = width * AppConstants.bytesPerPixelRGBA
            var buffer = [UInt8](repeating: 0, count: height * bytesPerRow)
            for y in 0 ..< height {
                let rgba: (UInt8, UInt8, UInt8, UInt8) = y < AppUITestConstants.mockMenuBarHeight
                    ? (255, 0, 0, 255)
                    : (y < AppUITestConstants.mockDockStartY ? (20, 24, 34, 255) : (0, 0, 255, 255))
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
            let image: CGImage = try buffer.withUnsafeMutableBytes { rawBuffer in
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
            let geometry = DesktopCaptureGeometry(
                outputDesktopSize: CGSize(width: width, height: height),
                canvasRectInDesktop: CGRect(
                    x: 0,
                    y: AppUITestConstants.mockMenuBarHeight,
                    width: width,
                    height: AppUITestConstants.mockCanvasHeight
                )
            )
            return DesktopBackdropSnapshot(
                source: .screenCaptureDesktop,
                geometry: geometry,
                fullDesktopImage: image,
                canvasWallpaperJPEGData: canvasJPEG
            )
        }

        /// 在内存中渲染大于校验下限的暗色 sRGB PNG 字节以验证重复应用同色调壁纸不触发主题变更。
        private func makeDarkPNGData() throws -> Data {
            let side = AppUITestConstants.wallpaperCacheTestImageSide
            let bytesPerRow = side * AppConstants.bytesPerPixelRGBA
            let base = AppUITestConstants.wallpaperCacheDarkByte
            let mask = AppUITestConstants.wallpaperCacheDarkJitterMask
            var pixels = [UInt8](repeating: UInt8.max, count: side * bytesPerRow)
            for y in 0 ..< side {
                for x in 0 ..< side {
                    let offset = y * bytesPerRow + x * AppConstants.bytesPerPixelRGBA
                    let jitter = UInt8((x &* 31 &+ y &* 17) & Int(mask))
                    pixels[offset] = base &+ jitter
                    pixels[offset + 1] = base &+ (jitter ^ 3)
                    pixels[offset + 2] = base &+ (jitter ^ 5)
                }
            }
            let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try #require(
                CGContext(
                    data: &pixels,
                    width: side,
                    height: side,
                    bitsPerComponent: AppConstants.bitsPerComponentRGBA,
                    bytesPerRow: bytesPerRow,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            )
            let cgImage = try #require(context.makeImage())
            let buffer = NSMutableData()
            let dest = try #require(CGImageDestinationCreateWithData(buffer, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(dest, cgImage, nil)
            #expect(CGImageDestinationFinalize(dest))
            return buffer as Data
        }

        /// 创建隔离的壁纸缓存回调测试临时目录。
        private func makeTempDirectory() throws -> URL {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
                "\(AppUITestConstants.wallpaperCacheTempDirPrefix)\(UUID().uuidString)",
                isDirectory: true
            )
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        }

        /// 构造带指定稳定标识的轻量测试热区对象。
        private func makeHitRegion(id: String) -> HitRegion {
            HitRegion(
                x: AppUITestConstants.hitRegionX,
                y: AppUITestConstants.hitRegionY,
                width: AppUITestConstants.hitRegionWidth,
                height: AppUITestConstants.hitRegionHeight,
                id: id,
                cornerRadius: AppUITestConstants.glassWidgetCornerRadius,
                glassStyle: .clear
            )
        }

        /// 构造主显示器测试描述符。
        private func makePrimaryScreenDescriptor(displayId: UInt32) -> ScreenDescriptor {
            ScreenDescriptor(
                displayId: displayId,
                name: AppUITestConstants.primaryScreenName,
                frame: ScreenRect(
                    minX: 0,
                    minY: 0,
                    width: AppUITestConstants.primaryFrameWidth,
                    height: AppUITestConstants.primaryFrameHeight
                ),
                visibleFrame: ScreenRect(
                    minX: 0,
                    minY: AppUITestConstants.primaryVisibleMinY,
                    width: AppUITestConstants.primaryFrameWidth,
                    height: AppUITestConstants.primaryVisibleHeight
                ),
                isPrimary: true,
                isMirrored: false
            )
        }

        /// 构造外接显示器测试描述符。
        private func makeExternalScreenDescriptor(displayId: UInt32) -> ScreenDescriptor {
            ScreenDescriptor(
                displayId: displayId,
                name: AppUITestConstants.externalScreenName,
                frame: ScreenRect(
                    minX: AppUITestConstants.externalOriginX,
                    minY: 0,
                    width: AppUITestConstants.externalFrameWidth,
                    height: AppUITestConstants.externalFrameHeight
                ),
                visibleFrame: ScreenRect(
                    minX: AppUITestConstants.externalOriginX,
                    minY: 0,
                    width: AppUITestConstants.externalFrameWidth,
                    height: AppUITestConstants.externalVisibleHeight
                ),
                isPrimary: false,
                isMirrored: false
            )
        }

        /// 将无头 ScreenRect 转换为 CoreGraphics CGRect 以便断言。
        private func cgRect(from rect: ScreenRect) -> CGRect {
            CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
        }

        /// 停止窗口监听并撤出测试窗口。
        private func teardownController(_ controller: DesktopWindowController) {
            controller.stopMonitoring()
            CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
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
    }
}

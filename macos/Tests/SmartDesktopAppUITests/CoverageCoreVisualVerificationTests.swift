// 覆盖 SystemDesktopBackdropCapturer 与 OffscreenVisualVerifier 离屏捕获、缓存、裁剪与降级路径。
import AppKit
import CoreGraphics
import Foundation
import SmartDesktopCore
import Testing
import WebKit
@testable import SmartDesktopApp

/// 验证实景桌面背景捕获器与离屏视觉验证器的边界尺寸、缓存失效、裁剪与异常降级逻辑。
@MainActor
extension CoverageCoreRoot {
    /// 验证离屏视觉与实景桌面背景捕获核心覆盖率测试套件。
    @Suite(.serialized)
    @MainActor
    struct VisualVerificationTests {
        /// 验证 SystemDesktopBackdropCapturer 等比铺满边界、无效窗口号降级、缓存命中与失效。
        @Test("SystemDesktopBackdropCapturer covers aspectFill edges, invalid window, and cache lifecycle")
        func systemDesktopBackdropCapturerEdgesAndCache() async throws {
            let wideImage = try #require(
                CoverageCoreSupport.makeSolidCGImage(
                    width: AppUITestConstants.covCoreLargeImageWidthPx,
                    height: AppUITestConstants.covCoreLargeImageHeightPx
                )
            )
            let filled = SystemDesktopBackdropCapturer.aspectFillImage(
                wideImage,
                targetSize: CGSize(
                    width: AppUITestConstants.covCoreTargetFillWidthPx,
                    height: AppUITestConstants.covCoreTargetFillHeightPx
                )
            )
            #expect(filled?.width == Int(AppUITestConstants.covCoreTargetFillWidthPx))
            #expect(filled?.height == Int(AppUITestConstants.covCoreTargetFillHeightPx))
            let tiny = SystemDesktopBackdropCapturer.aspectFillImage(
                wideImage,
                targetSize: CGSize(
                    width: AppUITestConstants.covCoreTinyTargetDimPx,
                    height: AppUITestConstants.covCoreTinyTargetDimPx
                )
            )
            #expect(tiny == nil)
            let nanResult = SystemDesktopBackdropCapturer.aspectFillImage(
                wideImage,
                targetSize: CGSize(width: .nan, height: AppUITestConstants.covCoreTargetFillHeightPx)
            )
            #expect(nanResult == nil)
            let capturer = SystemDesktopBackdropCapturer(
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            let invalidWindowContext = LiveDesktopCaptureContext(
                windowNumber: 0,
                displayID: 0,
                screenFrame: CGRect(x: 0, y: 0, width: 1280, height: 800),
                visibleFrame: CGRect(x: 0, y: 0, width: 1280, height: 775),
                isCanvasVisible: true,
                windowMode: .desktop,
                hasActiveOverlay: false,
                snapshotSignature: "cov-core-sig"
            )
            let liveNil = await capturer.captureLiveDesktopComposite(context: invalidWindowContext)
            #expect(liveNil == nil)
            let firstClean = await capturer.captureCleanDesktopBackdrop(theme: .defaultDark, context: nil)
            let secondClean = await capturer.captureCleanDesktopBackdrop(theme: .defaultDark, context: nil)
            #expect((firstClean == nil) == (secondClean == nil))
            capturer.invalidateCache()
            let afterInvalidate = await capturer.captureCleanDesktopBackdrop(
                theme: CoverageCoreSupport.lightTheme,
                context: invalidWindowContext
            )
            #expect(afterInvalidate == nil || afterInvalidate?.geometry.outputDesktopSize.width ?? 0 > 0)
            if let screen = NSScreen.main ?? NSScreen.screens.first {
                #expect(SystemDesktopBackdropCapturer.displayID(for: screen) != nil)
            }
        }

        /// 验证 OffscreenVisualVerifier 导航失败、进程终止恢复、组件裁剪夹紧与壁纸缩略图编码。
        @Test("OffscreenVisualVerifier covers navigation errors, process termination, crop clamping, and thumbnails")
        func offscreenVisualVerifierEdgesAndRecovery() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let emptyCanvasDir = tempRoot.appendingPathComponent("empty-canvas", isDirectory: true)
            try FileManager.default.createDirectory(at: emptyCanvasDir, withIntermediateDirectories: true)
            let schemeHandler = SmartDesktopSchemeHandler(rootDirectory: emptyCanvasDir, assetsRootDirectory: tempRoot)
            let verifier = OffscreenVisualVerifier(schemeHandler: schemeHandler)
            defer { verifier.teardown() }
            let webView = WKWebView(frame: .zero)
            let navError = NSError(
                domain: AppUITestConstants.covCoreUnknownErrorDomain,
                code: AppUITestConstants.covCoreUnknownErrorCode
            )
            verifier.webView(webView, didFail: nil, withError: navError)
            verifier.webView(webView, didFailProvisionalNavigation: nil, withError: navError)
            verifier.webViewWebContentProcessDidTerminate(webView)
            verifier.handleBridgeScriptMessage("invalid-json")
            verifier.invalidateBackdropCache()
            let collapsed = OffscreenVisualVerifier.clampedWidgetCropRect(
                from: CGRect(x: 10, y: 10, width: 1, height: 1),
                viewportWidth: AppUITestConstants.covCoreBadCropViewportWidth,
                viewportHeight: AppUITestConstants.covCoreBadCropViewportHeight,
                padding: AppUITestConstants.covCoreCropPadding
            )
            #expect(collapsed == nil)
            let nanRect = OffscreenVisualVerifier.clampedWidgetCropRect(
                from: CGRect(x: CGFloat.nan, y: 10, width: 100, height: 100),
                viewportWidth: AppUITestConstants.covCoreBadCropViewportWidth,
                viewportHeight: AppUITestConstants.covCoreBadCropViewportHeight,
                padding: AppUITestConstants.covCoreCropPadding
            )
            #expect(nanRect == nil)
            let clamped = OffscreenVisualVerifier.clampedWidgetCropRect(
                from: CGRect(x: 0, y: 0, width: 200, height: 120),
                viewportWidth: AppUITestConstants.covCoreBadCropViewportWidth,
                viewportHeight: AppUITestConstants.covCoreBadCropViewportHeight,
                padding: AppUITestConstants.covCoreCropPadding
            )
            #expect(clamped?.origin == .zero)
            #expect(clamped?.width == 216)
            let pngData = try CoverageCoreSupport.makePNGData(width: 64, height: 64)
            let pngURL = tempRoot.appendingPathComponent("thumb.png")
            try pngData.write(to: pngURL)
            let thumbFromData = OffscreenVisualVerifier.encodeWallpaperThumbnailJPEG(
                fromData: pngData,
                appearance: .dark
            )
            #expect((thumbFromData?.count ?? 0) >= AppUITestConstants.covCoreExpectedMinWallpaperAspectBytes)
            let thumbFromURL = OffscreenVisualVerifier.encodeWallpaperThumbnailJPEG(
                fromURL: pngURL,
                appearance: .light
            )
            #expect((thumbFromURL?.count ?? 0) >= AppUITestConstants.covCoreExpectedMinWallpaperAspectBytes)
            let badThumb = OffscreenVisualVerifier.encodeWallpaperThumbnailJPEG(
                fromData: Data("corrupt".utf8),
                appearance: .dark
            )
            #expect(badThumb == nil)
            let missingURLThumb = OffscreenVisualVerifier.encodeWallpaperThumbnailJPEG(
                fromURL: tempRoot.appendingPathComponent("missing.png"),
                appearance: .dark
            )
            #expect(missingURLThumb == nil)
            let vibrantTheme = ThemeState(
                appearance: .dark,
                accentColor: CoreConstants.defaultDarkAccentHex,
                wallpaperTone: .vibrant,
                wallpaperLuminance: 0.5,
                reducedTransparency: false,
                reducedMotion: false
            )
            let vibrantGradient = verifier.wallpaperGradient(for: vibrantTheme)
            #expect(vibrantGradient == AppConstants.offscreenWallpaperVibrantGradient)
            let withProvider = OffscreenVisualVerifier(
                schemeHandler: schemeHandler,
                wallpaperImageDataProvider: { pngData }
            )
            defer { withProvider.teardown() }
            let uri = await withProvider.loadOffscreenWallpaperDataURI(appearance: .dark)
            #expect(uri?.hasPrefix(AppConstants.offscreenWallpaperJPEGDataURIPrefix) == true)
            let withNilProvider = OffscreenVisualVerifier(
                schemeHandler: schemeHandler,
                wallpaperImageDataProvider: { nil }
            )
            defer { withNilProvider.teardown() }
            let nilUri = await withNilProvider.loadOffscreenWallpaperDataURI(appearance: .dark)
            #expect(nilUri == nil)
        }
    }
}

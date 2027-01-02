// 验证原生玻璃背板复用、非聚焦活跃液态玻璃外观与动态壁纸多帧采样。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import QuartzCore
import SmartDesktopApp
import SmartDesktopCore
import Testing
import UniformTypeIdentifiers

/// 覆盖原生玻璃背板池生命周期管理与动态壁纸多帧代表帧挑选的测试套件。
@Suite(.serialized)
@MainActor
struct NativeGlassAndWallpaperTests {
    /// 验证按热区标识复用同一原生玻璃视图实例、AppKit Y 坐标翻转及清理失效热区。
    @Test
    func nativeGlassBackdropReusesViewsAndFlipsCoordinates() throws {
        let backdrop = NativeGlassBackdropView(
            frame: NSRect(
                x: 0,
                y: 0,
                width: AppUITestConstants.glassContainerWidth,
                height: AppUITestConstants.glassContainerHeight
            )
        )
        let initialWidget = HitRegion(
            x: AppUITestConstants.hitRegionX,
            y: AppUITestConstants.hitRegionY,
            width: AppUITestConstants.hitRegionWidth,
            height: AppUITestConstants.hitRegionHeight,
            id: AppUITestConstants.glassWidgetId,
            cornerRadius: AppUITestConstants.glassWidgetCornerRadius,
            glassStyle: .clear
        )
        let menuRegion = HitRegion(
            x: AppUITestConstants.glassMovedX,
            y: AppUITestConstants.glassMovedY,
            width: AppUITestConstants.hitRegionWidth,
            height: AppUITestConstants.hitRegionHeight,
            id: AppUITestConstants.glassMenuId,
            cornerRadius: AppUITestConstants.glassMenuCornerRadius,
            glassStyle: .regular
        )

        backdrop.updateRegions([initialWidget, menuRegion])
        #expect(backdrop.activeGlassSurfaceCount == 2)
        #expect(backdrop.activeGlassSurfaceIds == [AppUITestConstants.glassWidgetId, AppUITestConstants.glassMenuId])
        let widgetView = try #require(backdrop.glassSurfaceView(forKey: AppUITestConstants.glassWidgetId))
        #expect(widgetView.frame.origin.x == CGFloat(AppUITestConstants.hitRegionX))
        #expect(widgetView.frame.origin.y == AppUITestConstants.glassExpectedFlippedY)
        #expect(backdrop.hitTest(NSPoint(x: AppUITestConstants.hitRegionX, y: AppUITestConstants.glassExpectedFlippedY)) == nil)

        let movedWidget = HitRegion(
            x: AppUITestConstants.glassMovedX,
            y: AppUITestConstants.glassMovedY,
            width: AppUITestConstants.hitRegionWidth,
            height: AppUITestConstants.hitRegionHeight,
            id: AppUITestConstants.glassWidgetId,
            cornerRadius: AppUITestConstants.glassWidgetCornerRadius,
            glassStyle: .regular
        )
        backdrop.updateRegions([movedWidget])
        #expect(backdrop.activeGlassSurfaceCount == 1)
        #expect(backdrop.glassSurfaceView(forKey: AppUITestConstants.glassMenuId) == nil)
        let reusedView = try #require(backdrop.glassSurfaceView(forKey: AppUITestConstants.glassWidgetId))
        #expect(reusedView === widgetView)
        #expect(reusedView.frame.origin.x == CGFloat(AppUITestConstants.glassMovedX))
        #expect(reusedView.frame.origin.y == AppUITestConstants.glassExpectedMovedFlippedY)
    }

    /// 验证 none 风格、缺省风格不挂载玻璃视图、圆角钳制与降低透明度隐藏恢复逻辑。
    @Test
    func nativeGlassBackdropSkipsNonGlassRegionsAndHonorsReducedTransparency() {
        let backdrop = NativeGlassBackdropView(
            frame: NSRect(
                x: 0,
                y: 0,
                width: AppUITestConstants.glassContainerWidth,
                height: AppUITestConstants.glassContainerHeight
            )
        )
        let noneRegion = HitRegion(
            x: 0,
            y: 0,
            width: AppUITestConstants.hitRegionWidth,
            height: AppUITestConstants.hitRegionHeight,
            id: AppUITestConstants.glassNoneId,
            cornerRadius: 0,
            glassStyle: HitRegionGlassStyle.none
        )
        let legacyRegion = HitRegion(
            x: AppUITestConstants.hitRegionX,
            y: AppUITestConstants.hitRegionY,
            width: AppUITestConstants.hitRegionWidth,
            height: AppUITestConstants.hitRegionHeight
        )
        let pillRegion = HitRegion(
            x: AppUITestConstants.glassMovedX,
            y: AppUITestConstants.hitRegionY,
            width: AppUITestConstants.glassPillWidth,
            height: AppUITestConstants.glassPillHeight,
            id: AppUITestConstants.glassPillId,
            cornerRadius: AppUITestConstants.glassPillRequestedRadius,
            glassStyle: .regular
        )

        backdrop.updateRegions([noneRegion, legacyRegion, pillRegion])
        #expect(backdrop.activeGlassSurfaceCount == 1)
        #expect(backdrop.activeGlassSurfaceIds == [AppUITestConstants.glassPillId])
        #expect(backdrop.glassSurfaceView(forKey: AppUITestConstants.glassNoneId) == nil)

        let pillFrame = NativeGlassBackdropView.appKitFrame(
            for: pillRegion,
            containerHeight: AppUITestConstants.glassContainerHeight
        )
        #expect(
            NativeGlassBackdropView.clampedCornerRadius(for: pillRegion, frame: pillFrame)
                == AppUITestConstants.glassExpectedPillClampedRadius
        )
        #expect(
            NativeGlassBackdropView.clampedCornerRadius(for: legacyRegion, frame: pillFrame)
                == AppUITestConstants.glassExpectedPillClampedRadius
        )

        backdrop.setReducedTransparency(true)
        #expect(backdrop.isReducedTransparency == true)
        #expect(backdrop.isHidden == true)

        backdrop.setReducedTransparency(false)
        #expect(backdrop.isReducedTransparency == false)
        #expect(backdrop.isHidden == false)
        #expect(backdrop.activeGlassSurfaceCount == 1)
    }

    /// 验证 effectiveFrame 在桌面悬浮态对称外扩 1.02 倍且拖拽、减动或未悬浮时严格保持基础矩形。
    @Test
    func nativeGlassEffectiveFrameExpandsSymmetricallyOnlyWhenDesktopHovered() {
        let tolerance = AppUITestConstants.glassGeometryTolerance
        let height = AppUITestConstants.glassContainerHeight
        let hoveredRegion = makeSampleWidgetRegion(tintColor: nil, isHovered: true)
        let baseFrame = NativeGlassBackdropView.appKitFrame(for: hoveredRegion, containerHeight: height)
        let scaledFrame = NativeGlassBackdropView.effectiveFrame(
            for: hoveredRegion,
            containerHeight: height,
            isDragging: false,
            isReducedMotion: false
        )
        #expect(abs(scaledFrame.width - baseFrame.width * AppUITestConstants.glassHoverScaleFactor) <= tolerance)
        #expect(abs(scaledFrame.height - baseFrame.height * AppUITestConstants.glassHoverScaleFactor) <= tolerance)
        #expect(abs(scaledFrame.midX - baseFrame.midX) <= tolerance)
        #expect(abs(scaledFrame.midY - baseFrame.midY) <= tolerance)

        let unscaledCases: [(HitRegion, Bool, Bool)] = [
            (hoveredRegion, true, false),
            (hoveredRegion, false, true),
            (makeSampleWidgetRegion(tintColor: nil, isHovered: false), false, false),
            (makeSampleWidgetRegion(tintColor: nil, isHovered: nil), false, false),
        ]
        for (region, isDragging, isReducedMotion) in unscaledCases {
            let actual = NativeGlassBackdropView.effectiveFrame(
                for: region,
                containerHeight: height,
                isDragging: isDragging,
                isReducedMotion: isReducedMotion
            )
            #expect(actual == baseFrame)
        }
    }

    /// 验证 tintedColor 明暗透明度解析、nil 清除着色与 updateThemeState 复用玻璃视图实例。
    @Test
    func nativeGlassTintedColorAndUpdateThemeStateReuseSurfaceViews() throws {
        let tolerance = AppUITestConstants.glassGeometryTolerance
        let lightTint = try #require(
            NativeGlassBackdropView.tintedColor(from: AppUITestConstants.glassTintSampleHex, appearance: .light)
        )
        let darkTint = try #require(
            NativeGlassBackdropView.tintedColor(from: AppUITestConstants.glassTintSampleHex, appearance: .dark)
        )
        #expect(abs(lightTint.alphaComponent - AppUITestConstants.glassExpectedLightTintAlpha) <= tolerance)
        #expect(abs(darkTint.alphaComponent - AppUITestConstants.glassExpectedDarkTintAlpha) <= tolerance)
        #expect(abs(lightTint.redComponent - AppUITestConstants.glassTintExpectedRed) <= tolerance)
        #expect(abs(lightTint.greenComponent - AppUITestConstants.glassTintExpectedGreen) <= tolerance)
        #expect(abs(lightTint.blueComponent - AppUITestConstants.glassTintExpectedBlue) <= tolerance)
        #expect(NativeGlassBackdropView.tintedColor(from: nil, appearance: .dark) == nil)
        #expect(NativeGlassBackdropView.tintedColor(from: AppUITestConstants.glassTintInvalidHex, appearance: .light) == nil)

        try verifyBackdropThemeStateReuseAndTintClearing()
    }

    /// 核验主题明暗与减动效切换期间复用已有原生玻璃视图实例，且移除微染色后清空着色。
    private func verifyBackdropThemeStateReuseAndTintClearing() throws {
        let tolerance = AppUITestConstants.glassGeometryTolerance
        let backdrop = NativeGlassBackdropView(
            frame: NSRect(
                x: 0,
                y: 0,
                width: AppUITestConstants.glassContainerWidth,
                height: AppUITestConstants.glassContainerHeight
            )
        )
        let tintedRegion = makeSampleWidgetRegion(tintColor: AppUITestConstants.glassTintSampleHex, isHovered: true)
        let baseFrame = NativeGlassBackdropView.appKitFrame(
            for: tintedRegion,
            containerHeight: AppUITestConstants.glassContainerHeight
        )
        backdrop.updateThemeState(ThemeState.defaultDark)
        backdrop.updateRegions([tintedRegion])
        let initialView = try #require(backdrop.glassSurfaceView(forKey: AppUITestConstants.glassWidgetId))
        let darkAlpha = try #require(resolvedSurfaceTintAlpha(for: initialView))
        #expect(abs(darkAlpha - AppUITestConstants.glassExpectedDarkTintAlpha) <= tolerance)
        #expect(abs(initialView.frame.width - baseFrame.width * AppUITestConstants.glassHoverScaleFactor) <= tolerance)

        backdrop.updateThemeState(
            ThemeState(
                appearance: .light,
                accentColor: AppUITestConstants.expectedAccentHex,
                wallpaperTone: .light,
                wallpaperLuminance: AppUITestConstants.lightLuminanceSample,
                reducedTransparency: false,
                reducedMotion: true
            )
        )
        let reusedView = try #require(backdrop.glassSurfaceView(forKey: AppUITestConstants.glassWidgetId))
        #expect(reusedView === initialView)
        #expect(backdrop.appearanceMode == .light)
        #expect(backdrop.isReducedMotion == true)
        #expect(reusedView.frame == baseFrame)
        let lightAlpha = try #require(resolvedSurfaceTintAlpha(for: reusedView))
        #expect(abs(lightAlpha - AppUITestConstants.glassExpectedLightTintAlpha) <= tolerance)

        backdrop.updateRegions([makeSampleWidgetRegion(tintColor: nil, isHovered: false)])
        let clearedView = try #require(backdrop.glassSurfaceView(forKey: AppUITestConstants.glassWidgetId))
        #expect(clearedView === initialView)
        #expect(resolvedSurfaceTintAlpha(for: clearedView) == nil)
    }

    /// 构造带指定微染色与悬浮标记的标准桌面小组件测试热区。
    private func makeSampleWidgetRegion(tintColor: String?, isHovered: Bool?) -> HitRegion {
        HitRegion(
            x: AppUITestConstants.hitRegionX,
            y: AppUITestConstants.hitRegionY,
            width: AppUITestConstants.hitRegionWidth,
            height: AppUITestConstants.hitRegionHeight,
            id: AppUITestConstants.glassWidgetId,
            cornerRadius: AppUITestConstants.glassWidgetCornerRadius,
            glassStyle: .clear,
            tintColor: tintColor,
            isHovered: isHovered
        )
    }

    /// 读取原生 NSGlassEffectView 或降级 NSVisualEffectView 当前应用的微染透明度。
    private func resolvedSurfaceTintAlpha(for view: NSView) -> CGFloat? {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *), let glassView = view as? NSGlassEffectView {
                return glassView.tintColor?.alphaComponent
            }
        #endif
        if let effectView = view as? NSVisualEffectView,
           let cgColor = effectView.layer?.backgroundColor {
            return cgColor.alpha
        }
        return nil
    }

    /// 验证桌面态 DesktopCanvasWindow 在禁止聚焦时保持活跃玻璃契约，且普通 NSWindow 未覆写该语义。
    @Test
    func desktopCanvasWindowKeepsActiveGlassAppearanceContract() {
        _ = NSApplication.shared
        let frame = NSRect(
            origin: .zero,
            size: NSSize(width: AppUITestConstants.glassContainerWidth, height: AppUITestConstants.glassContainerHeight)
        )
        let desktopWindow = DesktopCanvasWindow(contentRect: frame)
        let plainWindow = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        let selector = NSSelectorFromString(AppUITestConstants.activeGlassSelectorName)

        #expect(desktopWindow.allowsKeyFocus == false)
        #expect(desktopWindow.canBecomeKey == false)
        #expect(desktopWindow.canBecomeMain == false)
        #expect(desktopWindow.keepsActiveGlassAppearance == true)
        #expect(desktopWindow.responds(to: selector) == true)
        #expect(activeAppearanceIgnoringKeyFocus(for: desktopWindow) == true)
        let plainFlag = activeAppearanceIgnoringKeyFocus(for: plainWindow)
        #expect(plainFlag == (plainWindow.responds(to: selector) ? false : nil))
    }

    /// 通过 Objective-C 选择器安全查询窗口是否忽略焦点维持活跃外观。
    private func activeAppearanceIgnoringKeyFocus(for window: NSWindow) -> Bool? {
        let selector = NSSelectorFromString(AppUITestConstants.activeGlassSelectorName)
        guard window.responds(to: selector) else {
            return nil
        }
        return window.value(forKey: AppUITestConstants.activeGlassSelectorName) as? Bool
    }

    #if compiler(>=6.2)
        /// 验证 macOS 26+ 非激活桌面窗口在挂载及失活通知后仍维持活跃液态玻璃折射参数。
        @Test
        func desktopCanvasWindowPreservesActiveGlassRefractionWhenInactive() throws {
            guard #available(macOS 26.0, *), hasActiveConsoleDisplaySession() else {
                return
            }
            _ = NSApplication.shared
            let controller = DesktopWindowController(contentView: NSView())
            controller.window.animationBehavior = .none
            defer {
                controller.stopMonitoring()
                CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
            }

            controller.showInitialDesktop()
            controller.updateHitRegions([makeSampleWidgetRegion(tintColor: nil, isHovered: false)], isDragging: false)
            controller.window.orderFront(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(AppUITestConstants.glassRunLoopPumpSeconds))

            let glassView = try #require(
                controller.glassBackdropView.glassSurfaceView(forKey: AppUITestConstants.glassWidgetId)
                    as? NSGlassEffectView
            )
            #expect(controller.window.isKeyWindow == false)
            try assertActiveGlassBackgroundFilter(in: glassView)

            NotificationCenter.default.post(
                name: NSApplication.didResignActiveNotification,
                object: NSApplication.shared
            )
            invokeVoidSelector(AppUITestConstants.windowChangedKeyStateSelectorName, on: glassView)
            RunLoop.main.run(until: Date().addingTimeInterval(AppUITestConstants.glassRunLoopPumpSeconds))

            #expect(controller.window.isKeyWindow == false)
            try assertActiveGlassBackgroundFilter(in: glassView)
        }

        /// 检测当前进程是否处于非 CI 且存在活跃控制台图形会话的本地显示器环境。
        private func hasActiveConsoleDisplaySession() -> Bool {
            guard ProcessInfo.processInfo.environment[AppUITestConstants.ciEnvironmentKey] == nil else {
                return false
            }
            let session = CGSessionCopyCurrentDictionary() as? [String: Any]
            return session?[kCGSessionOnConsoleKey as String] as? Bool == true
        }

        /// 安全触发目标对象上的无参数无返回值 Objective-C 选择器。
        private func invokeVoidSelector(_ selectorName: String, on target: NSObject) {
            let selector = NSSelectorFromString(selectorName)
            guard target.responds(to: selector) else {
                return
            }
            let implementation = target.method(for: selector)
            let function = unsafeBitCast(implementation, to: (@convention(c) (AnyObject, Selector) -> Void).self)
            function(target, selector)
        }

        /// 断言原生玻璃视图内部 CABackdropLayer 的 glassBackground 滤镜处于活跃清透折射状态。
        private func assertActiveGlassBackgroundFilter(in glassView: NSView) throws {
            let rootLayer = try #require(glassView.layer)
            let filter = try #require(findGlassBackgroundFilter(in: rootLayer))
            let outerRefraction = try #require(
                filter.value(forKey: AppUITestConstants.glassOuterRefractionKey) as? Double
            )
            let blurRadius = try #require(filter.value(forKey: AppUITestConstants.glassBlurRadiusKey) as? Double)
            #expect(outerRefraction > 0)
            #expect(blurRadius >= 0)
            #expect(blurRadius < AppUITestConstants.glassActiveMaxBlurRadius)
        }

        /// 递归检索图层子树中 CABackdropLayer 上挂载的 glassBackground 滤镜对象。
        private func findGlassBackgroundFilter(in layer: CALayer) -> NSObject? {
            if NSStringFromClass(type(of: layer)) == AppUITestConstants.glassBackdropLayerClassName,
               let match = ((layer.filters as? [NSObject]) ?? []).first(where: {
                   ($0.value(forKey: AppUITestConstants.glassFilterNameKey) as? String)
                       == AppUITestConstants.glassBackgroundFilterName
               }) {
                return match
            }
            return (layer.sublayers ?? []).lazy.compactMap { findGlassBackgroundFilter(in: $0) }.first
        }
    #endif

    /// 验证 AppearanceMonitor 多帧动态壁纸选择逻辑对亮色选最亮帧、对暗色选最暗帧。
    @Test
    func appearanceMonitorSelectsRepresentativeDynamicWallpaperFrame() throws {
        let samples = [
            WallpaperSample(tone: .dark, luminance: AppUITestConstants.dynamicDarkFrameLuminance),
            WallpaperSample(tone: .vibrant, luminance: AppUITestConstants.dynamicMidFrameLuminance),
            WallpaperSample(tone: .light, luminance: AppUITestConstants.dynamicLightFrameLuminance),
        ]
        #expect(
            AppearanceMonitor.selectRepresentativeSample(from: samples, appearance: .light)?.luminance
                == AppUITestConstants.dynamicLightFrameLuminance
        )
        #expect(
            AppearanceMonitor.selectRepresentativeSample(from: samples, appearance: .dark)?.luminance
                == AppUITestConstants.dynamicDarkFrameLuminance
        )
        #expect(AppearanceMonitor.selectRepresentativeSample(from: [], appearance: .dark) == nil)

        let source = try makeMultiFrameWallpaperImageSource()
        let lightSample = try #require(AppearanceMonitor.sampleWallpaper(from: source, appearance: .light))
        let darkSample = try #require(AppearanceMonitor.sampleWallpaper(from: source, appearance: .dark))
        #expect(lightSample.tone == .light)
        #expect(lightSample.luminance > AppUITestConstants.dynamicMultiFrameThresholdMid)
        #expect(darkSample.tone == .dark)
        #expect(darkSample.luminance < AppUITestConstants.dynamicMultiFrameThresholdMid)
    }

    /// 构造包含一帧纯暗图与一帧纯亮图的内存多帧 TIFF 图像源用于验证动态壁纸采样。
    private func makeMultiFrameWallpaperImageSource() throws -> CGImageSource {
        let darkFrame = try makeSolidCGImage(channelValue: AppUITestConstants.dynamicDarkByte)
        let lightFrame = try makeSolidCGImage(channelValue: AppUITestConstants.dynamicLightByte)
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, UTType.tiff.identifier as CFString, 2, nil)
        )
        CGImageDestinationAddImage(destination, darkFrame, nil)
        CGImageDestinationAddImage(destination, lightFrame, nil)
        #expect(CGImageDestinationFinalize(destination))
        return try #require(CGImageSourceCreateWithData(data, nil))
    }

    /// 生成指定灰度通道值的 8 位 sRGB 纯色测试位图。
    private func makeSolidCGImage(channelValue: UInt8) throws -> CGImage {
        let side = AppUITestConstants.dynamicImageSidePx
        let bytesPerRow = side * AppConstants.bytesPerPixelRGBA
        var pixels = [UInt8](repeating: channelValue, count: side * bytesPerRow)
        for pixelIndex in 0 ..< (side * side) {
            pixels[pixelIndex * AppConstants.bytesPerPixelRGBA + 3] = UInt8.max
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
        return try #require(context.makeImage())
    }
}

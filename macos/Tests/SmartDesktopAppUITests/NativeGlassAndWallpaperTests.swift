// 验证 NativeGlassBackdropView 视图复用坐标翻转无障碍隐藏以及 AppearanceMonitor 多帧壁纸采样。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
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

// 验证桌面图像无翻转合成、单组件桌面坐标留白映射、壁纸等比铺满裁剪与双帧动态壁纸代表帧挑选。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SmartDesktopApp
import SmartDesktopCore
import Testing
import UniformTypeIdentifiers

/// 覆盖离屏画布与桌面图像合成、坐标映射、等比铺满裁剪及动态壁纸代表帧解码的测试套件。
@Suite
struct DesktopBackdropImagingTests {
    /// 验证 compositeCanvasImage 无上下翻转地保留顶栏红、画布绿黄与底栏蓝，非法矩形返回空值。
    @Test
    func compositeCanvasImagePreservesTopLeftOrientationWithoutVerticalFlip() throws {
        let desktop = try makeBandedTestImage(
            width: AppUITestConstants.compositeDesktopWidth,
            height: AppUITestConstants.compositeDesktopHeight,
            bands: [
                (0 ..< AppUITestConstants.compositeTopBandHeight, (255, 0, 0, 255)),
                (AppUITestConstants.compositeTopBandHeight ..< AppUITestConstants.compositeDockStartY, (30, 30, 30, 255)),
                (AppUITestConstants.compositeDockStartY ..< AppUITestConstants.compositeDesktopHeight, (0, 0, 255, 255)),
            ]
        )
        let canvas = try makeBandedTestImage(
            width: AppUITestConstants.compositeDesktopWidth,
            height: AppUITestConstants.compositeCanvasHeight,
            bands: [
                (0 ..< AppUITestConstants.compositeCanvasSplitY, (0, 255, 0, 255)),
                (AppUITestConstants.compositeCanvasSplitY ..< AppUITestConstants.compositeCanvasHeight, (255, 255, 0, 255)),
            ]
        )
        let canvasRect = CGRect(
            x: 0,
            y: AppUITestConstants.compositeTopBandHeight,
            width: AppUITestConstants.compositeDesktopWidth,
            height: AppUITestConstants.compositeCanvasHeight
        )
        let composited = try #require(
            OffscreenVisualVerifier.compositeCanvasImage(canvas, onto: desktop, canvasRectInDesktop: canvasRect)
        )
        let bitmap = NSBitmapImageRep(cgImage: composited)
        let x = AppUITestConstants.compositeSampleX
        try assertPixelDominant(bitmap: bitmap, x: x, y: AppUITestConstants.compositeTopSampleY, expect: (true, false, false))
        try assertPixelDominant(bitmap: bitmap, x: x, y: AppUITestConstants.compositeUpperCanvasSampleY, expect: (false, true, false))
        try assertPixelDominant(bitmap: bitmap, x: x, y: AppUITestConstants.compositeLowerCanvasSampleY, expect: (true, true, false))
        try assertPixelDominant(bitmap: bitmap, x: x, y: AppUITestConstants.compositeBottomSampleY, expect: (false, false, true))

        #expect(OffscreenVisualVerifier.compositeCanvasImage(canvas, onto: desktop, canvasRectInDesktop: .zero) == nil)
        let nanRect = CGRect(x: CGFloat.nan, y: 0, width: 100, height: 50)
        #expect(OffscreenVisualVerifier.compositeCanvasImage(canvas, onto: desktop, canvasRectInDesktop: nanRect) == nil)
    }

    /// 验证 mapWidgetRectToDesktop 按 48px 周边桌面留白准确平移、四角夹紧及坍塌与非有限数回退空值。
    @Test
    func mapWidgetRectToDesktopTranslatesPadsClampsAndRejectsInvalidInput() {
        let standardCanvas = makeDesktopCanvasRect(height: AppUITestConstants.mapCanvasHeightStandard)
        let interior = mapRectToStandardDesktop(
            CGRect(
                x: AppUITestConstants.mapInteriorWidgetX,
                y: AppUITestConstants.mapInteriorWidgetY,
                width: AppUITestConstants.mapInteriorWidgetW,
                height: AppUITestConstants.mapInteriorWidgetH
            ),
            canvasRect: standardCanvas
        )
        #expect(interior == CGRect(x: 252, y: 184, width: 416, height: 336))

        let topLeft = mapRectToStandardDesktop(
            CGRect(
                x: AppUITestConstants.mapTopLeftWidgetX,
                y: AppUITestConstants.mapTopLeftWidgetY,
                width: AppUITestConstants.mapCornerWidgetW,
                height: AppUITestConstants.mapTopLeftWidgetH
            ),
            canvasRect: standardCanvas
        )
        #expect(topLeft == CGRect(x: 0, y: 0, width: 358, height: 290))

        let tallCanvas = makeDesktopCanvasRect(height: AppUITestConstants.mapCanvasHeightTall)
        let bottomRight = mapRectToStandardDesktop(
            CGRect(
                x: AppUITestConstants.mapBottomRightWidgetX,
                y: AppUITestConstants.mapBottomRightWidgetY,
                width: AppUITestConstants.mapCornerWidgetW,
                height: AppUITestConstants.mapBottomRightWidgetH
            ),
            canvasRect: tallCanvas
        )
        #expect(bottomRight == CGRect(x: 1082, y: 644, width: 358, height: 256))

        let collapsed = CGRect(x: 20, y: 20, width: AppUITestConstants.cropCollapsedSizePx, height: 100)
        #expect(mapRectToStandardDesktop(collapsed, canvasRect: standardCanvas) == nil)
        let nanWidget = CGRect(x: CGFloat.nan, y: 20, width: 200, height: 100)
        #expect(mapRectToStandardDesktop(nanWidget, canvasRect: standardCanvas) == nil)
    }

    /// 验证负宽与负高矩形在合成、桌面坐标映射、图像裁剪与单组件夹紧入口均安全返回空值。
    @Test
    func negativeDimensionRectsAreRejectedByCompositeMapAndCrop() throws {
        let image = try makeBandedTestImage(
            width: AppUITestConstants.compositeDesktopWidth,
            height: AppUITestConstants.compositeDesktopHeight,
            bands: [(0 ..< AppUITestConstants.compositeDesktopHeight, (255, 0, 0, 255))]
        )
        let negativeWidth = CGRect(x: 20, y: 20, width: -100, height: 50)
        let negativeHeight = CGRect(x: 20, y: 20, width: 100, height: -50)
        let standardCanvas = makeDesktopCanvasRect(height: AppUITestConstants.mapCanvasHeightStandard)

        #expect(OffscreenVisualVerifier.compositeCanvasImage(image, onto: image, canvasRectInDesktop: negativeWidth) == nil)
        #expect(OffscreenVisualVerifier.compositeCanvasImage(image, onto: image, canvasRectInDesktop: negativeHeight) == nil)
        #expect(mapRectToStandardDesktop(negativeWidth, canvasRect: standardCanvas) == nil)
        #expect(mapRectToStandardDesktop(negativeHeight, canvasRect: standardCanvas) == nil)
        #expect(OffscreenVisualVerifier.cropCGImage(image, to: negativeWidth) == nil)
        #expect(OffscreenVisualVerifier.cropCGImage(image, to: negativeHeight) == nil)
        #expect(
            OffscreenVisualVerifier.clampedWidgetCropRect(
                from: negativeWidth,
                viewportWidth: AppUITestConstants.mapDesktopWidth,
                viewportHeight: AppUITestConstants.mapDesktopHeight,
                padding: AppConstants.offscreenDesktopWidgetContextPaddingPx
            ) == nil
        )
    }

    /// 构造标准 1440px 宽与指定高度的画布顶左坐标矩形。
    private func makeDesktopCanvasRect(height: CGFloat) -> CGRect {
        CGRect(
            x: 0,
            y: AppUITestConstants.mapCanvasTopY,
            width: AppUITestConstants.mapDesktopWidth,
            height: height
        )
    }

    /// 使用基准 1440x900 整桌尺寸调用 OffscreenVisualVerifier.mapWidgetRectToDesktop。
    private func mapRectToStandardDesktop(_ widgetRect: CGRect, canvasRect: CGRect) -> CGRect? {
        OffscreenVisualVerifier.mapWidgetRectToDesktop(
            widgetRect,
            canvasRectInDesktop: canvasRect,
            desktopSize: CGSize(
                width: AppUITestConstants.mapDesktopWidth,
                height: AppUITestConstants.mapDesktopHeight
            )
        )
    }

    /// 验证 aspectFillImage 对宽图填窄画幅与竖图填横画幅均居中裁剪无拉伸，且非法尺寸返回空值。
    @Test
    func aspectFillImageCenterCropsWideAndTallSourcesAndRejectsInvalidTargetSize() throws {
        let target = CGSize(
            width: AppUITestConstants.aspectTargetSidePx,
            height: AppUITestConstants.aspectTargetSidePx
        )
        let wideSource = try makeHorizontalStripedImage(
            width: AppUITestConstants.aspectLongSidePx,
            height: AppUITestConstants.aspectShortSidePx
        )
        let wideFilled = try #require(SystemDesktopBackdropCapturer.aspectFillImage(wideSource, targetSize: target))
        #expect(wideFilled.width == AppUITestConstants.aspectTargetSidePx)
        #expect(wideFilled.height == AppUITestConstants.aspectTargetSidePx)
        let wideBitmap = NSBitmapImageRep(cgImage: wideFilled)
        let mid = AppUITestConstants.aspectCenterSamplePx
        try assertPixelDominant(bitmap: wideBitmap, x: AppUITestConstants.aspectEdgeSamplePx, y: mid, expect: (false, true, false))
        try assertPixelDominant(bitmap: wideBitmap, x: mid, y: mid, expect: (false, true, false))
        try assertPixelDominant(bitmap: wideBitmap, x: AppUITestConstants.aspectFarEdgeSamplePx, y: mid, expect: (false, true, false))

        let tallSource = try makeBandedTestImage(
            width: AppUITestConstants.aspectShortSidePx,
            height: AppUITestConstants.aspectLongSidePx,
            bands: [
                (0 ..< 50, (255, 0, 0, 255)),
                (50 ..< 150, (0, 255, 0, 255)),
                (150 ..< 200, (0, 0, 255, 255)),
            ]
        )
        let tallFilled = try #require(SystemDesktopBackdropCapturer.aspectFillImage(tallSource, targetSize: target))
        #expect(tallFilled.width == AppUITestConstants.aspectTargetSidePx)
        #expect(tallFilled.height == AppUITestConstants.aspectTargetSidePx)
        let tallBitmap = NSBitmapImageRep(cgImage: tallFilled)
        try assertPixelDominant(bitmap: tallBitmap, x: mid, y: AppUITestConstants.aspectEdgeSamplePx, expect: (false, true, false))
        try assertPixelDominant(bitmap: tallBitmap, x: mid, y: mid, expect: (false, true, false))
        try assertPixelDominant(bitmap: tallBitmap, x: mid, y: AppUITestConstants.aspectFarEdgeSamplePx, expect: (false, true, false))

        #expect(SystemDesktopBackdropCapturer.aspectFillImage(wideSource, targetSize: .zero) == nil)
        #expect(SystemDesktopBackdropCapturer.aspectFillImage(wideSource, targetSize: CGSize(width: -10, height: 100)) == nil)
        #expect(SystemDesktopBackdropCapturer.aspectFillImage(wideSource, targetSize: CGSize(width: CGFloat.nan, height: 100)) == nil)
    }

    /// 验证 AppearanceMonitor.representativeFrameImage 对双帧动态壁纸暗外观选暗帧、亮外观选亮帧。
    @Test
    func appearanceMonitorRepresentativeFrameImageSelectsDarkAndLightFrames() throws {
        let source = try makeDualFrameTIFFSource()
        let darkFrame = try #require(
            AppearanceMonitor.representativeFrameImage(
                from: source,
                appearance: .dark,
                maxPixelSize: AppUITestConstants.repFrameMaxPixelSize
            )
        )
        let lightFrame = try #require(
            AppearanceMonitor.representativeFrameImage(
                from: source,
                appearance: .light,
                maxPixelSize: AppUITestConstants.repFrameMaxPixelSize
            )
        )
        let darkSample = try #require(AppearanceMonitor.sampleWallpaper(from: darkFrame))
        let lightSample = try #require(AppearanceMonitor.sampleWallpaper(from: lightFrame))
        #expect(darkSample.luminance < AppUITestConstants.dynamicMultiFrameThresholdMid)
        #expect(lightSample.luminance > AppUITestConstants.dynamicMultiFrameThresholdMid)
        #expect(AppearanceMonitor.representativeFrameImage(from: source, appearance: .dark, maxPixelSize: 0) == nil)
    }

    /// 按顶左坐标行带颜色定义构造 8 位 sRGB 测试位图。
    private func makeBandedTestImage(
        width: Int,
        height: Int,
        bands: [(Range<Int>, (UInt8, UInt8, UInt8, UInt8))]
    ) throws -> CGImage {
        let bytesPerRow = width * AppConstants.bytesPerPixelRGBA
        var buffer = [UInt8](repeating: 0, count: height * bytesPerRow)
        for (rows, rgba) in bands {
            for y in rows where y >= 0 && y < height {
                for x in 0 ..< width {
                    let offset = y * bytesPerRow + x * AppConstants.bytesPerPixelRGBA
                    buffer[offset] = rgba.0
                    buffer[offset + 1] = rgba.1
                    buffer[offset + 2] = rgba.2
                    buffer[offset + 3] = rgba.3
                }
            }
        }
        return try makeCGImage(from: &buffer, width: width, height: height)
    }

    /// 构造左右红蓝、中部纯绿的水平三带测试位图以验证宽图居中铺满裁剪。
    private func makeHorizontalStripedImage(width: Int, height: Int) throws -> CGImage {
        let bytesPerRow = width * AppConstants.bytesPerPixelRGBA
        var buffer = [UInt8](repeating: 0, count: height * bytesPerRow)
        let quarter = width / 4
        let threeQuarter = width - quarter
        for y in 0 ..< height {
            for x in 0 ..< width {
                let offset = y * bytesPerRow + x * AppConstants.bytesPerPixelRGBA
                let rgb: (UInt8, UInt8, UInt8) = x < quarter
                    ? (255, 0, 0)
                    : (x < threeQuarter ? (0, 255, 0) : (0, 0, 255))
                buffer[offset] = rgb.0
                buffer[offset + 1] = rgb.1
                buffer[offset + 2] = rgb.2
                buffer[offset + 3] = UInt8.max
            }
        }
        return try makeCGImage(from: &buffer, width: width, height: height)
    }

    /// 从 RGBA8 像素缓冲区创建 sRGB 色彩空间的不可变 CGImage。
    private func makeCGImage(from buffer: inout [UInt8], width: Int, height: Int) throws -> CGImage {
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        return try buffer.withUnsafeMutableBytes { rawBuffer in
            let context = try #require(
                CGContext(
                    data: rawBuffer.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: AppConstants.bitsPerComponentRGBA,
                    bytesPerRow: width * AppConstants.bytesPerPixelRGBA,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo
                )
            )
            return try #require(context.makeImage())
        }
    }

    /// 构造包含一帧纯暗与一帧纯亮图像的内存双帧 TIFF 动态壁纸图像源。
    private func makeDualFrameTIFFSource() throws -> CGImageSource {
        let side = AppUITestConstants.dynamicImageSidePx
        let dark = try makeBandedTestImage(
            width: side,
            height: side,
            bands: [(0 ..< side, (AppUITestConstants.dynamicDarkByte, AppUITestConstants.dynamicDarkByte, AppUITestConstants.dynamicDarkByte, 255))]
        )
        let light = try makeBandedTestImage(
            width: side,
            height: side,
            bands: [(0 ..< side, (AppUITestConstants.dynamicLightByte, AppUITestConstants.dynamicLightByte, AppUITestConstants.dynamicLightByte, 255))]
        )
        let data = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(data, UTType.tiff.identifier as CFString, 2, nil))
        CGImageDestinationAddImage(dest, dark, nil)
        CGImageDestinationAddImage(dest, light, nil)
        #expect(CGImageDestinationFinalize(dest))
        return try #require(CGImageSourceCreateWithData(data, nil))
    }

    /// 断言位图指定顶左像素的红绿蓝三通道强弱符合预期主色组合。
    private func assertPixelDominant(
        bitmap: NSBitmapImageRep,
        x: Int,
        y: Int,
        expect: (red: Bool, green: Bool, blue: Bool)
    ) throws {
        let rgb = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        let high = AppUITestConstants.compositeColorHighThreshold
        let low = AppUITestConstants.compositeColorLowThreshold
        #expect(expect.red ? rgb.redComponent >= high : rgb.redComponent <= low)
        #expect(expect.green ? rgb.greenComponent >= high : rgb.greenComponent <= low)
        #expect(expect.blue ? rgb.blueComponent >= high : rgb.blueComponent <= low)
    }
}

// 提供多帧动态壁纸代表帧挑选、WCAG 相对亮度计算与强调色十六进制转换能力。
import AppKit
import CoreGraphics
import ImageIO
import SmartDesktopCore

/// 为 AppearanceMonitor 扩展无状态的壁纸采样、色度分类与颜色格式化静态方法。
public extension AppearanceMonitor {
    /// 根据 WCAG 相对亮度与平均饱和度将壁纸分类为深色、浅色或鲜艳档位。
    nonisolated static func classifyWallpaper(luminance: Double, averageSaturation: Double) -> WallpaperTone {
        if averageSaturation >= AppConstants.vibrantSaturationThreshold {
            return .vibrant
        }
        if luminance <= AppConstants.darkLuminanceThreshold {
            return .dark
        }
        if luminance >= AppConstants.lightLuminanceThreshold {
            return .light
        }
        return luminance < AppConstants.neutralLuminanceMidpoint ? .dark : .light
    }

    /// 计算单个 sRGB 像素的 WCAG 2.1 归一化相对亮度值。
    nonisolated static func relativeLuminance(red: Double, green: Double, blue: Double) -> Double {
        let linearR = linearizeSRGBChannel(red)
        let linearG = linearizeSRGBChannel(green)
        let linearB = linearizeSRGBChannel(blue)
        return AppConstants.wcagRedWeight * linearR
            + AppConstants.wcagGreenWeight * linearG
            + AppConstants.wcagBlueWeight * linearB
    }

    /// 从单帧或多帧动态壁纸图像源采样各帧并按外观模式挑选代表帧。
    nonisolated static func sampleWallpaper(
        from source: CGImageSource,
        appearance: AppearanceMode
    ) -> WallpaperSample? {
        let frameCount = min(CGImageSourceGetCount(source), AppConstants.maxDynamicWallpaperFrames)
        guard frameCount > 0 else {
            return nil
        }
        let samples = indexedWallpaperSamples(from: source, frameCount: frameCount).map(\.sample)
        return selectRepresentativeSample(from: samples, appearance: appearance)
    }

    /// 从单帧或多帧动态壁纸图像源按明暗外观挑选代表帧并解码为指定最大边长的 CGImage。
    nonisolated static func representativeFrameImage(
        from source: CGImageSource,
        appearance: AppearanceMode,
        maxPixelSize: Int
    ) -> CGImage? {
        let frameCount = min(CGImageSourceGetCount(source), AppConstants.maxDynamicWallpaperFrames)
        guard frameCount > 0, maxPixelSize > 0 else {
            return nil
        }
        let selectedIndex = selectRepresentativeFrameIndex(
            from: source,
            frameCount: frameCount,
            appearance: appearance
        )
        let decodeOptions: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, selectedIndex, decodeOptions as CFDictionary)
    }

    /// 在多帧动态壁纸中按明暗外观挑选代表帧的索引。
    private nonisolated static func selectRepresentativeFrameIndex(
        from source: CGImageSource,
        frameCount: Int,
        appearance: AppearanceMode
    ) -> Int {
        guard frameCount > 1 else {
            return 0
        }
        let indexedSamples = indexedWallpaperSamples(from: source, frameCount: frameCount)
        guard let chosen = selectRepresentativeSample(
            from: indexedSamples.map(\.sample),
            appearance: appearance
        ) else {
            return 0
        }
        return indexedSamples.first { $0.sample == chosen }?.index ?? 0
    }

    /// 遍历动态壁纸各帧并按统一采样尺寸提取索引化的壁纸色调与相对亮度列表。
    private nonisolated static func indexedWallpaperSamples(
        from source: CGImageSource,
        frameCount: Int
    ) -> [(index: Int, sample: WallpaperSample)] {
        let sampleOptions: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: AppConstants.wallpaperSampleSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        var indexedSamples: [(index: Int, sample: WallpaperSample)] = []
        indexedSamples.reserveCapacity(frameCount)
        for index in 0 ..< frameCount {
            if let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, index, sampleOptions as CFDictionary),
               let sample = sampleWallpaper(from: thumbnail) {
                indexedSamples.append((index, sample))
            }
        }
        return indexedSamples
    }

    /// 在多帧壁纸采样结果中按亮暗外观分别选择最高或最低亮度代表帧。
    nonisolated static func selectRepresentativeSample(
        from samples: [WallpaperSample],
        appearance: AppearanceMode
    ) -> WallpaperSample? {
        switch appearance {
        case .light:
            samples.max { $0.luminance < $1.luminance }
        case .dark:
            samples.min { $0.luminance < $1.luminance }
        }
    }

    /// 将位图缩放到采样尺寸并计算平均 WCAG 亮度与壁纸色调分类。
    nonisolated static func sampleWallpaper(from cgImage: CGImage) -> WallpaperSample? {
        let size = AppConstants.wallpaperSampleSize
        let totalPixels = size * size
        var buffer = [UInt8](repeating: 0, count: totalPixels * AppConstants.bytesPerPixelRGBA)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: &buffer,
                  width: size,
                  height: size,
                  bitsPerComponent: AppConstants.bitsPerComponentRGBA,
                  bytesPerRow: size * AppConstants.bytesPerPixelRGBA,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))
        return analyzeRGBABuffer(buffer, pixelCount: totalPixels)
    }

    /// 将系统强调色转换为 6 位大写 sRGB 十六进制颜色字符串。
    static func hexString(from color: NSColor, fallback: String) -> String {
        guard let rgb = color.usingColorSpace(.sRGB) else {
            return fallback
        }
        let red = clampColorByte(rgb.redComponent)
        let green = clampColorByte(rgb.greenComponent)
        let blue = clampColorByte(rgb.blueComponent)
        return String(format: AppConstants.hexColorFormat, red, green, blue)
    }

    /// 遍历 RGBA8 缓冲区汇总平均相对亮度与平均饱和度并生成壁纸采样结果。
    private nonisolated static func analyzeRGBABuffer(_ buffer: [UInt8], pixelCount: Int) -> WallpaperSample {
        var totalLuminance = 0.0
        var totalSaturation = 0.0
        for pixelIndex in 0 ..< pixelCount {
            let offset = pixelIndex * AppConstants.bytesPerPixelRGBA
            let red = Double(buffer[offset]) / AppConstants.rgbChannelMax
            let green = Double(buffer[offset + 1]) / AppConstants.rgbChannelMax
            let blue = Double(buffer[offset + 2]) / AppConstants.rgbChannelMax
            totalLuminance += relativeLuminance(red: red, green: green, blue: blue)
            let maxChannel = max(red, max(green, blue))
            let minChannel = min(red, min(green, blue))
            if maxChannel > 0 {
                totalSaturation += (maxChannel - minChannel) / maxChannel
            }
        }
        let avgLuminance = min(1.0, max(0.0, totalLuminance / Double(pixelCount)))
        let roundedLuminance = (avgLuminance * AppConstants.luminanceRoundingFactor).rounded()
            / AppConstants.luminanceRoundingFactor
        let avgSaturation = totalSaturation / Double(pixelCount)
        let tone = classifyWallpaper(luminance: roundedLuminance, averageSaturation: avgSaturation)
        return WallpaperSample(tone: tone, luminance: roundedLuminance)
    }

    /// 对单个归一化 sRGB 通道值执行线性光强转换。
    private nonisolated static func linearizeSRGBChannel(_ channel: Double) -> Double {
        if channel <= AppConstants.sRGBLinearThreshold {
            return channel / AppConstants.sRGBLinearDivisor
        }
        let normalized = (channel + AppConstants.sRGBGammaOffset) / AppConstants.sRGBGammaDivisor
        return pow(normalized, AppConstants.sRGBGammaExponent)
    }

    /// 将浮点颜色分量钳制并换算为 0 至 255 的无符号字节值。
    private static func clampColorByte(_ component: CGFloat) -> Int {
        Int((min(1.0, max(0.0, Double(component))) * AppConstants.rgbChannelMax).rounded())
    }
}

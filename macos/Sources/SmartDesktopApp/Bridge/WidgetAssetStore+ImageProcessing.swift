// 扩展 WidgetAssetStore 实现 CoreImage 预降采样模糊编码与主色及九十分位亮度提取。
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import SmartDesktopCore

/// 为 WidgetAssetStore 扩展离屏图像处理、WebP 与 PNG 编码及一次性光学元数据计算能力。
extension WidgetAssetStore {
    /// 将输入原始图像字节按方向元数据离屏降采样至目标长边像素的低清 CGImage。
    func downsampleToLowResCGImage(from data: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw SmartDesktopError.invalidParams("Unable to decode backdrop image data")
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: AppConstants.widgetAssetTargetMaxEdgePx,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw SmartDesktopError.invalidParams("Unable to downsample backdrop image")
        }
        return thumbnail
    }

    /// 对低清图像执行边缘钳制高斯模糊、编码落盘并一次性提取主色、平均亮度与高光九十分位亮度。
    func bakeAndPersistAsset(
        from lowResImage: CGImage,
        rawHash: String,
        blurRadiusPx: Double
    ) throws -> StoredWidgetBackdropAsset {
        let blurredImage = applyPrebakedBlur(to: lowResImage, radius: blurRadiusPx)
        let encoded = try encodePreferredBackdropFormat(from: blurredImage)
        let blurTag = Int(blurRadiusPx.rounded())
        let assetRef = "\(rawHash)\(AppConstants.widgetAssetBlurTokenSeparator)\(blurTag).\(encoded.fileExtension)"
        let destinationURL = storageDirectory.appendingPathComponent(assetRef)
        do {
            try encoded.data.write(to: destinationURL, options: .atomic)
        } catch {
            throw SmartDesktopError.actionFailed("Failed writing pre-baked backdrop asset: \(error.localizedDescription)")
        }
        let optical = extractOpticalMetadata(from: lowResImage)
        return StoredWidgetBackdropAsset(
            assetRef: assetRef,
            dominantColor: optical.dominantColor,
            avgLuminance: optical.avgLuminance,
            p90Luminance: optical.p90Luminance
        )
    }

    /// 优先将预模糊位图编码为高压缩比 WebP，系统不支持编码时无缝降级为 PNG。
    func encodePreferredBackdropFormat(from image: CGImage) throws -> (data: Data, fileExtension: String) {
        if Self.supportsWebPEncoding(), let webpData = encodeWebP(from: image) {
            return (webpData, CoreConstants.wallpaperWebPExtension)
        }
        let pngData = try encodePNG(from: image)
        return (pngData, CoreConstants.wallpaperPNGExtension)
    }

    /// 将位图编码为无损 PNG 字节数据。
    func encodePNG(from image: CGImage) throws -> Data {
        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            AppConstants.widgetAssetPNGUTI as CFString,
            1,
            nil
        ) else {
            throw SmartDesktopError.internalError("Failed creating PNG image destination")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw SmartDesktopError.internalError("Failed finalizing PNG backdrop asset")
        }
        return mutableData as Data
    }

    /// 查询当前系统 ImageIO 是否支持编码输出 WebP 图像。
    private static func supportsWebPEncoding() -> Bool {
        let types = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
        return types.contains(AppConstants.widgetAssetWebPUTI)
    }

    /// 将位图编码为有损 WebP 字节数据，编码器不可用时返回 nil 触发 PNG 降级。
    private func encodeWebP(from image: CGImage) -> Data? {
        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            AppConstants.widgetAssetWebPUTI as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: AppConstants.widgetAssetWebPQuality,
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return mutableData as Data
    }

    /// 使用 CIAffineClamp 与 CIGaussianBlur 离屏预烘焙边缘无黑边的模糊位图。
    private func applyPrebakedBlur(to image: CGImage, radius: Double) -> CGImage {
        guard radius > 0 else {
            return image
        }
        let input = CIImage(cgImage: image)
        let extent = input.extent
        let clamped: CIImage
        if let clampFilter = CIFilter(name: AppConstants.widgetAssetAffineClampFilter) {
            clampFilter.setValue(input, forKey: kCIInputImageKey)
            clampFilter.setValue(CGAffineTransform.identity, forKey: kCIInputTransformKey)
            clamped = clampFilter.outputImage ?? input
        } else {
            clamped = input.clampedToExtent()
        }
        guard let blurFilter = CIFilter(name: AppConstants.widgetAssetGaussianBlurFilter) else {
            return image
        }
        blurFilter.setValue(clamped, forKey: kCIInputImageKey)
        blurFilter.setValue(radius, forKey: kCIInputRadiusKey)
        guard let blurred = blurFilter.outputImage?.cropped(to: extent),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let rendered = ciContext.createCGImage(blurred, from: extent, format: .RGBA8, colorSpace: colorSpace)
        else {
            return image
        }
        return rendered
    }

    /// 一次性采样 64x64 位图并计算六位主色、平均相对亮度与九十分位高光亮度。
    func extractOpticalMetadata(from image: CGImage) -> BackdropOpticalMetadata {
        let size = AppConstants.widgetAssetAnalysisSampleSize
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
            return BackdropOpticalMetadata(
                dominantColor: AppConstants.widgetAssetFallbackDominantHex,
                avgLuminance: AppConstants.fallbackDarkLuminance,
                p90Luminance: AppConstants.fallbackDarkLuminance
            )
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        return analyzeSampledRGBABuffer(buffer, pixelCount: totalPixels)
    }

    /// 遍历采样 RGBA 缓冲区执行饱和度加权主色聚类与相对亮度分位统计。
    private func analyzeSampledRGBABuffer(_ buffer: [UInt8], pixelCount: Int) -> BackdropOpticalMetadata {
        let bins = AppConstants.widgetAssetQuantizeBinsPerChannel
        var buckets = [ColorQuantizeBucket](repeating: ColorQuantizeBucket(), count: bins * bins * bins)
        var luminances: [Double] = []
        luminances.reserveCapacity(pixelCount)
        var luminanceSum = 0.0
        for index in 0 ..< pixelCount {
            let offset = index * AppConstants.bytesPerPixelRGBA
            let r = Double(buffer[offset]) / AppConstants.rgbChannelMax
            let g = Double(buffer[offset + 1]) / AppConstants.rgbChannelMax
            let b = Double(buffer[offset + 2]) / AppConstants.rgbChannelMax
            let lum = AppearanceMonitor.relativeLuminance(red: r, green: g, blue: b)
            luminances.append(lum)
            luminanceSum += lum
            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let saturation = maxC > 0 ? (maxC - minC) / maxC : 0
            let weight = AppConstants.widgetAssetDominantBaseWeight + saturation
            let bucketIdx = quantizedBucketIndex(r: r, g: g, b: b, bins: bins)
            buckets[bucketIdx].add(r: r, g: g, b: b, weight: weight)
        }
        let dominantHex = resolveDominantHex(from: buckets)
        let avgLum = roundUnitLuminance(luminanceSum / Double(max(1, pixelCount)))
        luminances.sort()
        let p90Idx = min(
            max(0, luminances.count - 1),
            Int((Double(max(0, luminances.count - 1)) * AppConstants.widgetAssetP90Percentile).rounded())
        )
        let p90Lum = luminances.isEmpty ? avgLum : roundUnitLuminance(luminances[p90Idx])
        return BackdropOpticalMetadata(dominantColor: dominantHex, avgLuminance: avgLum, p90Luminance: p90Lum)
    }

    /// 计算归一化 RGB 通道值对应的三维量化主色桶一维索引。
    private func quantizedBucketIndex(r: Double, g: Double, b: Double, bins: Int) -> Int {
        let maxIdx = bins - 1
        let rBin = min(maxIdx, max(0, Int(r * Double(bins))))
        let gBin = min(maxIdx, max(0, Int(g * Double(bins))))
        let bBin = min(maxIdx, max(0, Int(b * Double(bins))))
        return (rBin * bins + gBin) * bins + bBin
    }

    /// 选取加权得分最高的主色桶并格式化为六位大写十六进制 sRGB 色值。
    private func resolveDominantHex(from buckets: [ColorQuantizeBucket]) -> String {
        guard let best = buckets.max(by: { $0.weightSum < $1.weightSum }), best.weightSum > 0 else {
            return AppConstants.widgetAssetFallbackDominantHex
        }
        let r = Int((min(1.0, max(0.0, best.rSum / best.weightSum)) * AppConstants.rgbChannelMax).rounded())
        let g = Int((min(1.0, max(0.0, best.gSum / best.weightSum)) * AppConstants.rgbChannelMax).rounded())
        let b = Int((min(1.0, max(0.0, best.bSum / best.weightSum)) * AppConstants.rgbChannelMax).rounded())
        return String(format: AppConstants.hexColorFormat, r, g, b)
    }

    /// 将相对亮度值钳制在 0 到 1 区间并保留三位小数。
    private func roundUnitLuminance(_ raw: Double) -> Double {
        let clamped = min(1.0, max(0.0, raw))
        return (clamped * AppConstants.luminanceRoundingFactor).rounded() / AppConstants.luminanceRoundingFactor
    }
}

/// 封装一次性提取完成的背景图主色、平均亮度与九十分位亮度结果。
struct BackdropOpticalMetadata {
    let dominantColor: String
    let avgLuminance: Double
    let p90Luminance: Double
}

/// 累计单个 RGB 量化色桶内的饱和度加权颜色分量。
private struct ColorQuantizeBucket {
    var rSum: Double = 0
    var gSum: Double = 0
    var bSum: Double = 0
    var weightSum: Double = 0

    /// 向当前色桶累加单个像素的加权三通道值。
    mutating func add(r: Double, g: Double, b: Double, weight: Double) {
        rSum += r * weight
        gSum += g * weight
        bSum += b * weight
        weightSum += weight
    }
}

// 扩展 OffscreenVisualVerifier 提供离屏画布与真实桌面合成、坐标映射、裁剪、缩放及编解码纯函数。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 为 OffscreenVisualVerifier 扩展与底层渲染无关的图像合成、裁剪与 PNG/JPEG 编码纯方法。
public extension OffscreenVisualVerifier {
    /// 将离屏画布位图按顶左坐标系的可见区矩形精确合成到真实整屏桌面背景位图上。
    nonisolated static func compositeCanvasImage(
        _ canvasImage: CGImage,
        onto desktopImage: CGImage,
        canvasRectInDesktop: CGRect
    ) -> CGImage? {
        let minDim = AppConstants.desktopBackdropMinDimensionPx
        let desktopW = desktopImage.width
        let desktopH = desktopImage.height
        guard desktopW > 0, desktopH > 0,
              canvasRectInDesktop.origin.x.isFinite, canvasRectInDesktop.origin.y.isFinite,
              canvasRectInDesktop.size.width.isFinite, canvasRectInDesktop.size.height.isFinite,
              canvasRectInDesktop.size.width >= minDim,
              canvasRectInDesktop.size.height >= minDim else {
            return nil
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let context = CGContext(
            data: nil,
            width: desktopW,
            height: desktopH,
            bitsPerComponent: AppConstants.bitsPerComponentRGBA,
            bytesPerRow: desktopW * AppConstants.bytesPerPixelRGBA,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(desktopImage, in: CGRect(x: 0, y: 0, width: desktopW, height: desktopH))
        let cgY = CGFloat(desktopH) - canvasRectInDesktop.maxY
        let targetRect = CGRect(
            x: canvasRectInDesktop.minX,
            y: cgY,
            width: canvasRectInDesktop.width,
            height: canvasRectInDesktop.height
        )
        context.draw(canvasImage, in: targetRect)
        return context.makeImage()
    }

    /// 将画布坐标系内的单组件矩形平移至整桌顶左坐标系，四周扩展桌面环境留白并夹紧边界。
    nonisolated static func mapWidgetRectToDesktop(
        _ widgetRectInCanvas: CGRect,
        canvasRectInDesktop: CGRect,
        desktopSize: CGSize,
        padding: CGFloat = AppConstants.offscreenDesktopWidgetContextPaddingPx
    ) -> CGRect? {
        let minDim = AppConstants.desktopBackdropMinDimensionPx
        guard widgetRectInCanvas.origin.x.isFinite, widgetRectInCanvas.origin.y.isFinite,
              widgetRectInCanvas.size.width.isFinite, widgetRectInCanvas.size.height.isFinite,
              widgetRectInCanvas.size.width >= AppConstants.offscreenMinCropDimensionPx,
              widgetRectInCanvas.size.height >= AppConstants.offscreenMinCropDimensionPx,
              canvasRectInDesktop.origin.x.isFinite, canvasRectInDesktop.origin.y.isFinite,
              canvasRectInDesktop.size.width.isFinite, canvasRectInDesktop.size.height.isFinite,
              canvasRectInDesktop.size.width >= minDim, canvasRectInDesktop.size.height >= minDim,
              desktopSize.width.isFinite, desktopSize.height.isFinite,
              desktopSize.width >= minDim, desktopSize.height >= minDim,
              padding.isFinite, padding >= 0 else {
            return nil
        }
        let translated = CGRect(
            x: canvasRectInDesktop.origin.x + widgetRectInCanvas.origin.x,
            y: canvasRectInDesktop.origin.y + widgetRectInCanvas.origin.y,
            width: widgetRectInCanvas.size.width,
            height: widgetRectInCanvas.size.height
        )
        return clampedWidgetCropRect(
            from: translated,
            viewportWidth: desktopSize.width,
            viewportHeight: desktopSize.height,
            padding: padding
        )
    }

    /// 按顶左像素坐标系夹紧并裁剪目标 CGImage 子区域，无效区域时返回空值。
    nonisolated static func cropCGImage(_ image: CGImage, to topLeftRect: CGRect) -> CGImage? {
        let minDim = AppConstants.desktopBackdropMinDimensionPx
        guard image.width > 0, image.height > 0,
              topLeftRect.origin.x.isFinite, topLeftRect.origin.y.isFinite,
              topLeftRect.size.width.isFinite, topLeftRect.size.height.isFinite,
              topLeftRect.size.width >= minDim, topLeftRect.size.height >= minDim else {
            return nil
        }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let integral = topLeftRect.integral.intersection(bounds)
        guard !integral.isNull, integral.size.width >= minDim, integral.size.height >= minDim else {
            return nil
        }
        return image.cropping(to: integral)
    }

    /// 将位图按高质量插值重采样至指定 1x 目标像素尺寸，尺寸一致时直接复用原图。
    nonisolated static func resizeCGImage(_ cgImage: CGImage, to targetSize: CGSize) -> CGImage? {
        let targetWidth = max(1, Int(targetSize.width.rounded()))
        let targetHeight = max(1, Int(targetSize.height.rounded()))
        if cgImage.width == targetWidth, cgImage.height == targetHeight {
            return cgImage
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: AppConstants.bitsPerComponentRGBA,
            bytesPerRow: targetWidth * AppConstants.bytesPerPixelRGBA,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        return context.makeImage()
    }

    /// 将 CoreGraphics 位图无损编码为标准 PNG 字节数据。
    nonisolated static func encodePNG(from cgImage: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])
    }

    /// 使用 ImageIO 将 CoreGraphics 位图按指定压缩质量编码为轻量 JPEG 字节数据。
    nonisolated static func encodeJPEG(from cgImage: CGImage, quality: CGFloat) -> Data? {
        let clamped = min(1.0, max(0.0, quality))
        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            buffer as CFMutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: clamped]
        CGImageDestinationAddImage(destination, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return buffer as Data
    }
}

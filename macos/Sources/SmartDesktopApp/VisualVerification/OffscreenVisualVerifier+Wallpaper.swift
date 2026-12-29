// 扩展 OffscreenVisualVerifier 实现真实系统桌面壁纸代表帧缩略图读取与离屏背景合成。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SmartDesktopCore
import UniformTypeIdentifiers

/// 为 OffscreenVisualVerifier 扩展真实壁纸缩略图后台编码、动态壁纸选帧与离屏画布背景样式生成能力。
extension OffscreenVisualVerifier {
    /// 构造将真实桌面壁纸缩略图（不可用时回退渐变底图）应用到离屏画布的注入脚本。
    func buildOffscreenWallpaperStyleScript(for theme: ThemeState) async -> String {
        let fallbackGradient = wallpaperGradient(for: theme)
        guard let dataURI = await loadOffscreenWallpaperDataURI(appearance: theme.appearance) else {
            return """
            (function(){
              \(AppConstants.offscreenForceMockSurfaceScript)
              document.documentElement.style.background='\(fallbackGradient)';
              document.body.style.background='\(fallbackGradient)';
              return true;
            })()
            """
        }
        return """
        (function(){
          \(AppConstants.offscreenForceMockSurfaceScript)
          var img='url(\"\(dataURI)\")';
          [document.documentElement,document.body].forEach(function(el){
            if(!el){return;}
            el.style.background='\(fallbackGradient)';
            el.style.backgroundImage=img;
            el.style.backgroundSize='\(AppConstants.offscreenWallpaperSizeCover)';
            el.style.backgroundPosition='\(AppConstants.offscreenWallpaperPositionCenter)';
            el.style.backgroundRepeat='\(AppConstants.offscreenWallpaperRepeatNone)';
          });
          return true;
        })()
        """
    }

    /// 在主线程轻量读取壁纸源后卸载至后台线程完成缩略解码与 JPEG 编码并返回 Data URI。
    func loadOffscreenWallpaperDataURI(appearance: AppearanceMode) async -> String? {
        guard let jpegData = await loadOffscreenWallpaperJPEGData(appearance: appearance) else {
            return nil
        }
        return AppConstants.offscreenWallpaperJPEGDataURIPrefix + jpegData.base64EncodedString()
    }

    /// 在主线程获取注入字节或系统壁纸文件地址，并将耗时的图像解码与压缩卸载至后台任务执行。
    private func loadOffscreenWallpaperJPEGData(appearance: AppearanceMode) async -> Data? {
        if let provider = wallpaperImageDataProvider {
            guard let rawData = provider() else {
                return nil
            }
            return await Task.detached(priority: .userInitiated) {
                Self.encodeWallpaperThumbnailJPEG(fromData: rawData, appearance: appearance)
            }.value
        }
        guard !AppDelegate.isRunningInHeadlessTestEnvironment(),
              let screen = NSScreen.main ?? NSScreen.screens.first,
              let url = NSWorkspace.shared.desktopImageURL(for: screen)
        else {
            return nil
        }
        return await Task.detached(priority: .userInitiated) {
            Self.encodeWallpaperThumbnailJPEG(fromURL: url, appearance: appearance)
        }.value
    }

    /// 在非主线程上下文从原始图像字节创建图像源并编码缩放后的壁纸 JPEG 缩略图。
    nonisolated static func encodeWallpaperThumbnailJPEG(
        fromData rawData: Data,
        appearance: AppearanceMode
    ) -> Data? {
        guard let source = CGImageSourceCreateWithData(rawData as CFData, nil) else {
            return nil
        }
        return encodeWallpaperThumbnailJPEG(from: source, appearance: appearance)
    }

    /// 在非主线程上下文从磁盘壁纸文件地址创建图像源并编码缩放后的壁纸 JPEG 缩略图。
    nonisolated static func encodeWallpaperThumbnailJPEG(
        fromURL url: URL,
        appearance: AppearanceMode
    ) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        return encodeWallpaperThumbnailJPEG(from: source, appearance: appearance)
    }

    /// 按外观模式从单帧或多帧动态壁纸图像源选取代表帧、缩放到离屏上限并编码为 JPEG 字节。
    public nonisolated static func encodeWallpaperThumbnailJPEG(
        from source: CGImageSource,
        appearance: AppearanceMode,
        maxPixelSize: Int = AppConstants.offscreenRealWallpaperMaxPixelSize,
        quality: CGFloat = AppConstants.offscreenRealWallpaperJPEGQuality
    ) -> Data? {
        let frameIndex = selectRepresentativeFrameIndex(in: source, appearance: appearance)
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixelSize),
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, frameIndex, options as CFDictionary) else {
            return nil
        }
        return encodeJPEGData(from: thumbnail, quality: quality)
    }

    /// 对多帧动态壁纸采样亮度并借助 AppearanceMonitor 代表帧规则挑出匹配外观的帧索引。
    private nonisolated static func selectRepresentativeFrameIndex(
        in source: CGImageSource,
        appearance: AppearanceMode
    ) -> Int {
        let frameCount = min(CGImageSourceGetCount(source), AppConstants.maxDynamicWallpaperFrames)
        guard frameCount > 1 else {
            return 0
        }
        let sampleOptions: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: AppConstants.wallpaperSampleSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        var indexedSamples: [(index: Int, sample: WallpaperSample)] = []
        indexedSamples.reserveCapacity(frameCount)
        for idx in 0 ..< frameCount {
            if let thumb = CGImageSourceCreateThumbnailAtIndex(source, idx, sampleOptions as CFDictionary),
               let sample = AppearanceMonitor.sampleWallpaper(from: thumb) {
                indexedSamples.append((idx, sample))
            }
        }
        guard let chosen = AppearanceMonitor.selectRepresentativeSample(
            from: indexedSamples.map(\.sample),
            appearance: appearance
        ) else {
            return 0
        }
        return indexedSamples.first { $0.sample == chosen }?.index ?? 0
    }

    /// 使用 ImageIO 将离屏缩略位图编码为指定压缩质量的 JPEG 字节流。
    private nonisolated static func encodeJPEGData(from cgImage: CGImage, quality: CGFloat) -> Data? {
        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            buffer as CFMutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return buffer as Data
    }
}

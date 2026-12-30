// 扩展 OffscreenVisualVerifier 实现真实壁纸贴图注入、渐变回退与兼容缩略图编码能力。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import OSLog
import SmartDesktopCore
import UniformTypeIdentifiers
import WebKit

/// 封装离屏画布表面着底结果，区分着底是否成功与是否实际应用了真实壁纸贴图。
struct SurfaceBackdropResult: Sendable, Equatable {
    let succeeded: Bool
    let usedRealBackdrop: Bool
}

/// 为 OffscreenVisualVerifier 扩展真实壁纸贴图注入、降级判定、缩略图编码与主题渐变样式能力。
extension OffscreenVisualVerifier {
    /// 优先将真实壁纸 JPEG 注入离屏画布供液态玻璃折射，失败或无壁纸时退回主题渐变并标明来源。
    func applySurfaceBackdrop(
        theme: ThemeState,
        backdrop: DesktopBackdropSnapshot?,
        to webView: WKWebView,
        startMs: Int64
    ) async -> SurfaceBackdropResult {
        if let jpegData = backdrop?.canvasWallpaperJPEGData,
           !jpegData.isEmpty,
           await applyOffscreenWallpaperImage(jpegData: jpegData, to: webView, startMs: startMs) {
            return SurfaceBackdropResult(succeeded: true, usedRealBackdrop: true)
        }
        let fallbackApplied = if backdrop != nil {
            await applyOffscreenGradient(theme: theme, to: webView, startMs: startMs)
        } else {
            await applyOffscreenWallpaper(theme: theme, to: webView, startMs: startMs)
        }
        return SurfaceBackdropResult(succeeded: fallbackApplied, usedRealBackdrop: false)
    }

    /// 仅在真实壁纸贴图成功注入离屏画布时保留桌面背景用于整桌合成，否则降级回纯渐变来源。
    public nonisolated static func resolveEffectiveBackdrop(
        _ backdrop: DesktopBackdropSnapshot?,
        didApplyRealWallpaper: Bool
    ) -> DesktopBackdropSnapshot? {
        didApplyRealWallpaper ? backdrop : nil
    }

    /// 将裁剪后的真实壁纸 JPEG 编码为数据链接注入离屏画布并等待浏览器解码绘制完成。
    func applyOffscreenWallpaperImage(
        jpegData: Data,
        to webView: WKWebView,
        startMs: Int64
    ) async -> Bool {
        guard let timeoutMs = remainingStepTimeoutMs(
            maxStepMs: AppConstants.desktopWallpaperInjectTimeoutMs,
            startMs: startMs
        ) else {
            return false
        }
        let dataURI = AppConstants.offscreenWallpaperJPEGDataURIPrefix + jpegData.base64EncodedString()
        let arguments: [String: Any] = [AppConstants.desktopWallpaperArgDataURI: dataURI]
        return await runWithTimeout(timeoutMs: timeoutMs, fallback: false) { [weak self] finish in
            webView.callAsyncJavaScript(
                AppConstants.desktopWallpaperInjectScript,
                arguments: arguments,
                in: nil,
                in: .page
            ) { result in
                let outcome = Self.extractAsyncBoolOutcome(result)
                Task { @MainActor [weak self] in
                    if let reason = outcome.errorReason {
                        self?.logger.warning("Offscreen wallpaper inject failed: \(reason, privacy: .public)")
                    }
                    finish(outcome.settled)
                }
            }
        }
    }

    /// 按当前真实壁纸缩略图或回退模拟渐变向离屏画布设置底图并开启清玻璃表面渲染。
    func applyOffscreenWallpaper(theme: ThemeState, to webView: WKWebView, startMs: Int64) async -> Bool {
        let script = await buildOffscreenWallpaperStyleScript(for: theme)
        return await evaluateBoolScript(
            script,
            on: webView,
            maxStepMs: AppConstants.offscreenScriptTimeoutMs,
            startMs: startMs
        )
    }

    /// 按当前主题与壁纸明暗向离屏画布设置纯模拟渐变壁纸并清除旧背景图。
    func applyOffscreenGradient(theme: ThemeState, to webView: WKWebView, startMs: Int64) async -> Bool {
        let gradient = wallpaperGradient(for: theme)
        let script = """
        (function(){
          \(AppConstants.offscreenForceMockSurfaceScript)
          document.documentElement.style.backgroundImage='';
          document.body.style.backgroundImage='';
          document.documentElement.style.background='\(gradient)';
          document.body.style.background='\(gradient)';
          return true;
        })()
        """
        return await evaluateBoolScript(
            script,
            on: webView,
            maxStepMs: AppConstants.offscreenScriptTimeoutMs,
            startMs: startMs
        )
    }

    /// 根据当前主题外观与壁纸色调选取对应离屏模拟渐变壁纸。
    func wallpaperGradient(for theme: ThemeState) -> String {
        if theme.wallpaperTone == .vibrant {
            return AppConstants.offscreenWallpaperVibrantGradient
        }
        return theme.appearance == .light
            ? AppConstants.offscreenWallpaperLightGradient
            : AppConstants.offscreenWallpaperDarkGradient
    }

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
        guard let thumbnail = AppearanceMonitor.representativeFrameImage(
            from: source,
            appearance: appearance,
            maxPixelSize: max(1, maxPixelSize)
        ) else {
            return nil
        }
        return encodeJPEGData(from: thumbnail, quality: quality)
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

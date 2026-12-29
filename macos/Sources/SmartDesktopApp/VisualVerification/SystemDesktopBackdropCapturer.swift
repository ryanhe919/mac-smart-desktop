// 实现三级降级的真实 macOS 桌面与壁纸捕获器，零弹窗复用 ScreenCaptureKit 与动态壁纸文件。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import OSLog
import ScreenCaptureKit
import SmartDesktopCore

/// 基于 ScreenCaptureKit 与系统壁纸文件实现实景直截、纯净桌面背景缓存与无权限回退的捕获器。
@MainActor
public final class SystemDesktopBackdropCapturer: DesktopBackdropCapturing {
    private let clock: any ClockProtocol
    private let logger = AppLogger.logger(for: .appearance)
    private var cachedBackdrop: CachedBackdropEntry?

    /// 使用时钟依赖初始化系统真实桌面背景捕获器。
    public init(clock: any ClockProtocol = SystemClock()) {
        self.clock = clock
    }

    /// 清除内存中的纯净桌面背景缓存以在壁纸或明暗外观切换后强制重新采样。
    public func invalidateCache() {
        cachedBackdrop = nil
    }

    /// 在系统已授予屏幕录制权限时通过 ScreenCaptureKit 捕获包含自身桌面画布窗的完整实景桌面。
    public func captureLiveDesktopComposite(
        context: LiveDesktopCaptureContext
    ) async -> DesktopBackdropSnapshot? {
        guard CGPreflightScreenCaptureAccess(), context.windowNumber > 0 else {
            return nil
        }
        let geometry = DesktopCaptureGeometry.compute(
            screenFrame: context.screenFrame,
            visibleFrame: context.visibleFrame,
            maxWidth: AppConstants.desktopBackdropMaxWidthPx
        )
        let ownWindowID = CGWindowID(context.windowNumber)
        guard let box = await Self.captureViaScreenCaptureKit(
            displayID: context.displayID,
            outputSize: geometry.outputDesktopSize,
            includeOwnDesktopWindowID: ownWindowID,
            logger: logger
        ) else {
            return nil
        }
        return DesktopBackdropSnapshot(
            source: .liveDesktopComposite,
            geometry: geometry,
            fullDesktopImage: box.image,
            canvasWallpaperJPEGData: nil
        )
    }

    /// 优先通过 ScreenCaptureKit 捕获纯净桌面背景，无权限或失败时静默回退至系统壁纸文件解码。
    public func captureCleanDesktopBackdrop(
        theme: ThemeState,
        context: LiveDesktopCaptureContext?
    ) async -> DesktopBackdropSnapshot? {
        guard let target = resolveTargetScreenInfo(context: context) else {
            return nil
        }
        let geometry = DesktopCaptureGeometry.compute(
            screenFrame: target.screenFrame,
            visibleFrame: target.visibleFrame,
            maxWidth: AppConstants.desktopBackdropMaxWidthPx
        )
        let wallpaperURL = target.screen.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
        let cacheKey = makeCacheKey(
            displayID: target.displayID,
            appearance: theme.appearance,
            wallpaperPath: wallpaperURL?.path,
            geometry: geometry
        )
        if let hit = cachedSnapshot(for: cacheKey) {
            return hit
        }
        if let sckSnapshot = await captureCleanDesktopViaSCK(
            displayID: target.displayID,
            geometry: geometry
        ) {
            storeCache(snapshot: sckSnapshot, key: cacheKey)
            return sckSnapshot
        }
        guard let wallpaperURL else {
            return nil
        }
        guard let fileSnapshot = await Self.captureFromWallpaperFile(
            url: wallpaperURL,
            appearance: theme.appearance,
            geometry: geometry
        ) else {
            return nil
        }
        storeCache(snapshot: fileSnapshot, key: cacheKey)
        return fileSnapshot
    }

    /// 将源位图按等比居中铺满模式绘制至目标像素尺寸以无拉伸还原桌面壁纸画幅。
    public nonisolated static func aspectFillImage(_ source: CGImage, targetSize: CGSize) -> CGImage? {
        let minDim = AppConstants.desktopBackdropMinDimensionPx
        guard source.width > 0, source.height > 0,
              targetSize.width.isFinite, targetSize.height.isFinite,
              targetSize.width >= minDim, targetSize.height >= minDim else {
            return nil
        }
        let targetW = max(1, Int(targetSize.width.rounded()))
        let targetH = max(1, Int(targetSize.height.rounded()))
        let scale = max(
            CGFloat(targetW) / CGFloat(source.width),
            CGFloat(targetH) / CGFloat(source.height)
        )
        let drawW = CGFloat(source.width) * scale
        let drawH = CGFloat(source.height) * scale
        let drawRect = CGRect(
            x: (CGFloat(targetW) - drawW) / 2.0,
            y: (CGFloat(targetH) - drawH) / 2.0,
            width: drawW,
            height: drawH
        )
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let context = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: AppConstants.bitsPerComponentRGBA,
            bytesPerRow: targetW * AppConstants.bytesPerPixelRGBA,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(source, in: drawRect)
        return context.makeImage()
    }

    /// 当屏幕录制权限已授予时通过 ScreenCaptureKit 捕获排除全部应用与画布窗口的纯净真实桌面。
    private func captureCleanDesktopViaSCK(
        displayID: CGDirectDisplayID,
        geometry: DesktopCaptureGeometry
    ) async -> DesktopBackdropSnapshot? {
        guard CGPreflightScreenCaptureAccess() else {
            return nil
        }
        guard let box = await Self.captureViaScreenCaptureKit(
            displayID: displayID,
            outputSize: geometry.outputDesktopSize,
            includeOwnDesktopWindowID: nil,
            logger: logger
        ) else {
            return nil
        }
        let jpegData = Self.encodeCanvasWallpaperJPEG(
            from: box.image,
            canvasRect: geometry.canvasRectInDesktop
        )
        return DesktopBackdropSnapshot(
            source: .screenCaptureDesktop,
            geometry: geometry,
            fullDesktopImage: box.image,
            canvasWallpaperJPEGData: jpegData
        )
    }

    /// 命中未过期内存缓存时直接返回已捕获的纯净桌面背景快照。
    private func cachedSnapshot(for key: String) -> DesktopBackdropSnapshot? {
        guard let entry = cachedBackdrop, entry.key == key else {
            return nil
        }
        let ageMs = clock.nowTimestampMs() - entry.capturedAtMs
        guard ageMs >= 0, ageMs <= AppConstants.desktopBackdropCacheTTLMs else {
            cachedBackdrop = nil
            return nil
        }
        return entry.snapshot
    }

    /// 将最新捕获的纯净桌面背景快照连同缓存键与时间戳写入短期内存缓存。
    private func storeCache(snapshot: DesktopBackdropSnapshot, key: String) {
        cachedBackdrop = CachedBackdropEntry(
            key: key,
            capturedAtMs: clock.nowTimestampMs(),
            snapshot: snapshot
        )
    }

    /// 按显示器编号、系统外观、壁纸文件路径与输出几何拼接缓存键。
    private func makeCacheKey(
        displayID: CGDirectDisplayID,
        appearance: AppearanceMode,
        wallpaperPath: String?,
        geometry: DesktopCaptureGeometry
    ) -> String {
        let sizeKey = "\(Int(geometry.outputDesktopSize.width))x\(Int(geometry.outputDesktopSize.height))"
        let rect = geometry.canvasRectInDesktop
        let rectKey = "\(Int(rect.minX)),\(Int(rect.minY)),\(Int(rect.width))x\(Int(rect.height))"
        return "\(displayID)|\(appearance.rawValue)|\(wallpaperPath ?? "")|\(sizeKey)|\(rectKey)"
    }

    /// 解析捕获目标对应的显示器对象、显示编号与完整和可见边界矩形。
    private func resolveTargetScreenInfo(context: LiveDesktopCaptureContext?) -> TargetScreenInfo? {
        if let context {
            let matched = Self.screen(for: context.displayID)
            return TargetScreenInfo(
                screen: matched,
                displayID: context.displayID,
                screenFrame: context.screenFrame,
                visibleFrame: context.visibleFrame
            )
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first,
              let displayID = Self.displayID(for: screen) else {
            return nil
        }
        return TargetScreenInfo(
            screen: screen,
            displayID: displayID,
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame
        )
    }

    /// 按显示编号查找对应的 AppKit 屏幕对象。
    private static func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { Self.displayID(for: $0) == displayID }
    }

    /// 从 NSScreen 设备描述字典中安全提取 CoreGraphics 显示器编号。
    public nonisolated static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey(AppConstants.screenNumberDeviceDescriptionKey)
        guard let number = screen.deviceDescription[key] as? NSNumber else {
            return nil
        }
        return CGDirectDisplayID(number.uint32Value)
    }

    /// 在后台并发域调用 ScreenCaptureKit 按过滤白名单截取单帧目标显示器图像。
    private nonisolated static func captureViaScreenCaptureKit(
        displayID: CGDirectDisplayID,
        outputSize: CGSize,
        includeOwnDesktopWindowID: CGWindowID?,
        logger: Logger
    ) async -> SendableCGImageBox? {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(
                false,
                onScreenWindowsOnly: true
            )
            guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                return nil
            }
            let excludedWindows = content.windows.filter { window in
                let descriptor = DesktopWindowDescriptor(
                    windowID: window.windowID,
                    windowLayer: window.windowLayer,
                    bundleIdentifier: window.owningApplication?.bundleIdentifier,
                    frame: window.frame
                )
                return !DesktopWindowExclusionFilter.shouldKeepWindow(
                    descriptor,
                    includeOwnDesktopWindowID: includeOwnDesktopWindowID
                )
            }
            let filter = SCContentFilter(display: display, excludingWindows: excludedWindows)
            let config = SCStreamConfiguration()
            config.width = max(1, Int(outputSize.width.rounded()))
            config.height = max(1, Int(outputSize.height.rounded()))
            config.showsCursor = false
            config.scalesToFit = true
            let cgImage = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )
            return SendableCGImageBox(image: cgImage)
        } catch {
            logger.warning("ScreenCaptureKit desktop capture failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// 在后台线程解码单帧或多帧系统壁纸文件、等比铺满整屏并生成画布区域轻量 JPEG。
    private nonisolated static func captureFromWallpaperFile(
        url: URL,
        appearance: AppearanceMode,
        geometry: DesktopCaptureGeometry
    ) async -> DesktopBackdropSnapshot? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let rawFrame = AppearanceMonitor.representativeFrameImage(
                      from: source,
                      appearance: appearance,
                      maxPixelSize: AppConstants.desktopWallpaperMaxDecodePx
                  ),
                  let fullDesktop = aspectFillImage(rawFrame, targetSize: geometry.outputDesktopSize) else {
                return nil
            }
            let jpegData = encodeCanvasWallpaperJPEG(
                from: fullDesktop,
                canvasRect: geometry.canvasRectInDesktop
            )
            return DesktopBackdropSnapshot(
                source: .wallpaperFile,
                geometry: geometry,
                fullDesktopImage: fullDesktop,
                canvasWallpaperJPEGData: jpegData
            )
        }.value
    }

    /// 按画布在整桌中的顶左坐标裁剪对应壁纸区域并编码为轻量 JPEG 字节。
    private nonisolated static func encodeCanvasWallpaperJPEG(
        from fullDesktop: CGImage,
        canvasRect: CGRect
    ) -> Data? {
        guard let cropped = OffscreenVisualVerifier.cropCGImage(fullDesktop, to: canvasRect) else {
            return nil
        }
        return OffscreenVisualVerifier.encodeJPEG(
            from: cropped,
            quality: AppConstants.desktopWallpaperJPEGQuality
        )
    }
}

/// 封装纯净桌面背景内存缓存的单条记录及其捕获时间戳。
private struct CachedBackdropEntry {
    let key: String
    let capturedAtMs: Int64
    let snapshot: DesktopBackdropSnapshot
}

/// 封装捕获目标显示器的屏幕对象、显示编号与完整和可见几何矩形。
private struct TargetScreenInfo {
    let screen: NSScreen?
    let displayID: CGDirectDisplayID
    let screenFrame: CGRect
    let visibleFrame: CGRect
}

/// 封装不可变 CoreGraphics 位图以在严格并发域之间安全传递。
private struct SendableCGImageBox: @unchecked Sendable {
    let image: CGImage
}

// 监听系统深浅外观、强调色、辅助功能与桌面壁纸亮度以推送 ThemeState。
import AppKit
import CoreGraphics
import ImageIO
import OSLog
import SmartDesktopCore

/// 表示单次壁纸缩略图分析得到的色调分类与相对亮度结果。
public struct WallpaperSample: Sendable, Equatable {
    public let tone: WallpaperTone
    public let luminance: Double

    /// 使用壁纸色调档位与归一化亮度值初始化采样结果。
    public init(tone: WallpaperTone, luminance: Double) {
        self.tone = tone
        self.luminance = luminance
    }
}

/// 监听 macOS 外观、无障碍开关与壁纸变化并对外发射最新 ThemeState。
@MainActor
public final class AppearanceMonitor {
    public private(set) var currentTheme: ThemeState
    public var onThemeChanged: ((ThemeState) -> Void)?

    private let logger = AppLogger.logger(for: .appearance)
    private var appearanceObservation: NSKeyValueObservation?
    private var defaultCenterObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObserver: NSObjectProtocol?

    /// 使用初始采样主题创建系统外观与壁纸监听器。
    public init() {
        currentTheme = .defaultDark
        currentTheme = sampleCurrentTheme()
    }

    /// 启动系统外观、强调色、无障碍选项与桌面空间变更监听。
    public func startMonitoring() {
        stopMonitoring()
        let app = NSApplication.shared
        appearanceObservation = app.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.refreshAndEmitIfNeeded()
            }
        }
        installSystemObservers()
        refreshAndEmitIfNeeded()
    }

    /// 停止并清理全部外观、无障碍与屏幕通知监听。
    public func stopMonitoring() {
        appearanceObservation?.invalidate()
        appearanceObservation = nil
        for observer in defaultCenterObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        defaultCenterObservers.removeAll()
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
        if let observer = distributedObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            distributedObserver = nil
        }
    }

    /// 采集当前 macOS 外观、强调色、壁纸明暗度与无障碍状态。
    public func sampleCurrentTheme(screen: NSScreen? = NSScreen.main) -> ThemeState {
        let appearance = currentAppearanceMode()
        let fallbackAccent = appearance == .dark
            ? CoreConstants.defaultDarkAccentHex
            : CoreConstants.defaultLightAccentHex
        let accentHex = Self.hexString(from: NSColor.controlAccentColor, fallback: fallbackAccent)
        let wallpaper = sampleWallpaperForScreen(screen, fallbackAppearance: appearance)
        let workspace = NSWorkspace.shared
        return ThemeState(
            appearance: appearance,
            accentColor: accentHex,
            wallpaperTone: wallpaper.tone,
            wallpaperLuminance: wallpaper.luminance,
            reducedTransparency: workspace.accessibilityDisplayShouldReduceTransparency,
            reducedMotion: workspace.accessibilityDisplayShouldReduceMotion
        )
    }

    /// 重新采样主题并在结果发生变化时回调订阅方。
    public func refreshAndEmitIfNeeded() {
        let updated = sampleCurrentTheme()
        guard updated != currentTheme else {
            return
        }
        currentTheme = updated
        onThemeChanged?(updated)
        logger.info("Theme updated: \(updated.appearance.rawValue, privacy: .public)")
    }

    /// 根据 WCAG 相对亮度与平均饱和度将壁纸分类为深色、浅色或鲜艳档位。
    public static func classifyWallpaper(luminance: Double, averageSaturation: Double) -> WallpaperTone {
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
    public static func relativeLuminance(red: Double, green: Double, blue: Double) -> Double {
        let linearR = linearizeSRGBChannel(red)
        let linearG = linearizeSRGBChannel(green)
        let linearB = linearizeSRGBChannel(blue)
        return AppConstants.wcagRedWeight * linearR
            + AppConstants.wcagGreenWeight * linearG
            + AppConstants.wcagBlueWeight * linearB
    }

    /// 将位图缩放到采样尺寸并计算平均 WCAG 亮度与壁纸色调分类。
    public static func sampleWallpaper(from cgImage: CGImage) -> WallpaperSample? {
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
    public static func hexString(from color: NSColor, fallback: String) -> String {
        guard let rgb = color.usingColorSpace(.sRGB) else {
            return fallback
        }
        let red = clampColorByte(rgb.redComponent)
        let green = clampColorByte(rgb.greenComponent)
        let blue = clampColorByte(rgb.blueComponent)
        return String(format: AppConstants.hexColorFormat, red, green, blue)
    }

    /// 注册系统颜色、无障碍、空间切换与显示器参数变更观察者。
    private func installSystemObservers() {
        let defaultCenter = NotificationCenter.default
        let screenObserver = defaultCenter.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAndEmitIfNeeded()
            }
        }
        let colorObserver = defaultCenter.addObserver(
            forName: NSColor.systemColorsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAndEmitIfNeeded()
            }
        }
        defaultCenterObservers = [screenObserver, colorObserver]
        installWorkspaceAndDistributedObservers()
    }

    /// 注册工作区无障碍变更、桌面空间切换与系统主题分布通知。
    private func installWorkspaceAndDistributedObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let accessibilityObserver = wsCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAndEmitIfNeeded()
            }
        }
        let spaceObserver = wsCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAndEmitIfNeeded()
            }
        }
        workspaceObservers = [accessibilityObserver, spaceObserver]
        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(AppConstants.appearanceThemeNotification),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAndEmitIfNeeded()
            }
        }
    }

    /// 解析当前应用程序生效的系统暗色或亮色外观。
    private func currentAppearanceMode() -> AppearanceMode {
        let match = NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        return match == .darkAqua ? .dark : .light
    }

    /// 读取目标屏幕桌面壁纸缩略图并在无法读取时按外观回退默认值。
    private func sampleWallpaperForScreen(
        _ screen: NSScreen?,
        fallbackAppearance: AppearanceMode
    ) -> WallpaperSample {
        if let targetScreen = screen ?? NSScreen.screens.first,
           let wallpaperURL = NSWorkspace.shared.desktopImageURL(for: targetScreen),
           let thumbnail = loadWallpaperThumbnail(at: wallpaperURL),
           let sample = Self.sampleWallpaper(from: thumbnail) {
            return sample
        }
        let luminance = fallbackAppearance == .dark
            ? AppConstants.fallbackDarkLuminance
            : AppConstants.fallbackLightLuminance
        let tone: WallpaperTone = fallbackAppearance == .dark ? .dark : .light
        return WallpaperSample(tone: tone, luminance: luminance)
    }

    /// 使用 ImageIO 按小尺寸解码桌面壁纸缩略图以控制内存开销。
    private func loadWallpaperThumbnail(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: AppConstants.wallpaperSampleSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// 遍历 RGBA8 缓冲区汇总平均相对亮度与平均饱和度并生成壁纸采样结果。
    private static func analyzeRGBABuffer(_ buffer: [UInt8], pixelCount: Int) -> WallpaperSample {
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
    private static func linearizeSRGBChannel(_ channel: Double) -> Double {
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

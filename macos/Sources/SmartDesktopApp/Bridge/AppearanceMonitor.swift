// 监听系统深浅外观、强调色、辅助功能与桌面壁纸亮度以推送 ThemeState。
import AppKit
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
    public var targetScreenProvider: (@MainActor () -> NSScreen?)?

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

    /// 采集当前 macOS 外观、强调色、目标桌面屏幕壁纸明暗度与无障碍状态，支持指定壁纸磁盘地址规避系统读取滞后。
    public func sampleCurrentTheme(
        screen: NSScreen? = nil,
        overrideWallpaperURL: URL? = nil
    ) -> ThemeState {
        let appearance = currentAppearanceMode()
        let fallbackAccent = appearance == .dark
            ? CoreConstants.defaultDarkAccentHex
            : CoreConstants.defaultLightAccentHex
        let accentHex = Self.hexString(from: NSColor.controlAccentColor, fallback: fallbackAccent)
        let targetScreen = screen ?? targetScreenProvider?() ?? NSScreen.screens.first ?? NSScreen.main
        let wallpaper = sampleWallpaperForScreen(
            targetScreen,
            fallbackAppearance: appearance,
            overrideWallpaperURL: overrideWallpaperURL
        )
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

    /// 重新采样主题并在结果发生变化时回调订阅方，可传入刚应用的壁纸磁盘地址即时采样。
    public func refreshAndEmitIfNeeded(overrideWallpaperURL: URL? = nil) {
        let updated = sampleCurrentTheme(overrideWallpaperURL: overrideWallpaperURL)
        guard updated != currentTheme else {
            return
        }
        currentTheme = updated
        onThemeChanged?(updated)
        logger.info("Theme updated: \(updated.appearance.rawValue, privacy: .public)")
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

    /// 优先按指定壁纸地址或目标屏幕壁纸采样单帧与多帧动态壁纸，读取失败时按外观回退默认值。
    private func sampleWallpaperForScreen(
        _ screen: NSScreen?,
        fallbackAppearance: AppearanceMode,
        overrideWallpaperURL: URL?
    ) -> WallpaperSample {
        let wallpaperURL: URL? = if let overrideWallpaperURL {
            overrideWallpaperURL
        } else if let targetScreen = screen ?? NSScreen.screens.first {
            NSWorkspace.shared.desktopImageURL(for: targetScreen)
        } else {
            nil
        }
        if let wallpaperURL,
           let source = CGImageSourceCreateWithURL(wallpaperURL as CFURL, nil),
           let sample = Self.sampleWallpaper(from: source, appearance: fallbackAppearance) {
            return sample
        }
        let luminance = fallbackAppearance == .dark
            ? AppConstants.fallbackDarkLuminance
            : AppConstants.fallbackLightLuminance
        let tone: WallpaperTone = fallbackAppearance == .dark ? .dark : .light
        return WallpaperSample(tone: tone, luminance: luminance)
    }
}

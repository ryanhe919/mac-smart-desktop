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
    private var coalescedRefreshTask: Task<Void, Never>?
    private var cachedWallpaperSample: (key: WallpaperSampleCacheKey, sample: WallpaperSample)?

    /// 创建系统外观与壁纸监听器，延迟壁纸磁盘解码至绑定目标屏幕并启动监听后执行。
    public init() {
        currentTheme = .defaultDark
        currentTheme = buildThemeState(wallpaperSample: nil)
    }

    /// 启动系统外观、强调色、无障碍选项与桌面空间变更监听并触发首次真实壁纸采样。
    public func startMonitoring() {
        stopMonitoring()
        let app = NSApplication.shared
        appearanceObservation = app.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.scheduleCoalescedRefresh()
            }
        }
        installSystemObservers()
        refreshAndEmitIfNeeded()
    }

    /// 停止并清理全部外观、无障碍与屏幕通知监听及待合并刷新任务。
    public func stopMonitoring() {
        coalescedRefreshTask?.cancel()
        coalescedRefreshTask = nil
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
        let targetScreen = screen ?? targetScreenProvider?() ?? NSScreen.screens.first ?? NSScreen.main
        let wallpaper = sampleWallpaperForScreen(
            targetScreen,
            fallbackAppearance: appearance,
            overrideWallpaperURL: overrideWallpaperURL
        )
        return buildThemeState(appearance: appearance, wallpaperSample: wallpaper)
    }

    /// 重新采样主题并在结果发生变化时回调订阅方，返回本次是否实际向外发射了主题变更。
    @discardableResult
    public func refreshAndEmitIfNeeded(overrideWallpaperURL: URL? = nil) -> Bool {
        let updated = sampleCurrentTheme(overrideWallpaperURL: overrideWallpaperURL)
        guard updated != currentTheme else {
            return false
        }
        currentTheme = updated
        onThemeChanged?(updated)
        logger.info("Theme updated: \(updated.appearance.rawValue, privacy: .public)")
        return true
    }

    /// 将同一轮运行循环内突发到达的多次外观与屏幕通知合并为下个主线程轮次的单次重采样。
    private func scheduleCoalescedRefresh() {
        guard coalescedRefreshTask == nil else {
            return
        }
        coalescedRefreshTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard !Task.isCancelled, let self else {
                return
            }
            self.coalescedRefreshTask = nil
            self.refreshAndEmitIfNeeded()
        }
    }

    /// 组装当前系统外观、强调色、无障碍标志与可选壁纸采样结果对应的 ThemeState 快照。
    private func buildThemeState(
        appearance: AppearanceMode? = nil,
        wallpaperSample: WallpaperSample?
    ) -> ThemeState {
        let resolvedAppearance = appearance ?? currentAppearanceMode()
        let fallbackAccent = resolvedAppearance == .dark
            ? CoreConstants.defaultDarkAccentHex
            : CoreConstants.defaultLightAccentHex
        let accentHex = Self.hexString(from: NSColor.controlAccentColor, fallback: fallbackAccent)
        let wallpaper = wallpaperSample ?? Self.fallbackWallpaperSample(for: resolvedAppearance)
        let workspace = NSWorkspace.shared
        return ThemeState(
            appearance: resolvedAppearance,
            accentColor: accentHex,
            wallpaperTone: wallpaper.tone,
            wallpaperLuminance: wallpaper.luminance,
            reducedTransparency: workspace.accessibilityDisplayShouldReduceTransparency,
            reducedMotion: workspace.accessibilityDisplayShouldReduceMotion
        )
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
                self?.scheduleCoalescedRefresh()
            }
        }
        let colorObserver = defaultCenter.addObserver(
            forName: NSColor.systemColorsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleCoalescedRefresh()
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
                self?.scheduleCoalescedRefresh()
            }
        }
        let spaceObserver = wsCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleCoalescedRefresh()
            }
        }
        workspaceObservers = [accessibilityObserver, spaceObserver]
        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(AppConstants.appearanceThemeNotification),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleCoalescedRefresh()
            }
        }
    }

    /// 解析当前应用程序生效的系统暗色或亮色外观。
    private func currentAppearanceMode() -> AppearanceMode {
        let match = NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        return match == .darkAqua ? .dark : .light
    }

    /// 按壁纸地址、文件修改时间与外观缓存采样结果，命中时跳过图像解码，失败时按外观回退。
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
        guard let wallpaperURL else {
            return Self.fallbackWallpaperSample(for: fallbackAppearance)
        }
        let cacheKey = Self.makeWallpaperCacheKey(url: wallpaperURL, appearance: fallbackAppearance)
        if let cached = cachedWallpaperSample, cached.key == cacheKey {
            return cached.sample
        }
        if let source = CGImageSourceCreateWithURL(wallpaperURL as CFURL, nil),
           let sample = Self.sampleWallpaper(from: source, appearance: fallbackAppearance) {
            cachedWallpaperSample = (cacheKey, sample)
            return sample
        }
        return Self.fallbackWallpaperSample(for: fallbackAppearance)
    }

    /// 读取壁纸文件元数据构造包含规范路径、修改时间、文件体积与明暗外观的缓存键。
    private static func makeWallpaperCacheKey(
        url: URL,
        appearance: AppearanceMode
    ) -> WallpaperSampleCacheKey {
        let standardized = url.standardizedFileURL
        let values = try? standardized.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        return WallpaperSampleCacheKey(
            url: standardized,
            modificationDate: values?.contentModificationDate,
            fileSize: values?.fileSize,
            appearance: appearance
        )
    }

    /// 返回壁纸不可读或初始化延迟采样阶段按外观模式使用的回退色调与亮度样本。
    private static func fallbackWallpaperSample(for appearance: AppearanceMode) -> WallpaperSample {
        let luminance = appearance == .dark
            ? AppConstants.fallbackDarkLuminance
            : AppConstants.fallbackLightLuminance
        let tone: WallpaperTone = appearance == .dark ? .dark : .light
        return WallpaperSample(tone: tone, luminance: luminance)
    }
}

/// 标识单次壁纸缩略图亮度采样缓存的磁盘路径、修改时间、体积与外观组合键。
private struct WallpaperSampleCacheKey: Equatable {
    let url: URL
    let modificationDate: Date?
    let fileSize: Int?
    let appearance: AppearanceMode
}

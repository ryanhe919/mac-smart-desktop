// 作为应用组合根组装桌面窗口、热键、外观监听、Bridge 宿主与菜单栏控制器。
import AppKit
import OSLog
import SmartDesktopCore

/// 协调 SmartDesktop macOS 应用启动装配、双向数据流连接与退出清理。
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    public private(set) var store: M0SnapshotStore?
    public private(set) var appearanceMonitor: AppearanceMonitor?
    public private(set) var bridgeRouter: BridgeRouter?
    public private(set) var webViewHost: WKWebViewHost?
    public private(set) var windowController: DesktopWindowController?
    public private(set) var hotKeyController: GlobalHotKeyController?
    public private(set) var statusBarController: StatusBarController?
    public private(set) var settingsWindowController: SettingsWindowController?

    private let logger = AppLogger.logger(for: .core)

    /// 初始化应用生命周期代理。
    override public init() {
        super.init()
    }

    /// 完成无 Dock 常驻策略设置并启动全部 M0 原生桌面与 Bridge 模块。
    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        assembleModules()
        bindInteractions()
        startRuntimeServices()
        logger.info("SmartDesktop M0 native shell launched")
    }

    /// 在应用退出前安全注销全局热键、系统监听器与 WebView 脚本通道。
    public func applicationWillTerminate(_ notification: Notification) {
        hotKeyController?.unregister()
        windowController?.stopMonitoring()
        appearanceMonitor?.stopMonitoring()
        webViewHost?.teardown()
        logger.info("SmartDesktop M0 native shell terminated cleanly")
    }

    /// 按单向依赖顺序实例化全部原生外壳、状态存储与安全动作模块。
    private func assembleModules() {
        let monitor = AppearanceMonitor()
        let initialTheme = monitor.currentTheme
        let snapshotStore = M0SnapshotStore(
            initialTheme: initialTheme,
            initialWindowMode: .desktop,
            workspaceRoot: M0SnapshotStore.defaultWorkspaceRoot()
        )
        let router = BridgeRouter(store: snapshotStore)
        let host = WKWebViewHost(router: router)
        router.messageSink = host
        let controller = DesktopWindowController(contentView: host.webView)
        controller.updateReducedTransparency(initialTheme.reducedTransparency)

        appearanceMonitor = monitor
        store = snapshotStore
        bridgeRouter = router
        webViewHost = host
        windowController = controller
        hotKeyController = GlobalHotKeyController()
        statusBarController = StatusBarController()
        settingsWindowController = SettingsWindowController(theme: initialTheme, windowMode: .desktop)
    }

    /// 连接窗口双态、热键、外观主题、菜单栏与 Bridge 之间的完整双向数据流。
    private func bindInteractions() {
        bridgeRouter?.onUpdateHitRegions = { [weak self] regions, isDragging in
            self?.windowController?.updateHitRegions(regions, isDragging: isDragging)
        }
        bridgeRouter?.onDismissHUD = { [weak self] in
            self?.windowController?.exitHUDMode()
        }
        windowController?.onWindowModeChanged = { [weak self] mode in
            self?.handleWindowModeChanged(mode)
        }
        appearanceMonitor?.onThemeChanged = { [weak self] theme in
            self?.handleThemeChanged(theme)
        }
        hotKeyController?.onHotKeyTriggered = { [weak self] in
            self?.windowController?.toggleHUD()
        }
        bindStatusBarActions()
    }

    /// 绑定系统菜单栏各操作项到对应窗口、设置与退出控制逻辑。
    private func bindStatusBarActions() {
        statusBarController?.onToggleHUD = { [weak self] in
            self?.windowController?.toggleHUD()
        }
        statusBarController?.onToggleVisibility = { [weak self] in
            guard let controller = self?.windowController else {
                return
            }
            let visible = controller.toggleVisibility()
            self?.statusBarController?.updateCanvasVisibility(visible)
        }
        statusBarController?.onToggleSensingPaused = { [weak self] paused in
            self?.settingsWindowController?.updateSensingPaused(paused)
        }
        statusBarController?.onOpenSettings = { [weak self] in
            self?.settingsWindowController?.showWindow()
        }
        statusBarController?.onQuit = {
            NSApplication.shared.terminate(nil)
        }
    }

    /// 启动系统监听、注册全局热键、呈现桌面层窗口并加载 Web 画布。
    private func startRuntimeServices() {
        appearanceMonitor?.startMonitoring()
        windowController?.startMonitoring()
        hotKeyController?.registerDefaultHotKey()
        windowController?.showInitialDesktop()
        webViewHost?.loadCanvas()
    }

    /// 将窗口双态切换同步至状态存储、菜单栏、设置窗与 Web 画布。
    private func handleWindowModeChanged(_ mode: WindowMode) {
        store?.updateWindowMode(mode)
        statusBarController?.updateWindowMode(mode)
        settingsWindowController?.updateWindowMode(mode)
        bridgeRouter?.pushWindowModeChanged(mode)
    }

    /// 将系统主题与壁纸变化同步至状态存储、窗口玻璃背板、设置窗与 Web 画布。
    private func handleThemeChanged(_ theme: ThemeState) {
        store?.updateTheme(theme)
        windowController?.updateReducedTransparency(theme.reducedTransparency)
        settingsWindowController?.updateTheme(theme)
        bridgeRouter?.pushThemeUpdated(theme)
    }
}

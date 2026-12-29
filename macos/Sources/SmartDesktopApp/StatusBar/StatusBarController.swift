// 管理 macOS 系统菜单栏常驻状态图标与桌面画布快捷控制菜单。
import AppKit
import SmartDesktopCore

/// 控制系统菜单栏状态图标、菜单文案更新及交互事件派发。
@MainActor
public final class StatusBarController: NSObject {
    public private(set) var isSensingPaused: Bool = false
    public var onToggleHUD: (() -> Void)?
    public var onToggleVisibility: (() -> Void)?
    public var onToggleSensingPaused: ((Bool) -> Void)?
    public var onOpenSettings: (() -> Void)?
    public var onQuit: (() -> Void)?

    private let statusItem: NSStatusItem
    private let hudMenuItem: NSMenuItem
    private let visibilityMenuItem: NSMenuItem
    private let sensingMenuItem: NSMenuItem
    private var currentWindowMode: WindowMode = .desktop
    private var currentHotKeyDisplay: String = CoreConstants.defaultHotKeyDisplay

    /// 初始化系统菜单栏状态项并组装全部控制菜单条目。
    override public init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        hudMenuItem = NSMenuItem(
            title: AppConstants.menuTitleEnterHUD,
            action: #selector(handleToggleHUD),
            keyEquivalent: ""
        )
        visibilityMenuItem = NSMenuItem(
            title: AppConstants.menuTitleHideCanvas,
            action: #selector(handleToggleVisibility),
            keyEquivalent: ""
        )
        sensingMenuItem = NSMenuItem(
            title: AppConstants.menuTitlePauseSensing,
            action: #selector(handleToggleSensing),
            keyEquivalent: ""
        )
        super.init()
        configureStatusButton()
        configureMenu()
    }

    /// 同步窗口双态模式并刷新菜单栏呼出或关闭 HUD 条目文案。
    public func updateWindowMode(_ mode: WindowMode) {
        currentWindowMode = mode
        hudMenuItem.title = mode == .hud
            ? AppConstants.menuTitleExitHUD
            : String(format: AppConstants.menuTitleEnterHUDFormat, currentHotKeyDisplay)
    }

    /// 同步当前全局 HUD 快捷键文案并刷新菜单栏呼出条目展示文本。
    public func updateHotKeyDisplay(_ display: String) {
        currentHotKeyDisplay = display
        updateWindowMode(currentWindowMode)
    }

    /// 同步桌面画布可见性并刷新菜单栏显示或隐藏条目文案。
    public func updateCanvasVisibility(_ isVisible: Bool) {
        visibilityMenuItem.title = isVisible
            ? AppConstants.menuTitleHideCanvas
            : AppConstants.menuTitleShowCanvas
    }

    /// 同步自动感知暂停状态并更新状态栏图标与菜单文案。
    public func updateSensingPaused(_ paused: Bool) {
        isSensingPaused = paused
        sensingMenuItem.title = paused
            ? AppConstants.menuTitleResumeSensing
            : AppConstants.menuTitlePauseSensing
        configureStatusButton()
    }

    /// 配置状态栏按钮的模板 SF Symbol 图标与无障碍标题。
    private func configureStatusButton() {
        guard let button = statusItem.button else {
            return
        }
        let symbolName = isSensingPaused
            ? AppConstants.statusBarSymbolPaused
            : AppConstants.statusBarSymbolActive
        let image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: AppConstants.statusBarAccessibilityTitle
        )
        image?.isTemplate = true
        button.image = image
        button.toolTip = AppConstants.statusBarAccessibilityTitle
    }

    /// 绑定菜单项目标对象并挂载下拉控制菜单。
    private func configureMenu() {
        let menu = NSMenu()
        hudMenuItem.target = self
        visibilityMenuItem.target = self
        sensingMenuItem.target = self

        let settingsItem = NSMenuItem(
            title: AppConstants.menuTitleOpenSettings,
            action: #selector(handleOpenSettings),
            keyEquivalent: AppConstants.menuKeyEquivalentSettings
        )
        settingsItem.target = self

        let quitItem = NSMenuItem(
            title: AppConstants.menuTitleQuit,
            action: #selector(handleQuit),
            keyEquivalent: AppConstants.menuKeyEquivalentQuit
        )
        quitItem.target = self

        menu.addItem(hudMenuItem)
        menu.addItem(visibilityMenuItem)
        menu.addItem(sensingMenuItem)
        menu.addItem(.separator())
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)
        statusItem.menu = menu
    }

    /// 响应菜单栏切换 HUD 浮现态点击事件。
    @objc private func handleToggleHUD() {
        onToggleHUD?()
    }

    /// 响应菜单栏显示或隐藏桌面画布点击事件。
    @objc private func handleToggleVisibility() {
        onToggleVisibility?()
    }

    /// 响应菜单栏暂停或恢复本地感知点击事件。
    @objc private func handleToggleSensing() {
        updateSensingPaused(!isSensingPaused)
        onToggleSensingPaused?(isSensingPaused)
    }

    /// 响应菜单栏打开原生设置窗口点击事件。
    @objc private func handleOpenSettings() {
        onOpenSettings?()
    }

    /// 响应菜单栏退出应用程序点击事件。
    @objc private func handleQuit() {
        onQuit?()
    }
}

// 管理 macOS 系统菜单栏常驻状态图标、隐身图标优先级与桌面画布快捷控制菜单。
import AppKit
import SmartDesktopCore

/// 控制系统菜单栏状态图标、快捷热键文案同步及历史抽屉与编辑模式派发。
@MainActor
public final class StatusBarController: NSObject {
    public private(set) var isSensingPaused: Bool = false
    public private(set) var isCanvasVisible: Bool = true
    public private(set) var isHiddenByMirroring: Bool = false
    public private(set) var hotKeyConflictMessage: String?
    public var onToggleHUD: (() -> Void)?
    public var onToggleVisibility: (() -> Void)?
    public var onOpenDrawer: (() -> Void)?
    public var onEnterEditMode: (() -> Void)?
    public var onExportPreset: (() -> Void)?
    public var onImportPreset: (() -> Void)?
    public var onToggleSensingPaused: ((Bool) -> Void)?
    public var onCheckForUpdates: (() -> Void)?
    public var onOpenSettings: (() -> Void)?
    public var onQuit: (() -> Void)?

    private let statusItem: NSStatusItem
    private let hotKeyConflictMenuItem: NSMenuItem
    private let hotKeyConflictSeparator: NSMenuItem
    private let hudMenuItem: NSMenuItem
    private let visibilityMenuItem: NSMenuItem
    private let drawerMenuItem: NSMenuItem
    private let editModeMenuItem: NSMenuItem
    private let exportPresetMenuItem: NSMenuItem
    private let importPresetMenuItem: NSMenuItem
    private let sensingMenuItem: NSMenuItem
    private let checkForUpdatesMenuItem: NSMenuItem
    private var currentWindowMode: WindowMode = .desktop
    private var currentHotKeyDisplay: String = CoreConstants.defaultHotKeyDisplay
    private var currentStealthHotKeyPreset: StealthHotKeyPreset = .optionShiftH

    /// 初始化系统菜单栏状态项并组装全部控制菜单条目。
    override public init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        hotKeyConflictMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        hotKeyConflictMenuItem.isEnabled = false
        hotKeyConflictMenuItem.isHidden = true
        hotKeyConflictSeparator = NSMenuItem.separator()
        hotKeyConflictSeparator.isHidden = true
        hudMenuItem = NSMenuItem(
            title: AppConstants.menuTitleEnterHUD,
            action: #selector(handleToggleHUD),
            keyEquivalent: ""
        )
        visibilityMenuItem = NSMenuItem(
            title: AppConstants.menuTitleStealthHide,
            action: #selector(handleToggleVisibility),
            keyEquivalent: ""
        )
        drawerMenuItem = NSMenuItem(
            title: AppConstants.menuTitleOpenDrawer,
            action: #selector(handleOpenDrawer),
            keyEquivalent: ""
        )
        editModeMenuItem = NSMenuItem(
            title: AppConstants.menuTitleEnterEditMode,
            action: #selector(handleEnterEditMode),
            keyEquivalent: ""
        )
        exportPresetMenuItem = NSMenuItem(
            title: AppConstants.menuTitleExportPreset,
            action: #selector(handleExportPreset),
            keyEquivalent: ""
        )
        importPresetMenuItem = NSMenuItem(
            title: AppConstants.menuTitleImportPreset,
            action: #selector(handleImportPreset),
            keyEquivalent: ""
        )
        sensingMenuItem = NSMenuItem(
            title: AppConstants.menuTitlePauseSensing,
            action: #selector(handleToggleSensing),
            keyEquivalent: ""
        )
        checkForUpdatesMenuItem = NSMenuItem(
            title: AppConstants.menuTitleCheckForUpdates,
            action: #selector(handleCheckForUpdates),
            keyEquivalent: ""
        )
        super.init()
        visibilityMenuItem.title = visibilityMenuTitle
        configureStatusButton()
        configureMenu()
    }

    /// 返回按隐身优先于暂停再回退正常态计算的当前状态栏 SF Symbol 名称。
    public var currentStatusSymbolName: String {
        if !isCanvasVisible {
            return AppConstants.statusBarSymbolHidden
        }
        return isSensingPaused
            ? AppConstants.statusBarSymbolPaused
            : AppConstants.statusBarSymbolActive
    }

    /// 返回结合当前可见状态、镜像自动隐身状态与隐身快捷键预设的菜单项展示文案。
    public var visibilityMenuTitle: String {
        let baseTitle: String = if isHiddenByMirroring {
            AppConstants.menuTitleMirroringHiddenShow
        } else if isCanvasVisible {
            AppConstants.menuTitleStealthHide
        } else {
            AppConstants.menuTitleStealthShow
        }
        guard currentStealthHotKeyPreset != .disabled else {
            return baseTitle
        }
        return String(
            format: AppConstants.menuTitleWithShortcutFormat,
            baseTitle,
            currentStealthHotKeyPreset.displayName
        )
    }

    /// 返回包含隐身、镜像自动隐身、暂停感知与全局热键冲突提示的状态栏按钮悬浮说明文案。
    public var currentStatusTooltip: String {
        let baseTooltip: String = if isHiddenByMirroring {
            AppConstants.statusBarTooltipMirroringHidden
        } else if !isCanvasVisible {
            AppConstants.statusBarTooltipHidden
        } else if isSensingPaused {
            AppConstants.statusBarTooltipPaused
        } else {
            AppConstants.statusBarAccessibilityTitle
        }
        guard let hotKeyConflictMessage else {
            return baseTooltip
        }
        return "\(baseTooltip)\n\(hotKeyConflictMessage)"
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

    /// 同步当前一键隐身快捷键预设并刷新菜单栏隐身或恢复条目展示文本。
    public func updateStealthHotKeyPreset(_ preset: StealthHotKeyPreset) {
        currentStealthHotKeyPreset = preset
        visibilityMenuItem.title = visibilityMenuTitle
    }

    /// 同步桌面画布可见性并实时更新状态栏隐身图标与菜单文案。
    public func updateCanvasVisibility(_ isVisible: Bool) {
        isHiddenByMirroring = false
        isCanvasVisible = isVisible
        visibilityMenuItem.title = visibilityMenuTitle
        configureStatusButton()
    }

    /// 结合显式隐身与镜像自动隐身状态同步状态栏视觉指示，隐身下临时呼出 HUD 不误亮常驻图标。
    public func updateDesktopHiddenState(
        isCanvasVisible: Bool,
        isUserHidden: Bool,
        isHiddenByMirroring: Bool
    ) {
        self.isHiddenByMirroring = isHiddenByMirroring && !isUserHidden
        self.isCanvasVisible = isCanvasVisible && !isUserHidden && !isHiddenByMirroring
        visibilityMenuItem.title = visibilityMenuTitle
        configureStatusButton()
    }

    /// 同步全局热键注册冲突描述列表并在菜单顶部与按钮提示文案中展示明确告警。
    public func updateHotKeyConflicts(_ conflicts: [String]) {
        if conflicts.isEmpty {
            hotKeyConflictMessage = nil
            hotKeyConflictMenuItem.title = ""
            hotKeyConflictMenuItem.isHidden = true
            hotKeyConflictSeparator.isHidden = true
        } else {
            let joined = conflicts.joined(separator: AppConstants.statusBarHotKeyConflictSeparator)
            let notice = String(format: AppConstants.statusBarHotKeyConflictFormat, joined)
            hotKeyConflictMessage = notice
            hotKeyConflictMenuItem.title = notice
            hotKeyConflictMenuItem.isHidden = false
            hotKeyConflictSeparator.isHidden = false
        }
        configureStatusButton()
    }

    /// 同步自动感知暂停状态并更新状态栏图标与菜单文案。
    public func updateSensingPaused(_ paused: Bool) {
        isSensingPaused = paused
        sensingMenuItem.title = paused
            ? AppConstants.menuTitleResumeSensing
            : AppConstants.menuTitlePauseSensing
        configureStatusButton()
    }

    /// 同步发现的可更新版本号并动态切换菜单栏检查更新条目文案。
    public func updateAvailableVersion(_ version: String?) {
        if let version, !version.isEmpty {
            checkForUpdatesMenuItem.title = String(
                format: AppConstants.menuTitleUpdateAvailableFormat,
                version
            )
        } else {
            checkForUpdatesMenuItem.title = AppConstants.menuTitleCheckForUpdates
        }
    }

    /// 配置状态栏按钮的模板 SF Symbol 图标与无障碍标题。
    private func configureStatusButton() {
        guard let button = statusItem.button else {
            return
        }
        let image = NSImage(
            systemSymbolName: currentStatusSymbolName,
            accessibilityDescription: AppConstants.statusBarAccessibilityTitle
        )
        image?.isTemplate = true
        button.image = image
        button.toolTip = currentStatusTooltip
    }

    /// 绑定菜单项目标对象并挂载下拉控制菜单。
    private func configureMenu() {
        let menu = NSMenu()
        hudMenuItem.target = self
        visibilityMenuItem.target = self
        drawerMenuItem.target = self
        editModeMenuItem.target = self
        exportPresetMenuItem.target = self
        importPresetMenuItem.target = self
        sensingMenuItem.target = self
        checkForUpdatesMenuItem.target = self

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

        menu.addItem(hotKeyConflictMenuItem)
        menu.addItem(hotKeyConflictSeparator)
        menu.addItem(hudMenuItem)
        menu.addItem(visibilityMenuItem)
        menu.addItem(.separator())
        menu.addItem(drawerMenuItem)
        menu.addItem(editModeMenuItem)
        menu.addItem(.separator())
        menu.addItem(exportPresetMenuItem)
        menu.addItem(importPresetMenuItem)
        menu.addItem(.separator())
        menu.addItem(sensingMenuItem)
        menu.addItem(checkForUpdatesMenuItem)
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)
        statusItem.menu = menu
    }

    /// 响应菜单栏切换 HUD 浮现态点击事件。
    @objc private func handleToggleHUD() {
        onToggleHUD?()
    }

    /// 响应菜单栏一键隐身或恢复显示桌面点击事件。
    @objc private func handleToggleVisibility() {
        onToggleVisibility?()
    }

    /// 响应菜单栏打开历史收纳抽屉点击事件。
    @objc private func handleOpenDrawer() {
        onOpenDrawer?()
    }

    /// 响应菜单栏进入桌面布局编辑模式点击事件。
    @objc private func handleEnterEditMode() {
        onEnterEditMode?()
    }

    /// 响应菜单栏打开桌面方案导出弹窗点击事件。
    @objc private func handleExportPreset() {
        onExportPreset?()
    }

    /// 响应菜单栏打开方案包文件选择与零信任导入预览点击事件。
    @objc private func handleImportPreset() {
        onImportPreset?()
    }

    /// 响应菜单栏暂停或恢复本地感知点击事件。
    @objc private func handleToggleSensing() {
        updateSensingPaused(!isSensingPaused)
        onToggleSensingPaused?(isSensingPaused)
    }

    /// 响应菜单栏点击检查更新或发现新版本条目事件。
    @objc private func handleCheckForUpdates() {
        onCheckForUpdates?()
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

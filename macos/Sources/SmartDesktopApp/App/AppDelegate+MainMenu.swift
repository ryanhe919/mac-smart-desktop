// 扩展 AppDelegate 装配应用级主菜单快捷键、原生弹窗前自动退 HUD、热键冲突提示与隐身状态同步。
import AppKit
import SmartDesktopCore

/// 为 AppDelegate 扩展标准 macOS 编辑与窗口主菜单、弹窗前置 HUD 退出与热键/状态栏联动能力。
extension AppDelegate {
    /// 装配并安装包含 App、Edit 与 Window 的应用主菜单以恢复全站标准快捷键。
    public func installMainMenu() {
        let mainMenu = NSMenu()
        mainMenu.addItem(makeAppMenuItem())
        mainMenu.addItem(makeEditMenuItem())
        let windowMenuItem = makeWindowMenuItem()
        mainMenu.addItem(windowMenuItem)
        NSApplication.shared.mainMenu = mainMenu
        NSApplication.shared.windowsMenu = windowMenuItem.submenu
    }

    /// 在展示任意原生系统窗口或面板前自动退出 HUD 态以防浮动全屏层遮挡原生窗口。
    public func dismissHUDForNativeWindowIfNeeded() {
        if windowController?.windowMode == .hud {
            windowController?.exitHUDMode(restorePreviousApp: false)
        }
    }

    /// 响应主菜单偏好设置快捷键，先退出 HUD 态再前置展示原生设置窗口。
    @objc func handleMainMenuOpenSettings() {
        dismissHUDForNativeWindowIfNeeded()
        settingsWindowController?.showWindow()
    }

    /// 按持久化偏好注册双全局热键，记录注册冲突警告并将冲突状态同步至状态栏提示。
    func applyGlobalHotKeys(preferences: UserPreferences) {
        let hudRegistered = hotKeyController?.registerHotKey(preset: preferences.hudHotKeyPreset) ?? true
        let stealthRegistered = hotKeyController?.registerStealthHotKey(preset: preferences.stealthHotKeyPreset) ?? true
        let conflicts = hotKeyController?.activeConflictDescriptions ?? []
        if !hudRegistered || !stealthRegistered {
            AppLogger.warning(
                category: .window,
                "Global hotkey registration encountered conflict",
                detail: conflicts.joined(separator: AppConstants.statusBarHotKeyConflictSeparator)
            )
        }
        statusBarController?.updateHotKeyConflicts(conflicts)
    }

    /// 结合桌面窗口的显式隐身与镜像自动隐身状态同步状态栏图标与菜单文案。
    func syncStatusBarVisibilityState() {
        guard let controller = windowController else {
            return
        }
        statusBarController?.updateDesktopHiddenState(
            isCanvasVisible: controller.isCanvasVisible,
            isUserHidden: controller.isUserHidden,
            isHiddenByMirroring: controller.isHiddenByMirroring
        )
    }

    /// 绑定系统菜单栏各操作项到窗口控制、画布指令、采集暂停、设置面板与退出动作。
    func bindStatusBarActions() {
        statusBarController?.onToggleHUD = { [weak self] in
            self?.windowController?.toggleHUD()
        }
        statusBarController?.onToggleVisibility = { [weak self] in
            self?.windowController?.toggleVisibility()
        }
        statusBarController?.onOpenDrawer = { [weak self] in
            self?.windowController?.prepareForDrawerPresentation()
            self?.bridgeRouter?.pushCanvasCommand(.openDrawer)
        }
        statusBarController?.onEnterEditMode = { [weak self] in
            self?.windowController?.prepareForDesktopEditMode()
            self?.bridgeRouter?.pushCanvasCommand(.enterEditMode)
        }
        statusBarController?.onToggleSensingPaused = { [weak self] paused in
            self?.isSensingPaused = paused
            self?.settingsWindowController?.updateSensingPaused(paused)
            Task { [weak self] in
                await self?.collectorCoordinator?.setPaused(paused)
                await self?.rustPluginHost?.setPaused(paused)
            }
        }
        statusBarController?.onOpenSettings = { [weak self] in
            self?.dismissHUDForNativeWindowIfNeeded()
            self?.settingsWindowController?.showWindow()
        }
        statusBarController?.onQuit = {
            NSApplication.shared.terminate(nil)
        }
    }

    /// 构建包含偏好设置与退出应用条目的顶层 App 菜单项。
    private func makeAppMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: AppConstants.mainMenuTitleApp, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: AppConstants.mainMenuTitleApp)
        let settingsItem = NSMenuItem(
            title: AppConstants.menuTitleOpenSettings,
            action: #selector(handleMainMenuOpenSettings),
            keyEquivalent: AppConstants.menuKeyEquivalentSettings
        )
        settingsItem.target = self
        let quitItem = NSMenuItem(
            title: AppConstants.menuTitleQuit,
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: AppConstants.menuKeyEquivalentQuit
        )
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)
        item.submenu = menu
        return item
    }

    /// 构建绑定标准 responder action 的编辑菜单项以支持撤销、重做、剪贴板与全选。
    private func makeEditMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: AppConstants.mainMenuTitleEdit, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: AppConstants.mainMenuTitleEdit)
        let redoItem = NSMenuItem(
            title: AppConstants.mainMenuItemRedo,
            action: Selector(AppConstants.mainMenuSelectorRedo),
            keyEquivalent: AppConstants.mainMenuKeyUndo
        )
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(
            NSMenuItem(
                title: AppConstants.mainMenuItemUndo,
                action: Selector(AppConstants.mainMenuSelectorUndo),
                keyEquivalent: AppConstants.mainMenuKeyUndo
            )
        )
        menu.addItem(redoItem)
        menu.addItem(.separator())
        let standardItems: [(String, Selector, String)] = [
            (AppConstants.mainMenuItemCut, #selector(NSText.cut(_:)), AppConstants.mainMenuKeyCut),
            (AppConstants.mainMenuItemCopy, #selector(NSText.copy(_:)), AppConstants.mainMenuKeyCopy),
            (AppConstants.mainMenuItemPaste, #selector(NSText.paste(_:)), AppConstants.mainMenuKeyPaste),
            (AppConstants.mainMenuItemSelectAll, #selector(NSText.selectAll(_:)), AppConstants.mainMenuKeySelectAll),
        ]
        for (title, action, key) in standardItems {
            menu.addItem(NSMenuItem(title: title, action: action, keyEquivalent: key))
        }
        item.submenu = menu
        return item
    }

    /// 构建绑定最小化与关闭窗口标准动作的顶层窗口菜单项。
    private func makeWindowMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: AppConstants.mainMenuTitleWindow, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: AppConstants.mainMenuTitleWindow)
        menu.addItem(
            NSMenuItem(
                title: AppConstants.mainMenuItemMinimize,
                action: #selector(NSWindow.performMiniaturize(_:)),
                keyEquivalent: AppConstants.mainMenuKeyMinimize
            )
        )
        menu.addItem(
            NSMenuItem(
                title: AppConstants.mainMenuItemCloseWindow,
                action: #selector(NSWindow.performClose(_:)),
                keyEquivalent: AppConstants.mainMenuKeyCloseWindow
            )
        )
        item.submenu = menu
        return item
    }
}

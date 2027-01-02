// 扩展桌面窗口控制器实现多显示器拓扑采集、窗口工作区对齐与外接镜像自动隐身机制。
import AppKit
import CoreGraphics
import OSLog
import SmartDesktopCore

/// 为 DesktopWindowController 扩展多屏策略、屏幕参数监听与镜像投屏自动隐身能力。
extension DesktopWindowController {
    /// 读取当前系统已连接全部物理显示器并转换为无头描述符列表。
    public static func systemScreenDescriptors() -> [ScreenDescriptor] {
        let mainDisplayId = CGMainDisplayID()
        let numberKey = NSDeviceDescriptionKey(AppConstants.screenNumberDeviceDescriptionKey)
        return NSScreen.screens.enumerated().map { index, screen in
            let displayId = (screen.deviceDescription[numberKey] as? NSNumber)?.uint32Value ?? 0
            let isPrimary = displayId != 0 ? (displayId == mainDisplayId) : (index == 0)
            let isMirrored = displayId != 0 && CGDisplayIsInMirrorSet(displayId) != 0
            return ScreenDescriptor(
                displayId: displayId,
                name: screen.localizedName,
                frame: screenRect(from: screen.frame),
                visibleFrame: screenRect(from: screen.visibleFrame),
                isPrimary: isPrimary,
                isMirrored: isMirrored
            )
        }
    }

    /// 返回当前已连接显示器的无头描述符快照列表。
    public func currentScreenDescriptors() -> [ScreenDescriptor] {
        screensProvider()
    }

    /// 返回供设置页多屏选择器展示的显示器标识与名称列表。
    public func availableDisplayItems() -> [(id: UInt32, name: String)] {
        screensProvider().map { (id: $0.displayId, name: $0.name) }
    }

    /// 解析当前桌面画布所绑定的物理显示器供壁纸亮度与色调采样优先使用。
    public func desktopTargetScreen() -> NSScreen? {
        let numberKey = NSDeviceDescriptionKey(AppConstants.screenNumberDeviceDescriptionKey)
        if let preferredDisplayId,
           let matched = NSScreen.screens.first(where: {
               ($0.deviceDescription[numberKey] as? NSNumber)?.uint32Value == preferredDisplayId
           }) {
            return matched
        }
        if windowMode == .desktop, let windowScreen = window.screen {
            return windowScreen
        }
        if let resolvedId = DisplaySelectionResolver.resolveDesktopScreen(
               screens: screensProvider(),
               preferredDisplayId: preferredDisplayId
           )?.displayId,
           resolvedId != 0,
           let matched = NSScreen.screens.first(where: {
               ($0.deviceDescription[numberKey] as? NSNumber)?.uint32Value == resolvedId
           }) {
            return matched
        }
        return window.screen ?? NSScreen.screens.first
    }

    /// 同步多屏与镜像自动隐身偏好设置并立即重算窗口屏幕位置与可见性。
    public func applyDisplayPreferences(
        preferredDisplayId: UInt32?,
        hudFollowsMouseScreen: Bool,
        autoHideOnMirroring: Bool
    ) {
        let didEnableMirroringAutoHide = !self.autoHideOnMirroring && autoHideOnMirroring
        self.preferredDisplayId = preferredDisplayId
        self.hudFollowsMouseScreen = hudFollowsMouseScreen
        self.autoHideOnMirroring = autoHideOnMirroring
        if didEnableMirroringAutoHide {
            userOverrodeMirroringHide = false
        }
        synchronizeDisplayState(notifyScreensChanged: false)
    }

    /// 响应系统屏幕参数变更并刷新可选显示器列表、镜像自动隐身与窗口位置。
    public func handleScreenParametersChanged() {
        synchronizeDisplayState(notifyScreensChanged: true)
    }

    /// 监听系统显示器分辨率、插拔与镜像拓扑变更通知。
    func installScreenObserver() {
        guard screenObserver == nil else {
            return
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleScreenParametersChanged()
            }
        }
    }

    /// 根据当前屏幕拓扑同步可选列表、镜像自动隐身及当前模式对应的窗口工作区边界。
    func synchronizeDisplayState(notifyScreensChanged: Bool) {
        let screens = screensProvider()
        if notifyScreensChanged {
            onScreensChanged?(screens)
        }
        evaluateMirroringAutoHide(for: screens)
        applyWindowFrame(for: resolveScreenForCurrentMode(from: screens))
    }

    /// 按当前桌面态或 HUD 态解析窗口应归属的目标显示器描述符。
    func resolveScreenForCurrentMode(from screens: [ScreenDescriptor]) -> ScreenDescriptor? {
        switch windowMode {
        case .hud:
            DisplaySelectionResolver.resolveHUDScreen(
                screens: screens,
                mousePoint: currentMouseScreenPoint(),
                preferredDisplayId: preferredDisplayId,
                hudFollowsMouseScreen: hudFollowsMouseScreen
            )
        case .desktop:
            DisplaySelectionResolver.resolveDesktopScreen(
                screens: screens,
                preferredDisplayId: preferredDisplayId
            )
        }
    }

    /// 将当前鼠标坐标转换为无头领域层使用的全局屏幕坐标点。
    func currentMouseScreenPoint() -> ScreenPoint {
        let location = mouseLocationProvider()
        return ScreenPoint(x: Double(location.x), y: Double(location.y))
    }

    /// 按目标显示器描述符的可用工作区矩形同步画布窗口边界并刷新点击穿透。
    func applyWindowFrame(for descriptor: ScreenDescriptor?) {
        let frame = descriptor.map { Self.nsRect(from: $0.visibleFrame) } ?? Self.fallbackWindowFrame()
        if window.frame != frame {
            removeHUDEnterTransition()
            layeredContentView.glassBackdropView.clearTransientAnimations()
            window.setFrame(frame, display: true)
        }
        refreshMouseCapture(forScreenPoint: mouseLocationProvider())
    }

    /// 计算画布窗口应覆盖的目标 NSScreen 可用工作区矩形。
    static func targetFrame(for screen: NSScreen?) -> NSRect {
        if let targetScreen = screen ?? NSScreen.screens.first {
            return targetScreen.visibleFrame
        }
        return fallbackWindowFrame()
    }

    /// 将画布窗口边界同步对齐至目标显示器的工作区可用矩形。
    public func updateWindowFrame(for screen: NSScreen? = NSScreen.main) {
        let frame = Self.targetFrame(for: screen)
        if window.frame != frame {
            removeHUDEnterTransition()
            layeredContentView.glassBackdropView.clearTransientAnimations()
        }
        window.setFrame(frame, display: true)
        refreshMouseCapture(forScreenPoint: mouseLocationProvider())
    }

    /// 执行实际窗口显隐切换、退场焦点清理并通知外部可见性回调。
    func applyEffectiveVisibility(_ visible: Bool) {
        isCanvasVisible = visible
        if visible {
            applyWindowFrame(for: resolveScreenForCurrentMode(from: screensProvider()))
            window.orderFront(nil)
            refreshMouseCapture(forScreenPoint: mouseLocationProvider())
        } else {
            cancelDeferredMousePassthrough()
            removeHUDEnterTransition()
            layeredContentView.glassBackdropView.clearTransientAnimations()
            if windowMode == .hud {
                exitHUDMode()
            } else if isDesktopOverlayFocused || window.allowsKeyFocus || window.isKeyWindow {
                dismissDesktopOverlayFocus()
            } else {
                window.allowsKeyFocus = false
            }
            window.orderOut(nil)
        }
        onCanvasVisibilityChanged?(isCanvasVisible)
    }

    /// 在退出 HUD 返回桌面态时恢复手动或镜像隐身态并同步可见性回调。
    func applyDesktopVisibilityAfterHUDExit(
        screens: [ScreenDescriptor],
        wasVisible: Bool,
        shouldRestoreHidden: Bool
    ) {
        let mirroredAutoHidden = autoHideOnMirroring
            && DisplaySelectionResolver.hasMirroredDisplay(screens: screens)
            && !userOverrodeMirroringHide
        if isUserHidden || mirroredAutoHidden {
            if mirroredAutoHidden, !isUserHidden {
                isHiddenByMirroring = true
            }
            isCanvasVisible = false
            removeHUDEnterTransition()
            layeredContentView.glassBackdropView.clearTransientAnimations()
            window.orderOut(nil)
            if wasVisible || shouldRestoreHidden {
                onCanvasVisibilityChanged?(false)
            }
            return
        }
        if isCanvasVisible {
            window.orderFront(nil)
        } else {
            removeHUDEnterTransition()
            layeredContentView.glassBackdropView.clearTransientAnimations()
            window.orderOut(nil)
        }
    }

    /// 评估镜像投屏状态并在开启策略时执行自动隐身或非用户隐藏态的自动恢复。
    private func evaluateMirroringAutoHide(for screens: [ScreenDescriptor]) {
        let mirrored = DisplaySelectionResolver.hasMirroredDisplay(screens: screens)
        if !mirrored {
            userOverrodeMirroringHide = false
        }
        if autoHideOnMirroring, mirrored {
            guard !userOverrodeMirroringHide else {
                return
            }
            if !isHiddenByMirroring {
                isHiddenByMirroring = true
                if isCanvasVisible {
                    applyEffectiveVisibility(false)
                }
                logger.info("Auto-hid desktop canvas due to active display mirroring")
            }
            return
        }
        if isHiddenByMirroring {
            isHiddenByMirroring = false
            if !isUserHidden, !isCanvasVisible {
                applyEffectiveVisibility(true)
                logger.info("Auto-restored desktop canvas after display mirroring ended")
            }
        }
    }

    /// 将 AppKit 屏幕矩形转换为无头领域层的 ScreenRect 模型。
    private static func screenRect(from rect: NSRect) -> ScreenRect {
        ScreenRect(
            minX: Double(rect.minX),
            minY: Double(rect.minY),
            width: Double(rect.width),
            height: Double(rect.height)
        )
    }

    /// 将无头领域层的 ScreenRect 模型还原为 AppKit NSRect 矩形。
    private static func nsRect(from rect: ScreenRect) -> NSRect {
        NSRect(
            x: rect.minX,
            y: rect.minY,
            width: rect.width,
            height: rect.height
        )
    }

    /// 返回缺少系统显示器信息时兜底使用的默认窗口工作区矩形。
    private static func fallbackWindowFrame() -> NSRect {
        NSRect(
            x: 0,
            y: 0,
            width: AppConstants.defaultWindowWidth,
            height: AppConstants.defaultWindowHeight
        )
    }
}

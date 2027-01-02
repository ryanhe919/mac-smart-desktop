// 协调桌面画布窗口的双态切换、焦点归还、多屏路由、镜像隐身与点击穿透控制。
import AppKit
import OSLog
import SmartDesktopCore

/// 管理桌面层与 HUD 浮现态生命周期、多屏策略与鼠标点击穿透的窗口控制器。
@MainActor
public final class DesktopWindowController {
    public let window: DesktopCanvasWindow
    public let layeredContentView: DesktopLayeredContentView
    public private(set) var windowMode: WindowMode = .desktop
    public private(set) var isCanvasReady: Bool = false
    public internal(set) var isCanvasVisible: Bool = true
    public var hudFollowsMouseScreen: Bool = true
    public var preferredDisplayId: UInt32?
    public var autoHideOnMirroring: Bool = true
    public internal(set) var isHiddenByMirroring: Bool = false
    public internal(set) var isUserHidden: Bool = false
    public var onWindowModeChanged: ((WindowMode) -> Void)?
    public var onCanvasVisibilityChanged: ((Bool) -> Void)?
    public var onScreensChanged: (([ScreenDescriptor]) -> Void)?
    public var screensProvider: @MainActor () -> [ScreenDescriptor] = {
        DesktopWindowController.systemScreenDescriptors()
    }

    public var mouseLocationProvider: @MainActor () -> NSPoint = { NSEvent.mouseLocation }

    /// 返回窗口底层承载原生液态玻璃底座的背板视图。
    public var glassBackdropView: NativeGlassBackdropView {
        layeredContentView.glassBackdropView
    }

    let logger = AppLogger.logger(for: .window)
    let evaluator = HitRegionEvaluator()
    var userOverrodeMirroringHide: Bool = false
    var screenObserver: NSObjectProtocol?
    var previousActiveApp: NSRunningApplication?
    var hitRegions: [HitRegion] = []
    var isDraggingWidget: Bool = false
    var isDesktopOverlayFocused: Bool = false
    var shouldRestoreHiddenOnHUDExit: Bool = false
    var globalMouseMonitor: Any?
    var localMouseMonitor: Any?
    var localKeyMonitor: Any?
    var resignKeyObserver: NSObjectProtocol?
    var pendingMousePassthroughTask: Task<Void, Never>?

    /// 保持既有桌面浮层聚焦标志的兼容访问入口供实景捕获与测试共用。
    var isDesktopPromptFocused: Bool {
        get { isDesktopOverlayFocused }
        set { isDesktopOverlayFocused = newValue }
    }

    /// 使用画布内容视图与可选目标显示器创建桌面窗口控制器。
    public init(contentView: NSView, screen: NSScreen? = NSScreen.main) {
        let initialFrame = Self.targetFrame(for: screen)
        let contentBounds = NSRect(origin: .zero, size: initialFrame.size)
        window = DesktopCanvasWindow(contentRect: initialFrame)
        layeredContentView = DesktopLayeredContentView(frame: contentBounds, foregroundContentView: contentView)
        window.contentView = layeredContentView
        window.onEscapePressed = { [weak self] in
            guard let self, windowMode == .hud, !isCanvasReady else {
                return false
            }
            exitHUDMode()
            return true
        }
    }

    /// 标记画布是否已完成 canvas.ready 握手以决定是否将 HUD Escape 退出权完全交由前端 9 级栈。
    public func markCanvasReady(_ ready: Bool) {
        isCanvasReady = ready
    }

    /// 首次将透明画布窗口呈现在目标显示器桌面层之上，若处于镜像自动隐身态则保持隐藏。
    public func showInitialDesktop() {
        isUserHidden = false
        isHiddenByMirroring = false
        userOverrodeMirroringHide = false
        shouldRestoreHiddenOnHUDExit = false
        isDesktopOverlayFocused = false
        windowMode = .desktop
        window.allowsKeyFocus = false
        window.level = DesktopCanvasWindow.desktopLayerLevel
        let screens = screensProvider()
        onScreensChanged?(screens)
        applyWindowFrame(for: DisplaySelectionResolver.resolveDesktopScreen(
            screens: screens,
            preferredDisplayId: preferredDisplayId
        ))
        if autoHideOnMirroring, DisplaySelectionResolver.hasMirroredDisplay(screens: screens) {
            isHiddenByMirroring = true
            applyEffectiveVisibility(false)
            logger.info("Desktop canvas kept hidden on launch due to active mirroring")
            return
        }
        isCanvasVisible = true
        window.orderFront(nil)
        refreshMouseCapture(forScreenPoint: mouseLocationProvider())
        onCanvasVisibilityChanged?(true)
        logger.info("Desktop canvas window presented in desktop mode")
    }

    /// 启动全局与本地鼠标、未就绪兜底按键、焦点失活以及显示器布局变更监听。
    public func startMonitoring() {
        installMouseMonitors()
        installLocalEscapeFallbackMonitor()
        installScreenObserver()
        installResignKeyObserver()
    }

    /// 停止并释放全部鼠标、键盘、延迟穿透任务、焦点失活及屏幕参数监听器。
    public func stopMonitoring() {
        cancelDeferredMousePassthrough()
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
        if let monitor = localMouseMonitor {
            NSEvent.removeMonitor(monitor)
            localMouseMonitor = nil
        }
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }
        if let observer = resignKeyObserver {
            NotificationCenter.default.removeObserver(observer)
            resignKeyObserver = nil
        }
    }

    /// 在静默桌面态与一键浮现 HUD 态之间来回切换。
    public func toggleHUD() {
        switch windowMode {
        case .desktop:
            enterHUDMode()
        case .hud:
            exitHUDMode()
        }
    }

    /// 记录当前前台应用、将窗口移至解析后的 HUD 显示器并提升为可聚焦浮层，不改写既有隐身状态。
    public func enterHUDMode() {
        guard windowMode != .hud else {
            return
        }
        cancelDeferredMousePassthrough()
        let wasVisible = isCanvasVisible
        let screens = screensProvider()
        shouldRestoreHiddenOnHUDExit = !wasVisible
        isCanvasVisible = true
        isDesktopOverlayFocused = false
        capturePreviousFrontmostApp()
        let hudScreen = DisplaySelectionResolver.resolveHUDScreen(
            screens: screens,
            mousePoint: currentMouseScreenPoint(),
            preferredDisplayId: preferredDisplayId,
            hudFollowsMouseScreen: hudFollowsMouseScreen
        )
        applyWindowFrame(for: hudScreen)
        windowMode = .hud
        window.allowsKeyFocus = true
        window.level = .floating
        window.ignoresMouseEvents = false
        activateAppForKeyFocus()
        window.makeKeyAndOrderFront(nil)
        animateHUDEnterTransitionIfNeeded()
        if !wasVisible {
            onCanvasVisibilityChanged?(true)
        }
        onWindowModeChanged?(.hud)
        logger.info("Entered HUD mode")
    }

    /// 退回静默桌面层、还原目标显示器与隐身态，并按需归还焦点至先前前台应用。
    public func exitHUDMode(restorePreviousApp: Bool = true) {
        guard windowMode != .desktop else {
            return
        }
        cancelDeferredMousePassthrough()
        removeHUDEnterTransition()
        let wasVisible = isCanvasVisible
        let shouldRestoreHidden = shouldRestoreHiddenOnHUDExit
        shouldRestoreHiddenOnHUDExit = false
        isDesktopOverlayFocused = false
        windowMode = .desktop
        window.allowsKeyFocus = false
        window.level = DesktopCanvasWindow.desktopLayerLevel
        let screens = screensProvider()
        let desktopScreen = DisplaySelectionResolver.resolveDesktopScreen(
            screens: screens,
            preferredDisplayId: preferredDisplayId
        )
        applyWindowFrame(for: desktopScreen)
        applyDesktopVisibilityAfterHUDExit(
            screens: screens,
            wasVisible: wasVisible,
            shouldRestoreHidden: shouldRestoreHidden
        )
        refreshMouseCapture(forScreenPoint: mouseLocationProvider())
        if restorePreviousApp {
            restorePreviousFrontmostApp()
        } else {
            previousActiveApp = nil
        }
        onWindowModeChanged?(.desktop)
        logger.info("Returned to desktop mode")
    }

    /// 确保画布可见、无抢焦退出 HUD、重置旧焦点标记并赋予前景画布键盘焦点以进入桌面编辑态。
    public func prepareForDesktopEditMode() {
        if !isCanvasVisible || isUserHidden || isHiddenByMirroring {
            setCanvasVisible(true)
        }
        if windowMode == .hud {
            exitHUDMode(restorePreviousApp: false)
        }
        isDesktopOverlayFocused = false
        capturePreviousFrontmostApp()
        window.allowsKeyFocus = true
        activateAppForKeyFocus()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(layeredContentView.foregroundContentView)
        logger.info("Prepared desktop canvas window with key focus for edit mode")
    }

    /// 在不强行切换当前窗口模式的前提下为打开历史收纳抽屉准备可见性与键盘焦点。
    public func prepareForDrawerPresentation() {
        if windowMode == .hud {
            window.allowsKeyFocus = true
            activateAppForKeyFocus()
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(layeredContentView.foregroundContentView)
            return
        }
        prepareForDesktopEditMode()
    }

    /// 在原生模态面板关闭后按当前窗口模式或桌面活跃浮层恢复画布键盘焦点。
    public func restoreCanvasFocusIfNeeded() {
        guard isCanvasVisible else {
            return
        }
        if windowMode == .hud {
            window.allowsKeyFocus = true
            activateAppForKeyFocus()
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(layeredContentView.foregroundContentView)
            return
        }
        if hasFocusableDesktopOverlay(in: hitRegions) {
            isDesktopOverlayFocused = true
            window.allowsKeyFocus = true
            activateAppForKeyFocus()
            window.makeKey()
            window.makeFirstResponder(layeredContentView.foregroundContentView)
        }
    }

    /// 切换桌面画布窗口的可见与隐身状态并返回切换后的可见性。
    @discardableResult
    public func toggleVisibility() -> Bool {
        let targetVisible = isUserHidden || isHiddenByMirroring || !isCanvasVisible
        setCanvasVisible(targetVisible)
        return isCanvasVisible
    }

    /// 按用户显式意图显示或隐藏桌面画布窗口，始终优先于镜像自动隐身并触发状态回调。
    public func setCanvasVisible(_ visible: Bool) {
        let mirrored = DisplaySelectionResolver.hasMirroredDisplay(screens: screensProvider())
        shouldRestoreHiddenOnHUDExit = false
        if visible {
            isUserHidden = false
            isHiddenByMirroring = false
            userOverrodeMirroringHide = mirrored
        } else {
            isUserHidden = true
            isHiddenByMirroring = false
            userOverrodeMirroringHide = false
        }
        applyEffectiveVisibility(visible)
    }

    /// 更新画布上报的活跃热区与拖拽标志并同步玻璃底座、浮层焦点与点击穿透状态。
    public func updateHitRegions(_ regions: [HitRegion], isDragging: Bool) {
        hitRegions = regions
        isDraggingWidget = isDragging
        layeredContentView.glassBackdropView.updateRegions(regions, isDragging: isDragging)
        syncDesktopOverlayFocus(for: regions)
        refreshMouseCapture(forScreenPoint: mouseLocationProvider())
    }

    /// 同步系统明暗外观、减弱动效与降低透明度状态至底层原生玻璃底座。
    public func updateThemeState(_ theme: ThemeState) {
        layeredContentView.glassBackdropView.updateThemeState(theme)
        if theme.reducedMotion {
            removeHUDEnterTransition()
        }
    }

    /// 同步系统降低透明度无障碍开关以控制原生透明玻璃底座显隐。
    public func updateReducedTransparency(_ reduced: Bool) {
        layeredContentView.glassBackdropView.setReducedTransparency(reduced)
    }

    /// 根据指定屏幕鼠标坐标重算并同步窗口的鼠标事件穿透属性。
    public func refreshMouseCapture(forScreenPoint point: NSPoint) {
        guard windowMode == .desktop else {
            cancelDeferredMousePassthrough()
            applyIgnoresMouseEvents(false)
            return
        }
        let shouldCapture = shouldCaptureMouse(forScreenPoint: point)
        if shouldCapture {
            cancelDeferredMousePassthrough()
        }
        applyIgnoresMouseEvents(!shouldCapture)
    }
}

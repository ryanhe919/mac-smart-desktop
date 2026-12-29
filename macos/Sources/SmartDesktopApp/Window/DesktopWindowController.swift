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
    var userOverrodeMirroringHide: Bool = false
    var screenObserver: NSObjectProtocol?

    private let evaluator = HitRegionEvaluator()
    private var previousActiveApp: NSRunningApplication?
    var hitRegions: [HitRegion] = []
    var isDraggingWidget: Bool = false
    var isDesktopPromptFocused: Bool = false
    private var shouldRestoreHiddenOnHUDExit: Bool = false
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var resignKeyObserver: NSObjectProtocol?

    /// 使用画布内容视图与可选目标显示器创建桌面窗口控制器。
    public init(contentView: NSView, screen: NSScreen? = NSScreen.main) {
        let initialFrame = Self.targetFrame(for: screen)
        let contentBounds = NSRect(origin: .zero, size: initialFrame.size)
        window = DesktopCanvasWindow(contentRect: initialFrame)
        layeredContentView = DesktopLayeredContentView(frame: contentBounds, foregroundContentView: contentView)
        window.contentView = layeredContentView
        window.onEscapePressed = { [weak self] in
            guard let self, windowMode == .hud else {
                return false
            }
            exitHUDMode()
            return true
        }
    }

    /// 首次将透明画布窗口呈现在目标显示器桌面层之上，若处于镜像自动隐身态则保持隐藏。
    public func showInitialDesktop() {
        isUserHidden = false
        isHiddenByMirroring = false
        userOverrodeMirroringHide = false
        shouldRestoreHiddenOnHUDExit = false
        isDesktopPromptFocused = false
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

    /// 启动全局与本地鼠标、按键、焦点失活以及显示器布局变更监听。
    public func startMonitoring() {
        installMouseMonitors()
        installLocalEscapeMonitor()
        installScreenObserver()
        installResignKeyObserver()
    }

    /// 停止并释放全部鼠标、键盘、焦点失活及屏幕参数监听器。
    public func stopMonitoring() {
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
        let wasVisible = isCanvasVisible
        let screens = screensProvider()
        shouldRestoreHiddenOnHUDExit = !wasVisible
        isCanvasVisible = true
        isDesktopPromptFocused = false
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
        NSApplication.shared.activate()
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
        removeHUDEnterTransition()
        let wasVisible = isCanvasVisible
        let shouldRestoreHidden = shouldRestoreHiddenOnHUDExit
        shouldRestoreHiddenOnHUDExit = false
        isDesktopPromptFocused = false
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

    /// 确保画布可见、无抢焦退出 HUD 并赋予前景画布键盘焦点以支持桌面布局编辑与 Esc 退出。
    public func prepareForDesktopEditMode() {
        if !isCanvasVisible || isUserHidden || isHiddenByMirroring {
            setCanvasVisible(true)
        }
        if windowMode == .hud {
            exitHUDMode(restorePreviousApp: false)
        }
        window.allowsKeyFocus = true
        NSApplication.shared.activate()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(layeredContentView.foregroundContentView)
        logger.info("Prepared desktop canvas window with key focus for edit mode")
    }

    /// 切换桌面画布窗口的可见与隐身状态并返回切换后的可见性。
    @discardableResult
    public func toggleVisibility() -> Bool {
        setCanvasVisible(!isCanvasVisible)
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

    /// 更新画布上报的活跃热区与拖拽标志并同步玻璃底座、微调焦点与点击穿透状态。
    public func updateHitRegions(_ regions: [HitRegion], isDragging: Bool) {
        hitRegions = regions
        isDraggingWidget = isDragging
        layeredContentView.glassBackdropView.updateRegions(regions, isDragging: isDragging)
        syncDesktopPromptFocus(for: regions)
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
            applyIgnoresMouseEvents(false)
            return
        }
        let frame = window.frame
        let windowRect = ScreenRect(
            minX: Double(frame.minX),
            minY: Double(frame.minY),
            width: Double(frame.width),
            height: Double(frame.height)
        )
        let screenPoint = ScreenPoint(x: Double(point.x), y: Double(point.y))
        let shouldCapture = evaluator.shouldCaptureMouse(
            atScreenPoint: screenPoint,
            windowFrame: windowRect,
            regions: hitRegions,
            isDragging: isDraggingWidget
        )
        applyIgnoresMouseEvents(!shouldCapture)
    }

    /// 根据桌面态微调输入条热区的显隐变化自动获取或归还键盘焦点。
    private func syncDesktopPromptFocus(for regions: [HitRegion]) {
        guard windowMode == .desktop else {
            return
        }
        let hasPromptBar = regions.contains { $0.id == AppConstants.promptBarHitRegionId }
        if hasPromptBar, !isDesktopPromptFocused {
            activateDesktopPromptFocus()
        } else if !hasPromptBar, isDesktopPromptFocused {
            dismissDesktopPromptFocus()
        }
    }

    /// 在桌面层级保持不变的前提下激活窗口焦点并将响应者指向前景画布视图。
    private func activateDesktopPromptFocus() {
        isDesktopPromptFocused = true
        capturePreviousFrontmostApp()
        window.allowsKeyFocus = true
        NSApplication.shared.activate()
        window.makeKey()
        window.makeFirstResponder(layeredContentView.foregroundContentView)
        logger.info("Activated desktop prompt bar key focus")
    }

    /// 在桌面态微调输入条关闭后收回键盘焦点并向先前前台应用归还控制权。
    func dismissDesktopPromptFocus() {
        let shouldRestoreFocus = window.isKeyWindow
        window.allowsKeyFocus = false
        if shouldRestoreFocus {
            window.resignKey()
        }
        isDesktopPromptFocused = false
        if shouldRestoreFocus {
            restorePreviousFrontmostApp()
        } else {
            previousActiveApp = nil
        }
        logger.info("Dismissed desktop prompt bar key focus")
    }

    /// 安装全局与本地鼠标监听器以同步点击穿透并在桌面态左键命中时即时激活焦点。
    private func installMouseMonitors() {
        let globalMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        let localMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .leftMouseDragged, .leftMouseUp]
        if globalMouseMonitor == nil {
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: globalMask) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else {
                        return
                    }
                    refreshMouseCapture(forScreenPoint: mouseLocationProvider())
                }
            }
        }
        if localMouseMonitor == nil {
            localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: localMask) { [weak self] event in
                MainActor.assumeIsolated {
                    self?.handleLocalMouseEvent(event)
                }
                return event
            }
        }
    }

    /// 处理本地鼠标事件，刷新点击穿透并在桌面态左键命中画布窗口时激活键盘焦点。
    private func handleLocalMouseEvent(_ event: NSEvent) {
        refreshMouseCapture(forScreenPoint: mouseLocationProvider())
        guard windowMode == .desktop,
              event.type == .leftMouseDown,
              event.window === window
        else {
            return
        }
        if !NSApplication.shared.isActive {
            capturePreviousFrontmostApp()
        }
        window.allowsKeyFocus = true
        NSApplication.shared.activate()
        window.makeKey()
    }

    /// 安装本地键盘监听器以在 HUD 态响应 Escape 退出操作。
    private func installLocalEscapeMonitor() {
        guard localKeyMonitor == nil else {
            return
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let consumed = MainActor.assumeIsolated {
                guard let controller = self,
                      controller.windowMode == .hud,
                      keyCode == AppConstants.escapeKeyCode
                else {
                    return false
                }
                controller.exitHUDMode()
                return true
            }
            return consumed ? nil : event
        }
    }

    /// 监听桌面画布窗口失焦事件以便在桌面态自动收回键盘焦点权限。
    private func installResignKeyObserver() {
        guard resignKeyObserver == nil else {
            return
        }
        resignKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleWindowDidResignKey()
            }
        }
    }

    /// 在桌面态画布窗口失去焦点后自动关闭可聚焦状态并清理无效的前台应用缓存。
    private func handleWindowDidResignKey() {
        guard windowMode == .desktop else {
            return
        }
        window.allowsKeyFocus = false
        if !isDesktopPromptFocused {
            previousActiveApp = nil
        }
    }

    /// 记录切换焦点之前的前台非本进程应用以便后续归还焦点。
    private func capturePreviousFrontmostApp() {
        let currentPid = ProcessInfo.processInfo.processIdentifier
        guard let frontmost = NSWorkspace.shared.frontmostApplication,
              frontmost.processIdentifier != currentPid
        else {
            return
        }
        previousActiveApp = frontmost
    }

    /// 在退出 HUD 后将系统焦点交还给先前记录的前台应用。
    private func restorePreviousFrontmostApp() {
        previousActiveApp?.activate()
        previousActiveApp = nil
    }

    /// 仅在穿透状态变化时写入窗口属性以减少多余系统交互。
    private func applyIgnoresMouseEvents(_ ignores: Bool) {
        if window.ignoresMouseEvents != ignores {
            window.ignoresMouseEvents = ignores
        }
    }
}

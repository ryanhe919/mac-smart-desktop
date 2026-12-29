// 协调桌面画布窗口的双态切换、焦点归还、屏幕同步与点击穿透控制。
import AppKit
import OSLog
import SmartDesktopCore

/// 管理桌面层与 HUD 浮现态生命周期及鼠标点击穿透的窗口控制器。
@MainActor
public final class DesktopWindowController {
    public let window: DesktopCanvasWindow
    public let layeredContentView: DesktopLayeredContentView
    public private(set) var windowMode: WindowMode = .desktop
    public private(set) var isCanvasVisible: Bool = true
    public var onWindowModeChanged: ((WindowMode) -> Void)?

    /// 返回窗口底层承载原生液态玻璃底座的背板视图。
    public var glassBackdropView: NativeGlassBackdropView {
        layeredContentView.glassBackdropView
    }

    private let evaluator = HitRegionEvaluator()
    private let logger = AppLogger.logger(for: .window)
    private var previousActiveApp: NSRunningApplication?
    private var hitRegions: [HitRegion] = []
    private var isDraggingWidget: Bool = false
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var screenObserver: NSObjectProtocol?

    /// 使用画布内容视图与可选目标显示器创建桌面窗口控制器。
    public init(contentView: NSView, screen: NSScreen? = NSScreen.main) {
        let initialFrame = Self.targetFrame(for: screen)
        let contentBounds = NSRect(origin: .zero, size: initialFrame.size)
        window = DesktopCanvasWindow(contentRect: initialFrame)
        layeredContentView = DesktopLayeredContentView(frame: contentBounds, foregroundContentView: contentView)
        window.contentView = layeredContentView
        window.onEscapePressed = { [weak self] in
            self?.exitHUDMode()
        }
    }

    /// 首次将透明画布窗口呈现在系统桌面图标层之上。
    public func showInitialDesktop() {
        isCanvasVisible = true
        windowMode = .desktop
        window.allowsKeyFocus = false
        window.level = DesktopCanvasWindow.desktopLayerLevel
        window.orderFront(nil)
        refreshMouseCapture(forScreenPoint: NSEvent.mouseLocation)
        logger.info("Desktop canvas window presented in desktop mode")
    }

    /// 启动全局与本地鼠标移动、Escape 按键以及显示器布局变更监听。
    public func startMonitoring() {
        installMouseMonitors()
        installLocalEscapeMonitor()
        installScreenObserver()
    }

    /// 停止并释放全部鼠标、键盘及屏幕参数监听器。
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

    /// 记录当前前台应用并将桌面画布提升为可聚焦的 HUD 浮层。
    public func enterHUDMode() {
        guard windowMode != .hud else {
            return
        }
        isCanvasVisible = true
        capturePreviousFrontmostApp()
        windowMode = .hud
        window.allowsKeyFocus = true
        window.level = .floating
        window.ignoresMouseEvents = false
        NSApplication.shared.activate()
        window.makeKeyAndOrderFront(nil)
        onWindowModeChanged?(.hud)
        logger.info("Entered HUD mode")
    }

    /// 退回静默桌面层恢复点击穿透，并将焦点归还至先前前台应用。
    public func exitHUDMode() {
        guard windowMode != .desktop else {
            return
        }
        windowMode = .desktop
        window.allowsKeyFocus = false
        window.level = DesktopCanvasWindow.desktopLayerLevel
        if isCanvasVisible {
            window.orderFront(nil)
        } else {
            window.orderOut(nil)
        }
        refreshMouseCapture(forScreenPoint: NSEvent.mouseLocation)
        restorePreviousFrontmostApp()
        onWindowModeChanged?(.desktop)
        logger.info("Returned to desktop mode")
    }

    /// 切换桌面画布窗口的可见与隐身状态并返回切换后的可见性。
    @discardableResult
    public func toggleVisibility() -> Bool {
        setCanvasVisible(!isCanvasVisible)
        return isCanvasVisible
    }

    /// 按指定布尔值显式显示或隐藏桌面画布窗口。
    public func setCanvasVisible(_ visible: Bool) {
        isCanvasVisible = visible
        if visible {
            window.orderFront(nil)
            refreshMouseCapture(forScreenPoint: NSEvent.mouseLocation)
        } else {
            if windowMode == .hud {
                exitHUDMode()
            }
            window.orderOut(nil)
        }
    }

    /// 更新画布上报的活跃热区与拖拽标志并同步底层玻璃底座与点击穿透状态。
    public func updateHitRegions(_ regions: [HitRegion], isDragging: Bool) {
        hitRegions = regions
        isDraggingWidget = isDragging
        layeredContentView.glassBackdropView.updateRegions(regions, isDragging: isDragging)
        refreshMouseCapture(forScreenPoint: NSEvent.mouseLocation)
    }

    /// 同步系统明暗外观、减弱动效与降低透明度状态至底层原生玻璃底座。
    public func updateThemeState(_ theme: ThemeState) {
        layeredContentView.glassBackdropView.updateThemeState(theme)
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

    /// 将画布窗口边界同步对齐至目标显示器的工作区可用矩形。
    public func updateWindowFrame(for screen: NSScreen? = NSScreen.main) {
        let frame = Self.targetFrame(for: screen)
        window.setFrame(frame, display: true)
        refreshMouseCapture(forScreenPoint: NSEvent.mouseLocation)
    }

    /// 安装全局与本地鼠标移动和拖拽监听器以实时切换点击穿透。
    private func installMouseMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        if globalMouseMonitor == nil {
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshMouseCapture(forScreenPoint: NSEvent.mouseLocation)
                }
            }
        }
        if localMouseMonitor == nil {
            localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
                MainActor.assumeIsolated {
                    self?.refreshMouseCapture(forScreenPoint: NSEvent.mouseLocation)
                }
                return event
            }
        }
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
                      keyCode == AppConstants.escapeKeyCode else {
                    return false
                }
                controller.exitHUDMode()
                return true
            }
            return consumed ? nil : event
        }
    }

    /// 监听显示器分辨率与工作区变更并同步窗口尺寸。
    private func installScreenObserver() {
        guard screenObserver == nil else {
            return
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateWindowFrame(for: NSScreen.main)
            }
        }
    }

    /// 记录进入 HUD 之前的前台非本进程应用以便退出时归还焦点。
    private func capturePreviousFrontmostApp() {
        let currentPid = ProcessInfo.processInfo.processIdentifier
        let frontmost = NSWorkspace.shared.frontmostApplication
        previousActiveApp = frontmost?.processIdentifier == currentPid ? nil : frontmost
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

    /// 计算画布窗口应覆盖的目标显示器可用工作区矩形。
    private static func targetFrame(for screen: NSScreen?) -> NSRect {
        if let targetScreen = screen ?? NSScreen.screens.first {
            return targetScreen.visibleFrame
        }
        return NSRect(
            x: 0,
            y: 0,
            width: AppConstants.defaultWindowWidth,
            height: AppConstants.defaultWindowHeight
        )
    }
}

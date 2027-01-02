// 扩展桌面窗口控制器实现精准浮层键盘焦点、强制前台激活、延迟穿透防悬停卡死与未就绪兜底按键监听。
import AppKit
import OSLog
import SmartDesktopCore

/// 为 DesktopWindowController 扩展桌面浮层焦点协调、本地/全局输入监听与强制前台激活能力。
extension DesktopWindowController {
    /// 强制前置激活当前无 Dock 常驻应用以确保从其他前台应用切入时必获键盘焦点。
    func activateAppForKeyFocus() {
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    /// 判断给定交互热区列表中是否存在需要键盘焦点的桌面浮层表面。
    func hasFocusableDesktopOverlay(in regions: [HitRegion]) -> Bool {
        regions.contains { region in
            guard let id = region.id else {
                return false
            }
            return AppConstants.desktopFocusableOverlayHitRegionIds.contains(id)
        }
    }

    /// 根据桌面态需焦点浮层热区的显隐变化自动获取或归还键盘焦点。
    func syncDesktopOverlayFocus(for regions: [HitRegion]) {
        guard windowMode == .desktop else {
            return
        }
        let hasOverlay = hasFocusableDesktopOverlay(in: regions)
        if hasOverlay, !isDesktopOverlayFocused {
            activateDesktopOverlayFocus()
        } else if !hasOverlay, isDesktopOverlayFocused {
            dismissDesktopOverlayFocus()
        }
    }

    /// 在桌面层级保持不变的前提下激活窗口焦点并将第一响应者指向前景画布视图。
    func activateDesktopOverlayFocus() {
        isDesktopOverlayFocused = true
        capturePreviousFrontmostApp()
        window.allowsKeyFocus = true
        activateAppForKeyFocus()
        window.makeKey()
        window.makeFirstResponder(layeredContentView.foregroundContentView)
        logger.info("Activated desktop overlay key focus")
    }

    /// 在桌面态所有需焦点浮层关闭后收回聚焦权限并归还前台应用，绝不直接调用 resignKey。
    func dismissDesktopOverlayFocus() {
        let shouldRestoreFocus = window.isKeyWindow
        window.allowsKeyFocus = false
        isDesktopOverlayFocused = false
        if shouldRestoreFocus {
            if previousActiveApp != nil {
                restorePreviousFrontmostApp()
            } else {
                NSApplication.shared.deactivate()
            }
        } else {
            previousActiveApp = nil
        }
        logger.info("Dismissed desktop overlay key focus")
    }

    /// 安装全局与本地鼠标监听器以同步点击穿透并在桌面态左右键命中画布时即时激活焦点。
    func installMouseMonitors() {
        let globalMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        let localMask: NSEvent.EventTypeMask = [
            .mouseMoved,
            .leftMouseDown,
            .rightMouseDown,
            .leftMouseDragged,
            .leftMouseUp,
        ]
        if globalMouseMonitor == nil {
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: globalMask) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleGlobalMouseEvent()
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

    /// 在桌面可见态同步全局鼠标点击穿透，处于 HUD、不可见或空热区穿透态时直接短路返回。
    private func handleGlobalMouseEvent() {
        guard windowMode == .desktop, isCanvasVisible else {
            return
        }
        if hitRegions.isEmpty, !isDraggingWidget, window.ignoresMouseEvents {
            return
        }
        refreshMouseCapture(forScreenPoint: mouseLocationProvider())
    }

    /// 处理本地鼠标事件：离界移动延后切穿透保 mouseleave 送达，桌面态左右键命中画布时强制聚焦。
    func handleLocalMouseEvent(_ event: NSEvent) {
        let screenPoint = mouseLocationProvider()
        if event.type == .mouseMoved, windowMode == .desktop {
            handleDesktopLocalMouseMoved(at: screenPoint)
            return
        }
        let shouldCapture = refreshMouseCapture(forScreenPoint: screenPoint)
        guard windowMode == .desktop,
              event.type == .leftMouseDown || event.type == .rightMouseDown,
              event.window === window,
              shouldCapture
        else {
            return
        }
        if !NSApplication.shared.isActive {
            capturePreviousFrontmostApp()
        }
        window.allowsKeyFocus = true
        activateAppForKeyFocus()
        window.makeKey()
    }

    /// 安装仅在画布尚未就绪或崩溃时生效的 HUD Escape 安全兜底监听器，正常态完全透传给 WebView。
    func installLocalEscapeFallbackMonitor() {
        guard localKeyMonitor == nil else {
            return
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let targetWindow = event.window
            let consumed = MainActor.assumeIsolated {
                guard let controller = self,
                      controller.windowMode == .hud,
                      !controller.isCanvasReady,
                      targetWindow === controller.window,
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
    func installResignKeyObserver() {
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

    /// 根据当前窗口边界与热区集合判定给定屏幕鼠标位置是否应捕获鼠标事件。
    func shouldCaptureMouse(forScreenPoint point: NSPoint) -> Bool {
        let frame = window.frame
        let windowRect = ScreenRect(
            minX: Double(frame.minX),
            minY: Double(frame.minY),
            width: Double(frame.width),
            height: Double(frame.height)
        )
        let screenPoint = ScreenPoint(x: Double(point.x), y: Double(point.y))
        return evaluator.shouldCaptureMouse(
            atScreenPoint: screenPoint,
            windowFrame: windowRect,
            regions: hitRegions,
            isDragging: isDraggingWidget
        )
    }

    /// 取消已排队的延迟切穿透任务以防鼠标回入热区或切态时误切穿透。
    func cancelDeferredMousePassthrough() {
        pendingMousePassthroughTask?.cancel()
        pendingMousePassthroughTask = nil
    }

    /// 记录切换焦点之前的前台非本进程应用以便后续归还焦点。
    func capturePreviousFrontmostApp() {
        let currentPid = ProcessInfo.processInfo.processIdentifier
        guard let frontmost = NSWorkspace.shared.frontmostApplication,
              frontmost.processIdentifier != currentPid
        else {
            return
        }
        previousActiveApp = frontmost
    }

    /// 在退出 HUD 或释放桌面浮层焦点后将系统焦点交还给先前记录的前台应用。
    func restorePreviousFrontmostApp() {
        previousActiveApp?.activate()
        previousActiveApp = nil
    }

    /// 仅在穿透状态变化时写入窗口属性以减少多余系统交互。
    func applyIgnoresMouseEvents(_ ignores: Bool) {
        if window.ignoresMouseEvents != ignores {
            window.ignoresMouseEvents = ignores
        }
    }

    /// 处理桌面态本地鼠标移动：移出热区前先放行当前事件送达 WebView 再异步切回穿透。
    private func handleDesktopLocalMouseMoved(at screenPoint: NSPoint) {
        if shouldCaptureMouse(forScreenPoint: screenPoint) {
            cancelDeferredMousePassthrough()
            applyIgnoresMouseEvents(false)
            return
        }
        if !window.ignoresMouseEvents {
            scheduleDeferredMousePassthrough()
            return
        }
        applyIgnoresMouseEvents(true)
    }

    /// 安排单帧异步穿透切换任务以便本帧 mouseMoved 先完整抵达 WKWebView 触发 mouseleave。
    private func scheduleDeferredMousePassthrough() {
        guard pendingMousePassthroughTask == nil else {
            return
        }
        pendingMousePassthroughTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: AppConstants.mousePassthroughDeferNanos)
            guard !Task.isCancelled, let self else {
                return
            }
            self.pendingMousePassthroughTask = nil
            self.refreshMouseCapture(forScreenPoint: self.mouseLocationProvider())
        }
    }

    /// 在桌面态画布窗口失去焦点后自动关闭可聚焦状态并清理无效的前台应用缓存。
    private func handleWindowDidResignKey() {
        guard windowMode == .desktop else {
            return
        }
        window.allowsKeyFocus = false
        if !isDesktopOverlayFocused {
            previousActiveApp = nil
        }
    }
}

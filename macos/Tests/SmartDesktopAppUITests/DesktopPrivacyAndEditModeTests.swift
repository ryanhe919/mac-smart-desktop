// 验证桌面窗口控制器在隐身防暴露、镜像覆盖、桌面编辑模式焦点与 Escape 按键透传场景的回归行为。
import AppKit
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 允许成为窗口第一响应者的测试前景视图以模拟真实 WKWebView 的键盘焦点行为。
@MainActor
private final class FocusableForegroundView: NSView {
    /// 声明支持成为窗口键盘第一响应者。
    override var acceptsFirstResponder: Bool {
        true
    }
}

/// 记录沿响应链透传而来的 Escape 键盘按下事件以验证窗口是否消费事件。
@MainActor
private final class EscapeTrackingResponder: NSResponder {
    private(set) var keyDownCount: Int = 0

    /// 记录透传抵达的键盘按下事件而不触发系统蜂鸣提示。
    override func keyDown(with _: NSEvent) {
        keyDownCount += 1
    }
}

/// 在主线程内承载可变屏幕拓扑的可变容器以向窗口控制器注入动态显示状态。
@MainActor
private final class PrivacyDisplayEnv {
    var screens: [ScreenDescriptor]

    /// 使用初始屏幕列表初始化隐私场景显示环境容器。
    init(screens: [ScreenDescriptor]) {
        self.screens = screens
    }
}

/// 覆盖镜像隐身 HUD 防暴露、用户隐身恢复、toggleVisibility 覆盖、编辑模式焦点与 Escape 消费的测试套件。
@Suite(.serialized)
@MainActor
struct DesktopPrivacyAndEditModeTests {
    /// 验证镜像自动隐身中经 HUD 临时偷看并退出后自动恢复隐身、绝不暴露桌面且回调 false。
    @Test
    func mirroringHiddenPeekViaHUDRestoresHiddenOnExit() {
        _ = NSApplication.shared
        let env = PrivacyDisplayEnv(screens: [makePrimaryScreen(), makeExternalScreen(isMirrored: true)])
        let controller = makeController(env: env)
        defer { teardownController(controller) }
        var visibilityEvents: [Bool] = []
        controller.onCanvasVisibilityChanged = { visibilityEvents.append($0) }

        controller.showInitialDesktop()
        #expect(controller.isHiddenByMirroring == true)
        #expect(controller.isCanvasVisible == false)

        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        #expect(controller.isCanvasVisible == true)
        #expect(visibilityEvents.last == true)

        controller.exitHUDMode()
        #expect(controller.windowMode == .desktop)
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isHiddenByMirroring == true)
        #expect(visibilityEvents.last == false)
    }

    /// 验证用户手动隐身中经 HUD 临时偷看并退出后自动恢复手动隐身态且回调 false。
    @Test
    func userHiddenPeekViaHUDRestoresHiddenOnExit() {
        _ = NSApplication.shared
        let env = PrivacyDisplayEnv(screens: [makePrimaryScreen()])
        let controller = makeController(env: env)
        defer { teardownController(controller) }
        var visibilityEvents: [Bool] = []
        controller.onCanvasVisibilityChanged = { visibilityEvents.append($0) }

        controller.showInitialDesktop()
        controller.setCanvasVisible(false)
        #expect(controller.isUserHidden == true)
        #expect(controller.isCanvasVisible == false)

        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        #expect(controller.isCanvasVisible == true)

        controller.exitHUDMode()
        #expect(controller.windowMode == .desktop)
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isUserHidden == true)
        #expect(visibilityEvents.last == false)
    }

    /// 验证镜像自动隐身中调用 toggleVisibility 恢复可见后不再被镜像通知强藏直至断开并重连镜像。
    @Test
    func toggleVisibilityOverridesMirroringHideUntilDisconnectAndReMirror() {
        _ = NSApplication.shared
        let normal = [makePrimaryScreen(), makeExternalScreen(isMirrored: false)]
        let mirrored = [makePrimaryScreen(), makeExternalScreen(isMirrored: true)]
        let env = PrivacyDisplayEnv(screens: mirrored)
        let controller = makeController(env: env)
        defer { teardownController(controller) }

        controller.showInitialDesktop()
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isHiddenByMirroring == true)

        let nowVisible = controller.toggleVisibility()
        #expect(nowVisible == true)
        #expect(controller.isCanvasVisible == true)
        #expect(controller.isHiddenByMirroring == false)

        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == true)
        #expect(controller.isHiddenByMirroring == false)

        env.screens = normal
        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == true)

        env.screens = mirrored
        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isHiddenByMirroring == true)
    }

    /// 验证在手动隐身与镜像自动隐身态调用 prepareForDesktopEditMode 均恢复可见桌面态并聚焦前景视图。
    @Test
    func prepareForDesktopEditModeRevealsHiddenStatesAndFocusesForeground() {
        _ = NSApplication.shared
        let normalEnv = PrivacyDisplayEnv(screens: [makePrimaryScreen()])
        let manualController = makeController(env: normalEnv)
        defer { teardownController(manualController) }
        manualController.showInitialDesktop()
        manualController.setCanvasVisible(false)

        manualController.prepareForDesktopEditMode()
        assertDesktopEditReady(manualController)

        let mirroredEnv = PrivacyDisplayEnv(screens: [makePrimaryScreen(), makeExternalScreen(isMirrored: true)])
        let mirroredController = makeController(env: mirroredEnv)
        defer { teardownController(mirroredController) }
        mirroredController.showInitialDesktop()
        #expect(mirroredController.isHiddenByMirroring == true)

        mirroredController.prepareForDesktopEditMode()
        assertDesktopEditReady(mirroredController)
    }

    /// 验证在 HUD 态调用 prepareForDesktopEditMode 退出 HUD、保持可见并将第一响应者指向前景视图。
    @Test
    func prepareForDesktopEditModeExitsHUDAndFocusesForeground() {
        _ = NSApplication.shared
        let env = PrivacyDisplayEnv(screens: [makePrimaryScreen()])
        let controller = makeController(env: env)
        defer { teardownController(controller) }

        controller.showInitialDesktop()
        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)

        controller.prepareForDesktopEditMode()
        assertDesktopEditReady(controller)
    }

    /// 验证 DesktopCanvasWindow.onEscapePressed 桌面态返回 false 不吞按键、HUD 态返回 true 消费按键。
    @Test
    func desktopCanvasWindowEscapePassThroughInDesktopAndConsumesInHUD() throws {
        _ = NSApplication.shared
        let env = PrivacyDisplayEnv(screens: [makePrimaryScreen()])
        let controller = makeController(env: env)
        defer { teardownController(controller) }
        let tracker = EscapeTrackingResponder()
        controller.window.nextResponder = tracker
        let escapeEvent = try makeEscapeKeyEvent()
        controller.showInitialDesktop()
        #expect(controller.window.onEscapePressed?() == false)
        let originalOnEscape = controller.window.onEscapePressed
        var escapeProbeCount = 0
        controller.window.onEscapePressed = {
            escapeProbeCount += 1
            return originalOnEscape?() ?? false
        }
        controller.window.keyDown(with: escapeEvent)
        #expect(controller.windowMode == .desktop)
        #expect(escapeProbeCount >= 1)
        #expect(tracker.keyDownCount == 1 || escapeProbeCount == 2)
        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        controller.window.cancelOperation(nil)
        #expect(controller.windowMode == .desktop)
        controller.enterHUDMode()
        escapeProbeCount = 0
        let beforeKeyDownCount = tracker.keyDownCount
        controller.window.keyDown(with: escapeEvent)
        #expect(controller.windowMode == .desktop)
        #expect(escapeProbeCount == 1)
        #expect(tracker.keyDownCount == beforeKeyDownCount)
    }

    /// 统一断言窗口控制器已就绪于可见桌面编辑态且前景画布视图获得键盘第一响应者。
    private func assertDesktopEditReady(_ controller: DesktopWindowController) {
        #expect(controller.isCanvasVisible == true)
        #expect(controller.isUserHidden == false)
        #expect(controller.isHiddenByMirroring == false)
        #expect(controller.windowMode == .desktop)
        #expect(controller.window.allowsKeyFocus == true)
        #expect(controller.window.firstResponder === controller.layeredContentView.foregroundContentView)
    }

    /// 构造带可聚焦前景视图与注入屏幕环境的桌面窗口控制器。
    private func makeController(env: PrivacyDisplayEnv) -> DesktopWindowController {
        let controller = DesktopWindowController(contentView: FocusableForegroundView())
        controller.window.animationBehavior = .none
        controller.screensProvider = { env.screens }
        controller.mouseLocationProvider = {
            NSPoint(x: AppUITestConstants.cursorOnPrimaryX, y: AppUITestConstants.cursorOnPrimaryY)
        }
        return controller
    }

    /// 构造标准的 Escape 键按下 NSEvent 测试事件。
    private func makeEscapeKeyEvent() throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: AppUITestConstants.escapeKeyCharacter,
                charactersIgnoringModifiers: AppUITestConstants.escapeKeyCharacter,
                isARepeat: false,
                keyCode: AppConstants.escapeKeyCode
            )
        )
    }

    /// 停止全部监听器并将测试窗口撤出屏幕。
    private func teardownController(_ controller: DesktopWindowController) {
        controller.stopMonitoring()
        CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
    }

    /// 构造标准主显示器无头描述符。
    private func makePrimaryScreen() -> ScreenDescriptor {
        ScreenDescriptor(
            displayId: AppUITestConstants.primaryScreenId,
            name: AppUITestConstants.primaryScreenName,
            frame: ScreenRect(
                minX: 0,
                minY: 0,
                width: AppUITestConstants.primaryFrameWidth,
                height: AppUITestConstants.primaryFrameHeight
            ),
            visibleFrame: ScreenRect(
                minX: 0,
                minY: AppUITestConstants.primaryVisibleMinY,
                width: AppUITestConstants.primaryFrameWidth,
                height: AppUITestConstants.primaryVisibleHeight
            ),
            isPrimary: true,
            isMirrored: false
        )
    }

    /// 构造可选镜像态的外接显示器无头描述符。
    private func makeExternalScreen(isMirrored: Bool) -> ScreenDescriptor {
        ScreenDescriptor(
            displayId: AppUITestConstants.externalScreenId,
            name: AppUITestConstants.externalScreenName,
            frame: ScreenRect(
                minX: AppUITestConstants.externalOriginX,
                minY: 0,
                width: AppUITestConstants.externalFrameWidth,
                height: AppUITestConstants.externalFrameHeight
            ),
            visibleFrame: ScreenRect(
                minX: AppUITestConstants.externalOriginX,
                minY: 0,
                width: AppUITestConstants.externalFrameWidth,
                height: AppUITestConstants.externalVisibleHeight
            ),
            isPrimary: false,
            isMirrored: isMirrored
        )
    }
}

// 验证双全局热键独立分发与安全析构、多屏 HUD 路由切换及外接镜像自动隐身四场景状态机。
import AppKit
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 在主线程内承载可变测试屏幕拓扑与鼠标位置以消除 Sendable 闭包捕获告警。
@MainActor
private final class DisplayEnvironmentBox {
    var screens: [ScreenDescriptor]
    var mouse: NSPoint

    /// 使用初始屏幕列表与光标坐标初始化测试显示环境容器。
    init(screens: [ScreenDescriptor], mouse: NSPoint) {
        self.screens = screens
        self.mouse = mouse
    }
}

/// 覆盖 GlobalHotKeyController 与 DesktopWindowController 多屏及镜像隐身状态机的测试套件。
@Suite(.serialized)
@MainActor
struct HotKeyAndDisplayWindowTests {
    /// 验证 GlobalHotKeyController 按事件编号独立派发 HUD 与隐身回调且 .disabled 隔离注销。
    @Test
    func globalHotKeyControllerDispatchesIndependentlyAndIsolatesDisabledStealth() {
        let controller = GlobalHotKeyController()
        defer { controller.unregister() }

        var hudTriggerCount = 0
        var stealthTriggerCount = 0
        controller.onHotKeyTriggered = { hudTriggerCount += 1 }
        controller.onStealthHotKeyTriggered = { stealthTriggerCount += 1 }

        controller.handleTriggered(hotKeyId: AppConstants.hotKeyIdentifier)
        #expect(hudTriggerCount == 1)
        #expect(stealthTriggerCount == 0)

        controller.handleTriggered(hotKeyId: AppConstants.stealthHotKeyIdentifier)
        #expect(hudTriggerCount == 1)
        #expect(stealthTriggerCount == 1)

        controller.handleTriggered(hotKeyId: AppUITestConstants.unknownHotKeyIdentifier)
        #expect(hudTriggerCount == 1)
        #expect(stealthTriggerCount == 1)

        _ = controller.registerHotKey(preset: .optionSpace)
        _ = controller.registerStealthHotKey(preset: .optionShiftH)
        #expect(controller.registerStealthHotKey(preset: .disabled) == true)

        controller.handleTriggered(hotKeyId: AppConstants.hotKeyIdentifier)
        #expect(hudTriggerCount == 2)
        controller.unregisterStealthHotKey()
        controller.unregisterHUDHotKey()
    }

    /// 验证注册双全局热键后直接释放 GlobalHotKeyController 实例时 deinit 安全清理且不崩溃。
    @Test
    func globalHotKeyControllerDeinitAfterRegistrationReleasesCleanly() {
        weak var weakController: GlobalHotKeyController?
        do {
            let controller = GlobalHotKeyController()
            weakController = controller
            _ = controller.registerHotKey(preset: .optionSpace)
            _ = controller.registerStealthHotKey(preset: .optionShiftH)
        }
        #expect(weakController == nil)
    }

    /// 验证多屏开启 HUD 跟随光标时窗口移至光标所在外接屏并在退出后还原主显示器。
    @Test
    func desktopWindowControllerRoutesHUDToMouseScreenAndRestoresDesktopScreen() {
        _ = NSApplication.shared
        let primary = makePrimaryScreen()
        let external = makeExternalScreen()
        let env = DisplayEnvironmentBox(
            screens: [primary, external],
            mouse: NSPoint(x: AppUITestConstants.cursorOnExternalX, y: AppUITestConstants.cursorOnExternalY)
        )
        let controller = makeDisplayController(env: env)
        defer { teardownController(controller) }

        controller.showInitialDesktop()
        #expect(controller.window.frame == nsRect(from: primary.visibleFrame))

        controller.hudFollowsMouseScreen = true
        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        #expect(controller.window.frame == nsRect(from: external.visibleFrame))

        controller.exitHUDMode()
        #expect(controller.windowMode == .desktop)
        #expect(controller.window.frame == nsRect(from: primary.visibleFrame))
    }

    /// 验证关闭 HUD 跟随光标保持在主屏、绑定首选外接屏及外接屏断开后自动回退主屏并通知列表变更。
    @Test
    func desktopWindowControllerRespectsDisabledFollowPreferredDisplayAndDisconnect() {
        _ = NSApplication.shared
        let primary = makePrimaryScreen()
        let external = makeExternalScreen()
        let env = DisplayEnvironmentBox(
            screens: [primary, external],
            mouse: NSPoint(x: AppUITestConstants.cursorOnExternalX, y: AppUITestConstants.cursorOnExternalY)
        )
        var notifiedScreenIds: [[UInt32]] = []
        let controller = makeDisplayController(env: env)
        defer { teardownController(controller) }
        controller.onScreensChanged = { notifiedScreenIds.append($0.map(\.displayId)) }

        controller.showInitialDesktop()
        controller.applyDisplayPreferences(
            preferredDisplayId: nil,
            hudFollowsMouseScreen: false,
            autoHideOnMirroring: true
        )
        controller.enterHUDMode()
        #expect(controller.window.frame == nsRect(from: primary.visibleFrame))
        controller.exitHUDMode()

        controller.applyDisplayPreferences(
            preferredDisplayId: external.displayId,
            hudFollowsMouseScreen: true,
            autoHideOnMirroring: true
        )
        #expect(controller.window.frame == nsRect(from: external.visibleFrame))

        env.mouse = NSPoint(x: AppUITestConstants.cursorOnPrimaryX, y: AppUITestConstants.cursorOnPrimaryY)
        env.screens = [primary]
        controller.handleScreenParametersChanged()
        #expect(controller.window.frame == nsRect(from: primary.visibleFrame))
        #expect(notifiedScreenIds.last == [primary.displayId])
    }

    /// 验证镜像自动隐身场景一：运行中切入镜像自动隐身并在断开镜像后自动恢复可见。
    @Test
    func mirroringAutoHideHidesOnConnectAndRestoresOnDisconnect() {
        _ = NSApplication.shared
        let normalScreens = [makePrimaryScreen(), makeExternalScreen(isMirrored: false)]
        let mirroredScreens = [makePrimaryScreen(), makeExternalScreen(isMirrored: true)]
        let env = makeDefaultEnv(screens: normalScreens)
        var visibilityHistory: [Bool] = []
        let controller = makeDisplayController(env: env)
        defer { teardownController(controller) }
        controller.onCanvasVisibilityChanged = { visibilityHistory.append($0) }

        controller.showInitialDesktop()
        #expect(controller.isCanvasVisible == true)
        #expect(controller.isHiddenByMirroring == false)

        env.screens = mirroredScreens
        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isHiddenByMirroring == true)
        #expect(controller.isUserHidden == false)
        #expect(visibilityHistory.last == false)

        env.screens = normalScreens
        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == true)
        #expect(controller.isHiddenByMirroring == false)
        #expect(visibilityHistory.last == true)
    }

    /// 验证镜像自动隐身场景二：启动时即处于镜像态保持隐身，断开镜像后自动显现。
    @Test
    func mirroringAutoHideKeepsHiddenOnLaunchWhileMirroredAndRestores() {
        _ = NSApplication.shared
        let normalScreens = [makePrimaryScreen(), makeExternalScreen(isMirrored: false)]
        let mirroredScreens = [makePrimaryScreen(), makeExternalScreen(isMirrored: true)]
        let env = makeDefaultEnv(screens: mirroredScreens)
        let controller = makeDisplayController(env: env)
        defer { teardownController(controller) }

        controller.showInitialDesktop()
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isHiddenByMirroring == true)
        #expect(controller.isUserHidden == false)

        env.screens = normalScreens
        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == true)
        #expect(controller.isHiddenByMirroring == false)
    }

    /// 验证镜像自动隐身场景三：用户手动隐身在镜像连入与断开全程中保持最高优先级不被意外恢复。
    @Test
    func mirroringAutoHidePreservesManualUserHideAcrossMirroringCycle() {
        _ = NSApplication.shared
        let normalScreens = [makePrimaryScreen(), makeExternalScreen(isMirrored: false)]
        let mirroredScreens = [makePrimaryScreen(), makeExternalScreen(isMirrored: true)]
        let env = makeDefaultEnv(screens: normalScreens)
        let controller = makeDisplayController(env: env)
        defer { teardownController(controller) }

        controller.showInitialDesktop()
        controller.setCanvasVisible(false)
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isUserHidden == true)

        env.screens = mirroredScreens
        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isUserHidden == true)

        env.screens = normalScreens
        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isUserHidden == true)
        #expect(controller.isHiddenByMirroring == false)
    }

    /// 验证镜像自动隐身场景四：镜像中用户手动调用 setCanvasVisible(true) 覆盖后直至断开重连才恢复自动隐身。
    @Test
    func mirroringAutoHideAllowsManualOverrideUntilDisconnectAndReMirror() {
        _ = NSApplication.shared
        let normalScreens = [makePrimaryScreen(), makeExternalScreen(isMirrored: false)]
        let mirroredScreens = [makePrimaryScreen(), makeExternalScreen(isMirrored: true)]
        let env = makeDefaultEnv(screens: normalScreens)
        let controller = makeDisplayController(env: env)
        defer { teardownController(controller) }

        controller.showInitialDesktop()
        env.screens = mirroredScreens
        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isHiddenByMirroring == true)

        controller.setCanvasVisible(true)
        #expect(controller.isCanvasVisible == true)
        #expect(controller.isHiddenByMirroring == false)

        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == true)
        #expect(controller.isHiddenByMirroring == false)

        env.screens = normalScreens
        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == true)

        env.screens = mirroredScreens
        controller.handleScreenParametersChanged()
        #expect(controller.isCanvasVisible == false)
        #expect(controller.isHiddenByMirroring == true)
    }

    /// 构造带主屏默认光标位置的显示环境容器。
    private func makeDefaultEnv(screens: [ScreenDescriptor]) -> DisplayEnvironmentBox {
        DisplayEnvironmentBox(
            screens: screens,
            mouse: NSPoint(x: AppUITestConstants.cursorOnPrimaryX, y: AppUITestConstants.cursorOnPrimaryY)
        )
    }

    /// 构造注入可变测试显示环境的 DesktopWindowController 实例。
    private func makeDisplayController(env: DisplayEnvironmentBox) -> DesktopWindowController {
        let controller = DesktopWindowController(contentView: NSView())
        controller.window.animationBehavior = .none
        controller.screensProvider = { env.screens }
        controller.mouseLocationProvider = { env.mouse }
        return controller
    }

    /// 停止监听并安全隐藏测试创建的桌面窗口控制器。
    private func teardownController(_ controller: DesktopWindowController) {
        controller.stopMonitoring()
        CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
    }

    /// 构造测试使用的主显示器无头描述符。
    private func makePrimaryScreen(isMirrored: Bool = false) -> ScreenDescriptor {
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
            isMirrored: isMirrored
        )
    }

    /// 构造测试使用的外接显示器无头描述符。
    private func makeExternalScreen(isMirrored: Bool = false) -> ScreenDescriptor {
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

    /// 将无头 ScreenRect 转换为用于断言的 AppKit NSRect。
    private func nsRect(from rect: ScreenRect) -> NSRect {
        NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
    }
}

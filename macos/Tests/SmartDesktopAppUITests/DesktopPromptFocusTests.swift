// 覆盖 DesktopWindowController 桌面态动态键盘焦点、失焦自动复位与 HUD 切换状态一致性测试。
import AppKit
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 验证桌面态微调输入条动态获取与归还键盘焦点及双态转换无残留的窗口测试套件。
@Suite(.serialized)
@MainActor
struct DesktopPromptFocusTests {
    /// 验证初始桌面态禁用键盘焦点且窗口层级位于桌面图标层之上。
    @Test
    func initialDesktopStateDisablesKeyFocusAndKeepsDesktopLayerLevel() {
        let controller = makeController()
        defer { cleanupController(controller) }

        controller.showInitialDesktop()
        #expect(controller.windowMode == .desktop)
        #expect(controller.window.allowsKeyFocus == false)
        #expect(controller.window.canBecomeKey == false)
        #expect(controller.window.level == DesktopCanvasWindow.desktopLayerLevel)
    }

    /// 验证桌面态按微调输入条热区显隐自动开关键盘焦点且始终维持桌面层级不变。
    @Test
    func desktopPromptHitRegionTogglesKeyFocusWhilePreservingDesktopLayerLevel() {
        #expect(AppConstants.promptBarHitRegionId == AppUITestConstants.expectedPromptBarHitRegionId)
        let controller = makeController()
        defer { cleanupController(controller) }

        controller.showInitialDesktop()
        let widgetRegion = makeWidgetRegion()
        let promptRegion = makePromptBarRegion()

        controller.updateHitRegions([widgetRegion, promptRegion], isDragging: false)
        #expect(controller.windowMode == .desktop)
        #expect(controller.window.allowsKeyFocus == true)
        #expect(controller.window.canBecomeKey == true)
        #expect(controller.window.level == DesktopCanvasWindow.desktopLayerLevel)

        controller.updateHitRegions([widgetRegion], isDragging: false)
        #expect(controller.windowMode == .desktop)
        #expect(controller.window.allowsKeyFocus == false)
        #expect(controller.window.canBecomeKey == false)
        #expect(controller.window.level == DesktopCanvasWindow.desktopLayerLevel)
    }

    /// 验证失焦通知在桌面态自动复位键盘焦点而在 HUD 态保持焦点许可不受影响。
    @Test
    func resignKeyNotificationResetsKeyFocusInDesktopModeOnly() {
        let controller = makeController()
        defer { cleanupController(controller) }

        controller.showInitialDesktop()
        controller.startMonitoring()
        controller.updateHitRegions([makeWidgetRegion(), makePromptBarRegion()], isDragging: false)
        #expect(controller.window.allowsKeyFocus == true)
        #expect(controller.window.canBecomeKey == true)

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: controller.window)
        #expect(controller.windowMode == .desktop)
        #expect(controller.window.allowsKeyFocus == false)
        #expect(controller.window.canBecomeKey == false)
        #expect(controller.window.level == DesktopCanvasWindow.desktopLayerLevel)

        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        #expect(controller.window.allowsKeyFocus == true)
        #expect(controller.window.canBecomeKey == true)

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: controller.window)
        #expect(controller.windowMode == .hud)
        #expect(controller.window.allowsKeyFocus == true)
        #expect(controller.window.canBecomeKey == true)
        #expect(controller.window.level == .floating)
    }

    /// 验证桌面微调激活期间切换进入并退出 HUD 后窗口与微调焦点状态完全干净无残留。
    @Test
    func hudRoundTripDuringActiveDesktopTweakLeavesCleanDesktopState() {
        let controller = makeController()
        defer { cleanupController(controller) }
        var emittedModes: [WindowMode] = []
        controller.onWindowModeChanged = { emittedModes.append($0) }

        controller.showInitialDesktop()
        controller.startMonitoring()
        let widgetRegion = makeWidgetRegion()
        let promptRegion = makePromptBarRegion()

        controller.updateHitRegions([widgetRegion, promptRegion], isDragging: false)
        #expect(controller.window.allowsKeyFocus == true)
        #expect(controller.window.level == DesktopCanvasWindow.desktopLayerLevel)

        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        #expect(controller.window.allowsKeyFocus == true)
        #expect(controller.window.canBecomeKey == true)
        #expect(controller.window.level == .floating)
        #expect(controller.window.ignoresMouseEvents == false)

        controller.exitHUDMode()
        #expect(controller.windowMode == .desktop)
        #expect(controller.window.allowsKeyFocus == false)
        #expect(controller.window.canBecomeKey == false)
        #expect(controller.window.level == DesktopCanvasWindow.desktopLayerLevel)
        #expect(emittedModes == [.hud, .desktop])

        controller.updateHitRegions([widgetRegion], isDragging: false)
        #expect(controller.window.allowsKeyFocus == false)
        controller.updateHitRegions([widgetRegion, promptRegion], isDragging: false)
        #expect(controller.window.allowsKeyFocus == true)
        #expect(controller.window.canBecomeKey == true)
        #expect(controller.window.level == DesktopCanvasWindow.desktopLayerLevel)
        controller.updateHitRegions([widgetRegion], isDragging: false)
        #expect(controller.window.allowsKeyFocus == false)
        #expect(controller.window.canBecomeKey == false)
    }

    /// 初始化共享应用上下文并创建绑定空白内容视图的窗口控制器实例。
    private func makeController() -> DesktopWindowController {
        _ = NSApplication.shared
        let controller = DesktopWindowController(contentView: NSView())
        controller.window.animationBehavior = .none
        return controller
    }

    /// 停止全部事件监听器并将测试窗口撤出屏幕。
    private func cleanupController(_ controller: DesktopWindowController) {
        controller.stopMonitoring()
        CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
    }

    /// 构造普通小组件测试热区对象。
    private func makeWidgetRegion() -> HitRegion {
        HitRegion(
            x: AppUITestConstants.hitRegionX,
            y: AppUITestConstants.hitRegionY,
            width: AppUITestConstants.hitRegionWidth,
            height: AppUITestConstants.hitRegionHeight,
            id: AppUITestConstants.glassWidgetId,
            cornerRadius: AppUITestConstants.glassWidgetCornerRadius,
            glassStyle: .regular
        )
    }

    /// 构造带有稳定微调输入条标识的测试热区对象。
    private func makePromptBarRegion() -> HitRegion {
        HitRegion(
            x: AppUITestConstants.promptBarRegionX,
            y: AppUITestConstants.promptBarRegionY,
            width: AppUITestConstants.promptBarRegionWidth,
            height: AppUITestConstants.promptBarRegionHeight,
            id: AppConstants.promptBarHitRegionId,
            cornerRadius: AppUITestConstants.glassPillRequestedRadius,
            glassStyle: .regular
        )
    }
}

// 回归验证原地子视图排序保动画、同键快速重挂载、浮层形变清理、容器缩放重置与 B4 隐身换屏清理。
import AppKit
import CoreGraphics
import Foundation
import QuartzCore
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 在主线程内承载可变测试屏幕拓扑与鼠标位置以支持 B4 换屏与镜像回归测试。
@MainActor
private final class MotionDisplayBox {
    var screens: [ScreenDescriptor]
    var mouse: NSPoint

    /// 使用初始屏幕描述符列表与光标坐标初始化测试显示环境容器。
    init(screens: [ScreenDescriptor], mouse: NSPoint) {
        self.screens = screens
        self.mouse = mouse
    }
}

/// 覆盖原生玻璃背板 B1 原地排序与生命周期边界及 DesktopWindowController B4 隐身换屏清理的回归套件。
@Suite(.serialized)
@MainActor
struct NativeMotionRegressionTests {
    /// 原生外壳动效回归测试常量类型别名。
    private typealias C = AppUITestConstants

    /// 验证退场中途新增活跃视图与调序时原地排序不取消在途动画且保持确定性退出 Z 序。
    @Test
    func inPlaceSortSubviewsPreservesInFlightAnimationsAndDeterministicExitZOrder() throws {
        let backdrop = makeBackdrop()
        let w1 = makeClearRegion(key: C.motionPrimaryWidgetKey, x: C.hitRegionX, y: C.hitRegionY)
        let w2 = makeClearRegion(key: C.motionSecondaryWidgetKey, x: C.motionSecondaryX, y: C.motionSecondaryY)
        let menu = makeOverlayRegion(key: C.motionContextMenuKey)
        let drawer = makeOverlayRegion(key: C.motionHistoryDrawerKey)
        backdrop.updateRegions([w1, w2, menu, drawer])

        let v1 = try #require(backdrop.glassSurfaceView(forKey: C.motionPrimaryWidgetKey))
        let v2 = try #require(backdrop.glassSurfaceView(forKey: C.motionSecondaryWidgetKey))
        backdrop.updateRegions([w1, w2, drawer])
        backdrop.updateRegions([w1, w2])
        let exitMenu = try #require(backdrop.exitingGlassSurfaceView(forKey: C.motionContextMenuKey))
        let exitDrawer = try #require(backdrop.exitingGlassSurfaceView(forKey: C.motionHistoryDrawerKey))

        let w3 = makeClearRegion(key: C.motionTertiaryWidgetKey, x: C.motionTertiaryX, y: C.motionTertiaryY)
        let w1Moved = makeClearRegion(key: C.motionPrimaryWidgetKey, x: C.motionWidgetMovedX, y: C.motionWidgetMovedY)
        backdrop.updateRegions([w3, w2, w1Moved])
        let v3 = try #require(backdrop.glassSurfaceView(forKey: C.motionTertiaryWidgetKey))

        #expect(exitMenu.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) != nil)
        #expect(exitDrawer.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) != nil)
        #expect(v3.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) != nil)
        #expect(v1.layer?.animation(forKey: AppConstants.frameTransitionAnimationKey) != nil)
        try assertSubviewOrder(backdrop, expected: [v3, v2, v1, exitDrawer, exitMenu])
    }

    /// 验证多个清玻璃底座同时退场时按退场先后次序稳定排列在全部活跃底座下方。
    @Test
    func multipleExitingClearSurfacesKeepDeterministicOrderBelowActiveViews() throws {
        let backdrop = makeBackdrop()
        let w1 = makeClearRegion(key: C.motionPrimaryWidgetKey, x: C.hitRegionX, y: C.hitRegionY)
        let w2 = makeClearRegion(key: C.motionSecondaryWidgetKey, x: C.motionSecondaryX, y: C.motionSecondaryY)
        let w3 = makeClearRegion(key: C.motionTertiaryWidgetKey, x: C.motionTertiaryX, y: C.motionTertiaryY)
        backdrop.updateRegions([w1, w2, w3])
        let v3 = try #require(backdrop.glassSurfaceView(forKey: C.motionTertiaryWidgetKey))

        backdrop.updateRegions([w2, w3])
        backdrop.updateRegions([w3])
        let exitW1 = try #require(backdrop.exitingGlassSurfaceView(forKey: C.motionPrimaryWidgetKey))
        let exitW2 = try #require(backdrop.exitingGlassSurfaceView(forKey: C.motionSecondaryWidgetKey))

        #expect(exitW1.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) != nil)
        #expect(exitW2.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) != nil)
        try assertSubviewOrder(backdrop, expected: [exitW1, exitW2, v3])
    }

    /// 验证同 key 底座在退场中途快速重新挂载时立即取消旧退场视图并复用新活跃视图。
    @Test
    func fastSameKeyRemountMidExitCancelsOldExitingViewAndMountsFreshSurface() throws {
        let backdrop = makeBackdrop()
        let w1 = makeClearRegion(key: C.motionPrimaryWidgetKey, x: C.hitRegionX, y: C.hitRegionY)
        let w2 = makeClearRegion(key: C.motionSecondaryWidgetKey, x: C.motionSecondaryX, y: C.motionSecondaryY)
        backdrop.updateRegions([w1, w2])
        let oldV2 = try #require(backdrop.glassSurfaceView(forKey: C.motionSecondaryWidgetKey))

        backdrop.updateRegions([w1])
        #expect(backdrop.exitingGlassSurfaceCount == 1)
        #expect(backdrop.exitingGlassSurfaceView(forKey: C.motionSecondaryWidgetKey) === oldV2)

        backdrop.updateRegions([w1, w2])
        #expect(backdrop.exitingGlassSurfaceCount == 0)
        #expect(backdrop.exitingGlassSurfaceView(forKey: C.motionSecondaryWidgetKey) == nil)
        #expect(oldV2.superview == nil)
        #expect(oldV2.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) == nil)

        let newV2 = try #require(backdrop.glassSurfaceView(forKey: C.motionSecondaryWidgetKey))
        #expect(newV2 !== oldV2)
        #expect(newV2.superview === backdrop)
        #expect(newV2.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) != nil)
    }

    /// 验证 regular 浮层入场中途发生显著几何变化时自动清除残留生命周期动画并对齐新矩形。
    @Test
    func regularOverlayMidEnterFrameShiftClearsLifecycleAnimationAndUpdatesFrame() throws {
        let backdrop = makeBackdrop()
        let w1 = makeClearRegion(key: C.motionPrimaryWidgetKey, x: C.hitRegionX, y: C.hitRegionY)
        let drawer = makeOverlayRegion(key: C.motionHistoryDrawerKey)
        backdrop.updateRegions([w1])
        backdrop.updateRegions([w1, drawer])
        let overlayView = try #require(backdrop.glassSurfaceView(forKey: C.motionHistoryDrawerKey))
        #expect(overlayView.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) != nil)

        let shifted = HitRegion(
            x: C.motionOverlayShiftedX, y: C.motionOverlayShiftedY,
            width: C.motionOverlayShiftedW, height: C.motionOverlayShiftedH,
            id: C.motionHistoryDrawerKey, cornerRadius: C.glassWidgetCornerRadius, glassStyle: .regular
        )
        backdrop.updateRegions([w1, shifted])
        #expect(overlayView.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) == nil)
        #expect(abs(overlayView.frame.origin.x - C.motionOverlayShiftedX) <= C.glassGeometryTolerance)
        #expect(abs(overlayView.frame.origin.y - C.motionExpectedShiftedOverlayY) <= C.glassGeometryTolerance)
        #expect(abs(overlayView.frame.size.width - C.motionOverlayShiftedW) <= C.glassGeometryTolerance)
        #expect(abs(overlayView.frame.size.height - C.motionOverlayShiftedH) <= C.glassGeometryTolerance)
    }

    /// 验证背板容器尺寸变化触发 layout 时清空全部瞬态动画与退场视图并按新高度重算坐标。
    @Test
    func layoutContainerSizeChangeClearsTransientAnimationsAndExitingViews() throws {
        let backdrop = makeBackdrop()
        let w1 = makeClearRegion(key: C.motionPrimaryWidgetKey, x: C.hitRegionX, y: C.hitRegionY)
        let w1Moved = makeClearRegion(key: C.motionPrimaryWidgetKey, x: C.motionWidgetMovedX, y: C.hitRegionY)
        let menu = makeOverlayRegion(key: C.motionContextMenuKey)
        backdrop.updateRegions([w1, menu])
        backdrop.updateRegions([w1Moved])

        let v1 = try #require(backdrop.glassSurfaceView(forKey: C.motionPrimaryWidgetKey))
        let exitMenu = try #require(backdrop.exitingGlassSurfaceView(forKey: C.motionContextMenuKey))
        #expect(v1.layer?.animation(forKey: AppConstants.frameTransitionAnimationKey) != nil)
        #expect(backdrop.exitingGlassSurfaceCount == 1)

        backdrop.frame.size = NSSize(width: C.motionResizedContainerWidth, height: C.motionResizedContainerHeight)
        backdrop.layout()
        #expect(backdrop.exitingGlassSurfaceCount == 0)
        #expect(exitMenu.superview == nil)
        #expect(v1.layer?.animation(forKey: AppConstants.frameTransitionAnimationKey) == nil)
        #expect(abs(v1.frame.origin.y - C.motionExpectedResizedWidgetY) <= C.glassGeometryTolerance)
    }

    /// 验证手动隐身与镜像自动隐身均立即清理 HUD 过渡动画及背板瞬态退场视图。
    @Test
    func manualStealthAndMirroringAutoHideClearHUDAndBackdropTransientAnimations() throws {
        let primary = makeScreen(id: C.primaryScreenId, name: C.primaryScreenName, x: 0, mirrored: false)
        let env = MotionDisplayBox(
            screens: [primary],
            mouse: NSPoint(x: C.cursorOnPrimaryX, y: C.cursorOnPrimaryY)
        )
        let controller = makeController(env: env)
        defer { teardownController(controller) }

        controller.showInitialDesktop()
        let v1 = try seedActiveHUDAndExitingBackdrop(on: controller)
        controller.setCanvasVisible(false)
        assertAllTransientAnimationsCleared(on: controller, activeView: v1)
        #expect(controller.isCanvasVisible == false)

        controller.setCanvasVisible(true)
        let v1Mirror = try seedActiveHUDAndExitingBackdrop(on: controller)
        env.screens = [makeScreen(id: C.primaryScreenId, name: C.primaryScreenName, x: 0, mirrored: true)]
        controller.handleScreenParametersChanged()
        #expect(controller.isHiddenByMirroring == true)
        #expect(controller.isCanvasVisible == false)
        assertAllTransientAnimationsCleared(on: controller, activeView: v1Mirror)
    }

    /// 验证隐身态唤起 HUD 退出恢复隐藏及跨屏切换工作区均正确清理 HUD 与背板瞬态动画。
    @Test
    func hudExitRestoreHiddenAndDisplaySwitchClearTransientAnimations() throws {
        let primary = makeScreen(id: C.primaryScreenId, name: C.primaryScreenName, x: 0, mirrored: false)
        let external = makeExternalScreen()
        let env = MotionDisplayBox(
            screens: [primary, external],
            mouse: NSPoint(x: C.cursorOnPrimaryX, y: C.cursorOnPrimaryY)
        )
        let controller = makeController(env: env)
        defer { teardownController(controller) }

        controller.showInitialDesktop()
        controller.setCanvasVisible(false)
        let v1 = try seedActiveHUDAndExitingBackdrop(on: controller)
        controller.exitHUDMode()
        #expect(controller.isCanvasVisible == false)
        assertAllTransientAnimationsCleared(on: controller, activeView: v1)

        controller.setCanvasVisible(true)
        controller.hudFollowsMouseScreen = true
        controller.enterHUDMode()
        #expect(controller.layeredContentView.layer?.animation(forKey: AppConstants.hudEnterAnimationKey) != nil)
        env.mouse = NSPoint(x: C.cursorOnExternalX, y: C.cursorOnExternalY)
        controller.handleScreenParametersChanged()
        #expect(controller.window.frame == nsRect(from: external.visibleFrame))
        #expect(controller.layeredContentView.layer?.animation(forKey: AppConstants.hudEnterAnimationKey) == nil)
    }

    /// 验证同分辨率跨屏切换首选显示器仅改变窗口原点时仍清空 HUD 与背板瞬态动画及退场视图。
    @Test
    func sameResolutionDisplaySwitchClearsTransientAnimationsWhenBoundsSizeUnchanged() throws {
        let primary = makeSameResolutionScreen(
            id: C.primaryScreenId, name: C.primaryScreenName, originX: 0, isPrimary: true
        )
        let secondary = makeSameResolutionScreen(
            id: C.externalScreenId, name: C.externalScreenName,
            originX: C.motionSameResSecondaryOriginX, isPrimary: false
        )
        let env = MotionDisplayBox(
            screens: [primary, secondary],
            mouse: NSPoint(x: C.cursorOnPrimaryX, y: C.cursorOnPrimaryY)
        )
        let controller = makeController(env: env)
        defer { teardownController(controller) }

        controller.showInitialDesktop()
        let backdrop = controller.glassBackdropView
        let initialSize = backdrop.bounds.size
        #expect(controller.window.frame == nsRect(from: primary.visibleFrame))

        let activeView = try seedActiveHUDAndExitingBackdrop(on: controller)
        let w1Moved = makeClearRegion(key: C.motionPrimaryWidgetKey, x: C.motionWidgetMovedX, y: C.motionWidgetMovedY)
        let w2 = makeClearRegion(key: C.motionSecondaryWidgetKey, x: C.motionSecondaryX, y: C.motionSecondaryY)
        controller.updateHitRegions([w1Moved, w2], isDragging: false)
        let mountedView = try #require(backdrop.glassSurfaceView(forKey: C.motionSecondaryWidgetKey))
        #expect(mountedView.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) != nil)

        controller.applyDisplayPreferences(
            preferredDisplayId: secondary.displayId,
            hudFollowsMouseScreen: false,
            autoHideOnMirroring: true
        )
        #expect(controller.window.frame.origin == nsRect(from: secondary.visibleFrame).origin)
        #expect(controller.window.frame == nsRect(from: secondary.visibleFrame))
        #expect(backdrop.bounds.size == initialSize)
        assertAllTransientAnimationsCleared(on: controller, activeView: activeView)
    }

    /// 预置 HUD 浮现过渡动画以及背板活跃位移动画与退场孤立视图以检验隐身清理完整性。
    private func seedActiveHUDAndExitingBackdrop(on controller: DesktopWindowController) throws -> NSView {
        controller.enterHUDMode()
        let w1 = makeClearRegion(key: C.motionPrimaryWidgetKey, x: C.hitRegionX, y: C.hitRegionY)
        let w1Moved = makeClearRegion(key: C.motionPrimaryWidgetKey, x: C.motionWidgetMovedX, y: C.motionWidgetMovedY)
        let menu = makeOverlayRegion(key: C.motionContextMenuKey)
        controller.updateHitRegions([w1, menu], isDragging: false)
        controller.updateHitRegions([w1Moved], isDragging: false)
        let activeView = try #require(controller.glassBackdropView.glassSurfaceView(forKey: C.motionPrimaryWidgetKey))
        #expect(activeView.layer?.animation(forKey: AppConstants.frameTransitionAnimationKey) != nil)
        #expect(controller.glassBackdropView.exitingGlassSurfaceCount == 1)
        #expect(controller.layeredContentView.layer?.animation(forKey: AppConstants.hudEnterAnimationKey) != nil)
        return activeView
    }

    /// 断言窗口控制器的 HUD 过渡动画与玻璃背板全部退场视图及在途动画均已清零。
    private func assertAllTransientAnimationsCleared(on controller: DesktopWindowController, activeView: NSView) {
        #expect(controller.layeredContentView.layer?.animation(forKey: AppConstants.hudEnterAnimationKey) == nil)
        #expect(controller.glassBackdropView.exitingGlassSurfaceCount == 0)
        let activeViews = controller.glassBackdropView.activeGlassSurfaceIds.compactMap {
            controller.glassBackdropView.glassSurfaceView(forKey: $0)
        }
        #expect(activeViews.contains { $0 === activeView })
        for view in activeViews {
            #expect(view.layer?.animation(forKey: AppConstants.frameTransitionAnimationKey) == nil)
            #expect(view.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) == nil)
        }
    }

    /// 断言背板子视图数组与给定预期层叠顺序完全一致。
    private func assertSubviewOrder(_ backdrop: NativeGlassBackdropView, expected: [NSView]) throws {
        #expect(backdrop.subviews.count == expected.count)
        for (index, view) in expected.enumerated() {
            let actualIndex = try #require(backdrop.subviews.firstIndex(where: { $0 === view }))
            #expect(actualIndex == index)
        }
    }

    /// 构造标准测试尺寸的原生液态玻璃背板视图实例。
    private func makeBackdrop() -> NativeGlassBackdropView {
        NativeGlassBackdropView(
            frame: NSRect(x: 0, y: 0, width: C.glassContainerWidth, height: C.glassContainerHeight)
        )
    }

    /// 构造指定坐标与键名的清玻璃小组件测试热区模型。
    private func makeClearRegion(key: String, x: Double, y: Double) -> HitRegion {
        HitRegion(
            x: x, y: y, width: C.hitRegionWidth, height: C.hitRegionHeight,
            id: key, cornerRadius: C.glassWidgetCornerRadius, glassStyle: .clear
        )
    }

    /// 构造标准 regular 浮层测试热区模型。
    private func makeOverlayRegion(key: String) -> HitRegion {
        HitRegion(
            x: C.motionOverlayX, y: C.motionOverlayY, width: C.motionOverlayW, height: C.motionOverlayH,
            id: key, cornerRadius: C.glassWidgetCornerRadius, glassStyle: .regular
        )
    }

    /// 构造绑定可变测试屏幕与光标环境盒的桌面窗口控制器实例。
    private func makeController(env: MotionDisplayBox) -> DesktopWindowController {
        _ = NSApplication.shared
        let controller = DesktopWindowController(contentView: NSView())
        controller.window.animationBehavior = .none
        controller.screensProvider = { env.screens }
        controller.mouseLocationProvider = { env.mouse }
        return controller
    }

    /// 停止监听并隐藏窗口以彻底清理测试窗口控制器资源。
    private func teardownController(_ controller: DesktopWindowController) {
        controller.stopMonitoring()
        CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
    }

    /// 构造主显示器或镜像状态测试屏幕描述符模型。
    private func makeScreen(id: UInt32, name: String, x: Double, mirrored: Bool) -> ScreenDescriptor {
        ScreenDescriptor(
            displayId: id, name: name,
            frame: ScreenRect(minX: x, minY: 0, width: C.primaryFrameWidth, height: C.primaryFrameHeight),
            visibleFrame: ScreenRect(
                minX: x, minY: C.primaryVisibleMinY,
                width: C.primaryFrameWidth, height: C.primaryVisibleHeight
            ),
            isPrimary: true, isMirrored: mirrored
        )
    }

    /// 构造副屏换屏回归测试使用的外接显示器描述符模型。
    private func makeExternalScreen() -> ScreenDescriptor {
        ScreenDescriptor(
            displayId: C.externalScreenId, name: C.externalScreenName,
            frame: ScreenRect(
                minX: C.externalOriginX, minY: 0,
                width: C.externalFrameWidth, height: C.externalFrameHeight
            ),
            visibleFrame: ScreenRect(
                minX: C.externalOriginX, minY: 0,
                width: C.externalFrameWidth, height: C.externalVisibleHeight
            ),
            isPrimary: false, isMirrored: false
        )
    }

    /// 构造同分辨率跨屏回归测试使用的指定水平起点显示器描述符。
    private func makeSameResolutionScreen(
        id: UInt32,
        name: String,
        originX: Double,
        isPrimary: Bool
    ) -> ScreenDescriptor {
        let rect = ScreenRect(minX: originX, minY: 0, width: C.motionSameResWidth, height: C.motionSameResHeight)
        return ScreenDescriptor(
            displayId: id, name: name, frame: rect, visibleFrame: rect, isPrimary: isPrimary, isMirrored: false
        )
    }

    /// 将无头领域层屏幕矩形转换为 AppKit NSRect 以便对比窗口边界。
    private func nsRect(from rect: ScreenRect) -> NSRect {
        NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
    }
}

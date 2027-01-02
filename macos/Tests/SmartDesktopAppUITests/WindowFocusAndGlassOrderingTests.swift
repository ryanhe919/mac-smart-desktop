// 回归验证 HUD Escape 就绪透传与兜底、8 类桌面浮层聚焦、编辑态防竞态、弹窗退 HUD、玻璃语义排层与 0ms 瞬时卸载。
import AppKit
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 覆盖桌面窗口焦点生命周期、玻璃底座语义分层、0ms 瞬时卸载与热键冲突上报的回归测试套件。
@Suite(.serialized)
@MainActor
struct WindowFocusAndGlassOrderingTests {
    /// 验证 HUD 态在画布就绪时将 Escape 完全透传给前端 9 级栈，未就绪时由原生安全兜底退回桌面。
    @Test
    func desktopWindowControllerPassesEscapeThroughWhenCanvasReadyAndFallsBackWhenNotReady() throws {
        _ = NSApplication.shared
        let controller = makeWindowController()
        defer {
            controller.stopMonitoring()
            CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
        }

        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        controller.markCanvasReady(true)
        let onEscape = try #require(controller.window.onEscapePressed)
        #expect(onEscape() == false)
        #expect(controller.windowMode == .hud)

        controller.markCanvasReady(false)
        #expect(onEscape() == true)
        #expect(controller.windowMode == .desktop)
    }

    /// 验证全部 8 类桌面交互浮层热区均触发键盘焦点获取并在全部移除后干净释放焦点。
    @Test
    func desktopWindowControllerAcquiresAndReleasesFocusForAllEightDesktopOverlays() {
        _ = NSApplication.shared
        let controller = makeWindowController()
        defer {
            controller.stopMonitoring()
            CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
        }

        #expect(AppConstants.desktopFocusableOverlayHitRegionIds.count == AppUITestConstants.auditExpectedFocusableOverlayCount)
        let baseWidget = HitRegion(
            x: 24, y: 24, width: 320, height: 200,
            id: AppUITestConstants.motionPrimaryWidgetKey,
            cornerRadius: AppUITestConstants.glassWidgetCornerRadius,
            glassStyle: .clear
        )
        for overlayId in AppConstants.desktopFocusableOverlayHitRegionIds.sorted() {
            let overlayRegion = HitRegion(
                x: 400, y: 120, width: AppUITestConstants.auditPopoverRegionWidth,
                height: AppUITestConstants.auditPopoverRegionHeight,
                id: overlayId, cornerRadius: 18, glassStyle: .regular
            )
            controller.updateHitRegions([baseWidget, overlayRegion], isDragging: false)
            #expect(controller.isDesktopOverlayFocused)
            #expect(controller.window.allowsKeyFocus)

            controller.updateHitRegions([baseWidget], isDragging: false)
            #expect(!controller.isDesktopOverlayFocused)
            #expect(!controller.window.allowsKeyFocus)
        }
    }

    /// 验证 prepareForDesktopEditMode 清零旧桌面浮层焦点标记防竞态，且打开原生窗前自动退出 HUD。
    @Test
    func prepareForDesktopEditModeAntiRaceAndDismissHUDBeforeNativeWindow() {
        _ = NSApplication.shared
        let controller = makeWindowController()
        defer {
            controller.stopMonitoring()
            CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
        }

        let promptRegion = HitRegion(
            x: 320, y: 780, width: 680, height: 48,
            id: AppConstants.promptBarHitRegionId, cornerRadius: 24, glassStyle: .regular
        )
        controller.updateHitRegions([promptRegion], isDragging: false)
        #expect(controller.isDesktopOverlayFocused)

        controller.prepareForDesktopEditMode()
        #expect(controller.windowMode == .desktop)
        #expect(!controller.isDesktopOverlayFocused)
        #expect(controller.window.allowsKeyFocus)
        controller.updateHitRegions([], isDragging: false)
        #expect(controller.window.allowsKeyFocus)

        let delegate = AppDelegate()
        delegate.windowController = controller
        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        delegate.dismissHUDForNativeWindowIfNeeded()
        #expect(controller.windowMode == .desktop)
    }

    /// 验证 NativeGlassBackdropView 按 7 档语义分层排序并为侧边面板分配专属动效规格。
    @Test
    func nativeGlassBackdropSortsSevenSemanticLayersAndUsesSidePopoverSpec() throws {
        let backdrop = makeGlassBackdrop()
        backdrop.updateRegions(makeSemanticLayerTestRegions())
        let orderedKeys = [
            AppUITestConstants.motionPrimaryWidgetKey,
            AppConstants.promptBarHitRegionId,
            AppUITestConstants.auditDraggingWidgetKey,
            AppConstants.historyDrawerHitRegionId,
            AppConstants.styleStudioHitRegionId,
            AppConstants.contextMenuHitRegionId,
        ]
        let expectedViews = try orderedKeys.map { key in
            try #require(backdrop.glassSurfaceView(forKey: key))
        }
        #expect(backdrop.subviews.count == expectedViews.count)
        for (idx, view) in expectedViews.enumerated() {
            #expect(backdrop.subviews[idx] === view)
        }

        let sideSpec = NativeGlassBackdropView.resolveLifecycleSpec(
            forKey: AppConstants.pluginInspectorHitRegionId,
            style: .regular
        )
        #expect(sideSpec.enter.duration == AppConstants.sidePopoverEnterDuration)
        #expect(sideSpec.exit.duration == AppConstants.sidePopoverExitDuration)
    }

    /// 构造涵盖基础组件、底座、拖拽、抽屉、侧边面板与右键菜单的逆序热区输入样本。
    private func makeSemanticLayerTestRegions() -> [HitRegion] {
        [
            HitRegion(
                x: 200, y: 200, width: 188, height: 220,
                id: AppConstants.contextMenuHitRegionId, cornerRadius: 14, glassStyle: .regular
            ),
            HitRegion(
                x: 420, y: 120, width: AppUITestConstants.auditPopoverRegionWidth,
                height: AppUITestConstants.auditPopoverRegionHeight,
                id: AppConstants.styleStudioHitRegionId, cornerRadius: 18, glassStyle: .regular
            ),
            HitRegion(
                x: 1080, y: 20, width: 340, height: 860,
                id: AppConstants.historyDrawerHitRegionId, cornerRadius: 22, glassStyle: .regular
            ),
            HitRegion(
                x: 120, y: 120, width: 280, height: 180,
                id: AppUITestConstants.auditDraggingWidgetKey, cornerRadius: 22, glassStyle: .regular
            ),
            HitRegion(
                x: 360, y: 800, width: 680, height: 48,
                id: AppConstants.promptBarHitRegionId, cornerRadius: 24, glassStyle: .regular
            ),
            HitRegion(
                x: 20, y: 20, width: 280, height: 180,
                id: AppUITestConstants.motionPrimaryWidgetKey, cornerRadius: 22, glassStyle: .clear
            ),
        ]
    }

    /// 验证 NativeGlassBackdropView 对 4 类瞬时卸载热区执行 0ms 瞬时移除且无残影层留存。
    @Test
    func nativeGlassBackdropInstantExitLeavesZeroGhostSurfaces() {
        let backdrop = makeGlassBackdrop()
        let clearRegion = HitRegion(
            x: 20, y: 20, width: 280, height: 180,
            id: AppUITestConstants.motionPrimaryWidgetKey, cornerRadius: 22, glassStyle: .clear
        )
        #expect(AppConstants.instantExitHitRegionIds.count == AppUITestConstants.auditExpectedInstantExitCount)
        let instantRegions = AppConstants.instantExitHitRegionIds.sorted().map { key in
            HitRegion(x: 200, y: 40, width: 220, height: 32, id: key, cornerRadius: 16, glassStyle: .regular)
        }
        backdrop.updateRegions([clearRegion] + instantRegions)
        backdrop.updateRegions([clearRegion])
        #expect(backdrop.exitingGlassSurfaceCount == 0)
        for key in AppConstants.instantExitHitRegionIds {
            #expect(backdrop.exitingGlassSurfaceView(forKey: key) == nil)
        }
    }

    /// 构造标准测试画布尺寸的玻璃底座容器实例。
    private func makeGlassBackdrop() -> NativeGlassBackdropView {
        NativeGlassBackdropView(
            frame: NSRect(
                x: 0, y: 0,
                width: AppUITestConstants.glassContainerWidth,
                height: AppUITestConstants.glassContainerHeight
            )
        )
    }

    /// 验证 GlobalHotKeyController 遇到重复热键占用冲突时准确填充冲突展示信息并在注销后清空。
    @Test
    func globalHotKeyControllerReportsRegistrationConflictAndClearsOnUnregister() {
        let holder = GlobalHotKeyController()
        let contender = GlobalHotKeyController()
        defer {
            contender.unregister()
            holder.unregister()
        }

        let firstOK = holder.registerHotKey(preset: .optionSpace)
        if firstOK {
            let secondOK = contender.registerHotKey(preset: .optionSpace)
            #expect(!secondOK)
            #expect(contender.hudHotKeyConflictDisplay == HUDHotKeyPreset.optionSpace.displayName)
            #expect(!contender.activeConflictDescriptions.isEmpty)
            contender.unregisterHUDHotKey()
            #expect(contender.hudHotKeyConflictDisplay == nil)
            #expect(contender.activeConflictDescriptions.isEmpty)
        } else {
            #expect(holder.hudHotKeyConflictDisplay == HUDHotKeyPreset.optionSpace.displayName)
            #expect(!holder.activeConflictDescriptions.isEmpty)
            holder.unregisterHUDHotKey()
            #expect(holder.hudHotKeyConflictDisplay == nil)
        }
    }

    /// 构造使用固定单屏拓扑的隔离桌面窗口控制器测试实例。
    private func makeWindowController() -> DesktopWindowController {
        let rect = ScreenRect(
            minX: 0, minY: 0,
            width: Double(AppUITestConstants.auditScreenWidth),
            height: Double(AppUITestConstants.auditScreenHeight)
        )
        let screen = ScreenDescriptor(
            displayId: 1,
            name: "AuditDisplay",
            frame: rect,
            visibleFrame: rect,
            isPrimary: true,
            isMirrored: false
        )
        let controller = DesktopWindowController(
            contentView: NSView(
                frame: NSRect(
                    x: 0, y: 0,
                    width: AppUITestConstants.auditScreenWidth,
                    height: AppUITestConstants.auditScreenHeight
                )
            )
        )
        controller.window.animationBehavior = .none
        controller.screensProvider = { [screen] }
        controller.mouseLocationProvider = { NSPoint(x: 10, y: 10) }
        return controller
    }
}

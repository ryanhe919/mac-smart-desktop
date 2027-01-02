// 验证原生液态玻璃底座与 HUD 窗口的同频动效规格、进退场挂载、层叠秩序及无障碍降级。
import AppKit
import CoreGraphics
import Foundation
import QuartzCore
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 覆盖原生玻璃底座几何过渡、五类浮层进退场同频参数、无障碍零动画与 HUD 浮现衔接的测试套件。
@Suite(.serialized)
@MainActor
struct NativeMotionSyncTests {
    /// 原生外壳动效测试常量类型别名，保持断言简洁清晰。
    private typealias C = AppUITestConstants

    /// 验证帧过渡分流、时长及三次贝塞尔曲线对五种场景与 specs 1:1 严格对齐。
    @Test
    func frameTransitionKindDurationAndTimingMatchSpec() {
        let base = C.motionBaseRect
        let moved = C.motionMovedRect
        let resized = C.motionResizedRect
        let subpixel = C.motionSubpixelRect

        #expect(resolveKind(.clear, nil, base, moved, false, false, false) == .reflow)
        #expect(resolveKind(.clear, nil, base, resized, false, false, false) == .resize)
        #expect(resolveKind(.clear, nil, base, moved, false, false, true) == .settle)
        #expect(resolveKind(.clear, .regular, base, moved, false, false, false) == .settle)
        #expect(resolveKind(.clear, nil, base, base, false, true, false) == .hoverEnter)
        #expect(resolveKind(.clear, nil, base, base, true, false, false) == .hoverExit)
        #expect(resolveKind(.clear, nil, base, subpixel, false, false, false) == nil)
        #expect(resolveKind(.regular, nil, base, moved, false, false, false) == nil)

        assertFrameSpec(.reflow, C.motionReflowDuration, C.motionReflowCurve)
        assertFrameSpec(.resize, C.motionResizeDuration, C.motionSpringCurve)
        assertFrameSpec(.settle, C.motionSettleDuration, C.motionSpringCurve)
        assertFrameSpec(.hoverEnter, C.motionHoverDuration, C.motionHoverEnterCurve)
        assertFrameSpec(.hoverExit, C.motionHoverDuration, C.motionHoverExitCurve)
    }

    /// 验证清玻璃小组件、顶底两向悬浮胶囊及常规浮层的生命周期进退场参数 1:1 对齐规格。
    @Test
    func lifecycleSpecsAlignWithWebAcrossAllFiveSurfaceTypes() {
        let clearSpec = NativeGlassBackdropView.resolveLifecycleSpec(
            forKey: C.motionPrimaryWidgetKey, style: .clear
        )
        assertPhase(
            clearSpec.enter, C.motionWidgetMountDuration,
            C.motionWidgetInitialScale, 0, C.motionWidgetMountOffsetY, C.motionWidgetMountCurve
        )
        assertPhase(
            clearSpec.exit, C.motionWidgetExitDuration,
            C.motionWidgetInitialScale, 0, C.motionWidgetExitOffsetY, C.motionWidgetExitCurve
        )
        assertMenuAndDrawerSpecs()
        assertThreadAndPillSpecs()
    }

    /// 验证 clear 底座冷启动免动画、移动、缩放、拖拽松手落位、后续挂载与归档退场的动画键和权威计数。
    @Test
    func clearSurfaceLifecycleAndFrameAnimationsTrackAuthoritativeState() throws {
        let backdrop = makeBackdrop()
        let w1 = makeRegion(
            key: C.motionPrimaryWidgetKey, x: C.hitRegionX, y: C.hitRegionY,
            w: C.hitRegionWidth, h: C.hitRegionHeight, style: .clear
        )
        backdrop.updateRegions([w1])
        let v1 = try #require(backdrop.glassSurfaceView(forKey: C.motionPrimaryWidgetKey))
        #expect(backdrop.activeGlassSurfaceCount == 1)
        #expect(v1.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) == nil)

        let w1Moved = makeRegion(
            key: C.motionPrimaryWidgetKey, x: C.motionWidgetMovedX, y: C.motionWidgetMovedY,
            w: C.hitRegionWidth, h: C.hitRegionHeight, style: .clear
        )
        backdrop.updateRegions([w1Moved])
        assertAnimationDuration(v1, key: AppConstants.frameTransitionAnimationKey, expected: C.motionReflowDuration)

        let w1Resized = makeRegion(
            key: C.motionPrimaryWidgetKey, x: C.motionWidgetMovedX, y: C.motionWidgetMovedY,
            w: C.motionWidgetResizedW, h: C.motionWidgetResizedH, style: .clear
        )
        backdrop.updateRegions([w1Resized])
        assertAnimationDuration(v1, key: AppConstants.frameTransitionAnimationKey, expected: C.motionResizeDuration)

        verifyDragSettle(on: backdrop, primaryView: v1)
        try verifySecondaryMountAndExit(on: backdrop, primaryRegion: w1Resized)
    }

    /// 验证四类 regular 浮层进退场挂载同频动画，且退场期间 Z 轴层级位于活跃底座之上。
    @Test
    func regularOverlaysAnimateEnterExitAndStayAboveActiveSurfacesWhileExiting() throws {
        let backdrop = makeBackdrop()
        let baseWidget = makeRegion(
            key: C.motionPrimaryWidgetKey, x: C.hitRegionX, y: C.hitRegionY,
            w: C.hitRegionWidth, h: C.hitRegionHeight, style: .clear
        )
        backdrop.updateRegions([baseWidget])
        let activeWidgetView = try #require(backdrop.glassSurfaceView(forKey: C.motionPrimaryWidgetKey))

        let overlayCases: [(String, TimeInterval, TimeInterval)] = [
            (C.motionContextMenuKey, C.motionMenuEnterDuration, C.motionMenuExitDuration),
            (C.motionHistoryDrawerKey, C.motionDrawerEnterDuration, C.motionDrawerExitDuration),
            (C.motionAssistantThreadKey, C.motionAssistantEnterDuration, C.motionAssistantExitDuration),
            (C.motionFloatingPillKey, C.motionPillEnterDuration, C.motionPillExitDuration),
        ]
        for (key, enterDuration, exitDuration) in overlayCases {
            try verifyOverlayCycle(
                backdrop: backdrop, baseWidget: baseWidget, activeWidgetView: activeWidgetView,
                overlayKey: key, enterDuration: enterDuration, exitDuration: exitDuration
            )
        }
    }

    /// 验证 reducedMotion 与 reducedTransparency 开启后零动画且立即清空全部退场视图。
    @Test
    func reducedMotionAndReducedTransparencyDisableAnimationsAndClearExitingViews() throws {
        let backdrop = makeBackdrop()
        let w1 = makeRegion(
            key: C.motionPrimaryWidgetKey, x: C.hitRegionX, y: C.hitRegionY,
            w: C.hitRegionWidth, h: C.hitRegionHeight, style: .clear
        )
        let menu = makeOverlayRegion(key: C.motionContextMenuKey)
        let w1Moved = makeRegion(
            key: C.motionPrimaryWidgetKey, x: C.motionWidgetMovedX, y: C.motionWidgetMovedY,
            w: C.motionWidgetResizedW, h: C.motionWidgetResizedH, style: .clear
        )
        try verifyReducedMotionSuppression(backdrop: backdrop, base: w1, moved: w1Moved, overlay: menu)
        try verifyReducedTransparencySuppression(backdrop: backdrop, moved: w1Moved, overlay: menu)
    }

    /// 验证 DesktopWindowController.enterHUDMode 挂载纯透明度无缩放 HUD 过渡动画并支持退出清理与减动效跳过。
    @Test
    func desktopWindowControllerHUDEnterTransitionMountsCleansAndHonorsReducedMotion() throws {
        _ = NSApplication.shared
        let controller = DesktopWindowController(contentView: NSView())
        controller.window.animationBehavior = .none
        defer {
            controller.stopMonitoring()
            CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
        }

        controller.showInitialDesktop()
        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        #expect(controller.window.level == .floating)
        try assertHUDEnterOpacityAnimation(on: controller)

        controller.exitHUDMode()
        #expect(controller.windowMode == .desktop)
        #expect(controller.window.level == DesktopCanvasWindow.desktopLayerLevel)
        #expect(controller.layeredContentView.layer?.animation(forKey: AppConstants.hudEnterAnimationKey) == nil)

        controller.updateThemeState(makeTheme(reducedTransparency: false, reducedMotion: true))
        controller.enterHUDMode()
        #expect(controller.windowMode == .hud)
        #expect(controller.window.level == .floating)
        #expect(controller.layeredContentView.layer?.animation(forKey: AppConstants.hudEnterAnimationKey) == nil)
    }

    /// 断言 HUD 浮现动画为纯透明度单轴基础动画而非动画组且数值与缓动曲线对齐规格。
    private func assertHUDEnterOpacityAnimation(on controller: DesktopWindowController) throws {
        let raw = try #require(
            controller.layeredContentView.layer?.animation(forKey: AppConstants.hudEnterAnimationKey)
        )
        #expect(!(raw is CAAnimationGroup))
        let animation = try #require(raw as? CABasicAnimation)
        #expect(animation.keyPath == AppConstants.opacityAnimationKeyPath)
        let fromOpacity = try #require(animation.fromValue as? Float)
        let toOpacity = try #require(animation.toValue as? Float)
        #expect(abs(fromOpacity - C.motionHUDEnterInitialOpacity) <= C.motionCurveTolerance)
        #expect(abs(toOpacity - C.motionOpacityVisible) <= C.motionCurveTolerance)
        #expect(abs(animation.duration - C.motionHUDEnterDuration) <= C.motionDurationTolerance)
        let timing = try #require(animation.timingFunction)
        assertTiming(timing, C.motionReflowCurve)
    }

    /// 验证拖拽期间跳过过渡并在松手落位时挂载 260ms settle 帧过渡动画。
    private func verifyDragSettle(on backdrop: NativeGlassBackdropView, primaryView: NSView) {
        let dragging = makeRegion(
            key: C.motionPrimaryWidgetKey, x: C.motionWidgetMovedX, y: C.motionWidgetMovedY,
            w: C.motionWidgetResizedW, h: C.motionWidgetResizedH, style: .regular
        )
        backdrop.updateRegions([dragging], isDragging: true)
        #expect(primaryView.layer?.animation(forKey: AppConstants.frameTransitionAnimationKey) == nil)

        let settled = makeRegion(
            key: C.motionPrimaryWidgetKey, x: C.motionWidgetSettleX, y: C.motionWidgetSettleY,
            w: C.motionWidgetResizedW, h: C.motionWidgetResizedH, style: .clear
        )
        backdrop.updateRegions([settled], isDragging: false)
        assertAnimationDuration(
            primaryView, key: AppConstants.frameTransitionAnimationKey, expected: C.motionSettleDuration
        )
    }

    /// 验证冷启动后新增清玻璃底座挂载入场动画及移除后转入孤立退场集合。
    private func verifySecondaryMountAndExit(
        on backdrop: NativeGlassBackdropView,
        primaryRegion: HitRegion
    ) throws {
        let w2 = makeRegion(
            key: C.motionSecondaryWidgetKey, x: C.motionSecondaryX, y: C.motionSecondaryY,
            w: C.hitRegionWidth, h: C.hitRegionHeight, style: .clear
        )
        backdrop.updateRegions([primaryRegion, w2])
        #expect(backdrop.activeGlassSurfaceCount == 2)
        let v2 = try #require(backdrop.glassSurfaceView(forKey: C.motionSecondaryWidgetKey))
        assertAnimationDuration(
            v2, key: AppConstants.widgetLifecycleAnimationKey, expected: C.motionWidgetMountDuration
        )

        backdrop.updateRegions([primaryRegion])
        #expect(backdrop.activeGlassSurfaceCount == 1)
        #expect(backdrop.glassSurfaceView(forKey: C.motionSecondaryWidgetKey) == nil)
        #expect(backdrop.exitingGlassSurfaceCount == 1)
        let exitingV2 = try #require(backdrop.exitingGlassSurfaceView(forKey: C.motionSecondaryWidgetKey))
        #expect(exitingV2 === v2)
        assertAnimationDuration(
            exitingV2, key: AppConstants.widgetLifecycleAnimationKey, expected: C.motionWidgetExitDuration
        )
    }

    /// 核验减弱动态效果开启时清空退场底座并禁止新增或位移底座触发任何动画。
    private func verifyReducedMotionSuppression(
        backdrop: NativeGlassBackdropView,
        base: HitRegion,
        moved: HitRegion,
        overlay: HitRegion
    ) throws {
        backdrop.updateRegions([base, overlay])
        backdrop.updateRegions([base])
        #expect(backdrop.exitingGlassSurfaceCount == 1)

        backdrop.updateThemeState(makeTheme(reducedTransparency: false, reducedMotion: true))
        #expect(backdrop.isReducedMotion == true)
        #expect(backdrop.exitingGlassSurfaceCount == 0)

        backdrop.updateRegions([moved, overlay])
        let v1 = try #require(backdrop.glassSurfaceView(forKey: C.motionPrimaryWidgetKey))
        let menuView = try #require(backdrop.glassSurfaceView(forKey: C.motionContextMenuKey))
        #expect(v1.layer?.animation(forKey: AppConstants.frameTransitionAnimationKey) == nil)
        #expect(menuView.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) == nil)
        backdrop.updateRegions([moved])
        #expect(backdrop.exitingGlassSurfaceCount == 0)
    }

    /// 核验降低透明度开启时立即隐藏背板、清空退场底座并清除活跃底座残留动画。
    private func verifyReducedTransparencySuppression(
        backdrop: NativeGlassBackdropView,
        moved: HitRegion,
        overlay: HitRegion
    ) throws {
        backdrop.updateThemeState(makeTheme(reducedTransparency: false, reducedMotion: false))
        backdrop.updateRegions([moved, overlay])
        backdrop.updateRegions([moved])
        #expect(backdrop.exitingGlassSurfaceCount == 1)

        backdrop.updateThemeState(makeTheme(reducedTransparency: true, reducedMotion: false))
        let v1 = try #require(backdrop.glassSurfaceView(forKey: C.motionPrimaryWidgetKey))
        #expect(backdrop.isReducedTransparency == true)
        #expect(backdrop.isHidden == true)
        #expect(backdrop.exitingGlassSurfaceCount == 0)
        #expect(v1.layer?.animation(forKey: AppConstants.frameTransitionAnimationKey) == nil)
    }

    /// 核验单个 regular 浮层的入场、退场动画挂载及退场期间位于活跃底座之上的 Z 轴顺序。
    private func verifyOverlayCycle(
        backdrop: NativeGlassBackdropView,
        baseWidget: HitRegion,
        activeWidgetView: NSView,
        overlayKey: String,
        enterDuration: TimeInterval,
        exitDuration: TimeInterval
    ) throws {
        let overlay = makeOverlayRegion(key: overlayKey)
        backdrop.updateRegions([baseWidget, overlay])
        let activeOverlay = try #require(backdrop.glassSurfaceView(forKey: overlayKey))
        assertAnimationDuration(activeOverlay, key: AppConstants.widgetLifecycleAnimationKey, expected: enterDuration)

        backdrop.updateRegions([baseWidget])
        #expect(backdrop.glassSurfaceView(forKey: overlayKey) == nil)
        let exitingOverlay = try #require(backdrop.exitingGlassSurfaceView(forKey: overlayKey))
        #expect(exitingOverlay === activeOverlay)
        assertAnimationDuration(exitingOverlay, key: AppConstants.widgetLifecycleAnimationKey, expected: exitDuration)

        let activeIndex = try #require(backdrop.subviews.firstIndex(where: { $0 === activeWidgetView }))
        let exitingIndex = try #require(backdrop.subviews.firstIndex(where: { $0 === exitingOverlay }))
        #expect(exitingIndex > activeIndex)
    }

    /// 校验右键菜单与历史抽屉两类浮层的生命周期进退场规格。
    private func assertMenuAndDrawerSpecs() {
        let menu = NativeGlassBackdropView.resolveLifecycleSpec(forKey: C.motionContextMenuKey, style: .regular)
        assertPhase(menu.enter, C.motionMenuEnterDuration, C.motionMenuEnterScale, 0, 0, C.motionMenuEnterCurve)
        assertPhase(menu.exit, C.motionMenuExitDuration, C.motionMenuExitScale, 0, 0, C.motionMenuExitCurve)

        let drawer = NativeGlassBackdropView.resolveLifecycleSpec(forKey: C.motionHistoryDrawerKey, style: .regular)
        assertPhase(
            drawer.enter, C.motionDrawerEnterDuration, C.motionDrawerScale,
            C.motionDrawerEnterOffsetX, 0, C.motionOverlaySpringCurve
        )
        assertPhase(
            drawer.exit, C.motionDrawerExitDuration, C.motionDrawerScale,
            C.motionDrawerExitOffsetX, 0, C.motionWidgetExitCurve
        )
    }

    /// 校验对话面板、底部常规悬浮胶囊与顶部三枚编辑胶囊的方向区分生命周期规格。
    private func assertThreadAndPillSpecs() {
        let thread = NativeGlassBackdropView.resolveLifecycleSpec(forKey: C.motionAssistantThreadKey, style: .regular)
        assertPhase(
            thread.enter, C.motionAssistantEnterDuration, C.motionAssistantEnterScale,
            0, C.motionAssistantEnterOffsetY, C.motionOverlaySpringCurve
        )
        assertPhase(
            thread.exit, C.motionAssistantExitDuration, C.motionAssistantExitScale,
            0, C.motionAssistantExitOffsetY, C.motionOverlayFastExitCurve
        )

        let bottomPill = NativeGlassBackdropView.resolveLifecycleSpec(forKey: C.motionFloatingPillKey, style: .regular)
        assertPhase(
            bottomPill.enter, C.motionPillEnterDuration, C.motionPillEnterScale,
            0, C.motionPillOffsetY, C.motionOverlaySpringCurve
        )
        assertPhase(
            bottomPill.exit, C.motionPillExitDuration, C.motionPillExitScale,
            0, C.motionPillOffsetY, C.motionOverlayFastExitCurve
        )

        for topKey in C.motionTopEditPillKeys {
            let topPill = NativeGlassBackdropView.resolveLifecycleSpec(forKey: topKey, style: .regular)
            assertPhase(
                topPill.enter, C.motionPillEnterDuration, C.motionPillEnterScale,
                0, C.motionTopEditEnterOffsetY, C.motionOverlaySpringCurve
            )
            assertPhase(
                topPill.exit, C.motionPillExitDuration, C.motionPillExitScale,
                0, C.motionTopEditExitOffsetY, C.motionOverlayFastExitCurve
            )
        }
    }

    /// 构造标准测试尺寸的原生液态玻璃背板视图实例。
    private func makeBackdrop() -> NativeGlassBackdropView {
        NativeGlassBackdropView(
            frame: NSRect(x: 0, y: 0, width: C.glassContainerWidth, height: C.glassContainerHeight)
        )
    }

    /// 构造指定坐标、尺寸与材质风格的测试热区模型。
    private func makeRegion(
        key: String, x: Double, y: Double, w: Double, h: Double, style: HitRegionGlassStyle
    ) -> HitRegion {
        HitRegion(
            x: x, y: y, width: w, height: h, id: key,
            cornerRadius: C.glassWidgetCornerRadius, glassStyle: style
        )
    }

    /// 构造标准 regular 浮层测试热区模型。
    private func makeOverlayRegion(key: String) -> HitRegion {
        makeRegion(
            key: key, x: C.motionOverlayX, y: C.motionOverlayY,
            w: C.motionOverlayW, h: C.motionOverlayH, style: .regular
        )
    }

    /// 构造指定无障碍降级开关组合的主题测试模型。
    private func makeTheme(reducedTransparency: Bool, reducedMotion: Bool) -> ThemeState {
        ThemeState(
            appearance: .dark, accentColor: C.expectedAccentHex,
            wallpaperTone: .dark, wallpaperLuminance: C.darkLuminanceSample,
            reducedTransparency: reducedTransparency, reducedMotion: reducedMotion
        )
    }

    /// 转发调用帧过渡类型解析函数以保持断言简洁。
    private func resolveKind(
        _ style: HitRegionGlassStyle, _ prevStyle: HitRegionGlassStyle?, _ prevFrame: NSRect,
        _ newFrame: NSRect, _ prevHover: Bool, _ newHover: Bool, _ wasDragging: Bool
    ) -> FrameTransitionKind? {
        NativeGlassBackdropView.resolveFrameTransitionKind(
            style: style, previousStyle: prevStyle, previousBaseFrame: prevFrame, newBaseFrame: newFrame,
            previousHovered: prevHover, newHovered: newHover, wasDragging: wasDragging
        )
    }

    /// 断言帧过渡类型的时长与贝塞尔控制点完全符合规格。
    private func assertFrameSpec(
        _ kind: FrameTransitionKind, _ duration: TimeInterval, _ curve: (Float, Float, Float, Float)
    ) {
        let actualDuration = NativeGlassBackdropView.transitionDuration(for: kind)
        #expect(abs(actualDuration - duration) <= C.motionDurationTolerance)
        assertTiming(NativeGlassBackdropView.resolveTimingFunction(for: kind), curve)
    }

    /// 断言生命周期阶段规格的时长、缩放、位移与缓动曲线完全符合预期。
    private func assertPhase(
        _ phase: GlassLifecyclePhaseSpec, _ duration: TimeInterval, _ scale: CGFloat,
        _ offsetX: CGFloat, _ offsetY: CGFloat, _ curve: (Float, Float, Float, Float)
    ) {
        #expect(abs(phase.duration - duration) <= C.motionDurationTolerance)
        #expect(abs(phase.scale - scale) <= C.glassGeometryTolerance)
        #expect(abs(phase.offsetX - offsetX) <= C.glassGeometryTolerance)
        #expect(abs(phase.offsetY - offsetY) <= C.glassGeometryTolerance)
        assertTiming(phase.timingFunction(), curve)
    }

    /// 断言视图图层已挂载指定动画键且动画时长符合规格。
    private func assertAnimationDuration(_ view: NSView, key: String, expected: TimeInterval) {
        let animation = view.layer?.animation(forKey: key)
        #expect(animation != nil)
        if let animation {
            #expect(abs(animation.duration - expected) <= C.motionDurationTolerance)
        }
    }

    /// 断言 Core Animation 三次贝塞尔缓动函数的两个控制点坐标精度达标。
    private func assertTiming(_ timing: CAMediaTimingFunction, _ expected: (Float, Float, Float, Float)) {
        var pt1: [Float] = [0, 0]
        var pt2: [Float] = [0, 0]
        timing.getControlPoint(at: C.motionControlPointIndexOne, values: &pt1)
        timing.getControlPoint(at: C.motionControlPointIndexTwo, values: &pt2)
        let tol = C.motionCurveTolerance
        #expect(abs(pt1[0] - expected.0) <= tol)
        #expect(abs(pt1[1] - expected.1) <= tol)
        #expect(abs(pt2[0] - expected.2) <= tol)
        #expect(abs(pt2[1] - expected.3) <= tol)
    }
}

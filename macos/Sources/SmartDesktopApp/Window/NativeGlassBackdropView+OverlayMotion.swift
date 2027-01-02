// 提供清玻璃小组件与全部浮层玻璃底座的同频入场与退场生命周期动效规格及执行能力。
import AppKit
import QuartzCore
import SmartDesktopCore

/// 描述单次玻璃底座入场或退场动画的时长、缩放、位移与缓动控制点参数。
public struct GlassLifecyclePhaseSpec: Sendable, Equatable {
    /// 当前阶段动画时长秒数。
    public let duration: TimeInterval
    /// 围绕视图几何中心施加的缩放比例。
    public let scale: CGFloat
    /// 叠加的 AppKit 横向位移像素。
    public let offsetX: CGFloat
    /// 叠加的 AppKit 纵向位移像素。
    public let offsetY: CGFloat
    /// 贝塞尔缓动曲线控制点一横坐标。
    public let curveC1X: Float
    /// 贝塞尔缓动曲线控制点一纵坐标。
    public let curveC1Y: Float
    /// 贝塞尔缓动曲线控制点二横坐标。
    public let curveC2X: Float
    /// 贝塞尔缓动曲线控制点二纵坐标。
    public let curveC2Y: Float

    /// 构造包含完整时序、几何偏移与三次贝塞尔控制点的生命周期阶段规格。
    public init(
        duration: TimeInterval,
        scale: CGFloat,
        offsetX: CGFloat,
        offsetY: CGFloat,
        curveC1X: Float,
        curveC1Y: Float,
        curveC2X: Float,
        curveC2Y: Float
    ) {
        self.duration = duration
        self.scale = scale
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.curveC1X = curveC1X
        self.curveC1Y = curveC1Y
        self.curveC2X = curveC2X
        self.curveC2Y = curveC2Y
    }

    /// 返回当前阶段对应的 Core Animation 三次贝塞尔缓动时间函数。
    public func timingFunction() -> CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: curveC1X, curveC1Y, curveC2X, curveC2Y)
    }
}

/// 封装单类原生玻璃底座成对的入场与退场生命周期动效规格。
public struct GlassLifecycleSpec: Sendable, Equatable {
    /// 挂载入场阶段的动效参数规格。
    public let enter: GlassLifecyclePhaseSpec
    /// 移除退场阶段的动效参数规格。
    public let exit: GlassLifecyclePhaseSpec
}

/// 封装单块玻璃底座待执行的挂载入场动画参数。
struct SurfaceMountAnimation {
    /// 新挂载底座对应的热区复用键。
    let key: String
    /// 新创建的原生玻璃底座视图实例。
    let view: NSView
    /// 新挂载底座对应的原生玻璃材质风格。
    let style: HitRegionGlassStyle
}

/// 封装单块玻璃底座待执行的移除退场动画参数。
struct SurfaceExitAnimation {
    /// 退场底座对应的热区复用键。
    let key: String
    /// 正在播放退场动画的孤立玻璃底座视图。
    let view: NSView
    /// 退场底座先前的原生玻璃材质风格。
    let style: HitRegionGlassStyle
    /// 退场动画起始透明度。
    let fromOpacity: Float
}

/// 为 NativeGlassBackdropView 暴露按热区标识、玻璃风格与视口位置解析生命周期动效规格的能力。
public extension NativeGlassBackdropView {
    /// 根据热区复用键与玻璃材质风格返回与 Web 同频的默认入场与退场动效规格。
    static func resolveLifecycleSpec(
        forKey key: String,
        style: HitRegionGlassStyle
    ) -> GlassLifecycleSpec {
        resolveLifecycleSpec(forKey: key, style: style, isInUpperViewport: false)
    }

    /// 根据热区复用键、玻璃材质风格及视口上下半区位置返回与 Web 同频的入场与退场动效规格。
    static func resolveLifecycleSpec(
        forKey key: String,
        style: HitRegionGlassStyle,
        isInUpperViewport: Bool
    ) -> GlassLifecycleSpec {
        if style == .clear {
            return clearWidgetLifecycleSpec()
        }
        switch key {
        case AppConstants.contextMenuHitRegionId:
            return contextMenuLifecycleSpec()
        case AppConstants.historyDrawerHitRegionId:
            return historyDrawerLifecycleSpec()
        case AppConstants.assistantThreadHitRegionId:
            return assistantThreadLifecycleSpec()
        case AppConstants.styleStudioHitRegionId,
             AppConstants.pluginInspectorHitRegionId,
             AppConstants.pluginReviewHitRegionId:
            return sidePopoverLifecycleSpec()
        case AppConstants.editBeautifyHitRegionId,
             AppConstants.editDoneHitRegionId,
             AppConstants.editDrawerHitRegionId,
             AppConstants.editBarHitRegionId:
            return topEditPillLifecycleSpec()
        default:
            if AppConstants.positionAwarePillHitRegionIds.contains(key), isInUpperViewport {
                return topEditPillLifecycleSpec()
            }
            return floatingPillLifecycleSpec()
        }
    }
}

/// 为 NativeGlassBackdropView 扩展各玻璃表面的生命周期动效规格表与动画派发能力。
extension NativeGlassBackdropView {
    /// 对新增或恢复挂载的清玻璃及浮层玻璃底座执行同频入场动画。
    func animateSurfaceMounts(_ mounts: [SurfaceMountAnimation]) {
        for mountItem in mounts {
            guard let layer = mountItem.view.layer,
                  mountItem.view.bounds.width > 0,
                  mountItem.view.bounds.height > 0 else {
                continue
            }
            let isUpper = isViewInUpperViewport(mountItem.view)
            let phase = Self.resolveLifecycleSpec(
                forKey: mountItem.key,
                style: mountItem.style,
                isInUpperViewport: isUpper
            ).enter
            let fromTransform = Self.centeredScaleTransform(
                scale: phase.scale,
                offsetX: phase.offsetX,
                offsetY: phase.offsetY,
                boundsSize: mountItem.view.bounds.size,
                anchorPoint: layer.anchorPoint
            )
            let group = Self.makeSurfaceMountAnimationGroup(fromTransform: fromTransform, phase: phase)
            layer.add(group, forKey: AppConstants.widgetLifecycleAnimationKey)
        }
    }

    /// 对移除退场的清玻璃及浮层玻璃底座执行同频退场动画并在完成后清理视图。
    func animateSurfaceExits(_ exits: [SurfaceExitAnimation]) {
        for exitItem in exits {
            guard let layer = exitItem.view.layer,
                  exitItem.view.bounds.width > 0,
                  exitItem.view.bounds.height > 0 else {
                finishExitingView(exitItem.view, forKey: exitItem.key)
                continue
            }
            let isUpper = isViewInUpperViewport(exitItem.view)
            let phase = Self.resolveLifecycleSpec(
                forKey: exitItem.key,
                style: exitItem.style,
                isInUpperViewport: isUpper
            ).exit
            let targetTransform = Self.centeredScaleTransform(
                scale: phase.scale,
                offsetX: phase.offsetX,
                offsetY: phase.offsetY,
                boundsSize: exitItem.view.bounds.size,
                anchorPoint: layer.anchorPoint
            )
            let group = Self.makeSurfaceExitAnimationGroup(
                fromOpacity: exitItem.fromOpacity,
                targetTransform: targetTransform,
                phase: phase
            )
            commitSurfaceExitAnimation(group, on: layer, view: exitItem.view, forKey: exitItem.key)
        }
    }

    /// 依据 AppKit 坐标系判定指定底座视图几何中心是否位于容器视口上半区。
    private func isViewInUpperViewport(_ view: NSView) -> Bool {
        guard bounds.height > 0 else {
            return false
        }
        return view.frame.midY > bounds.height * AppConstants.centerAnchorRatio
    }

    /// 在独立动画事务中提交退场组合动画并在完成回调时回收退场视图。
    private func commitSurfaceExitAnimation(
        _ group: CAAnimationGroup,
        on layer: CALayer,
        view exitingView: NSView,
        forKey key: String
    ) {
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak exitingView] in
            guard let self, let exitingView else {
                return
            }
            self.finishExitingView(exitingView, forKey: key)
        }
        layer.add(group, forKey: AppConstants.widgetLifecycleAnimationKey)
        CATransaction.commit()
    }

    /// 构造玻璃底座挂载入场使用的透明度与中心缩放位移组合动画。
    private static func makeSurfaceMountAnimationGroup(
        fromTransform: CATransform3D,
        phase: GlassLifecyclePhaseSpec
    ) -> CAAnimationGroup {
        let opacityAnimation = CABasicAnimation(keyPath: AppConstants.opacityAnimationKeyPath)
        opacityAnimation.fromValue = AppConstants.opacityHidden
        opacityAnimation.toValue = AppConstants.opacityVisible
        let transformAnimation = CABasicAnimation(keyPath: AppConstants.transformAnimationKeyPath)
        transformAnimation.fromValue = NSValue(caTransform3D: fromTransform)
        transformAnimation.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        let group = CAAnimationGroup()
        group.animations = [opacityAnimation, transformAnimation]
        group.duration = phase.duration
        group.timingFunction = phase.timingFunction()
        return group
    }

    /// 构造玻璃底座退场使用的透明度与中心缩放位移组合动画并保持终态防闪烁。
    private static func makeSurfaceExitAnimationGroup(
        fromOpacity: Float,
        targetTransform: CATransform3D,
        phase: GlassLifecyclePhaseSpec
    ) -> CAAnimationGroup {
        let opacityAnimation = CABasicAnimation(keyPath: AppConstants.opacityAnimationKeyPath)
        opacityAnimation.fromValue = fromOpacity
        opacityAnimation.toValue = AppConstants.opacityHidden
        let transformAnimation = CABasicAnimation(keyPath: AppConstants.transformAnimationKeyPath)
        transformAnimation.fromValue = NSValue(caTransform3D: CATransform3DIdentity)
        transformAnimation.toValue = NSValue(caTransform3D: targetTransform)
        let group = CAAnimationGroup()
        group.animations = [opacityAnimation, transformAnimation]
        group.duration = phase.duration
        group.timingFunction = phase.timingFunction()
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        return group
    }

    /// 返回桌面清玻璃小组件底座的入场与退场动效参数规格。
    private static func clearWidgetLifecycleSpec() -> GlassLifecycleSpec {
        GlassLifecycleSpec(
            enter: GlassLifecyclePhaseSpec(
                duration: AppConstants.widgetMountAnimationDuration,
                scale: AppConstants.widgetMountInitialScale,
                offsetX: 0,
                offsetY: AppConstants.widgetMountOffsetY,
                curveC1X: AppConstants.widgetMountCurveC1X,
                curveC1Y: AppConstants.widgetMountCurveC1Y,
                curveC2X: AppConstants.widgetMountCurveC2X,
                curveC2Y: AppConstants.widgetMountCurveC2Y
            ),
            exit: GlassLifecyclePhaseSpec(
                duration: AppConstants.widgetExitAnimationDuration,
                scale: AppConstants.widgetExitTargetScale,
                offsetX: 0,
                offsetY: AppConstants.widgetExitOffsetY,
                curveC1X: AppConstants.widgetExitCurveC1X,
                curveC1Y: AppConstants.widgetExitCurveC1Y,
                curveC2X: AppConstants.widgetExitCurveC2X,
                curveC2Y: AppConstants.widgetExitCurveC2Y
            )
        )
    }

    /// 返回右键上下文菜单底座的入场与退场动效参数规格。
    private static func contextMenuLifecycleSpec() -> GlassLifecycleSpec {
        GlassLifecycleSpec(
            enter: GlassLifecyclePhaseSpec(
                duration: AppConstants.contextMenuEnterDuration,
                scale: AppConstants.contextMenuEnterScale,
                offsetX: 0,
                offsetY: 0,
                curveC1X: AppConstants.contextMenuEnterCurveC1X,
                curveC1Y: AppConstants.contextMenuEnterCurveC1Y,
                curveC2X: AppConstants.contextMenuEnterCurveC2X,
                curveC2Y: AppConstants.contextMenuEnterCurveC2Y
            ),
            exit: GlassLifecyclePhaseSpec(
                duration: AppConstants.contextMenuExitDuration,
                scale: AppConstants.contextMenuExitScale,
                offsetX: 0,
                offsetY: 0,
                curveC1X: AppConstants.contextMenuExitCurveC1X,
                curveC1Y: AppConstants.contextMenuExitCurveC1Y,
                curveC2X: AppConstants.contextMenuExitCurveC2X,
                curveC2Y: AppConstants.contextMenuExitCurveC2Y
            )
        )
    }

    /// 返回历史收纳抽屉底座的入场与退场动效参数规格。
    private static func historyDrawerLifecycleSpec() -> GlassLifecycleSpec {
        GlassLifecycleSpec(
            enter: GlassLifecyclePhaseSpec(
                duration: AppConstants.historyDrawerEnterDuration,
                scale: AppConstants.historyDrawerScale,
                offsetX: AppConstants.historyDrawerEnterOffsetX,
                offsetY: 0,
                curveC1X: AppConstants.overlaySpringCurveC1X,
                curveC1Y: AppConstants.overlaySpringCurveC1Y,
                curveC2X: AppConstants.overlaySpringCurveC2X,
                curveC2Y: AppConstants.overlaySpringCurveC2Y
            ),
            exit: GlassLifecyclePhaseSpec(
                duration: AppConstants.historyDrawerExitDuration,
                scale: AppConstants.historyDrawerScale,
                offsetX: AppConstants.historyDrawerExitOffsetX,
                offsetY: 0,
                curveC1X: AppConstants.widgetExitCurveC1X,
                curveC1Y: AppConstants.widgetExitCurveC1Y,
                curveC2X: AppConstants.widgetExitCurveC2X,
                curveC2Y: AppConstants.widgetExitCurveC2Y
            )
        )
    }

    /// 返回悬浮对话助手面板底座的入场与退场动效参数规格。
    private static func assistantThreadLifecycleSpec() -> GlassLifecycleSpec {
        GlassLifecycleSpec(
            enter: GlassLifecyclePhaseSpec(
                duration: AppConstants.assistantThreadEnterDuration,
                scale: AppConstants.assistantThreadEnterScale,
                offsetX: 0,
                offsetY: AppConstants.assistantThreadEnterOffsetY,
                curveC1X: AppConstants.overlaySpringCurveC1X,
                curveC1Y: AppConstants.overlaySpringCurveC1Y,
                curveC2X: AppConstants.overlaySpringCurveC2X,
                curveC2Y: AppConstants.overlaySpringCurveC2Y
            ),
            exit: GlassLifecyclePhaseSpec(
                duration: AppConstants.assistantThreadExitDuration,
                scale: AppConstants.assistantThreadExitScale,
                offsetX: 0,
                offsetY: AppConstants.assistantThreadExitOffsetY,
                curveC1X: AppConstants.overlayFastExitCurveC1X,
                curveC1Y: AppConstants.overlayFastExitCurveC1Y,
                curveC2X: AppConstants.overlayFastExitCurveC2X,
                curveC2Y: AppConstants.overlayFastExitCurveC2Y
            )
        )
    }

    /// 返回样式工坊与插件侧边检查器无纵向偏移的原位缩放淡入淡出生命周期规格。
    private static func sidePopoverLifecycleSpec() -> GlassLifecycleSpec {
        GlassLifecycleSpec(
            enter: GlassLifecyclePhaseSpec(
                duration: AppConstants.sidePopoverEnterDuration,
                scale: AppConstants.sidePopoverEnterScale,
                offsetX: 0,
                offsetY: 0,
                curveC1X: AppConstants.overlaySpringCurveC1X,
                curveC1Y: AppConstants.overlaySpringCurveC1Y,
                curveC2X: AppConstants.overlaySpringCurveC2X,
                curveC2Y: AppConstants.overlaySpringCurveC2Y
            ),
            exit: GlassLifecyclePhaseSpec(
                duration: AppConstants.sidePopoverExitDuration,
                scale: AppConstants.sidePopoverExitScale,
                offsetX: 0,
                offsetY: 0,
                curveC1X: AppConstants.contextMenuExitCurveC1X,
                curveC1Y: AppConstants.contextMenuExitCurveC1Y,
                curveC2X: AppConstants.contextMenuExitCurveC2X,
                curveC2Y: AppConstants.contextMenuExitCurveC2Y
            )
        )
    }

    /// 返回顶部编辑模式胶囊底座的自顶向下入场与向上退场动效参数规格。
    private static func topEditPillLifecycleSpec() -> GlassLifecycleSpec {
        pillLifecycleSpec(
            enterOffsetY: AppConstants.topEditPillEnterOffsetY,
            exitOffsetY: AppConstants.topEditPillExitOffsetY
        )
    }

    /// 返回底部常规悬浮胶囊及通用浮层底座的自底向上进退场动效参数规格。
    private static func floatingPillLifecycleSpec() -> GlassLifecycleSpec {
        pillLifecycleSpec(
            enterOffsetY: AppConstants.floatingPillOffsetY,
            exitOffsetY: AppConstants.floatingPillOffsetY
        )
    }

    /// 按指定进退场纵向偏移构造悬浮胶囊类玻璃底座的生命周期动效规格。
    private static func pillLifecycleSpec(
        enterOffsetY: CGFloat,
        exitOffsetY: CGFloat
    ) -> GlassLifecycleSpec {
        GlassLifecycleSpec(
            enter: GlassLifecyclePhaseSpec(
                duration: AppConstants.floatingPillEnterDuration,
                scale: AppConstants.floatingPillEnterScale,
                offsetX: 0,
                offsetY: enterOffsetY,
                curveC1X: AppConstants.overlaySpringCurveC1X,
                curveC1Y: AppConstants.overlaySpringCurveC1Y,
                curveC2X: AppConstants.overlaySpringCurveC2X,
                curveC2Y: AppConstants.overlaySpringCurveC2Y
            ),
            exit: GlassLifecyclePhaseSpec(
                duration: AppConstants.floatingPillExitDuration,
                scale: AppConstants.floatingPillExitScale,
                offsetX: 0,
                offsetY: exitOffsetY,
                curveC1X: AppConstants.overlayFastExitCurveC1X,
                curveC1Y: AppConstants.overlayFastExitCurveC1Y,
                curveC2X: AppConstants.overlayFastExitCurveC2X,
                curveC2Y: AppConstants.overlayFastExitCurveC2Y
            )
        )
    }
}

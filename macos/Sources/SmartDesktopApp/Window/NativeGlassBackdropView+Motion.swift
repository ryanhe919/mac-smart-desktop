// 提供原生液态玻璃底座几何帧过渡分流、缓动曲线与三维矩阵变换计算能力。
import AppKit
import QuartzCore
import SmartDesktopCore

/// 标识原生液态玻璃底座几何形变与桌面悬浮的帧过渡场景类型。
public enum FrameTransitionKind: Sendable, Equatable {
    case reflow
    case resize
    case settle
    case hoverEnter
    case hoverExit
}

/// 封装单块玻璃底座视图待执行的几何与悬浮帧过渡动画参数。
struct FrameTransitionAnimation {
    /// 目标原生玻璃底座视图实例。
    let view: NSView
    /// 过渡动画起始视觉矩形。
    let fromFrame: NSRect
    /// 过渡动画目标模型矩形。
    let targetFrame: NSRect
    /// 决定动画时长与贝塞尔缓动曲线的过渡类型。
    let kind: FrameTransitionKind
}

/// 封装一次活跃底座同步周期收集到的帧过渡与新挂载入场批次。
struct UpsertTransitionBatch {
    /// 待执行帧过渡动画的已有玻璃底座列表。
    let frameTransitions: [FrameTransitionAnimation]
    /// 待执行入场动效的新挂载玻璃底座列表。
    let mountedSurfaces: [SurfaceMountAnimation]
}

/// 为 NativeGlassBackdropView 暴露帧过渡分流、时长与同频贝塞尔曲线查询能力。
public extension NativeGlassBackdropView {
    /// 根据玻璃风格切换、基准矩形变化、悬浮切换与拖拽松手态解析应采用的帧过渡类型。
    static func resolveFrameTransitionKind(
        style: HitRegionGlassStyle,
        previousStyle: HitRegionGlassStyle? = nil,
        previousBaseFrame: NSRect,
        newBaseFrame: NSRect,
        previousHovered: Bool,
        newHovered: Bool,
        wasDragging: Bool
    ) -> FrameTransitionKind? {
        if style == .clear, hasFrameChange(from: previousBaseFrame, to: newBaseFrame) {
            if wasDragging || previousStyle == .regular {
                return .settle
            }
            return hasSizeChange(from: previousBaseFrame, to: newBaseFrame) ? .resize : .reflow
        }
        if previousHovered != newHovered {
            return newHovered ? .hoverEnter : .hoverExit
        }
        return nil
    }

    /// 返回指定帧过渡类型对应的动画时长秒数。
    static func transitionDuration(for kind: FrameTransitionKind) -> TimeInterval {
        switch kind {
        case .reflow:
            return AppConstants.layoutReflowAnimationDuration
        case .resize:
            return AppConstants.layoutResizeAnimationDuration
        case .settle:
            return AppConstants.layoutSettleAnimationDuration
        case .hoverEnter, .hoverExit:
            return AppConstants.hoverAnimationDuration
        }
    }

    /// 返回与 Web 端同频对齐的帧过渡 Core Animation 贝塞尔缓动曲线。
    static func resolveTimingFunction(for kind: FrameTransitionKind) -> CAMediaTimingFunction {
        switch kind {
        case .reflow:
            return makeTimingFunction(
                AppConstants.layoutReflowCurveC1X, AppConstants.layoutReflowCurveC1Y,
                AppConstants.layoutReflowCurveC2X, AppConstants.layoutReflowCurveC2Y
            )
        case .resize, .settle:
            return makeTimingFunction(
                AppConstants.layoutSpringCurveC1X, AppConstants.layoutSpringCurveC1Y,
                AppConstants.layoutSpringCurveC2X, AppConstants.layoutSpringCurveC2Y
            )
        case .hoverEnter:
            return makeTimingFunction(
                AppConstants.hoverEnterCurveC1X, AppConstants.hoverEnterCurveC1Y,
                AppConstants.hoverEnterCurveC2X, AppConstants.hoverEnterCurveC2Y
            )
        case .hoverExit:
            return makeTimingFunction(
                AppConstants.hoverExitCurveC1X, AppConstants.hoverExitCurveC1Y,
                AppConstants.hoverExitCurveC2X, AppConstants.hoverExitCurveC2Y
            )
        }
    }
}

/// 为 NativeGlassBackdropView 扩展几何阈值判断、变换构造与帧过渡动画派发能力。
extension NativeGlassBackdropView {
    /// 判断两个矩形在坐标或尺寸上是否存在达到动画阈值的显著变化。
    static func hasFrameChange(from oldRect: NSRect, to newRect: NSRect) -> Bool {
        let epsilon = AppConstants.frameAnimationEpsilon
        return abs(oldRect.origin.x - newRect.origin.x) >= epsilon
            || abs(oldRect.origin.y - newRect.origin.y) >= epsilon
            || hasSizeChange(from: oldRect, to: newRect)
    }

    /// 判断两个矩形在宽度或高度上是否存在达到动画阈值的尺寸变化。
    static func hasSizeChange(from oldRect: NSRect, to newRect: NSRect) -> Bool {
        let epsilon = AppConstants.frameAnimationEpsilon
        return abs(oldRect.width - newRect.width) >= epsilon
            || abs(oldRect.height - newRect.height) >= epsilon
    }

    /// 提取玻璃底座当前实时视觉矩形以支持动画中途无缝衔接。
    static func currentVisualFrame(for view: NSView) -> NSRect {
        let hasActiveAnimation = view.layer?.animation(forKey: AppConstants.frameTransitionAnimationKey) != nil
            || view.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) != nil
        if hasActiveAnimation,
           let presentationFrame = view.layer?.presentation()?.frame,
           presentationFrame.width > 0,
           presentationFrame.height > 0 {
            return presentationFrame
        }
        return view.frame
    }

    /// 提取玻璃底座当前实时视觉透明度以平滑承接中途退场。
    static func currentVisualOpacity(for view: NSView) -> Float {
        if view.layer?.animation(forKey: AppConstants.widgetLifecycleAnimationKey) != nil,
           let presentationOpacity = view.layer?.presentation()?.opacity {
            return presentationOpacity
        }
        return view.layer?.opacity ?? AppConstants.opacityVisible
    }

    /// 计算将目标矩形图层在视觉上映射回起始矩形的三维缩放平移矩阵。
    static func frameTransitionTransform(
        from oldFrame: NSRect,
        to targetFrame: NSRect,
        anchorPoint: CGPoint
    ) -> CATransform3D {
        let scaleX = oldFrame.width / targetFrame.width
        let scaleY = oldFrame.height / targetFrame.height
        let anchorX = anchorPoint.x * targetFrame.width
        let anchorY = anchorPoint.y * targetFrame.height
        let targetCenterX = targetFrame.width * AppConstants.centerAnchorRatio - anchorX
        let targetCenterY = targetFrame.height * AppConstants.centerAnchorRatio - anchorY
        let oldCenterX = oldFrame.midX - targetFrame.minX - anchorX
        let oldCenterY = oldFrame.midY - targetFrame.minY - anchorY
        var transform = CATransform3DIdentity
        transform = CATransform3DTranslate(transform, oldCenterX, oldCenterY, 0)
        transform = CATransform3DScale(transform, scaleX, scaleY, AppConstants.unitScaleZ)
        transform = CATransform3DTranslate(transform, -targetCenterX, -targetCenterY, 0)
        return transform
    }

    /// 计算围绕视图几何中心等比缩放并叠加二维位移的三维变换矩阵。
    static func centeredScaleTransform(
        scale: CGFloat,
        offsetX: CGFloat = 0,
        offsetY: CGFloat = 0,
        boundsSize: CGSize,
        anchorPoint: CGPoint
    ) -> CATransform3D {
        let anchorX = anchorPoint.x * boundsSize.width
        let anchorY = anchorPoint.y * boundsSize.height
        let centerX = boundsSize.width * AppConstants.centerAnchorRatio - anchorX
        let centerY = boundsSize.height * AppConstants.centerAnchorRatio - anchorY
        var transform = CATransform3DIdentity
        transform = CATransform3DTranslate(transform, centerX + offsetX, centerY + offsetY, 0)
        transform = CATransform3DScale(transform, scale, scale, AppConstants.unitScaleZ)
        transform = CATransform3DTranslate(transform, -centerX, -centerY, 0)
        return transform
    }

    /// 移除指定玻璃底座图层上残留的帧过渡与生命周期显式动画。
    func removeLayerAnimations(from view: NSView) {
        view.layer?.removeAnimation(forKey: AppConstants.frameTransitionAnimationKey)
        view.layer?.removeAnimation(forKey: AppConstants.widgetLifecycleAnimationKey)
    }

    /// 按场景对应的时长与缓动曲线对目标玻璃底座执行帧过渡变换动画。
    func animateFrameTransitions(_ animations: [FrameTransitionAnimation]) {
        for animation in animations {
            guard let layer = animation.view.layer,
                  animation.fromFrame.width > 0, animation.fromFrame.height > 0,
                  animation.targetFrame.width > 0, animation.targetFrame.height > 0 else {
                continue
            }
            let fromTransform = Self.frameTransitionTransform(
                from: animation.fromFrame,
                to: animation.targetFrame,
                anchorPoint: layer.anchorPoint
            )
            let transition = CABasicAnimation(keyPath: AppConstants.transformAnimationKeyPath)
            transition.fromValue = NSValue(caTransform3D: fromTransform)
            transition.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            transition.duration = Self.transitionDuration(for: animation.kind)
            transition.timingFunction = Self.resolveTimingFunction(for: animation.kind)
            layer.add(transition, forKey: AppConstants.frameTransitionAnimationKey)
        }
    }

    /// 使用四点贝塞尔控制坐标构造 Core Animation 缓动时间函数。
    private static func makeTimingFunction(
        _ c1x: Float,
        _ c1y: Float,
        _ c2x: Float,
        _ c2y: Float
    ) -> CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: c1x, c1y, c2x, c2y)
    }
}

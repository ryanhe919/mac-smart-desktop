// 扩展桌面窗口控制器实现无缩放 HUD 纯透明度浮现过渡与残留动画清理能力。
import AppKit
import QuartzCore

/// 为 DesktopWindowController 扩展无缩放纯透明度 HUD 浮现过渡与动画移除能力。
extension DesktopWindowController {
    /// 在未启用减弱动态效果时为窗口分层根视图叠加纯透明度 HUD 浮现过渡动画。
    func animateHUDEnterTransitionIfNeeded() {
        removeHUDEnterTransition()
        guard !glassBackdropView.isReducedMotion,
              let layer = layeredContentView.layer,
              layeredContentView.bounds.width > 0,
              layeredContentView.bounds.height > 0 else {
            return
        }
        let opacityAnimation = CABasicAnimation(keyPath: AppConstants.opacityAnimationKeyPath)
        opacityAnimation.fromValue = AppConstants.hudEnterInitialOpacity
        opacityAnimation.toValue = AppConstants.opacityVisible
        opacityAnimation.duration = AppConstants.hudEnterAnimationDuration
        opacityAnimation.timingFunction = CAMediaTimingFunction(
            controlPoints: AppConstants.layoutReflowCurveC1X,
            AppConstants.layoutReflowCurveC1Y,
            AppConstants.layoutReflowCurveC2X,
            AppConstants.layoutReflowCurveC2Y
        )
        layer.add(opacityAnimation, forKey: AppConstants.hudEnterAnimationKey)
    }

    /// 移除窗口分层根视图上残留的 HUD 浮现过渡动画。
    func removeHUDEnterTransition() {
        layeredContentView.layer?.removeAnimation(forKey: AppConstants.hudEnterAnimationKey)
    }
}

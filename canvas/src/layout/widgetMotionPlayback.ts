// 封装小组件 FLIP 外壳与内容反缩放 Web Animation 的启停、中断插值与容器缩放判定逻辑。
import { LAYOUT_CONSTANTS } from "./constants";
import {
  type CubicBezierCurve,
  type MotionRect,
  type WidgetFlipKeyframes,
  evaluateCubicBezier,
  lerpMotionRect,
} from "./widgetMotion";

/** 记录画布容器宽高用于区分窗口整体缩放与小组件布局变更。 */
export interface ContainerSize {
  width: number;
  height: number;
}

/** 保存当前正在播放的外壳及内容补偿 Web Animation 句柄和插值参数。 */
export interface ActiveWidgetAnimation {
  fromRect: MotionRect;
  toRect: MotionRect;
  durationMs: number;
  curve: CubicBezierCurve;
  shellAnimation: Animation;
  contentAnimation: Animation | null;
  contentOpacityAnimation: Animation | null;
}

/** 读取网格容器当前视口宽高像素尺寸。 */
export function readContainerSize(container: HTMLElement | null): ContainerSize | null {
  if (container === null) {
    return null;
  }
  const rect = container.getBoundingClientRect();
  return { width: rect.width, height: rect.height };
}

/** 判断画布容器尺寸相对上次记录是否发生了超过阈值的窗口缩放。 */
export function hasContainerResized(
  prev: ContainerSize | null,
  next: ContainerSize | null,
): boolean {
  if (prev === null || next === null) {
    return false;
  }
  return (
    Math.abs(prev.width - next.width) > LAYOUT_CONSTANTS.CONTAINER_RESIZE_EPSILON_PX ||
    Math.abs(prev.height - next.height) > LAYOUT_CONSTANTS.CONTAINER_RESIZE_EPSILON_PX
  );
}

/** 安全取消单个可能已结束或为测试桩对象的 Web Animation 实例。 */
export function safeCancelAnimation(animation: Animation | null): void {
  if (animation !== null && typeof animation.cancel === "function") {
    animation.cancel();
  }
}

/** 根据进行中动画当前播放时间计算打断瞬间的精确视觉矩形。 */
export function resolveInterruptedRect(active: ActiveWidgetAnimation): MotionRect {
  const rawTime = active.shellAnimation.currentTime;
  const elapsedMs = typeof rawTime === "number" && Number.isFinite(rawTime) ? rawTime : 0;
  const rawProgress =
    active.durationMs > 0 ? Math.min(1, Math.max(0, elapsedMs / active.durationMs)) : 1;
  const easedProgress = evaluateCubicBezier(
    rawProgress,
    active.curve[0],
    active.curve[1],
    active.curve[2],
    active.curve[3],
  );
  return lerpMotionRect(active.fromRect, active.toRect, easedProgress);
}

/** 结合手势松手实时矩形与进行中动画进度确定本次 FLIP 的起始视觉矩形。 */
export function resolveFirstRect(
  prevRect: MotionRect,
  fromGesture: boolean,
  liveRect: MotionRect | null,
  activeAnim: ActiveWidgetAnimation | null,
): MotionRect {
  if (fromGesture && liveRect !== null) {
    return liveRect;
  }
  if (activeAnim !== null) {
    return resolveInterruptedRect(activeAnim);
  }
  return prevRect;
}

/** 在缩放形变场景下启动内容层同步反缩放与柔和透明度稳定过渡动画。 */
function startContentCompensationAnimations(
  contentEl: HTMLElement | null,
  plan: WidgetFlipKeyframes,
): {
  contentAnimation: Animation | null;
  contentOpacityAnimation: Animation | null;
} {
  if (
    plan.contentKeyframes === null ||
    contentEl === null ||
    typeof contentEl.animate !== "function"
  ) {
    return { contentAnimation: null, contentOpacityAnimation: null };
  }
  const contentAnimation = contentEl.animate(plan.contentKeyframes, {
    duration: plan.durationMs,
    easing: plan.easing,
    fill: "none",
  });
  const contentOpacityAnimation = contentEl.animate(
    [{ opacity: LAYOUT_CONSTANTS.MOTION_CONTENT_START_OPACITY }, { opacity: 1 }],
    {
      duration: LAYOUT_CONSTANTS.MOTION_CONTENT_OPACITY_MS,
      easing: LAYOUT_CONSTANTS.MOTION_CONTENT_OPACITY_EASING,
      fill: "none",
    },
  );
  return { contentAnimation, contentOpacityAnimation };
}

/** 在支持 Web Animations API 的环境中启动外壳 FLIP 及可选内容反缩放动画。 */
export function startFlipAnimations(
  motionEl: HTMLElement | null,
  contentEl: HTMLElement | null,
  firstRect: MotionRect,
  lastRect: MotionRect,
  plan: WidgetFlipKeyframes,
  onComplete: () => void,
): ActiveWidgetAnimation | null {
  if (motionEl === null || typeof motionEl.animate !== "function") {
    return null;
  }
  const shellAnimation = motionEl.animate(plan.shellKeyframes, {
    duration: plan.durationMs,
    easing: plan.easing,
    fill: "none",
  });
  const { contentAnimation, contentOpacityAnimation } = startContentCompensationAnimations(
    contentEl,
    plan,
  );
  shellAnimation.onfinish = onComplete;
  shellAnimation.oncancel = onComplete;
  return {
    fromRect: firstRect,
    toRect: lastRect,
    durationMs: plan.durationMs,
    curve: plan.curve,
    shellAnimation,
    contentAnimation,
    contentOpacityAnimation,
  };
}

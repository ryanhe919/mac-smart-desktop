// 提供小组件 FLIP 位置形变计算、三次贝塞尔求值与反缩放关键帧纯函数引擎。
import { LAYOUT_CONSTANTS, MOTION_BEZIER_CURVES } from "./constants";

/** 表示用于 FLIP 动效计算的视口视觉矩形坐标与尺寸。 */
export interface MotionRect {
  left: number;
  top: number;
  width: number;
  height: number;
}

/** 表示单次小组件布局变更归类后的动效语义类型。 */
export type WidgetMotionKind = "none" | "reflow" | "resize" | "settle";

/** 表示标准三次贝塞尔缓动曲线的四个控制点坐标元组。 */
export type CubicBezierCurve = readonly [number, number, number, number];

/** 表示以左上角为原点的 FLIP 位移与缩放差量计算结果。 */
export interface FlipDelta {
  dx: number;
  dy: number;
  scaleX: number;
  scaleY: number;
  isMoved: boolean;
  isResized: boolean;
  isChanged: boolean;
}

/** 表示外壳 FLIP 与内部内容反缩放关键帧及播放时序配置。 */
export interface WidgetFlipKeyframes {
  shellKeyframes: Keyframe[];
  contentKeyframes: Keyframe[] | null;
  durationMs: number;
  easing: string;
  curve: CubicBezierCurve;
}

/** 将数值裁剪至零到一闭区间范围内。 */
function clampUnit(value: number): number {
  return Math.min(1, Math.max(0, value));
}

/** 计算三次贝塞尔单轴多项式在参数位置的函数值。 */
function evaluateCubicAxis(u: number, a: number, b: number, c: number): number {
  return ((a * u + b) * u + c) * u;
}

/** 计算三次贝塞尔单轴多项式在参数位置的一阶导数值。 */
function evaluateCubicSlope(u: number, a: number, b: number, c: number): number {
  return (3 * a * u + 2 * b) * u + c;
}

/** 使用牛顿法与二分兜底反解指定横坐标对应的贝塞尔曲线参数值。 */
function solveBezierParameter(t: number, x1: number, x2: number): number {
  const cx = 3 * x1;
  const bx = 3 * (x2 - x1) - cx;
  const ax = 1 - cx - bx;
  let u = t;
  for (let i = 0; i < LAYOUT_CONSTANTS.BEZIER_NEWTON_MAX_ITERATIONS; i += 1) {
    const err = evaluateCubicAxis(u, ax, bx, cx) - t;
    if (Math.abs(err) < LAYOUT_CONSTANTS.BEZIER_EPSILON) {
      return u;
    }
    const slope = evaluateCubicSlope(u, ax, bx, cx);
    if (Math.abs(slope) < LAYOUT_CONSTANTS.BEZIER_EPSILON) {
      break;
    }
    u = clampUnit(u - err / slope);
  }
  return bisectBezierParameter(t, ax, bx, cx);
}

/** 通过区间二分法收敛求解三次贝塞尔横坐标对应的参数位置。 */
function bisectBezierParameter(t: number, ax: number, bx: number, cx: number): number {
  let low = 0;
  let high = 1;
  let mid = t;
  for (let i = 0; i < LAYOUT_CONSTANTS.BEZIER_BISECT_MAX_ITERATIONS; i += 1) {
    mid = (low + high) / 2;
    const value = evaluateCubicAxis(mid, ax, bx, cx);
    if (Math.abs(value - t) < LAYOUT_CONSTANTS.BEZIER_EPSILON) {
      return mid;
    }
    if (value < t) {
      low = mid;
    } else {
      high = mid;
    }
  }
  return mid;
}

/** 精确求解标准三次贝塞尔缓动曲线在归一化时间点的纵坐标进度值。 */
export function evaluateCubicBezier(
  t: number,
  x1: number,
  y1: number,
  x2: number,
  y2: number,
): number {
  if (t <= 0) {
    return 0;
  }
  if (t >= 1) {
    return 1;
  }
  const u = solveBezierParameter(t, x1, x2);
  const cy = 3 * y1;
  const by = 3 * (y2 - y1) - cy;
  const ay = 1 - cy - by;
  return evaluateCubicAxis(u, ay, by, cy);
}

/** 按指定插值进度在起止视觉矩形之间线性计算当前中途矩形。 */
export function lerpMotionRect(from: MotionRect, to: MotionRect, progress: number): MotionRect {
  return {
    left: from.left + (to.left - from.left) * progress,
    top: from.top + (to.top - from.top) * progress,
    width: Math.max(
      LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX,
      from.width + (to.width - from.width) * progress,
    ),
    height: Math.max(
      LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX,
      from.height + (to.height - from.height) * progress,
    ),
  };
}

/** 以左上角原点计算起止视觉矩形间的 FLIP 位移和缩放差量并过滤微小抖动。 */
export function computeFlipDelta(first: MotionRect, last: MotionRect): FlipDelta {
  if (
    first.width < LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX ||
    first.height < LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX ||
    last.width < LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX ||
    last.height < LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX
  ) {
    return {
      dx: 0,
      dy: 0,
      scaleX: 1,
      scaleY: 1,
      isMoved: false,
      isResized: false,
      isChanged: false,
    };
  }
  const rawDx = first.left - last.left;
  const rawDy = first.top - last.top;
  const rawScaleX = first.width / last.width;
  const rawScaleY = first.height / last.height;
  const dx = Math.abs(rawDx) < LAYOUT_CONSTANTS.MOTION_SUBPIXEL_EPSILON_PX ? 0 : rawDx;
  const dy = Math.abs(rawDy) < LAYOUT_CONSTANTS.MOTION_SUBPIXEL_EPSILON_PX ? 0 : rawDy;
  const scaleX = Math.abs(rawScaleX - 1) < LAYOUT_CONSTANTS.MOTION_SCALE_EPSILON ? 1 : rawScaleX;
  const scaleY = Math.abs(rawScaleY - 1) < LAYOUT_CONSTANTS.MOTION_SCALE_EPSILON ? 1 : rawScaleY;
  const isMoved = dx !== 0 || dy !== 0;
  const isResized = scaleX !== 1 || scaleY !== 1;
  return { dx, dy, scaleX, scaleY, isMoved, isResized, isChanged: isMoved || isResized };
}

/** 根据 FLIP 差量、手势来源与网格尺寸是否变化判定对应的动效类型。 */
export function classifyWidgetMotion(
  delta: FlipDelta,
  fromGesture: boolean,
  isGridResized: boolean = delta.isResized,
): WidgetMotionKind {
  if (!delta.isChanged) {
    return "none";
  }
  if (fromGesture) {
    return "settle";
  }
  return isGridResized ? "resize" : "reflow";
}

/** 将控制点元组格式化为标准 CSS cubic-bezier 缓动表达式。 */
export function formatCubicBezierCss(curve: CubicBezierCurve): string {
  return `cubic-bezier(${curve[0]}, ${curve[1]}, ${curve[2]}, ${curve[3]})`;
}

/** 将变换浮点数规范化为无科学计数法的简洁字符串。 */
function formatMotionNumber(value: number): string {
  if (Math.abs(value) < LAYOUT_CONSTANTS.MOTION_ZERO_THRESHOLD) {
    return "0";
  }
  return String(Number(value.toFixed(LAYOUT_CONSTANTS.MOTION_NUMBER_PRECISION)));
}

/** 将像素位移值格式化为有效 CSS 长度片段。 */
function formatMotionPx(value: number): string {
  const formatted = formatMotionNumber(value);
  return formatted === "0" ? "0" : `${formatted}px`;
}

/** 解析指定动效类型对应的时长与缓动控制点配置。 */
function resolveMotionTiming(kind: Exclude<WidgetMotionKind, "none">): {
  durationMs: number;
  curve: CubicBezierCurve;
} {
  if (kind === "settle") {
    return {
      durationMs: LAYOUT_CONSTANTS.MOTION_SETTLE_MS,
      curve: MOTION_BEZIER_CURVES.RESIZE_SETTLE,
    };
  }
  if (kind === "resize") {
    return {
      durationMs: LAYOUT_CONSTANTS.MOTION_RESIZE_MS,
      curve: MOTION_BEZIER_CURVES.RESIZE_SETTLE,
    };
  }
  return {
    durationMs: LAYOUT_CONSTANTS.MOTION_REFLOW_MS,
    curve: MOTION_BEZIER_CURVES.REFLOW,
  };
}

/** 按固定步数采样生成含缩放外壳关键帧及同步反缩放内容关键帧序列。 */
function buildSampledScaleKeyframes(
  delta: FlipDelta,
  durationMs: number,
  curve: CubicBezierCurve,
): WidgetFlipKeyframes {
  const steps = LAYOUT_CONSTANTS.MOTION_SAMPLE_STEPS;
  const shellKeyframes: Keyframe[] = [];
  const contentKeyframes: Keyframe[] = [];
  for (let step = 0; step <= steps; step += 1) {
    const offset = step / steps;
    const progress = evaluateCubicBezier(offset, curve[0], curve[1], curve[2], curve[3]);
    const tx = delta.dx * (1 - progress);
    const ty = delta.dy * (1 - progress);
    const sx = Math.max(
      LAYOUT_CONSTANTS.MOTION_COUNTER_SCALE_MIN,
      delta.scaleX + (1 - delta.scaleX) * progress,
    );
    const sy = Math.max(
      LAYOUT_CONSTANTS.MOTION_COUNTER_SCALE_MIN,
      delta.scaleY + (1 - delta.scaleY) * progress,
    );
    const invSx = 1 / sx;
    const invSy = 1 / sy;
    shellKeyframes.push({
      offset,
      transform: `translate3d(${formatMotionPx(tx)}, ${formatMotionPx(ty)}, 0) scale(${formatMotionNumber(sx)}, ${formatMotionNumber(sy)})`,
    });
    contentKeyframes.push({
      offset,
      transform: `scale(${formatMotionNumber(invSx)}, ${formatMotionNumber(invSy)})`,
    });
  }
  return {
    shellKeyframes,
    contentKeyframes,
    durationMs,
    easing: LAYOUT_CONSTANTS.MOTION_SAMPLED_EASING,
    curve,
  };
}

/** 构建两帧无内容反缩放的纯位移或拖拽归位缩放外壳关键帧方案。 */
function buildSimpleShellKeyframes(
  delta: FlipDelta,
  durationMs: number,
  curve: CubicBezierCurve,
): WidgetFlipKeyframes {
  const tx = formatMotionPx(delta.dx);
  const ty = formatMotionPx(delta.dy);
  const sx = Math.max(LAYOUT_CONSTANTS.MOTION_COUNTER_SCALE_MIN, delta.scaleX);
  const sy = Math.max(LAYOUT_CONSTANTS.MOTION_COUNTER_SCALE_MIN, delta.scaleY);
  const fromTransform = delta.isResized
    ? `translate3d(${tx}, ${ty}, 0) scale(${formatMotionNumber(sx)}, ${formatMotionNumber(sy)})`
    : `translate3d(${tx}, ${ty}, 0)`;
  const toTransform = delta.isResized ? "translate3d(0, 0, 0) scale(1, 1)" : "translate3d(0, 0, 0)";
  return {
    shellKeyframes: [{ transform: fromTransform }, { transform: toTransform }],
    contentKeyframes: null,
    durationMs,
    easing: formatCubicBezierCss(curve),
    curve,
  };
}

/** 根据 FLIP 差量、动效类别与网格尺寸变化构建外壳及可选内容反缩放关键帧方案。 */
export function buildWidgetFlipKeyframes(
  delta: FlipDelta,
  kind: WidgetMotionKind,
  isGridResized: boolean = delta.isResized,
): WidgetFlipKeyframes {
  if (kind === "none" || !delta.isChanged) {
    return {
      shellKeyframes: [],
      contentKeyframes: null,
      durationMs: 0,
      easing: LAYOUT_CONSTANTS.MOTION_SAMPLED_EASING,
      curve: MOTION_BEZIER_CURVES.LINEAR,
    };
  }
  const { durationMs, curve } = resolveMotionTiming(kind);
  if (isGridResized && (kind === "resize" || delta.isResized)) {
    return buildSampledScaleKeyframes(delta, durationMs, curve);
  }
  return buildSimpleShellKeyframes(delta, durationMs, curve);
}

/** 综合主题减弱动效标记与系统媒体查询判断当前是否应禁用运动动画。 */
export function isReducedMotionActive(themeReducedMotion: boolean): boolean {
  if (themeReducedMotion) {
    return true;
  }
  if (typeof window === "undefined" || typeof window.matchMedia !== "function") {
    return false;
  }
  return window.matchMedia(LAYOUT_CONSTANTS.REDUCED_MOTION_MEDIA_QUERY).matches;
}

/** 从 DOM 元素读取用于 FLIP 计算的视口边界矩形结构。 */
export function readMotionRect(element: HTMLElement): MotionRect {
  const rect = element.getBoundingClientRect();
  return {
    left: rect.left,
    top: rect.top,
    width: rect.width,
    height: rect.height,
  };
}

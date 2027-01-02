// 渲染编辑态拖拽与缩放期间通过纯 GPU FLIP 平滑跟随目标网格槽位的吸附预览虚框。
import type { GridRect } from "@bridge/types";
import { type RefObject, useEffect, useLayoutEffect, useRef, useState } from "react";
import { LAYOUT_CONSTANTS, MOTION_BEZIER_CURVES } from "./constants";
import { areGridRectsEqual } from "./gridGeometry";
import {
  type MotionRect,
  computeFlipDelta,
  evaluateCubicBezier,
  formatCubicBezierCss,
  isReducedMotionActive,
  lerpMotionRect,
  readMotionRect,
} from "./widgetMotion";

/** 编辑态吸附预览虚框组件属性定义。 */
export interface SnapPreviewGhostProps {
  preview: GridRect | null;
  reducedMotion: boolean;
}

/** 保存吸附预览虚框进行中滑行动画与起止矩形记录的结构。 */
interface ActiveSnapAnimation {
  fromRect: MotionRect;
  toRect: MotionRect;
  animation: Animation;
}

/** 根据进行中滑行动画当前进度计算中断瞬间的虚框视觉矩形。 */
function resolveSnapMidpointRect(active: ActiveSnapAnimation): MotionRect {
  const rawTime = active.animation.currentTime;
  const elapsedMs = typeof rawTime === "number" && Number.isFinite(rawTime) ? rawTime : 0;
  const rawProgress = Math.min(
    1,
    Math.max(0, elapsedMs / LAYOUT_CONSTANTS.MOTION_SNAP_GHOST_GLIDE_MS),
  );
  const [x1, y1, x2, y2] = MOTION_BEZIER_CURVES.REFLOW;
  const easedProgress = evaluateCubicBezier(rawProgress, x1, y1, x2, y2);
  return lerpMotionRect(active.fromRect, active.toRect, easedProgress);
}

/** 构造吸附预览虚框从上一槽位滑向当前网格槽位的两帧纯变换关键帧。 */
function buildSnapGlideKeyframes(firstRect: MotionRect, lastRect: MotionRect): Keyframe[] | null {
  const delta = computeFlipDelta(firstRect, lastRect);
  if (!delta.isChanged) {
    return null;
  }
  const startTransform = delta.isResized
    ? `translate3d(${delta.dx}px, ${delta.dy}px, 0) scale(${delta.scaleX}, ${delta.scaleY})`
    : `translate3d(${delta.dx}px, ${delta.dy}px, 0)`;
  const endTransform = delta.isResized
    ? "translate3d(0, 0, 0) scale(1, 1)"
    : "translate3d(0, 0, 0)";
  return [{ transform: startTransform }, { transform: endTransform }];
}

/** 安全取消吸附预览虚框正在播放的滑行动画。 */
function cancelSnapAnimation(active: ActiveSnapAnimation | null): void {
  if (active !== null && typeof active.animation.cancel === "function") {
    active.animation.cancel();
  }
}

/** 在支持 Web Animations API 时启动吸附预览虚框跨格滑行动画。 */
function startSnapGlideAnimation(
  element: HTMLDivElement,
  firstRect: MotionRect,
  lastRect: MotionRect,
  tokenRef: RefObject<number>,
  activeAnimRef: RefObject<ActiveSnapAnimation | null>,
): void {
  if (typeof element.animate !== "function") {
    return;
  }
  const keyframes = buildSnapGlideKeyframes(firstRect, lastRect);
  if (keyframes === null) {
    return;
  }
  const token = tokenRef.current;
  const animation = element.animate(keyframes, {
    duration: LAYOUT_CONSTANTS.MOTION_SNAP_GHOST_GLIDE_MS,
    easing: formatCubicBezierCss(MOTION_BEZIER_CURVES.REFLOW),
    fill: "none",
  });
  const finish = (): void => {
    if (tokenRef.current === token) {
      activeAnimRef.current = null;
    }
  };
  animation.onfinish = finish;
  animation.oncancel = finish;
  activeAnimRef.current = { fromRect: firstRect, toRect: lastRect, animation };
}

/** 重置吸附预览虚框的动画状态与历史槽位引用。 */
function resetSnapTracking(
  tokenRef: RefObject<number>,
  activeAnimRef: RefObject<ActiveSnapAnimation | null>,
  prevRectRef: RefObject<MotionRect | null>,
  prevGridRef: RefObject<GridRect | null>,
): void {
  tokenRef.current += 1;
  cancelSnapAnimation(activeAnimRef.current);
  activeAnimRef.current = null;
  prevRectRef.current = null;
  prevGridRef.current = null;
}

/** 处理单次预览槽位更新并在跨格或尺寸变化时驱动虚框平滑滑行。 */
function syncSnapPreviewFrame(
  element: HTMLDivElement,
  nextGrid: GridRect,
  reducedMotion: boolean,
  prevRectRef: RefObject<MotionRect | null>,
  prevGridRef: RefObject<GridRect | null>,
  tokenRef: RefObject<number>,
  activeAnimRef: RefObject<ActiveSnapAnimation | null>,
): void {
  const lastRect = readMotionRect(element);
  if (prevRectRef.current === null || prevGridRef.current === null) {
    prevRectRef.current = lastRect;
    prevGridRef.current = nextGrid;
    return;
  }
  if (areGridRectsEqual(prevGridRef.current, nextGrid)) {
    return;
  }
  const firstRect =
    activeAnimRef.current === null
      ? prevRectRef.current
      : resolveSnapMidpointRect(activeAnimRef.current);
  tokenRef.current += 1;
  cancelSnapAnimation(activeAnimRef.current);
  activeAnimRef.current = null;
  prevRectRef.current = lastRect;
  prevGridRef.current = nextGrid;
  if (!isReducedMotionActive(reducedMotion)) {
    startSnapGlideAnimation(element, firstRect, lastRect, tokenRef, activeAnimRef);
  }
}

/** 管理吸附预览虚框跨格或改跨度时平滑滑行动画生命周期的辅助 Hook。 */
function useSnapPreviewGlide(
  ghostRef: RefObject<HTMLDivElement | null>,
  preview: GridRect | null,
  reducedMotion: boolean,
): void {
  const prevRectRef = useRef<MotionRect | null>(null);
  const prevGridRef = useRef<GridRect | null>(null);
  const activeAnimRef = useRef<ActiveSnapAnimation | null>(null);
  const tokenRef = useRef<number>(0);
  const previewX = preview?.x ?? null;
  const previewY = preview?.y ?? null;
  const previewW = preview?.w ?? null;
  const previewH = preview?.h ?? null;

  useEffect(() => {
    return () => resetSnapTracking(tokenRef, activeAnimRef, prevRectRef, prevGridRef);
  }, []);

  useLayoutEffect(() => {
    if (previewX === null || previewY === null || previewW === null || previewH === null) {
      resetSnapTracking(tokenRef, activeAnimRef, prevRectRef, prevGridRef);
      return;
    }
    const element = ghostRef.current;
    if (element !== null) {
      syncSnapPreviewFrame(
        element,
        { x: previewX, y: previewY, w: previewW, h: previewH },
        reducedMotion,
        prevRectRef,
        prevGridRef,
        tokenRef,
        activeAnimRef,
      );
    }
  }, [ghostRef, previewX, previewY, previewW, previewH, reducedMotion]);
}

/** 追踪吸附预览虚框跨格切换触发的 180ms M4 脉冲微光相位。 */
function useSnapPulsePhase(preview: GridRect | null, reducedMotion: boolean): number {
  const prevKeyRef = useRef<string | null>(null);
  const [pulsePhase, setPulsePhase] = useState<number>(0);
  const nextKey = preview === null ? null : `${preview.x}:${preview.y}:${preview.w}:${preview.h}`;

  useEffect(() => {
    if (nextKey === null) {
      prevKeyRef.current = null;
      setPulsePhase(0);
      return;
    }
    if (prevKeyRef.current !== null && prevKeyRef.current !== nextKey && !reducedMotion) {
      setPulsePhase((prev) => prev + 1);
    }
    prevKeyRef.current = nextKey;
  }, [nextKey, reducedMotion]);

  return pulsePhase;
}

/** 渲染带初次淡入、跨格平滑滑行 FLIP 动效、M4 尺码角标与脉冲微光的网格吸附预览虚框。 */
export function SnapPreviewGhost({ preview, reducedMotion }: SnapPreviewGhostProps) {
  const ghostRef = useRef<HTMLDivElement | null>(null);
  useSnapPreviewGlide(ghostRef, preview, reducedMotion);
  const pulsePhase = useSnapPulsePhase(preview, reducedMotion);

  if (preview === null) {
    return null;
  }
  const pulseClass =
    pulsePhase === 0
      ? ""
      : pulsePhase % 2 === 1
        ? "sd-snap-ghost--pulse"
        : "sd-snap-ghost--pulse-alt";
  return (
    <div
      ref={ghostRef}
      aria-hidden="true"
      data-snap-size={`${preview.w}${LAYOUT_CONSTANTS.SNAP_SIZE_SEPARATOR}${preview.h}`}
      className={`sd-snap-ghost z-10 ${pulseClass}`.trim()}
      style={{
        gridColumn: `${preview.x + 1} / span ${preview.w}`,
        gridRow: `${preview.y + 1} / span ${preview.h}`,
      }}
    >
      <span className="sd-snap-size-badge sd-mono-tabular">
        {preview.w}
        {LAYOUT_CONSTANTS.SNAP_SIZE_SEPARATOR}
        {preview.h}
      </span>
    </div>
  );
}

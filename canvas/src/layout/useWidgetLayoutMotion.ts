// 驱动桌面小组件在网格重排、尺寸形变与拖拽缩放松手时执行 GPU FLIP 与反缩放动效。
import type { GridRect } from "@bridge/types";
import { type RefObject, useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { areGridRectsEqual } from "./gridGeometry";
import {
  type MotionRect,
  type WidgetMotionKind,
  buildWidgetFlipKeyframes,
  classifyWidgetMotion,
  computeFlipDelta,
  isReducedMotionActive,
  readMotionRect,
} from "./widgetMotion";
import {
  type ActiveWidgetAnimation,
  type ContainerSize,
  hasContainerResized,
  readContainerSize,
  resolveFirstRect,
  safeCancelAnimation,
  startFlipAnimations,
} from "./widgetMotionPlayback";

/** 表示拖拽期间实时像素位移样本的结构。 */
export interface MotionDragSample {
  readonly dx: number;
  readonly dy: number;
}

/** 表示缩放期间实时像素尺寸样本的结构。 */
export interface MotionResizeSample {
  readonly width: number;
  readonly height: number;
}

/** 驱动单个小组件 FLIP 布局与形变动效 Hook 的输入参数集合。 */
export interface UseWidgetLayoutMotionParams {
  grid: GridRect;
  gridContainerRef: RefObject<HTMLElement | null>;
  shellRef: RefObject<HTMLDivElement | null>;
  motionRef: RefObject<HTMLDivElement | null>;
  contentRef: RefObject<HTMLDivElement | null>;
  isInteracting: boolean;
  isResizing?: boolean;
  dragOffset: MotionDragSample | null;
  resizeSize: MotionResizeSample | null;
  reducedMotion: boolean;
  onSyncHitRegions: () => void;
  onSetDragging?: (isDragging: boolean) => void;
}

/** 暴露给小组件宿主外壳的当前动效语义与状态标记集合。 */
export interface WidgetLayoutMotionState {
  motionKind: WidgetMotionKind;
  isAnimating: boolean;
  isRelocating: boolean;
}

/** 记录小组件上一帧落稳的网格、视觉矩形、容器尺寸与交互标记。 */
interface PrevLayoutSnapshot {
  grid: GridRect;
  rect: MotionRect;
  containerSize: ContainerSize | null;
  wasInteracting: boolean;
  wasResizing: boolean;
}

/** 封装单次布局提交帧动效判定所需的内部可变引用集合。 */
interface MotionFrameContext {
  gridContainerRef: RefObject<HTMLElement | null>;
  shellRef: RefObject<HTMLDivElement | null>;
  motionRef: RefObject<HTMLDivElement | null>;
  contentRef: RefObject<HTMLDivElement | null>;
  prevStateRef: RefObject<PrevLayoutSnapshot | null>;
  liveRectRef: RefObject<MotionRect | null>;
  activeAnimRef: RefObject<ActiveWidgetAnimation | null>;
  animTokenRef: RefObject<number>;
  onSyncHitRegionsRef: RefObject<() => void>;
  onSetDraggingRef: RefObject<((isDragging: boolean) => void) | undefined>;
  cancelActiveAnimations: () => void;
  setMotionKind: (kind: WidgetMotionKind) => void;
}

/** 在实时拖拽或缩放期间取消残留布局动画并持续记录当前视觉矩形。 */
function recordInteractingFrame(
  ctx: MotionFrameContext,
  shellEl: HTMLDivElement,
  currentGrid: GridRect,
  containerSize: ContainerSize | null,
  isResizingGesture: boolean,
): void {
  ctx.cancelActiveAnimations();
  const liveRect = readMotionRect(shellEl);
  ctx.liveRectRef.current = liveRect;
  const prev = ctx.prevStateRef.current;
  ctx.prevStateRef.current =
    prev === null
      ? {
          grid: currentGrid,
          rect: liveRect,
          containerSize,
          wasInteracting: true,
          wasResizing: isResizingGesture,
        }
      : {
          ...prev,
          containerSize,
          wasInteracting: true,
          wasResizing: prev.wasResizing || isResizingGesture,
        };
}

/** 写入最新落稳的布局快照并清空临时手势视觉矩形。 */
function commitSettledSnapshot(
  ctx: MotionFrameContext,
  grid: GridRect,
  rect: MotionRect,
  containerSize: ContainerSize | null,
): void {
  ctx.liveRectRef.current = null;
  ctx.prevStateRef.current = {
    grid,
    rect,
    containerSize,
    wasInteracting: false,
    wasResizing: false,
  };
}

/** 在确认起止视觉矩形与动效类别后启动新一轮 FLIP 动画并注册完成清理回调。 */
function launchFlipMotion(
  ctx: MotionFrameContext,
  firstRect: MotionRect,
  lastRect: MotionRect,
  fromGesture: boolean,
  isGridResized: boolean,
): void {
  const delta = computeFlipDelta(firstRect, lastRect);
  const kind = classifyWidgetMotion(delta, fromGesture, isGridResized);
  if (kind === "none") {
    return;
  }
  const plan = buildWidgetFlipKeyframes(delta, kind, isGridResized);
  const token = ctx.animTokenRef.current + 1;
  ctx.animTokenRef.current = token;
  const started = startFlipAnimations(
    ctx.motionRef.current,
    ctx.contentRef.current,
    firstRect,
    lastRect,
    plan,
    () => {
      if (ctx.animTokenRef.current !== token) {
        return;
      }
      ctx.activeAnimRef.current = null;
      ctx.setMotionKind("none");
    },
  );
  if (started !== null) {
    ctx.activeAnimRef.current = started;
    ctx.setMotionKind(kind);
  }
}

/** 评估单次布局提交是否发生网格变化或手势松手并同步热区与 FLIP 动效。 */
function evaluateLayoutMotionFrame(
  ctx: MotionFrameContext,
  currentGrid: GridRect,
  hasGestureSample: boolean,
  isResizingGesture: boolean,
  reducedMotion: boolean,
): void {
  const shellEl = ctx.shellRef.current;
  if (shellEl === null) {
    return;
  }
  const containerSize = readContainerSize(ctx.gridContainerRef.current);
  if (hasGestureSample) {
    recordInteractingFrame(ctx, shellEl, currentGrid, containerSize, isResizingGesture);
    return;
  }
  const lastRect = readMotionRect(shellEl);
  const prev = ctx.prevStateRef.current;
  if (prev === null) {
    commitSettledSnapshot(ctx, currentGrid, lastRect, containerSize);
    return;
  }
  const fromGesture = prev.wasInteracting;
  if (!fromGesture && areGridRectsEqual(prev.grid, currentGrid)) {
    if (isReducedMotionActive(reducedMotion)) {
      ctx.cancelActiveAnimations();
    }
    commitSettledSnapshot(ctx, currentGrid, lastRect, containerSize);
    return;
  }
  const isGridResized =
    prev.grid.w !== currentGrid.w || prev.grid.h !== currentGrid.h || prev.wasResizing;
  if (fromGesture) {
    ctx.onSetDraggingRef.current?.(false);
  }
  ctx.onSyncHitRegionsRef.current();
  const skipMotion =
    isReducedMotionActive(reducedMotion) || hasContainerResized(prev.containerSize, containerSize);
  const firstRect = resolveFirstRect(
    prev.rect,
    fromGesture,
    ctx.liveRectRef.current,
    ctx.activeAnimRef.current,
  );
  commitSettledSnapshot(ctx, currentGrid, lastRect, containerSize);
  ctx.cancelActiveAnimations();
  if (!skipMotion) {
    launchFlipMotion(ctx, firstRect, lastRect, fromGesture, isGridResized);
  }
}

/** 在窗口尺寸缩放且网格未变时静默刷新基准矩形避免误触发动画的辅助 Hook。 */
function useSilentContainerRectSync(
  gridContainerRef: RefObject<HTMLElement | null>,
  shellRef: RefObject<HTMLDivElement | null>,
  isInteractingRef: RefObject<boolean>,
  activeAnimRef: RefObject<ActiveWidgetAnimation | null>,
  prevStateRef: RefObject<PrevLayoutSnapshot | null>,
): void {
  useEffect(() => {
    const container = gridContainerRef.current;
    if (container === null || typeof ResizeObserver !== "function") {
      return undefined;
    }
    const observer = new ResizeObserver(() => {
      if (isInteractingRef.current || activeAnimRef.current !== null) {
        return;
      }
      const shellEl = shellRef.current;
      const prev = prevStateRef.current;
      if (shellEl === null || prev === null) {
        return;
      }
      prevStateRef.current = {
        ...prev,
        rect: readMotionRect(shellEl),
        containerSize: readContainerSize(container),
      };
    });
    observer.observe(container);
    return () => observer.disconnect();
  }, [gridContainerRef, shellRef, isInteractingRef, activeAnimRef, prevStateRef]);
}

/** 初始化并维护单个小组件布局动效所需的可变引用与统一动画取消回调。 */
function useMotionContextRefs(
  params: UseWidgetLayoutMotionParams,
  setMotionKind: (kind: WidgetMotionKind) => void,
): {
  frameCtxRef: RefObject<MotionFrameContext | null>;
  isInteractingRef: RefObject<boolean>;
  activeAnimRef: RefObject<ActiveWidgetAnimation | null>;
  prevStateRef: RefObject<PrevLayoutSnapshot | null>;
  cancelActiveAnimations: () => void;
} {
  const prevStateRef = useRef<PrevLayoutSnapshot | null>(null);
  const liveRectRef = useRef<MotionRect | null>(null);
  const activeAnimRef = useRef<ActiveWidgetAnimation | null>(null);
  const animTokenRef = useRef<number>(0);
  const isInteractingRef = useRef<boolean>(params.isInteracting);
  isInteractingRef.current = params.isInteracting;
  const onSyncHitRegionsRef = useRef(params.onSyncHitRegions);
  onSyncHitRegionsRef.current = params.onSyncHitRegions;
  const onSetDraggingRef = useRef(params.onSetDragging);
  onSetDraggingRef.current = params.onSetDragging;

  const cancelActiveAnimations = useCallback((): void => {
    animTokenRef.current += 1;
    const active = activeAnimRef.current;
    activeAnimRef.current = null;
    if (active !== null) {
      safeCancelAnimation(active.shellAnimation);
      safeCancelAnimation(active.contentAnimation);
      safeCancelAnimation(active.contentOpacityAnimation);
    }
    setMotionKind("none");
  }, [setMotionKind]);

  const frameCtxRef = useRef<MotionFrameContext | null>(null);
  frameCtxRef.current = {
    gridContainerRef: params.gridContainerRef,
    shellRef: params.shellRef,
    motionRef: params.motionRef,
    contentRef: params.contentRef,
    prevStateRef,
    liveRectRef,
    activeAnimRef,
    animTokenRef,
    onSyncHitRegionsRef,
    onSetDraggingRef,
    cancelActiveAnimations,
    setMotionKind,
  };
  return { frameCtxRef, isInteractingRef, activeAnimRef, prevStateRef, cancelActiveAnimations };
}

/** 在单次布局提交帧评估网格坐标与手势采样并触发热区同步及 FLIP 动效的辅助 Hook。 */
function useLayoutMotionEffect(
  frameCtxRef: RefObject<MotionFrameContext | null>,
  params: UseWidgetLayoutMotionParams,
): void {
  const { x: gridX, y: gridY, w: gridW, h: gridH } = params.grid;
  const { isInteracting, reducedMotion } = params;
  const isResizing = params.isResizing === true;
  const dragDx = params.dragOffset?.dx ?? null;
  const dragDy = params.dragOffset?.dy ?? null;
  const resizeW = params.resizeSize?.width ?? null;
  const resizeH = params.resizeSize?.height ?? null;

  useLayoutEffect(() => {
    const isResizingGesture = isResizing || resizeW !== null || resizeH !== null;
    const hasGestureSample =
      isInteracting || dragDx !== null || dragDy !== null || isResizingGesture;
    if (frameCtxRef.current !== null) {
      evaluateLayoutMotionFrame(
        frameCtxRef.current,
        { x: gridX, y: gridY, w: gridW, h: gridH },
        hasGestureSample,
        isResizingGesture,
        reducedMotion,
      );
    }
  }, [
    frameCtxRef,
    gridX,
    gridY,
    gridW,
    gridH,
    isInteracting,
    isResizing,
    dragDx,
    dragDy,
    resizeW,
    resizeH,
    reducedMotion,
  ]);
}

/** 追踪小组件网格与手势变化并协调原生热区零延迟刷新及 GPU FLIP 动效的自定义 Hook。 */
export function useWidgetLayoutMotion(
  params: UseWidgetLayoutMotionParams,
): WidgetLayoutMotionState {
  const [motionKind, setMotionKind] = useState<WidgetMotionKind>("none");
  const refs = useMotionContextRefs(params, setMotionKind);

  useEffect(() => refs.cancelActiveAnimations, [refs.cancelActiveAnimations]);
  useSilentContainerRectSync(
    params.gridContainerRef,
    params.shellRef,
    refs.isInteractingRef,
    refs.activeAnimRef,
    refs.prevStateRef,
  );
  useLayoutMotionEffect(refs.frameCtxRef, params);
  return {
    motionKind,
    isAnimating: motionKind !== "none",
    isRelocating: motionKind === "reflow" || motionKind === "resize",
  };
}

// 封装编辑模式下小组件的平滑拖拽移动、右下角手柄缩放与 60fps 热区同步手势逻辑。
import type { GridConfig, GridRect, WidgetInstance } from "@bridge/types";
import {
  type GridCellMetrics,
  areGridRectsEqual,
  computeGridMetrics,
  computeSnappedMoveGrid,
  computeSnappedResizeGrid,
} from "@layout/gridGeometry";
import {
  type PointerEventHandler,
  type RefObject,
  useCallback,
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
} from "react";
import { WIDGET_CORE_CONSTANTS } from "./constants";
import {
  type DragPixelOffset,
  type ResizePixelSize,
  attachWindowPointerSession,
  computeClampedResizePixels,
  createFrameSyncScheduler,
  resolveResizeBounds,
} from "./gesturePointerSession";

export type { DragPixelOffset, ResizePixelSize } from "./gesturePointerSession";

/** 驱动单个小组件编辑态手势的输入依赖集合。 */
export interface UseWidgetGesturesParams {
  widget: WidgetInstance;
  allWidgets: readonly WidgetInstance[];
  grid: GridConfig;
  gridContainerRef: RefObject<HTMLElement | null>;
  cardRef: RefObject<HTMLDivElement | null>;
  isEditing: boolean;
  onSyncHitRegions: () => void;
  onSetDragging: (isDragging: boolean) => void;
  onSnapPreviewChange: (preview: GridRect | null) => void;
  onCommitPlacement: (widgetId: string, grid: GridRect, locked: boolean) => void;
  onNotifyToast: (message: string) => void;
}

/** 单个小组件编辑态拖拽与缩放手势的状态及事件句柄返回接口。 */
export interface WidgetGestureHandle {
  isInteracting: boolean;
  isResizing: boolean;
  dragOffset: DragPixelOffset | null;
  resizeSize: ResizePixelSize | null;
  handleCardPointerDown: PointerEventHandler<HTMLElement>;
  handleResizePointerDown: PointerEventHandler<HTMLButtonElement>;
}

/** 指针手势会话共享的最新回调与拖拽标志同步上下文。 */
interface GestureSessionHooks {
  readonly latestParamsRef: RefObject<UseWidgetGesturesParams>;
  readonly observedInteractingRef: RefObject<boolean>;
  readonly setDragFlag: (active: boolean) => void;
  readonly markGestureEnded: () => void;
  readonly clearCleanup: () => void;
}

/** 结束拖拽或缩放手势、按需自动提交锁定位置并兜底释放拖拽标志防止泄漏。 */
function finalizePlacementChange(
  widgetId: string,
  originGrid: GridRect,
  finalGrid: GridRect,
  aborted: boolean,
  hasMoved: boolean,
  hooks: GestureSessionHooks,
): void {
  const params = hooks.latestParamsRef.current;
  params.onSnapPreviewChange(null);
  if (aborted) {
    hooks.setDragFlag(false);
    return;
  }
  const hasCommitted = !areGridRectsEqual(originGrid, finalGrid);
  if (hasCommitted) {
    params.onCommitPlacement(widgetId, finalGrid, true);
    params.onNotifyToast(WIDGET_CORE_CONSTANTS.AUTO_LOCK_TOAST_TEXT);
  }
  if (!hasCommitted && (!hasMoved || !hooks.observedInteractingRef.current)) {
    hooks.setDragFlag(false);
    return;
  }
  hooks.markGestureEnded();
}

/** 创建并启动编辑态位置拖拽指针会话。 */
function launchMovePointerSession(
  startX: number,
  startY: number,
  metrics: GridCellMetrics,
  params: UseWidgetGesturesParams,
  setDragOffset: (offset: DragPixelOffset | null) => void,
  hooks: GestureSessionHooks,
): () => void {
  const otherWidgets = params.allWidgets.filter((item) => item.id !== params.widget.id);
  const originGrid = params.widget.grid;
  const frameSync = createFrameSyncScheduler(() =>
    hooks.latestParamsRef.current.onSyncHitRegions(),
  );
  let activeDrag = false;
  let lockedHintShown = false;
  let latestGrid = originGrid;

  const onMove = (moveEvent: PointerEvent): void => {
    const dx = moveEvent.clientX - startX;
    const dy = moveEvent.clientY - startY;
    if (!activeDrag && Math.hypot(dx, dy) < WIDGET_CORE_CONSTANTS.DRAG_THRESHOLD_PX) {
      return;
    }
    if (hooks.latestParamsRef.current.widget.locked) {
      if (!lockedHintShown) {
        lockedHintShown = true;
        hooks.latestParamsRef.current.onNotifyToast(WIDGET_CORE_CONSTANTS.LOCKED_DRAG_HINT);
      }
      return;
    }
    if (!activeDrag) {
      activeDrag = true;
      hooks.setDragFlag(true);
    }
    latestGrid = computeSnappedMoveGrid(originGrid, dx, dy, metrics, params.grid, otherWidgets);
    setDragOffset({ dx, dy });
    hooks.latestParamsRef.current.onSnapPreviewChange(latestGrid);
    frameSync.schedule();
  };

  return attachWindowPointerSession(onMove, (aborted) => {
    hooks.clearCleanup();
    frameSync.cancel();
    if (!activeDrag) {
      return;
    }
    setDragOffset(null);
    finalizePlacementChange(params.widget.id, originGrid, latestGrid, aborted, true, hooks);
  });
}

/** 创建并启动编辑态右下角手柄缩放指针会话。 */
function launchResizePointerSession(
  startX: number,
  startY: number,
  startRect: DOMRect,
  metrics: GridCellMetrics,
  params: UseWidgetGesturesParams,
  setResizeSize: (size: ResizePixelSize | null) => void,
  hooks: GestureSessionHooks,
): () => void {
  const otherWidgets = params.allWidgets.filter((item) => item.id !== params.widget.id);
  const originGrid = params.widget.grid;
  const frameSync = createFrameSyncScheduler(() =>
    hooks.latestParamsRef.current.onSyncHitRegions(),
  );
  let hasMoved = false;
  let latestGrid = originGrid;

  hooks.setDragFlag(true);
  setResizeSize({ width: startRect.width, height: startRect.height });
  hooks.latestParamsRef.current.onSnapPreviewChange(originGrid);

  const onMove = (moveEvent: PointerEvent): void => {
    const dx = moveEvent.clientX - startX;
    const dy = moveEvent.clientY - startY;
    if (dx !== 0 || dy !== 0) {
      hasMoved = true;
    }
    latestGrid = computeSnappedResizeGrid(
      originGrid,
      dx,
      dy,
      metrics,
      params.grid,
      otherWidgets,
      resolveResizeBounds(params.grid),
    );
    setResizeSize(computeClampedResizePixels(startRect, dx, dy, originGrid, metrics, params.grid));
    hooks.latestParamsRef.current.onSnapPreviewChange(latestGrid);
    frameSync.schedule();
  };

  return attachWindowPointerSession(onMove, (aborted) => {
    hooks.clearCleanup();
    frameSync.cancel();
    setResizeSize(null);
    finalizePlacementChange(params.widget.id, originGrid, latestGrid, aborted, hasMoved, hooks);
  });
}

/** 维护进行中手势的中止守卫、卸载清理与拖拽标志同步兜底逻辑的辅助 Hook。 */
function useGestureLifecycleGuards(
  isEditing: boolean,
  locked: boolean,
  isInteracting: boolean,
  gestureEndSeq: number,
  cleanupRef: RefObject<(() => void) | null>,
  dragActiveRef: RefObject<boolean>,
  observedInteractingRef: RefObject<boolean>,
  setDragFlag: (active: boolean) => void,
): void {
  useEffect(() => {
    if ((!isEditing || locked) && cleanupRef.current !== null) {
      const abort = cleanupRef.current;
      cleanupRef.current = null;
      abort();
    }
  }, [isEditing, locked, cleanupRef]);

  useEffect(() => {
    return () => {
      cleanupRef.current?.();
      cleanupRef.current = null;
      setDragFlag(false);
    };
  }, [cleanupRef, setDragFlag]);

  useLayoutEffect(() => {
    if (isInteracting) {
      observedInteractingRef.current = true;
      return;
    }
    observedInteractingRef.current = false;
    if (dragActiveRef.current && gestureEndSeq >= 0) {
      setDragFlag(false);
    }
  }, [isInteracting, gestureEndSeq, dragActiveRef, observedInteractingRef, setDragFlag]);
}

/** 构造卡片拖拽移动指针按下事件处理器。 */
function useCardMovePointerHandler(
  cleanupRef: RefObject<(() => void) | null>,
  setDragOffset: (offset: DragPixelOffset | null) => void,
  sessionHooks: GestureSessionHooks,
): PointerEventHandler<HTMLElement> {
  return useCallback(
    (event) => {
      const current = sessionHooks.latestParamsRef.current;
      const container = current.gridContainerRef.current;
      if (
        !current.isEditing ||
        event.button !== WIDGET_CORE_CONSTANTS.PRIMARY_MOUSE_BUTTON ||
        container === null
      ) {
        return;
      }
      event.preventDefault();
      const metrics = computeGridMetrics(container.getBoundingClientRect(), current.grid);
      cleanupRef.current?.();
      cleanupRef.current = launchMovePointerSession(
        event.clientX,
        event.clientY,
        metrics,
        current,
        setDragOffset,
        sessionHooks,
      );
    },
    [cleanupRef, setDragOffset, sessionHooks],
  );
}

/** 构造右下角手柄缩放指针按下事件处理器。 */
function useResizeHandlePointerHandler(
  cleanupRef: RefObject<(() => void) | null>,
  setResizeSize: (size: ResizePixelSize | null) => void,
  sessionHooks: GestureSessionHooks,
): PointerEventHandler<HTMLButtonElement> {
  return useCallback(
    (event) => {
      const current = sessionHooks.latestParamsRef.current;
      const container = current.gridContainerRef.current;
      const cardElement = current.cardRef.current;
      if (
        !current.isEditing ||
        current.widget.locked ||
        event.button !== WIDGET_CORE_CONSTANTS.PRIMARY_MOUSE_BUTTON ||
        container === null ||
        cardElement === null
      ) {
        return;
      }
      event.stopPropagation();
      event.preventDefault();
      const startRect = cardElement.getBoundingClientRect();
      const metrics = computeGridMetrics(container.getBoundingClientRect(), current.grid);
      cleanupRef.current?.();
      cleanupRef.current = launchResizePointerSession(
        event.clientX,
        event.clientY,
        startRect,
        metrics,
        current,
        setResizeSize,
        sessionHooks,
      );
    },
    [cleanupRef, setResizeSize, sessionHooks],
  );
}

/** 初始化手势会话共享的参数引用、幂等拖拽标记写入器与清理回调集合。 */
function useGestureSessionHooks(
  params: UseWidgetGesturesParams,
  cleanupRef: RefObject<(() => void) | null>,
  dragActiveRef: RefObject<boolean>,
  observedInteractingRef: RefObject<boolean>,
  setGestureEndSeq: (updater: (seq: number) => number) => void,
): GestureSessionHooks {
  const latestParamsRef = useRef<UseWidgetGesturesParams>(params);
  latestParamsRef.current = params;
  const setDragFlag = useCallback(
    (active: boolean): void => {
      if (dragActiveRef.current === active) {
        return;
      }
      dragActiveRef.current = active;
      latestParamsRef.current.onSetDragging(active);
    },
    [dragActiveRef],
  );
  return useRef<GestureSessionHooks>({
    latestParamsRef,
    observedInteractingRef,
    setDragFlag,
    markGestureEnded: () => setGestureEndSeq((seq) => seq + 1),
    clearCleanup: () => {
      cleanupRef.current = null;
    },
  }).current;
}

/** 管理编辑态小组件拖拽移动与手柄缩放手势生命周期的自定义 Hook。 */
export function useWidgetGestures(params: UseWidgetGesturesParams): WidgetGestureHandle {
  const [dragOffset, setDragOffset] = useState<DragPixelOffset | null>(null);
  const [resizeSize, setResizeSize] = useState<ResizePixelSize | null>(null);
  const [gestureEndSeq, setGestureEndSeq] = useState<number>(0);
  const cleanupRef = useRef<(() => void) | null>(null);
  const dragActiveRef = useRef<boolean>(false);
  const observedInteractingRef = useRef<boolean>(false);
  const isInteracting = dragOffset !== null || resizeSize !== null;
  const sessionHooks = useGestureSessionHooks(
    params,
    cleanupRef,
    dragActiveRef,
    observedInteractingRef,
    setGestureEndSeq,
  );

  useGestureLifecycleGuards(
    params.isEditing,
    params.widget.locked,
    isInteracting,
    gestureEndSeq,
    cleanupRef,
    dragActiveRef,
    observedInteractingRef,
    sessionHooks.setDragFlag,
  );
  const handleCardPointerDown = useCardMovePointerHandler(cleanupRef, setDragOffset, sessionHooks);
  const handleResizePointerDown = useResizeHandlePointerHandler(
    cleanupRef,
    setResizeSize,
    sessionHooks,
  );
  return {
    isInteracting,
    isResizing: resizeSize !== null,
    dragOffset,
    resizeSize,
    handleCardPointerDown,
    handleResizePointerDown,
  };
}

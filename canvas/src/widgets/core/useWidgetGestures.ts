// 封装编辑模式下小组件的平滑拖拽移动、右下角手柄缩放与 60fps 热区同步手势逻辑。
import type { GridConfig, GridRect, WidgetInstance } from "@bridge/types";
import {
  type GridCellMetrics,
  type GridSizeBounds,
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
  useRef,
  useState,
} from "react";
import { WIDGET_CORE_CONSTANTS } from "./constants";

/** 拖拽位移实时像素偏移量。 */
export interface DragPixelOffset {
  dx: number;
  dy: number;
}

/** 缩放拖拽期间的实时像素宽高。 */
export interface ResizePixelSize {
  width: number;
  height: number;
}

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

const RESIZE_BOUNDS: GridSizeBounds = {
  minW: WIDGET_CORE_CONSTANTS.MIN_GRID_W,
  minH: WIDGET_CORE_CONSTANTS.MIN_GRID_H,
  maxW: WIDGET_CORE_CONSTANTS.MAX_GRID_W,
  maxH: WIDGET_CORE_CONSTANTS.MAX_GRID_H,
};

/** 计算网格跨度对应的真实像素长度。 */
function spanToPixels(span: number, cellPx: number, gapPx: number): number {
  return span * cellPx + Math.max(0, span - 1) * gapPx;
}

/** 将数值裁剪至指定闭区间范围。 */
function clampNumber(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

/** 创建合并帧级请求的热区同步调度器。 */
function createFrameSyncScheduler(onSync: () => void): {
  schedule: () => void;
  cancel: () => void;
} {
  let frameId: number | null = null;
  return {
    schedule: () => {
      if (frameId !== null) {
        return;
      }
      frameId = window.requestAnimationFrame(() => {
        frameId = null;
        onSync();
      });
    },
    cancel: () => {
      if (frameId !== null) {
        window.cancelAnimationFrame(frameId);
        frameId = null;
      }
    },
  };
}

/** 计算缩放拖拽期间受合法单元格边界约束的实时像素宽高。 */
function computeClampedResizePixels(
  startRect: DOMRect,
  dx: number,
  dy: number,
  origin: GridRect,
  metrics: GridCellMetrics,
  grid: GridConfig,
): ResizePixelSize {
  const maxSpanW = Math.min(RESIZE_BOUNDS.maxW, grid.columns - origin.x);
  const maxSpanH = Math.min(RESIZE_BOUNDS.maxH, grid.rows - origin.y);
  const minPxW = spanToPixels(RESIZE_BOUNDS.minW, metrics.cellW, metrics.gapPx);
  const minPxH = spanToPixels(RESIZE_BOUNDS.minH, metrics.cellH, metrics.gapPx);
  const maxPxW = spanToPixels(Math.max(RESIZE_BOUNDS.minW, maxSpanW), metrics.cellW, metrics.gapPx);
  const maxPxH = spanToPixels(Math.max(RESIZE_BOUNDS.minH, maxSpanH), metrics.cellH, metrics.gapPx);
  return {
    width: clampNumber(startRect.width + dx, minPxW, maxPxW),
    height: clampNumber(startRect.height + dy, minPxH, maxPxH),
  };
}

/** 注册窗口级指针移动与释放监听并返回幂等清理函数。 */
function attachWindowPointerSession(
  onMove: (event: PointerEvent) => void,
  onEnd: () => void,
): () => void {
  let finished = false;
  const finish = (): void => {
    if (finished) {
      return;
    }
    finished = true;
    window.removeEventListener("pointermove", onMove);
    window.removeEventListener("pointerup", finish);
    window.removeEventListener("pointercancel", finish);
    onEnd();
  };
  window.addEventListener("pointermove", onMove);
  window.addEventListener("pointerup", finish);
  window.addEventListener("pointercancel", finish);
  return finish;
}

/** 结束拖拽或缩放手势并在网格变化时自动提交锁定位置。 */
function finalizePlacementChange(
  widgetId: string,
  originGrid: GridRect,
  finalGrid: GridRect,
  params: Pick<
    UseWidgetGesturesParams,
    | "onSnapPreviewChange"
    | "onSetDragging"
    | "onCommitPlacement"
    | "onNotifyToast"
    | "onSyncHitRegions"
  >,
): void {
  params.onSnapPreviewChange(null);
  params.onSetDragging(false);
  if (!areGridRectsEqual(originGrid, finalGrid)) {
    params.onCommitPlacement(widgetId, finalGrid, true);
    params.onNotifyToast(WIDGET_CORE_CONSTANTS.AUTO_LOCK_TOAST_TEXT);
  }
  window.requestAnimationFrame(params.onSyncHitRegions);
}

/** 创建并启动编辑态位置拖拽指针会话。 */
function launchMovePointerSession(
  startX: number,
  startY: number,
  metrics: GridCellMetrics,
  params: UseWidgetGesturesParams,
  setDragOffset: (offset: DragPixelOffset | null) => void,
): () => void {
  const otherWidgets = params.allWidgets.filter((item) => item.id !== params.widget.id);
  const originGrid = params.widget.grid;
  const frameSync = createFrameSyncScheduler(params.onSyncHitRegions);
  let activeDrag = false;
  let lockedHintShown = false;
  let latestGrid = originGrid;

  const onMove = (moveEvent: PointerEvent): void => {
    const dx = moveEvent.clientX - startX;
    const dy = moveEvent.clientY - startY;
    if (!activeDrag && Math.hypot(dx, dy) < WIDGET_CORE_CONSTANTS.DRAG_THRESHOLD_PX) {
      return;
    }
    if (params.widget.locked) {
      if (!lockedHintShown) {
        lockedHintShown = true;
        params.onNotifyToast(WIDGET_CORE_CONSTANTS.LOCKED_DRAG_HINT);
      }
      return;
    }
    if (!activeDrag) {
      activeDrag = true;
      params.onSetDragging(true);
    }
    latestGrid = computeSnappedMoveGrid(originGrid, dx, dy, metrics, params.grid, otherWidgets);
    setDragOffset({ dx, dy });
    params.onSnapPreviewChange(latestGrid);
    frameSync.schedule();
  };

  return attachWindowPointerSession(onMove, () => {
    frameSync.cancel();
    if (!activeDrag) {
      return;
    }
    setDragOffset(null);
    finalizePlacementChange(params.widget.id, originGrid, latestGrid, params);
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
): () => void {
  const otherWidgets = params.allWidgets.filter((item) => item.id !== params.widget.id);
  const originGrid = params.widget.grid;
  const frameSync = createFrameSyncScheduler(params.onSyncHitRegions);
  let latestGrid = originGrid;

  params.onSetDragging(true);
  setResizeSize({ width: startRect.width, height: startRect.height });
  params.onSnapPreviewChange(originGrid);

  const onMove = (moveEvent: PointerEvent): void => {
    const dx = moveEvent.clientX - startX;
    const dy = moveEvent.clientY - startY;
    latestGrid = computeSnappedResizeGrid(
      originGrid,
      dx,
      dy,
      metrics,
      params.grid,
      otherWidgets,
      RESIZE_BOUNDS,
    );
    setResizeSize(computeClampedResizePixels(startRect, dx, dy, originGrid, metrics, params.grid));
    params.onSnapPreviewChange(latestGrid);
    frameSync.schedule();
  };

  return attachWindowPointerSession(onMove, () => {
    frameSync.cancel();
    setResizeSize(null);
    finalizePlacementChange(params.widget.id, originGrid, latestGrid, params);
  });
}

/** 管理编辑态小组件拖拽移动与手柄缩放手势生命周期的自定义 Hook。 */
export function useWidgetGestures(params: UseWidgetGesturesParams): WidgetGestureHandle {
  const [dragOffset, setDragOffset] = useState<DragPixelOffset | null>(null);
  const [resizeSize, setResizeSize] = useState<ResizePixelSize | null>(null);
  const cleanupRef = useRef<(() => void) | null>(null);

  useEffect(() => {
    return () => {
      cleanupRef.current?.();
      cleanupRef.current = null;
    };
  }, []);

  const handleCardPointerDown: PointerEventHandler<HTMLElement> = useCallback(
    (event) => {
      if (!params.isEditing || event.button !== WIDGET_CORE_CONSTANTS.PRIMARY_MOUSE_BUTTON) {
        return;
      }
      const container = params.gridContainerRef.current;
      if (container === null) {
        return;
      }
      event.preventDefault();
      const metrics = computeGridMetrics(container.getBoundingClientRect(), params.grid);
      cleanupRef.current?.();
      cleanupRef.current = launchMovePointerSession(
        event.clientX,
        event.clientY,
        metrics,
        params,
        setDragOffset,
      );
    },
    [params],
  );

  const handleResizePointerDown: PointerEventHandler<HTMLButtonElement> = useCallback(
    (event) => {
      if (
        !params.isEditing ||
        params.widget.locked ||
        event.button !== WIDGET_CORE_CONSTANTS.PRIMARY_MOUSE_BUTTON
      ) {
        return;
      }
      const container = params.gridContainerRef.current;
      const cardElement = params.cardRef.current;
      if (container === null || cardElement === null) {
        return;
      }
      event.stopPropagation();
      event.preventDefault();
      const startRect = cardElement.getBoundingClientRect();
      const metrics = computeGridMetrics(container.getBoundingClientRect(), params.grid);
      cleanupRef.current?.();
      cleanupRef.current = launchResizePointerSession(
        event.clientX,
        event.clientY,
        startRect,
        metrics,
        params,
        setResizeSize,
      );
    },
    [params],
  );

  return {
    isInteracting: dragOffset !== null || resizeSize !== null,
    isResizing: resizeSize !== null,
    dragOffset,
    resizeSize,
    handleCardPointerDown,
    handleResizePointerDown,
  };
}

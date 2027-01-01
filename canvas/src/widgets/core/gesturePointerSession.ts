// 提供编辑态小组件手势使用的窗口指针监听、帧级热区调度与缩放像素边界计算辅助函数。
import type { GridConfig, GridRect } from "@bridge/types";
import type { GridCellMetrics, GridSizeBounds } from "@layout/gridGeometry";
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

/** 根据当前画布网格配置动态计算编辑态手柄缩放允许的最小与最大跨度边界。 */
export function resolveResizeBounds(grid: GridConfig): GridSizeBounds {
  return {
    minW: WIDGET_CORE_CONSTANTS.MIN_GRID_W,
    minH: WIDGET_CORE_CONSTANTS.MIN_GRID_H,
    maxW: grid.columns,
    maxH: grid.rows,
  };
}

/** 计算网格跨度对应的真实像素长度。 */
function spanToPixels(span: number, cellPx: number, gapPx: number): number {
  return span * cellPx + Math.max(0, span - 1) * gapPx;
}

/** 将数值裁剪至指定闭区间范围。 */
function clampNumber(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

/** 创建合并帧级请求的热区同步调度器。 */
export function createFrameSyncScheduler(onSync: () => void): {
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

/** 计算缩放拖拽期间受画布网格边界约束的实时像素宽高。 */
export function computeClampedResizePixels(
  startRect: DOMRect,
  dx: number,
  dy: number,
  origin: GridRect,
  metrics: GridCellMetrics,
  grid: GridConfig,
): ResizePixelSize {
  const bounds = resolveResizeBounds(grid);
  const maxSpanW = Math.min(bounds.maxW, grid.columns - origin.x);
  const maxSpanH = Math.min(bounds.maxH, grid.rows - origin.y);
  const minPxW = spanToPixels(bounds.minW, metrics.cellW, metrics.gapPx);
  const minPxH = spanToPixels(bounds.minH, metrics.cellH, metrics.gapPx);
  const maxPxW = spanToPixels(Math.max(bounds.minW, maxSpanW), metrics.cellW, metrics.gapPx);
  const maxPxH = spanToPixels(Math.max(bounds.minH, maxSpanH), metrics.cellH, metrics.gapPx);
  return {
    width: clampNumber(startRect.width + dx, minPxW, maxPxW),
    height: clampNumber(startRect.height + dy, minPxH, maxPxH),
  };
}

/** 注册窗口级指针移动与释放监听并返回幂等清理函数。 */
export function attachWindowPointerSession(
  onMove: (event: PointerEvent) => void,
  onEnd: (aborted: boolean) => void,
): () => void {
  let finished = false;
  const finish = (aborted: boolean): void => {
    if (finished) {
      return;
    }
    finished = true;
    window.removeEventListener("pointermove", onMove);
    window.removeEventListener("pointerup", handlePointerEnd);
    window.removeEventListener("pointercancel", handlePointerEnd);
    onEnd(aborted);
  };
  const handlePointerEnd = (): void => {
    finish(false);
  };
  window.addEventListener("pointermove", onMove);
  window.addEventListener("pointerup", handlePointerEnd);
  window.addEventListener("pointercancel", handlePointerEnd);
  return () => finish(true);
}

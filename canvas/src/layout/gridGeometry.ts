// 提供桌面网格单元像素换算、拖拽移动吸附、手柄缩放约束与防重叠落位纯计算函数。
import type { GridConfig, GridRect, WidgetInstance } from "@bridge/types";
import { LAYOUT_CONSTANTS } from "./constants";

/** 单个网格单元宽高与步进距离的像素度量结构。 */
export interface GridCellMetrics {
  cellW: number;
  cellH: number;
  stepX: number;
  stepY: number;
  gapPx: number;
}

/** 网格尺寸范围上下界定义。 */
export interface GridSizeBounds {
  minW: number;
  minH: number;
  maxW: number;
  maxH: number;
}

/** 将整数裁剪至指定闭区间范围内。 */
function clampInt(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, Math.round(value)));
}

/** 根据画布容器像素尺寸与网格配置计算每个单元与步进像素尺寸。 */
export function computeGridMetrics(containerRect: DOMRect, grid: GridConfig): GridCellMetrics {
  const innerW = Math.max(
    LAYOUT_CONSTANTS.MIN_CELL_DIMENSION_PX,
    containerRect.width - grid.safePaddingPx * 2,
  );
  const innerH = Math.max(
    LAYOUT_CONSTANTS.MIN_CELL_DIMENSION_PX,
    containerRect.height - grid.safePaddingPx * 2,
  );
  const totalGapX = Math.max(0, grid.columns - 1) * grid.cellGapPx;
  const totalGapY = Math.max(0, grid.rows - 1) * grid.cellGapPx;
  const cellW = Math.max(
    LAYOUT_CONSTANTS.MIN_CELL_DIMENSION_PX,
    (innerW - totalGapX) / grid.columns,
  );
  const cellH = Math.max(LAYOUT_CONSTANTS.MIN_CELL_DIMENSION_PX, (innerH - totalGapY) / grid.rows);
  return {
    cellW,
    cellH,
    stepX: cellW + grid.cellGapPx,
    stepY: cellH + grid.cellGapPx,
    gapPx: grid.cellGapPx,
  };
}

/** 判断两个网格矩形是否存在单元格交集。 */
export function doGridRectsOverlap(a: GridRect, b: GridRect): boolean {
  return a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.h && a.y + a.h > b.y;
}

/** 判断两个网格矩形坐标与尺寸是否完全一致。 */
export function areGridRectsEqual(a: GridRect, b: GridRect): boolean {
  return a.x === b.x && a.y === b.y && a.w === b.w && a.h === b.h;
}

/** 判断候选网格矩形是否与给定矩形列表中的任意一项重叠。 */
function overlapsAnyRect(candidate: GridRect, rects: readonly GridRect[]): boolean {
  return rects.some((other) => doGridRectsOverlap(candidate, other));
}

/** 计算两个一维闭开区间之间的重叠单元长度。 */
function computeSpanOverlap(startA: number, endA: number, startB: number, endB: number): number {
  return Math.max(0, Math.min(endA, endB) - Math.max(startA, startB));
}

/** 计算候选网格矩形侵入桌面水平中央壁纸呼吸区的列数。 */
function computeCenterColOverlap(candidate: GridRect, grid: GridConfig): number {
  if (grid.columns < LAYOUT_CONSTANTS.CENTER_ZONE_MIN_COLUMNS) {
    return 0;
  }
  const sideCols = Math.floor(grid.columns / LAYOUT_CONSTANTS.CENTER_ZONE_COL_DIVISOR);
  return computeSpanOverlap(
    candidate.x,
    candidate.x + candidate.w,
    sideCols,
    grid.columns - sideCols,
  );
}

/** 计算候选网格矩形侵入桌面垂直中央视觉区的行数。 */
function computeCenterRowOverlap(candidate: GridRect, grid: GridConfig): number {
  if (grid.rows < LAYOUT_CONSTANTS.CENTER_ZONE_MIN_ROWS) {
    return 0;
  }
  const edgeRows = Math.floor(grid.rows / LAYOUT_CONSTANTS.CENTER_ZONE_ROW_DIVISOR);
  return computeSpanOverlap(candidate.y, candidate.y + candidate.h, edgeRows, grid.rows - edgeRows);
}

/** 判断候选落位中心点是否相对期望位置跨越画布水平中线切换至对侧轨道。 */
function switchesGridRail(candidate: GridRect, desiredX: number, grid: GridConfig): boolean {
  const halfColumns = grid.columns / LAYOUT_CONSTANTS.HALF_DIVISOR;
  const desiredCenterX = desiredX + candidate.w / LAYOUT_CONSTANTS.HALF_DIVISOR;
  const candidateCenterX = candidate.x + candidate.w / LAYOUT_CONSTANTS.HALF_DIVISOR;
  return (
    (desiredCenterX < halfColumns && candidateCenterX > halfColumns) ||
    (desiredCenterX > halfColumns && candidateCenterX < halfColumns)
  );
}

/** 评估候选落位与期望坐标的距离以及对中央壁纸呼吸区与跨轨道迁移的惩罚分。 */
function scoreCenterAwareCandidate(
  candidate: GridRect,
  desiredX: number,
  desiredY: number,
  grid: GridConfig,
): number {
  const distSq = (candidate.x - desiredX) ** 2 + (candidate.y - desiredY) ** 2;
  const centerColOverlap = computeCenterColOverlap(candidate, grid);
  const centerRowOverlap = computeCenterRowOverlap(candidate, grid);
  const centerPenalty =
    centerColOverlap * LAYOUT_CONSTANTS.CENTER_COL_PENALTY_WEIGHT +
    centerColOverlap * centerRowOverlap * LAYOUT_CONSTANTS.CENTER_CORE_CELL_PENALTY_WEIGHT;
  const railPenalty = switchesGridRail(candidate, desiredX, grid)
    ? LAYOUT_CONSTANTS.OPPOSITE_RAIL_PENALTY_WEIGHT
    : 0;
  return distSq + centerPenalty + railPenalty;
}

/** 在整张画布网格内搜索距期望原点最近且不与障碍列表重叠的合法落位。 */
export function findNearestFreeRect(
  desiredX: number,
  desiredY: number,
  w: number,
  h: number,
  grid: GridConfig,
  obstacles: readonly GridRect[],
): GridRect | null {
  const maxX = Math.max(0, grid.columns - w);
  const maxY = Math.max(0, grid.rows - h);
  let best: GridRect | null = null;
  let bestDist = Number.POSITIVE_INFINITY;

  for (let y = 0; y <= maxY; y += 1) {
    for (let x = 0; x <= maxX; x += 1) {
      const candidate: GridRect = { x, y, w, h };
      if (overlapsAnyRect(candidate, obstacles)) {
        continue;
      }
      const dist = (x - desiredX) ** 2 + (y - desiredY) ** 2;
      if (dist < bestDist) {
        bestDist = dist;
        best = candidate;
      }
    }
  }
  return best;
}

/** 在整张画布网格内搜索优先同侧轨道且避开中央壁纸呼吸区的最近合法无碰撞落位。 */
export function findNearestFreeRectAvoidingCenter(
  desiredX: number,
  desiredY: number,
  w: number,
  h: number,
  grid: GridConfig,
  obstacles: readonly GridRect[],
): GridRect | null {
  const maxX = Math.max(0, grid.columns - w);
  const maxY = Math.max(0, grid.rows - h);
  let best: GridRect | null = null;
  let bestScore = Number.POSITIVE_INFINITY;

  for (let y = 0; y <= maxY; y += 1) {
    for (let x = 0; x <= maxX; x += 1) {
      const candidate: GridRect = { x, y, w, h };
      if (overlapsAnyRect(candidate, obstacles)) {
        continue;
      }
      const score = scoreCenterAwareCandidate(candidate, desiredX, desiredY, grid);
      if (score < bestScore) {
        bestScore = score;
        best = candidate;
      }
    }
  }
  return best;
}

/** 根据拖拽像素偏移计算吸附至合法非重叠或可局部轻推目标单元格的移动网格矩形。 */
export function computeSnappedMoveGrid(
  origin: GridRect,
  deltaX: number,
  deltaY: number,
  metrics: GridCellMetrics,
  grid: GridConfig,
  otherWidgets: readonly WidgetInstance[],
): GridRect {
  const maxX = Math.max(0, grid.columns - origin.w);
  const maxY = Math.max(0, grid.rows - origin.h);
  const desiredX = clampInt(origin.x + deltaX / metrics.stepX, 0, maxX);
  const desiredY = clampInt(origin.y + deltaY / metrics.stepY, 0, maxY);
  const direct: GridRect = { x: desiredX, y: desiredY, w: origin.w, h: origin.h };
  const allObstacles = otherWidgets.map((item) => item.grid);
  if (!overlapsAnyRect(direct, allObstacles)) {
    return direct;
  }
  const freeAll = findNearestFreeRect(desiredX, desiredY, origin.w, origin.h, grid, allObstacles);
  if (freeAll !== null) {
    return freeAll;
  }
  const lockedObstacles = otherWidgets.filter((item) => item.locked).map((item) => item.grid);
  if (!overlapsAnyRect(direct, lockedObstacles)) {
    return direct;
  }
  return origin;
}

/** 判断候选落位在不侵犯已锁定锚点的前提下能否为全部碰撞未锁定邻居求解无冲突避让空位。 */
function canReflowUnlockedNeighbors(
  candidate: GridRect,
  grid: GridConfig,
  otherWidgets: readonly WidgetInstance[],
): boolean {
  const lockedObstacles = otherWidgets.filter((item) => item.locked).map((item) => item.grid);
  if (overlapsAnyRect(candidate, lockedObstacles)) {
    return false;
  }
  const colliding = otherWidgets
    .filter((item) => !item.locked && doGridRectsOverlap(candidate, item.grid))
    .sort(
      (a, b) => a.grid.y - b.grid.y || a.grid.x - b.grid.x || b.priorityScore - a.priorityScore,
    );
  const stationary = otherWidgets.filter(
    (item) => item.locked || !doGridRectsOverlap(candidate, item.grid),
  );
  const occupied: GridRect[] = [candidate, ...stationary.map((item) => item.grid)];
  for (const neighbor of colliding) {
    const relocated = findNearestFreeRectAvoidingCenter(
      neighbor.grid.x,
      neighbor.grid.y,
      neighbor.grid.w,
      neighbor.grid.h,
      grid,
      occupied,
    );
    if (relocated === null) {
      return false;
    }
    occupied.push(relocated);
  }
  return true;
}

/** 根据缩放拖拽像素偏移计算合法尺寸范围内且不侵犯已锁定锚点的目标缩放网格矩形。 */
export function computeSnappedResizeGrid(
  origin: GridRect,
  deltaX: number,
  deltaY: number,
  metrics: GridCellMetrics,
  grid: GridConfig,
  otherWidgets: readonly WidgetInstance[],
  bounds: GridSizeBounds,
): GridRect {
  const limitW = Math.min(bounds.maxW, grid.columns - origin.x);
  const limitH = Math.min(bounds.maxH, grid.rows - origin.y);
  const targetW = clampInt(
    origin.w + deltaX / metrics.stepX,
    bounds.minW,
    Math.max(bounds.minW, limitW),
  );
  const targetH = clampInt(
    origin.h + deltaY / metrics.stepY,
    bounds.minH,
    Math.max(bounds.minH, limitH),
  );
  const obstacles = otherWidgets.map((item) => item.grid);
  const direct: GridRect = { x: origin.x, y: origin.y, w: targetW, h: targetH };
  if (!overlapsAnyRect(direct, obstacles)) {
    return direct;
  }
  if (canReflowUnlockedNeighbors(direct, grid, otherWidgets)) {
    return direct;
  }
  return findLargestNonOverlappingSize(origin, targetW, targetH, bounds, obstacles);
}

/** 在给定目标宽高以内搜索最接近目标尺寸且不与其他组件重叠的最大合法尺寸。 */
function findLargestNonOverlappingSize(
  origin: GridRect,
  targetW: number,
  targetH: number,
  bounds: GridSizeBounds,
  obstacles: readonly GridRect[],
): GridRect {
  let best: GridRect = origin;
  let bestScore = Number.POSITIVE_INFINITY;
  for (let h = bounds.minH; h <= targetH; h += 1) {
    for (let w = bounds.minW; w <= targetW; w += 1) {
      const candidate: GridRect = { x: origin.x, y: origin.y, w, h };
      if (overlapsAnyRect(candidate, obstacles)) {
        continue;
      }
      const score = (targetW - w) ** 2 + (targetH - h) ** 2;
      if (score < bestScore) {
        bestScore = score;
        best = candidate;
      }
    }
  }
  return best;
}

/** 根据目标预设尺寸档位计算原地扩缩或避开中央壁纸呼吸区的合法落位网格矩形。 */
export function computeSizePresetGrid(
  widget: WidgetInstance,
  presetSize: { w: number; h: number },
  grid: GridConfig,
  otherWidgets: readonly WidgetInstance[],
): GridRect {
  const w = Math.min(presetSize.w, grid.columns);
  const h = Math.min(presetSize.h, grid.rows);
  const desiredX = clampInt(widget.grid.x, 0, Math.max(0, grid.columns - w));
  const desiredY = clampInt(widget.grid.y, 0, Math.max(0, grid.rows - h));
  const direct: GridRect = { x: desiredX, y: desiredY, w, h };
  const lockedObstacles = otherWidgets.filter((item) => item.locked).map((item) => item.grid);
  if (!overlapsAnyRect(direct, lockedObstacles)) {
    return direct;
  }
  const allObstacles = otherWidgets.map((item) => item.grid);
  return (
    findNearestFreeRectAvoidingCenter(desiredX, desiredY, w, h, grid, allObstacles) ?? widget.grid
  );
}

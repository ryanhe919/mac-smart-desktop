// 实现 Mock Bridge 的 4-4-4 黄金 Bento 布局美化重排、局部轻推落位与四阶段审校进度模拟逻辑。
import {
  areGridRectsEqual,
  doGridRectsOverlap,
  findNearestFreeRect,
  findNearestFreeRectAvoidingCenter,
} from "@layout/gridGeometry";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  MOCK_BENTO_TEMPLATE_SLOTS,
  MOCK_CORE_WIDGET_IDS,
  MOCK_FULL_DESKTOP_KEYWORDS,
  MOCK_LAYOUT_BEAUTIFY_KEYWORDS,
  MOCK_LAYOUT_PRUNE_KEYWORDS,
} from "./constants";
import { BridgeRpcError } from "./nativeBridge";
import type {
  GridConfig,
  GridRect,
  PlannerStatusPayload,
  SizeHint,
  StateSnapshot,
  TimestampMs,
  WidgetInstance,
} from "./types";

/** Mock 规划器状态事件发射回调函数签名。 */
export type LayoutPlannerEmitter = (
  topic: typeof BRIDGE_EVENT_TOPICS.PLANNER_STATUS,
  payload: PlannerStatusPayload,
) => void;

/** 判断自然语言指令是否表达了整桌美化、整理或 Bento 重排布局意图。 */
export function isMockLayoutBeautifyPrompt(prompt: string): boolean {
  const lowered = prompt.toLowerCase();
  return MOCK_LAYOUT_BEAUTIFY_KEYWORDS.some((keyword) => lowered.includes(keyword));
}

/** 判断自然语言指令是否包含清理、移除或精简多余小组件的意图。 */
function isMockLayoutPrunePrompt(prompt: string): boolean {
  const lowered = prompt.toLowerCase();
  return MOCK_LAYOUT_PRUNE_KEYWORDS.some((keyword) => lowered.includes(keyword));
}

/** 将超出核心数量的额外未锁定自定义小组件平滑收纳至历史列表。 */
function pruneExtraUnlockedWidgets(snapshot: StateSnapshot, now: TimestampMs): void {
  if (snapshot.widgets.length <= MOCK_CORE_WIDGET_IDS.length) {
    return;
  }
  const coreIds = new Set<string>(MOCK_CORE_WIDGET_IDS);
  const excessCount = snapshot.widgets.length - MOCK_CORE_WIDGET_IDS.length;
  const prunableIds = new Set(
    snapshot.widgets
      .filter((item) => item.source === "user_prompt" && !item.locked && !coreIds.has(item.id))
      .sort((a, b) => a.priorityScore - b.priorityScore || a.lastInteractedAt - b.lastInteractedAt)
      .slice(0, excessCount)
      .map((item) => item.id),
  );
  if (prunableIds.size === 0) {
    return;
  }
  const retained: WidgetInstance[] = [];
  for (const widget of snapshot.widgets) {
    if (!prunableIds.has(widget.id)) {
      retained.push(widget);
      continue;
    }
    widget.status = "archived";
    widget.version += 1;
    widget.updatedAt = now;
    snapshot.archivedWidgets.unshift(widget);
  }
  snapshot.widgets = retained;
}

/** 判断当前布局指令是否属于全桌重排或全员已锁定场景，从而允许 AI 放置并解除锁定。 */
function shouldMockAllowMovingLocked(prompt: string, widgets: readonly WidgetInstance[]): boolean {
  if (widgets.length === 0) {
    return false;
  }
  if (widgets.every((item) => item.locked)) {
    return true;
  }
  const lowered = prompt.toLowerCase();
  return MOCK_FULL_DESKTOP_KEYWORDS.some((keyword) => lowered.includes(keyword));
}

/** 同步更新快照并向监听方发射整桌布局美化阶段状态事件。 */
function emitLayoutStage(
  snapshot: StateSnapshot,
  emit: LayoutPlannerEmitter,
  requestId: string,
  state: PlannerStatusPayload["state"],
  message: string,
): void {
  const status: PlannerStatusPayload = {
    state,
    requestId,
    targetWidgetId: BRIDGE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID,
    message,
    errorCode: null,
  };
  snapshot.plannerStatus = status;
  emit(BRIDGE_EVENT_TOPICS.PLANNER_STATUS, status);
}

/** 查找单个活跃组件在 4-4-4 黄金 Bento 基准表中的推荐坐标槽位。 */
function resolveCanonicalBentoSlot(widget: WidgetInstance): GridRect | null {
  if (widget.renderMode !== "schema") {
    return null;
  }
  switch (widget.spec.template) {
    case "project_pods":
      return { ...MOCK_BENTO_TEMPLATE_SLOTS.project_pods };
    case "context_brief":
      return { ...MOCK_BENTO_TEMPLATE_SLOTS.context_brief };
    case "dev_ports":
      return { ...MOCK_BENTO_TEMPLATE_SLOTS.dev_ports };
    case "inbox_dock":
      return { ...MOCK_BENTO_TEMPLATE_SLOTS.inbox_dock };
    case "quick_note":
      return { ...MOCK_BENTO_TEMPLATE_SLOTS.quick_note };
    default:
      return null;
  }
}

/** 在给定候选网格边界内安全校验并分配不与已占用槽位冲突的 Bento 坐标。 */
function allocateBentoSlot(
  widget: WidgetInstance,
  grid: GridConfig,
  occupied: readonly GridRect[],
): GridRect {
  const preferred = resolveCanonicalBentoSlot(widget);
  if (
    preferred !== null &&
    preferred.x + preferred.w <= grid.columns &&
    preferred.y + preferred.h <= grid.rows &&
    !occupied.some((item) => doGridRectsOverlap(preferred, item))
  ) {
    return preferred;
  }
  const w = Math.min(widget.grid.w, grid.columns);
  const h = Math.min(widget.grid.h, grid.rows);
  const preferredX =
    w <= BRIDGE_CONSTANTS.SIZE_S_GRID_W
      ? BRIDGE_CONSTANTS.MOCK_BENTO_RIGHT_RAIL_X
      : BRIDGE_CONSTANTS.MOCK_BENTO_LEFT_RAIL_X;
  return findNearestFreeRect(preferredX, 0, w, h, grid, occupied) ?? widget.grid;
}

/** 按全桌或局部整理规则将可移动组件对齐至 4-4-4 Bento 布局，凡由 AI 放置的组件统一置为未锁定。 */
function arrangeWidgetsIntoBentoGrid(
  snapshot: StateSnapshot,
  allowMovingLocked: boolean,
  now: TimestampMs,
): void {
  const fixed = allowMovingLocked ? [] : snapshot.widgets.filter((item) => item.locked);
  const occupied: GridRect[] = fixed.map((item) => item.grid);
  const movable = (
    allowMovingLocked ? [...snapshot.widgets] : snapshot.widgets.filter((item) => !item.locked)
  ).sort((a, b) => {
    const aHasCanonical = resolveCanonicalBentoSlot(a) !== null ? 0 : 1;
    const bHasCanonical = resolveCanonicalBentoSlot(b) !== null ? 0 : 1;
    return aHasCanonical - bHasCanonical || b.priorityScore - a.priorityScore;
  });
  for (const widget of movable) {
    const nextGrid = allocateBentoSlot(widget, snapshot.grid, occupied);
    occupied.push(nextGrid);
    const gridChanged = !areGridRectsEqual(widget.grid, nextGrid);
    const shouldUnlock = widget.locked;
    if (gridChanged || shouldUnlock) {
      widget.grid = nextGrid;
      widget.locked = false;
      widget.version += 1;
      widget.updatedAt = now;
    }
  }
}

/** 保持指定已锁定锚点位置不动的前提下将其余活跃组件整理为 4-4-4 黄金 Bento 布局。 */
export function arrangeWidgetsRespectingLocks(
  snapshot: StateSnapshot,
  now: TimestampMs,
  includeLockedIds: ReadonlySet<string>,
): string[] {
  const fixed = snapshot.widgets.filter((item) => item.locked && !includeLockedIds.has(item.id));
  const movable = snapshot.widgets.filter((item) => !item.locked || includeLockedIds.has(item.id));
  const occupied: GridRect[] = fixed.map((item) => item.grid);
  const movedIds: string[] = [];
  for (const widget of movable) {
    const nextGrid = allocateBentoSlot(widget, snapshot.grid, occupied);
    occupied.push(nextGrid);
    if (!areGridRectsEqual(widget.grid, nextGrid)) {
      widget.grid = nextGrid;
      widget.version += 1;
      widget.updatedAt = now;
      movedIds.push(widget.id);
    }
  }
  snapshot.generatedAt = now;
  return movedIds;
}

/** 执行 Mock 模式 4-4-4 Bento 美化重排并依序推送四阶段可视化审校状态。 */
export function executeMockLayoutBeautify(
  snapshot: StateSnapshot,
  prompt: string,
  requestId: string,
  emit: LayoutPlannerEmitter,
  now: TimestampMs,
): { widgetId: string; snapshot: StateSnapshot } {
  emitLayoutStage(snapshot, emit, requestId, "thinking", BRIDGE_CONSTANTS.MOCK_LAYOUT_THINKING_MSG);
  emitLayoutStage(
    snapshot,
    emit,
    requestId,
    "generating",
    BRIDGE_CONSTANTS.MOCK_LAYOUT_VERIFYING_MSG,
  );
  emitLayoutStage(
    snapshot,
    emit,
    requestId,
    "generating",
    BRIDGE_CONSTANTS.MOCK_LAYOUT_REFINING_MSG,
  );
  if (isMockLayoutPrunePrompt(prompt)) {
    pruneExtraUnlockedWidgets(snapshot, now);
  }
  const allowMovingLocked = shouldMockAllowMovingLocked(prompt, snapshot.widgets);
  arrangeWidgetsIntoBentoGrid(snapshot, allowMovingLocked, now);
  snapshot.generatedAt = now;
  emitLayoutStage(snapshot, emit, requestId, "ready", BRIDGE_CONSTANTS.MOCK_LAYOUT_READY_MSG);
  return {
    widgetId: BRIDGE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID,
    snapshot: structuredClone(snapshot),
  };
}

/** 校验网格坐标与宽高是否完全位于画布网格合法边界内。 */
function isValidGridPlacement(rect: GridRect, grid: GridConfig): boolean {
  return (
    Number.isInteger(rect.x) &&
    Number.isInteger(rect.y) &&
    Number.isInteger(rect.w) &&
    Number.isInteger(rect.h) &&
    rect.x >= 0 &&
    rect.y >= 0 &&
    rect.w >= BRIDGE_CONSTANTS.MIN_GRID_SPAN &&
    rect.h >= BRIDGE_CONSTANTS.MIN_GRID_SPAN &&
    rect.x + rect.w <= grid.columns &&
    rect.y + rect.h <= grid.rows
  );
}

/** 按网格面积推断与原生排版器一致的标准语义尺寸档位。 */
function resolvePlacementSizeHint(rect: GridRect): SizeHint {
  const area = rect.w * rect.h;
  const smallMaxArea = BRIDGE_CONSTANTS.SIZE_S_GRID_W * BRIDGE_CONSTANTS.SIZE_S_GRID_H;
  if (area <= smallMaxArea) {
    return "S";
  }
  const mediumMaxArea = BRIDGE_CONSTANTS.SIZE_M_GRID_W * BRIDGE_CONSTANTS.SIZE_M_GRID_H;
  if (area <= mediumMaxArea) {
    return "M";
  }
  if (area <= BRIDGE_CONSTANTS.SIZE_L_MAX_AREA) {
    return "L";
  }
  return "XL";
}

/** 为与目标新落位发生碰撞的未锁定邻居依次求解避开中央呼吸区的局部轻推新坐标。 */
function solveUnlockedNeighborReflow(
  desiredGrid: GridRect,
  others: readonly WidgetInstance[],
  grid: GridConfig,
): Map<string, GridRect> {
  const colliding = others
    .filter((item) => !item.locked && doGridRectsOverlap(desiredGrid, item.grid))
    .sort(
      (a, b) => a.grid.y - b.grid.y || a.grid.x - b.grid.x || b.priorityScore - a.priorityScore,
    );
  const stationary = others.filter(
    (item) => item.locked || !doGridRectsOverlap(desiredGrid, item.grid),
  );
  const occupied: GridRect[] = [desiredGrid, ...stationary.map((item) => item.grid)];
  const relocated = new Map<string, GridRect>();
  for (const neighbor of colliding) {
    const nextRect = findNearestFreeRectAvoidingCenter(
      neighbor.grid.x,
      neighbor.grid.y,
      neighbor.grid.w,
      neighbor.grid.h,
      grid,
      occupied,
    );
    if (nextRect === null) {
      throw new BridgeRpcError("LAYOUT_NO_SPACE", BRIDGE_ERROR_MESSAGES.LAYOUT_NO_SPACE);
    }
    relocated.set(neighbor.id, nextRect);
    occupied.push(nextRect);
  }
  return relocated;
}

/** 在 Mock 快照内执行锚点安全局部轻推落位更新，并在发生邻居位移时同步推送全量快照。 */
export function updateMockWidgetPlacement(
  snapshot: StateSnapshot,
  widgetId: string,
  grid: GridRect,
  locked: boolean,
  emitSnapshot: (nextSnapshot: StateSnapshot) => void,
): { widget: WidgetInstance } {
  if (!isValidGridPlacement(grid, snapshot.grid)) {
    throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_GRID_PLACEMENT);
  }
  const target = snapshot.widgets.find((item) => item.id === widgetId);
  if (target === undefined) {
    throw new BridgeRpcError("WIDGET_NOT_FOUND", BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND);
  }
  const others = snapshot.widgets.filter((item) => item.id !== widgetId);
  if (others.some((item) => item.locked && doGridRectsOverlap(grid, item.grid))) {
    throw new BridgeRpcError("LAYOUT_NO_SPACE", BRIDGE_ERROR_MESSAGES.LAYOUT_NO_SPACE);
  }
  const relocated = solveUnlockedNeighborReflow(grid, others, snapshot.grid);
  const now = Date.now();
  target.grid = structuredClone(grid);
  target.locked = locked;
  target.sizeHint = resolvePlacementSizeHint(grid);
  target.version += 1;
  target.updatedAt = now;
  target.lastInteractedAt = now;
  for (const widget of snapshot.widgets) {
    const nextRect = relocated.get(widget.id);
    if (nextRect !== undefined) {
      widget.grid = nextRect;
      widget.sizeHint = resolvePlacementSizeHint(nextRect);
      widget.version += 1;
      widget.updatedAt = now;
    }
  }
  snapshot.generatedAt = now;
  if (relocated.size > 0) {
    emitSnapshot(snapshot);
  }
  return { widget: structuredClone(target) };
}

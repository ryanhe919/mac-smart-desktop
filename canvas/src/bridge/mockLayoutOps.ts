// 实现 Mock Bridge 的 4-4-4 黄金 Bento 布局美化重排与四阶段可视化审校进度模拟逻辑。
import { areGridRectsEqual, doGridRectsOverlap, findNearestFreeRect } from "@layout/gridGeometry";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_EVENT_TOPICS,
  MOCK_BENTO_TEMPLATE_SLOTS,
  MOCK_CORE_WIDGET_IDS,
  MOCK_FULL_DESKTOP_KEYWORDS,
  MOCK_LAYOUT_BEAUTIFY_KEYWORDS,
  MOCK_LAYOUT_PRUNE_KEYWORDS,
} from "./constants";
import type {
  GridConfig,
  GridRect,
  PlannerStatusPayload,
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

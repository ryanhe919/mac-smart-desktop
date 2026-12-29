// 实现 Mock Bridge 的 4-4-4 黄金 Bento 布局美化重排与四阶段可视化审校进度模拟逻辑。
import { areGridRectsEqual, doGridRectsOverlap, findNearestFreeRect } from "@layout/gridGeometry";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_EVENT_TOPICS,
  MOCK_BENTO_TEMPLATE_SLOTS,
  MOCK_LAYOUT_BEAUTIFY_KEYWORDS,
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

/** 保持全部组件原有 locked 标记不变的前提下将活跃组件对齐整理为 4-4-4 黄金 Bento 布局。 */
function arrangeWidgetsIntoBentoGrid(snapshot: StateSnapshot, now: TimestampMs): void {
  const occupied: GridRect[] = [];
  const ordered = [...snapshot.widgets].sort((a, b) => {
    const aHasCanonical = resolveCanonicalBentoSlot(a) !== null ? 0 : 1;
    const bHasCanonical = resolveCanonicalBentoSlot(b) !== null ? 0 : 1;
    return aHasCanonical - bHasCanonical || b.priorityScore - a.priorityScore;
  });
  for (const widget of ordered) {
    const nextGrid = allocateBentoSlot(widget, snapshot.grid, occupied);
    occupied.push(nextGrid);
    if (!areGridRectsEqual(widget.grid, nextGrid)) {
      widget.grid = nextGrid;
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

/** 执行 Mock 模式整桌 4-4-4 Bento 美化重排并依序推送四阶段可视化审校状态。 */
export function executeMockLayoutBeautify(
  snapshot: StateSnapshot,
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
  arrangeWidgetsIntoBentoGrid(snapshot, now);
  snapshot.generatedAt = now;
  emitLayoutStage(snapshot, emit, requestId, "ready", BRIDGE_CONSTANTS.MOCK_LAYOUT_READY_MSG);
  return {
    widgetId: BRIDGE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID,
    snapshot: structuredClone(snapshot),
  };
}

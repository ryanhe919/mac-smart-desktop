// 实现浏览器 Mock Bridge 针对小组件锁定、落位、状态更新、收纳、恢复与删除的内存变更逻辑。
import { findNearestFreeRect } from "@layout/gridGeometry";
import { BRIDGE_CONSTANTS, BRIDGE_ERROR_MESSAGES } from "./constants";
import { BridgeRpcError } from "./nativeBridge";
import type {
  GridRect,
  PresetExportWidgetsParams,
  PresetExportWidgetsResult,
  SizeHint,
  StateSnapshot,
  TimestampMs,
  WidgetInstance,
} from "./types";

/** 在当前快照活跃组件列表中定位目标组件并在缺失时抛出领域错误。 */
export function requireActiveWidget(snapshot: StateSnapshot, widgetId: string): WidgetInstance {
  const found = snapshot.widgets.find((item) => item.id === widgetId);
  if (found === undefined) {
    throw new BridgeRpcError("WIDGET_NOT_FOUND", BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND);
  }
  return found;
}

/** 根据网格宽高推断对应的标准语义尺寸档位。 */
function resolveSizeHintFromGrid(grid: GridRect, fallback: SizeHint): SizeHint {
  if (grid.w === BRIDGE_CONSTANTS.SIZE_S_GRID_W && grid.h === BRIDGE_CONSTANTS.SIZE_S_GRID_H) {
    return "S";
  }
  if (grid.w === BRIDGE_CONSTANTS.SIZE_M_GRID_W && grid.h === BRIDGE_CONSTANTS.SIZE_M_GRID_H) {
    return "M";
  }
  if (grid.w === BRIDGE_CONSTANTS.SIZE_L_GRID_W && grid.h === BRIDGE_CONSTANTS.SIZE_L_GRID_H) {
    return "L";
  }
  if (grid.w === BRIDGE_CONSTANTS.SIZE_XL_GRID_W && grid.h === BRIDGE_CONSTANTS.SIZE_XL_GRID_H) {
    return "XL";
  }
  return fallback;
}

/** 更新 Mock 快照内目标组件的锁定或坐标属性并递增版本号。 */
export function mutateMockWidget(
  snapshot: StateSnapshot,
  widgetId: string,
  locked: boolean,
  grid?: GridRect,
): { widget: WidgetInstance } {
  const widget = requireActiveWidget(snapshot, widgetId);
  const now = Date.now();
  widget.locked = locked;
  if (grid !== undefined) {
    widget.grid = structuredClone(grid);
    widget.sizeHint = resolveSizeHintFromGrid(grid, widget.sizeHint);
  }
  widget.version += 1;
  widget.updatedAt = now;
  widget.lastInteractedAt = now;
  snapshot.generatedAt = now;
  return { widget: structuredClone(widget) };
}

/** 更新 Mock 快照内目标组件的私有持久化状态并递增版本号。 */
export function updateMockWidgetState(
  snapshot: StateSnapshot,
  widgetId: string,
  statePatch: Record<string, unknown>,
): { widgetId: string; updatedAt: TimestampMs } {
  const widget = requireActiveWidget(snapshot, widgetId);
  const now = Date.now();
  widget.state = { ...widget.state, ...structuredClone(statePatch) };
  widget.version += 1;
  widget.updatedAt = now;
  widget.lastInteractedAt = now;
  snapshot.generatedAt = now;
  return { widgetId: widget.id, updatedAt: now };
}

/** 将目标活跃小组件从 Mock 桌面移入历史收纳列表并递增版本号。 */
export function archiveMockWidget(
  snapshot: StateSnapshot,
  widgetId: string,
): { snapshot: StateSnapshot } {
  const index = snapshot.widgets.findIndex((item) => item.id === widgetId);
  if (index === -1) {
    throw new BridgeRpcError("WIDGET_NOT_FOUND", BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND);
  }
  const removed = snapshot.widgets.splice(index, 1);
  const target = removed[0];
  if (target === undefined) {
    throw new BridgeRpcError("WIDGET_NOT_FOUND", BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND);
  }
  const now = Date.now();
  target.status = "archived";
  target.version += 1;
  target.updatedAt = now;
  target.lastInteractedAt = now;
  snapshot.archivedWidgets.unshift(target);
  snapshot.generatedAt = now;
  return { snapshot: structuredClone(snapshot) };
}

/** 从历史收纳列表恢复小组件至桌面非重叠空位并按参数设置锁定态。 */
export function restoreMockWidget(
  snapshot: StateSnapshot,
  widgetId: string,
  locked: boolean,
): { widgetId: string; snapshot: StateSnapshot } {
  const index = snapshot.archivedWidgets.findIndex((item) => item.id === widgetId);
  const target = index === -1 ? undefined : snapshot.archivedWidgets[index];
  if (target === undefined) {
    throw new BridgeRpcError("WIDGET_NOT_FOUND", BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND);
  }
  const w = Math.min(target.grid.w, snapshot.grid.columns);
  const h = Math.min(target.grid.h, snapshot.grid.rows);
  const desiredX = Math.min(Math.max(0, target.grid.x), Math.max(0, snapshot.grid.columns - w));
  const desiredY = Math.min(Math.max(0, target.grid.y), Math.max(0, snapshot.grid.rows - h));
  const obstacles = snapshot.widgets.map((item) => item.grid);
  const freeRect = findNearestFreeRect(desiredX, desiredY, w, h, snapshot.grid, obstacles);
  if (freeRect === null) {
    throw new BridgeRpcError("LAYOUT_NO_SPACE", BRIDGE_ERROR_MESSAGES.LAYOUT_NO_SPACE);
  }
  snapshot.archivedWidgets.splice(index, 1);
  const now = Date.now();
  target.status = "active";
  target.locked = locked;
  target.grid = freeRect;
  target.sizeHint = resolveSizeHintFromGrid(freeRect, target.sizeHint);
  target.version += 1;
  target.updatedAt = now;
  target.lastInteractedAt = now;
  snapshot.widgets.push(target);
  snapshot.generatedAt = now;
  return { widgetId: target.id, snapshot: structuredClone(snapshot) };
}

/** 从历史收纳或活跃桌面列表中永久移除指定小组件实例。 */
export function deleteMockWidget(
  snapshot: StateSnapshot,
  widgetId: string,
): { snapshot: StateSnapshot } {
  const archivedIdx = snapshot.archivedWidgets.findIndex((item) => item.id === widgetId);
  if (archivedIdx !== -1) {
    snapshot.archivedWidgets.splice(archivedIdx, 1);
    snapshot.generatedAt = Date.now();
    return { snapshot: structuredClone(snapshot) };
  }
  const activeIdx = snapshot.widgets.findIndex((item) => item.id === widgetId);
  if (activeIdx !== -1) {
    snapshot.widgets.splice(activeIdx, 1);
    snapshot.generatedAt = Date.now();
    return { snapshot: structuredClone(snapshot) };
  }
  throw new BridgeRpcError("WIDGET_NOT_FOUND", BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND);
}

/** 校验导出方案请求中可选小组件编号数组的非空、去重、数量与长度边界。 */
function validateMockPresetWidgetIds(widgetIds: readonly string[]): void {
  if (
    !Array.isArray(widgetIds) ||
    widgetIds.length === 0 ||
    widgetIds.length > BRIDGE_CONSTANTS.PRESET_MAX_EXPORT_WIDGET_IDS
  ) {
    throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_PRESET_WIDGET_IDS);
  }
  const seen = new Set<string>();
  for (const id of widgetIds) {
    if (
      typeof id !== "string" ||
      id.length === 0 ||
      id.length > BRIDGE_CONSTANTS.MAX_ID_LENGTH ||
      seen.has(id)
    ) {
      throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_PRESET_WIDGET_IDS);
    }
    seen.add(id);
  }
}

/** 校验 Mock 模式下请求导出的活跃小组件标识并返回已打开导出面板结果。 */
export function exportMockWidgetsPreset(
  snapshot: StateSnapshot,
  params: PresetExportWidgetsParams,
): PresetExportWidgetsResult {
  if (params.widgetIds !== undefined) {
    validateMockPresetWidgetIds(params.widgetIds);
    for (const widgetId of params.widgetIds) {
      requireActiveWidget(snapshot, widgetId);
    }
  }
  return { opened: true };
}

export { type MockPlannerEmitter, submitMockPrompt } from "./mockPromptOps";

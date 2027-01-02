// 提供桌面权威状态快照、主题、规划器、插件列表与单卡落位结果的等价比较与去重工具。
import type {
  PlannerStatusPayload,
  PluginSignalsMap,
  RustPluginSummary,
  RustToolchainStatus,
  SignalsMap,
  StateSnapshot,
  ThemeState,
  WidgetInstance,
} from "@bridge/types";

/** 判断未知值是否为数组类型。 */
function isUnknownArray(value: unknown): value is readonly unknown[] {
  return Array.isArray(value);
}

/** 判断未知值是否为非数组普通对象。 */
function isPlainRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** 判断两个数组的长度与逐项元素是否完全等价。 */
function areJsonArraysEqual(a: readonly unknown[], b: readonly unknown[]): boolean {
  if (a.length !== b.length) {
    return false;
  }
  for (let index = 0; index < a.length; index += 1) {
    if (!areJsonValuesEqual(a[index], b[index])) {
      return false;
    }
  }
  return true;
}

/** 判断两个对象的全部自有属性键值是否完全等价。 */
function areJsonRecordsEqual(a: Record<string, unknown>, b: Record<string, unknown>): boolean {
  const keysA = Object.keys(a);
  if (keysA.length !== Object.keys(b).length) {
    return false;
  }
  for (const key of keysA) {
    if (!Object.hasOwn(b, key) || !areJsonValuesEqual(a[key], b[key])) {
      return false;
    }
  }
  return true;
}

/** 判断两个 JSON 兼容值在完整结构上是否完全等价。 */
export function areJsonValuesEqual(a: unknown, b: unknown): boolean {
  if (a === b) {
    return true;
  }
  if (Number.isNaN(a) && Number.isNaN(b)) {
    return true;
  }
  if (isUnknownArray(a) && isUnknownArray(b)) {
    return areJsonArraysEqual(a, b);
  }
  if (isPlainRecord(a) && isPlainRecord(b)) {
    return areJsonRecordsEqual(a, b);
  }
  return false;
}

/** 判断两份系统视觉主题与无障碍状态是否完全等价。 */
export function areThemesEquivalent(a: ThemeState, b: ThemeState): boolean {
  return areJsonValuesEqual(a, b);
}

/** 判断两份规划器状态载荷是否完全等价。 */
export function arePlannerStatusesEquivalent(
  a: PlannerStatusPayload,
  b: PlannerStatusPayload,
): boolean {
  return areJsonValuesEqual(a, b);
}

/** 判断两份 Rust 编译工具链探测状态是否完全等价。 */
export function areRustToolchainsEquivalent(
  a: RustToolchainStatus,
  b: RustToolchainStatus,
): boolean {
  return areJsonValuesEqual(a, b);
}

/** 判断两个小组件实例的全部属性与渲染内容是否完全等价。 */
export function areWidgetsEquivalent(a: WidgetInstance, b: WidgetInstance): boolean {
  if (a === b) {
    return true;
  }
  if (
    a.id !== b.id ||
    a.version !== b.version ||
    a.updatedAt !== b.updatedAt ||
    a.status !== b.status ||
    a.locked !== b.locked ||
    a.renderMode !== b.renderMode
  ) {
    return false;
  }
  return areJsonValuesEqual(a, b);
}

/** 判断两个 Rust 插件摘要的全部元数据、权限、配置与运行状态是否完全等价。 */
export function arePluginsEquivalent(a: RustPluginSummary, b: RustPluginSummary): boolean {
  if (a === b) {
    return true;
  }
  if (
    a.id !== b.id ||
    a.status !== b.status ||
    a.enabled !== b.enabled ||
    a.approvalState !== b.approvalState ||
    a.updatedAt !== b.updatedAt ||
    a.executionEngine !== b.executionEngine
  ) {
    return false;
  }
  return areJsonValuesEqual(a, b);
}

/** 判断两个 Rust 插件摘要列表是否完全等价。 */
export function arePluginListsEquivalent(
  a: readonly RustPluginSummary[],
  b: readonly RustPluginSummary[],
): boolean {
  if (a === b) {
    return true;
  }
  if (a.length !== b.length) {
    return false;
  }
  return a.every((item, index) => {
    const other = b[index];
    return other !== undefined && arePluginsEquivalent(item, other);
  });
}

/** 判断两份内置信号映射表的全部主题与条目数据是否完全等价。 */
export function areSignalsEquivalent(a: SignalsMap, b: SignalsMap): boolean {
  if (a === b) {
    return true;
  }
  if (
    a["system.time"].now !== b["system.time"].now ||
    a["projects.recent"].updatedAt !== b["projects.recent"].updatedAt ||
    a["ports.listening"].updatedAt !== b["ports.listening"].updatedAt ||
    a["context.brief"].generatedAt !== b["context.brief"].generatedAt ||
    a["inbox.recent"].updatedAt !== b["inbox.recent"].updatedAt ||
    a["chrome.recent"].updatedAt !== b["chrome.recent"].updatedAt
  ) {
    return false;
  }
  return areJsonValuesEqual(a, b);
}

/** 判断两份 Rust 插件信号映射表的全部主题与帧数据是否完全等价。 */
export function arePluginSignalsEquivalent(a: PluginSignalsMap, b: PluginSignalsMap): boolean {
  return areJsonValuesEqual(a, b);
}

/** 判断两份桌面权威状态快照是否在全部领域状态上完全等价。 */
export function areSnapshotsEquivalent(prev: StateSnapshot | null, next: StateSnapshot): boolean {
  if (prev === null) {
    return false;
  }
  if (prev === next) {
    return true;
  }
  if (
    prev.generatedAt !== next.generatedAt ||
    prev.windowMode !== next.windowMode ||
    prev.widgets.length !== next.widgets.length ||
    prev.archivedWidgets.length !== next.archivedWidgets.length ||
    prev.plugins.length !== next.plugins.length
  ) {
    return false;
  }
  return areJsonValuesEqual(prev, next);
}

/** 在新快照与上一份快照完全等价时保留原快照引用。 */
export function deduplicateSnapshot(
  prev: StateSnapshot | null,
  next: StateSnapshot,
): StateSnapshot {
  return prev !== null && areSnapshotsEquivalent(prev, next) ? prev : next;
}

/** 判断活跃组件列表中目标小组件是否已与最新返回值完全等价。 */
export function shouldSkipWidgetReplacement(
  widgets: readonly WidgetInstance[],
  incoming: WidgetInstance,
): boolean {
  const existing = widgets.find((item) => item.id === incoming.id);
  return existing !== undefined && areWidgetsEquivalent(existing, incoming);
}

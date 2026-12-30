// 追踪被归档或删除的小组件并在非减弱动效模式下短时保留无交互退出幽灵列表。
import type { GridRect, WidgetInstance } from "@bridge/types";
import {
  type Dispatch,
  type SetStateAction,
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
} from "react";
import { LAYOUT_CONSTANTS } from "./constants";
import { isReducedMotionActive } from "./widgetMotion";

/** 表示归档或删除退场期间展示的无交互组件幽灵轮廓信息。 */
export interface ExitingWidgetGhost {
  readonly id: string;
  readonly title: string;
  readonly grid: GridRect;
  readonly tintColor: string | null;
}

/** 清理并清空所有尚未到期的退出幽灵销毁定时器。 */
function clearAllExitTimers(timers: Map<string, number>): void {
  for (const timerId of timers.values()) {
    window.clearTimeout(timerId);
  }
  timers.clear();
}

/** 取消当前已重新恢复至桌面的组件对应的退场定时器。 */
function cancelRestoredGhostTimers(
  timers: Map<string, number>,
  activeIds: ReadonlySet<string>,
): void {
  for (const [ghostId, timerId] of timers.entries()) {
    if (activeIds.has(ghostId)) {
      window.clearTimeout(timerId);
      timers.delete(ghostId);
    }
  }
}

/** 为新增的退出幽灵注册定时自动移除回调。 */
function scheduleGhostRemovals(
  added: readonly ExitingWidgetGhost[],
  timers: Map<string, number>,
  setExitingWidgets: Dispatch<SetStateAction<readonly ExitingWidgetGhost[]>>,
): void {
  for (const ghost of added) {
    const existingTimer = timers.get(ghost.id);
    if (existingTimer !== undefined) {
      window.clearTimeout(existingTimer);
    }
    const timerId = window.setTimeout(() => {
      timers.delete(ghost.id);
      setExitingWidgets((prev) => prev.filter((item) => item.id !== ghost.id));
    }, LAYOUT_CONSTANTS.MOTION_WIDGET_EXIT_MS);
    timers.set(ghost.id, timerId);
  }
}

/** 将最新退场幽灵合并至当前幽灵列表并剔除已重新恢复的组件项。 */
function mergeExitingGhostList(
  prev: readonly ExitingWidgetGhost[],
  activeIds: ReadonlySet<string>,
  added: readonly ExitingWidgetGhost[],
): readonly ExitingWidgetGhost[] {
  const addedIds = new Set(added.map((item) => item.id));
  const retained = prev.filter((item) => !activeIds.has(item.id) && !addedIds.has(item.id));
  if (retained.length === prev.length && added.length === 0) {
    return prev;
  }
  return [...retained, ...added];
}

/** 判断活跃小组件集合的成员标识是否发生新增或移除变更。 */
function hasWidgetMembershipChanged(
  prevWidgets: readonly WidgetInstance[],
  widgets: readonly WidgetInstance[],
  activeIds: ReadonlySet<string>,
): boolean {
  const prevIds = new Set(prevWidgets.map((item) => item.id));
  return prevIds.size !== activeIds.size || widgets.some((item) => !prevIds.has(item.id));
}

/** 根据被移除的小组件列表生成无交互退出幽灵数据项。 */
function buildRemovedGhosts(
  prevWidgets: readonly WidgetInstance[],
  activeIds: ReadonlySet<string>,
  resolveTintColor: ((widget: WidgetInstance) => string | null) | undefined,
): ExitingWidgetGhost[] {
  return prevWidgets
    .filter((item) => !activeIds.has(item.id))
    .map((widget) => ({
      id: widget.id,
      title: widget.title,
      grid: widget.grid,
      tintColor: resolveTintColor?.(widget) ?? null,
    }));
}

/** 监测活跃小组件移除与快速恢复事件并管理两百毫秒无交互退出幽灵生命周期的 Hook。 */
export function useExitingWidgets(
  widgets: readonly WidgetInstance[],
  reducedMotion: boolean,
  resolveTintColor?: (widget: WidgetInstance) => string | null,
  onMembershipChange?: () => void,
): readonly ExitingWidgetGhost[] {
  const [exitingWidgets, setExitingWidgets] = useState<readonly ExitingWidgetGhost[]>([]);
  const prevWidgetsRef = useRef<readonly WidgetInstance[]>(widgets);
  const timersRef = useRef<Map<string, number>>(new Map());
  const resolveTintRef = useRef(resolveTintColor);
  resolveTintRef.current = resolveTintColor;
  const onMembershipChangeRef = useRef(onMembershipChange);
  onMembershipChangeRef.current = onMembershipChange;

  useEffect(() => {
    const timers = timersRef.current;
    return () => clearAllExitTimers(timers);
  }, []);

  useLayoutEffect(() => {
    const timers = timersRef.current;
    const prevWidgets = prevWidgetsRef.current;
    const activeIds = new Set(widgets.map((item) => item.id));
    if (hasWidgetMembershipChanged(prevWidgets, widgets, activeIds)) {
      onMembershipChangeRef.current?.();
    }
    prevWidgetsRef.current = widgets;
    if (isReducedMotionActive(reducedMotion)) {
      clearAllExitTimers(timers);
      setExitingWidgets((prev) => (prev.length === 0 ? prev : []));
      return;
    }
    cancelRestoredGhostTimers(timers, activeIds);
    const added = buildRemovedGhosts(prevWidgets, activeIds, resolveTintRef.current);
    scheduleGhostRemovals(added, timers, setExitingWidgets);
    setExitingWidgets((prev) => mergeExitingGhostList(prev, activeIds, added));
  }, [widgets, reducedMotion]);

  return exitingWidgets;
}

// 提供浮层对称退场期间的短暂驻留挂载、末帧快照保留与零延迟原生热区同步 Hook。
import { type RefObject, useEffect, useLayoutEffect, useRef, useState } from "react";
import { isReducedMotionActive } from "./widgetMotion";

/** 表示布尔显隐控制型浮层的当前挂载与退场状态。 */
export interface AnimatedPresenceState {
  isMounted: boolean;
  isExiting: boolean;
}

/** 表示携带末帧数据快照浮层的当前渲染快照与退场状态。 */
export interface AnimatedSnapshotState<T> {
  snapshot: T | null;
  isExiting: boolean;
}

/** 清理定时器引用中尚未触发的退场卸载定时器。 */
function clearExitTimer(timerRef: RefObject<number | null>): void {
  if (timerRef.current !== null) {
    window.clearTimeout(timerRef.current);
    timerRef.current = null;
  }
}

/** 判断当前主题与时长参数是否要求关闭浮层延迟退场驻留。 */
function shouldSkipExitRetention(exitDurationMs: number, reducedMotion: boolean): boolean {
  return exitDurationMs <= 0 || isReducedMotionActive(reducedMotion);
}

/** 在浮层显隐切换瞬间触发可选零延迟热区刷新回调。 */
function notifyVisibilityFlip(
  prevOpenRef: RefObject<boolean>,
  isOpen: boolean,
  onSyncRef: RefObject<(() => void) | undefined>,
): void {
  if (prevOpenRef.current === isOpen) {
    return;
  }
  prevOpenRef.current = isOpen;
  onSyncRef.current?.();
}

/** 管理布尔开关型浮层在关闭后的短暂退场驻留、重开打断与减弱动效即时卸载的 Hook。 */
export function useAnimatedPresence(
  isOpen: boolean,
  exitDurationMs: number,
  reducedMotion: boolean,
  onSyncHitRegions?: () => void,
): AnimatedPresenceState {
  const [isRetained, setIsRetained] = useState<boolean>(isOpen);
  const isRetainedRef = useRef<boolean>(isRetained);
  isRetainedRef.current = isRetained;
  const prevOpenRef = useRef<boolean>(isOpen);
  const timerRef = useRef<number | null>(null);
  const onSyncRef = useRef(onSyncHitRegions);
  onSyncRef.current = onSyncHitRegions;

  useEffect(() => () => clearExitTimer(timerRef), []);

  useLayoutEffect(() => {
    notifyVisibilityFlip(prevOpenRef, isOpen, onSyncRef);
    clearExitTimer(timerRef);
    if (isOpen) {
      setIsRetained(true);
      return;
    }
    if (shouldSkipExitRetention(exitDurationMs, reducedMotion)) {
      setIsRetained(false);
      return;
    }
    if (isRetainedRef.current) {
      timerRef.current = window.setTimeout(() => {
        timerRef.current = null;
        setIsRetained(false);
      }, exitDurationMs);
    }
  }, [isOpen, exitDurationMs, reducedMotion]);

  if (isOpen) {
    return { isMounted: true, isExiting: false };
  }
  if (shouldSkipExitRetention(exitDurationMs, reducedMotion)) {
    return { isMounted: false, isExiting: false };
  }
  return { isMounted: isRetained, isExiting: isRetained };
}

/** 管理携带数据浮层在置空后保留末帧快照完成退场动画并支持中途重开的 Hook。 */
export function useAnimatedSnapshot<T>(
  value: T | null,
  exitDurationMs: number,
  reducedMotion: boolean,
  onSyncHitRegions?: () => void,
): AnimatedSnapshotState<T> {
  const isOpen = value !== null;
  const [exitingSnapshot, setExitingSnapshot] = useState<T | null>(null);
  const latestValueRef = useRef<T | null>(value);
  if (isOpen) {
    latestValueRef.current = value;
  }
  const prevOpenRef = useRef<boolean>(isOpen);
  const timerRef = useRef<number | null>(null);
  const onSyncRef = useRef(onSyncHitRegions);
  onSyncRef.current = onSyncHitRegions;

  useEffect(() => () => clearExitTimer(timerRef), []);

  useLayoutEffect(() => {
    notifyVisibilityFlip(prevOpenRef, isOpen, onSyncRef);
    clearExitTimer(timerRef);
    if (isOpen) {
      setExitingSnapshot((prev) => (prev === null ? prev : null));
      return;
    }
    if (shouldSkipExitRetention(exitDurationMs, reducedMotion)) {
      latestValueRef.current = null;
      setExitingSnapshot((prev) => (prev === null ? prev : null));
      return;
    }
    if (latestValueRef.current !== null) {
      setExitingSnapshot(latestValueRef.current);
      timerRef.current = window.setTimeout(() => {
        timerRef.current = null;
        latestValueRef.current = null;
        setExitingSnapshot(null);
      }, exitDurationMs);
    }
  }, [isOpen, exitDurationMs, reducedMotion]);

  if (isOpen) {
    return { snapshot: value, isExiting: false };
  }
  if (shouldSkipExitRetention(exitDurationMs, reducedMotion)) {
    return { snapshot: null, isExiting: false };
  }
  const retained = exitingSnapshot ?? latestValueRef.current;
  return { snapshot: retained, isExiting: retained !== null };
}

// 提供带近底守卫与程序滚动保护的高频流式自动滚底 Hook，避免平滑滚底误判并尊重用户手动上滑阅读。
import { type RefObject, type UIEvent, useCallback, useEffect, useRef } from "react";
import { ASSISTANT_THREAD_CONSTANTS } from "./constants";

/** 高频流式自动滚底 Hook 的配置参数契约。 */
export interface StreamingAutoScrollOptions {
  streamTrigger: string;
  forceTrigger?: string;
  enabled: boolean;
  forceBehavior?: ScrollBehavior;
}

/** 高频流式自动滚底 Hook 返回的容器引用与滚动监听句柄。 */
export interface StreamingAutoScrollHandle {
  containerRef: RefObject<HTMLDivElement | null>;
  onScroll: (event: UIEvent<HTMLDivElement>) => void;
}

/** 流式滚底内部跟踪的可变状态引用结构。 */
interface AutoScrollTrackState {
  isNearBottom: boolean;
  lastForceTrigger: string | undefined;
  programmaticGuard: boolean;
  guardTimerId: number | null;
  lastScrollTop: number;
}

/** 判断滚动容器当前视口是否停留在距底部近底守卫容差范围内。 */
function isScrolledNearBottom(node: HTMLElement): boolean {
  const distanceFromBottom = node.scrollHeight - node.scrollTop - node.clientHeight;
  return distanceFromBottom <= ASSISTANT_THREAD_CONSTANTS.AUTO_SCROLL_NEAR_BOTTOM_PX;
}

/** 按指定滚动行为将容器滚动至最底部并兼容测试环境缺失 scrollTo 实现。 */
function scrollContainerToBottom(node: HTMLElement, behavior: ScrollBehavior): void {
  if (typeof node.scrollTo === "function") {
    node.scrollTo({ top: node.scrollHeight, behavior });
  } else {
    node.scrollTop = node.scrollHeight;
  }
}

/** 清理挂起的程序平滑滚底保护定时器并解除屏蔽标记。 */
function clearGuardTimer(track: AutoScrollTrackState): void {
  track.programmaticGuard = false;
  if (track.guardTimerId !== null) {
    window.clearTimeout(track.guardTimerId);
    track.guardTimerId = null;
  }
}

/** 执行程序触发的滚底操作并开启短时平滑滚底保护窗口避免误判离底。 */
function performGuardedScroll(
  node: HTMLElement,
  behavior: ScrollBehavior,
  track: AutoScrollTrackState,
): void {
  clearGuardTimer(track);
  track.programmaticGuard = true;
  scrollContainerToBottom(node, behavior);
  track.lastScrollTop = node.scrollTop;
  track.guardTimerId = window.setTimeout(() => {
    track.guardTimerId = null;
    track.programmaticGuard = false;
  }, ASSISTANT_THREAD_CONSTANTS.AUTO_SCROLL_PROGRAMMATIC_GUARD_MS);
}

/** 响应滚动事件并区分用户主动上滑与程序平滑滚底中间态。 */
function updateNearBottomOnScroll(node: HTMLElement, track: AutoScrollTrackState): void {
  const currentTop = node.scrollTop;
  const nearBottom = isScrolledNearBottom(node);
  if (track.programmaticGuard) {
    if (currentTop < track.lastScrollTop) {
      clearGuardTimer(track);
      track.isNearBottom = nearBottom;
    } else if (nearBottom) {
      clearGuardTimer(track);
      track.isNearBottom = true;
    }
    track.lastScrollTop = currentTop;
    return;
  }
  track.lastScrollTop = currentTop;
  track.isNearBottom = nearBottom;
}

/** 管理滚动容器近底守卫状态并在流式增量或强制触发时机安全滚底的 Hook。 */
export function useStreamingAutoScroll(
  options: StreamingAutoScrollOptions,
): StreamingAutoScrollHandle {
  const { streamTrigger, forceTrigger, enabled, forceBehavior = "auto" } = options;
  const containerRef = useRef<HTMLDivElement | null>(null);
  const trackRef = useRef<AutoScrollTrackState>({
    isNearBottom: true,
    lastForceTrigger: undefined,
    programmaticGuard: false,
    guardTimerId: null,
    lastScrollTop: 0,
  });

  useEffect(() => () => clearGuardTimer(trackRef.current), []);

  const onScroll = useCallback((event: UIEvent<HTMLDivElement>): void => {
    updateNearBottomOnScroll(event.currentTarget, trackRef.current);
  }, []);

  useEffect(() => {
    const node = containerRef.current;
    if (!enabled || node === null) {
      return;
    }
    const track = trackRef.current;
    if (forceTrigger !== undefined && forceTrigger !== track.lastForceTrigger) {
      track.lastForceTrigger = forceTrigger;
      track.isNearBottom = true;
      performGuardedScroll(node, forceBehavior, track);
      return;
    }
    if (streamTrigger.length > 0 && track.isNearBottom) {
      performGuardedScroll(node, "auto", track);
    }
  }, [enabled, forceTrigger, forceBehavior, streamTrigger]);

  return { containerRef, onScroll };
}

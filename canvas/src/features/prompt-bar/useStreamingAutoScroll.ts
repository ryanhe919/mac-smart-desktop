// 提供带近底守卫的高频流式自动滚底 Hook，避免 WKWebView 抖动并尊重用户手动上滑阅读。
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

/** 管理滚动容器近底守卫状态并在流式增量或强制触发时机安全滚底的 Hook。 */
export function useStreamingAutoScroll(
  options: StreamingAutoScrollOptions,
): StreamingAutoScrollHandle {
  const { streamTrigger, forceTrigger, enabled, forceBehavior = "auto" } = options;
  const containerRef = useRef<HTMLDivElement | null>(null);
  const isNearBottomRef = useRef<boolean>(true);
  const lastForceTriggerRef = useRef<string | undefined>(undefined);

  const onScroll = useCallback((event: UIEvent<HTMLDivElement>): void => {
    isNearBottomRef.current = isScrolledNearBottom(event.currentTarget);
  }, []);

  useEffect(() => {
    const node = containerRef.current;
    if (!enabled || node === null) {
      return;
    }
    if (forceTrigger !== undefined && forceTrigger !== lastForceTriggerRef.current) {
      lastForceTriggerRef.current = forceTrigger;
      isNearBottomRef.current = true;
      scrollContainerToBottom(node, forceBehavior);
      return;
    }
    if (streamTrigger.length > 0 && isNearBottomRef.current) {
      scrollContainerToBottom(node, "auto");
    }
  }, [enabled, forceTrigger, forceBehavior, streamTrigger]);

  return { containerRef, onScroll };
}

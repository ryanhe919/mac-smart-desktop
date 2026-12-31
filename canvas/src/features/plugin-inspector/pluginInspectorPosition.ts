// 计算插件参数 Inspector 与安全审查 Popover 相对目标小组件的侧边 12px 防遮挡定位坐标。
import { type RefObject, useLayoutEffect, useRef, useState } from "react";
import { PLUGIN_INSPECTOR_CONSTANTS as C } from "./constants";

/** 侧边防遮挡 Popover 计算后的视口坐标与缩放原点结构。 */
export interface SidePopoverPosition {
  readonly left: number;
  readonly top: number;
  readonly transformOrigin: string;
}

/** 按右→左→下→上优先级计算不遮挡目标卡片本体的视口定位坐标。 */
export function computeSidePopoverPosition(
  targetRect: DOMRect | null,
  widthPx: number,
  popoverHeight: number,
  maxHeightPx: number,
): SidePopoverPosition {
  const vw = typeof window === "undefined" ? 1440 : window.innerWidth;
  const vh = typeof window === "undefined" ? 900 : window.innerHeight;
  const h = Math.min(popoverHeight, maxHeightPx);
  const gap = C.ANCHOR_GAP_PX;
  const margin = C.VIEWPORT_MARGIN_PX;

  if (targetRect === null || (targetRect.width === 0 && targetRect.height === 0)) {
    return {
      left: Math.max(margin, Math.round((vw - widthPx) / 2)),
      top: Math.max(margin, Math.round((vh - h) / 2)),
      transformOrigin: "center center",
    };
  }
  const rightSpace = vw - targetRect.right - margin;
  const leftSpace = targetRect.left - margin;
  const clampedTop = Math.min(Math.max(margin, targetRect.top), Math.max(margin, vh - h - margin));

  if (rightSpace >= widthPx + gap) {
    return {
      left: Math.round(targetRect.right + gap),
      top: Math.round(clampedTop),
      transformOrigin: "left top",
    };
  }
  if (leftSpace >= widthPx + gap) {
    return {
      left: Math.round(targetRect.left - gap - widthPx),
      top: Math.round(clampedTop),
      transformOrigin: "right top",
    };
  }
  const centeredLeft = Math.min(
    Math.max(margin, Math.round(targetRect.left + (targetRect.width - widthPx) / 2)),
    Math.max(margin, vw - widthPx - margin),
  );
  if (vh - targetRect.bottom - margin >= h + gap) {
    return {
      left: centeredLeft,
      top: Math.round(targetRect.bottom + gap),
      transformOrigin: "center top",
    };
  }
  return {
    left: centeredLeft,
    top: Math.max(margin, Math.round(targetRect.top - gap - h)),
    transformOrigin: "center bottom",
  };
}

/** 根据目标 widgetId 测量卡片位置并在窗口缩放时同步刷新侧边浮层坐标与热区的 Hook。 */
export function useSidePopoverPosition(
  widgetId: string,
  popoverRef: RefObject<HTMLElement | null>,
  widthPx: number,
  maxHeightPx: number,
  onSyncHitRegions?: () => void,
): SidePopoverPosition {
  const [position, setPosition] = useState<SidePopoverPosition>(() => {
    const el =
      typeof document === "undefined"
        ? null
        : document.querySelector<HTMLElement>(`[data-widget-id="${widgetId}"]`);
    return computeSidePopoverPosition(
      el?.getBoundingClientRect() ?? null,
      widthPx,
      maxHeightPx,
      maxHeightPx,
    );
  });
  const onSyncRef = useRef(onSyncHitRegions);
  onSyncRef.current = onSyncHitRegions;

  useLayoutEffect(() => {
    const measure = (): void => {
      const el = document.querySelector<HTMLElement>(`[data-widget-id="${widgetId}"]`);
      const measuredH = popoverRef.current?.offsetHeight ?? maxHeightPx;
      const next = computeSidePopoverPosition(
        el?.getBoundingClientRect() ?? null,
        widthPx,
        measuredH,
        maxHeightPx,
      );
      setPosition((prev) =>
        prev.left === next.left &&
        prev.top === next.top &&
        prev.transformOrigin === next.transformOrigin
          ? prev
          : next,
      );
    };
    measure();
    window.addEventListener("resize", measure);
    return () => window.removeEventListener("resize", measure);
  }, [widgetId, popoverRef, widthPx, maxHeightPx]);

  useLayoutEffect(() => {
    if (Number.isFinite(position.left) && Number.isFinite(position.top)) {
      onSyncRef.current?.();
    }
  }, [position.left, position.top]);

  return position;
}

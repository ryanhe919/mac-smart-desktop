// 计算样式工坊 Popover 相对目标小组件的侧边 12px 防遮挡定位坐标与动画原点。
import { useLayoutEffect, useRef, useState } from "react";
import { STYLE_STUDIO_CONSTANTS as C } from "./constants";

/** 样式工坊经防遮挡算法计算后的视口定位与缩放原点结构。 */
export interface StyleStudioPosition {
  readonly left: number;
  readonly top: number;
  readonly transformOrigin: string;
}

/** 根据目标小组件包围盒与视口尺寸计算零遮挡侧边（优先右→左→下→上）定位坐标。 */
export function computeNonOccludingPosition(
  targetRect: DOMRect | null,
  popoverHeight: number,
): StyleStudioPosition {
  const vw = typeof window === "undefined" ? 1440 : window.innerWidth;
  const vh = typeof window === "undefined" ? 900 : window.innerHeight;
  const w = C.POPOVER_WIDTH_PX;
  const h = Math.min(popoverHeight, C.POPOVER_MAX_HEIGHT_PX);
  const gap = C.ANCHOR_GAP_PX;
  const margin = C.VIEWPORT_MARGIN_PX;

  if (targetRect === null || (targetRect.width === 0 && targetRect.height === 0)) {
    return {
      left: Math.max(margin, Math.round((vw - w) / 2)),
      top: Math.max(margin, Math.round((vh - h) / 2)),
      transformOrigin: "center center",
    };
  }

  const rightSpace = vw - targetRect.right - margin;
  const leftSpace = targetRect.left - margin;
  const clampedTop = Math.min(Math.max(margin, targetRect.top), Math.max(margin, vh - h - margin));

  if (rightSpace >= w + gap) {
    return {
      left: Math.round(targetRect.right + gap),
      top: Math.round(clampedTop),
      transformOrigin: "left top",
    };
  }
  if (leftSpace >= w + gap) {
    return {
      left: Math.round(targetRect.left - gap - w),
      top: Math.round(clampedTop),
      transformOrigin: "right top",
    };
  }
  const centeredLeft = Math.min(
    Math.max(margin, Math.round(targetRect.left + (targetRect.width - w) / 2)),
    Math.max(margin, vw - w - margin),
  );
  if (vh - targetRect.bottom - margin >= h + gap) {
    return {
      left: centeredLeft,
      top: Math.round(targetRect.bottom + gap),
      transformOrigin: "center top",
    };
  }
  if (targetRect.top - margin >= h + gap) {
    return {
      left: centeredLeft,
      top: Math.round(targetRect.top - gap - h),
      transformOrigin: "center bottom",
    };
  }
  const fallbackLeft =
    rightSpace >= leftSpace
      ? Math.min(vw - w - margin, Math.round(targetRect.right + gap))
      : Math.max(margin, Math.round(targetRect.left - gap - w));
  return {
    left: Math.max(margin, fallbackLeft),
    top: Math.round(clampedTop),
    transformOrigin: rightSpace >= leftSpace ? "left top" : "right top",
  };
}

/** 根据目标 widgetId 与面板实际高度变化持续测量并同步刷新样式工坊防遮挡坐标的 Hook。 */
export function useStyleStudioPosition(
  widgetId: string,
  popoverRef: { readonly current: HTMLDivElement | null },
  isExiting: boolean,
  onSyncHitRegions?: () => void,
): StyleStudioPosition {
  const [position, setPosition] = useState<StyleStudioPosition>(() => {
    const el =
      typeof document === "undefined"
        ? null
        : document.querySelector<HTMLElement>(`[data-widget-id="${widgetId}"]`);
    return computeNonOccludingPosition(
      el?.getBoundingClientRect() ?? null,
      C.POPOVER_MAX_HEIGHT_PX,
    );
  });
  const onSyncRef = useRef(onSyncHitRegions);
  onSyncRef.current = onSyncHitRegions;

  useLayoutEffect(() => {
    const measure = (): void => {
      const el = document.querySelector<HTMLElement>(`[data-widget-id="${widgetId}"]`);
      const measuredH = popoverRef.current?.offsetHeight ?? C.POPOVER_MAX_HEIGHT_PX;
      const next = computeNonOccludingPosition(el?.getBoundingClientRect() ?? null, measuredH);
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
    let observer: ResizeObserver | null = null;
    if (typeof ResizeObserver === "function") {
      observer = new ResizeObserver(measure);
      if (popoverRef.current !== null) {
        observer.observe(popoverRef.current);
      }
      const targetEl = document.querySelector<HTMLElement>(`[data-widget-id="${widgetId}"]`);
      if (targetEl !== null) {
        observer.observe(targetEl);
      }
    }
    return () => {
      window.removeEventListener("resize", measure);
      observer?.disconnect();
    };
  }, [widgetId, popoverRef]);

  useLayoutEffect(() => {
    if (!isExiting && Number.isFinite(position.left) && Number.isFinite(position.top)) {
      onSyncRef.current?.();
    }
  }, [position.left, position.top, isExiting]);

  return position;
}

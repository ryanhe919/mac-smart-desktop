// 统一计算侧边防遮挡 Popover 相对目标小组件的四向定位坐标与缩放原点并实时同步热区。
import { type RefObject, useLayoutEffect, useRef, useState } from "react";
import { LAYOUT_CONSTANTS } from "./constants";

/** 侧边防遮挡 Popover 经计算后的视口定位与动画缩放原点结构。 */
export interface SidePopoverPosition {
  readonly left: number;
  readonly top: number;
  readonly transformOrigin: string;
}

/** 侧边防遮挡 Popover 布局尺寸与安全留白配置契约。 */
export interface SidePopoverGeometry {
  readonly widthPx: number;
  readonly maxHeightPx: number;
  readonly gapPx: number;
  readonly marginPx: number;
}

/** 在目标矩形缺失或退化为零尺寸时返回视口安全居中定位坐标。 */
function computeCenteredFallbackPosition(
  vw: number,
  vh: number,
  widthPx: number,
  heightPx: number,
  margin: number,
): SidePopoverPosition {
  return {
    left: Math.max(margin, Math.round((vw - widthPx) / LAYOUT_CONSTANTS.HALF_DIVISOR)),
    top: Math.max(margin, Math.round((vh - heightPx) / LAYOUT_CONSTANTS.HALF_DIVISOR)),
    transformOrigin: LAYOUT_CONSTANTS.POPOVER_ORIGIN_CENTER,
  };
}

/** 四向空间均不足时选择较宽一侧并钳制至视口安全边界的左右降级定位计算。 */
function computeHorizontalFallbackPosition(
  targetRect: DOMRect,
  vw: number,
  clampedTop: number,
  rightSpace: number,
  leftSpace: number,
  geometry: SidePopoverGeometry,
): SidePopoverPosition {
  const { widthPx, gapPx, marginPx } = geometry;
  const preferRight = rightSpace >= leftSpace;
  const fallbackLeft = preferRight
    ? Math.min(vw - widthPx - marginPx, Math.round(targetRect.right + gapPx))
    : Math.max(marginPx, Math.round(targetRect.left - gapPx - widthPx));
  return {
    left: Math.max(marginPx, fallbackLeft),
    top: Math.round(clampedTop),
    transformOrigin: preferRight
      ? LAYOUT_CONSTANTS.POPOVER_ORIGIN_LEFT_TOP
      : LAYOUT_CONSTANTS.POPOVER_ORIGIN_RIGHT_TOP,
  };
}

/** 在水平侧边空间不足时尝试在目标小组件下方或上方居中放置浮层。 */
function computeVerticalPlacement(
  targetRect: DOMRect,
  vw: number,
  vh: number,
  h: number,
  geometry: SidePopoverGeometry,
): SidePopoverPosition | null {
  const { widthPx, gapPx, marginPx } = geometry;
  const centeredLeft = Math.min(
    Math.max(
      marginPx,
      Math.round(targetRect.left + (targetRect.width - widthPx) / LAYOUT_CONSTANTS.HALF_DIVISOR),
    ),
    Math.max(marginPx, vw - widthPx - marginPx),
  );
  if (vh - targetRect.bottom - marginPx >= h + gapPx) {
    return {
      left: centeredLeft,
      top: Math.round(targetRect.bottom + gapPx),
      transformOrigin: LAYOUT_CONSTANTS.POPOVER_ORIGIN_CENTER_TOP,
    };
  }
  if (targetRect.top - marginPx >= h + gapPx) {
    return {
      left: centeredLeft,
      top: Math.round(targetRect.top - gapPx - h),
      transformOrigin: LAYOUT_CONSTANTS.POPOVER_ORIGIN_CENTER_BOTTOM,
    };
  }
  return null;
}

/** 按右→左→下→上与左右安全钳制降级顺序计算不遮挡目标小组件的视口定位坐标。 */
export function computePopoverPosition(
  targetRect: DOMRect | null,
  popoverHeight: number,
  geometry: SidePopoverGeometry,
): SidePopoverPosition {
  const vw =
    typeof window === "undefined"
      ? LAYOUT_CONSTANTS.POPOVER_FALLBACK_VIEWPORT_W_PX
      : window.innerWidth;
  const vh =
    typeof window === "undefined"
      ? LAYOUT_CONSTANTS.POPOVER_FALLBACK_VIEWPORT_H_PX
      : window.innerHeight;
  const { widthPx, maxHeightPx, gapPx, marginPx } = geometry;
  const h = Math.min(popoverHeight, maxHeightPx);
  if (targetRect === null || (targetRect.width === 0 && targetRect.height === 0)) {
    return computeCenteredFallbackPosition(vw, vh, widthPx, h, marginPx);
  }
  const rightSpace = vw - targetRect.right - marginPx;
  const leftSpace = targetRect.left - marginPx;
  const clampedTop = Math.min(
    Math.max(marginPx, targetRect.top),
    Math.max(marginPx, vh - h - marginPx),
  );
  if (rightSpace >= widthPx + gapPx) {
    return {
      left: Math.round(targetRect.right + gapPx),
      top: Math.round(clampedTop),
      transformOrigin: LAYOUT_CONSTANTS.POPOVER_ORIGIN_LEFT_TOP,
    };
  }
  if (leftSpace >= widthPx + gapPx) {
    return {
      left: Math.round(targetRect.left - gapPx - widthPx),
      top: Math.round(clampedTop),
      transformOrigin: LAYOUT_CONSTANTS.POPOVER_ORIGIN_RIGHT_TOP,
    };
  }
  return (
    computeVerticalPlacement(targetRect, vw, vh, h, geometry) ??
    computeHorizontalFallbackPosition(targetRect, vw, clampedTop, rightSpace, leftSpace, geometry)
  );
}

/** 按目标小组件编号查找宿主 DOM 节点。 */
function queryAnchorWidgetElement(widgetId: string): HTMLElement | null {
  if (typeof document === "undefined" || widgetId.length === 0) {
    return null;
  }
  return document.querySelector<HTMLElement>(
    `${LAYOUT_CONSTANTS.POPOVER_WIDGET_SELECTOR_PREFIX}${widgetId}${LAYOUT_CONSTANTS.POPOVER_WIDGET_SELECTOR_SUFFIX}`,
  );
}

/** 测量目标小组件与浮层当前实际高度并计算最新防遮挡视口坐标。 */
function measurePopoverPosition(
  widgetId: string,
  popoverRef: RefObject<HTMLElement | null>,
  geometry: SidePopoverGeometry,
): SidePopoverPosition {
  const el = queryAnchorWidgetElement(widgetId);
  const measuredH = popoverRef.current?.offsetHeight ?? geometry.maxHeightPx;
  return computePopoverPosition(
    el?.getBoundingClientRect() ?? null,
    measuredH > 0 ? measuredH : geometry.maxHeightPx,
    geometry,
  );
}

/** 订阅窗口缩放及目标与浮层尺寸变化以持续重算安全视口坐标。 */
function subscribePopoverResize(
  widgetId: string,
  popoverEl: HTMLElement | null,
  measure: () => void,
): () => void {
  window.addEventListener(LAYOUT_CONSTANTS.RESIZE_EVENT_NAME, measure);
  if (typeof ResizeObserver !== "function") {
    return () => window.removeEventListener(LAYOUT_CONSTANTS.RESIZE_EVENT_NAME, measure);
  }
  const observer = new ResizeObserver(measure);
  if (popoverEl !== null) {
    observer.observe(popoverEl);
  }
  const targetEl = queryAnchorWidgetElement(widgetId);
  if (targetEl !== null) {
    observer.observe(targetEl);
  }
  return () => {
    window.removeEventListener(LAYOUT_CONSTANTS.RESIZE_EVENT_NAME, measure);
    observer.disconnect();
  };
}

/** 根据目标 widgetId 测量防遮挡侧边坐标并在尺寸变更后同步刷新原生点击热区的 Hook。 */
export function usePopoverPosition(
  widgetId: string,
  popoverRef: RefObject<HTMLElement | null>,
  geometry: SidePopoverGeometry,
  isExiting: boolean,
  onSyncHitRegions?: () => void,
): SidePopoverPosition {
  const { widthPx, maxHeightPx, gapPx, marginPx } = geometry;
  const [position, setPosition] = useState<SidePopoverPosition>(() =>
    measurePopoverPosition(widgetId, popoverRef, geometry),
  );
  const onSyncRef = useRef(onSyncHitRegions);
  onSyncRef.current = onSyncHitRegions;

  useLayoutEffect(() => {
    if (isExiting || widgetId.length === 0) {
      return;
    }
    const currentGeometry: SidePopoverGeometry = { widthPx, maxHeightPx, gapPx, marginPx };
    const measure = (): void => {
      const next = measurePopoverPosition(widgetId, popoverRef, currentGeometry);
      setPosition((prev) =>
        prev.left === next.left &&
        prev.top === next.top &&
        prev.transformOrigin === next.transformOrigin
          ? prev
          : next,
      );
    };
    measure();
    return subscribePopoverResize(widgetId, popoverRef.current, measure);
  }, [widgetId, popoverRef, widthPx, maxHeightPx, gapPx, marginPx, isExiting]);

  useLayoutEffect(() => {
    if (!isExiting && Number.isFinite(position.left) && Number.isFinite(position.top)) {
      onSyncRef.current?.();
    }
  }, [position.left, position.top, isExiting]);

  return position;
}

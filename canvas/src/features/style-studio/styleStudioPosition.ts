// 适配通用侧边防遮挡定位算法以计算样式工坊 Popover 相对目标小组件的视口坐标。
import {
  type SidePopoverGeometry,
  type SidePopoverPosition,
  computePopoverPosition,
  usePopoverPosition,
} from "@layout/popoverPosition";
import type { RefObject } from "react";
import { STYLE_STUDIO_CONSTANTS as C } from "./constants";

/** 样式工坊经防遮挡算法计算后的视口定位与缩放原点结构。 */
export type StyleStudioPosition = SidePopoverPosition;

const STYLE_STUDIO_GEOMETRY: SidePopoverGeometry = {
  widthPx: C.POPOVER_WIDTH_PX,
  maxHeightPx: C.POPOVER_MAX_HEIGHT_PX,
  gapPx: C.ANCHOR_GAP_PX,
  marginPx: C.VIEWPORT_MARGIN_PX,
};

/** 根据目标小组件包围盒与视口尺寸计算样式工坊零遮挡侧边定位坐标。 */
export function computeNonOccludingPosition(
  targetRect: DOMRect | null,
  popoverHeight: number,
): StyleStudioPosition {
  return computePopoverPosition(targetRect, popoverHeight, STYLE_STUDIO_GEOMETRY);
}

/** 根据目标 widgetId 与面板实际高度变化持续测量并同步刷新样式工坊防遮挡坐标的 Hook。 */
export function useStyleStudioPosition(
  widgetId: string,
  popoverRef: RefObject<HTMLDivElement | null>,
  isExiting: boolean,
  onSyncHitRegions?: () => void,
): StyleStudioPosition {
  return usePopoverPosition(
    widgetId,
    popoverRef,
    STYLE_STUDIO_GEOMETRY,
    isExiting,
    onSyncHitRegions,
  );
}

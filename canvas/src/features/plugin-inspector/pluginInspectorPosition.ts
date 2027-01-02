// 适配通用侧边防遮挡定位算法以计算插件参数与安全审查 Popover 的视口安全坐标。
import {
  type SidePopoverPosition,
  computePopoverPosition,
  usePopoverPosition,
} from "@layout/popoverPosition";
import type { RefObject } from "react";
import { PLUGIN_INSPECTOR_CONSTANTS as C } from "./constants";

export type { SidePopoverPosition };

/** 按右→左→下→上与左右安全钳制顺序计算不遮挡目标卡片本体的视口定位坐标。 */
export function computeSidePopoverPosition(
  targetRect: DOMRect | null,
  widthPx: number,
  popoverHeight: number,
  maxHeightPx: number,
): SidePopoverPosition {
  return computePopoverPosition(targetRect, popoverHeight, {
    widthPx,
    maxHeightPx,
    gapPx: C.ANCHOR_GAP_PX,
    marginPx: C.VIEWPORT_MARGIN_PX,
  });
}

/** 根据目标 widgetId 测量卡片位置并在内容撑高或窗口缩放时同步夹紧视口坐标与热区的 Hook。 */
export function useSidePopoverPosition(
  widgetId: string,
  popoverRef: RefObject<HTMLElement | null>,
  widthPx: number,
  maxHeightPx: number,
  isExiting: boolean,
  onSyncHitRegions?: () => void,
): SidePopoverPosition {
  return usePopoverPosition(
    widgetId,
    popoverRef,
    {
      widthPx,
      maxHeightPx,
      gapPx: C.ANCHOR_GAP_PX,
      marginPx: C.VIEWPORT_MARGIN_PX,
    },
    isExiting,
    onSyncHitRegions,
  );
}

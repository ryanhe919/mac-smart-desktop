// 提供右键上下文菜单的图标渲染、视口防裁切坐标估算与测量同步工具函数。
import {
  CodeEditorIcon,
  CopyIcon,
  ExternalLinkIcon,
  EyeIcon,
  FinderIcon,
  GlobeIcon,
  RefreshIcon,
  TerminalIcon,
} from "@design-system/Icons";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import type { WidgetMenuIconName } from "@widgets/core/BaseWidgetTemplate";
import type { ContextMenuAnchor } from "@widgets/core/WidgetHost";
import { type ReactNode, useLayoutEffect, useRef, useState } from "react";
import { CONTEXT_MENU_CONSTANTS } from "./constants";

/** 经视口边界裁切修正后的菜单定位坐标与动画原点。 */
export interface ClampedMenuPosition {
  left: number;
  top: number;
  transformOrigin: string;
}

/** 将专属业务菜单项图标枚举渲染为对应 14px 线性图标。 */
export function renderMenuIcon(icon?: WidgetMenuIconName): ReactNode {
  switch (icon) {
    case "finder":
      return <FinderIcon size={14} className="shrink-0" />;
    case "editor":
      return <CodeEditorIcon size={14} className="shrink-0" />;
    case "terminal":
      return <TerminalIcon size={14} className="shrink-0" />;
    case "browser":
      return <ExternalLinkIcon size={14} className="shrink-0" />;
    case "globe":
      return <GlobeIcon size={14} className="shrink-0" />;
    case "copy":
      return <CopyIcon size={14} className="shrink-0" />;
    case "eye":
      return <EyeIcon size={14} className="shrink-0" />;
    case "refresh":
      return <RefreshIcon size={14} className="shrink-0" />;
    default:
      return <span className="inline-block w-[14px] shrink-0" aria-hidden="true" />;
  }
}

/** 估算右键菜单初次渲染时的高度以消除首帧边缘跳动。 */
export function estimateMenuHeight(
  sizeCount: number,
  extraCount: number,
  hasTweakItem: boolean,
  hasDrawerItem: boolean,
  hasAppearanceItem = false,
  extraFeatureItemsCount = 0,
): number {
  const actionGroupCount = extraCount + (hasTweakItem ? 1 : 0);
  const itemCount =
    3 +
    sizeCount +
    (hasAppearanceItem ? 1 : 0) +
    extraFeatureItemsCount +
    actionGroupCount +
    (hasDrawerItem ? 1 : 0);
  const dividerCount = actionGroupCount > 0 ? 3 : 2;
  return (
    CONTEXT_MENU_CONSTANTS.MENU_PADDING_PX * 2 +
    itemCount * CONTEXT_MENU_CONSTANTS.MENU_ITEM_HEIGHT_PX +
    dividerCount * CONTEXT_MENU_CONSTANTS.DIVIDER_HEIGHT_PX
  );
}

/** 根据光标锚点与视口尺寸计算满足四边 12px 安全留白的菜单定位与翻转原点。 */
export function computeClampedPosition(
  anchor: ContextMenuAnchor,
  menuHeight: number,
): ClampedMenuPosition {
  const viewportW = typeof window === "undefined" ? 1440 : window.innerWidth;
  const viewportH = typeof window === "undefined" ? 900 : window.innerHeight;
  const margin = CONTEXT_MENU_CONSTANTS.VIEWPORT_SAFE_MARGIN_PX;
  const width = CONTEXT_MENU_CONSTANTS.MENU_WIDTH_PX;
  const flipsX = anchor.x + width + margin > viewportW;
  const flipsY = anchor.y + menuHeight + margin > viewportH;
  const rawLeft = flipsX ? anchor.x - width : anchor.x;
  const rawTop = flipsY ? anchor.y - menuHeight : anchor.y;
  const maxLeft = Math.max(margin, viewportW - width - margin);
  const maxTop = Math.max(margin, viewportH - menuHeight - margin);
  return {
    left: Math.min(maxLeft, Math.max(margin, rawLeft)),
    top: Math.min(maxTop, Math.max(margin, rawTop)),
    transformOrigin: `${flipsY ? "bottom" : "top"} ${flipsX ? "right" : "left"}`,
  };
}

/** 在菜单定位测量落稳后修正视口防裁切坐标并即时刷新原生热区的辅助 Hook。 */
export function useClampedMenuPosition(
  menuRef: { readonly current: HTMLDivElement | null },
  anchor: ContextMenuAnchor,
  estimatedHeight: number,
  isExiting: boolean,
  onSyncHitRegions?: () => void,
): ClampedMenuPosition {
  const [position, setPosition] = useState<ClampedMenuPosition>(() =>
    computeClampedPosition(anchor, estimatedHeight),
  );
  const onSyncRef = useRef(onSyncHitRegions);
  onSyncRef.current = onSyncHitRegions;

  useLayoutEffect(() => {
    const measuredHeight = menuRef.current?.offsetHeight ?? estimatedHeight;
    const next = computeClampedPosition(anchor, measuredHeight);
    setPosition((prev) =>
      prev.left === next.left &&
      prev.top === next.top &&
      prev.transformOrigin === next.transformOrigin
        ? prev
        : next,
    );
  }, [menuRef, anchor, estimatedHeight]);

  useLayoutEffect(() => {
    if (!isExiting && Number.isFinite(position.left) && Number.isFinite(position.top)) {
      onSyncRef.current?.();
    }
  }, [position.left, position.top, isExiting]);

  return position;
}

/** 组装右键菜单容器在激活态与退场态下的无障碍及逆变换热区属性对象。 */
export function buildContextMenuContainerProps(isExiting: boolean, position: ClampedMenuPosition) {
  return {
    role: isExiting ? undefined : "menu",
    "aria-label": isExiting ? undefined : CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL,
    "aria-hidden": isExiting ? true : undefined,
    "data-overlay-exiting": isExiting ? LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_CONTEXT_MENU : undefined,
    "data-hit-region": isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-untransformed": isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-id": isExiting ? undefined : CONTEXT_MENU_CONSTANTS.HIT_REGION_ID,
    "data-corner-radius": isExiting
      ? undefined
      : String(CONTEXT_MENU_CONSTANTS.MENU_CORNER_RADIUS_PX),
    "data-glass-style": isExiting ? undefined : CONTEXT_MENU_CONSTANTS.GLASS_STYLE,
    className: isExiting
      ? "sd-glass-card sd-glass-regular sd-context-menu sd-context-menu--exiting pointer-events-none fixed z-50"
      : "sd-glass-card sd-glass-regular sd-context-menu pointer-events-auto fixed z-50",
    style: {
      left: `${position.left}px`,
      top: `${position.top}px`,
      transformOrigin: position.transformOrigin,
    },
  };
}

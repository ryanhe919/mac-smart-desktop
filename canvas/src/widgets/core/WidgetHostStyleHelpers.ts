// 提供小组件宿主外壳的网格定位、微染颜色、错峰入场与交互类名计算纯工具函数。
import type { GridRect, WidgetInstance } from "@bridge/types";
import type { CSSProperties } from "react";
import type { BaseWidgetTemplate } from "./BaseWidgetTemplate";
import { WIDGET_CORE_CONSTANTS } from "./constants";
import type { DragPixelOffset, ResizePixelSize } from "./useWidgetGestures";

/** 支持向玻璃卡片注入错峰入场延迟与单卡外观变量的扩展样式类型。 */
export type WidgetSurfaceStyle = CSSProperties & {
  "--sd-enter-delay"?: string;
  [cssVar: `--${string}`]: string | number | undefined;
};

/** 计算玻璃卡片外壳样式类名所需的状态参数集合。 */
export interface SurfaceClassNameParams {
  isEditing: boolean;
  locked: boolean;
  isInteracting: boolean;
  isHovered: boolean;
  isFullBleed: boolean;
  isRelocating: boolean;
  isDropActive?: boolean;
}

/** 解析当前小组件对应的液态玻璃微染主色与强调主色。 */
export function resolveWidgetColors(
  widget: WidgetInstance,
  template: BaseWidgetTemplate | undefined,
): { tintHex: string | null; accentHex: string | null } {
  if (widget.renderMode === "sandbox") {
    return {
      tintHex: WIDGET_CORE_CONSTANTS.SANDBOX_GLASS_TINT_HEX,
      accentHex: WIDGET_CORE_CONSTANTS.SANDBOX_GLASS_TINT_HEX,
    };
  }
  return {
    tintHex: template?.getGlassTintHex() ?? null,
    accentHex: template?.getAccentHex() ?? null,
  };
}

/** 计算宿主容器在网格坐标与拖拽缩放实时状态下的布局样式。 */
export function buildShellStyle(
  grid: GridRect,
  dragOffset: DragPixelOffset | null,
  resizeSize: ResizePixelSize | null,
): CSSProperties {
  const base: CSSProperties = {
    gridColumn: `${grid.x + 1} / span ${grid.w}`,
    gridRow: `${grid.y + 1} / span ${grid.h}`,
  };
  if (dragOffset !== null) {
    return {
      ...base,
      transform: `translate3d(${dragOffset.dx}px, ${dragOffset.dy}px, 0) scale(${WIDGET_CORE_CONSTANTS.DRAG_SCALE})`,
      zIndex: 35,
    };
  }
  if (resizeSize !== null) {
    return {
      ...base,
      width: `${resizeSize.width}px`,
      height: `${resizeSize.height}px`,
      zIndex: 35,
    };
  }
  return base;
}

/** 计算外层权威网格宿主容器在拖拽、折叠与 FLIP 动效期间的样式类名。 */
export function buildShellClassName(
  isInteracting: boolean,
  isAnimating: boolean,
  isCollapsed = false,
): string {
  const parts = ["sd-widget-shell"];
  if (isInteracting) {
    parts.push("sd-widget-dragging");
  } else if (isAnimating) {
    parts.push("sd-widget-shell--animating");
  }
  if (isCollapsed) {
    parts.push("sd-widget-shell--collapsed");
  }
  return parts.join(" ");
}

/** 计算玻璃卡片按网格坐标错峰入场与单卡外观自定义变量的合并样式对象。 */
export function buildSurfaceEnterStyle(
  grid: GridRect,
  reducedMotion: boolean,
  cardCssVars?: Readonly<Record<string, string>>,
): WidgetSurfaceStyle {
  const delayMs = reducedMotion
    ? 0
    : Math.min(
        (grid.x + grid.y) * WIDGET_CORE_CONSTANTS.ENTER_STAGGER_STEP_MS,
        WIDGET_CORE_CONSTANTS.ENTER_STAGGER_MAX_MS,
      );
  return {
    ...(cardCssVars ?? {}),
    "--sd-enter-delay": `${delayMs}ms`,
  };
}

/** 计算玻璃卡片外壳在不同编辑、悬浮、全出血、重排与拖图状态下的样式类名组合。 */
export function buildSurfaceClassName({
  isEditing,
  locked,
  isInteracting,
  isHovered,
  isFullBleed,
  isRelocating,
  isDropActive = false,
}: SurfaceClassNameParams): string {
  const editClass = isEditing
    ? locked
      ? "sd-widget-editing--locked cursor-default"
      : isInteracting
        ? "sd-widget-editing cursor-grabbing"
        : "sd-widget-editing cursor-grab"
    : "";
  const paddingClass = isFullBleed ? "p-0" : "p-[14px]";
  return [
    "pointer-events-auto sd-widget-enter flex h-full w-full min-h-0 min-w-0 flex-col overflow-hidden",
    paddingClass,
    editClass,
    isInteracting ? "sd-widget-dragging" : "",
    isHovered ? "sd-widget-hovered" : "",
    isRelocating ? "sd-widget-relocating" : "",
    isDropActive ? "sd-widget-drop-active" : "",
  ]
    .filter(Boolean)
    .join(" ");
}

/** 从右键事件目标节点向上查找最近标注了行级菜单标识的祖先元素属性值。 */
export function resolveContextMenuItemId(target: EventTarget | null): string | undefined {
  const startElement =
    target instanceof Element ? target : target instanceof Node ? target.parentElement : null;
  const itemElement = startElement?.closest(WIDGET_CORE_CONSTANTS.MENU_ITEM_ID_SELECTOR);
  const itemId = itemElement?.getAttribute(WIDGET_CORE_CONSTANTS.MENU_ITEM_ID_ATTR);
  return itemId !== null && itemId !== undefined && itemId.length > 0 ? itemId : undefined;
}

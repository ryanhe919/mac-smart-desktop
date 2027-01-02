// 封装 Apple Liquid Glass 外层卡片表面原语并同步原生热区、M1 双层追光淡出与 M2 内部微倾回调。
import type {
  HitRegionGlassStyle,
  WidgetBorderStyle,
  WidgetDensity,
  WidgetStylePreset,
} from "@bridge/types";
import {
  type CSSProperties,
  type DragEventHandler,
  type MouseEventHandler,
  type PointerEventHandler,
  type ReactNode,
  type RefObject,
  useRef,
} from "react";
import {
  type ExternalPointerHandler,
  type ExternalPointerRelay,
  type PointerTiltPayload,
  usePointerSpecularRim,
} from "./usePointerSpecular";
import type { ResolvedCardInk } from "./widgetAppearance";

export type {
  ExternalPointerHandler,
  ExternalPointerRelay,
  PointerTiltPayload,
} from "./usePointerSpecular";

/** 外层玻璃表面支持的材质层级类型。 */
export type GlassSurfaceTier = "subtle" | "regular";

/** 支持注入模块微染主色、强调色与错峰入场延迟 CSS 变量的扩展样式类型。 */
type GlassSurfaceStyle = CSSProperties & {
  "--sd-widget-tint"?: string;
  "--sd-widget-accent"?: string;
  "--sd-enter-delay"?: string;
};

/** 外层玻璃卡片原语组件属性定义。 */
export interface GlassSurfaceProps {
  tier?: GlassSurfaceTier;
  tintColor?: string | null;
  accentColor?: string | null;
  hitRegion?: boolean;
  hitId?: string;
  cornerRadius?: number;
  glassStyle?: HitRegionGlassStyle;
  widgetPreset?: WidgetStylePreset;
  cardInk?: ResolvedCardInk;
  hasBackdrop?: boolean;
  density?: WidgetDensity;
  borderStyle?: WidgetBorderStyle;
  cursorSpecularDisabled?: boolean;
  externalPointer?: ExternalPointerRelay | null;
  externalPointerHandlerRef?: RefObject<ExternalPointerHandler | null>;
  onPointerTilt?: (payload: PointerTiltPayload) => void;
  backdropNode?: ReactNode;
  className?: string;
  style?: CSSProperties;
  ariaLabel?: string;
  onContextMenu?: MouseEventHandler<HTMLElement>;
  onDoubleClick?: MouseEventHandler<HTMLElement>;
  onPointerDown?: PointerEventHandler<HTMLElement>;
  onDragEnter?: DragEventHandler<HTMLElement>;
  onDragOver?: DragEventHandler<HTMLElement>;
  onDragLeave?: DragEventHandler<HTMLElement>;
  onDrop?: DragEventHandler<HTMLElement>;
  children: ReactNode;
}

/** 合并自定义内联样式与模块微染 CSS 变量。 */
function buildSurfaceStyle(
  style: CSSProperties | undefined,
  tintColor: string | null | undefined,
  accentColor: string | null | undefined,
): CSSProperties | undefined {
  const hasTint = typeof tintColor === "string" && tintColor.length > 0;
  const hasAccent = typeof accentColor === "string" && accentColor.length > 0;
  if (!hasTint && !hasAccent) {
    return style;
  }
  const merged: GlassSurfaceStyle = { ...style };
  if (hasTint) {
    merged["--sd-widget-tint"] = tintColor;
  }
  if (hasAccent) {
    merged["--sd-widget-accent"] = accentColor;
  }
  return merged;
}

/** 拼装外层玻璃卡片的材质层级、模块微染与自定义样式类名。 */
function buildSurfaceClassName(
  tier: GlassSurfaceTier,
  hasTint: boolean,
  className: string | undefined,
): string {
  const tierClass = tier === "regular" ? "sd-glass-regular" : "sd-glass-subtle";
  return ["sd-glass-card", tierClass, hasTint ? "sd-glass-tinted" : "", className ?? ""]
    .filter(Boolean)
    .join(" ");
}

/** 渲染遵循 Apple Liquid Glass 双层原生融合、M1 追光平滑淡出与单层模糊规范的外层卡片容器。 */
export function GlassSurface(props: GlassSurfaceProps) {
  const {
    tier = "subtle",
    tintColor = null,
    accentColor = null,
    hitRegion = true,
    hitId,
    cornerRadius,
    glassStyle,
    cursorSpecularDisabled = false,
  } = props;
  const sectionRef = useRef<HTMLElement | null>(null);
  const { handlePointerEnter, handlePointerMove, handlePointerLeave } = usePointerSpecularRim(
    sectionRef,
    cursorSpecularDisabled,
    props.externalPointer,
    props.externalPointerHandlerRef,
    props.onPointerTilt,
  );
  const hasTint = typeof tintColor === "string" && tintColor.length > 0;

  return (
    <section
      ref={sectionRef}
      className={buildSurfaceClassName(tier, hasTint, props.className)}
      style={buildSurfaceStyle(props.style, tintColor, accentColor)}
      aria-label={props.ariaLabel}
      data-glass-tier={tier}
      data-tinted={hasTint ? "true" : undefined}
      data-widget-preset={props.widgetPreset}
      data-card-ink={props.cardInk}
      data-has-backdrop={props.hasBackdrop !== undefined ? String(props.hasBackdrop) : undefined}
      data-density={props.density}
      data-border-style={props.borderStyle}
      data-hit-region={hitRegion ? "true" : undefined}
      data-hit-id={hitRegion ? hitId : undefined}
      data-corner-radius={
        hitRegion && cornerRadius !== undefined ? String(cornerRadius) : undefined
      }
      data-glass-style={hitRegion ? glassStyle : undefined}
      onContextMenu={props.onContextMenu}
      onDoubleClick={props.onDoubleClick}
      onPointerDown={props.onPointerDown}
      onPointerEnter={handlePointerEnter}
      onPointerMove={handlePointerMove}
      onPointerLeave={handlePointerLeave}
      onPointerCancel={handlePointerLeave}
      onDragEnter={props.onDragEnter}
      onDragOver={props.onDragOver}
      onDragLeave={props.onDragLeave}
      onDrop={props.onDrop}
    >
      {props.backdropNode}
      {props.children}
    </section>
  );
}

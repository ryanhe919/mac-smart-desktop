// 封装 Apple Liquid Glass 外层卡片表面原语并同步原生点击穿透与玻璃背板属性。
import type { HitRegionGlassStyle } from "@bridge/types";
import type { CSSProperties, MouseEventHandler, PointerEventHandler, ReactNode } from "react";

/** 外层玻璃表面支持的材质层级类型。 */
export type GlassSurfaceTier = "subtle" | "regular";

/** 支持注入模块微染主色与强调色 CSS 变量的扩展样式类型。 */
type GlassSurfaceStyle = CSSProperties & {
  "--sd-widget-tint"?: string;
  "--sd-widget-accent"?: string;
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
  className?: string;
  style?: CSSProperties;
  ariaLabel?: string;
  onContextMenu?: MouseEventHandler<HTMLElement>;
  onDoubleClick?: MouseEventHandler<HTMLElement>;
  onPointerDown?: PointerEventHandler<HTMLElement>;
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

/** 渲染遵循 Apple Liquid Glass 双层原生融合与单层模糊规范的外层卡片容器。 */
export function GlassSurface({
  tier = "subtle",
  tintColor = null,
  accentColor = null,
  hitRegion = true,
  hitId,
  cornerRadius,
  glassStyle,
  className,
  style,
  ariaLabel,
  onContextMenu,
  onDoubleClick,
  onPointerDown,
  children,
}: GlassSurfaceProps) {
  const tierClass = tier === "regular" ? "sd-glass-regular" : "sd-glass-subtle";
  const hasTint = typeof tintColor === "string" && tintColor.length > 0;
  const mergedClassName = [
    "sd-glass-card",
    tierClass,
    hasTint ? "sd-glass-tinted" : "",
    className ?? "",
  ]
    .filter(Boolean)
    .join(" ");

  return (
    <section
      className={mergedClassName}
      style={buildSurfaceStyle(style, tintColor, accentColor)}
      aria-label={ariaLabel}
      data-glass-tier={tier}
      data-tinted={hasTint ? "true" : undefined}
      data-hit-region={hitRegion ? "true" : undefined}
      data-hit-id={hitRegion ? hitId : undefined}
      data-corner-radius={
        hitRegion && cornerRadius !== undefined ? String(cornerRadius) : undefined
      }
      data-glass-style={hitRegion ? glassStyle : undefined}
      onContextMenu={onContextMenu}
      onDoubleClick={onDoubleClick}
      onPointerDown={onPointerDown}
    >
      {children}
    </section>
  );
}

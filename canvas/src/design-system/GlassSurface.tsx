// 封装 Apple Liquid Glass 外层卡片表面原语并同步原生点击穿透与玻璃背板属性。
import type { HitRegionGlassStyle } from "@bridge/types";
import type { CSSProperties, MouseEventHandler, PointerEventHandler, ReactNode } from "react";

/** 外层玻璃表面支持的材质层级类型。 */
export type GlassSurfaceTier = "subtle" | "regular";

/** 外层玻璃卡片原语组件属性定义。 */
export interface GlassSurfaceProps {
  tier?: GlassSurfaceTier;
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

/** 渲染遵循 Apple Liquid Glass 双层原生融合与单层模糊规范的外层卡片容器。 */
export function GlassSurface({
  tier = "subtle",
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
  const mergedClassName = className
    ? `sd-glass-card ${tierClass} ${className}`
    : `sd-glass-card ${tierClass}`;

  return (
    <section
      className={mergedClassName}
      style={style}
      aria-label={ariaLabel}
      data-glass-tier={tier}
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

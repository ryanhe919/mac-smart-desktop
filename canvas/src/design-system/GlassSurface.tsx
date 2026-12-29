// 封装 Apple Liquid Glass 外层卡片表面原语并支持按需挂载桌面点击穿透热区标记。
import type { CSSProperties, ReactNode } from "react";

/** 外层玻璃表面支持的材质层级类型。 */
export type GlassSurfaceTier = "subtle" | "regular";

/** 外层玻璃卡片原语组件属性定义。 */
export interface GlassSurfaceProps {
  tier?: GlassSurfaceTier;
  hitRegion?: boolean;
  className?: string;
  style?: CSSProperties;
  ariaLabel?: string;
  children: ReactNode;
}

/** 渲染遵循 Apple Liquid Glass 单层模糊与镜面描边规范的外层卡片容器。 */
export function GlassSurface({
  tier = "subtle",
  hitRegion = true,
  className,
  style,
  ariaLabel,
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
    >
      {children}
    </section>
  );
}

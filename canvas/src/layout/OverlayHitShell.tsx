// 封装无 CSS 变换动画的浮层热区外层定位容器，保障首帧上报原生玻璃矩形零偏移。
import type { HitRegionGlassStyle } from "@bridge/types";
import type { CSSProperties, ReactNode } from "react";
import { LAYOUT_CONSTANTS } from "./constants";

/** 浮层无变换热区外层定位容器属性契约。 */
export interface OverlayHitShellProps {
  active: boolean;
  hitId: string;
  cornerRadius: number;
  glassStyle: HitRegionGlassStyle;
  ariaHidden?: boolean;
  overlayExiting?: string;
  className?: string;
  style?: CSSProperties;
  children: ReactNode;
}

/** 渲染承载原生点击穿透热区与液态玻璃背板属性的无变换外层容器。 */
export function OverlayHitShell({
  active,
  hitId,
  cornerRadius,
  glassStyle,
  ariaHidden,
  overlayExiting,
  className,
  style,
  children,
}: OverlayHitShellProps) {
  const mergedClass = className ? `sd-overlay-hit-shell ${className}` : "sd-overlay-hit-shell";
  return (
    <div
      aria-hidden={ariaHidden === true ? true : undefined}
      data-overlay-exiting={overlayExiting}
      data-hit-region={active ? LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE : undefined}
      data-hit-id={active ? hitId : undefined}
      data-corner-radius={active ? String(cornerRadius) : undefined}
      data-glass-style={active ? glassStyle : undefined}
      className={mergedClass}
      style={style}
    >
      {children}
    </div>
  );
}

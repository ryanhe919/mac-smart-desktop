// 封装无变换浮层热区外层容器与全屏点击关闭透明背板原语，保障首帧上报原生热区零偏移。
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

/** 全屏点击或右键关闭浮层的透明热区背板组件属性契约。 */
export interface OverlayDismissScrimProps {
  ariaLabel: string;
  hitId: string;
  zIndexClass: string;
  cornerRadius?: number;
  glassStyle?: HitRegionGlassStyle;
  onDismiss: () => void;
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

/** 渲染展开浮层背后用于左键或右键空白关闭的全屏透明交互热区背板按钮。 */
export function OverlayDismissScrim({
  ariaLabel,
  hitId,
  zIndexClass,
  cornerRadius = LAYOUT_CONSTANTS.SCRIM_CORNER_RADIUS_PX,
  glassStyle = LAYOUT_CONSTANTS.SCRIM_GLASS_STYLE,
  onDismiss,
}: OverlayDismissScrimProps) {
  return (
    <button
      type="button"
      aria-label={ariaLabel}
      data-hit-region={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-id={hitId}
      data-corner-radius={String(cornerRadius)}
      data-glass-style={glassStyle}
      className={`fixed inset-0 ${zIndexClass} cursor-default border-0 bg-transparent p-0`}
      onClick={onDismiss}
      onContextMenu={(event) => {
        event.preventDefault();
        onDismiss();
      }}
    />
  );
}

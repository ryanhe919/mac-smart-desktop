// 封装 Apple Liquid Glass 外层卡片表面原语并同步原生点击穿透、玻璃背板属性与指针镜面高光。
import type { HitRegionGlassStyle } from "@bridge/types";
import {
  type CSSProperties,
  type MouseEventHandler,
  type PointerEventHandler,
  type ReactNode,
  useCallback,
  useEffect,
  useRef,
} from "react";
import { POINTER_SPECULAR_CONSTANTS } from "./constants";

/** 外层玻璃表面支持的材质层级类型。 */
export type GlassSurfaceTier = "subtle" | "regular";

/** 支持注入模块微染主色、强调色与错峰入场延迟 CSS 变量的扩展样式类型。 */
type GlassSurfaceStyle = CSSProperties & {
  "--sd-widget-tint"?: string;
  "--sd-widget-accent"?: string;
  "--sd-enter-delay"?: string;
};

/** 指针跟随镜面高光节流记录的最新视口坐标结构。 */
interface PointerPosition {
  x: number;
  y: number;
}

/** 指针跟随镜面高光 rAF 调度所需的单卡片可变状态容器。 */
interface PointerSpecularState {
  rafId: number | null;
  target: HTMLElement | null;
  position: PointerPosition | null;
}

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

let cachedMatchMediaFn: typeof window.matchMedia | null = null;
let cachedReducedMotionQuery: MediaQueryList | null = null;

/** 惰性初始化并缓存系统减弱动效媒体查询对象，避免高频指针事件重复匹配。 */
function getReducedMotionMediaQuery(): MediaQueryList | null {
  if (typeof window === "undefined" || typeof window.matchMedia !== "function") {
    return null;
  }
  if (cachedMatchMediaFn !== window.matchMedia) {
    cachedMatchMediaFn = window.matchMedia;
    cachedReducedMotionQuery = window.matchMedia(
      POINTER_SPECULAR_CONSTANTS.REDUCED_MOTION_MEDIA_QUERY,
    );
  }
  return cachedReducedMotionQuery;
}

/** 判断当前无障碍降级或系统减弱动效设置是否要求禁用指针镜面高光。 */
function isPointerSpecularDisabled(): boolean {
  const rootDataset = document.documentElement.dataset;
  if (
    rootDataset.reducedMotion === POINTER_SPECULAR_CONSTANTS.DATASET_TRUE ||
    rootDataset.reducedTransparency === POINTER_SPECULAR_CONSTANTS.DATASET_TRUE
  ) {
    return true;
  }
  return getReducedMotionMediaQuery()?.matches === true;
}

/** 判断目标玻璃卡片当前是否因无障碍降级、编辑模式或拖拽缩放而需跳过指针高光追踪。 */
function isPointerSpecularSuppressed(element: HTMLElement): boolean {
  return (
    isPointerSpecularDisabled() ||
    element.classList.contains(POINTER_SPECULAR_CONSTANTS.DRAGGING_CLASS_NAME) ||
    element.classList.contains(POINTER_SPECULAR_CONSTANTS.EDITING_CLASS_NAME) ||
    element.classList.contains(POINTER_SPECULAR_CONSTANTS.EDITING_LOCKED_CLASS_NAME) ||
    element.closest(POINTER_SPECULAR_CONSTANTS.EDIT_MODE_ANCESTOR_SELECTOR) !== null
  );
}

/** 清除玻璃卡片宿主元素上的指针镜面高光运行时属性与坐标变量。 */
function clearPointerSpecular(element: HTMLElement | null): void {
  if (element === null) {
    return;
  }
  element.removeAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR);
  element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR);
  element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_Y_VAR);
}

/** 将相对玻璃卡片左上角的指针坐标写入运行时 CSS 变量并点亮 1px 镜面高光。 */
function applyPointerSpecularPosition(element: HTMLElement, position: PointerPosition): void {
  const rect = element.getBoundingClientRect();
  const relX = Math.round(position.x - rect.left);
  const relY = Math.round(position.y - rect.top);
  element.style.setProperty(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR, `${relX}px`);
  element.style.setProperty(POINTER_SPECULAR_CONSTANTS.PTR_Y_VAR, `${relY}px`);
  element.setAttribute(
    POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR,
    POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_VALUE,
  );
}

/** 取消挂起的指针高光帧回调并重置卡片宿主的高光坐标属性。 */
function resetPointerSpecularState(
  state: PointerSpecularState,
  fallbackTarget?: HTMLElement,
): void {
  if (state.rafId !== null) {
    window.cancelAnimationFrame(state.rafId);
    state.rafId = null;
  }
  clearPointerSpecular(fallbackTarget ?? state.target);
  state.target = null;
  state.position = null;
}

/** 在动画帧回调中将最新指针坐标同步到玻璃卡片宿主节点。 */
function flushPointerSpecularState(state: PointerSpecularState): void {
  state.rafId = null;
  if (
    state.target === null ||
    state.position === null ||
    isPointerSpecularSuppressed(state.target)
  ) {
    clearPointerSpecular(state.target);
    return;
  }
  applyPointerSpecularPosition(state.target, state.position);
}

/** 通过 rAF 合帧直接更新玻璃卡片指针镜面高光变量并在离焦、取消或卸载时自动清理。 */
function usePointerSpecularRim(): {
  handlePointerMove: PointerEventHandler<HTMLElement>;
  handlePointerLeave: PointerEventHandler<HTMLElement>;
} {
  const stateRef = useRef<PointerSpecularState>({ rafId: null, target: null, position: null });

  useEffect(() => {
    const state = stateRef.current;
    return () => resetPointerSpecularState(state);
  }, []);

  const handlePointerMove: PointerEventHandler<HTMLElement> = useCallback((event) => {
    const state = stateRef.current;
    if (isPointerSpecularSuppressed(event.currentTarget)) {
      resetPointerSpecularState(state, event.currentTarget);
      return;
    }
    state.target = event.currentTarget;
    state.position = { x: event.clientX, y: event.clientY };
    if (state.rafId === null) {
      state.rafId = window.requestAnimationFrame(() => flushPointerSpecularState(state));
    }
  }, []);

  const handlePointerLeave: PointerEventHandler<HTMLElement> = useCallback((event) => {
    resetPointerSpecularState(stateRef.current, event.currentTarget);
  }, []);

  return { handlePointerMove, handlePointerLeave };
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

/** 渲染遵循 Apple Liquid Glass 双层原生融合与单层模糊规范的外层卡片容器。 */
export function GlassSurface(props: GlassSurfaceProps) {
  const {
    tier = "subtle",
    tintColor = null,
    accentColor = null,
    hitRegion = true,
    hitId,
    cornerRadius,
    glassStyle,
  } = props;
  const { handlePointerMove, handlePointerLeave } = usePointerSpecularRim();
  const hasTint = typeof tintColor === "string" && tintColor.length > 0;

  return (
    <section
      className={buildSurfaceClassName(tier, hasTint, props.className)}
      style={buildSurfaceStyle(props.style, tintColor, accentColor)}
      aria-label={props.ariaLabel}
      data-glass-tier={tier}
      data-tinted={hasTint ? "true" : undefined}
      data-hit-region={hitRegion ? "true" : undefined}
      data-hit-id={hitRegion ? hitId : undefined}
      data-corner-radius={
        hitRegion && cornerRadius !== undefined ? String(cornerRadius) : undefined
      }
      data-glass-style={hitRegion ? glassStyle : undefined}
      onContextMenu={props.onContextMenu}
      onDoubleClick={props.onDoubleClick}
      onPointerDown={props.onPointerDown}
      onPointerMove={handlePointerMove}
      onPointerLeave={handlePointerLeave}
      onPointerCancel={handlePointerLeave}
    >
      {props.children}
    </section>
  );
}

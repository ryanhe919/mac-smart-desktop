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
  useCallback,
  useEffect,
  useRef,
} from "react";
import { POINTER_SPECULAR_CONSTANTS } from "./constants";
import type { ResolvedCardInk } from "./widgetAppearance";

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

/** 内部内容层 M2 微距 3D 倾斜与视差所需的归一化指针比例状态。 */
export interface PointerTiltPayload {
  active: boolean;
  ratioX: number;
  ratioY: number;
}

/** 沙箱 iframe 以 30fps 节流透传的外部相对指针坐标载荷。 */
export interface ExternalPointerRelay {
  active: boolean;
  rx?: number;
  ry?: number;
  ratioX?: number;
  ratioY?: number;
}

/** 指针跟随镜面高光 rAF 调度与离焦 240ms 平滑淡出清理状态容器。 */
interface PointerSpecularState {
  rafId: number | null;
  fadeTimerId: number | null;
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
  widgetPreset?: WidgetStylePreset;
  cardInk?: ResolvedCardInk;
  hasBackdrop?: boolean;
  density?: WidgetDensity;
  borderStyle?: WidgetBorderStyle;
  cursorSpecularDisabled?: boolean;
  externalPointer?: ExternalPointerRelay | null;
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

/** 取消挂起的离焦淡出清理定时器。 */
function clearFadeTimer(state: PointerSpecularState): void {
  if (state.fadeTimerId !== null) {
    window.clearTimeout(state.fadeTimerId);
    state.fadeTimerId = null;
  }
}

/** 立即移除玻璃卡片上的全部实时与淡出残影指针坐标属性。 */
function purgePointerSpecularVars(element: HTMLElement | null): void {
  if (element === null) {
    return;
  }
  element.removeAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR);
  element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR);
  element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_Y_VAR);
  element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_LAST_X_VAR);
  element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_LAST_Y_VAR);
  element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_OPACITY_VAR);
}

/** 执行 M1 离焦平滑淡出：即时卸载活跃坐标并延迟 240ms 再清理淡出驻留坐标变量。 */
function fadeOutPointerSpecular(state: PointerSpecularState, element: HTMLElement | null): void {
  if (state.rafId !== null) {
    window.cancelAnimationFrame(state.rafId);
    state.rafId = null;
  }
  clearFadeTimer(state);
  if (element === null) {
    return;
  }
  element.removeAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR);
  element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR);
  element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_Y_VAR);
  element.style.setProperty(POINTER_SPECULAR_CONSTANTS.PTR_OPACITY_VAR, "0");
  state.fadeTimerId = window.setTimeout(() => {
    state.fadeTimerId = null;
    element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_LAST_X_VAR);
    element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_LAST_Y_VAR);
    element.style.removeProperty(POINTER_SPECULAR_CONSTANTS.PTR_OPACITY_VAR);
  }, POINTER_SPECULAR_CONSTANTS.FADE_OUT_MS);
}

/** 将相对玻璃卡片左上角的像素坐标写入双层追光变量并点亮镜面高光与反光膜。 */
function applyRelativeSpecularCoords(element: HTMLElement, relX: number, relY: number): void {
  const xPx = `${Math.round(relX)}px`;
  const yPx = `${Math.round(relY)}px`;
  element.style.setProperty(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR, xPx);
  element.style.setProperty(POINTER_SPECULAR_CONSTANTS.PTR_Y_VAR, yPx);
  element.style.setProperty(POINTER_SPECULAR_CONSTANTS.PTR_LAST_X_VAR, xPx);
  element.style.setProperty(POINTER_SPECULAR_CONSTANTS.PTR_LAST_Y_VAR, yPx);
  element.style.setProperty(POINTER_SPECULAR_CONSTANTS.PTR_OPACITY_VAR, "1");
  element.setAttribute(
    POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR,
    POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_VALUE,
  );
}

/** 计算并写入视口指针坐标对应的局部追光位置，返回归一化卡片比例供 M2 微倾使用。 */
function applyPointerSpecularPosition(
  element: HTMLElement,
  position: PointerPosition,
): PointerTiltPayload {
  const rect = element.getBoundingClientRect();
  const relX = position.x - rect.left;
  const relY = position.y - rect.top;
  applyRelativeSpecularCoords(element, relX, relY);
  const ratioX = rect.width > 0 ? Math.min(1, Math.max(0, relX / rect.width)) : 0.5;
  const ratioY = rect.height > 0 ? Math.min(1, Math.max(0, relY / rect.height)) : 0.5;
  return { active: true, ratioX, ratioY };
}

/** 取消挂起的指针高光与淡出定时器并立即清除全部指针变量。 */
function resetPointerSpecularImmediate(
  state: PointerSpecularState,
  fallbackTarget?: HTMLElement | null,
): void {
  if (state.rafId !== null) {
    window.cancelAnimationFrame(state.rafId);
    state.rafId = null;
  }
  clearFadeTimer(state);
  purgePointerSpecularVars(fallbackTarget ?? state.target);
  state.target = null;
  state.position = null;
}

/** 在动画帧回调中同步双层光标追光变量并通知内部内容层更新 M2 微距倾斜。 */
function flushPointerSpecularState(
  state: PointerSpecularState,
  onPointerTilt?: (payload: PointerTiltPayload) => void,
): void {
  state.rafId = null;
  if (
    state.target === null ||
    state.position === null ||
    isPointerSpecularSuppressed(state.target)
  ) {
    purgePointerSpecularVars(state.target);
    onPointerTilt?.({ active: false, ratioX: 0.5, ratioY: 0.5 });
    return;
  }
  clearFadeTimer(state);
  const tilt = applyPointerSpecularPosition(state.target, state.position);
  onPointerTilt?.(tilt);
}

/** 将沙箱 iframe 30fps 节流透传的指针坐标接入同一套 M1 追光与 M2 微倾管线。 */
function useExternalSandboxPointerRelay(
  sectionRef: RefObject<HTMLElement | null>,
  stateRef: RefObject<PointerSpecularState>,
  externalPointer: ExternalPointerRelay | null | undefined,
  disabled: boolean,
  onPointerTilt?: (payload: PointerTiltPayload) => void,
): void {
  useEffect(() => {
    const element = sectionRef.current;
    if (element === null || externalPointer === undefined || externalPointer === null) {
      return;
    }
    if (disabled || isPointerSpecularSuppressed(element) || !externalPointer.active) {
      fadeOutPointerSpecular(stateRef.current, element);
      onPointerTilt?.({ active: false, ratioX: 0.5, ratioY: 0.5 });
      return;
    }
    clearFadeTimer(stateRef.current);
    applyRelativeSpecularCoords(element, externalPointer.rx ?? 0, externalPointer.ry ?? 0);
    onPointerTilt?.({
      active: true,
      ratioX: externalPointer.ratioX ?? 0.5,
      ratioY: externalPointer.ratioY ?? 0.5,
    });
  }, [sectionRef, stateRef, externalPointer, disabled, onPointerTilt]);
}

/** 通过 rAF 合帧更新 M1 双层光标追光、离焦 240ms 平滑淡出及 M2 倾斜比例回调。 */
function usePointerSpecularRim(
  sectionRef: RefObject<HTMLElement | null>,
  disabled: boolean,
  externalPointer: ExternalPointerRelay | null | undefined,
  onPointerTilt?: (payload: PointerTiltPayload) => void,
): {
  handlePointerMove: PointerEventHandler<HTMLElement>;
  handlePointerLeave: PointerEventHandler<HTMLElement>;
} {
  const stateRef = useRef<PointerSpecularState>({
    rafId: null,
    fadeTimerId: null,
    target: null,
    position: null,
  });

  useEffect(() => {
    const state = stateRef.current;
    if (disabled) {
      resetPointerSpecularImmediate(state, sectionRef.current);
      onPointerTilt?.({ active: false, ratioX: 0.5, ratioY: 0.5 });
    }
    return () => resetPointerSpecularImmediate(state, sectionRef.current);
  }, [disabled, sectionRef, onPointerTilt]);

  useExternalSandboxPointerRelay(sectionRef, stateRef, externalPointer, disabled, onPointerTilt);

  const handlePointerMove: PointerEventHandler<HTMLElement> = useCallback(
    (event) => {
      const state = stateRef.current;
      if (disabled || isPointerSpecularSuppressed(event.currentTarget)) {
        resetPointerSpecularImmediate(state, event.currentTarget);
        onPointerTilt?.({ active: false, ratioX: 0.5, ratioY: 0.5 });
        return;
      }
      state.target = event.currentTarget;
      state.position = { x: event.clientX, y: event.clientY };
      if (state.rafId === null) {
        state.rafId = window.requestAnimationFrame(() =>
          flushPointerSpecularState(state, onPointerTilt),
        );
      }
    },
    [disabled, onPointerTilt],
  );

  const handlePointerLeave: PointerEventHandler<HTMLElement> = useCallback(
    (event) => {
      fadeOutPointerSpecular(stateRef.current, event.currentTarget);
      stateRef.current.position = null;
      onPointerTilt?.({ active: false, ratioX: 0.5, ratioY: 0.5 });
    },
    [onPointerTilt],
  );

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
  const { handlePointerMove, handlePointerLeave } = usePointerSpecularRim(
    sectionRef,
    cursorSpecularDisabled,
    props.externalPointer,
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

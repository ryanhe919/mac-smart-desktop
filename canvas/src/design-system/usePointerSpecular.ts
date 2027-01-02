// 封装玻璃卡片 M1 双层追光、DOMRect 缓存、离焦 240ms 平滑淡出及沙箱零重渲染指针通道 Hook。
import { type PointerEventHandler, type RefObject, useCallback, useEffect, useRef } from "react";
import { POINTER_SPECULAR_CONSTANTS } from "./constants";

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

/** 供外层宿主以零重渲染方式直推沙箱外部指针坐标的命令式回调函数类型。 */
export type ExternalPointerHandler = (pointer: ExternalPointerRelay) => void;

/** 指针跟随镜面高光 rAF 调度、DOMRect 缓存与离焦淡出清理状态容器。 */
interface PointerSpecularState {
  rafId: number | null;
  fadeTimerId: number | null;
  target: HTMLElement | null;
  position: PointerPosition | null;
  cachedRect: DOMRect | null;
}

/** 驱动玻璃卡片指针高光所需的三个事件处理器返回集合。 */
export interface PointerSpecularHandlers {
  handlePointerEnter: PointerEventHandler<HTMLElement>;
  handlePointerMove: PointerEventHandler<HTMLElement>;
  handlePointerLeave: PointerEventHandler<HTMLElement>;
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
  element.style.setProperty(
    POINTER_SPECULAR_CONSTANTS.PTR_OPACITY_VAR,
    POINTER_SPECULAR_CONSTANTS.PTR_OPACITY_HIDDEN,
  );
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
  element.style.setProperty(
    POINTER_SPECULAR_CONSTANTS.PTR_OPACITY_VAR,
    POINTER_SPECULAR_CONSTANTS.PTR_OPACITY_VISIBLE,
  );
  element.setAttribute(
    POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR,
    POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_VALUE,
  );
}

/** 读取已缓存或按需测量的玻璃卡片几何矩形，避免 60fps 指针帧重复触发布局重排。 */
function resolveCachedCardRect(element: HTMLElement, state: PointerSpecularState): DOMRect {
  if (state.cachedRect !== null) {
    return state.cachedRect;
  }
  const measured = element.getBoundingClientRect();
  if (measured.width > 0 && measured.height > 0) {
    state.cachedRect = measured;
  }
  return measured;
}

/** 计算并写入视口指针坐标对应的局部追光位置，返回归一化卡片比例供 M2 微倾使用。 */
function applyPointerSpecularPosition(
  element: HTMLElement,
  position: PointerPosition,
  state: PointerSpecularState,
): PointerTiltPayload {
  const rect = resolveCachedCardRect(element, state);
  const relX = position.x - rect.left;
  const relY = position.y - rect.top;
  applyRelativeSpecularCoords(element, relX, relY);
  const center = POINTER_SPECULAR_CONSTANTS.CENTER_RATIO;
  const ratioX = rect.width > 0 ? Math.min(1, Math.max(0, relX / rect.width)) : center;
  const ratioY = rect.height > 0 ? Math.min(1, Math.max(0, relY / rect.height)) : center;
  return { active: true, ratioX, ratioY };
}

/** 取消挂起的指针高光与淡出定时器、清空矩形缓存并立即清除全部指针变量。 */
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
  state.cachedRect = null;
}

/** 在动画帧回调中同步双层光标追光变量并通知内部内容层更新 M2 微距倾斜。 */
function flushPointerSpecularState(
  state: PointerSpecularState,
  onPointerTilt?: (payload: PointerTiltPayload) => void,
): void {
  state.rafId = null;
  const center = POINTER_SPECULAR_CONSTANTS.CENTER_RATIO;
  if (
    state.target === null ||
    state.position === null ||
    isPointerSpecularSuppressed(state.target)
  ) {
    purgePointerSpecularVars(state.target);
    state.cachedRect = null;
    onPointerTilt?.({ active: false, ratioX: center, ratioY: center });
    return;
  }
  clearFadeTimer(state);
  const tilt = applyPointerSpecularPosition(state.target, state.position, state);
  onPointerTilt?.(tilt);
}

/** 将单帧外部沙箱指针坐标直接应用至玻璃卡片追光变量并同步至微距倾斜回调。 */
function applyExternalPointerRelay(
  element: HTMLElement | null,
  state: PointerSpecularState,
  externalPointer: ExternalPointerRelay,
  disabled: boolean,
  onPointerTilt?: (payload: PointerTiltPayload) => void,
): void {
  if (element === null) {
    return;
  }
  const center = POINTER_SPECULAR_CONSTANTS.CENTER_RATIO;
  if (disabled || isPointerSpecularSuppressed(element) || !externalPointer.active) {
    fadeOutPointerSpecular(state, element);
    onPointerTilt?.({ active: false, ratioX: center, ratioY: center });
    return;
  }
  clearFadeTimer(state);
  applyRelativeSpecularCoords(element, externalPointer.rx ?? 0, externalPointer.ry ?? 0);
  onPointerTilt?.({
    active: true,
    ratioX: externalPointer.ratioX ?? center,
    ratioY: externalPointer.ratioY ?? center,
  });
}

/** 监听窗口缩放与任意滚动容器滚动事件并在布局变化时失效卡片矩形缓存。 */
function useCardRectInvalidation(
  stateRef: RefObject<PointerSpecularState>,
  disabled: boolean,
): void {
  useEffect(() => {
    if (disabled) {
      return undefined;
    }
    const invalidateRect = (): void => {
      stateRef.current.cachedRect = null;
    };
    window.addEventListener("resize", invalidateRect, { passive: true });
    window.addEventListener("scroll", invalidateRect, { passive: true, capture: true });
    return () => {
      window.removeEventListener("resize", invalidateRect);
      window.removeEventListener("scroll", invalidateRect, { capture: true });
    };
  }, [stateRef, disabled]);
}

/** 将沙箱 iframe 命令式与声明式透传指针坐标接入同一套 M1 追光与 M2 微倾管线。 */
function useExternalSandboxPointerRelay(
  sectionRef: RefObject<HTMLElement | null>,
  stateRef: RefObject<PointerSpecularState>,
  externalPointer: ExternalPointerRelay | null | undefined,
  externalPointerHandlerRef: RefObject<ExternalPointerHandler | null> | undefined,
  disabled: boolean,
  onPointerTilt?: (payload: PointerTiltPayload) => void,
): void {
  const disabledRef = useRef<boolean>(disabled);
  disabledRef.current = disabled;
  const onPointerTiltRef = useRef(onPointerTilt);
  onPointerTiltRef.current = onPointerTilt;

  useEffect(() => {
    if (externalPointerHandlerRef === undefined) {
      return undefined;
    }
    externalPointerHandlerRef.current = (pointer: ExternalPointerRelay): void => {
      applyExternalPointerRelay(
        sectionRef.current,
        stateRef.current,
        pointer,
        disabledRef.current,
        onPointerTiltRef.current,
      );
    };
    return () => {
      externalPointerHandlerRef.current = null;
    };
  }, [externalPointerHandlerRef, sectionRef, stateRef]);

  useEffect(() => {
    if (externalPointer === undefined || externalPointer === null) {
      return;
    }
    applyExternalPointerRelay(
      sectionRef.current,
      stateRef.current,
      externalPointer,
      disabled,
      onPointerTilt,
    );
  }, [sectionRef, stateRef, externalPointer, disabled, onPointerTilt]);
}

/** 构造玻璃卡片入焦缓存矩形、rAF 追光移动与离焦淡出三个指针事件处理器 Hook。 */
function usePointerEventHandlers(
  stateRef: RefObject<PointerSpecularState>,
  disabled: boolean,
  onPointerTilt?: (payload: PointerTiltPayload) => void,
): PointerSpecularHandlers {
  const handlePointerEnter: PointerEventHandler<HTMLElement> = useCallback(
    (event) => {
      const state = stateRef.current;
      if (disabled || isPointerSpecularSuppressed(event.currentTarget)) {
        state.cachedRect = null;
        return;
      }
      const measured = event.currentTarget.getBoundingClientRect();
      state.cachedRect = measured.width > 0 && measured.height > 0 ? measured : null;
    },
    [stateRef, disabled],
  );

  const handlePointerMove: PointerEventHandler<HTMLElement> = useCallback(
    (event) => {
      const state = stateRef.current;
      const center = POINTER_SPECULAR_CONSTANTS.CENTER_RATIO;
      if (disabled || isPointerSpecularSuppressed(event.currentTarget)) {
        resetPointerSpecularImmediate(state, event.currentTarget);
        onPointerTilt?.({ active: false, ratioX: center, ratioY: center });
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
    [stateRef, disabled, onPointerTilt],
  );

  const handlePointerLeave: PointerEventHandler<HTMLElement> = useCallback(
    (event) => {
      const center = POINTER_SPECULAR_CONSTANTS.CENTER_RATIO;
      fadeOutPointerSpecular(stateRef.current, event.currentTarget);
      stateRef.current.position = null;
      stateRef.current.cachedRect = null;
      onPointerTilt?.({ active: false, ratioX: center, ratioY: center });
    },
    [stateRef, onPointerTilt],
  );

  return { handlePointerEnter, handlePointerMove, handlePointerLeave };
}

/** 通过 rAF 合帧与矩形缓存更新 M1 双层光标追光、离焦平滑淡出及 M2 倾斜比例回调。 */
export function usePointerSpecularRim(
  sectionRef: RefObject<HTMLElement | null>,
  disabled: boolean,
  externalPointer: ExternalPointerRelay | null | undefined,
  externalPointerHandlerRef: RefObject<ExternalPointerHandler | null> | undefined,
  onPointerTilt?: (payload: PointerTiltPayload) => void,
): PointerSpecularHandlers {
  const stateRef = useRef<PointerSpecularState>({
    rafId: null,
    fadeTimerId: null,
    target: null,
    position: null,
    cachedRect: null,
  });

  useEffect(() => {
    const state = stateRef.current;
    const center = POINTER_SPECULAR_CONSTANTS.CENTER_RATIO;
    if (disabled) {
      resetPointerSpecularImmediate(state, sectionRef.current);
      onPointerTilt?.({ active: false, ratioX: center, ratioY: center });
    }
    return () => resetPointerSpecularImmediate(state, sectionRef.current);
  }, [disabled, sectionRef, onPointerTilt]);

  useCardRectInvalidation(stateRef, disabled);
  useExternalSandboxPointerRelay(
    sectionRef,
    stateRef,
    externalPointer,
    externalPointerHandlerRef,
    disabled,
    onPointerTilt,
  );
  return usePointerEventHandlers(stateRef, disabled, onPointerTilt);
}

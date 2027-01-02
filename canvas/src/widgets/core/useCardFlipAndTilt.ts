// 封装单卡片 M2 内部防穿帮微距 3D 倾斜、单卡合成层预算与 M6 360ms 正反面翻转状态机 Hook。
import type { PointerTiltPayload } from "@design-system/GlassSurface";
import { POINTER_SPECULAR_CONSTANTS } from "@design-system/constants";
import { PLUGIN_INSPECTOR_CONSTANTS } from "@features/plugin-inspector/constants";
import { type RefObject, useCallback, useEffect, useRef, useState } from "react";

/** M6 正反面翻转动画所处的阶段枚举类型。 */
export type CardFlipStage = "front" | "out" | "in" | "back";

/** 卡片翻转状态机返回值结构。 */
export interface CardFlipHandle {
  showBackFace: boolean;
  isFlipping: boolean;
  flipStage: CardFlipStage;
}

/** 卡片内部 M2 微距倾斜与单卡合成层预算管理返回值结构。 */
export interface CardTiltHandle {
  isActiveLayer: boolean;
  handlePointerTilt: (payload: PointerTiltPayload) => void;
}

/** 清理卡片翻转状态机尚未触发的两段动画定时器。 */
function clearFlipTimers(
  halfTimerRef: RefObject<number | null>,
  endTimerRef: RefObject<number | null>,
): void {
  if (halfTimerRef.current !== null) {
    window.clearTimeout(halfTimerRef.current);
    halfTimerRef.current = null;
  }
  if (endTimerRef.current !== null) {
    window.clearTimeout(endTimerRef.current);
    endTimerRef.current = null;
  }
}

/** 控制 M6 360ms 正反面 Fluid Flip 两段切换、快速双击折返防卡滞与减弱动效 120ms 淡切的状态机 Hook。 */
export function useCardFlipTransition(
  wantBackFace: boolean,
  reducedMotion: boolean,
  onSyncHitRegions: () => void,
): CardFlipHandle {
  const [showBackFace, setShowBackFace] = useState<boolean>(wantBackFace);
  const [flipStage, setFlipStage] = useState<CardFlipStage>(wantBackFace ? "back" : "front");
  const showBackFaceRef = useRef<boolean>(wantBackFace);
  showBackFaceRef.current = showBackFace;
  const halfTimerRef = useRef<number | null>(null);
  const endTimerRef = useRef<number | null>(null);
  const prevWantRef = useRef<boolean>(wantBackFace);

  useEffect(() => () => clearFlipTimers(halfTimerRef, endTimerRef), []);

  useEffect(() => {
    if (prevWantRef.current === wantBackFace) {
      return;
    }
    prevWantRef.current = wantBackFace;
    clearFlipTimers(halfTimerRef, endTimerRef);
    const halfMs = reducedMotion
      ? Math.round(PLUGIN_INSPECTOR_CONSTANTS.CARD_FLIP_REDUCED_MS / 2)
      : PLUGIN_INSPECTOR_CONSTANTS.CARD_FLIP_HALF_MS;
    const totalMs = reducedMotion
      ? PLUGIN_INSPECTOR_CONSTANTS.CARD_FLIP_REDUCED_MS
      : PLUGIN_INSPECTOR_CONSTANTS.CARD_FLIP_TOTAL_MS;
    if (showBackFaceRef.current === wantBackFace) {
      setFlipStage("in");
      onSyncHitRegions();
      endTimerRef.current = window.setTimeout(() => {
        endTimerRef.current = null;
        setFlipStage(wantBackFace ? "back" : "front");
        onSyncHitRegions();
      }, halfMs);
      return;
    }
    setFlipStage("out");
    onSyncHitRegions();
    halfTimerRef.current = window.setTimeout(() => {
      halfTimerRef.current = null;
      showBackFaceRef.current = wantBackFace;
      setShowBackFace(wantBackFace);
      setFlipStage("in");
    }, halfMs);
    endTimerRef.current = window.setTimeout(() => {
      endTimerRef.current = null;
      setFlipStage(wantBackFace ? "back" : "front");
      onSyncHitRegions();
    }, totalMs);
  }, [wantBackFace, reducedMotion, onSyncHitRegions]);

  return {
    showBackFace,
    isFlipping: flipStage === "out" || flipStage === "in",
    flipStage,
  };
}

/** 清除卡片内部内容层上的微距倾斜样式与激活标记。 */
function clearTiltStyles(element: HTMLDivElement | null): void {
  if (element === null) {
    return;
  }
  element.removeAttribute("data-tilt-active");
  element.style.removeProperty("--sd-tilt-rx");
  element.style.removeProperty("--sd-tilt-ry");
}

/** 将归一化指针坐标写入卡片内部内容层的微距倾斜属性。 */
function applyTiltStyles(element: HTMLDivElement, payload: PointerTiltPayload): void {
  const normX = (payload.ratioX - POINTER_SPECULAR_CONSTANTS.CENTER_RATIO) * 2;
  const normY = (payload.ratioY - POINTER_SPECULAR_CONSTANTS.CENTER_RATIO) * 2;
  const rx = (-normY * POINTER_SPECULAR_CONSTANTS.MAX_TILT_DEG).toFixed(2);
  const ry = (normX * POINTER_SPECULAR_CONSTANTS.MAX_TILT_DEG).toFixed(2);
  element.style.setProperty("--sd-tilt-rx", `${rx}deg`);
  element.style.setProperty("--sd-tilt-ry", `${ry}deg`);
  element.setAttribute("data-tilt-active", POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_VALUE);
}

/** 清理单个等待释放合成层预算的延时定时器。 */
function clearReleaseTimer(timerRef: RefObject<number | null>): void {
  if (timerRef.current !== null) {
    window.clearTimeout(timerRef.current);
    timerRef.current = null;
  }
}

/** 在合成层仍处于激活态时安排延迟复位倾斜与释放合成层预算。 */
function scheduleTiltReset(
  releaseTimerRef: RefObject<number | null>,
  isActiveLayerRef: RefObject<boolean>,
  resetTilt: () => void,
): void {
  clearReleaseTimer(releaseTimerRef);
  if (isActiveLayerRef.current) {
    releaseTimerRef.current = window.setTimeout(
      resetTilt,
      POINTER_SPECULAR_CONSTANTS.WILL_CHANGE_RELEASE_MS,
    );
  }
}

/** 驱动内部内容层 M2 防穿帮微距 3D 倾斜与交互后 300ms 释放合成层预算的 Hook。 */
export function useInternalMicroTilt(
  contentRef: RefObject<HTMLDivElement | null>,
  enabled: boolean,
): CardTiltHandle {
  const [isActiveLayer, setIsActiveLayer] = useState<boolean>(false);
  const isActiveLayerRef = useRef<boolean>(false);
  const releaseTimerRef = useRef<number | null>(null);

  const resetTilt = useCallback((): void => {
    clearTiltStyles(contentRef.current);
    clearReleaseTimer(releaseTimerRef);
    if (isActiveLayerRef.current) {
      isActiveLayerRef.current = false;
      setIsActiveLayer(false);
    }
  }, [contentRef]);

  useEffect(() => {
    if (!enabled) {
      resetTilt();
    }
  }, [enabled, resetTilt]);

  useEffect(() => () => clearReleaseTimer(releaseTimerRef), []);

  const handlePointerTilt = useCallback(
    (payload: PointerTiltPayload): void => {
      const el = contentRef.current;
      if (el === null || !enabled || !payload.active) {
        clearTiltStyles(el);
        scheduleTiltReset(releaseTimerRef, isActiveLayerRef, resetTilt);
        return;
      }
      clearReleaseTimer(releaseTimerRef);
      if (!isActiveLayerRef.current) {
        isActiveLayerRef.current = true;
        setIsActiveLayer(true);
      }
      applyTiltStyles(el, payload);
    },
    [contentRef, enabled, resetTilt],
  );

  return { isActiveLayer, handlePointerTilt };
}

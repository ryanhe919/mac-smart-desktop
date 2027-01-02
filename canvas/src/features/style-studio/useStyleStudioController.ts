// 封装样式工坊滑块 60fps 预览、250ms 防抖落盘、统一 closeWithFlush 结算与批量应用 Hook。
import type {
  WidgetAppearance,
  WidgetInstance,
  WidgetPickBackdropAssetParams,
  WidgetPickBackdropAssetResult,
  WidgetUpdateAppearanceParams,
  WidgetUpdateAppearanceResult,
} from "@bridge/types";
import { useCallback, useEffect, useRef, useState } from "react";
import { STYLE_STUDIO_CONSTANTS as C, STYLE_PRESET_CARDS } from "./constants";

/** 样式工坊交互控制器依赖集合。 */
export interface StyleStudioControllerDeps {
  readonly widget: WidgetInstance;
  readonly widgets: readonly WidgetInstance[];
  readonly isExiting?: boolean;
  readonly onSetPreview: (
    widgetId: string,
    appearance: WidgetAppearance | null,
    isBlurPreviewing?: boolean,
  ) => void;
  readonly onClearPreview: (widgetId: string) => void;
  readonly onUpdateAppearance: (
    params: WidgetUpdateAppearanceParams,
  ) => Promise<WidgetUpdateAppearanceResult | null>;
  readonly onPickBackdropAsset: (
    params: WidgetPickBackdropAssetParams,
  ) => Promise<WidgetPickBackdropAssetResult | null>;
  readonly onBatchApplied: (
    presetLabel: string,
    count: number,
    previousByWidgetId: Readonly<Record<string, WidgetAppearance | null>>,
  ) => void;
  readonly onNotifyToast: (message: string) => void;
  readonly onClose: () => void;
}

/** 提交外观更新并在 RPC 结算后清理预览态，失败时回退预览并弹出提示。 */
function dispatchAppearanceCommit(
  widgetId: string,
  appearance: WidgetAppearance | null,
  inFlightRef: { current: number },
  onUpdateAppearance: StyleStudioControllerDeps["onUpdateAppearance"],
  onClearPreview: StyleStudioControllerDeps["onClearPreview"],
  onNotifyToast: StyleStudioControllerDeps["onNotifyToast"],
): void {
  inFlightRef.current += 1;
  void onUpdateAppearance({ widgetId, appearance })
    .then((result) => {
      if (result === null) {
        onClearPreview(widgetId);
        onNotifyToast(C.UPDATE_FAILED_TOAST);
      }
    })
    .finally(() => {
      inFlightRef.current = Math.max(0, inFlightRef.current - 1);
      if (inFlightRef.current === 0) {
        onClearPreview(widgetId);
      }
    });
}

/** 维护防抖定时器引用、待落盘快照以及退场和卸载时的冲刷结算 Hook。 */
function useAppearanceCommitLifecycle(
  widgetId: string,
  isExiting: boolean,
  onClearPreview: StyleStudioControllerDeps["onClearPreview"],
  onUpdateAppearance: StyleStudioControllerDeps["onUpdateAppearance"],
  onNotifyToast: StyleStudioControllerDeps["onNotifyToast"],
) {
  const timerRef = useRef<number | null>(null);
  const pendingRef = useRef<WidgetAppearance | null | undefined>(undefined);
  const inFlightRef = useRef<number>(0);
  const widgetIdRef = useRef<string>(widgetId);
  widgetIdRef.current = widgetId;

  const cancelDebounce = useCallback((): void => {
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
  }, []);

  const flushAndSettlePreview = useCallback((): void => {
    cancelDebounce();
    const targetId = widgetIdRef.current;
    if (pendingRef.current !== undefined) {
      const next = pendingRef.current;
      pendingRef.current = undefined;
      dispatchAppearanceCommit(
        targetId,
        next,
        inFlightRef,
        onUpdateAppearance,
        onClearPreview,
        onNotifyToast,
      );
      return;
    }
    if (inFlightRef.current === 0) {
      onClearPreview(targetId);
    }
  }, [cancelDebounce, onUpdateAppearance, onClearPreview, onNotifyToast]);

  useEffect(() => {
    if (isExiting) {
      flushAndSettlePreview();
    }
  }, [isExiting, flushAndSettlePreview]);
  useEffect(() => () => flushAndSettlePreview(), [flushAndSettlePreview]);
  return { timerRef, pendingRef, inFlightRef, cancelDebounce, flushAndSettlePreview };
}

/** 构造防抖落盘、统一退场冲刷与无闪回预览清理调度句柄 Hook。 */
function useDebouncedAppearanceCommit(
  widgetId: string,
  isExiting: boolean,
  onSetPreview: StyleStudioControllerDeps["onSetPreview"],
  onClearPreview: StyleStudioControllerDeps["onClearPreview"],
  onUpdateAppearance: StyleStudioControllerDeps["onUpdateAppearance"],
  onNotifyToast: StyleStudioControllerDeps["onNotifyToast"],
) {
  const lifecycle = useAppearanceCommitLifecycle(
    widgetId,
    isExiting,
    onClearPreview,
    onUpdateAppearance,
    onNotifyToast,
  );
  const { timerRef, pendingRef, inFlightRef, cancelDebounce, flushAndSettlePreview } = lifecycle;
  const commitNow = useCallback(
    (next: WidgetAppearance | null): void =>
      dispatchAppearanceCommit(
        widgetId,
        next,
        inFlightRef,
        onUpdateAppearance,
        onClearPreview,
        onNotifyToast,
      ),
    [widgetId, inFlightRef, onUpdateAppearance, onClearPreview, onNotifyToast],
  );
  const handlePreviewSlider = useCallback(
    (next: WidgetAppearance, isBlurPreviewing: boolean): void => {
      onSetPreview(widgetId, next, isBlurPreviewing);
      pendingRef.current = next;
      cancelDebounce();
      timerRef.current = window.setTimeout(() => {
        timerRef.current = null;
        const committed = pendingRef.current;
        pendingRef.current = undefined;
        if (committed !== undefined) {
          commitNow(committed);
        }
      }, C.SLIDER_DEBOUNCE_MS);
    },
    [widgetId, onSetPreview, cancelDebounce, timerRef, pendingRef, commitNow],
  );
  const handleCommitChange = useCallback(
    (next: WidgetAppearance | null): void => {
      cancelDebounce();
      pendingRef.current = undefined;
      onSetPreview(widgetId, next, false);
      commitNow(next);
    },
    [widgetId, onSetPreview, cancelDebounce, pendingRef, commitNow],
  );
  return { handlePreviewSlider, handleCommitChange, flushAndSettlePreview };
}

/** 构造本地选图与一句话 AI 生成氛围图异步调用及加载态控制 Hook。 */
function useBackdropPickActions(
  widgetId: string,
  onPickBackdropAsset: StyleStudioControllerDeps["onPickBackdropAsset"],
) {
  const [isPickingFile, setIsPickingFile] = useState<boolean>(false);
  const [isGeneratingAi, setIsGeneratingAi] = useState<boolean>(false);

  const handlePickLocalFile = useCallback(
    async (blurRadiusPx: number): Promise<void> => {
      setIsPickingFile(true);
      try {
        await onPickBackdropAsset({ widgetId, mode: "file_picker", blurRadiusPx });
      } finally {
        setIsPickingFile(false);
      }
    },
    [widgetId, onPickBackdropAsset],
  );

  const handleGenerateAiBackdrop = useCallback(
    async (prompt: string, blurRadiusPx: number): Promise<void> => {
      setIsGeneratingAi(true);
      try {
        await onPickBackdropAsset({ widgetId, mode: "ai_generate", prompt, blurRadiusPx });
      } finally {
        setIsGeneratingAi(false);
      }
    },
    [widgetId, onPickBackdropAsset],
  );

  return { isPickingFile, isGeneratingAi, handlePickLocalFile, handleGenerateAiBackdrop };
}

/** 构造批量应用至全部小组件与设为默认样式两项持久落盘动作 Hook。 */
function useStyleStudioBatchActions(
  deps: StyleStudioControllerDeps,
  currentAppearance: WidgetAppearance,
  resolvedPresetId: string,
) {
  const { widget, widgets, onUpdateAppearance, onBatchApplied, onNotifyToast } = deps;
  const handleApplyAll = useCallback((): void => {
    const previousMap: Record<string, WidgetAppearance | null> = {};
    for (const item of widgets) {
      previousMap[item.id] = item.appearance ?? null;
    }
    const presetMeta = STYLE_PRESET_CARDS.find((card) => card.id === resolvedPresetId);
    void onUpdateAppearance({
      widgetId: widget.id,
      appearance: currentAppearance,
      applyToAll: true,
    }).then((res) => {
      if (res !== null) {
        onBatchApplied(presetMeta?.label ?? resolvedPresetId, widgets.length, previousMap);
      } else {
        onNotifyToast(C.UPDATE_FAILED_TOAST);
      }
    });
  }, [
    widget.id,
    widgets,
    currentAppearance,
    resolvedPresetId,
    onUpdateAppearance,
    onBatchApplied,
    onNotifyToast,
  ]);
  const handleSetDefault = useCallback((): void => {
    void onUpdateAppearance({
      widgetId: widget.id,
      appearance: currentAppearance,
      setAsDefault: true,
    }).then((res) => {
      onNotifyToast(res !== null ? C.APPLIED_DEFAULT_TOAST : C.UPDATE_FAILED_TOAST);
    });
  }, [widget.id, currentAppearance, onUpdateAppearance, onNotifyToast]);
  return { handleApplyAll, handleSetDefault };
}

/** 聚合样式工坊全部预览、落盘、选图、批量应用、设为默认与统一 closeWithFlush 逻辑 Hook。 */
export function useStyleStudioController(
  deps: StyleStudioControllerDeps,
  currentAppearance: WidgetAppearance,
  resolvedPresetId: string,
) {
  const commit = useDebouncedAppearanceCommit(
    deps.widget.id,
    deps.isExiting === true,
    deps.onSetPreview,
    deps.onClearPreview,
    deps.onUpdateAppearance,
    deps.onNotifyToast,
  );
  const pick = useBackdropPickActions(deps.widget.id, deps.onPickBackdropAsset);
  const batch = useStyleStudioBatchActions(deps, currentAppearance, resolvedPresetId);
  const handleCloseWithFlush = useCallback((): void => {
    commit.flushAndSettlePreview();
    deps.onClose();
  }, [commit.flushAndSettlePreview, deps.onClose]);
  return { ...commit, ...pick, ...batch, handleDone: handleCloseWithFlush };
}

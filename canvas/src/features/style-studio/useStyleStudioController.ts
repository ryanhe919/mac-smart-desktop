// 封装样式工坊滑块 60fps 预览、250ms 防抖持久化落盘、选图/AI 生图与批量应用动作 Hook。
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

/** 构造防抖落盘与瞬态预览调度句柄，组件切换或关闭时自动冲刷未落盘更改。 */
function useDebouncedAppearanceCommit(
  widgetId: string,
  onSetPreview: StyleStudioControllerDeps["onSetPreview"],
  onUpdateAppearance: StyleStudioControllerDeps["onUpdateAppearance"],
) {
  const timerRef = useRef<number | null>(null);
  const pendingRef = useRef<WidgetAppearance | null | undefined>(undefined);
  const widgetIdRef = useRef<string>(widgetId);
  widgetIdRef.current = widgetId;

  const cancelDebounce = useCallback((): void => {
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
  }, []);

  const flushPendingCommit = useCallback((): void => {
    cancelDebounce();
    if (pendingRef.current !== undefined) {
      const next = pendingRef.current;
      pendingRef.current = undefined;
      void onUpdateAppearance({ widgetId: widgetIdRef.current, appearance: next });
    }
  }, [cancelDebounce, onUpdateAppearance]);

  useEffect(() => () => flushPendingCommit(), [flushPendingCommit]);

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
          void onUpdateAppearance({ widgetId, appearance: committed });
        }
      }, C.SLIDER_DEBOUNCE_MS);
    },
    [widgetId, onSetPreview, onUpdateAppearance, cancelDebounce],
  );

  const handleCommitChange = useCallback(
    (next: WidgetAppearance | null): void => {
      cancelDebounce();
      pendingRef.current = undefined;
      onSetPreview(widgetId, next, false);
      void onUpdateAppearance({ widgetId, appearance: next });
    },
    [widgetId, onSetPreview, onUpdateAppearance, cancelDebounce],
  );

  return { handlePreviewSlider, handleCommitChange, flushPendingCommit };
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

/** 聚合样式工坊全部预览、落盘、选图、批量应用、设为默认与关闭逻辑 Hook。 */
export function useStyleStudioController(
  deps: StyleStudioControllerDeps,
  currentAppearance: WidgetAppearance,
  resolvedPresetId: string,
) {
  const { widget, widgets, onUpdateAppearance, onBatchApplied, onNotifyToast } = deps;
  const commit = useDebouncedAppearanceCommit(widget.id, deps.onSetPreview, onUpdateAppearance);
  const pick = useBackdropPickActions(widget.id, deps.onPickBackdropAsset);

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
      }
    });
  }, [widget.id, widgets, currentAppearance, resolvedPresetId, onUpdateAppearance, onBatchApplied]);

  const handleSetDefault = useCallback((): void => {
    void onUpdateAppearance({
      widgetId: widget.id,
      appearance: currentAppearance,
      setAsDefault: true,
    }).then((res) => {
      if (res !== null) {
        onNotifyToast(C.APPLIED_DEFAULT_TOAST);
      }
    });
  }, [widget.id, currentAppearance, onUpdateAppearance, onNotifyToast]);

  const handleDone = useCallback((): void => {
    commit.flushPendingCommit();
    deps.onClearPreview(widget.id);
    deps.onClose();
  }, [commit.flushPendingCommit, deps.onClearPreview, deps.onClose, widget.id]);

  return { ...commit, ...pick, handleApplyAll, handleSetDefault, handleDone };
}

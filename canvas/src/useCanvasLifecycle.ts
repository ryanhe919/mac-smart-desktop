// 封装桌面画布的错误上报挂载、Escape 快捷键退出、Mock 视觉预设同步与自动消失轻提示生命周期 Hook。
import { BRIDGE_CONSTANTS } from "@bridge/constants";
import { type CanvasLogReporter, installCanvasErrorReporting } from "@bridge/errorReporting";
import type {
  MockBridgeControls,
  PlannerStatusPayload,
  RustPluginSummary,
  StateSnapshot,
  WidgetAppearance,
  WidgetInstance,
  WindowMode,
} from "@bridge/types";
import { STYLE_STUDIO_CONSTANTS, type StyleStudioTab } from "@features/style-studio/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import type { AppearancePreviewEntry } from "@store/appearanceMutations";
import type { AssistantThreadMessage } from "@store/assistantState";
import type { DesktopStateHandle } from "@store/useDesktopState";
import { WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import { readImageFileAsBase64 } from "@widgets/core/useWidgetImageDrop";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { CANVAS_CONSTANTS, type VisualPresetConfig } from "./constants";
import type { Stage4CanvasOverlaysHandle } from "./useStage4CanvasOverlays";

/** Escape 快捷键九级分层退出状态与回调配置（Level 0 输入法/原生下拉由事件守卫优先放行）。 */
export interface CanvasEscapeConfig {
  hasOpenMenu: boolean;
  isStyleStudioOpen: boolean;
  isPluginOverlayOpen?: boolean;
  isDrawerOpen: boolean;
  isAssistantThreadOpen: boolean;
  isPromptTweakOpen: boolean;
  isEditMode: boolean;
  isHudMode: boolean;
  closeMenu: () => void;
  closeStyleStudio: () => void;
  closePluginOverlays?: () => void;
  closeDrawer: () => void;
  collapseAssistant: () => void;
  closePromptTweak: () => void;
  exitEditMode: () => void;
  dismissHUD: () => Promise<void>;
}

/** 底部轻提示可选内联快捷动作按钮定义。 */
export interface ToastActionConfig {
  readonly label: string;
  readonly onAction: () => void;
}

/** 底部轻提示文案与可选快捷动作组合结构。 */
export interface FloatingToastPayload {
  readonly message: string;
  readonly action?: ToastActionConfig;
}

/** 判断当前按键事件是否应由 Level 0 输入法组合框、原生下拉控件或已消费监听器优先处理。 */
function isEscapeInterceptedByLevel0(event: KeyboardEvent): boolean {
  if (
    event.isComposing ||
    event.keyCode === CANVAS_CONSTANTS.IME_COMPOSING_KEY_CODE ||
    event.defaultPrevented
  ) {
    return true;
  }
  return event.target instanceof HTMLSelectElement;
}

/** 按 Level 1–8 九级退出优先级分派一次 Escape 快捷键关闭动作。 */
function dispatchCanvasEscape(current: CanvasEscapeConfig): void {
  if (current.hasOpenMenu) {
    current.closeMenu();
  } else if (current.isStyleStudioOpen) {
    current.closeStyleStudio();
  } else if (current.isPluginOverlayOpen === true && current.closePluginOverlays !== undefined) {
    current.closePluginOverlays();
  } else if (current.isDrawerOpen) {
    current.closeDrawer();
  } else if (current.isAssistantThreadOpen) {
    current.collapseAssistant();
  } else if (current.isPromptTweakOpen) {
    current.closePromptTweak();
  } else if (current.isEditMode) {
    current.exitEditMode();
  } else if (current.isHudMode) {
    void current.dismissHUD();
  }
}

/** 在画布挂载生命周期内安装全局错误与日志桥接上报并在卸载时自动清理。 */
export function useCanvasErrorReporting(bridge: CanvasLogReporter): void {
  useEffect(() => installCanvasErrorReporting(bridge), [bridge]);
}

/** 统一监听 Escape 键并按 9 级优先级（IME/select→菜单→样式工坊→插件浮层→抽屉→对话流→微调→编辑→HUD）退出。 */
export function useCanvasEscapeKey(config: CanvasEscapeConfig): void {
  const latestRef = useRef(config);
  latestRef.current = config;
  const active =
    config.hasOpenMenu ||
    config.isStyleStudioOpen ||
    config.isPluginOverlayOpen === true ||
    config.isDrawerOpen ||
    config.isAssistantThreadOpen ||
    config.isPromptTweakOpen ||
    config.isEditMode ||
    config.isHudMode;

  useEffect(() => {
    if (!active) {
      return undefined;
    }
    const handleKeyDown = (event: KeyboardEvent): void => {
      if (event.key !== CANVAS_CONSTANTS.HUD_DISMISS_KEY || isEscapeInterceptedByLevel0(event)) {
        return;
      }
      dispatchCanvasEscape(latestRef.current);
    };
    window.addEventListener("keydown", handleKeyDown);
    return () => window.removeEventListener("keydown", handleKeyDown);
  }, [active]);
}

/** 在浏览器 Mock 视觉验收模式下应用 URL 预设主题参数一次的辅助 Hook。 */
export function useMockVisualPresetSync(
  preset: VisualPresetConfig | null,
  hasSnapshot: boolean,
  mockControls?: MockBridgeControls,
): void {
  const appliedRef = useRef<boolean>(false);
  useEffect(() => {
    if (appliedRef.current || preset === null || !hasSnapshot || mockControls === undefined) {
      return;
    }
    appliedRef.current = true;
    mockControls.setTheme(preset.theme);
  }, [preset, hasSnapshot, mockControls]);
}

/** 管理定时自动消失的底部轻提示文案与可选内联撤销按钮的辅助 Hook。 */
export function useAutoDismissToast(): {
  toastPayload: FloatingToastPayload | null;
  showToast: (message: string, action?: ToastActionConfig, durationMs?: number) => void;
  dismissToast: () => void;
} {
  const [toastPayload, setToastPayload] = useState<FloatingToastPayload | null>(null);
  const timerRef = useRef<number | null>(null);

  useEffect(() => {
    return () => {
      if (timerRef.current !== null) {
        window.clearTimeout(timerRef.current);
      }
    };
  }, []);

  const dismissToast = useCallback((): void => {
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    setToastPayload(null);
  }, []);

  const showToast = useCallback(
    (message: string, action?: ToastActionConfig, durationMs?: number): void => {
      setToastPayload(action === undefined ? { message } : { message, action });
      if (timerRef.current !== null) {
        window.clearTimeout(timerRef.current);
      }
      timerRef.current = window.setTimeout(() => {
        timerRef.current = null;
        setToastPayload(null);
      }, durationMs ?? LAYOUT_CONSTANTS.DRAG_AUTO_LOCK_TOAST_MS);
    },
    [],
  );

  return { toastPayload, showToast, dismissToast };
}

/** 构造画布点击穿透热区重采样指纹所需的窄化状态字段集合。 */
export interface CanvasSyncKeyFields {
  readonly windowMode: WindowMode;
  readonly widgets: readonly WidgetInstance[];
  readonly archivedCount: number;
  readonly plugins: readonly RustPluginSummary[];
  readonly plannerState: PlannerStatusPayload["state"];
  readonly plannerMessage: string | null;
  readonly reducedTransparency: boolean;
  readonly isEditMode: boolean;
  readonly isDrawerOpen: boolean;
  readonly hasOpenMenu: boolean;
  readonly styleStudioWidgetId: string | null;
  readonly hasUndoToastAction: boolean;
  readonly extraOverlayKey: string;
  readonly tweakTargetWidgetId: string | null;
  readonly isSubmittingPrompt: boolean;
  readonly isAssistantExpanded: boolean;
  readonly isAssistantBusy: boolean;
  readonly assistantMessages: readonly AssistantThreadMessage[];
  readonly liveToolProgressCount: number;
  readonly liveStepsCount: number;
  readonly hasAssistantError: boolean;
  readonly hasPromptError: boolean;
  readonly previewAppearances: Readonly<Record<string, AppearancePreviewEntry>>;
}

/** 序列化活跃小组件列表的几何、锁定与外观结构指纹。 */
function formatWidgetsSyncKey(widgets: readonly WidgetInstance[]): string {
  return widgets
    .map(
      (item) =>
        `${item.id}:${item.grid.x},${item.grid.y},${item.grid.w},${item.grid.h}:${item.locked}:${item.appearance?.preset ?? ""}:${item.appearance?.cornerStyle ?? ""}:${item.appearance?.accentOverride ?? ""}:${item.appearance?.backdrop?.kind ?? ""}:${item.appearance?.backdrop?.image?.opacity ?? ""}`,
    )
    .join("|");
}

/** 序列化瞬态外观预览映射表的结构指纹。 */
function formatPreviewSyncKey(
  previewAppearances: Readonly<Record<string, AppearancePreviewEntry>>,
): string {
  return Object.entries(previewAppearances)
    .map(
      ([id, entry]) =>
        `${id}:${entry.appearance?.preset ?? ""}:${entry.appearance?.cornerStyle ?? ""}:${entry.appearance?.backdrop?.image?.opacity ?? ""}`,
    )
    .join(",");
}

/** 序列化活跃快照中影响交互热区几何的窄化字段结构指纹，避免时钟信号触发重算。 */
function useSnapshotSyncKey(snapshot: StateSnapshot | null): string | null {
  const windowMode = snapshot?.windowMode;
  const widgets = snapshot?.widgets;
  const archivedCount = snapshot?.archivedWidgets.length;
  const plugins = snapshot?.plugins;
  const plannerState = snapshot?.plannerStatus.state;
  const plannerMessage = snapshot?.plannerStatus.message ?? null;
  const reducedTransparency = snapshot?.theme.reducedTransparency;

  return useMemo(() => {
    if (
      windowMode === undefined ||
      widgets === undefined ||
      archivedCount === undefined ||
      plugins === undefined ||
      plannerState === undefined ||
      reducedTransparency === undefined
    ) {
      return null;
    }
    const pluginKey = plugins.map((p) => `${p.id}:${p.status}:${p.enabled}`).join(",");
    return `${windowMode}|${plannerState}|${plannerMessage ?? ""}|${archivedCount}|${formatWidgetsSyncKey(widgets)}|${pluginKey}|${reducedTransparency}`;
  }, [
    windowMode,
    widgets,
    archivedCount,
    plugins,
    plannerState,
    plannerMessage,
    reducedTransparency,
  ]);
}

/** 序列化对话流与预览条中影响交互热区几何的窄化状态指纹。 */
function useAssistantAndPreviewSyncKey(state: DesktopStateHandle): string {
  const {
    isSubmittingPrompt,
    isAssistantExpanded,
    isAssistantBusy,
    assistantMessages,
    previewAppearances,
  } = state;
  const liveToolCount = state.liveToolProgress.length;
  const liveStepsCount = state.liveSteps.length;
  const hasAssistantError = state.assistantErrorMessage !== null;
  const hasPromptError = state.promptErrorMessage !== null;

  return useMemo(() => {
    const confirmKey = assistantMessages
      .map((msg) => `${msg.confirmationResolution ?? ""}:${msg.isUndone === true ? 1 : 0}`)
      .join(",");
    return `${isSubmittingPrompt}|${isAssistantExpanded}|${isAssistantBusy}|${assistantMessages.length}|${liveToolCount}|${liveStepsCount}|${confirmKey}|${hasAssistantError}|${hasPromptError}|${formatPreviewSyncKey(previewAppearances)}`;
  }, [
    isSubmittingPrompt,
    isAssistantExpanded,
    isAssistantBusy,
    assistantMessages,
    liveToolCount,
    liveStepsCount,
    hasAssistantError,
    hasPromptError,
    previewAppearances,
  ]);
}

/** 根据窄化快照、样式工坊、悬浮对话流与交互层状态计算驱动点击穿透热区重采样的结构指纹键。 */
export function buildCanvasSyncKey(fields: CanvasSyncKeyFields | null): string {
  if (fields === null) {
    return "empty";
  }
  const assistantConfirmKey = fields.assistantMessages
    .map((msg) => `${msg.confirmationResolution ?? ""}:${msg.isUndone === true ? 1 : 0}`)
    .join(",");
  const pluginKey = fields.plugins
    .map((plugin) => `${plugin.id}:${plugin.status}:${plugin.enabled}`)
    .join(",");
  return `${fields.windowMode}|${fields.isEditMode}|${fields.isDrawerOpen}|${fields.hasOpenMenu}|${fields.styleStudioWidgetId ?? ""}|${fields.hasUndoToastAction}|${fields.extraOverlayKey}|${fields.tweakTargetWidgetId ?? ""}|${fields.isSubmittingPrompt}|${fields.isAssistantExpanded}|${fields.isAssistantBusy}|${fields.assistantMessages.length}|${fields.liveToolProgressCount}|${fields.liveStepsCount}|${assistantConfirmKey}|${fields.hasAssistantError}|${fields.plannerState}|${fields.plannerMessage ?? ""}|${fields.hasPromptError}|${fields.archivedCount}|${formatWidgetsSyncKey(fields.widgets)}|${formatPreviewSyncKey(fields.previewAppearances)}|${pluginKey}|${fields.reducedTransparency}`;
}

/** 仅按窄化原生字段与引用依赖记忆化热区结构指纹，避免 1s 时钟信号触发无效重算。 */
export function useCanvasSyncKey(
  state: DesktopStateHandle,
  hasOpenMenu: boolean,
  styleStudioWidgetId: string | null,
  hasUndoToastAction: boolean,
  stage4: Pick<
    Stage4CanvasOverlaysHandle,
    "flippedWidgetId" | "pluginInspectorState" | "pluginReviewState" | "collapsedWidgetIds"
  >,
): string {
  const { flippedWidgetId, collapsedWidgetIds } = stage4;
  const pluginInspectorWidgetId = stage4.pluginInspectorState?.widgetId ?? "";
  const pluginReviewWidgetId = stage4.pluginReviewState?.widgetId ?? "";
  const extraOverlayKey = useMemo(
    () =>
      `${flippedWidgetId ?? ""}:${pluginInspectorWidgetId}:${pluginReviewWidgetId}:${[...collapsedWidgetIds].sort().join(",")}`,
    [flippedWidgetId, pluginInspectorWidgetId, pluginReviewWidgetId, collapsedWidgetIds],
  );
  const snapshotKey = useSnapshotSyncKey(state.snapshot);
  const assistantKey = useAssistantAndPreviewSyncKey(state);
  const { isEditMode, isDrawerOpen, tweakTargetWidgetId } = state;

  return useMemo(() => {
    if (snapshotKey === null) {
      return "empty";
    }
    return `${snapshotKey}|${isEditMode}|${isDrawerOpen}|${hasOpenMenu}|${styleStudioWidgetId ?? ""}|${hasUndoToastAction}|${extraOverlayKey}|${tweakTargetWidgetId ?? ""}|${assistantKey}`;
  }, [
    snapshotKey,
    isEditMode,
    isDrawerOpen,
    hasOpenMenu,
    styleStudioWidgetId,
    hasUndoToastAction,
    extraOverlayKey,
    tweakTargetWidgetId,
    assistantKey,
  ]);
}

/** 处理拖入单张本地图片并转换为预烘焙卡片背景图资产的异步动作。 */
async function applyDroppedBackdropFile(
  widgetId: string,
  file: File,
  pickBackdropAsset: DesktopStateHandle["pickBackdropAsset"],
  openStyleStudio: (widgetId: string, tab: StyleStudioTab) => void,
  showToast: ReturnType<typeof useAutoDismissToast>["showToast"],
): Promise<void> {
  if (file.size > BRIDGE_CONSTANTS.MAX_INLINE_IMAGE_BYTES) {
    showToast(WIDGET_CORE_CONSTANTS.DROP_IMAGE_TOO_LARGE_TOAST);
    return;
  }
  const imageDataBase64 = await readImageFileAsBase64(file);
  if (imageDataBase64 === null || imageDataBase64.length === 0) {
    showToast(WIDGET_CORE_CONSTANTS.DROP_IMAGE_FAILED_TOAST);
    return;
  }
  const result = await pickBackdropAsset({
    widgetId,
    mode: "inline_data",
    imageDataBase64,
    fileName: file.name,
  });
  if (result === null) {
    showToast(WIDGET_CORE_CONSTANTS.DROP_IMAGE_FAILED_TOAST);
    return;
  }
  if (!result.cancelled) {
    showToast(WIDGET_CORE_CONSTANTS.DROP_IMAGE_APPLIED_TOAST);
    openStyleStudio(widgetId, "backdrop");
  }
}

/** 构造画布根组件使用的拖图设背景、批量换装撤销提示与单卡方案导出三项回调。 */
export function useAppCanvasActions(
  state: DesktopStateHandle,
  openStyleStudio: (widgetId: string, tab: StyleStudioTab) => void,
  showToast: ReturnType<typeof useAutoDismissToast>["showToast"],
) {
  const handleDropBackdropImage = useCallback(
    (widgetId: string, file: File): void => {
      void applyDroppedBackdropFile(
        widgetId,
        file,
        state.pickBackdropAsset,
        openStyleStudio,
        showToast,
      );
    },
    [state.pickBackdropAsset, openStyleStudio, showToast],
  );
  const handleBatchApplied = useCallback(
    (
      presetLabel: string,
      count: number,
      previousByWidgetId: Readonly<Record<string, WidgetAppearance | null>>,
    ): void => {
      showToast(
        `${STYLE_STUDIO_CONSTANTS.BATCH_APPLIED_TOAST_PREFIX}${presetLabel}${STYLE_STUDIO_CONSTANTS.BATCH_APPLIED_TOAST_MIDDLE}${count}${STYLE_STUDIO_CONSTANTS.BATCH_APPLIED_TOAST_SUFFIX}`,
        {
          label: STYLE_STUDIO_CONSTANTS.UNDO_BUTTON_LABEL,
          onAction: () => {
            void state.restoreBatchAppearances(previousByWidgetId).then(() => {
              showToast(STYLE_STUDIO_CONSTANTS.UNDO_RESTORED_TOAST);
            });
          },
        },
        STYLE_STUDIO_CONSTANTS.UNDO_TOAST_DURATION_MS,
      );
    },
    [showToast, state.restoreBatchAppearances],
  );
  const handleExportWidget = useCallback(
    (widgetId: string): void => {
      const notifyOpened =
        state.bridgeMode === "mock"
          ? () => showToast(CANVAS_CONSTANTS.PRESET_EXPORT_OPENED_TOAST)
          : undefined;
      void state.exportWidgetPreset(widgetId, notifyOpened);
    },
    [state.exportWidgetPreset, state.bridgeMode, showToast],
  );
  return { handleDropBackdropImage, handleBatchApplied, handleExportWidget };
}

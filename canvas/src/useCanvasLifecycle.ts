// 封装桌面画布的错误上报挂载、Escape 快捷键退出、Mock 视觉预设同步与自动消失轻提示生命周期 Hook。
import { type CanvasLogReporter, installCanvasErrorReporting } from "@bridge/errorReporting";
import type { MockBridgeControls, StateSnapshot } from "@bridge/types";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import type { DesktopStateHandle } from "@store/useDesktopState";
import { useCallback, useEffect, useRef, useState } from "react";
import { CANVAS_CONSTANTS, type VisualPresetConfig } from "./constants";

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

/** 根据当前快照、样式工坊、悬浮对话流与交互层状态计算驱动点击穿透热区重采样的结构指纹键。 */
export function buildCanvasSyncKey(
  state: DesktopStateHandle,
  hasOpenMenu: boolean,
  styleStudioWidgetId: string | null,
  hasUndoToastAction: boolean,
  extraOverlayKey = "",
): string {
  const snapshot: StateSnapshot | null = state.snapshot;
  if (snapshot === null) {
    return "empty";
  }
  const widgetKey = snapshot.widgets
    .map(
      (item) =>
        `${item.id}:${item.grid.x},${item.grid.y},${item.grid.w},${item.grid.h}:${item.locked}:${item.appearance?.preset ?? ""}:${item.appearance?.cornerStyle ?? ""}:${item.appearance?.accentOverride ?? ""}:${item.appearance?.backdrop?.kind ?? ""}:${item.appearance?.backdrop?.image?.opacity ?? ""}`,
    )
    .join("|");
  const previewKey = Object.entries(state.previewAppearances)
    .map(
      ([id, entry]) =>
        `${id}:${entry.appearance?.preset ?? ""}:${entry.appearance?.cornerStyle ?? ""}:${entry.appearance?.backdrop?.image?.opacity ?? ""}`,
    )
    .join(",");
  const assistantConfirmKey = state.assistantMessages
    .map((msg) => `${msg.confirmationResolution ?? ""}:${msg.isUndone === true ? 1 : 0}`)
    .join(",");
  const pluginKey = snapshot.plugins
    .map((plugin) => `${plugin.id}:${plugin.status}:${plugin.enabled}`)
    .join(",");
  return `${snapshot.windowMode}|${state.isEditMode}|${state.isDrawerOpen}|${hasOpenMenu}|${styleStudioWidgetId ?? ""}|${hasUndoToastAction}|${extraOverlayKey}|${state.tweakTargetWidgetId ?? ""}|${state.isSubmittingPrompt}|${state.isAssistantExpanded}|${state.isAssistantBusy}|${state.assistantMessages.length}|${state.liveToolProgress.length}|${state.liveSteps.length}|${assistantConfirmKey}|${state.assistantErrorMessage !== null}|${snapshot.plannerStatus.state}|${snapshot.plannerStatus.message ?? ""}|${state.promptErrorMessage !== null}|${snapshot.archivedWidgets.length}|${widgetKey}|${previewKey}|${pluginKey}|${snapshot.theme.reducedTransparency}`;
}

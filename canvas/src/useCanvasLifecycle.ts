// 封装桌面画布的六级 Escape 快捷键退出、Mock 视觉预设同步与自动消失轻提示生命周期 Hook。
import type { MockBridgeControls } from "@bridge/types";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useCallback, useEffect, useRef, useState } from "react";
import { CANVAS_CONSTANTS, type VisualPresetConfig } from "./constants";

/** Escape 快捷键六级分层退出状态与回调配置。 */
export interface CanvasEscapeConfig {
  hasOpenMenu: boolean;
  isDrawerOpen: boolean;
  isAssistantThreadOpen: boolean;
  isPromptTweakOpen: boolean;
  isEditMode: boolean;
  isHudMode: boolean;
  closeMenu: () => void;
  closeDrawer: () => void;
  collapseAssistant: () => void;
  closePromptTweak: () => void;
  exitEditMode: () => void;
  dismissHUD: () => Promise<void>;
}

/** 按六级优先级分派一次 Escape 快捷键退出动作。 */
function dispatchCanvasEscape(current: CanvasEscapeConfig): void {
  if (current.hasOpenMenu) {
    current.closeMenu();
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

/** 统一监听 Escape 键并按右键菜单、历史抽屉、悬浮对话流、微调输入条、编辑模式、HUD 六级顺序依次退出。 */
export function useCanvasEscapeKey(config: CanvasEscapeConfig): void {
  const latestRef = useRef(config);
  latestRef.current = config;
  const active =
    config.hasOpenMenu ||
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
      if (event.key === CANVAS_CONSTANTS.HUD_DISMISS_KEY) {
        dispatchCanvasEscape(latestRef.current);
      }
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

/** 管理定时自动消失的底部轻提示文案状态的辅助 Hook。 */
export function useAutoDismissToast(): {
  toastMessage: string | null;
  showToast: (message: string) => void;
} {
  const [toastMessage, setToastMessage] = useState<string | null>(null);
  const timerRef = useRef<number | null>(null);

  useEffect(() => {
    return () => {
      if (timerRef.current !== null) {
        window.clearTimeout(timerRef.current);
      }
    };
  }, []);

  const showToast = useCallback((message: string): void => {
    setToastMessage(message);
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
    }
    timerRef.current = window.setTimeout(() => {
      timerRef.current = null;
      setToastMessage(null);
    }, LAYOUT_CONSTANTS.DRAG_AUTO_LOCK_TOAST_MS);
  }, []);

  return { toastMessage, showToast };
}

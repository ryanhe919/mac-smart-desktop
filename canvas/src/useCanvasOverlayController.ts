// 统一编排画布编辑模式、样式工坊、插件参数浮层、安全审查、历史抽屉与八级 Escape 退出逻辑。
import type { GridRect } from "@bridge/types";
import type { OpenStyleStudioState } from "@features/style-studio/StyleStudioPopover";
import type { StyleStudioTab } from "@features/style-studio/constants";
import type { DesktopStateHandle } from "@store/useDesktopState";
import { useCallback, useEffect, useState } from "react";
import type { OpenMenuState } from "./CanvasOverlays";
import { useCanvasEscapeKey } from "./useCanvasLifecycle";
import {
  type Stage4CanvasOverlaysHandle,
  useStage4CanvasOverlays,
} from "./useStage4CanvasOverlays";

/** 画布全部交互浮层状态与切换回调汇总契约。 */
export interface CanvasOverlayControllerHandle {
  menuState: OpenMenuState | null;
  setMenuState: (next: OpenMenuState | null) => void;
  styleStudioState: OpenStyleStudioState | null;
  setStyleStudioState: (next: OpenStyleStudioState | null) => void;
  stage4: Stage4CanvasOverlaysHandle;
  snapPreview: GridRect | null;
  setSnapPreview: (next: GridRect | null) => void;
  handleSetEditMode: (editing: boolean) => void;
  handleSetDrawerOpen: (open: boolean) => void;
  handleOpenStyleStudio: (widgetId: string, initialTab?: StyleStudioTab) => void;
}

/** 组装画布八级 Escape 退出配置并挂载全局键盘监听的辅助 Hook。 */
function useCanvasEscapeBinding(
  state: DesktopStateHandle,
  hasOpenMenu: boolean,
  isStyleStudioOpen: boolean,
  isPluginOverlayOpen: boolean,
  closeMenu: () => void,
  closeStyleStudio: () => void,
  closePluginOverlays: () => void,
  closeDrawer: () => void,
  exitEditMode: () => void,
): void {
  const isHudMode = state.snapshot?.windowMode === "hud";
  const hasPromptBar = isHudMode || state.tweakTargetWidgetId !== null;
  const isAssistantThreadOpen =
    hasPromptBar &&
    state.isAssistantExpanded &&
    (state.assistantMessages.length > 0 || state.isAssistantBusy);

  useCanvasEscapeKey({
    hasOpenMenu,
    isStyleStudioOpen,
    isPluginOverlayOpen,
    isDrawerOpen: state.isDrawerOpen,
    isAssistantThreadOpen,
    isPromptTweakOpen: state.tweakTargetWidgetId !== null,
    isEditMode: state.isEditMode,
    isHudMode,
    closeMenu,
    closeStyleStudio,
    closePluginOverlays,
    closeDrawer,
    collapseAssistant: () => state.setAssistantExpanded(false),
    closePromptTweak: state.closePromptTweak,
    exitEditMode,
    dismissHUD: state.dismissHUD,
  });
}

/** 管理画布编辑态、样式工坊、插件参数浮层、抽屉切换与八级 Escape 退出的状态编排 Hook。 */
export function useCanvasOverlayController(
  state: DesktopStateHandle,
): CanvasOverlayControllerHandle {
  const [menuState, setMenuState] = useState<OpenMenuState | null>(null);
  const [styleStudioState, setStyleStudioState] = useState<OpenStyleStudioState | null>(null);
  const [snapPreview, setSnapPreview] = useState<GridRect | null>(null);
  const closeMenu = useCallback((): void => setMenuState(null), []);
  const closeStyleStudio = useCallback((): void => setStyleStudioState(null), []);
  const stage4 = useStage4CanvasOverlays(
    state.snapshot,
    state.canvasCommandSeq,
    state.openPromptForWidget,
    closeMenu,
    closeStyleStudio,
  );

  useEffect(() => {
    if (state.canvasCommandSeq > 0) {
      setMenuState(null);
      setStyleStudioState(null);
      setSnapPreview(null);
    }
  }, [state.canvasCommandSeq]);

  const handleSetEditMode = useCallback(
    (editing: boolean): void => {
      state.setEditMode(editing);
      if (!editing) {
        setSnapPreview(null);
      }
    },
    [state.setEditMode],
  );

  const handleSetDrawerOpen = useCallback(
    (open: boolean): void => {
      if (open) {
        setMenuState(null);
        setStyleStudioState(null);
        stage4.closePluginOverlays();
      }
      state.setDrawerOpen(open);
    },
    [state.setDrawerOpen, stage4.closePluginOverlays],
  );

  const handleOpenStyleStudio = useCallback(
    (widgetId: string, initialTab: StyleStudioTab = "style"): void => {
      setMenuState(null);
      stage4.closePluginOverlays();
      setStyleStudioState({ widgetId, initialTab });
    },
    [stage4.closePluginOverlays],
  );

  useCanvasEscapeBinding(
    state,
    menuState !== null,
    styleStudioState !== null,
    stage4.hasOpenPluginOverlay,
    closeMenu,
    closeStyleStudio,
    stage4.closePluginOverlays,
    () => handleSetDrawerOpen(false),
    () => handleSetEditMode(false),
  );

  return {
    menuState,
    setMenuState,
    styleStudioState,
    setStyleStudioState,
    stage4,
    snapPreview,
    setSnapPreview,
    handleSetEditMode,
    handleSetDrawerOpen,
    handleOpenStyleStudio,
  };
}

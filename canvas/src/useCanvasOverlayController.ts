// 统一编排画布编辑模式、样式工坊、插件参数浮层、安全审查、历史抽屉、孤儿清场与九级 Escape 退出逻辑。
import type { GridRect } from "@bridge/types";
import type { OpenStyleStudioState } from "@features/style-studio/StyleStudioPopover";
import type { StyleStudioTab } from "@features/style-studio/constants";
import type { DesktopStateHandle } from "@store/useDesktopState";
import type { ContextMenuAnchor } from "@widgets/core/WidgetHost";
import {
  type Dispatch,
  type SetStateAction,
  useCallback,
  useEffect,
  useRef,
  useState,
} from "react";
import type { OpenMenuState } from "./CanvasOverlays";
import { useCanvasEscapeKey } from "./useCanvasLifecycle";
import {
  type Stage4CanvasOverlaysHandle,
  useStage4CanvasOverlays,
} from "./useStage4CanvasOverlays";

/** 画布全部交互浮层状态与切换回调汇总契约。 */
export interface CanvasOverlayControllerHandle {
  menuState: OpenMenuState | null;
  handleOpenMenu: (widgetId: string, anchor: ContextMenuAnchor) => void;
  closeMenu: () => void;
  styleStudioState: OpenStyleStudioState | null;
  closeStyleStudio: () => void;
  stage4: Stage4CanvasOverlaysHandle;
  snapPreview: GridRect | null;
  setSnapPreview: (next: GridRect | null) => void;
  handleSetEditMode: (editing: boolean) => void;
  handleSetDrawerOpen: (open: boolean) => void;
  handleOpenStyleStudio: (widgetId: string, initialTab?: StyleStudioTab) => void;
  handleOpenPromptForWidget: (widgetId: string) => void;
}

/** 组装画布九级 Escape 退出配置并挂载全局键盘监听的辅助 Hook。 */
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

/** 监听活跃组件列表、模式切换与编辑态切换并自动回收孤儿菜单、样式工坊与微调目标。 */
function useOverlayOrphanAndModeCleanup(
  state: DesktopStateHandle,
  menuState: OpenMenuState | null,
  styleStudioState: OpenStyleStudioState | null,
  setMenuState: Dispatch<SetStateAction<OpenMenuState | null>>,
  setStyleStudioState: Dispatch<SetStateAction<OpenStyleStudioState | null>>,
  setSnapPreview: Dispatch<SetStateAction<GridRect | null>>,
): void {
  const prevEditModeRef = useRef<boolean>(state.isEditMode);

  useEffect(() => {
    if (state.canvasCommandSeq > 0 || state.modeTransitionSeq > 0) {
      setMenuState(null);
      setStyleStudioState(null);
      setSnapPreview(null);
    }
  }, [
    state.canvasCommandSeq,
    state.modeTransitionSeq,
    setMenuState,
    setStyleStudioState,
    setSnapPreview,
  ]);

  useEffect(() => {
    if (prevEditModeRef.current !== state.isEditMode) {
      prevEditModeRef.current = state.isEditMode;
      setMenuState(null);
      setStyleStudioState(null);
      setSnapPreview(null);
    }
  }, [state.isEditMode, setMenuState, setStyleStudioState, setSnapPreview]);

  useEffect(() => {
    const widgets = state.snapshot?.widgets;
    if (widgets === undefined) {
      return;
    }
    const activeIds = new Set(widgets.map((item) => item.id));
    if (menuState !== null && !activeIds.has(menuState.widgetId)) {
      setMenuState(null);
    }
    if (styleStudioState !== null && !activeIds.has(styleStudioState.widgetId)) {
      setStyleStudioState(null);
    }
    if (state.tweakTargetWidgetId !== null && !activeIds.has(state.tweakTargetWidgetId)) {
      state.closePromptTweak();
    }
  }, [
    state.snapshot?.widgets,
    state.tweakTargetWidgetId,
    state.closePromptTweak,
    menuState,
    styleStudioState,
    setMenuState,
    setStyleStudioState,
  ]);
}

/** 构造画布编辑态、抽屉、样式工坊、右键菜单与单卡微调互斥切换回调集合。 */
function useCanvasOverlayActions(
  state: DesktopStateHandle,
  stage4: Stage4CanvasOverlaysHandle,
  collapseAssistantInHud: () => void,
  setMenuState: Dispatch<SetStateAction<OpenMenuState | null>>,
  setStyleStudioState: Dispatch<SetStateAction<OpenStyleStudioState | null>>,
  setSnapPreview: Dispatch<SetStateAction<GridRect | null>>,
) {
  const handleOpenMenu = useCallback(
    (widgetId: string, anchor: ContextMenuAnchor): void => setMenuState({ widgetId, anchor }),
    [setMenuState],
  );

  const handleSetEditMode = useCallback(
    (editing: boolean): void => {
      setMenuState(null);
      setStyleStudioState(null);
      stage4.closePluginOverlays();
      if (!editing) {
        setSnapPreview(null);
      }
      state.setEditMode(editing);
    },
    [
      state.setEditMode,
      stage4.closePluginOverlays,
      setMenuState,
      setStyleStudioState,
      setSnapPreview,
    ],
  );

  const handleSetDrawerOpen = useCallback(
    (open: boolean): void => {
      if (open) {
        setMenuState(null);
        setStyleStudioState(null);
        stage4.closePluginOverlays();
        collapseAssistantInHud();
      }
      state.setDrawerOpen(open);
    },
    [
      state.setDrawerOpen,
      stage4.closePluginOverlays,
      collapseAssistantInHud,
      setMenuState,
      setStyleStudioState,
    ],
  );

  const handleOpenStyleStudio = useCallback(
    (widgetId: string, initialTab: StyleStudioTab = "style"): void => {
      setMenuState(null);
      state.setDrawerOpen(false);
      stage4.closePluginOverlays();
      stage4.expandCollapsedWidget(widgetId);
      collapseAssistantInHud();
      setStyleStudioState({ widgetId, initialTab });
    },
    [
      state.setDrawerOpen,
      stage4.closePluginOverlays,
      stage4.expandCollapsedWidget,
      collapseAssistantInHud,
      setMenuState,
      setStyleStudioState,
    ],
  );

  const handleOpenPromptForWidget = useCallback(
    (widgetId: string): void => {
      setMenuState(null);
      setStyleStudioState(null);
      stage4.closePluginOverlays();
      setSnapPreview(null);
      state.openPromptForWidget(widgetId);
    },
    [
      stage4.closePluginOverlays,
      state.openPromptForWidget,
      setMenuState,
      setStyleStudioState,
      setSnapPreview,
    ],
  );

  return {
    handleOpenMenu,
    handleSetEditMode,
    handleSetDrawerOpen,
    handleOpenStyleStudio,
    handleOpenPromptForWidget,
  };
}

/** 管理画布编辑态、样式工坊、插件参数浮层、抽屉切换与九级 Escape 退出的状态编排 Hook。 */
export function useCanvasOverlayController(
  state: DesktopStateHandle,
): CanvasOverlayControllerHandle {
  const [menuState, setMenuState] = useState<OpenMenuState | null>(null);
  const [styleStudioState, setStyleStudioState] = useState<OpenStyleStudioState | null>(null);
  const [snapPreview, setSnapPreview] = useState<GridRect | null>(null);
  const closeMenu = useCallback((): void => setMenuState(null), []);
  const closeStyleStudio = useCallback((): void => setStyleStudioState(null), []);
  const closeDrawer = useCallback((): void => state.setDrawerOpen(false), [state.setDrawerOpen]);
  const collapseAssistantInHud = useCallback((): void => {
    if (state.snapshot?.windowMode === "hud" && state.isAssistantExpanded) {
      state.setAssistantExpanded(false);
    }
  }, [state.snapshot?.windowMode, state.isAssistantExpanded, state.setAssistantExpanded]);

  const stage4 = useStage4CanvasOverlays({
    snapshot: state.snapshot,
    isEditMode: state.isEditMode,
    canvasCommandSeq: state.canvasCommandSeq,
    modeTransitionSeq: state.modeTransitionSeq,
    openPromptForWidget: state.openPromptForWidget,
    closeMenu,
    closeStyleStudio,
    closeDrawer,
    collapseAssistantInHud,
  });

  useOverlayOrphanAndModeCleanup(
    state,
    menuState,
    styleStudioState,
    setMenuState,
    setStyleStudioState,
    setSnapPreview,
  );

  const actions = useCanvasOverlayActions(
    state,
    stage4,
    collapseAssistantInHud,
    setMenuState,
    setStyleStudioState,
    setSnapPreview,
  );

  useCanvasEscapeBinding(
    state,
    menuState !== null,
    styleStudioState !== null,
    stage4.hasOpenPluginOverlay,
    closeMenu,
    closeStyleStudio,
    stage4.closePluginOverlays,
    () => actions.handleSetDrawerOpen(false),
    () => actions.handleSetEditMode(false),
  );

  return {
    menuState,
    closeMenu,
    styleStudioState,
    closeStyleStudio,
    stage4,
    snapPreview,
    setSnapPreview,
    ...actions,
  };
}

// 渲染纯净双态 Apple Liquid Glass 桌面画布并协调编辑模式、右键菜单、历史抽屉与点击穿透热区同步。
import type { BridgeClient, GridRect, StateSnapshot } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { HistoryDrawer } from "@features/drawer/HistoryDrawer";
import { WidgetGridLayer } from "@layout/WidgetGridLayer";
import { useHitRegionSync } from "@layout/hitRegionSync";
import { type DesktopStateHandle, useDesktopState } from "@store/useDesktopState";
import type { ContextMenuAnchor } from "@widgets/core/WidgetHost";
import {
  type CSSProperties,
  type RefObject,
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import {
  ActiveWidgetContextMenu,
  BottomFloatingDock,
  DesktopPlannerStatusOverlay,
  EditModeOverlay,
  HudBackdropOverlay,
  type OpenMenuState,
} from "./CanvasOverlays";
import { CANVAS_CONSTANTS } from "./constants";
import {
  useAutoDismissToast,
  useCanvasEscapeKey,
  useMockVisualPresetSync,
} from "./useCanvasLifecycle";
import { resolveMockVisualPreset } from "./visualPreset";

/** 画布根组件可选依赖注入属性定义。 */
export interface AppProps {
  bridgeClient?: BridgeClient;
}

/** 已加载快照后的桌面内容层属性定义。 */
interface DesktopCanvasContentProps {
  snapshot: StateSnapshot;
  state: DesktopStateHandle;
  hideMockBar: boolean;
  snapPreview: GridRect | null;
  toastMessage: string | null;
  menuState: OpenMenuState | null;
  gridContainerRef: RefObject<HTMLElement | null>;
  onSetEditMode: (editing: boolean) => void;
  onSetDrawerOpen: (open: boolean) => void;
  onOpenMenu: (widgetId: string, anchor: ContextMenuAnchor) => void;
  onCloseMenu: () => void;
  onSnapPreviewChange: (preview: GridRect | null) => void;
  onHoverChange: (widgetId: string, isHovered: boolean) => void;
  onSyncHitRegions: () => void;
  onSetDragging: (isDragging: boolean) => void;
  onNotifyToast: (message: string) => void;
}

/** 根据当前快照、悬浮对话流与交互层状态计算驱动点击穿透热区重采样的结构指纹键。 */
function buildCanvasSyncKey(state: DesktopStateHandle, hasOpenMenu: boolean): string {
  const { snapshot } = state;
  if (snapshot === null) {
    return "empty";
  }
  const widgetKey = snapshot.widgets
    .map(
      (item) =>
        `${item.id}:${item.grid.x},${item.grid.y},${item.grid.w},${item.grid.h}:${item.locked}`,
    )
    .join("|");
  const assistantConfirmKey = state.assistantMessages
    .map((msg) => `${msg.confirmationResolution ?? ""}:${msg.isUndone === true ? 1 : 0}`)
    .join(",");
  const pluginKey = snapshot.plugins
    .map((plugin) => `${plugin.id}:${plugin.status}:${plugin.enabled}`)
    .join(",");
  return `${snapshot.windowMode}|${state.isEditMode}|${state.isDrawerOpen}|${hasOpenMenu}|${state.tweakTargetWidgetId ?? ""}|${state.isSubmittingPrompt}|${state.isAssistantExpanded}|${state.isAssistantBusy}|${state.assistantMessages.length}|${state.liveToolProgress.length}|${assistantConfirmKey}|${state.assistantErrorMessage !== null}|${snapshot.plannerStatus.state}|${snapshot.plannerStatus.message ?? ""}|${state.promptErrorMessage !== null}|${snapshot.archivedWidgets.length}|${widgetKey}|${pluginKey}|${snapshot.theme.reducedTransparency}`;
}

/** 渲染桌面顶层 HUD 背板、编辑模式顶部胶囊与桌面常态审校浮标组。 */
function DesktopTopOverlays(props: DesktopCanvasContentProps) {
  const { snapshot, state } = props;
  const isHudMode = snapshot.windowMode === "hud";
  const hasTweakTarget =
    state.tweakTargetWidgetId !== null &&
    snapshot.widgets.some((item) => item.id === state.tweakTargetWidgetId);

  return (
    <>
      <HudBackdropOverlay
        isHudMode={isHudMode}
        reducedMotion={snapshot.theme.reducedMotion}
        onDismissHUD={() => void state.dismissHUD()}
        onSyncHitRegions={props.onSyncHitRegions}
      />
      <EditModeOverlay
        isOpen={state.isEditMode && !isHudMode}
        reducedMotion={snapshot.theme.reducedMotion}
        archivedCount={snapshot.archivedWidgets.length}
        isDrawerOpen={state.isDrawerOpen}
        plannerStatus={snapshot.plannerStatus}
        isSubmittingPrompt={state.isSubmittingPrompt}
        onBeautifyLayout={() => void state.submitPrompt(CANVAS_CONSTANTS.EDIT_BEAUTIFY_PROMPT)}
        onToggleDrawer={() => props.onSetDrawerOpen(!state.isDrawerOpen)}
        onExit={() => props.onSetEditMode(false)}
        onSyncHitRegions={props.onSyncHitRegions}
      />
      <DesktopPlannerStatusOverlay
        isActive={!isHudMode && !state.isEditMode && !hasTweakTarget}
        plannerStatus={snapshot.plannerStatus}
        isSubmittingPrompt={state.isSubmittingPrompt}
        promptErrorMessage={state.promptErrorMessage}
        state={state}
        onDismissError={state.clearPromptError}
      />
    </>
  );
}

/** 渲染历史收纳抽屉、右键上下文菜单与底部悬浮输入条组合层。 */
function DesktopSecondaryOverlays(props: DesktopCanvasContentProps) {
  const { snapshot, state } = props;
  const tweakTargetWidget =
    state.tweakTargetWidgetId === null
      ? null
      : (snapshot.widgets.find((item) => item.id === state.tweakTargetWidgetId) ?? null);
  return (
    <>
      <HistoryDrawer
        isOpen={state.isDrawerOpen}
        reducedMotion={snapshot.theme.reducedMotion}
        archivedWidgets={snapshot.archivedWidgets}
        pendingWidgetIds={state.pendingWidgetIds}
        errorMessage={state.errorMessage}
        onRestore={(id, locked) => void state.restoreWidget(id, locked)}
        onDelete={(id) => void state.deleteWidget(id)}
        onClose={() => props.onSetDrawerOpen(false)}
        onSyncHitRegions={props.onSyncHitRegions}
      />
      <ActiveWidgetContextMenu
        menuState={props.menuState}
        snapshot={snapshot}
        isEditMode={state.isEditMode}
        onSetEditMode={props.onSetEditMode}
        onToggleLock={(id) => void state.toggleWidgetLock(id)}
        onCommitPlacement={(id, grid, locked) => void state.updateWidgetPlacement(id, grid, locked)}
        onTweakPrompt={state.openPromptForWidget}
        onArchiveWidget={(id) => void state.archiveWidget(id)}
        onOpenDrawer={() => props.onSetDrawerOpen(true)}
        onInvokeAction={state.invokeAction}
        onUpdateState={state.updateWidgetState}
        onRefreshSignals={() => state.refreshSignals()}
        onSyncHitRegions={props.onSyncHitRegions}
        onClose={props.onCloseMenu}
      />
      <BottomFloatingDock
        snapshot={snapshot}
        state={state}
        hideMockBar={props.hideMockBar}
        toastMessage={props.toastMessage}
        tweakTargetWidget={tweakTargetWidget}
        onToggleDrawer={() => props.onSetDrawerOpen(!state.isDrawerOpen)}
        onDismissHUD={() => void state.dismissHUD()}
        onSyncHitRegions={props.onSyncHitRegions}
      />
    </>
  );
}

/** 渲染纯净无状态栏的桌面网格、编辑态控件、右键菜单、历史收纳抽屉与 HUD 浮层。 */
function DesktopCanvasContent(props: DesktopCanvasContentProps) {
  return (
    <>
      <DesktopTopOverlays {...props} />
      <WidgetGridLayer
        snapshot={props.snapshot}
        state={props.state}
        snapPreview={props.snapPreview}
        gridContainerRef={props.gridContainerRef}
        onOpenMenu={props.onOpenMenu}
        onSnapPreviewChange={props.onSnapPreviewChange}
        onHoverChange={props.onHoverChange}
        onSyncHitRegions={props.onSyncHitRegions}
        onSetDragging={props.onSetDragging}
        onNotifyToast={props.onNotifyToast}
      />
      <DesktopSecondaryOverlays {...props} />
    </>
  );
}

/** 渲染等待快照加载或异常时的轻量占位胶囊。 */
function LoadingFallbackView({ text }: { text: string }) {
  return (
    <main className="flex h-full w-full items-center justify-center bg-transparent">
      <GlassPill size="md" hitRegion={true}>
        <span className="text-[12px] leading-[16px] sd-text-secondary">{text}</span>
      </GlassPill>
    </main>
  );
}

/** 组装画布六级 Escape 退出配置并挂载全局键盘监听的辅助 Hook。 */
function useCanvasEscapeBinding(
  state: DesktopStateHandle,
  hasOpenMenu: boolean,
  closeMenu: () => void,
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
    isDrawerOpen: state.isDrawerOpen,
    isAssistantThreadOpen,
    isPromptTweakOpen: state.tweakTargetWidgetId !== null,
    isEditMode: state.isEditMode,
    isHudMode,
    closeMenu,
    closeDrawer,
    collapseAssistant: () => state.setAssistantExpanded(false),
    closePromptTweak: state.closePromptTweak,
    exitEditMode,
    dismissHUD: state.dismissHUD,
  });
}

/** 管理画布编辑态、抽屉切换、命令重置与六级 Escape 退出的状态编排 Hook。 */
function useCanvasOverlayController(state: DesktopStateHandle) {
  const [menuState, setMenuState] = useState<OpenMenuState | null>(null);
  const [snapPreview, setSnapPreview] = useState<GridRect | null>(null);

  useEffect(() => {
    if (state.canvasCommandSeq > 0) {
      setMenuState(null);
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
      }
      state.setDrawerOpen(open);
    },
    [state.setDrawerOpen],
  );

  useCanvasEscapeBinding(
    state,
    menuState !== null,
    () => setMenuState(null),
    () => handleSetDrawerOpen(false),
    () => handleSetEditMode(false),
  );

  return {
    menuState,
    setMenuState,
    snapPreview,
    setSnapPreview,
    handleSetEditMode,
    handleSetDrawerOpen,
  };
}

/** 解析应用等待快照或异常时的轻量占位提示文案。 */
function resolveCanvasFallbackText(state: DesktopStateHandle): string {
  return (
    state.errorMessage ??
    (state.isLoading ? CANVAS_CONSTANTS.LOADING_TEXT : CANVAS_CONSTANTS.EMPTY_WIDGETS_TEXT)
  );
}

/** SmartDesktop Web 画布顶层应用组件，保持唯一常驻容器以稳定绑定热区监听器。 */
export function App({ bridgeClient }: AppProps) {
  const canvasRef = useRef<HTMLDivElement | null>(null);
  const gridContainerRef = useRef<HTMLElement | null>(null);
  const state = useDesktopState(bridgeClient);
  const overlay = useCanvasOverlayController(state);
  const { toastMessage, showToast } = useAutoDismissToast();
  const visualPreset = useMemo(() => resolveMockVisualPreset(state.bridgeMode), [state.bridgeMode]);
  useMockVisualPresetSync(visualPreset, state.snapshot !== null, state.mockControls);
  const syncKey = useMemo(
    () => buildCanvasSyncKey(state, overlay.menuState !== null),
    [state, overlay.menuState],
  );
  const hitRegionSync = useHitRegionSync(canvasRef, state.reportHitRegions, syncKey);
  const rootStyle: CSSProperties | undefined =
    visualPreset === null ? undefined : { backgroundImage: visualPreset.wallpaperBackground };

  return (
    <div
      ref={canvasRef}
      data-window-mode={state.snapshot?.windowMode ?? "desktop"}
      data-edit-mode={String(state.isEditMode)}
      data-visual-preset={visualPreset?.id}
      style={rootStyle}
      className="relative h-screen w-screen overflow-hidden bg-transparent"
    >
      {state.snapshot === null ? (
        <LoadingFallbackView text={resolveCanvasFallbackText(state)} />
      ) : (
        <DesktopCanvasContent
          snapshot={state.snapshot}
          state={state}
          hideMockBar={visualPreset !== null}
          snapPreview={overlay.snapPreview}
          toastMessage={toastMessage}
          menuState={overlay.menuState}
          gridContainerRef={gridContainerRef}
          onSetEditMode={overlay.handleSetEditMode}
          onSetDrawerOpen={overlay.handleSetDrawerOpen}
          onOpenMenu={(widgetId, anchor) => overlay.setMenuState({ widgetId, anchor })}
          onCloseMenu={() => overlay.setMenuState(null)}
          onSnapPreviewChange={overlay.setSnapPreview}
          onHoverChange={hitRegionSync.syncNow}
          onSyncHitRegions={hitRegionSync.syncNow}
          onSetDragging={hitRegionSync.setDragging}
          onNotifyToast={showToast}
        />
      )}
    </div>
  );
}

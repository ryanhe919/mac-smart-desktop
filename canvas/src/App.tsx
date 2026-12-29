// 渲染纯净双态 Apple Liquid Glass 桌面画布并协调编辑模式、右键菜单、历史抽屉与点击穿透热区同步。
import type { BridgeClient, GridRect, MockBridgeControls, StateSnapshot } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { HistoryDrawer } from "@features/drawer/HistoryDrawer";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useHitRegionSync } from "@layout/hitRegionSync";
import { type DesktopStateHandle, useDesktopState } from "@store/useDesktopState";
import { type ContextMenuAnchor, WidgetHost } from "@widgets/core/WidgetHost";
import { defaultWidgetRegistry } from "@widgets/schema/index";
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
  type OpenMenuState,
} from "./CanvasOverlays";
import { CANVAS_CONSTANTS, type VisualPresetConfig } from "./constants";
import { resolveMockVisualPreset } from "./visualPreset";

/** 画布根组件可选依赖注入属性定义。 */
export interface AppProps {
  bridgeClient?: BridgeClient;
}

/** Escape 快捷键六级分层退出状态与回调配置。 */
interface CanvasEscapeConfig {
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
  return `${snapshot.windowMode}|${state.isEditMode}|${state.isDrawerOpen}|${hasOpenMenu}|${state.tweakTargetWidgetId ?? ""}|${state.isSubmittingPrompt}|${state.isAssistantExpanded}|${state.isAssistantBusy}|${state.assistantMessages.length}|${state.liveToolProgress.length}|${assistantConfirmKey}|${state.assistantErrorMessage !== null}|${snapshot.plannerStatus.state}|${snapshot.plannerStatus.message ?? ""}|${state.promptErrorMessage !== null}|${snapshot.archivedWidgets.length}|${widgetKey}|${snapshot.theme.reducedTransparency}`;
}

/** 根据网格配置生成画布主网格布局 CSS 样式对象。 */
function buildGridStyle(snapshot: StateSnapshot): CSSProperties {
  return {
    display: "grid",
    gridTemplateColumns: `repeat(${snapshot.grid.columns}, minmax(0, 1fr))`,
    gridTemplateRows: `repeat(${snapshot.grid.rows}, minmax(0, 1fr))`,
    gap: `${snapshot.grid.cellGapPx}px`,
    padding: `${snapshot.grid.safePaddingPx}px`,
  };
}

/** 统一监听 Escape 键并按右键菜单、历史抽屉、悬浮对话流、微调输入条、编辑模式、HUD 六级顺序依次退出。 */
function useCanvasEscapeKey(config: CanvasEscapeConfig): void {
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
      if (event.key !== CANVAS_CONSTANTS.HUD_DISMISS_KEY) {
        return;
      }
      const current = latestRef.current;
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
    };
    window.addEventListener("keydown", handleKeyDown);
    return () => window.removeEventListener("keydown", handleKeyDown);
  }, [active]);
}

/** 在浏览器 Mock 视觉验收模式下应用 URL 预设主题参数一次的辅助 Hook。 */
function useMockVisualPresetSync(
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
function useAutoDismissToast(): {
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

/** 渲染桌面主网格区域内的小组件宿主与拖拽吸附预览虚框。 */
function WidgetGridLayer(props: DesktopCanvasContentProps) {
  const { snapshot, state, snapPreview } = props;
  return (
    <main
      ref={props.gridContainerRef}
      className="pointer-events-none relative z-20 h-full w-full"
      style={buildGridStyle(snapshot)}
    >
      {snapPreview !== null ? (
        <div
          aria-hidden="true"
          className="sd-snap-ghost z-10"
          style={{
            gridColumn: `${snapPreview.x + 1} / span ${snapPreview.w}`,
            gridRow: `${snapPreview.y + 1} / span ${snapPreview.h}`,
          }}
        />
      ) : null}
      {snapshot.widgets.map((widget) => (
        <WidgetHost
          key={widget.id}
          widget={widget}
          allWidgets={snapshot.widgets}
          grid={snapshot.grid}
          gridContainerRef={props.gridContainerRef}
          signals={snapshot.signals}
          theme={snapshot.theme}
          registry={defaultWidgetRegistry}
          isEditing={state.isEditMode}
          isPending={state.pendingWidgetIds.has(widget.id)}
          onToggleLock={(widgetId) => void state.toggleWidgetLock(widgetId)}
          onOpenContextMenu={props.onOpenMenu}
          onInvokeAction={state.invokeAction}
          onUpdateState={state.updateWidgetState}
          onRefreshSignals={() => state.refreshSignals()}
          onCommitPlacement={(widgetId, grid, locked) =>
            void state.updateWidgetPlacement(widgetId, grid, locked)
          }
          onSnapPreviewChange={props.onSnapPreviewChange}
          onHoverChange={props.onHoverChange}
          onSyncHitRegions={props.onSyncHitRegions}
          onSetDragging={props.onSetDragging}
          onNotifyToast={props.onNotifyToast}
        />
      ))}
    </main>
  );
}

/** 渲染纯净无状态栏的桌面网格、编辑态控件、右键菜单、历史收纳抽屉与 HUD 浮层。 */
function DesktopCanvasContent(props: DesktopCanvasContentProps) {
  const { snapshot, state, menuState } = props;
  const isHudMode = snapshot.windowMode === "hud";
  const tweakTargetWidget =
    state.tweakTargetWidgetId === null
      ? null
      : (snapshot.widgets.find((item) => item.id === state.tweakTargetWidgetId) ?? null);
  const dismissHUD = (): void => {
    void state.dismissHUD();
  };

  return (
    <>
      {isHudMode ? (
        <button
          type="button"
          aria-label={CANVAS_CONSTANTS.HUD_BACKDROP_ARIA_LABEL}
          className="sd-hud-backdrop fixed inset-0 z-10 cursor-default border-0 p-0"
          onClick={dismissHUD}
        />
      ) : null}
      {state.isEditMode && !isHudMode ? (
        <EditModeOverlay
          archivedCount={snapshot.archivedWidgets.length}
          isDrawerOpen={state.isDrawerOpen}
          plannerStatus={snapshot.plannerStatus}
          isSubmittingPrompt={state.isSubmittingPrompt}
          onBeautifyLayout={() => void state.submitPrompt(CANVAS_CONSTANTS.EDIT_BEAUTIFY_PROMPT)}
          onToggleDrawer={() => props.onSetDrawerOpen(!state.isDrawerOpen)}
          onExit={() => props.onSetEditMode(false)}
        />
      ) : null}
      <DesktopPlannerStatusOverlay
        isActive={!isHudMode && !state.isEditMode && tweakTargetWidget === null}
        plannerStatus={snapshot.plannerStatus}
        isSubmittingPrompt={state.isSubmittingPrompt}
        promptErrorMessage={state.promptErrorMessage}
        state={state}
        onDismissError={state.clearPromptError}
      />
      <WidgetGridLayer {...props} />
      <HistoryDrawer
        isOpen={state.isDrawerOpen}
        archivedWidgets={snapshot.archivedWidgets}
        pendingWidgetIds={state.pendingWidgetIds}
        errorMessage={state.errorMessage}
        onRestore={(widgetId, locked) => void state.restoreWidget(widgetId, locked)}
        onDelete={(widgetId) => void state.deleteWidget(widgetId)}
        onClose={() => props.onSetDrawerOpen(false)}
      />
      {menuState !== null ? (
        <ActiveWidgetContextMenu
          menuState={menuState}
          snapshot={snapshot}
          isEditMode={state.isEditMode}
          onSetEditMode={props.onSetEditMode}
          onToggleLock={(widgetId) => void state.toggleWidgetLock(widgetId)}
          onCommitPlacement={(widgetId, grid, locked) =>
            void state.updateWidgetPlacement(widgetId, grid, locked)
          }
          onTweakPrompt={state.openPromptForWidget}
          onArchiveWidget={(widgetId) => void state.archiveWidget(widgetId)}
          onOpenDrawer={() => props.onSetDrawerOpen(true)}
          onInvokeAction={state.invokeAction}
          onUpdateState={state.updateWidgetState}
          onRefreshSignals={() => state.refreshSignals()}
          onClose={props.onCloseMenu}
        />
      ) : null}
      <BottomFloatingDock
        snapshot={snapshot}
        state={state}
        hideMockBar={props.hideMockBar}
        toastMessage={props.toastMessage}
        tweakTargetWidget={tweakTargetWidget}
        onToggleDrawer={() => props.onSetDrawerOpen(!state.isDrawerOpen)}
        onDismissHUD={dismissHUD}
      />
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

/** SmartDesktop Web 画布顶层应用组件，保持唯一常驻容器以稳定绑定热区监听器。 */
export function App({ bridgeClient }: AppProps) {
  const canvasRef = useRef<HTMLDivElement | null>(null);
  const gridContainerRef = useRef<HTMLElement | null>(null);
  const state = useDesktopState(bridgeClient);
  const [menuState, setMenuState] = useState<OpenMenuState | null>(null);
  const [snapPreview, setSnapPreview] = useState<GridRect | null>(null);
  const { toastMessage, showToast } = useAutoDismissToast();

  const visualPreset = useMemo(() => resolveMockVisualPreset(state.bridgeMode), [state.bridgeMode]);
  useMockVisualPresetSync(visualPreset, state.snapshot !== null, state.mockControls);

  const syncKey = useMemo(() => buildCanvasSyncKey(state, menuState !== null), [state, menuState]);
  const hitRegionSync = useHitRegionSync(canvasRef, state.reportHitRegions, syncKey);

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

  const isHudMode = state.snapshot?.windowMode === "hud";
  const hasPromptBar = isHudMode || state.tweakTargetWidgetId !== null;
  const isAssistantThreadOpen =
    hasPromptBar &&
    state.isAssistantExpanded &&
    (state.assistantMessages.length > 0 || state.isAssistantBusy);

  useCanvasEscapeKey({
    hasOpenMenu: menuState !== null,
    isDrawerOpen: state.isDrawerOpen,
    isAssistantThreadOpen,
    isPromptTweakOpen: state.tweakTargetWidgetId !== null,
    isEditMode: state.isEditMode,
    isHudMode,
    closeMenu: () => setMenuState(null),
    closeDrawer: () => handleSetDrawerOpen(false),
    collapseAssistant: () => state.setAssistantExpanded(false),
    closePromptTweak: state.closePromptTweak,
    exitEditMode: () => handleSetEditMode(false),
    dismissHUD: state.dismissHUD,
  });

  const fallbackText =
    state.errorMessage ??
    (state.isLoading ? CANVAS_CONSTANTS.LOADING_TEXT : CANVAS_CONSTANTS.EMPTY_WIDGETS_TEXT);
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
        <LoadingFallbackView text={fallbackText} />
      ) : (
        <DesktopCanvasContent
          snapshot={state.snapshot}
          state={state}
          hideMockBar={visualPreset !== null}
          snapPreview={snapPreview}
          toastMessage={toastMessage}
          menuState={menuState}
          gridContainerRef={gridContainerRef}
          onSetEditMode={handleSetEditMode}
          onSetDrawerOpen={handleSetDrawerOpen}
          onOpenMenu={(widgetId, anchor) => setMenuState({ widgetId, anchor })}
          onCloseMenu={() => setMenuState(null)}
          onSnapPreviewChange={setSnapPreview}
          onHoverChange={hitRegionSync.syncNow}
          onSyncHitRegions={hitRegionSync.syncNow}
          onSetDragging={hitRegionSync.setDragging}
          onNotifyToast={showToast}
        />
      )}
    </div>
  );
}

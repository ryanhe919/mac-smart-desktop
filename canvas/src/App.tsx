// 渲染纯净双态 Apple Liquid Glass 桌面画布并协调编辑模式、右键菜单与点击穿透热区同步。
import type {
  BridgeClient,
  GridRect,
  MockBridgeControls,
  SafeAction,
  StateSnapshot,
} from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useHitRegionSync } from "@layout/hitRegionSync";
import { useDesktopState } from "@store/useDesktopState";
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
  EditModeOverlay,
  type OpenMenuState,
} from "./CanvasOverlays";
import { CANVAS_CONSTANTS, type VisualPresetConfig } from "./constants";
import { resolveMockVisualPreset } from "./visualPreset";

/** 画布根组件可选依赖注入属性定义。 */
export interface AppProps {
  bridgeClient?: BridgeClient;
}

/** 已加载快照后的桌面内容层属性定义。 */
interface DesktopCanvasContentProps {
  snapshot: StateSnapshot;
  mockControls?: MockBridgeControls;
  hideMockBar: boolean;
  isEditMode: boolean;
  pendingWidgetIds: ReadonlySet<string>;
  snapPreview: GridRect | null;
  toastMessage: string | null;
  menuState: OpenMenuState | null;
  gridContainerRef: RefObject<HTMLElement | null>;
  onSetEditMode: (editing: boolean) => void;
  onToggleLock: (widgetId: string) => void;
  onCommitPlacement: (widgetId: string, grid: GridRect, locked: boolean) => void;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<void>;
  onArchiveWidget: (widgetId: string) => void;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<void>;
  onRefreshSignals: () => Promise<void>;
  onDismissHUD: () => void;
  onOpenMenu: (widgetId: string, anchor: ContextMenuAnchor) => void;
  onCloseMenu: () => void;
  onSnapPreviewChange: (preview: GridRect | null) => void;
  onHoverChange: (widgetId: string, isHovered: boolean) => void;
  onSyncHitRegions: () => void;
  onSetDragging: (isDragging: boolean) => void;
  onNotifyToast: (message: string) => void;
}

/** 根据当前快照与交互层状态计算用于驱动点击穿透热区重采样的结构指纹键。 */
function buildCanvasSyncKey(
  snapshot: StateSnapshot | null,
  isEditMode: boolean,
  hasOpenMenu: boolean,
): string {
  if (snapshot === null) {
    return "empty";
  }
  const widgetKey = snapshot.widgets
    .map(
      (item) =>
        `${item.id}:${item.grid.x},${item.grid.y},${item.grid.w},${item.grid.h}:${item.locked}`,
    )
    .join("|");
  return `${snapshot.windowMode}|${isEditMode}|${hasOpenMenu}|${widgetKey}|${snapshot.theme.reducedTransparency}`;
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

/** 统一监听 Escape 键以优先退出编辑模式或在 HUD 态返回桌面层的辅助 Hook。 */
function useCanvasEscapeKey(
  isEditMode: boolean,
  isHudMode: boolean,
  exitEditMode: () => void,
  dismissHUD: () => Promise<void>,
): void {
  useEffect(() => {
    if (!isEditMode && !isHudMode) {
      return undefined;
    }
    const handleKeyDown = (event: KeyboardEvent): void => {
      if (event.key !== CANVAS_CONSTANTS.HUD_DISMISS_KEY) {
        return;
      }
      if (isEditMode) {
        exitEditMode();
        return;
      }
      if (isHudMode) {
        void dismissHUD();
      }
    };
    window.addEventListener("keydown", handleKeyDown);
    return () => {
      window.removeEventListener("keydown", handleKeyDown);
    };
  }, [isEditMode, isHudMode, exitEditMode, dismissHUD]);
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
  const { snapshot, isEditMode, snapPreview, pendingWidgetIds } = props;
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
          registry={defaultWidgetRegistry}
          isEditing={isEditMode}
          isPending={pendingWidgetIds.has(widget.id)}
          onToggleLock={props.onToggleLock}
          onOpenContextMenu={props.onOpenMenu}
          onInvokeAction={props.onInvokeAction}
          onUpdateState={props.onUpdateState}
          onRefreshSignals={props.onRefreshSignals}
          onCommitPlacement={props.onCommitPlacement}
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

/** 渲染纯净无状态栏的桌面网格、编辑态控件、右键菜单与 HUD 浮层。 */
function DesktopCanvasContent(props: DesktopCanvasContentProps) {
  const { snapshot, isEditMode, menuState } = props;
  const isHudMode = snapshot.windowMode === "hud";

  return (
    <>
      {isHudMode ? (
        <button
          type="button"
          aria-label={CANVAS_CONSTANTS.HUD_BACKDROP_ARIA_LABEL}
          className="sd-hud-backdrop fixed inset-0 z-10 cursor-default border-0 p-0"
          onClick={props.onDismissHUD}
        />
      ) : null}
      {isEditMode && !isHudMode ? (
        <EditModeOverlay onExit={() => props.onSetEditMode(false)} />
      ) : null}
      <WidgetGridLayer {...props} />
      {menuState !== null ? (
        <ActiveWidgetContextMenu
          menuState={menuState}
          snapshot={snapshot}
          isEditMode={isEditMode}
          onSetEditMode={props.onSetEditMode}
          onToggleLock={props.onToggleLock}
          onCommitPlacement={props.onCommitPlacement}
          onArchiveWidget={props.onArchiveWidget}
          onInvokeAction={props.onInvokeAction}
          onUpdateState={props.onUpdateState}
          onRefreshSignals={props.onRefreshSignals}
          onClose={props.onCloseMenu}
        />
      ) : null}
      <BottomFloatingDock
        snapshot={snapshot}
        {...(props.mockControls === undefined ? {} : { mockControls: props.mockControls })}
        hideMockBar={props.hideMockBar}
        toastMessage={props.toastMessage}
        onDismissHUD={props.onDismissHUD}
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

  const syncKey = useMemo(
    () => buildCanvasSyncKey(state.snapshot, state.isEditMode, menuState !== null),
    [state.snapshot, state.isEditMode, menuState],
  );
  const hitRegionSync = useHitRegionSync(canvasRef, state.reportHitRegions, syncKey);

  const handleSetEditMode = useCallback(
    (editing: boolean): void => {
      state.setEditMode(editing);
      if (!editing) {
        setSnapPreview(null);
      }
    },
    [state.setEditMode],
  );

  const handleWidgetHoverChange = useCallback((): void => {
    hitRegionSync.syncNow();
  }, [hitRegionSync.syncNow]);

  useCanvasEscapeKey(
    state.isEditMode,
    state.snapshot?.windowMode === "hud",
    () => handleSetEditMode(false),
    state.dismissHUD,
  );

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
          {...(state.mockControls === undefined ? {} : { mockControls: state.mockControls })}
          hideMockBar={visualPreset !== null}
          isEditMode={state.isEditMode}
          pendingWidgetIds={state.pendingWidgetIds}
          snapPreview={snapPreview}
          toastMessage={toastMessage}
          menuState={menuState}
          gridContainerRef={gridContainerRef}
          onSetEditMode={handleSetEditMode}
          onToggleLock={(widgetId) => void state.toggleWidgetLock(widgetId)}
          onCommitPlacement={(widgetId, grid, locked) =>
            void state.updateWidgetPlacement(widgetId, grid, locked)
          }
          onUpdateState={state.updateWidgetState}
          onArchiveWidget={(widgetId) => void state.archiveWidget(widgetId)}
          onInvokeAction={state.invokeAction}
          onRefreshSignals={() => state.refreshSignals()}
          onDismissHUD={() => void state.dismissHUD()}
          onOpenMenu={(widgetId, anchor) => setMenuState({ widgetId, anchor })}
          onCloseMenu={() => setMenuState(null)}
          onSnapPreviewChange={setSnapPreview}
          onHoverChange={handleWidgetHoverChange}
          onSyncHitRegions={hitRegionSync.syncNow}
          onSetDragging={hitRegionSync.setDragging}
          onNotifyToast={showToast}
        />
      )}
    </div>
  );
}

// 渲染纯净双态 Apple Liquid Glass 桌面画布并协调编辑模式、右键菜单、历史抽屉与点击穿透热区同步。
import { BRIDGE_CONSTANTS } from "@bridge/constants";
import { getBridgeClient } from "@bridge/index";
import type { BridgeClient, GridRect, StateSnapshot, WidgetAppearance } from "@bridge/types";
import { GlassPill } from "@design-system/GlassPill";
import { HistoryDrawer } from "@features/drawer/HistoryDrawer";
import { PluginInspectorPopover } from "@features/plugin-inspector/PluginInspectorPopover";
import { PluginSecurityReviewPopover } from "@features/plugin-inspector/PluginSecurityReviewPopover";
import {
  type OpenStyleStudioState,
  StyleStudioPopover,
} from "@features/style-studio/StyleStudioPopover";
import { STYLE_STUDIO_CONSTANTS, type StyleStudioTab } from "@features/style-studio/constants";
import { WidgetGridLayer } from "@layout/WidgetGridLayer";
import { useHitRegionSync } from "@layout/hitRegionSync";
import { type DesktopStateHandle, useDesktopState } from "@store/useDesktopState";
import type { ContextMenuAnchor } from "@widgets/core/WidgetHost";
import { WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import { readImageFileAsBase64 } from "@widgets/core/useWidgetImageDrop";
import { type CSSProperties, type RefObject, useCallback, useMemo, useRef } from "react";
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
  type FloatingToastPayload,
  buildCanvasSyncKey,
  useAutoDismissToast,
  useCanvasErrorReporting,
  useMockVisualPresetSync,
} from "./useCanvasLifecycle";
import { useCanvasOverlayController } from "./useCanvasOverlayController";
import type { Stage4CanvasOverlaysHandle } from "./useStage4CanvasOverlays";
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
  toastPayload: FloatingToastPayload | null;
  menuState: OpenMenuState | null;
  styleStudioState: OpenStyleStudioState | null;
  stage4: Stage4CanvasOverlaysHandle;
  gridContainerRef: RefObject<HTMLElement | null>;
  onSetEditMode: (editing: boolean) => void;
  onSetDrawerOpen: (open: boolean) => void;
  onOpenMenu: (widgetId: string, anchor: ContextMenuAnchor) => void;
  onCloseMenu: () => void;
  onOpenStyleStudio: (widgetId: string, initialTab?: StyleStudioTab) => void;
  onCloseStyleStudio: () => void;
  onOpenPromptForWidget: (widgetId: string) => void;
  onDropBackdropImage: (widgetId: string, file: File) => void;
  onBatchApplied: (
    presetLabel: string,
    count: number,
    previousByWidgetId: Readonly<Record<string, WidgetAppearance | null>>,
  ) => void;
  onDismissToast: () => void;
  onSnapPreviewChange: (preview: GridRect | null) => void;
  onHoverChange: (widgetId: string, isHovered: boolean) => void;
  onSyncHitRegions: () => void;
  onSetDragging: (isDragging: boolean) => void;
  onNotifyToast: (message: string) => void;
  onExportWidget: (widgetId: string) => void;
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
        collapsedWidgetIds={props.stage4.collapsedWidgetIds}
        onSetEditMode={props.onSetEditMode}
        onToggleLock={(id) => void state.toggleWidgetLock(id)}
        onToggleCollapse={props.stage4.toggleCollapseWidget}
        onCommitPlacement={(id, grid, locked) => void state.updateWidgetPlacement(id, grid, locked)}
        onOpenStyleStudio={(id) => props.onOpenStyleStudio(id, "style")}
        onOpenPluginInspector={props.stage4.openPluginInspector}
        onTweakPrompt={props.onOpenPromptForWidget}
        onExportWidget={props.onExportWidget}
        onArchiveWidget={(id) => void state.archiveWidget(id)}
        onOpenDrawer={() => props.onSetDrawerOpen(true)}
        onInvokeAction={state.invokeAction}
        onUpdateState={state.updateWidgetState}
        onRefreshSignals={() => state.refreshSignals()}
        onNotifyToast={props.onNotifyToast}
        onSyncHitRegions={props.onSyncHitRegions}
        onClose={props.onCloseMenu}
      />
      <StyleStudioPopover
        studioState={props.styleStudioState}
        widgets={snapshot.widgets}
        theme={snapshot.theme}
        previewAppearances={state.previewAppearances}
        onSetPreview={state.setWidgetAppearancePreview}
        onClearPreview={state.clearWidgetAppearancePreview}
        onUpdateAppearance={state.updateWidgetAppearance}
        onPickBackdropAsset={state.pickBackdropAsset}
        onBatchApplied={props.onBatchApplied}
        onNotifyToast={props.onNotifyToast}
        onSyncHitRegions={props.onSyncHitRegions}
        onClose={props.onCloseStyleStudio}
      />
      <PluginInspectorPopover
        inspectorState={props.stage4.pluginInspectorState}
        plugins={state.plugins}
        pendingPluginIds={state.pendingPluginIds}
        reducedMotion={snapshot.theme.reducedMotion}
        onUpdatePluginConfig={state.updatePluginConfig}
        onGetPluginLogs={state.getPluginLogs}
        onRollbackPlugin={state.rollbackPlugin}
        onNotifyToast={props.onNotifyToast}
        onSyncHitRegions={props.onSyncHitRegions}
        onClose={props.stage4.closePluginOverlays}
      />
      <PluginSecurityReviewPopover
        reviewState={props.stage4.pluginReviewState}
        plugins={state.plugins}
        pendingPluginIds={state.pendingPluginIds}
        reducedMotion={snapshot.theme.reducedMotion}
        onApprovePlugin={state.approvePlugin}
        onRemovePlugin={state.removePlugin}
        onRollbackPlugin={state.rollbackPlugin}
        onNotifyToast={props.onNotifyToast}
        onSyncHitRegions={props.onSyncHitRegions}
        onClose={props.stage4.closePluginOverlays}
      />
      <BottomFloatingDock
        snapshot={snapshot}
        state={state}
        hideMockBar={props.hideMockBar}
        isOverlayBlockingPrompt={
          state.isDrawerOpen || props.styleStudioState !== null || props.stage4.hasOpenPluginOverlay
        }
        toastPayload={props.toastPayload}
        tweakTargetWidget={tweakTargetWidget}
        prefillDraft={props.stage4.prefillDraft}
        onConsumePrefillDraft={props.stage4.consumePrefillDraft}
        onDismissToast={props.onDismissToast}
        onToggleDrawer={() => props.onSetDrawerOpen(!state.isDrawerOpen)}
        onDismissHUD={() => void state.dismissHUD()}
        onSyncHitRegions={props.onSyncHitRegions}
      />
    </>
  );
}

/** 渲染纯净无状态栏的桌面网格、编辑态控件、右键菜单、历史收纳抽屉与 HUD 浮层。 */
function DesktopCanvasContent(props: DesktopCanvasContentProps) {
  const spotlightWidgetId =
    props.state.tweakTargetWidgetId ??
    props.styleStudioState?.widgetId ??
    props.stage4.pluginInspectorState?.widgetId ??
    props.stage4.pluginReviewState?.widgetId ??
    props.stage4.flippedWidgetId ??
    null;
  return (
    <>
      <DesktopTopOverlays {...props} />
      <WidgetGridLayer
        snapshot={props.snapshot}
        state={props.state}
        snapPreview={props.snapPreview}
        flippedWidgetId={props.stage4.flippedWidgetId}
        spotlightWidgetId={spotlightWidgetId}
        collapsedWidgetIds={props.stage4.collapsedWidgetIds}
        gridContainerRef={props.gridContainerRef}
        onOpenMenu={props.onOpenMenu}
        onOpenStyleStudio={(id) => props.onOpenStyleStudio(id, "style")}
        onOpenPluginInspector={props.stage4.openPluginInspector}
        onOpenSecurityReview={props.stage4.openSecurityReview}
        onOpenPromptForWidget={props.onOpenPromptForWidget}
        onCloseCardBack={props.stage4.closeCardBack}
        onToggleCollapse={props.stage4.toggleCollapseWidget}
        onDiagnosePluginWithAI={props.stage4.diagnosePluginWithAI}
        onDropBackdropImage={props.onDropBackdropImage}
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
  const resolvedBridge = useMemo(() => bridgeClient ?? getBridgeClient(), [bridgeClient]);
  useCanvasErrorReporting(resolvedBridge);
  const state = useDesktopState(resolvedBridge);
  const overlay = useCanvasOverlayController(state);
  const { toastPayload, showToast, dismissToast } = useAutoDismissToast();
  const visualPreset = useMemo(() => resolveMockVisualPreset(state.bridgeMode), [state.bridgeMode]);
  useMockVisualPresetSync(visualPreset, state.snapshot !== null, state.mockControls);
  const extraOverlayKey = `${overlay.stage4.flippedWidgetId ?? ""}:${overlay.stage4.pluginInspectorState?.widgetId ?? ""}:${overlay.stage4.pluginReviewState?.widgetId ?? ""}:${[...overlay.stage4.collapsedWidgetIds].sort().join(",")}`;
  const syncKey = useMemo(
    () =>
      buildCanvasSyncKey(
        state,
        overlay.menuState !== null,
        overlay.styleStudioState?.widgetId ?? null,
        toastPayload?.action !== undefined,
        extraOverlayKey,
      ),
    [state, overlay.menuState, overlay.styleStudioState, toastPayload?.action, extraOverlayKey],
  );
  const hitRegionSync = useHitRegionSync(canvasRef, state.reportHitRegions, syncKey);
  const rootStyle: CSSProperties | undefined =
    visualPreset === null ? undefined : { backgroundImage: visualPreset.wallpaperBackground };

  const handleDropBackdropImage = useCallback(
    (widgetId: string, file: File): void => {
      if (file.size > BRIDGE_CONSTANTS.MAX_INLINE_IMAGE_BYTES) {
        showToast(WIDGET_CORE_CONSTANTS.DROP_IMAGE_TOO_LARGE_TOAST);
        return;
      }
      void readImageFileAsBase64(file).then(async (imageDataBase64) => {
        if (imageDataBase64 === null || imageDataBase64.length === 0) {
          showToast(WIDGET_CORE_CONSTANTS.DROP_IMAGE_FAILED_TOAST);
          return;
        }
        const result = await state.pickBackdropAsset({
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
          overlay.handleOpenStyleStudio(widgetId, "backdrop");
        }
      });
    },
    [state.pickBackdropAsset, showToast, overlay.handleOpenStyleStudio],
  );

  const handleBatchApplied = useCallback(
    (
      presetLabel: string,
      count: number,
      previousByWidgetId: Readonly<Record<string, WidgetAppearance | null>>,
    ): void => {
      showToast(
        `已将「${presetLabel}」应用至 ${count} 个组件`,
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
          toastPayload={toastPayload}
          menuState={overlay.menuState}
          styleStudioState={overlay.styleStudioState}
          stage4={overlay.stage4}
          gridContainerRef={gridContainerRef}
          onSetEditMode={overlay.handleSetEditMode}
          onSetDrawerOpen={overlay.handleSetDrawerOpen}
          onOpenMenu={overlay.handleOpenMenu}
          onCloseMenu={overlay.closeMenu}
          onOpenStyleStudio={overlay.handleOpenStyleStudio}
          onCloseStyleStudio={overlay.closeStyleStudio}
          onOpenPromptForWidget={overlay.handleOpenPromptForWidget}
          onDropBackdropImage={handleDropBackdropImage}
          onBatchApplied={handleBatchApplied}
          onDismissToast={dismissToast}
          onSnapPreviewChange={overlay.setSnapPreview}
          onHoverChange={hitRegionSync.syncNow}
          onSyncHitRegions={hitRegionSync.syncNow}
          onSetDragging={hitRegionSync.setDragging}
          onNotifyToast={showToast}
          onExportWidget={handleExportWidget}
        />
      )}
    </div>
  );
}

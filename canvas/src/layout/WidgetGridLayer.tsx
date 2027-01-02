// 渲染桌面主网格区域内的小组件宿主列表、退出幽灵轮廓层与吸附预览虚框。
import type { GridRect, RustPluginSummary, StateSnapshot, WidgetInstance } from "@bridge/types";
import { isRustPluginForgeTool } from "@features/prompt-bar/assistantTraceModel";
import type { DesktopStateHandle } from "@store/useDesktopState";
import {
  type ContextMenuAnchor,
  WidgetHost,
  type WidgetSpotlightMode,
} from "@widgets/core/WidgetHost";
import { WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import { defaultWidgetRegistry } from "@widgets/schema/index";
import type { CSSProperties, RefObject } from "react";
import { ExitingWidgetLayer } from "./ExitingWidgetLayer";
import { GhostForgeCard } from "./GhostForgeCard";
import { SnapPreviewGhost } from "./SnapPreviewGhost";
import { useExitingWidgets } from "./useExitingWidgets";

/** 桌面主网格内容层组件属性契约。 */
export interface WidgetGridLayerProps {
  snapshot: StateSnapshot;
  state: DesktopStateHandle;
  snapPreview: GridRect | null;
  flippedWidgetId: string | null;
  spotlightWidgetId: string | null;
  collapsedWidgetIds: ReadonlySet<string>;
  gridContainerRef: RefObject<HTMLElement | null>;
  onOpenMenu: (widgetId: string, anchor: ContextMenuAnchor) => void;
  onOpenStyleStudio: (widgetId: string) => void;
  onOpenPluginInspector: (widgetId: string) => void;
  onOpenSecurityReview: (widgetId: string, pluginId: string) => void;
  onCloseCardBack: () => void;
  onToggleCollapse: (widgetId: string) => void;
  onDiagnosePluginWithAI: (widgetId: string, plugin: RustPluginSummary) => void;
  onOpenPromptForWidget?: (widgetId: string) => void;
  onDropBackdropImage: (widgetId: string, file: File) => void;
  onSnapPreviewChange: (preview: GridRect | null) => void;
  onHoverChange: (widgetId: string, isHovered: boolean) => void;
  onSyncHitRegions: () => void;
  onSetDragging: (isDragging: boolean) => void;
  onNotifyToast: (message: string) => void;
}

/** 根据网格配置生成画布主网格布局 CSS 样式对象。 */
export function buildGridStyle(snapshot: StateSnapshot): CSSProperties {
  return {
    display: "grid",
    gridTemplateColumns: `repeat(${snapshot.grid.columns}, minmax(0, 1fr))`,
    gridTemplateRows: `repeat(${snapshot.grid.rows}, minmax(0, 1fr))`,
    gap: `${snapshot.grid.cellGapPx}px`,
    padding: `${snapshot.grid.safePaddingPx}px`,
  };
}

/** 解析指定小组件对应的液态玻璃微染主色供退出幽灵轮廓复用。 */
function resolveWidgetGlassTint(widget: WidgetInstance): string | null {
  if (widget.renderMode === "sandbox") {
    return WIDGET_CORE_CONSTANTS.SANDBOX_GLASS_TINT_HEX;
  }
  return defaultWidgetRegistry.resolve(widget.spec.template)?.getGlassTintHex() ?? null;
}

/** 根据当前聚光目标解析单个小组件的 M7 焦点高亮或柔和退暗模式。 */
function resolveSpotlightMode(
  spotlightWidgetId: string | null,
  widgetId: string,
): WidgetSpotlightMode | undefined {
  if (spotlightWidgetId === null) {
    return undefined;
  }
  return spotlightWidgetId === widgetId ? "focused" : "dimmed";
}

/** 提取正在运行中的 Rust 插件锻造工具步骤提示文案供桌面锻造骨架卡展示。 */
function resolveActiveForgeMessage(state: DesktopStateHandle): string | null {
  const runningStep = state.liveToolProgress.find(
    (step) => isRustPluginForgeTool(step.tool) && step.status === "running",
  );
  return runningStep?.summary ?? null;
}

/** 拼装单个小组件宿主共享的插件、交互与网格回写回调属性对象。 */
function buildWidgetHostCallbacks(props: WidgetGridLayerProps) {
  const { state } = props;
  return {
    onToggleLock: (widgetId: string) => void state.toggleWidgetLock(widgetId),
    onToggleCollapse: props.onToggleCollapse,
    onOpenStyleStudio: props.onOpenStyleStudio,
    onOpenPluginInspector: props.onOpenPluginInspector,
    onOpenSecurityReview: props.onOpenSecurityReview,
    onCloseCardBack: props.onCloseCardBack,
    onDiagnosePluginWithAI: props.onDiagnosePluginWithAI,
    onDropBackdropImage: props.onDropBackdropImage,
    onApprovePlugin: state.approvePlugin,
    onSetPluginEnabled: state.setPluginEnabled,
    onRemovePlugin: state.removePlugin,
    onInvokePluginCommand: state.invokePluginCommand,
    onUpdatePluginConfig: state.updatePluginConfig,
    onGetPluginLogs: state.getPluginLogs,
    onRollbackPlugin: state.rollbackPlugin,
    ...(props.onOpenPromptForWidget === undefined
      ? {}
      : { onTweakPrompt: props.onOpenPromptForWidget }),
    onOpenContextMenu: props.onOpenMenu,
    onInvokeAction: state.invokeAction,
    onUpdateState: state.updateWidgetState,
    onRefreshSignals: () => state.refreshSignals(),
    onCommitPlacement: (widgetId: string, grid: GridRect, locked: boolean) =>
      void state.updateWidgetPlacement(widgetId, grid, locked),
    onSnapPreviewChange: props.onSnapPreviewChange,
    onHoverChange: props.onHoverChange,
    onSyncHitRegions: props.onSyncHitRegions,
    onSetDragging: props.onSetDragging,
    onNotifyToast: props.onNotifyToast,
  };
}

/** 渲染桌面主网格内的单个小组件宿主项。 */
function WidgetGridItem({
  widget,
  gridProps,
  callbacks,
}: {
  widget: WidgetInstance;
  gridProps: WidgetGridLayerProps;
  callbacks: ReturnType<typeof buildWidgetHostCallbacks>;
}) {
  const { snapshot, state } = gridProps;
  const pluginId = widget.pluginId;
  const isPluginPending =
    pluginId !== undefined && pluginId !== null && state.pendingPluginIds.has(pluginId);
  const appearancePreview = state.previewAppearances[widget.id];
  const spotlightMode = resolveSpotlightMode(gridProps.spotlightWidgetId, widget.id);
  return (
    <WidgetHost
      widget={widget}
      allWidgets={snapshot.widgets}
      grid={snapshot.grid}
      gridContainerRef={gridProps.gridContainerRef}
      signals={snapshot.signals}
      plugins={state.plugins}
      pluginSignals={state.pluginSignals}
      isPluginPending={isPluginPending}
      theme={snapshot.theme}
      {...(appearancePreview === undefined ? {} : { appearancePreview })}
      registry={defaultWidgetRegistry}
      isEditing={state.isEditMode}
      isPending={state.pendingWidgetIds.has(widget.id)}
      isFlippedToBack={gridProps.flippedWidgetId === widget.id}
      isCollapsed={gridProps.collapsedWidgetIds.has(widget.id)}
      {...(spotlightMode === undefined ? {} : { spotlightMode })}
      {...callbacks}
    />
  );
}

/** 渲染桌面主网格区域内的小组件宿主、锻造骨架卡、退出幽灵层与吸附预览虚框。 */
export function WidgetGridLayer(props: WidgetGridLayerProps) {
  const { snapshot, state, snapPreview } = props;
  const exitingWidgets = useExitingWidgets(
    snapshot.widgets,
    snapshot.theme.reducedMotion,
    resolveWidgetGlassTint,
    props.onSyncHitRegions,
  );
  const activeForgeMessage = resolveActiveForgeMessage(state);
  const callbacks = buildWidgetHostCallbacks(props);
  return (
    <main
      ref={props.gridContainerRef}
      className="pointer-events-none relative h-full w-full"
      style={buildGridStyle(snapshot)}
    >
      <SnapPreviewGhost preview={snapPreview} reducedMotion={snapshot.theme.reducedMotion} />
      <GhostForgeCard
        activeMessage={activeForgeMessage}
        grid={snapshot.grid}
        widgets={snapshot.widgets}
        reducedMotion={snapshot.theme.reducedMotion}
      />
      <ExitingWidgetLayer ghosts={exitingWidgets} />
      {snapshot.widgets.map((widget) => (
        <WidgetGridItem key={widget.id} widget={widget} gridProps={props} callbacks={callbacks} />
      ))}
    </main>
  );
}

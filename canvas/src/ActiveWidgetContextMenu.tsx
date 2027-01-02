// 解析当前目标小组件模板专属菜单项、尺寸回调与退场快照并渲染右键上下文菜单。
import type { GridRect, SafeAction, SizeHint, StateSnapshot, WidgetInstance } from "@bridge/types";
import { WidgetContextMenu } from "@features/context-menu/WidgetContextMenu";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { areGridRectsEqual, computeSizePresetGrid } from "@layout/gridGeometry";
import { useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import { type WidgetMenuItem, resolveActiveSizeTier } from "@widgets/core/BaseWidgetTemplate";
import type { ContextMenuAnchor } from "@widgets/core/WidgetHost";
import { SIZE_PRESET_GRID, SUPPORTED_SIZES_ALL } from "@widgets/core/constants";
import { defaultWidgetRegistry } from "@widgets/schema/index";
import { useMemo } from "react";

/** 当前打开的右键上下文菜单目标状态。 */
export interface OpenMenuState {
  widgetId: string;
  anchor: ContextMenuAnchor;
}

/** 右键菜单容器所需回调与状态属性集合。 */
export interface ActiveWidgetContextMenuProps {
  menuState: OpenMenuState | null;
  snapshot: StateSnapshot;
  isEditMode: boolean;
  collapsedWidgetIds?: ReadonlySet<string>;
  onSetEditMode: (editing: boolean) => void;
  onToggleLock: (widgetId: string) => void;
  onToggleCollapse?: (widgetId: string) => void;
  onCommitPlacement: (widgetId: string, grid: GridRect, locked: boolean) => void;
  onOpenStyleStudio: (widgetId: string) => void;
  onOpenPluginInspector?: (widgetId: string) => void;
  onTweakPrompt: (widgetId: string) => void;
  onExportWidget?: (widgetId: string) => void;
  onArchiveWidget: (widgetId: string) => void;
  onOpenDrawer: () => void;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<unknown>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<unknown>;
  onNotifyToast?: (message: string) => void;
  onRefreshSignals: () => Promise<void>;
  onSyncHitRegions: () => void;
  onClose: () => void;
}

/** 根据已解析小组件模板与行级右键目标标识组装专属业务菜单项列表。 */
function resolveContextMenuExtraItems(
  widget: WidgetInstance,
  activeMenuState: OpenMenuState,
  props: ActiveWidgetContextMenuProps,
): { supportedSizes: readonly SizeHint[]; extraItems: readonly WidgetMenuItem[] } {
  const template =
    widget.renderMode === "schema"
      ? defaultWidgetRegistry.resolve(widget.spec.template)
      : undefined;
  const { targetItemId } = activeMenuState.anchor;
  const extraItems =
    template === undefined
      ? []
      : template.getExtraMenuItems({
          widget,
          signals: props.snapshot.signals,
          ...(targetItemId === undefined ? {} : { targetItemId }),
          invokeAction: (action) => props.onInvokeAction(widget.id, action),
          updateState: (statePatch) => props.onUpdateState(widget.id, statePatch),
          ...(props.onNotifyToast === undefined ? {} : { onNotifyToast: props.onNotifyToast }),
          refreshSignals: props.onRefreshSignals,
        });
  return { supportedSizes: template?.supportedSizes ?? SUPPORTED_SIZES_ALL, extraItems };
}

/** 追踪当前展开及 90ms 对称退场期保留末帧快照的右键菜单目标项 Hook。 */
function useActiveMenuSnapshot(
  menuState: OpenMenuState | null,
  snapshot: StateSnapshot,
  onSyncHitRegions: () => void,
) {
  const liveWidget: WidgetInstance | undefined =
    menuState === null
      ? undefined
      : snapshot.widgets.find((item) => item.id === menuState.widgetId);
  const liveEntry = useMemo(
    () =>
      menuState !== null && liveWidget !== undefined ? { menuState, widget: liveWidget } : null,
    [menuState, liveWidget],
  );
  return useAnimatedSnapshot(
    liveEntry,
    LAYOUT_CONSTANTS.OVERLAY_EXIT_CONTEXT_MENU_MS,
    snapshot.theme.reducedMotion,
    onSyncHitRegions,
  );
}

/** 组装右键菜单条件启用的折叠、插件参数面板与导出预设可选回调映射。 */
function buildOptionalMenuHandlers(
  widget: WidgetInstance,
  snapshot: StateSnapshot,
  props: ActiveWidgetContextMenuProps,
) {
  const hasBoundPlugin =
    widget.pluginId !== undefined &&
    widget.pluginId !== null &&
    snapshot.plugins.some((item) => item.id === widget.pluginId);
  return {
    ...(props.onToggleCollapse === undefined
      ? {}
      : { onToggleCollapse: () => props.onToggleCollapse?.(widget.id) }),
    ...(hasBoundPlugin && props.onOpenPluginInspector !== undefined
      ? { onOpenPluginInspector: () => props.onOpenPluginInspector?.(widget.id) }
      : {}),
    ...(props.onExportWidget === undefined
      ? {}
      : { onExportWidget: () => props.onExportWidget?.(widget.id) }),
  };
}

/** 渲染针对指定小组件解析好模板菜单项、尺寸回调与对称退场快照的右键上下文菜单。 */
export function ActiveWidgetContextMenu(props: ActiveWidgetContextMenuProps) {
  const { snapshot, isEditMode } = props;
  const { snapshot: activeEntry, isExiting } = useActiveMenuSnapshot(
    props.menuState,
    snapshot,
    props.onSyncHitRegions,
  );
  if (activeEntry === null) {
    return null;
  }
  const { widget, menuState: activeMenuState } = activeEntry;
  const { supportedSizes, extraItems } = resolveContextMenuExtraItems(
    widget,
    activeMenuState,
    props,
  );
  const handleSelectSize = (size: SizeHint): void => {
    const others = snapshot.widgets.filter((item) => item.id !== widget.id);
    const nextGrid = computeSizePresetGrid(widget, SIZE_PRESET_GRID[size], snapshot.grid, others);
    if (!areGridRectsEqual(nextGrid, widget.grid)) {
      props.onCommitPlacement(widget.id, nextGrid, widget.locked);
    }
  };
  return (
    <WidgetContextMenu
      widget={widget}
      anchor={activeMenuState.anchor}
      isEditing={isEditMode}
      isExiting={isExiting}
      isCollapsed={props.collapsedWidgetIds?.has(widget.id) === true}
      activeSize={resolveActiveSizeTier(widget)}
      supportedSizes={supportedSizes}
      extraItems={extraItems}
      archivedCount={snapshot.archivedWidgets.length}
      onToggleEditMode={() => props.onSetEditMode(!isEditMode)}
      onToggleLock={() => props.onToggleLock(widget.id)}
      onSelectSize={handleSelectSize}
      onOpenStyleStudio={() => props.onOpenStyleStudio(widget.id)}
      onTweakPrompt={() => props.onTweakPrompt(widget.id)}
      onArchive={() => props.onArchiveWidget(widget.id)}
      onOpenDrawer={props.onOpenDrawer}
      onSyncHitRegions={props.onSyncHitRegions}
      onClose={props.onClose}
      {...buildOptionalMenuHandlers(widget, snapshot, props)}
    />
  );
}

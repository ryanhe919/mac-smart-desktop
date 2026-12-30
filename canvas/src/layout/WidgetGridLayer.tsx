// 渲染桌面主网格区域内的小组件宿主列表、退出幽灵轮廓层与吸附预览虚框。
import type { GridRect, StateSnapshot, WidgetInstance } from "@bridge/types";
import type { DesktopStateHandle } from "@store/useDesktopState";
import { type ContextMenuAnchor, WidgetHost } from "@widgets/core/WidgetHost";
import { WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import { defaultWidgetRegistry } from "@widgets/schema/index";
import type { CSSProperties, RefObject } from "react";
import { ExitingWidgetLayer } from "./ExitingWidgetLayer";
import { SnapPreviewGhost } from "./SnapPreviewGhost";
import { useExitingWidgets } from "./useExitingWidgets";

/** 桌面主网格内容层组件属性契约。 */
export interface WidgetGridLayerProps {
  snapshot: StateSnapshot;
  state: DesktopStateHandle;
  snapPreview: GridRect | null;
  gridContainerRef: RefObject<HTMLElement | null>;
  onOpenMenu: (widgetId: string, anchor: ContextMenuAnchor) => void;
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

/** 渲染桌面主网格区域内的小组件宿主、退出幽灵层与平滑跟随吸附预览虚框。 */
export function WidgetGridLayer(props: WidgetGridLayerProps) {
  const { snapshot, state, snapPreview } = props;
  const exitingWidgets = useExitingWidgets(
    snapshot.widgets,
    snapshot.theme.reducedMotion,
    resolveWidgetGlassTint,
    props.onSyncHitRegions,
  );
  return (
    <main
      ref={props.gridContainerRef}
      className="pointer-events-none relative z-20 h-full w-full"
      style={buildGridStyle(snapshot)}
    >
      <SnapPreviewGhost preview={snapPreview} reducedMotion={snapshot.theme.reducedMotion} />
      <ExitingWidgetLayer ghosts={exitingWidgets} />
      {snapshot.widgets.map((widget) => {
        const pluginId = widget.pluginId;
        const isPluginPending =
          pluginId !== undefined && pluginId !== null && state.pendingPluginIds.has(pluginId);
        return (
          <WidgetHost
            key={widget.id}
            widget={widget}
            allWidgets={snapshot.widgets}
            grid={snapshot.grid}
            gridContainerRef={props.gridContainerRef}
            signals={snapshot.signals}
            plugins={state.plugins}
            pluginSignals={state.pluginSignals}
            isPluginPending={isPluginPending}
            theme={snapshot.theme}
            registry={defaultWidgetRegistry}
            isEditing={state.isEditMode}
            isPending={state.pendingWidgetIds.has(widget.id)}
            onToggleLock={(widgetId) => void state.toggleWidgetLock(widgetId)}
            onApprovePlugin={state.approvePlugin}
            onSetPluginEnabled={state.setPluginEnabled}
            onRemovePlugin={state.removePlugin}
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
        );
      })}
    </main>
  );
}

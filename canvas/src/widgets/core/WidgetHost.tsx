// 通用小组件宿主容器，统一承载液态玻璃外壳、M1-M7 微动效、迷你胶囊折叠、插件反转调参与编辑控件。
import type {
  GridConfig,
  GridRect,
  PluginGetLogsParams,
  PluginGetLogsResult,
  PluginInvokeCommandParams,
  PluginInvokeCommandResult,
  PluginRollbackParams,
  PluginSignalsMap,
  PluginUpdateConfigParams,
  RustPluginSummary,
  SafeAction,
  SignalsMap,
  ThemeState,
  WidgetInstance,
} from "@bridge/types";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import type { AppearancePreviewEntry } from "@store/appearanceMutations";
import { type RefObject, useRef } from "react";
import { buildShellClassName, buildShellStyle } from "./WidgetHostPresentation";
import { WidgetHostSurface, ZenPillCollapsedSurface } from "./WidgetHostSurface";
import type { WidgetRegistry } from "./WidgetRegistry";
import { WIDGET_CORE_CONSTANTS } from "./constants";
import { useWidgetHostModel } from "./useWidgetHostModel";

/** 右键菜单展开锚点视口坐标与可选命中的行级条目标识。 */
export interface ContextMenuAnchor {
  x: number;
  y: number;
  targetItemId?: string;
}

/** M7 聚光环焦点模式枚举类型。 */
export type WidgetSpotlightMode = "focused" | "dimmed";

/** 通用小组件宿主组件属性契约。 */
export interface WidgetHostProps {
  widget: WidgetInstance;
  allWidgets: readonly WidgetInstance[];
  grid: GridConfig;
  gridContainerRef: RefObject<HTMLElement | null>;
  signals: SignalsMap;
  plugins?: readonly RustPluginSummary[];
  pluginSignals?: PluginSignalsMap;
  isPluginPending?: boolean;
  theme?: ThemeState;
  appearancePreview?: AppearancePreviewEntry;
  registry: WidgetRegistry;
  isEditing: boolean;
  isPending: boolean;
  isFlippedToBack?: boolean;
  isCollapsed?: boolean;
  spotlightMode?: WidgetSpotlightMode;
  onToggleLock: (widgetId: string) => void;
  onToggleCollapse?: (widgetId: string) => void;
  onOpenStyleStudio?: (widgetId: string) => void;
  onOpenPluginInspector?: (widgetId: string) => void;
  onOpenSecurityReview?: (widgetId: string, pluginId: string) => void;
  onCloseCardBack?: () => void;
  onDiagnosePluginWithAI?: (widgetId: string, plugin: RustPluginSummary) => void;
  onDropBackdropImage?: (widgetId: string, file: File) => void;
  onApprovePlugin?: (pluginId: string) => Promise<void>;
  onSetPluginEnabled?: (pluginId: string, enabled: boolean) => Promise<void>;
  onRemovePlugin?: (pluginId: string) => Promise<void>;
  onInvokePluginCommand?: (params: PluginInvokeCommandParams) => Promise<PluginInvokeCommandResult>;
  onUpdatePluginConfig?: (params: PluginUpdateConfigParams) => Promise<boolean>;
  onGetPluginLogs?: (params: PluginGetLogsParams) => Promise<PluginGetLogsResult | null>;
  onRollbackPlugin?: (params: PluginRollbackParams) => Promise<boolean>;
  onOpenContextMenu: (widgetId: string, anchor: ContextMenuAnchor) => void;
  onTweakPrompt?: (widgetId: string) => void;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<unknown>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<unknown>;
  onRefreshSignals: () => Promise<void>;
  onCommitPlacement: (widgetId: string, grid: GridRect, locked: boolean) => void;
  onSnapPreviewChange: (preview: GridRect | null) => void;
  onHoverChange?: (widgetId: string, isHovered: boolean) => void;
  onSyncHitRegions: () => void;
  onSetDragging: (isDragging: boolean) => void;
  onNotifyToast: (message: string) => void;
}

/** 根据折叠态分发渲染迷你胶囊表面或完整小组件液态玻璃卡片表面。 */
function WidgetHostSurfaceSwitch({
  props,
  model,
  isCollapsed,
  motionRef,
  contentRef,
}: {
  props: WidgetHostProps;
  model: ReturnType<typeof useWidgetHostModel>;
  isCollapsed: boolean;
  motionRef: RefObject<HTMLDivElement | null>;
  contentRef: RefObject<HTMLDivElement | null>;
}) {
  if (isCollapsed) {
    return (
      <ZenPillCollapsedSurface
        props={props}
        template={model.template}
        boundPlugin={model.boundPlugin}
        resolvedAppearance={model.resolvedAppearance}
        resolvedTheme={model.resolvedTheme}
        isBlurPreviewing={model.isBlurPreviewing}
        surfaceEnterStyle={model.surfaceEnterStyle}
        gestures={model.gestures}
        isDesktopHovered={model.hover.isDesktopHovered}
      />
    );
  }
  return (
    <WidgetHostSurface
      props={props}
      template={model.template}
      boundPlugin={model.boundPlugin}
      actionContext={model.actionContext}
      presentation={model.presentation}
      resolvedAppearance={model.resolvedAppearance}
      isBlurPreviewing={model.isBlurPreviewing}
      resolvedTheme={model.resolvedTheme}
      isFullBleed={model.isFullBleed}
      surfaceEnterStyle={model.surfaceEnterStyle}
      gestures={model.gestures}
      layoutMotion={model.layoutMotion}
      imageDrop={model.imageDrop}
      flip={model.flip}
      isDesktopHovered={model.hover.isDesktopHovered}
      externalPointerHandlerRef={model.externalPointerHandlerRef}
      onPointerTilt={model.tilt.handlePointerTilt}
      motionRef={motionRef}
      contentRef={contentRef}
    />
  );
}

/** 渲染无冗余窗口标题栏的 Apple 原生桌面小组件通用宿主外壳。 */
export function WidgetHost(props: WidgetHostProps) {
  const { widget } = props;
  const isCollapsed = props.isCollapsed === true;
  const cardRef = useRef<HTMLDivElement | null>(null);
  const motionRef = useRef<HTMLDivElement | null>(null);
  const contentRef = useRef<HTMLDivElement | null>(null);
  const model = useWidgetHostModel(props, cardRef, motionRef, contentRef);
  const cornerRadius = isCollapsed
    ? WIDGET_CORE_CONSTANTS.ZEN_PILL_CORNER_RADIUS_PX
    : model.resolvedAppearance.cornerRadiusPx;

  return (
    <div
      ref={cardRef}
      data-widget-id={widget.id}
      data-locked={String(widget.locked)}
      data-collapsed={isCollapsed ? "true" : undefined}
      data-spotlight={props.spotlightMode}
      data-flipping={model.flip.isFlipping ? "true" : undefined}
      data-active-layer={model.tilt.isActiveLayer || model.flip.isFlipping ? "true" : undefined}
      data-hit-region="true"
      data-hit-untransformed={
        model.flip.isFlipping ? LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE : undefined
      }
      data-hit-id={widget.id}
      data-corner-radius={String(cornerRadius)}
      data-glass-style={model.resolvedAppearance.hitGlassStyle}
      data-tint-color={model.resolvedAppearance.hitTintColor ?? undefined}
      data-hovered={String(model.hover.isDesktopHovered)}
      className={buildShellClassName(
        model.gestures.isInteracting,
        model.layoutMotion.isAnimating,
        isCollapsed,
      )}
      style={buildShellStyle(widget.grid, model.gestures.dragOffset, model.gestures.resizeSize)}
      onMouseEnter={model.hover.handleMouseEnter}
      onMouseLeave={model.hover.handleMouseLeave}
    >
      <WidgetHostSurfaceSwitch
        props={props}
        model={model}
        isCollapsed={isCollapsed}
        motionRef={motionRef}
        contentRef={contentRef}
      />
    </div>
  );
}

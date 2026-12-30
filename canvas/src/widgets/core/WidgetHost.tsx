// 通用小组件宿主容器，结合模板注册表统一承载液态玻璃外壳、FLIP 布局动效、右键菜单与编辑态拖拽缩放。
import type {
  GridConfig,
  GridRect,
  PluginSignalsMap,
  RustPluginSummary,
  SafeAction,
  SignalsMap,
  ThemeState,
  WidgetInstance,
} from "@bridge/types";
import { GlassSurface } from "@design-system/GlassSurface";
import { type WidgetLayoutMotionState, useWidgetLayoutMotion } from "@layout/useWidgetLayoutMotion";
import { DEFAULT_SANDBOX_THEME } from "@widgets/sandbox/constants";
import { hasEmbeddedSandboxTitle } from "@widgets/sandbox/sandboxDocument";
import {
  type MouseEventHandler,
  type RefObject,
  useCallback,
  useEffect,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import type { BaseWidgetTemplate, WidgetActionContext } from "./BaseWidgetTemplate";
import { WidgetEditControls } from "./WidgetEditControls";
import {
  type WidgetPresentation,
  WidgetSurfaceContent,
  type WidgetSurfaceStyle,
  buildShellClassName,
  buildShellStyle,
  buildSurfaceClassName,
  buildSurfaceEnterStyle,
  resolveContextMenuItemId,
  resolveWidgetColors,
  resolveWidgetPresentation,
} from "./WidgetHostPresentation";
import type { WidgetRegistry } from "./WidgetRegistry";
import { WIDGET_CORE_CONSTANTS } from "./constants";
import { type WidgetGestureHandle, useWidgetGestures } from "./useWidgetGestures";

/** 右键菜单展开锚点视口坐标与可选命中的行级条目标识。 */
export interface ContextMenuAnchor {
  x: number;
  y: number;
  targetItemId?: string;
}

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
  registry: WidgetRegistry;
  isEditing: boolean;
  isPending: boolean;
  onToggleLock: (widgetId: string) => void;
  onApprovePlugin?: (pluginId: string) => Promise<void>;
  onSetPluginEnabled?: (pluginId: string, enabled: boolean) => Promise<void>;
  onRemovePlugin?: (pluginId: string) => Promise<void>;
  onOpenContextMenu: (widgetId: string, anchor: ContextMenuAnchor) => void;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<void>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<void>;
  onRefreshSignals: () => Promise<void>;
  onCommitPlacement: (widgetId: string, grid: GridRect, locked: boolean) => void;
  onSnapPreviewChange: (preview: GridRect | null) => void;
  onHoverChange?: (widgetId: string, isHovered: boolean) => void;
  onSyncHitRegions: () => void;
  onSetDragging: (isDragging: boolean) => void;
  onNotifyToast: (message: string) => void;
}

/** 小组件动效内壳与玻璃卡片组合子组件属性契约。 */
interface WidgetHostSurfaceProps {
  props: WidgetHostProps;
  template: BaseWidgetTemplate | undefined;
  actionContext: WidgetActionContext;
  presentation: WidgetPresentation;
  tintHex: string | null;
  accentHex: string | null;
  isFullBleed: boolean;
  surfaceEnterStyle: WidgetSurfaceStyle;
  gestures: WidgetGestureHandle;
  layoutMotion: WidgetLayoutMotionState;
  isDesktopHovered: boolean;
  motionRef: RefObject<HTMLDivElement | null>;
  contentRef: RefObject<HTMLDivElement | null>;
}

/** 管理桌面常态小组件指针悬浮状态并在变更后立即同步原生热区。 */
function useDesktopHoverState(
  widgetId: string,
  isEditing: boolean,
  isInteracting: boolean,
  onHoverChange: ((widgetId: string, isHovered: boolean) => void) | undefined,
  onSyncHitRegions: () => void,
): {
  isDesktopHovered: boolean;
  handleMouseEnter: MouseEventHandler<HTMLDivElement>;
  handleMouseLeave: MouseEventHandler<HTMLDivElement>;
} {
  const [isHovered, setIsHovered] = useState<boolean>(false);
  const prevEffectiveRef = useRef<boolean>(false);
  const isDesktopHovered = isHovered && !isEditing && !isInteracting;

  useEffect(() => {
    if (isEditing || isInteracting) {
      setIsHovered(false);
    }
  }, [isEditing, isInteracting]);

  useLayoutEffect(() => {
    if (prevEffectiveRef.current === isDesktopHovered) {
      return;
    }
    prevEffectiveRef.current = isDesktopHovered;
    if (onHoverChange !== undefined) {
      onHoverChange(widgetId, isDesktopHovered);
    } else {
      onSyncHitRegions();
    }
  }, [isDesktopHovered, widgetId, onHoverChange, onSyncHitRegions]);

  const handleMouseEnter = useCallback(() => {
    if (!isEditing && !isInteracting) {
      setIsHovered(true);
    }
  }, [isEditing, isInteracting]);

  const handleMouseLeave = useCallback(() => {
    setIsHovered(false);
  }, []);

  return { isDesktopHovered, handleMouseEnter, handleMouseLeave };
}

/** 构造绑定当前小组件标识的模板动作与持久化回调上下文。 */
function useWidgetActionContext(props: WidgetHostProps): WidgetActionContext {
  const { widget, signals, onInvokeAction, onUpdateState, onRefreshSignals } = props;
  return useMemo(
    () => ({
      widget,
      signals,
      invokeAction: (action) => onInvokeAction(widget.id, action),
      updateState: (statePatch) => onUpdateState(widget.id, statePatch),
      refreshSignals: onRefreshSignals,
    }),
    [widget, signals, onInvokeAction, onUpdateState, onRefreshSignals],
  );
}

/** 缓存隔离沙箱微组件的内嵌标题检测结果，避免高频交互重渲染重复扫描 HTML。 */
function useEmbeddedSandboxTitle(widget: WidgetInstance): boolean {
  const sandboxHtml = widget.renderMode === "sandbox" ? widget.sandbox.html : null;
  return useMemo(
    () => (sandboxHtml === null ? false : hasEmbeddedSandboxTitle(sandboxHtml, widget.title)),
    [sandboxHtml, widget.title],
  );
}

/** 构造小组件玻璃卡片右键菜单打开回调并透传命中的行级条目标识。 */
function buildContextMenuHandler(
  widgetId: string,
  onOpenContextMenu: (widgetId: string, anchor: ContextMenuAnchor) => void,
): MouseEventHandler<HTMLElement> {
  return (event) => {
    event.preventDefault();
    event.stopPropagation();
    const targetItemId = resolveContextMenuItemId(event.target);
    onOpenContextMenu(widgetId, {
      x: event.clientX,
      y: event.clientY,
      ...(targetItemId === undefined ? {} : { targetItemId }),
    });
  };
}

/** 渲染承载 FLIP 动效内壳、液态玻璃卡片主体、内容反缩放框与编辑态控件的内部层。 */
function WidgetHostSurface(surfaceProps: WidgetHostSurfaceProps) {
  const { props, template, actionContext, presentation, gestures, layoutMotion } = surfaceProps;
  const { widget, isEditing, isPending } = props;
  const surfaceClassName = buildSurfaceClassName({
    isEditing,
    locked: widget.locked,
    isInteracting: gestures.isInteracting,
    isHovered: surfaceProps.isDesktopHovered,
    isFullBleed: surfaceProps.isFullBleed,
    isRelocating: layoutMotion.isRelocating,
  });

  return (
    <div
      ref={surfaceProps.motionRef}
      className="sd-widget-motion"
      data-widget-motion={layoutMotion.motionKind}
    >
      <GlassSurface
        tier={gestures.isInteracting ? "regular" : "subtle"}
        tintColor={surfaceProps.tintHex}
        accentColor={surfaceProps.accentHex}
        hitRegion={false}
        ariaLabel={widget.title}
        style={surfaceProps.surfaceEnterStyle}
        className={surfaceClassName}
        onContextMenu={buildContextMenuHandler(widget.id, props.onOpenContextMenu)}
        onDoubleClick={() =>
          !isEditing ? template?.handlePrimaryDoubleClick?.(actionContext) : undefined
        }
        onPointerDown={gestures.handleCardPointerDown}
      >
        <WidgetSurfaceContent
          contentRef={surfaceProps.contentRef}
          presentation={presentation}
          isEditing={isEditing}
        />
      </GlassSurface>
      <WidgetEditControls
        title={widget.title}
        locked={widget.locked}
        isEditing={isEditing}
        isPending={isPending}
        isResizing={gestures.isResizing}
        onToggleLock={() => props.onToggleLock(widget.id)}
        onResizePointerDown={gestures.handleResizePointerDown}
      />
    </div>
  );
}

/** 驱动单个小组件宿主的手势、布局动效与悬浮状态聚合控制器 Hook。 */
function useWidgetHostInteractions(
  props: WidgetHostProps,
  resolvedTheme: ThemeState,
  cardRef: RefObject<HTMLDivElement | null>,
  motionRef: RefObject<HTMLDivElement | null>,
  contentRef: RefObject<HTMLDivElement | null>,
) {
  const { widget, isEditing } = props;
  const gestures = useWidgetGestures({
    widget,
    allWidgets: props.allWidgets,
    grid: props.grid,
    gridContainerRef: props.gridContainerRef,
    cardRef,
    isEditing,
    onSyncHitRegions: props.onSyncHitRegions,
    onSetDragging: props.onSetDragging,
    onSnapPreviewChange: props.onSnapPreviewChange,
    onCommitPlacement: props.onCommitPlacement,
    onNotifyToast: props.onNotifyToast,
  });
  const layoutMotion = useWidgetLayoutMotion({
    grid: widget.grid,
    gridContainerRef: props.gridContainerRef,
    shellRef: cardRef,
    motionRef,
    contentRef,
    isInteracting: gestures.isInteracting,
    isResizing: gestures.isResizing,
    dragOffset: gestures.dragOffset,
    resizeSize: gestures.resizeSize,
    reducedMotion: resolvedTheme.reducedMotion,
    onSyncHitRegions: props.onSyncHitRegions,
    onSetDragging: props.onSetDragging,
  });
  const hover = useDesktopHoverState(
    widget.id,
    isEditing,
    gestures.isInteracting,
    props.onHoverChange,
    props.onSyncHitRegions,
  );
  return { gestures, layoutMotion, hover };
}

/** 汇总小组件宿主所需的模板、配色、去重标题、错峰入场与交互句柄模型。 */
function useWidgetHostModel(
  props: WidgetHostProps,
  cardRef: RefObject<HTMLDivElement | null>,
  motionRef: RefObject<HTMLDivElement | null>,
  contentRef: RefObject<HTMLDivElement | null>,
) {
  const { widget, registry, isEditing } = props;
  const resolvedTheme = props.theme ?? DEFAULT_SANDBOX_THEME;
  const actionContext = useWidgetActionContext(props);
  const template =
    widget.renderMode === "schema" ? registry.resolve(widget.spec.template) : undefined;
  const { tintHex, accentHex } = resolveWidgetColors(widget, template);
  const { gestures, layoutMotion, hover } = useWidgetHostInteractions(
    props,
    resolvedTheme,
    cardRef,
    motionRef,
    contentRef,
  );
  const embeddedTitle = useEmbeddedSandboxTitle(widget);
  const boundPlugin =
    widget.pluginId !== undefined && widget.pluginId !== null
      ? props.plugins?.find((item) => item.id === widget.pluginId)
      : undefined;
  const presentation = resolveWidgetPresentation({
    widget,
    template,
    actionContext,
    theme: resolvedTheme,
    embeddedTitle,
    isEditing,
    isInteracting: gestures.isInteracting,
    boundPlugin,
    pluginSignals: props.pluginSignals,
    isPluginPending: props.isPluginPending,
    onApprovePlugin: props.onApprovePlugin,
    onSetPluginEnabled: props.onSetPluginEnabled,
    onRemovePlugin: props.onRemovePlugin,
    onInvokeAction: props.onInvokeAction,
    onUpdateState: props.onUpdateState,
  });
  return {
    template,
    actionContext,
    tintHex,
    accentHex,
    isFullBleed: template?.isFullBleed() ?? false,
    surfaceEnterStyle: buildSurfaceEnterStyle(widget.grid, resolvedTheme.reducedMotion),
    gestures,
    layoutMotion,
    hover,
    presentation,
  };
}

/** 渲染无冗余窗口标题栏的 Apple 原生桌面小组件通用宿主外壳。 */
export function WidgetHost(props: WidgetHostProps) {
  const { widget } = props;
  const cardRef = useRef<HTMLDivElement | null>(null);
  const motionRef = useRef<HTMLDivElement | null>(null);
  const contentRef = useRef<HTMLDivElement | null>(null);
  const model = useWidgetHostModel(props, cardRef, motionRef, contentRef);
  const glassStyle = model.gestures.isInteracting
    ? WIDGET_CORE_CONSTANTS.GLASS_STYLE_DRAGGING
    : WIDGET_CORE_CONSTANTS.GLASS_STYLE_IDLE;

  return (
    <div
      ref={cardRef}
      data-widget-id={widget.id}
      data-locked={String(widget.locked)}
      data-hit-region="true"
      data-hit-id={widget.id}
      data-corner-radius={String(WIDGET_CORE_CONSTANTS.OUTER_CORNER_RADIUS_PX)}
      data-glass-style={glassStyle}
      data-tint-color={model.tintHex ?? undefined}
      data-hovered={String(model.hover.isDesktopHovered)}
      className={buildShellClassName(model.gestures.isInteracting, model.layoutMotion.isAnimating)}
      style={buildShellStyle(widget.grid, model.gestures.dragOffset, model.gestures.resizeSize)}
      onMouseEnter={model.hover.handleMouseEnter}
      onMouseLeave={model.hover.handleMouseLeave}
    >
      <WidgetHostSurface
        props={props}
        template={model.template}
        actionContext={model.actionContext}
        presentation={model.presentation}
        tintHex={model.tintHex}
        accentHex={model.accentHex}
        isFullBleed={model.isFullBleed}
        surfaceEnterStyle={model.surfaceEnterStyle}
        gestures={model.gestures}
        layoutMotion={model.layoutMotion}
        isDesktopHovered={model.hover.isDesktopHovered}
        motionRef={motionRef}
        contentRef={contentRef}
      />
    </div>
  );
}

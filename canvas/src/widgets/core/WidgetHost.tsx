// 通用小组件宿主容器，结合模板注册表统一承载液态玻璃外壳、右键菜单与编辑态拖拽缩放。
import type {
  GridConfig,
  GridRect,
  SafeAction,
  SignalsMap,
  ThemeState,
  WidgetInstance,
} from "@bridge/types";
import { GlassSurface } from "@design-system/GlassSurface";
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
import type { WidgetActionContext } from "./BaseWidgetTemplate";
import { WidgetEditControls } from "./WidgetEditControls";
import {
  WidgetSurfaceContent,
  buildShellStyle,
  buildSurfaceClassName,
  buildSurfaceEnterStyle,
  resolveContextMenuItemId,
  resolveWidgetColors,
  resolveWidgetPresentation,
} from "./WidgetHostPresentation";
import type { WidgetRegistry } from "./WidgetRegistry";
import { WIDGET_CORE_CONSTANTS } from "./constants";
import { useWidgetGestures } from "./useWidgetGestures";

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
  theme?: ThemeState;
  registry: WidgetRegistry;
  isEditing: boolean;
  isPending: boolean;
  onToggleLock: (widgetId: string) => void;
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

/** 计算小组件宿主壳与玻璃表面所需的实时玻璃样式、几何定位和状态类名集合。 */
function buildWidgetHostStyles(
  widget: WidgetInstance,
  isEditing: boolean,
  isFullBleed: boolean,
  reducedMotion: boolean,
  isHovered: boolean,
  gestures: ReturnType<typeof useWidgetGestures>,
) {
  return {
    glassStyle: gestures.isInteracting
      ? WIDGET_CORE_CONSTANTS.GLASS_STYLE_DRAGGING
      : WIDGET_CORE_CONSTANTS.GLASS_STYLE_IDLE,
    shellClassName: gestures.isInteracting
      ? "sd-widget-shell sd-widget-dragging"
      : "sd-widget-shell",
    shellStyle: buildShellStyle(widget.grid, gestures.dragOffset, gestures.resizeSize),
    surfaceEnterStyle: buildSurfaceEnterStyle(widget.grid, reducedMotion),
    surfaceClassName: buildSurfaceClassName(
      isEditing,
      widget.locked,
      gestures.isInteracting,
      isHovered,
      isFullBleed,
    ),
  };
}

/** 缓存隔离沙箱微组件的内嵌标题检测结果，避免高频交互重渲染重复扫描 HTML。 */
function useEmbeddedSandboxTitle(widget: WidgetInstance): boolean {
  const sandboxHtml = widget.renderMode === "sandbox" ? widget.sandbox.html : null;
  return useMemo(
    () => (sandboxHtml === null ? false : hasEmbeddedSandboxTitle(sandboxHtml, widget.title)),
    [sandboxHtml, widget.title],
  );
}

/** 构造小组件玻璃卡片右键菜单打开回调并附带命中的行级条目标识。 */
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

/** 封装小组件拖拽与缩放手势钩子调用以精简宿主模型组装逻辑。 */
function useHostGestures(props: WidgetHostProps, cardRef: RefObject<HTMLDivElement | null>) {
  return useWidgetGestures({
    widget: props.widget,
    allWidgets: props.allWidgets,
    grid: props.grid,
    gridContainerRef: props.gridContainerRef,
    cardRef,
    isEditing: props.isEditing,
    onSyncHitRegions: props.onSyncHitRegions,
    onSetDragging: props.onSetDragging,
    onSnapPreviewChange: props.onSnapPreviewChange,
    onCommitPlacement: props.onCommitPlacement,
    onNotifyToast: props.onNotifyToast,
  });
}

/** 汇总小组件宿主所需的模板解析、手势、悬浮、缓存去重标题与交互样式状态。 */
function useWidgetHostModel(props: WidgetHostProps, cardRef: RefObject<HTMLDivElement | null>) {
  const { widget, registry, isEditing } = props;
  const actionContext = useWidgetActionContext(props);
  const template =
    widget.renderMode === "schema" ? registry.resolve(widget.spec.template) : undefined;
  const { tintHex, accentHex } = resolveWidgetColors(widget, template);
  const gestures = useHostGestures(props, cardRef);
  const hover = useDesktopHoverState(
    widget.id,
    isEditing,
    gestures.isInteracting,
    props.onHoverChange,
    props.onSyncHitRegions,
  );
  const embeddedTitle = useEmbeddedSandboxTitle(widget);
  const effectiveTheme = props.theme ?? DEFAULT_SANDBOX_THEME;
  const presentation = resolveWidgetPresentation({
    widget,
    template,
    actionContext,
    theme: effectiveTheme,
    embeddedTitle,
    isEditing,
    isInteracting: gestures.isInteracting,
    onInvokeAction: props.onInvokeAction,
    onUpdateState: props.onUpdateState,
  });
  const styles = buildWidgetHostStyles(
    widget,
    isEditing,
    template?.isFullBleed() ?? false,
    effectiveTheme.reducedMotion,
    hover.isDesktopHovered,
    gestures,
  );
  const handleDoubleClick = () => {
    if (!isEditing) {
      template?.handlePrimaryDoubleClick?.(actionContext);
    }
  };
  return { tintHex, accentHex, gestures, hover, presentation, handleDoubleClick, ...styles };
}

/** 渲染无冗余窗口标题栏的 Apple 原生桌面小组件通用宿主外壳。 */
export function WidgetHost(props: WidgetHostProps) {
  const { widget, isEditing, isPending } = props;
  const cardRef = useRef<HTMLDivElement | null>(null);
  const model = useWidgetHostModel(props, cardRef);

  return (
    <div
      ref={cardRef}
      data-widget-id={widget.id}
      data-locked={String(widget.locked)}
      data-hit-region="true"
      data-hit-id={widget.id}
      data-corner-radius={String(WIDGET_CORE_CONSTANTS.OUTER_CORNER_RADIUS_PX)}
      data-glass-style={model.glassStyle}
      data-tint-color={model.tintHex ?? undefined}
      data-hovered={String(model.hover.isDesktopHovered)}
      className={model.shellClassName}
      style={model.shellStyle}
      onMouseEnter={model.hover.handleMouseEnter}
      onMouseLeave={model.hover.handleMouseLeave}
    >
      <GlassSurface
        tier={model.gestures.isInteracting ? "regular" : "subtle"}
        tintColor={model.tintHex}
        accentColor={model.accentHex}
        hitRegion={false}
        ariaLabel={widget.title}
        style={model.surfaceEnterStyle}
        className={model.surfaceClassName}
        onContextMenu={buildContextMenuHandler(widget.id, props.onOpenContextMenu)}
        onDoubleClick={model.handleDoubleClick}
        onPointerDown={model.gestures.handleCardPointerDown}
      >
        <WidgetSurfaceContent presentation={model.presentation} isEditing={isEditing} />
      </GlassSurface>
      <WidgetEditControls
        title={widget.title}
        locked={widget.locked}
        isEditing={isEditing}
        isPending={isPending}
        isResizing={model.gestures.isResizing}
        onToggleLock={() => props.onToggleLock(widget.id)}
        onResizePointerDown={model.gestures.handleResizePointerDown}
      />
    </div>
  );
}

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
import { CubeIcon } from "@design-system/Icons";
import { SandboxWidgetHost } from "@widgets/sandbox/SandboxWidgetHost";
import { DEFAULT_SANDBOX_THEME } from "@widgets/sandbox/constants";
import {
  type CSSProperties,
  type MouseEventHandler,
  type ReactNode,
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
import type { WidgetRegistry } from "./WidgetRegistry";
import { WIDGET_CORE_CONSTANTS } from "./constants";
import { type DragPixelOffset, type ResizePixelSize, useWidgetGestures } from "./useWidgetGestures";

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

/** 渲染顶部 11px 极轻语义微标行及右侧可选状态微胶囊槽位（无底色无分割线）。 */
function WidgetEyebrow({
  label,
  icon,
  trailing,
}: {
  label: string;
  icon: ReactNode;
  trailing: ReactNode;
}) {
  return (
    <div className="mb-2 flex shrink-0 items-center justify-between gap-1.5">
      <div className="flex min-w-0 items-center gap-1 text-[11px] leading-[14px] font-semibold tracking-[0.02em] sd-text-secondary">
        {icon}
        <span className="sd-truncate">{label}</span>
      </div>
      {trailing}
    </div>
  );
}

/** 根据小组件模式与注册模板解析顶标文案、左右微标和业务主体节点。 */
function resolveWidgetPresentation(
  widget: WidgetInstance,
  template: BaseWidgetTemplate | undefined,
  actionContext: WidgetActionContext,
  theme: ThemeState,
  isEditing: boolean,
  isInteracting: boolean,
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<void>,
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<void>,
): {
  eyebrowLabel: string | null;
  eyebrowIcon: ReactNode;
  eyebrowTrailing: ReactNode;
  bodyNode: ReactNode;
} {
  if (widget.renderMode === "sandbox") {
    return {
      eyebrowLabel: widget.title,
      eyebrowIcon: <CubeIcon size={12} className="sd-eyebrow-icon-sandbox shrink-0" />,
      eyebrowTrailing: null,
      bodyNode: (
        <SandboxWidgetHost
          widget={widget}
          signals={actionContext.signals}
          theme={theme}
          isEditing={isEditing}
          isInteracting={isInteracting}
          onInvokeAction={onInvokeAction}
          onUpdateState={onUpdateState}
        />
      ),
    };
  }
  if (template === undefined) {
    return {
      eyebrowLabel: widget.title,
      eyebrowIcon: null,
      eyebrowTrailing: null,
      bodyNode: (
        <div className="text-[12px] leading-[16px] sd-text-secondary">
          {WIDGET_CORE_CONSTANTS.UNKNOWN_TEMPLATE_FALLBACK}
        </div>
      ),
    };
  }
  const renderContext = { ...actionContext, isEditing };
  return {
    eyebrowLabel: template.getEyebrowLabel(widget),
    eyebrowIcon: template.renderEyebrowIcon(),
    eyebrowTrailing: template.renderEyebrowTrailing?.(renderContext) ?? null,
    bodyNode: template.renderBody(renderContext),
  };
}

/** 计算宿主容器在网格坐标与拖拽缩放实时状态下的布局样式。 */
function buildShellStyle(
  grid: GridRect,
  dragOffset: DragPixelOffset | null,
  resizeSize: ResizePixelSize | null,
): CSSProperties {
  const base: CSSProperties = {
    gridColumn: `${grid.x + 1} / span ${grid.w}`,
    gridRow: `${grid.y + 1} / span ${grid.h}`,
  };
  if (dragOffset !== null) {
    return {
      ...base,
      transform: `translate3d(${dragOffset.dx}px, ${dragOffset.dy}px, 0) scale(${WIDGET_CORE_CONSTANTS.DRAG_SCALE})`,
      zIndex: 35,
    };
  }
  if (resizeSize !== null) {
    return {
      ...base,
      width: `${resizeSize.width}px`,
      height: `${resizeSize.height}px`,
      zIndex: 35,
    };
  }
  return base;
}

/** 计算玻璃卡片外壳在不同编辑、悬浮与交互状态下的样式类名组合。 */
function buildSurfaceClassName(
  isEditing: boolean,
  locked: boolean,
  isInteracting: boolean,
  isHovered: boolean,
): string {
  const editClass = isEditing
    ? locked
      ? "sd-widget-editing--locked cursor-default"
      : isInteracting
        ? "sd-widget-editing cursor-grabbing"
        : "sd-widget-editing cursor-grab"
    : "";
  return [
    "pointer-events-auto sd-widget-enter flex h-full w-full min-h-0 min-w-0 flex-col overflow-hidden p-[14px]",
    editClass,
    isInteracting ? "sd-widget-dragging" : "",
    isHovered ? "sd-widget-hovered" : "",
  ]
    .filter(Boolean)
    .join(" ");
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

/** 从右键事件目标节点向上查找最近标注了行级菜单标识的祖先元素属性值。 */
function resolveContextMenuItemId(target: EventTarget | null): string | undefined {
  const startElement =
    target instanceof Element ? target : target instanceof Node ? target.parentElement : null;
  const itemElement = startElement?.closest(WIDGET_CORE_CONSTANTS.MENU_ITEM_ID_SELECTOR);
  const itemId = itemElement?.getAttribute(WIDGET_CORE_CONSTANTS.MENU_ITEM_ID_ATTR);
  return itemId !== null && itemId !== undefined && itemId.length > 0 ? itemId : undefined;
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

/** 渲染无冗余窗口标题栏的 Apple 原生桌面小组件通用宿主外壳。 */
export function WidgetHost(props: WidgetHostProps) {
  const { widget, registry, isEditing, isPending } = props;
  const cardRef = useRef<HTMLDivElement | null>(null);
  const actionContext = useWidgetActionContext(props);
  const template =
    widget.renderMode === "schema" ? registry.resolve(widget.spec.template) : undefined;
  const tintHex =
    widget.renderMode === "sandbox"
      ? WIDGET_CORE_CONSTANTS.SANDBOX_GLASS_TINT_HEX
      : (template?.getGlassTintHex() ?? null);
  const accentHex =
    widget.renderMode === "sandbox"
      ? WIDGET_CORE_CONSTANTS.SANDBOX_GLASS_TINT_HEX
      : (template?.getAccentHex() ?? null);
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
  const hover = useDesktopHoverState(
    widget.id,
    isEditing,
    gestures.isInteracting,
    props.onHoverChange,
    props.onSyncHitRegions,
  );
  const { eyebrowLabel, eyebrowIcon, eyebrowTrailing, bodyNode } = resolveWidgetPresentation(
    widget,
    template,
    actionContext,
    props.theme ?? DEFAULT_SANDBOX_THEME,
    isEditing,
    gestures.isInteracting,
    props.onInvokeAction,
    props.onUpdateState,
  );
  const glassStyle = gestures.isInteracting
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
      data-tint-color={tintHex ?? undefined}
      data-hovered={String(hover.isDesktopHovered)}
      className={gestures.isInteracting ? "sd-widget-shell sd-widget-dragging" : "sd-widget-shell"}
      style={buildShellStyle(widget.grid, gestures.dragOffset, gestures.resizeSize)}
      onMouseEnter={hover.handleMouseEnter}
      onMouseLeave={hover.handleMouseLeave}
    >
      <GlassSurface
        tier={gestures.isInteracting ? "regular" : "subtle"}
        tintColor={tintHex}
        accentColor={accentHex}
        hitRegion={false}
        ariaLabel={widget.title}
        className={buildSurfaceClassName(
          isEditing,
          widget.locked,
          gestures.isInteracting,
          hover.isDesktopHovered,
        )}
        onContextMenu={(event) => {
          event.preventDefault();
          event.stopPropagation();
          const targetItemId = resolveContextMenuItemId(event.target);
          props.onOpenContextMenu(widget.id, {
            x: event.clientX,
            y: event.clientY,
            ...(targetItemId === undefined ? {} : { targetItemId }),
          });
        }}
        onDoubleClick={() => {
          if (!isEditing) {
            template?.handlePrimaryDoubleClick?.(actionContext);
          }
        }}
        onPointerDown={gestures.handleCardPointerDown}
      >
        {eyebrowLabel !== null ? (
          <WidgetEyebrow label={eyebrowLabel} icon={eyebrowIcon} trailing={eyebrowTrailing} />
        ) : null}
        <div
          data-widget-body={WIDGET_CORE_CONSTANTS.WIDGET_BODY_ATTR_VALUE}
          className={
            isEditing
              ? "pointer-events-none min-h-0 flex-1 overflow-hidden"
              : "min-h-0 flex-1 overflow-hidden"
          }
        >
          {bodyNode}
        </div>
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

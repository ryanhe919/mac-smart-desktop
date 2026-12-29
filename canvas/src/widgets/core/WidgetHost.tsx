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
import { CubeIcon, LockIcon, ResizeArcIcon } from "@design-system/Icons";
import { SandboxWidgetHost } from "@widgets/sandbox/SandboxWidgetHost";
import { DEFAULT_SANDBOX_THEME } from "@widgets/sandbox/constants";
import {
  type CSSProperties,
  type MouseEventHandler,
  type PointerEventHandler,
  type ReactNode,
  type RefObject,
  useCallback,
  useEffect,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import { CANVAS_CONSTANTS } from "../../constants";
import type { BaseWidgetTemplate, WidgetActionContext } from "./BaseWidgetTemplate";
import type { WidgetRegistry } from "./WidgetRegistry";
import { WIDGET_CORE_CONSTANTS } from "./constants";
import { type DragPixelOffset, type ResizePixelSize, useWidgetGestures } from "./useWidgetGestures";

/** 右键菜单展开锚点视口坐标。 */
export interface ContextMenuAnchor {
  x: number;
  y: number;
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

/** 编辑态左上角 24x24 锁定与解锁圆标按钮组件。 */
function EditLockBadge({
  locked,
  disabled,
  onToggle,
}: {
  locked: boolean;
  disabled: boolean;
  onToggle: () => void;
}) {
  const ariaLabel = locked
    ? CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_UNLOCK
    : CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_LOCK;

  return (
    <button
      type="button"
      className="sd-edit-lock-hit sd-focus-ring"
      disabled={disabled}
      aria-label={ariaLabel}
      aria-pressed={locked}
      onPointerDown={(event) => event.stopPropagation()}
      onClick={(event) => {
        event.stopPropagation();
        onToggle();
      }}
    >
      <span
        className={locked ? "sd-edit-lock-badge sd-edit-lock-badge--locked" : "sd-edit-lock-badge"}
      >
        <LockIcon locked={locked} size={12} />
      </span>
    </button>
  );
}

/** 编辑态未锁定组件右下角 90 度同心圆弧缩放手柄组件。 */
function EditResizeHandle({
  title,
  isResizing,
  onPointerDown,
}: {
  title: string;
  isResizing: boolean;
  onPointerDown: PointerEventHandler<HTMLButtonElement>;
}) {
  return (
    <button
      type="button"
      className={
        isResizing
          ? "sd-edit-resize-handle sd-edit-resize-handle--active sd-focus-ring"
          : "sd-edit-resize-handle sd-focus-ring"
      }
      aria-label={`${WIDGET_CORE_CONSTANTS.RESIZE_HANDLE_ARIA_PREFIX}${title}`}
      onPointerDown={onPointerDown}
    >
      <ResizeArcIcon />
    </button>
  );
}

/** 渲染顶部 11px 极轻语义微标行（无底色无分割线）。 */
function WidgetEyebrow({ label, icon }: { label: string; icon: ReactNode }) {
  return (
    <div className="mb-2 flex shrink-0 items-center gap-1 text-[11px] leading-[14px] font-semibold tracking-[0.02em] sd-text-secondary">
      {icon}
      <span className="sd-truncate">{label}</span>
    </div>
  );
}

/** 根据小组件模式与注册模板解析顶标文案、微标图标和业务主体节点。 */
function resolveWidgetPresentation(
  widget: WidgetInstance,
  template: BaseWidgetTemplate | undefined,
  actionContext: WidgetActionContext,
  theme: ThemeState,
  isEditing: boolean,
  isInteracting: boolean,
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<void>,
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<void>,
): { eyebrowLabel: string | null; eyebrowIcon: ReactNode; bodyNode: ReactNode } {
  if (widget.renderMode === "sandbox") {
    return {
      eyebrowLabel: widget.title,
      eyebrowIcon: <CubeIcon size={12} className="shrink-0 sd-text-secondary" />,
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
      bodyNode: (
        <div className="text-[12px] leading-[16px] sd-text-secondary">
          {WIDGET_CORE_CONSTANTS.UNKNOWN_TEMPLATE_FALLBACK}
        </div>
      ),
    };
  }
  return {
    eyebrowLabel: template.getEyebrowLabel(widget),
    eyebrowIcon: template.renderEyebrowIcon(),
    bodyNode: template.renderBody({ ...actionContext, isEditing }),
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

/** 渲染编辑态小组件左上角锁定圆标与右下角缩放手柄组合控件。 */
function WidgetEditControls({
  title,
  locked,
  isEditing,
  isPending,
  isResizing,
  onToggleLock,
  onResizePointerDown,
}: {
  title: string;
  locked: boolean;
  isEditing: boolean;
  isPending: boolean;
  isResizing: boolean;
  onToggleLock: () => void;
  onResizePointerDown: PointerEventHandler<HTMLButtonElement>;
}) {
  if (!isEditing) {
    return null;
  }
  return (
    <>
      <EditLockBadge locked={locked} disabled={isPending} onToggle={onToggleLock} />
      {!locked ? (
        <EditResizeHandle
          title={title}
          isResizing={isResizing}
          onPointerDown={onResizePointerDown}
        />
      ) : null}
    </>
  );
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
  const tintHex = template?.getGlassTintHex() ?? null;
  const accentHex = template?.getAccentHex() ?? null;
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
  const { eyebrowLabel, eyebrowIcon, bodyNode } = resolveWidgetPresentation(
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
          props.onOpenContextMenu(widget.id, { x: event.clientX, y: event.clientY });
        }}
        onDoubleClick={() => {
          if (!isEditing) {
            template?.handlePrimaryDoubleClick?.(actionContext);
          }
        }}
        onPointerDown={gestures.handleCardPointerDown}
      >
        {eyebrowLabel !== null ? <WidgetEyebrow label={eyebrowLabel} icon={eyebrowIcon} /> : null}
        <div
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

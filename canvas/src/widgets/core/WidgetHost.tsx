// 通用小组件宿主容器，结合模板注册表统一承载液态玻璃外壳、右键菜单与编辑态拖拽缩放。
import type { GridConfig, GridRect, SafeAction, SignalsMap, WidgetInstance } from "@bridge/types";
import { GlassSurface } from "@design-system/GlassSurface";
import { LockIcon, ResizeArcIcon } from "@design-system/Icons";
import {
  type CSSProperties,
  type MouseEventHandler,
  type PointerEventHandler,
  type ReactNode,
  type RefObject,
  useMemo,
  useRef,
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

/** 根据小组件模式与注册模板解析顶标文案和业务主体节点。 */
function resolveWidgetPresentation(
  widget: WidgetInstance,
  template: BaseWidgetTemplate | undefined,
  actionContext: WidgetActionContext,
  isEditing: boolean,
): { eyebrowLabel: string | null; bodyNode: ReactNode } {
  if (widget.renderMode === "sandbox") {
    return {
      eyebrowLabel: widget.title,
      bodyNode: (
        <div className="flex h-full items-center justify-between text-[12px] leading-[16px] sd-text-secondary">
          <span>{WIDGET_CORE_CONSTANTS.SANDBOX_FALLBACK_LABEL}</span>
          <span className="sd-mono-tabular">{widget.sandbox.cspProfile}</span>
        </div>
      ),
    };
  }
  if (template === undefined) {
    return {
      eyebrowLabel: widget.title,
      bodyNode: (
        <div className="text-[12px] leading-[16px] sd-text-secondary">
          {WIDGET_CORE_CONSTANTS.UNKNOWN_TEMPLATE_FALLBACK}
        </div>
      ),
    };
  }
  return {
    eyebrowLabel: template.getEyebrowLabel(widget),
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

/** 计算玻璃卡片外壳在不同编辑与交互状态下的样式类名组合。 */
function buildSurfaceClassName(
  isEditing: boolean,
  locked: boolean,
  isInteracting: boolean,
): string {
  const editClass = isEditing
    ? locked
      ? "sd-widget-editing--locked cursor-default"
      : isInteracting
        ? "sd-widget-editing cursor-grabbing"
        : "sd-widget-editing cursor-grab"
    : "";
  return [
    "pointer-events-auto flex h-full w-full min-h-0 min-w-0 flex-col overflow-hidden p-[14px]",
    editClass,
    isInteracting ? "sd-widget-dragging" : "",
  ]
    .filter(Boolean)
    .join(" ");
}

/** 渲染无冗余窗口标题栏的 Apple 原生桌面小组件通用宿主外壳。 */
export function WidgetHost(props: WidgetHostProps) {
  const { widget, signals, registry, isEditing, isPending } = props;
  const cardRef = useRef<HTMLDivElement | null>(null);
  const actionContext: WidgetActionContext = useMemo(
    () => ({
      widget,
      signals,
      invokeAction: (action) => props.onInvokeAction(widget.id, action),
      updateState: (statePatch) => props.onUpdateState(widget.id, statePatch),
      refreshSignals: props.onRefreshSignals,
    }),
    [widget, signals, props.onInvokeAction, props.onUpdateState, props.onRefreshSignals],
  );
  const template =
    widget.renderMode === "schema" ? registry.resolve(widget.spec.template) : undefined;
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
  const handleContextMenu: MouseEventHandler<HTMLElement> = (event) => {
    event.preventDefault();
    event.stopPropagation();
    props.onOpenContextMenu(widget.id, { x: event.clientX, y: event.clientY });
  };
  const handleDoubleClick: MouseEventHandler<HTMLElement> = () => {
    if (!isEditing) {
      template?.handlePrimaryDoubleClick?.(actionContext);
    }
  };
  const { eyebrowLabel, bodyNode } = resolveWidgetPresentation(
    widget,
    template,
    actionContext,
    isEditing,
  );

  return (
    <div
      ref={cardRef}
      data-widget-id={widget.id}
      data-locked={String(widget.locked)}
      className={gestures.isInteracting ? "sd-widget-shell sd-widget-dragging" : "sd-widget-shell"}
      style={buildShellStyle(widget.grid, gestures.dragOffset, gestures.resizeSize)}
    >
      <GlassSurface
        tier={gestures.isInteracting ? "regular" : "subtle"}
        hitRegion={true}
        hitId={widget.id}
        cornerRadius={WIDGET_CORE_CONSTANTS.OUTER_CORNER_RADIUS_PX}
        glassStyle={
          gestures.isInteracting
            ? WIDGET_CORE_CONSTANTS.GLASS_STYLE_DRAGGING
            : WIDGET_CORE_CONSTANTS.GLASS_STYLE_IDLE
        }
        ariaLabel={widget.title}
        className={buildSurfaceClassName(isEditing, widget.locked, gestures.isInteracting)}
        onContextMenu={handleContextMenu}
        onDoubleClick={handleDoubleClick}
        onPointerDown={gestures.handleCardPointerDown}
      >
        {eyebrowLabel !== null ? (
          <WidgetEyebrow label={eyebrowLabel} icon={template?.renderEyebrowIcon() ?? null} />
        ) : null}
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
      {isEditing ? (
        <EditLockBadge
          locked={widget.locked}
          disabled={isPending}
          onToggle={() => props.onToggleLock(widget.id)}
        />
      ) : null}
      {isEditing && !widget.locked ? (
        <EditResizeHandle
          title={widget.title}
          isResizing={gestures.isResizing}
          onPointerDown={gestures.handleResizePointerDown}
        />
      ) : null}
    </div>
  );
}

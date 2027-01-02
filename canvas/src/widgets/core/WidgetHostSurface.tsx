// 渲染小组件宿主外壳内的完整液态玻璃表面层与 42px 迷你胶囊折叠态表面层。
import type { RustPluginSummary, ThemeState, WidgetInstance } from "@bridge/types";
import { GlassSurface, type PointerTiltPayload } from "@design-system/GlassSurface";
import { CubeIcon, ImageFileIcon, LockIcon } from "@design-system/Icons";
import type { ResolvedWidgetAppearance } from "@design-system/widgetAppearance";
import type { WidgetLayoutMotionState } from "@layout/useWidgetLayoutMotion";
import type { SandboxPointerEvent } from "@widgets/sandbox/SandboxWidgetHost";
import type { MouseEventHandler, RefObject } from "react";
import type { BaseWidgetTemplate, WidgetActionContext } from "./BaseWidgetTemplate";
import { WidgetBackdropLayer } from "./WidgetBackdropLayer";
import { WidgetEditControls } from "./WidgetEditControls";
import type { ContextMenuAnchor, WidgetHostProps } from "./WidgetHost";
import {
  type WidgetPresentation,
  WidgetSurfaceContent,
  type WidgetSurfaceStyle,
  buildSurfaceClassName,
  resolveContextMenuItemId,
} from "./WidgetHostPresentation";
import { WIDGET_CORE_CONSTANTS } from "./constants";
import type { CardFlipHandle } from "./useCardFlipAndTilt";
import type { WidgetGestureHandle } from "./useWidgetGestures";
import type { WidgetImageDropHandle } from "./useWidgetImageDrop";

/** 小组件动效内壳与玻璃卡片组合子组件属性契约。 */
export interface WidgetHostSurfaceProps {
  props: WidgetHostProps;
  template: BaseWidgetTemplate | undefined;
  boundPlugin: RustPluginSummary | undefined;
  actionContext: WidgetActionContext;
  presentation: WidgetPresentation;
  resolvedAppearance: ResolvedWidgetAppearance;
  isBlurPreviewing: boolean;
  resolvedTheme: ThemeState;
  isFullBleed: boolean;
  surfaceEnterStyle: WidgetSurfaceStyle;
  gestures: WidgetGestureHandle;
  layoutMotion: WidgetLayoutMotionState;
  imageDrop: WidgetImageDropHandle;
  flip: CardFlipHandle;
  isDesktopHovered: boolean;
  sandboxPointer: SandboxPointerEvent | null;
  onPointerTilt: (payload: PointerTiltPayload) => void;
  motionRef: RefObject<HTMLDivElement | null>;
  contentRef: RefObject<HTMLDivElement | null>;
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

/** 解析迷你胶囊折叠态右侧展示的紧凑状态徽标文案。 */
function resolveZenPillBadgeText(
  widget: WidgetInstance,
  boundPlugin: RustPluginSummary | undefined,
): string {
  if (boundPlugin !== undefined) {
    if (boundPlugin.status === "pending_approval") {
      return WIDGET_CORE_CONSTANTS.ZEN_PILL_PLUGIN_PENDING_BADGE;
    }
    if (boundPlugin.status === "running") {
      return WIDGET_CORE_CONSTANTS.ZEN_PILL_PLUGIN_RUNNING_BADGE;
    }
    if (boundPlugin.status === "compile_error" || boundPlugin.status === "runtime_error") {
      return WIDGET_CORE_CONSTANTS.ZEN_PILL_PLUGIN_ERROR_BADGE;
    }
  }
  return widget.locked
    ? WIDGET_CORE_CONSTANTS.ZEN_PILL_LOCKED_BADGE
    : WIDGET_CORE_CONSTANTS.ZEN_PILL_ACTIVE_BADGE;
}

/** 构造迷你胶囊折叠态液态玻璃外层的编辑态、悬浮态与拖拽态组合样式类名。 */
function buildZenPillClassName(
  isEditing: boolean,
  locked: boolean,
  isInteracting: boolean,
  isDesktopHovered: boolean,
): string {
  return [
    "sd-zen-pill-card pointer-events-auto",
    isDesktopHovered ? "sd-widget-hovered" : "",
    isEditing ? (locked ? "sd-widget-editing--locked" : "sd-widget-editing") : "",
    isInteracting ? "sd-widget-dragging" : "",
  ]
    .filter(Boolean)
    .join(" ");
}

/** 渲染 42px 高的迷你胶囊折叠态液态玻璃卡片，继承单卡外观底衬并支持编辑态拖拽锁定。 */
export function ZenPillCollapsedSurface({
  props,
  template,
  boundPlugin,
  resolvedAppearance,
  resolvedTheme,
  isBlurPreviewing,
  surfaceEnterStyle,
  gestures,
  isDesktopHovered,
}: {
  props: WidgetHostProps;
  template: BaseWidgetTemplate | undefined;
  boundPlugin: RustPluginSummary | undefined;
  resolvedAppearance: ResolvedWidgetAppearance;
  resolvedTheme: ThemeState;
  isBlurPreviewing: boolean;
  surfaceEnterStyle: WidgetSurfaceStyle;
  gestures: WidgetGestureHandle;
  isDesktopHovered: boolean;
}) {
  const {
    widget,
    isEditing,
    isPending,
    onToggleCollapse,
    onOpenContextMenu,
    onOpenStyleStudio,
    onOpenPluginInspector,
  } = props;
  const iconNode =
    template !== undefined ? (
      template.renderEyebrowIcon()
    ) : (
      <CubeIcon size={13} className="sd-eyebrow-icon-sandbox shrink-0" />
    );
  const badgeText = resolveZenPillBadgeText(widget, boundPlugin);
  const appearanceAttrs = resolvedAppearance.hasExplicitAppearance
    ? {
        widgetPreset: resolvedAppearance.preset,
        cardInk: resolvedAppearance.cardInk,
        hasBackdrop: resolvedAppearance.hasBackdrop,
        density: resolvedAppearance.density,
        borderStyle: resolvedAppearance.borderStyle,
      }
    : {};

  return (
    <div className="relative h-full w-full">
      <GlassSurface
        tier={gestures.isInteracting ? "regular" : "subtle"}
        tintColor={resolvedAppearance.hitTintColor}
        accentColor={resolvedAppearance.accentColor}
        hitRegion={false}
        {...appearanceAttrs}
        cursorSpecularDisabled={!resolvedAppearance.cursorSpecular}
        backdropNode={
          <WidgetBackdropLayer
            resolved={resolvedAppearance}
            isBlurPreviewing={isBlurPreviewing}
            reducedMotion={resolvedTheme.reducedMotion}
            reducedTransparency={resolvedTheme.reducedTransparency}
          />
        }
        ariaLabel={`${WIDGET_CORE_CONSTANTS.ZEN_PILL_EXPAND_ARIA_PREFIX}${widget.title}`}
        style={surfaceEnterStyle}
        className={buildZenPillClassName(
          isEditing,
          widget.locked,
          gestures.isInteracting,
          isDesktopHovered,
        )}
        onPointerDown={gestures.handleCardPointerDown}
        onContextMenu={buildContextMenuHandler(widget.id, onOpenContextMenu)}
      >
        <button
          type="button"
          data-zen-pill-expand={widget.id}
          disabled={isEditing}
          className="relative z-[1] flex h-full w-full min-w-0 items-center justify-between gap-2 border-0 bg-transparent p-0 text-left sd-focus-ring"
          onClick={() => {
            if (!isEditing) {
              onToggleCollapse?.(widget.id);
            }
          }}
        >
          <span className="sd-zen-pill-lead">
            {iconNode}
            <span className="sd-zen-pill-title sd-truncate">{widget.title}</span>
          </span>
          <span className="sd-zen-pill-badge">
            {widget.locked ? <LockIcon locked={true} size={10} /> : null}
            <span>{badgeText}</span>
          </span>
        </button>
      </GlassSurface>
      <WidgetEditControls
        title={widget.title}
        locked={widget.locked}
        isEditing={isEditing}
        isPending={isPending}
        isResizing={gestures.isResizing}
        hideResizeHandle={true}
        onToggleLock={() => props.onToggleLock(widget.id)}
        {...(onOpenStyleStudio === undefined
          ? {}
          : { onOpenStyleStudio: () => onOpenStyleStudio(widget.id) })}
        {...(boundPlugin === undefined || onOpenPluginInspector === undefined
          ? {}
          : { onOpenPluginInspector: () => onOpenPluginInspector(widget.id) })}
        onResizePointerDown={gestures.handleResizePointerDown}
      />
    </div>
  );
}

/** 渲染承载 FLIP 动效、M6 翻转内壳、五层背景、液态玻璃卡片主体与编辑态控件的内部层。 */
export function WidgetHostSurface(surfaceProps: WidgetHostSurfaceProps) {
  const { props, template, boundPlugin, actionContext, presentation, resolvedAppearance } =
    surfaceProps;
  const { isBlurPreviewing, resolvedTheme, gestures, layoutMotion, imageDrop, flip } = surfaceProps;
  const { widget, isEditing, isPending, onOpenStyleStudio, onOpenPluginInspector } = props;
  const surfaceClassName = buildSurfaceClassName({
    isEditing,
    locked: widget.locked,
    isInteracting: gestures.isInteracting,
    isHovered: surfaceProps.isDesktopHovered,
    isFullBleed: surfaceProps.isFullBleed && !flip.showBackFace,
    isRelocating: layoutMotion.isRelocating,
    isDropActive: imageDrop.isDropActive,
  });
  const appearanceAttrs = resolvedAppearance.hasExplicitAppearance
    ? {
        widgetPreset: resolvedAppearance.preset,
        cardInk: resolvedAppearance.cardInk,
        hasBackdrop: resolvedAppearance.hasBackdrop,
        density: resolvedAppearance.density,
        borderStyle: resolvedAppearance.borderStyle,
      }
    : {};

  return (
    <div
      ref={surfaceProps.motionRef}
      className="sd-widget-motion"
      data-widget-motion={layoutMotion.motionKind}
      data-flip-stage={flip.isFlipping ? flip.flipStage : undefined}
    >
      <GlassSurface
        tier={gestures.isInteracting ? "regular" : "subtle"}
        tintColor={resolvedAppearance.hitTintColor}
        accentColor={resolvedAppearance.accentColor}
        hitRegion={false}
        {...appearanceAttrs}
        cursorSpecularDisabled={!resolvedAppearance.cursorSpecular || flip.isFlipping}
        externalPointer={surfaceProps.sandboxPointer}
        onPointerTilt={surfaceProps.onPointerTilt}
        backdropNode={
          <WidgetBackdropLayer
            resolved={resolvedAppearance}
            isBlurPreviewing={isBlurPreviewing}
            reducedMotion={resolvedTheme.reducedMotion}
            reducedTransparency={resolvedTheme.reducedTransparency}
          />
        }
        ariaLabel={widget.title}
        style={surfaceProps.surfaceEnterStyle}
        className={surfaceClassName}
        onContextMenu={buildContextMenuHandler(widget.id, props.onOpenContextMenu)}
        onDoubleClick={() =>
          !isEditing && !flip.showBackFace
            ? template?.handlePrimaryDoubleClick?.(actionContext)
            : undefined
        }
        onPointerDown={gestures.handleCardPointerDown}
        onDragEnter={imageDrop.handleDragEnter}
        onDragOver={imageDrop.handleDragOver}
        onDragLeave={imageDrop.handleDragLeave}
        onDrop={imageDrop.handleDrop}
      >
        <WidgetSurfaceContent
          contentRef={surfaceProps.contentRef}
          presentation={presentation}
          isEditing={isEditing}
          onDoubleClickEyebrow={
            props.onToggleCollapse === undefined
              ? undefined
              : () => props.onToggleCollapse?.(widget.id)
          }
        />
        {imageDrop.isDropActive ? (
          <output className="sd-widget-drop-pill">
            <ImageFileIcon size={12} />
            <span>{WIDGET_CORE_CONSTANTS.DROP_IMAGE_HINT_TEXT}</span>
          </output>
        ) : null}
      </GlassSurface>
      <WidgetEditControls
        title={widget.title}
        locked={widget.locked}
        isEditing={isEditing}
        isPending={isPending}
        isResizing={gestures.isResizing}
        onToggleLock={() => props.onToggleLock(widget.id)}
        {...(onOpenStyleStudio === undefined
          ? {}
          : { onOpenStyleStudio: () => onOpenStyleStudio(widget.id) })}
        {...(boundPlugin === undefined || onOpenPluginInspector === undefined
          ? {}
          : { onOpenPluginInspector: () => onOpenPluginInspector(widget.id) })}
        onResizePointerDown={gestures.handleResizePointerDown}
      />
    </div>
  );
}

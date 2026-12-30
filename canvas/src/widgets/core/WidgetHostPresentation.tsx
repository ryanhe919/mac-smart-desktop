// 提供小组件宿主外壳的顶标微标渲染、颜色与内容解析以及网格、动效和表面样式计算工具。
import type {
  GridRect,
  PluginSignalsMap,
  RustPluginSummary,
  SafeAction,
  SandboxWidgetInstance,
  ThemeState,
  WidgetInstance,
} from "@bridge/types";
import { CubeIcon } from "@design-system/Icons";
import { SandboxWidgetHost } from "@widgets/sandbox/SandboxWidgetHost";
import type { CSSProperties, ReactNode, RefObject } from "react";
import type { BaseWidgetTemplate, WidgetActionContext } from "./BaseWidgetTemplate";
import { RustPluginGateCard } from "./RustPluginGateCard";
import { WIDGET_CORE_CONSTANTS } from "./constants";
import type { DragPixelOffset, ResizePixelSize } from "./useWidgetGestures";

/** 支持向玻璃卡片注入错峰入场延迟变量的扩展样式类型。 */
export type WidgetSurfaceStyle = CSSProperties & {
  "--sd-enter-delay"?: string;
};

/** 宿主内部解析完成的小组件顶标与业务主体展示结果结构。 */
export interface WidgetPresentation {
  eyebrowLabel: string | null;
  eyebrowIcon: ReactNode;
  eyebrowTrailing: ReactNode;
  bodyNode: ReactNode;
}

/** 解析小组件顶标与业务主体节点所需的输入参数集合。 */
export interface ResolvePresentationParams {
  widget: WidgetInstance;
  template: BaseWidgetTemplate | undefined;
  actionContext: WidgetActionContext;
  theme: ThemeState;
  embeddedTitle: boolean;
  isEditing: boolean;
  isInteracting: boolean;
  boundPlugin?: RustPluginSummary | undefined;
  pluginSignals?: PluginSignalsMap | undefined;
  isPluginPending?: boolean | undefined;
  onApprovePlugin?: ((pluginId: string) => Promise<void>) | undefined;
  onSetPluginEnabled?: ((pluginId: string, enabled: boolean) => Promise<void>) | undefined;
  onRemovePlugin?: ((pluginId: string) => Promise<void>) | undefined;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<void>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<void>;
}

/** 计算玻璃卡片外壳样式类名所需的状态参数集合。 */
export interface SurfaceClassNameParams {
  isEditing: boolean;
  locked: boolean;
  isInteracting: boolean;
  isHovered: boolean;
  isFullBleed: boolean;
  isRelocating: boolean;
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
    <div
      data-widget-eyebrow={WIDGET_CORE_CONSTANTS.WIDGET_EYEBROW_ATTR_VALUE}
      className="mb-2 flex shrink-0 items-center justify-between gap-1.5"
    >
      <div className="flex min-w-0 items-center gap-1 text-[11px] leading-[14px] font-semibold tracking-[0.02em] sd-text-secondary">
        {icon}
        <span className="sd-truncate">{label}</span>
      </div>
      {trailing}
    </div>
  );
}

/** 渲染玻璃表面内部的反缩放内容框、可选语义微标行与主业务内容容器。 */
export function WidgetSurfaceContent({
  contentRef,
  presentation,
  isEditing,
}: {
  contentRef: RefObject<HTMLDivElement | null>;
  presentation: WidgetPresentation;
  isEditing: boolean;
}) {
  const bodyClass = isEditing
    ? "pointer-events-none min-h-0 flex-1 overflow-hidden"
    : "min-h-0 flex-1 overflow-hidden";
  return (
    <div ref={contentRef} className="sd-widget-content-frame">
      {presentation.eyebrowLabel !== null ? (
        <WidgetEyebrow
          label={presentation.eyebrowLabel}
          icon={presentation.eyebrowIcon}
          trailing={presentation.eyebrowTrailing}
        />
      ) : null}
      <div data-widget-body={WIDGET_CORE_CONSTANTS.WIDGET_BODY_ATTR_VALUE} className={bodyClass}>
        {presentation.bodyNode}
      </div>
    </div>
  );
}

/** 判断绑定 Rust 插件是否处于需渲染待授权或异常门禁卡片的拦截状态。 */
function shouldRenderPluginGate(
  plugin: RustPluginSummary | undefined,
): plugin is RustPluginSummary {
  if (plugin === undefined) {
    return false;
  }
  return (
    plugin.status === "pending_approval" ||
    plugin.status === "compile_error" ||
    plugin.status === "runtime_error" ||
    plugin.status === "stopped"
  );
}

/** 构造隔离沙箱微组件的去重顶标展示信息与沙箱宿主主体节点。 */
function resolveSandboxPresentation(
  widget: SandboxWidgetInstance,
  params: ResolvePresentationParams,
): WidgetPresentation {
  return {
    eyebrowLabel: params.embeddedTitle ? null : widget.title,
    eyebrowIcon: params.embeddedTitle ? null : (
      <CubeIcon size={12} className="sd-eyebrow-icon-sandbox shrink-0" />
    ),
    eyebrowTrailing: null,
    bodyNode: (
      <SandboxWidgetHost
        widget={widget}
        signals={params.actionContext.signals}
        {...(params.pluginSignals === undefined ? {} : { pluginSignals: params.pluginSignals })}
        theme={params.theme}
        isEditing={params.isEditing}
        isInteracting={params.isInteracting}
        onInvokeAction={params.onInvokeAction}
        onUpdateState={params.onUpdateState}
      />
    ),
  };
}

/** 根据小组件模式、绑定 Rust 插件状态与注册模板解析顶标文案、左右微标和业务主体节点。 */
export function resolveWidgetPresentation(params: ResolvePresentationParams): WidgetPresentation {
  const { widget, template, actionContext, isEditing, boundPlugin } = params;
  if (shouldRenderPluginGate(boundPlugin)) {
    return {
      eyebrowLabel: null,
      eyebrowIcon: null,
      eyebrowTrailing: null,
      bodyNode: (
        <RustPluginGateCard
          plugin={boundPlugin}
          {...(params.isPluginPending === undefined ? {} : { isPending: params.isPluginPending })}
          {...(params.onApprovePlugin === undefined
            ? {}
            : { onApprovePlugin: params.onApprovePlugin })}
          {...(params.onSetPluginEnabled === undefined
            ? {}
            : { onSetPluginEnabled: params.onSetPluginEnabled })}
          {...(params.onRemovePlugin === undefined
            ? {}
            : { onRemovePlugin: params.onRemovePlugin })}
        />
      ),
    };
  }
  if (widget.renderMode === "sandbox") {
    return resolveSandboxPresentation(widget, params);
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

/** 解析当前小组件对应的液态玻璃微染主色与强调主色。 */
export function resolveWidgetColors(
  widget: WidgetInstance,
  template: BaseWidgetTemplate | undefined,
): { tintHex: string | null; accentHex: string | null } {
  if (widget.renderMode === "sandbox") {
    return {
      tintHex: WIDGET_CORE_CONSTANTS.SANDBOX_GLASS_TINT_HEX,
      accentHex: WIDGET_CORE_CONSTANTS.SANDBOX_GLASS_TINT_HEX,
    };
  }
  return {
    tintHex: template?.getGlassTintHex() ?? null,
    accentHex: template?.getAccentHex() ?? null,
  };
}

/** 计算宿主容器在网格坐标与拖拽缩放实时状态下的布局样式。 */
export function buildShellStyle(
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

/** 计算外层权威网格宿主容器在拖拽交互与 FLIP 动效期间的样式类名。 */
export function buildShellClassName(isInteracting: boolean, isAnimating: boolean): string {
  if (isInteracting) {
    return "sd-widget-shell sd-widget-dragging";
  }
  return isAnimating ? "sd-widget-shell sd-widget-shell--animating" : "sd-widget-shell";
}

/** 计算玻璃卡片按网格坐标错峰入场的内联延迟样式对象。 */
export function buildSurfaceEnterStyle(grid: GridRect, reducedMotion: boolean): WidgetSurfaceStyle {
  const delayMs = reducedMotion
    ? 0
    : Math.min(
        (grid.x + grid.y) * WIDGET_CORE_CONSTANTS.ENTER_STAGGER_STEP_MS,
        WIDGET_CORE_CONSTANTS.ENTER_STAGGER_MAX_MS,
      );
  return { "--sd-enter-delay": `${delayMs}ms` };
}

/** 计算玻璃卡片外壳在不同编辑、悬浮、全出血、重排与交互状态下的样式类名组合。 */
export function buildSurfaceClassName({
  isEditing,
  locked,
  isInteracting,
  isHovered,
  isFullBleed,
  isRelocating,
}: SurfaceClassNameParams): string {
  const editClass = isEditing
    ? locked
      ? "sd-widget-editing--locked cursor-default"
      : isInteracting
        ? "sd-widget-editing cursor-grabbing"
        : "sd-widget-editing cursor-grab"
    : "";
  const paddingClass = isFullBleed ? "p-0" : "p-[14px]";
  return [
    "pointer-events-auto sd-widget-enter flex h-full w-full min-h-0 min-w-0 flex-col overflow-hidden",
    paddingClass,
    editClass,
    isInteracting ? "sd-widget-dragging" : "",
    isHovered ? "sd-widget-hovered" : "",
    isRelocating ? "sd-widget-relocating" : "",
  ]
    .filter(Boolean)
    .join(" ");
}

/** 从右键事件目标节点向上查找最近标注了行级菜单标识的祖先元素属性值。 */
export function resolveContextMenuItemId(target: EventTarget | null): string | undefined {
  const startElement =
    target instanceof Element ? target : target instanceof Node ? target.parentElement : null;
  const itemElement = startElement?.closest(WIDGET_CORE_CONSTANTS.MENU_ITEM_ID_SELECTOR);
  const itemId = itemElement?.getAttribute(WIDGET_CORE_CONSTANTS.MENU_ITEM_ID_ATTR);
  return itemId !== null && itemId !== undefined && itemId.length > 0 ? itemId : undefined;
}

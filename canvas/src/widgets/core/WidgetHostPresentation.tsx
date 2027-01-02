// 提供小组件宿主外壳的顶标微标、Mock 预览门禁与卡片背面参数面板内容解析工具。
import type {
  PluginGetLogsParams,
  PluginGetLogsResult,
  PluginInvokeCommandParams,
  PluginInvokeCommandResult,
  PluginRollbackParams,
  PluginSignalsMap,
  PluginUpdateConfigParams,
  RustPluginSummary,
  SafeAction,
  SandboxWidgetInstance,
  ThemeState,
  WidgetInstance,
} from "@bridge/types";
import { CubeIcon } from "@design-system/Icons";
import type { SandboxAppearanceSyncPayload } from "@design-system/widgetAppearance";
import { PluginInspectorCardBack } from "@features/plugin-inspector/PluginInspectorCardBack";
import { type SandboxPointerEvent, SandboxWidgetHost } from "@widgets/sandbox/SandboxWidgetHost";
import type { ReactNode, RefObject } from "react";
import type { BaseWidgetTemplate, WidgetActionContext } from "./BaseWidgetTemplate";
import { PluginMockPreviewShell, RustPluginGateCard } from "./RustPluginGateCard";
import { WIDGET_CORE_CONSTANTS } from "./constants";

export {
  type SurfaceClassNameParams,
  type WidgetSurfaceStyle,
  buildShellClassName,
  buildShellStyle,
  buildSurfaceClassName,
  buildSurfaceEnterStyle,
  resolveContextMenuItemId,
  resolveWidgetColors,
} from "./WidgetHostStyleHelpers";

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
  appearanceSync?: SandboxAppearanceSyncPayload | undefined;
  showEyebrow?: boolean | undefined;
  embeddedTitle: boolean;
  isEditing: boolean;
  isInteracting: boolean;
  showBackFace?: boolean | undefined;
  boundPlugin?: RustPluginSummary | undefined;
  pluginSignals?: PluginSignalsMap | undefined;
  isPluginPending?: boolean | undefined;
  onApprovePlugin?: ((pluginId: string) => Promise<void>) | undefined;
  onSetPluginEnabled?: ((pluginId: string, enabled: boolean) => Promise<void>) | undefined;
  onRemovePlugin?: ((pluginId: string) => Promise<void>) | undefined;
  onInvokePluginCommand?:
    | ((params: PluginInvokeCommandParams) => Promise<PluginInvokeCommandResult>)
    | undefined;
  onUpdatePluginConfig?: ((params: PluginUpdateConfigParams) => Promise<boolean>) | undefined;
  onGetPluginLogs?:
    | ((params: PluginGetLogsParams) => Promise<PluginGetLogsResult | null>)
    | undefined;
  onRollbackPlugin?: ((params: PluginRollbackParams) => Promise<boolean>) | undefined;
  onOpenSecurityReview?: ((pluginId: string) => void) | undefined;
  onDiagnoseWithAI?: ((plugin: RustPluginSummary) => void) | undefined;
  onFlipBack?: (() => void) | undefined;
  onToggleCollapse?: (() => void) | undefined;
  onSandboxPointer?: ((pointer: SandboxPointerEvent) => void) | undefined;
  onSandboxContextMenu?: ((anchor: { x: number; y: number }) => void) | undefined;
  onTweakPrompt?: ((widgetId: string) => void) | undefined;
  onNotifyToast?: ((message: string) => void) | undefined;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<unknown>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<unknown>;
}

/** 渲染顶部 11px 极轻语义微标行及右侧可选状态微胶囊槽位，支持双击折叠为迷你胶囊。 */
function WidgetEyebrow({
  label,
  icon,
  trailing,
  onDoubleClick,
}: {
  label: string;
  icon: ReactNode;
  trailing: ReactNode;
  onDoubleClick?: (() => void) | undefined;
}) {
  return (
    <div
      data-widget-eyebrow={WIDGET_CORE_CONSTANTS.WIDGET_EYEBROW_ATTR_VALUE}
      className="mb-2 flex shrink-0 items-center justify-between gap-1.5"
      onDoubleClick={(event) => {
        if (onDoubleClick !== undefined) {
          event.stopPropagation();
          onDoubleClick();
        }
      }}
    >
      <div className="flex min-w-0 items-center gap-1 text-[11px] leading-[14px] font-semibold tracking-[0.02em] sd-text-secondary">
        {icon}
        <span className="sd-truncate">{label}</span>
      </div>
      {trailing}
    </div>
  );
}

/** 渲染玻璃表面内部的反缩放与 M2 微倾内容框、可选语义微标行与主业务内容容器。 */
export function WidgetSurfaceContent({
  contentRef,
  presentation,
  isEditing,
  onDoubleClickEyebrow,
}: {
  contentRef: RefObject<HTMLDivElement | null>;
  presentation: WidgetPresentation;
  isEditing: boolean;
  onDoubleClickEyebrow?: (() => void) | undefined;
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
          onDoubleClick={isEditing ? undefined : onDoubleClickEyebrow}
        />
      ) : null}
      <div
        data-widget-body={WIDGET_CORE_CONSTANTS.WIDGET_BODY_ATTR_VALUE}
        inert={isEditing ? true : undefined}
        className={bodyClass}
      >
        {presentation.bodyNode}
      </div>
    </div>
  );
}

/** 判断待授权插件是否携带有效 samplePayloads 以启用真实界面 Mock 预览模式。 */
function hasMockSamplePayloads(plugin: RustPluginSummary | undefined): boolean {
  if (plugin === undefined || plugin.status !== "pending_approval") {
    return false;
  }
  const payloads = plugin.samplePayloads;
  return payloads !== undefined && payloads !== null && Object.keys(payloads).length > 0;
}

/** 将待授权插件的已验真 samplePayloads 合成只读预览信号映射表。 */
function buildMockPreviewPluginSignals(
  plugin: RustPluginSummary,
  baseSignals: PluginSignalsMap | undefined,
): PluginSignalsMap {
  const merged: PluginSignalsMap = { ...(baseSignals ?? {}) };
  const payloads = plugin.samplePayloads;
  if (payloads !== undefined && payloads !== null) {
    for (const [topic, data] of Object.entries(payloads)) {
      merged[topic] = { topic, data, ts: plugin.updatedAt };
    }
  }
  return merged;
}

/** 判断绑定 Rust 插件是否处于需渲染拦截门禁卡片的状态。 */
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
  overridePluginSignals?: PluginSignalsMap,
): WidgetPresentation {
  const hideEyebrow = params.embeddedTitle || params.showEyebrow === false;
  const effectivePluginSignals = overridePluginSignals ?? params.pluginSignals;
  const pluginConfig = params.boundPlugin?.config;
  return {
    eyebrowLabel: hideEyebrow ? null : widget.title,
    eyebrowIcon: hideEyebrow ? null : (
      <CubeIcon size={12} className="sd-eyebrow-icon-sandbox shrink-0" />
    ),
    eyebrowTrailing: null,
    bodyNode: (
      <SandboxWidgetHost
        widget={widget}
        signals={params.actionContext.signals}
        {...(effectivePluginSignals === undefined ? {} : { pluginSignals: effectivePluginSignals })}
        {...(pluginConfig === undefined ? {} : { pluginConfig })}
        theme={params.theme}
        {...(params.appearanceSync === undefined ? {} : { appearanceSync: params.appearanceSync })}
        isEditing={params.isEditing}
        isInteracting={params.isInteracting}
        onInvokeAction={params.onInvokeAction}
        onUpdateState={params.onUpdateState}
        {...(params.onInvokePluginCommand === undefined
          ? {}
          : { onInvokePluginCommand: params.onInvokePluginCommand })}
        {...(params.onSandboxPointer === undefined
          ? {}
          : { onSandboxPointer: params.onSandboxPointer })}
        {...(params.onSandboxContextMenu === undefined
          ? {}
          : { onSandboxContextMenu: params.onSandboxContextMenu })}
        {...(params.onTweakPrompt === undefined ? {} : { onTweakPrompt: params.onTweakPrompt })}
      />
    ),
  };
}

/** 构造无顶标纯内容展示包装对象。 */
function buildBarePresentation(bodyNode: ReactNode): WidgetPresentation {
  return { eyebrowLabel: null, eyebrowIcon: null, eyebrowTrailing: null, bodyNode };
}

/** 构造传统 Rust 插件拦截门禁卡片视图节点。 */
function buildPluginGateCardPresentation(
  boundPlugin: RustPluginSummary,
  params: ResolvePresentationParams,
): WidgetPresentation {
  const isCompactCard = params.widget.grid.w <= WIDGET_CORE_CONSTANTS.COMPACT_CARD_MAX_GRID_W;
  return buildBarePresentation(
    <RustPluginGateCard
      plugin={boundPlugin}
      isCompactCard={isCompactCard}
      {...(params.isPluginPending === undefined ? {} : { isPending: params.isPluginPending })}
      {...(params.onApprovePlugin === undefined ? {} : { onApprovePlugin: params.onApprovePlugin })}
      {...(params.onSetPluginEnabled === undefined
        ? {}
        : { onSetPluginEnabled: params.onSetPluginEnabled })}
      {...(params.onRemovePlugin === undefined ? {} : { onRemovePlugin: params.onRemovePlugin })}
      {...(params.onRollbackPlugin === undefined
        ? {}
        : { onRollbackPlugin: params.onRollbackPlugin })}
      {...(params.onOpenSecurityReview === undefined
        ? {}
        : { onOpenSecurityReview: params.onOpenSecurityReview })}
      {...(params.onDiagnoseWithAI === undefined
        ? {}
        : { onDiagnoseWithAI: params.onDiagnoseWithAI })}
    />,
  );
}

/** 解析待授权 Mock 预览或传统拦截门禁视图展示对象。 */
function resolvePluginGatePresentation(
  boundPlugin: RustPluginSummary,
  params: ResolvePresentationParams,
): WidgetPresentation {
  if (
    params.widget.renderMode === "sandbox" &&
    hasMockSamplePayloads(boundPlugin) &&
    params.onOpenSecurityReview !== undefined
  ) {
    const previewSignals = buildMockPreviewPluginSignals(boundPlugin, params.pluginSignals);
    const sandboxView = resolveSandboxPresentation(params.widget, params, previewSignals);
    return buildBarePresentation(
      <PluginMockPreviewShell
        plugin={boundPlugin}
        {...(params.isPluginPending === undefined ? {} : { isPending: params.isPluginPending })}
        onOpenSecurityReview={params.onOpenSecurityReview}
        {...(params.onRemovePlugin === undefined ? {} : { onRemovePlugin: params.onRemovePlugin })}
      >
        {sandboxView.bodyNode}
      </PluginMockPreviewShell>,
    );
  }
  return buildPluginGateCardPresentation(boundPlugin, params);
}

/** 在满足卡片背面翻转条件时构造插件背面参数检查面板视图。 */
function resolveCardBackPresentation(params: ResolvePresentationParams): WidgetPresentation | null {
  const { boundPlugin } = params;
  if (
    params.showBackFace !== true ||
    boundPlugin === undefined ||
    params.onUpdatePluginConfig === undefined ||
    params.onGetPluginLogs === undefined ||
    params.onRollbackPlugin === undefined ||
    params.onFlipBack === undefined
  ) {
    return null;
  }
  return buildBarePresentation(
    <PluginInspectorCardBack
      plugin={boundPlugin}
      isBusy={params.isPluginPending === true}
      onUpdatePluginConfig={params.onUpdatePluginConfig}
      onGetPluginLogs={params.onGetPluginLogs}
      onRollbackPlugin={params.onRollbackPlugin}
      {...(params.onNotifyToast === undefined ? {} : { onNotifyToast: params.onNotifyToast })}
      onFlipBack={params.onFlipBack}
    />,
  );
}

/** 根据小组件模式、卡片背面翻转态、绑定 Rust 插件状态与注册模板解析业务展示对象。 */
export function resolveWidgetPresentation(params: ResolvePresentationParams): WidgetPresentation {
  const backPresentation = resolveCardBackPresentation(params);
  if (backPresentation !== null) {
    return backPresentation;
  }
  if (shouldRenderPluginGate(params.boundPlugin)) {
    return resolvePluginGatePresentation(params.boundPlugin, params);
  }
  if (params.widget.renderMode === "sandbox") {
    return resolveSandboxPresentation(params.widget, params);
  }
  if (params.template === undefined) {
    return {
      eyebrowLabel: params.widget.title,
      eyebrowIcon: null,
      eyebrowTrailing: null,
      bodyNode: (
        <div className="text-[12px] leading-[16px] sd-text-secondary">
          {WIDGET_CORE_CONSTANTS.UNKNOWN_TEMPLATE_FALLBACK}
        </div>
      ),
    };
  }
  const renderContext = {
    ...params.actionContext,
    isEditing: params.isEditing,
    ...(params.onToggleCollapse === undefined ? {} : { onToggleCollapse: params.onToggleCollapse }),
  };
  const eyebrowLabel =
    params.showEyebrow === false ? null : params.template.getEyebrowLabel(params.widget);
  return {
    eyebrowLabel,
    eyebrowIcon: eyebrowLabel === null ? null : params.template.renderEyebrowIcon(),
    eyebrowTrailing:
      eyebrowLabel === null
        ? null
        : (params.template.renderEyebrowTrailing?.(renderContext) ?? null),
    bodyNode: params.template.renderBody(renderContext),
  };
}

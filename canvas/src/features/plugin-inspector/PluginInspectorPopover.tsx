// 渲染适用于 S 尺寸卡片或超过 4 项配置参数的 280px 侧边 Floating Inspector Popover。
import type {
  PluginGetLogsParams,
  PluginGetLogsResult,
  PluginRollbackParams,
  PluginUpdateConfigParams,
  RustPluginSummary,
} from "@bridge/types";
import { CloseIcon, SlidersIcon } from "@design-system/Icons";
import { OverlayDismissScrim } from "@layout/OverlayHitShell";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import { useMemo, useRef } from "react";
import { PluginConfigForm } from "./PluginConfigForm";
import { PluginInspectorFooter } from "./PluginInspectorFooter";
import { PLUGIN_INSPECTOR_CONSTANTS as C } from "./constants";
import { useSidePopoverPosition } from "./pluginInspectorPosition";

/** 当前打开的侧边插件参数浮层目标状态。 */
export interface OpenPluginInspectorState {
  readonly widgetId: string;
  readonly pluginId: string;
}

/** 280px 侧边 Floating Inspector Popover 属性契约。 */
export interface PluginInspectorPopoverProps {
  inspectorState: OpenPluginInspectorState | null;
  plugins: readonly RustPluginSummary[];
  pendingPluginIds: ReadonlySet<string>;
  reducedMotion?: boolean;
  onUpdatePluginConfig: (params: PluginUpdateConfigParams) => Promise<boolean>;
  onGetPluginLogs: (params: PluginGetLogsParams) => Promise<PluginGetLogsResult | null>;
  onRollbackPlugin: (params: PluginRollbackParams) => Promise<boolean>;
  onNotifyToast?: (message: string) => void;
  onSyncHitRegions?: () => void;
  onClose: () => void;
}

/** 构造侧边插件参数浮层容器的无障碍属性、热区属性与几何定位样式。 */
function buildInspectorSectionProps(
  plugin: RustPluginSummary,
  isExiting: boolean,
  position: ReturnType<typeof useSidePopoverPosition>,
) {
  return {
    "aria-label": isExiting ? undefined : `${C.INSPECTOR_TITLE}：${plugin.name}`,
    "aria-hidden": isExiting ? true : undefined,
    inert: isExiting ? true : undefined,
    "data-plugin-inspector-popover": plugin.id,
    "data-hit-region": isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-untransformed": isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-id": isExiting ? undefined : C.INSPECTOR_HIT_ID,
    "data-corner-radius": isExiting ? undefined : String(C.POPOVER_CORNER_RADIUS_PX),
    "data-glass-style": isExiting ? undefined : C.GLASS_STYLE,
    className: isExiting
      ? "sd-glass-card sd-glass-regular sd-plugin-side-popover sd-plugin-side-popover--exiting pointer-events-none fixed z-[48]"
      : "sd-glass-card sd-glass-regular sd-plugin-side-popover pointer-events-auto fixed z-[48]",
    style: {
      left: `${position.left}px`,
      top: `${position.top}px`,
      width: `${C.INSPECTOR_WIDTH_PX}px`,
      maxHeight: `${C.INSPECTOR_MAX_HEIGHT_PX}px`,
      transformOrigin: position.transformOrigin,
    },
  };
}

/** 侧边插件参数浮层主体组件属性契约。 */
interface PluginInspectorPanelBodyProps {
  widgetId: string;
  plugin: RustPluginSummary;
  isExiting: boolean;
  props: PluginInspectorPopoverProps;
}

/** 渲染侧边插件参数浮层顶栏标题与关闭按钮。 */
function PluginInspectorHeader({ name, onClose }: { name: string; onClose: () => void }) {
  return (
    <div className="sd-plugin-popover-header">
      <div className="sd-plugin-popover-title-wrap">
        <SlidersIcon size={13} className="shrink-0 text-[var(--sd-accent)]" />
        <span className="sd-plugin-popover-title sd-truncate">{name}</span>
      </div>
      <button
        type="button"
        aria-label={C.CLOSE_ARIA_LABEL}
        className="sd-plugin-icon-btn sd-focus-ring"
        onClick={onClose}
      >
        <CloseIcon size={12} />
      </button>
    </div>
  );
}

/** 渲染单个目标插件的侧边参数配置浮层主体内容。 */
function PluginInspectorPanelBody({
  widgetId,
  plugin,
  isExiting,
  props,
}: PluginInspectorPanelBodyProps) {
  const popoverRef = useRef<HTMLElement | null>(null);
  const position = useSidePopoverPosition(
    widgetId,
    popoverRef,
    C.INSPECTOR_WIDTH_PX,
    C.INSPECTOR_MAX_HEIGHT_PX,
    isExiting,
    props.onSyncHitRegions,
  );
  return (
    <>
      {!isExiting ? (
        <OverlayDismissScrim
          ariaLabel={C.SCRIM_ARIA_LABEL}
          hitId={C.INSPECTOR_SCRIM_HIT_ID}
          cornerRadius={C.SCRIM_CORNER_RADIUS_PX}
          glassStyle={C.SCRIM_GLASS_STYLE}
          zIndexClass="z-[46]"
          onDismiss={props.onClose}
        />
      ) : null}
      <section ref={popoverRef} {...buildInspectorSectionProps(plugin, isExiting, position)}>
        <PluginInspectorHeader name={plugin.name} onClose={props.onClose} />
        <div className="sd-plugin-popover-scroll sd-widget-scroll">
          <PluginConfigForm
            key={plugin.id}
            plugin={plugin}
            isExiting={isExiting}
            onUpdatePluginConfig={props.onUpdatePluginConfig}
          />
        </div>
        <PluginInspectorFooter
          key={plugin.id}
          plugin={plugin}
          isBusy={props.pendingPluginIds.has(plugin.id)}
          onGetPluginLogs={props.onGetPluginLogs}
          onRollbackPlugin={props.onRollbackPlugin}
          {...(props.onNotifyToast === undefined ? {} : { onNotifyToast: props.onNotifyToast })}
        />
      </section>
    </>
  );
}

/** 渲染遵循防遮挡 12px 侧边锚定且支持对称退场的 280px 插件参数配置浮层。 */
export function PluginInspectorPopover(props: PluginInspectorPopoverProps) {
  const { inspectorState, plugins, reducedMotion, onSyncHitRegions } = props;
  const livePlugin =
    inspectorState === null
      ? undefined
      : plugins.find((item) => item.id === inspectorState.pluginId);
  const liveEntry = useMemo(
    () =>
      inspectorState !== null && livePlugin !== undefined
        ? { widgetId: inspectorState.widgetId, plugin: livePlugin }
        : null,
    [inspectorState, livePlugin],
  );
  const { snapshot: activeEntry, isExiting } = useAnimatedSnapshot(
    liveEntry,
    C.EXIT_DURATION_MS,
    reducedMotion ?? false,
    onSyncHitRegions,
  );

  if (activeEntry === null) {
    return null;
  }

  return (
    <PluginInspectorPanelBody
      widgetId={activeEntry.widgetId}
      plugin={activeEntry.plugin}
      isExiting={isExiting}
      props={props}
    />
  );
}

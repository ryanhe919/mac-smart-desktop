// 渲染适用于 S 尺寸卡片或超过 4 项配置参数的 280px 侧边 Floating Inspector Popover。
import type {
  PluginGetLogsParams,
  PluginGetLogsResult,
  PluginRollbackParams,
  PluginUpdateConfigParams,
  RustPluginSummary,
} from "@bridge/types";
import { CloseIcon, SlidersIcon } from "@design-system/Icons";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useRef } from "react";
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
  onUpdatePluginConfig: (params: PluginUpdateConfigParams) => Promise<boolean>;
  onGetPluginLogs: (params: PluginGetLogsParams) => Promise<PluginGetLogsResult | null>;
  onRollbackPlugin: (params: PluginRollbackParams) => Promise<boolean>;
  onSyncHitRegions?: () => void;
  onClose: () => void;
}

/** 渲染遵循防遮挡 12px 侧边锚定的 280px 插件参数配置浮层。 */
export function PluginInspectorPopover(props: PluginInspectorPopoverProps) {
  const { inspectorState, plugins, pendingPluginIds, onClose } = props;
  const plugin =
    inspectorState === null
      ? undefined
      : plugins.find((item) => item.id === inspectorState.pluginId);
  const popoverRef = useRef<HTMLElement | null>(null);
  const position = useSidePopoverPosition(
    inspectorState?.widgetId ?? "",
    popoverRef,
    C.INSPECTOR_WIDTH_PX,
    C.INSPECTOR_MAX_HEIGHT_PX,
    props.onSyncHitRegions,
  );

  if (inspectorState === null || plugin === undefined) {
    return null;
  }

  return (
    <section
      ref={popoverRef}
      aria-label={`${C.INSPECTOR_TITLE}：${plugin.name}`}
      data-plugin-inspector-popover={plugin.id}
      data-hit-region={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-untransformed={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-id={C.INSPECTOR_HIT_ID}
      data-corner-radius={String(C.POPOVER_CORNER_RADIUS_PX)}
      data-glass-style={C.GLASS_STYLE}
      className="sd-glass-card sd-glass-regular sd-plugin-side-popover pointer-events-auto fixed z-50"
      style={{
        left: `${position.left}px`,
        top: `${position.top}px`,
        width: `${C.INSPECTOR_WIDTH_PX}px`,
        maxHeight: `${C.INSPECTOR_MAX_HEIGHT_PX}px`,
        transformOrigin: position.transformOrigin,
      }}
    >
      <div className="sd-plugin-popover-header">
        <div className="sd-plugin-popover-title-wrap">
          <SlidersIcon size={13} className="shrink-0 text-[var(--sd-accent)]" />
          <span className="sd-plugin-popover-title sd-truncate">{plugin.name}</span>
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
      <div className="sd-plugin-popover-scroll sd-widget-scroll">
        <PluginConfigForm plugin={plugin} onUpdatePluginConfig={props.onUpdatePluginConfig} />
      </div>
      <PluginInspectorFooter
        plugin={plugin}
        isBusy={pendingPluginIds.has(plugin.id)}
        onGetPluginLogs={props.onGetPluginLogs}
        onRollbackPlugin={props.onRollbackPlugin}
      />
    </section>
  );
}

// 渲染 M/L 尺寸小组件经 M6 360ms 3D 翻转后背面呈现的原位插件参数 Inspector 面板。
import type {
  PluginGetLogsParams,
  PluginGetLogsResult,
  PluginRollbackParams,
  PluginUpdateConfigParams,
  RustPluginSummary,
} from "@bridge/types";
import { SlidersIcon } from "@design-system/Icons";
import { PluginConfigForm } from "./PluginConfigForm";
import { PluginInspectorFooter } from "./PluginInspectorFooter";
import { PLUGIN_INSPECTOR_CONSTANTS as C } from "./constants";

/** 卡片背面原位插件参数面板属性契约。 */
export interface PluginInspectorCardBackProps {
  plugin: RustPluginSummary;
  isBusy: boolean;
  onUpdatePluginConfig: (params: PluginUpdateConfigParams) => Promise<boolean>;
  onGetPluginLogs: (params: PluginGetLogsParams) => Promise<PluginGetLogsResult | null>;
  onRollbackPlugin: (params: PluginRollbackParams) => Promise<boolean>;
  onNotifyToast?: (message: string) => void;
  onFlipBack: () => void;
}

/** 渲染 M/L 卡片背面零二次模糊的声明式参数调参面板与运行日志回滚底栏。 */
export function PluginInspectorCardBack({
  plugin,
  isBusy,
  onUpdatePluginConfig,
  onGetPluginLogs,
  onRollbackPlugin,
  onNotifyToast,
  onFlipBack,
}: PluginInspectorCardBackProps) {
  return (
    <div data-plugin-inspector-back={plugin.id} className="sd-plugin-card-back">
      <div className="sd-plugin-back-header">
        <div className="sd-plugin-popover-title-wrap">
          <SlidersIcon size={12} className="shrink-0 text-[var(--sd-accent)]" />
          <span className="sd-plugin-popover-title sd-truncate">{plugin.name}</span>
        </div>
        <button
          type="button"
          data-plugin-flip-back="true"
          className="sd-plugin-mini-btn sd-plugin-mini-btn--accent sd-focus-ring"
          onClick={onFlipBack}
        >
          {C.BACK_TO_FRONT_LABEL}
        </button>
      </div>
      <div className="sd-plugin-back-scroll sd-widget-scroll">
        <PluginConfigForm
          key={plugin.id}
          plugin={plugin}
          onUpdatePluginConfig={onUpdatePluginConfig}
        />
      </div>
      <PluginInspectorFooter
        key={plugin.id}
        plugin={plugin}
        isBusy={isBusy}
        onGetPluginLogs={onGetPluginLogs}
        onRollbackPlugin={onRollbackPlugin}
        {...(onNotifyToast === undefined ? {} : { onNotifyToast })}
      />
    </div>
  );
}

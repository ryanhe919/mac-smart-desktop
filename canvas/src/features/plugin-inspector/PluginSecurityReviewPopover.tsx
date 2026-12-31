// 渲染从 Mock 预览浮带或 S 尺寸卡片呼出的 340px 侧边 Regular Liquid Glass 安全审查浮层。
import type { PluginRollbackParams, RustPluginSummary } from "@bridge/types";
import { CloseIcon, RestoreIcon, ShieldIcon } from "@design-system/Icons";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useRef } from "react";
import { PluginExecutionEngineBadge } from "./PluginExecutionEngineBadge";
import { PluginSecurityMatrix } from "./PluginSecurityMatrix";
import { PLUGIN_INSPECTOR_CONSTANTS as C } from "./constants";
import { useSidePopoverPosition } from "./pluginInspectorPosition";

/** 当前打开的侧边安全审查浮层目标状态。 */
export interface OpenPluginReviewState {
  readonly widgetId: string;
  readonly pluginId: string;
}

/** 340px 侧边安全审查浮层组件属性契约。 */
export interface PluginSecurityReviewPopoverProps {
  reviewState: OpenPluginReviewState | null;
  plugins: readonly RustPluginSummary[];
  pendingPluginIds: ReadonlySet<string>;
  onApprovePlugin: (pluginId: string) => Promise<void>;
  onRemovePlugin: (pluginId: string) => Promise<void>;
  onRollbackPlugin: (params: PluginRollbackParams) => Promise<boolean>;
  onSyncHitRegions?: () => void;
  onClose: () => void;
}

/** 渲染侧边安全审查浮层的底部拒绝、回滚或保持预览及批准并运行操作栏。 */
function ReviewPopoverFooter({
  plugin,
  busy,
  onApprovePlugin,
  onRemovePlugin,
  onRollbackPlugin,
  onClose,
}: {
  plugin: RustPluginSummary;
  busy: boolean;
  onApprovePlugin: (pluginId: string) => Promise<void>;
  onRemovePlugin: (pluginId: string) => Promise<void>;
  onRollbackPlugin: (params: PluginRollbackParams) => Promise<boolean>;
  onClose: () => void;
}) {
  const canRollback = (plugin.snapshotCount ?? 0) > 0;
  return (
    <div className="sd-plugin-popover-footer">
      <button
        type="button"
        disabled={busy}
        data-plugin-action="remove"
        className="sd-plugin-btn sd-plugin-btn--danger sd-focus-ring"
        onClick={() => {
          void onRemovePlugin(plugin.id);
          onClose();
        }}
      >
        {C.REJECT_REMOVE_LABEL}
      </button>
      <div className="sd-plugin-popover-footer-right">
        {canRollback ? (
          <button
            type="button"
            disabled={busy}
            data-plugin-action="rollback"
            className="sd-plugin-btn sd-plugin-btn--secondary sd-focus-ring"
            onClick={() => void onRollbackPlugin({ pluginId: plugin.id })}
          >
            <RestoreIcon size={11} />
            <span>{C.ROLLBACK_BUTTON_LABEL}</span>
          </button>
        ) : (
          <button
            type="button"
            className="sd-plugin-btn sd-plugin-btn--secondary sd-focus-ring"
            onClick={onClose}
          >
            {C.KEEP_PREVIEW_LABEL}
          </button>
        )}
        <button
          type="button"
          disabled={busy}
          data-plugin-action="approve"
          className="sd-plugin-btn sd-plugin-btn--primary sd-focus-ring"
          onClick={() => {
            void onApprovePlugin(plugin.id);
            onClose();
          }}
        >
          {C.APPROVE_RUN_LABEL}
        </button>
      </div>
    </div>
  );
}

/** 渲染遵循防遮挡 12px 侧边锚定的 340px 插件安全审查 Popover 浮层。 */
export function PluginSecurityReviewPopover(props: PluginSecurityReviewPopoverProps) {
  const { reviewState, plugins, pendingPluginIds, onClose } = props;
  const plugin =
    reviewState === null ? undefined : plugins.find((item) => item.id === reviewState.pluginId);
  const popoverRef = useRef<HTMLElement | null>(null);
  const position = useSidePopoverPosition(
    reviewState?.widgetId ?? "",
    popoverRef,
    C.REVIEW_WIDTH_PX,
    C.REVIEW_MAX_HEIGHT_PX,
    props.onSyncHitRegions,
  );

  if (reviewState === null || plugin === undefined) {
    return null;
  }
  return (
    <section
      ref={popoverRef}
      aria-label={`${C.REVIEW_TITLE}：${plugin.name}`}
      data-plugin-review-popover={plugin.id}
      data-hit-region={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-untransformed={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-id={C.REVIEW_HIT_ID}
      data-corner-radius={String(C.POPOVER_CORNER_RADIUS_PX)}
      data-glass-style={C.GLASS_STYLE}
      className="sd-glass-card sd-glass-regular sd-plugin-side-popover sd-plugin-review-popover pointer-events-auto fixed z-50"
      style={{
        left: `${position.left}px`,
        top: `${position.top}px`,
        width: `${C.REVIEW_WIDTH_PX}px`,
        maxHeight: `${C.REVIEW_MAX_HEIGHT_PX}px`,
        transformOrigin: position.transformOrigin,
      }}
    >
      <div className="sd-plugin-popover-header">
        <div className="sd-plugin-popover-title-wrap">
          <ShieldIcon size={13} className="shrink-0 text-[var(--sd-warning)]" />
          <span className="sd-plugin-popover-title sd-truncate">{plugin.name}</span>
          <span className="sd-plugin-badge sd-mono-tabular">v{plugin.version}</span>
          <PluginExecutionEngineBadge executionEngine={plugin.executionEngine} />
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
        <p className="sd-plugin-gate-desc">{plugin.description}</p>
        <PluginSecurityMatrix plugin={plugin} defaultSourceExpanded={false} />
      </div>
      <ReviewPopoverFooter
        plugin={plugin}
        busy={pendingPluginIds.has(plugin.id)}
        onApprovePlugin={props.onApprovePlugin}
        onRemovePlugin={props.onRemovePlugin}
        onRollbackPlugin={props.onRollbackPlugin}
        onClose={onClose}
      />
    </section>
  );
}

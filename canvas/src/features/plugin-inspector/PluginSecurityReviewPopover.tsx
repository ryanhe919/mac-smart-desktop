// 渲染从 Mock 预览浮带或 S 尺寸卡片呼出的 340px 侧边 Regular Liquid Glass 安全审查浮层。
import type { PluginRollbackParams, RustPluginSummary } from "@bridge/types";
import { CloseIcon, RestoreIcon, ShieldIcon } from "@design-system/Icons";
import { OverlayDismissScrim } from "@layout/OverlayHitShell";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import { useMemo, useRef } from "react";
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
  reducedMotion?: boolean;
  onApprovePlugin: (pluginId: string) => Promise<void>;
  onRemovePlugin: (pluginId: string) => Promise<void>;
  onRollbackPlugin: (params: PluginRollbackParams) => Promise<boolean>;
  onNotifyToast?: (message: string) => void;
  onSyncHitRegions?: () => void;
  onClose: () => void;
}

/** 渲染安全审查浮层底栏右侧的回滚或保持预览次操作按钮。 */
function ReviewSecondaryActionButton({
  plugin,
  busy,
  onRollbackPlugin,
  onNotifyToast,
  onClose,
}: {
  plugin: RustPluginSummary;
  busy: boolean;
  onRollbackPlugin: (params: PluginRollbackParams) => Promise<boolean>;
  onNotifyToast?: (message: string) => void;
  onClose: () => void;
}) {
  if ((plugin.snapshotCount ?? 0) <= 0) {
    return (
      <button
        type="button"
        className="sd-plugin-btn sd-plugin-btn--secondary sd-focus-ring"
        onClick={onClose}
      >
        {C.KEEP_PREVIEW_LABEL}
      </button>
    );
  }
  return (
    <button
      type="button"
      disabled={busy}
      data-plugin-action="rollback"
      className="sd-plugin-btn sd-plugin-btn--secondary sd-focus-ring"
      onClick={() =>
        void onRollbackPlugin({ pluginId: plugin.id }).then((ok) => {
          if (ok) {
            onNotifyToast?.(C.ROLLBACK_SUCCESS_TOAST);
            onClose();
          }
        })
      }
    >
      <RestoreIcon size={11} />
      <span>{C.ROLLBACK_BUTTON_LABEL}</span>
    </button>
  );
}

/** 安全审查浮层底栏组件属性契约。 */
interface ReviewPopoverFooterProps {
  plugin: RustPluginSummary;
  busy: boolean;
  onApprovePlugin: (pluginId: string) => Promise<void>;
  onRemovePlugin: (pluginId: string) => Promise<void>;
  onRollbackPlugin: (params: PluginRollbackParams) => Promise<boolean>;
  onNotifyToast?: (message: string) => void;
  onClose: () => void;
}

/** 渲染侧边安全审查浮层的底部拒绝、回滚或保持预览及批准并运行操作栏。 */
function ReviewPopoverFooter(props: ReviewPopoverFooterProps) {
  const {
    plugin,
    busy,
    onApprovePlugin,
    onRemovePlugin,
    onRollbackPlugin,
    onNotifyToast,
    onClose,
  } = props;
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
        <ReviewSecondaryActionButton
          plugin={plugin}
          busy={busy}
          onRollbackPlugin={onRollbackPlugin}
          {...(onNotifyToast === undefined ? {} : { onNotifyToast })}
          onClose={onClose}
        />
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

/** 构造侧边安全审查浮层容器的无障碍属性、热区属性与几何定位样式。 */
function buildReviewSectionProps(
  plugin: RustPluginSummary,
  isExiting: boolean,
  position: ReturnType<typeof useSidePopoverPosition>,
) {
  return {
    "aria-label": isExiting ? undefined : `${C.REVIEW_TITLE}：${plugin.name}`,
    "aria-hidden": isExiting ? true : undefined,
    inert: isExiting ? true : undefined,
    "data-plugin-review-popover": plugin.id,
    "data-hit-region": isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-untransformed": isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    "data-hit-id": isExiting ? undefined : C.REVIEW_HIT_ID,
    "data-corner-radius": isExiting ? undefined : String(C.POPOVER_CORNER_RADIUS_PX),
    "data-glass-style": isExiting ? undefined : C.GLASS_STYLE,
    className: isExiting
      ? "sd-glass-card sd-glass-regular sd-plugin-side-popover sd-plugin-review-popover sd-plugin-side-popover--exiting pointer-events-none fixed z-[48]"
      : "sd-glass-card sd-glass-regular sd-plugin-side-popover sd-plugin-review-popover pointer-events-auto fixed z-[48]",
    style: {
      left: `${position.left}px`,
      top: `${position.top}px`,
      width: `${C.REVIEW_WIDTH_PX}px`,
      maxHeight: `${C.REVIEW_MAX_HEIGHT_PX}px`,
      transformOrigin: position.transformOrigin,
    },
  };
}

/** 安全审查浮层主体内容属性契约。 */
interface PluginReviewPanelBodyProps {
  widgetId: string;
  plugin: RustPluginSummary;
  isExiting: boolean;
  props: PluginSecurityReviewPopoverProps;
}

/** 渲染安全审查浮层顶栏的图标、名称、版本、执行引擎微标与关闭按钮。 */
function PluginReviewHeader({
  plugin,
  onClose,
}: {
  plugin: RustPluginSummary;
  onClose: () => void;
}) {
  return (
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
  );
}

/** 渲染单个目标插件的侧边安全审查 Popover 主体内容。 */
function PluginReviewPanelBody({ widgetId, plugin, isExiting, props }: PluginReviewPanelBodyProps) {
  const popoverRef = useRef<HTMLElement | null>(null);
  const position = useSidePopoverPosition(
    widgetId,
    popoverRef,
    C.REVIEW_WIDTH_PX,
    C.REVIEW_MAX_HEIGHT_PX,
    isExiting,
    props.onSyncHitRegions,
  );
  return (
    <>
      {!isExiting ? (
        <OverlayDismissScrim
          ariaLabel={C.SCRIM_ARIA_LABEL}
          hitId={C.REVIEW_SCRIM_HIT_ID}
          cornerRadius={C.SCRIM_CORNER_RADIUS_PX}
          glassStyle={C.SCRIM_GLASS_STYLE}
          zIndexClass="z-[46]"
          onDismiss={props.onClose}
        />
      ) : null}
      <section ref={popoverRef} {...buildReviewSectionProps(plugin, isExiting, position)}>
        <PluginReviewHeader plugin={plugin} onClose={props.onClose} />
        <div className="sd-plugin-popover-scroll sd-widget-scroll">
          <p className="sd-plugin-gate-desc">{plugin.description}</p>
          <PluginSecurityMatrix key={plugin.id} plugin={plugin} defaultSourceExpanded={false} />
        </div>
        <ReviewPopoverFooter
          plugin={plugin}
          busy={props.pendingPluginIds.has(plugin.id)}
          onApprovePlugin={props.onApprovePlugin}
          onRemovePlugin={props.onRemovePlugin}
          onRollbackPlugin={props.onRollbackPlugin}
          {...(props.onNotifyToast === undefined ? {} : { onNotifyToast: props.onNotifyToast })}
          onClose={props.onClose}
        />
      </section>
    </>
  );
}

/** 渲染遵循防遮挡 12px 侧边锚定且支持对称退场的 340px 插件安全审查 Popover 浮层。 */
export function PluginSecurityReviewPopover(props: PluginSecurityReviewPopoverProps) {
  const { reviewState, plugins, reducedMotion, onSyncHitRegions } = props;
  const livePlugin =
    reviewState === null ? undefined : plugins.find((item) => item.id === reviewState.pluginId);
  const liveEntry = useMemo(
    () =>
      reviewState !== null && livePlugin !== undefined
        ? { widgetId: reviewState.widgetId, plugin: livePlugin }
        : null,
    [reviewState, livePlugin],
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
    <PluginReviewPanelBody
      widgetId={activeEntry.widgetId}
      plugin={activeEntry.plugin}
      isExiting={isExiting}
      props={props}
    />
  );
}

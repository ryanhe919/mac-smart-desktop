// 渲染绑定 Rust 插件处于待授权、编译异常、运行异常或停用态时的 Apple Liquid Glass 门禁视图。
import type { PluginPermissions, PluginRuntimeStatus, RustPluginSummary } from "@bridge/types";
import { useState } from "react";
import { RUST_PLUGIN_GATE_CONSTANTS as C } from "./constants";

/** Rust 插件待授权与错误态门禁卡片属性契约。 */
export interface RustPluginGateCardProps {
  plugin: RustPluginSummary;
  isPending?: boolean;
  onApprovePlugin?: (pluginId: string) => Promise<void> | void;
  onSetPluginEnabled?: (pluginId: string, enabled: boolean) => Promise<void> | void;
  onRemovePlugin?: (pluginId: string) => Promise<void> | void;
}

/** 单条声明权限胶囊的展示文案与可选悬浮详情提示。 */
interface PermissionBadgeItem {
  readonly key: string;
  readonly label: string;
  readonly title?: string;
}

/** 将插件声明权限对象解析为供用户审查展示的中文胶囊列表。 */
function buildPermissionBadges(permissions: PluginPermissions): PermissionBadgeItem[] {
  const items: PermissionBadgeItem[] = [];
  if (permissions.readSystemMetrics) {
    items.push({ key: "metrics", label: C.PERM_SYSTEM_METRICS_LABEL });
  }
  if (permissions.spawnSubprocess) {
    items.push({ key: "subprocess", label: C.PERM_SUBPROCESS_LABEL });
  }
  if (permissions.networkLocalhost) {
    items.push({ key: "localhost", label: C.PERM_LOCALHOST_LABEL });
  }
  if (permissions.readFilesystemPaths.length > 0) {
    items.push({
      key: "fs",
      label: C.PERM_FS_READ_LABEL,
      title: permissions.readFilesystemPaths.join("\n"),
    });
  }
  return items.length > 0 ? items : [{ key: "minimal", label: C.PERM_MINIMAL_LABEL }];
}

/** 根据插件运行状态解析顶栏状态圆点类名与中文徽标信息。 */
function resolveStatusPresentation(status: PluginRuntimeStatus): {
  dotClass: string;
  badgeClass: string;
  label: string;
} {
  switch (status) {
    case "pending_approval":
      return {
        dotClass: "sd-plugin-gate-dot sd-plugin-gate-dot--pending",
        badgeClass: "sd-plugin-badge sd-plugin-badge--warning",
        label: C.STATUS_PENDING_LABEL,
      };
    case "compile_error":
      return {
        dotClass: "sd-plugin-gate-dot sd-plugin-gate-dot--error",
        badgeClass: "sd-plugin-badge sd-plugin-badge--danger",
        label: C.STATUS_COMPILE_ERROR_LABEL,
      };
    case "runtime_error":
      return {
        dotClass: "sd-plugin-gate-dot sd-plugin-gate-dot--error",
        badgeClass: "sd-plugin-badge sd-plugin-badge--danger",
        label: C.STATUS_RUNTIME_ERROR_LABEL,
      };
    default:
      return {
        dotClass: "sd-plugin-gate-dot sd-plugin-gate-dot--stopped",
        badgeClass: "sd-plugin-badge",
        label: C.STATUS_STOPPED_LABEL,
      };
  }
}

/** 渲染门禁卡片顶部插件名称、来源徽章、构建形态与当前状态微标行。 */
function PluginGateHeader({ plugin }: { plugin: RustPluginSummary }) {
  const statusInfo = resolveStatusPresentation(plugin.status);
  const sourceLabel = plugin.source === "ai_generated" ? C.SOURCE_AI_LABEL : C.SOURCE_LOCAL_LABEL;
  const buildLabel =
    plugin.buildKind === "rustc_single" ? C.BUILD_RUSTC_LABEL : C.BUILD_CARGO_LABEL;
  return (
    <div className="sd-plugin-gate-header">
      <div className="sd-plugin-gate-title-group">
        <span className={statusInfo.dotClass} aria-hidden="true" />
        <span className="sd-plugin-gate-name sd-truncate" title={plugin.name}>
          {plugin.name}
        </span>
      </div>
      <div className="sd-plugin-gate-badges">
        <span className="sd-plugin-badge sd-plugin-badge--accent">{sourceLabel}</span>
        <span className="sd-plugin-badge sd-mono-tabular">{buildLabel}</span>
        <span className={statusInfo.badgeClass}>{statusInfo.label}</span>
      </div>
    </div>
  );
}

/** 渲染待授权态的插件简介、权限胶囊列表与可折叠 SF Mono 源码审阅区。 */
function PendingApprovalBody({ plugin }: { plugin: RustPluginSummary }) {
  const [sourceExpanded, setSourceExpanded] = useState<boolean>(false);
  const permissions = buildPermissionBadges(plugin.permissions);
  const hasPreview = plugin.sourcePreview !== null && plugin.sourcePreview.length > 0;
  return (
    <div className="sd-plugin-gate-body sd-widget-scroll">
      <p className="sd-plugin-gate-desc">{plugin.description}</p>
      <div className="sd-plugin-perm-row">
        {permissions.map((perm) => (
          <span key={perm.key} title={perm.title} className="sd-plugin-perm-pill">
            {perm.label}
          </span>
        ))}
      </div>
      {hasPreview ? (
        <>
          <button
            type="button"
            aria-expanded={sourceExpanded}
            data-plugin-source-toggle="true"
            className="sd-plugin-source-toggle sd-focus-ring"
            onClick={() => setSourceExpanded((prev) => !prev)}
          >
            {sourceExpanded ? C.SOURCE_HIDE_LABEL : C.SOURCE_SHOW_LABEL}
          </button>
          {sourceExpanded ? (
            <pre className="sd-plugin-source-code sd-mono-tabular sd-widget-scroll">
              {plugin.sourcePreview}
            </pre>
          ) : null}
        </>
      ) : null}
    </div>
  );
}

/** 渲染编译失败、运行异常或已停用状态的主体诊断信息区域。 */
function NonPendingPluginBody({ plugin }: { plugin: RustPluginSummary }) {
  if (plugin.status === "stopped") {
    return (
      <div className="sd-plugin-gate-body sd-widget-scroll">
        <p className="sd-plugin-gate-desc">{plugin.description}</p>
        <p className="sd-plugin-gate-desc">{C.STOPPED_NOTICE_TEXT}</p>
      </div>
    );
  }
  const fallback =
    plugin.status === "compile_error" ? C.COMPILE_ERROR_FALLBACK : C.RUNTIME_ERROR_FALLBACK;
  const errorDetail =
    plugin.lastError !== null && plugin.lastError.trim().length > 0 ? plugin.lastError : fallback;
  return (
    <div className="sd-plugin-gate-body sd-widget-scroll">
      <pre className="sd-plugin-error-box sd-mono-tabular sd-widget-scroll">{errorDetail}</pre>
    </div>
  );
}

/** 渲染卡片底部对应待授权、异常或停用态的主次快捷操作按钮栏。 */
function PluginGateActions({
  plugin,
  isPending,
  onApprovePlugin,
  onSetPluginEnabled,
  onRemovePlugin,
}: RustPluginGateCardProps) {
  const busy = isPending === true;
  const handleRemove = (): void => {
    void onRemovePlugin?.(plugin.id);
  };
  if (plugin.status === "pending_approval") {
    return (
      <div className="sd-plugin-gate-actions">
        <button
          type="button"
          disabled={busy}
          data-plugin-action="remove"
          className="sd-plugin-btn sd-plugin-btn--danger sd-focus-ring"
          onClick={handleRemove}
        >
          {C.REMOVE_BUTTON_LABEL}
        </button>
        <button
          type="button"
          disabled={busy}
          data-plugin-action="approve"
          className="sd-plugin-btn sd-plugin-btn--primary sd-focus-ring"
          onClick={() => void onApprovePlugin?.(plugin.id)}
        >
          {busy ? C.APPROVE_LOADING_LABEL : C.APPROVE_BUTTON_LABEL}
        </button>
      </div>
    );
  }
  const isStopped = plugin.status === "stopped";
  const primaryLabel = busy
    ? isStopped
      ? C.APPROVE_LOADING_LABEL
      : C.PROCESSING_LABEL
    : isStopped
      ? C.START_PLUGIN_LABEL
      : C.RETRY_ENABLE_LABEL;
  const primaryClass = isStopped
    ? "sd-plugin-btn sd-plugin-btn--primary sd-focus-ring"
    : "sd-plugin-btn sd-plugin-btn--secondary sd-focus-ring";
  return (
    <div className="sd-plugin-gate-actions">
      <button
        type="button"
        disabled={busy}
        data-plugin-action="remove"
        className="sd-plugin-btn sd-plugin-btn--danger sd-focus-ring"
        onClick={handleRemove}
      >
        {C.REMOVE_BUTTON_LABEL}
      </button>
      <button
        type="button"
        disabled={busy}
        data-plugin-action="enable"
        className={primaryClass}
        onClick={() => void onSetPluginEnabled?.(plugin.id, true)}
      >
        {primaryLabel}
      </button>
    </div>
  );
}

/** 渲染遵循 Apple Liquid Glass 规范的 Rust 插件待授权审阅与错误恢复卡片主体。 */
export function RustPluginGateCard(props: RustPluginGateCardProps) {
  const { plugin } = props;
  return (
    <div
      data-plugin-gate-status={plugin.status}
      data-plugin-id={plugin.id}
      className="sd-plugin-gate"
    >
      <PluginGateHeader plugin={plugin} />
      {plugin.status === "pending_approval" ? (
        <PendingApprovalBody plugin={plugin} />
      ) : (
        <NonPendingPluginBody plugin={plugin} />
      )}
      <PluginGateActions {...props} />
    </div>
  );
}

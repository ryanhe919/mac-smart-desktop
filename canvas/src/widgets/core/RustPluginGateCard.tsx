// 渲染 Rust 插件待授权双栏能力矩阵、Mock 预览琥珀浮带与可 AI 一键诊断修复的异常门禁视图。
import type { PluginRollbackParams, PluginRuntimeStatus, RustPluginSummary } from "@bridge/types";
import { RestoreIcon, ShieldIcon, SparklesIcon } from "@design-system/Icons";
import { PluginSecurityMatrix } from "@features/plugin-inspector/PluginSecurityMatrix";
import { PLUGIN_INSPECTOR_CONSTANTS as INSP_C } from "@features/plugin-inspector/constants";
import { type ReactNode, useState } from "react";
import { RUST_PLUGIN_GATE_CONSTANTS as C } from "./constants";

/** Rust 插件待授权与错误态门禁卡片属性契约。 */
export interface RustPluginGateCardProps {
  plugin: RustPluginSummary;
  isPending?: boolean;
  isCompactCard?: boolean;
  onApprovePlugin?: (pluginId: string) => Promise<void> | void;
  onSetPluginEnabled?: (pluginId: string, enabled: boolean) => Promise<void> | void;
  onRemovePlugin?: (pluginId: string) => Promise<void> | void;
  onRollbackPlugin?: (params: PluginRollbackParams) => Promise<boolean>;
  onOpenSecurityReview?: (pluginId: string) => void;
  onDiagnoseWithAI?: (plugin: RustPluginSummary) => void;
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

/** 从原始报错文本提炼 1 句面向用户的人话根因摘要。 */
function deriveHumanRootCause(plugin: RustPluginSummary): string {
  const isCompile = plugin.status === "compile_error";
  const fallback = isCompile ? C.COMPILE_ERROR_FALLBACK : C.RUNTIME_ERROR_FALLBACK;
  const raw = plugin.lastError?.trim() ?? "";
  if (raw.length === 0) {
    return fallback;
  }
  const firstLine = raw.split(/\r?\n/)[0]?.trim() ?? raw;
  const clipped =
    firstLine.length > C.ROOT_CAUSE_MAX_LEN
      ? `${firstLine.slice(0, C.ROOT_CAUSE_MAX_LEN)}…`
      : firstLine;
  const prefix = isCompile ? C.ROOT_CAUSE_COMPILE_PREFIX : C.ROOT_CAUSE_RUNTIME_PREFIX;
  return `${prefix}${clipped}`;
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

/** 渲染编译或运行异常态的「1 句人话根因 + 可折叠等宽日志」诊断主体。 */
function ErrorDiagnosticBody({ plugin }: { plugin: RustPluginSummary }) {
  const [logsExpanded, setLogsExpanded] = useState<boolean>(true);
  const fallback =
    plugin.status === "compile_error" ? C.COMPILE_ERROR_FALLBACK : C.RUNTIME_ERROR_FALLBACK;
  const errorDetail =
    plugin.lastError !== null && plugin.lastError.trim().length > 0 ? plugin.lastError : fallback;
  const rootCause = deriveHumanRootCause(plugin);

  return (
    <div className="sd-plugin-gate-body sd-widget-scroll">
      <p data-plugin-root-cause="true" className="sd-plugin-root-cause">
        {rootCause}
      </p>
      <button
        type="button"
        aria-expanded={logsExpanded}
        data-plugin-error-logs-toggle="true"
        className="sd-plugin-source-toggle sd-focus-ring"
        onClick={() => setLogsExpanded((prev) => !prev)}
      >
        {logsExpanded ? INSP_C.ERROR_LOGS_HIDE_LABEL : INSP_C.ERROR_LOGS_SHOW_LABEL}
      </button>
      {logsExpanded ? (
        <pre className="sd-plugin-error-box sd-mono-tabular sd-widget-scroll">{errorDetail}</pre>
      ) : null}
    </div>
  );
}

/** 渲染插件门禁操作栏共享的移除按钮与可选快照回滚按钮。 */
function GateCommonActions({
  pluginId,
  busy,
  canRollback,
  onRemovePlugin,
  onRollbackPlugin,
}: {
  pluginId: string;
  busy: boolean;
  canRollback: boolean;
  onRemovePlugin?: ((pluginId: string) => Promise<void> | void) | undefined;
  onRollbackPlugin?: ((params: PluginRollbackParams) => Promise<boolean>) | undefined;
}) {
  return (
    <>
      <button
        type="button"
        disabled={busy}
        data-plugin-action="remove"
        className="sd-plugin-btn sd-plugin-btn--danger sd-focus-ring"
        onClick={() => void onRemovePlugin?.(pluginId)}
      >
        {C.REMOVE_BUTTON_LABEL}
      </button>
      {canRollback && onRollbackPlugin !== undefined ? (
        <button
          type="button"
          disabled={busy}
          data-plugin-action="rollback"
          className="sd-plugin-btn sd-plugin-btn--secondary sd-focus-ring"
          onClick={() => void onRollbackPlugin({ pluginId })}
        >
          <RestoreIcon size={11} />
          <span>{INSP_C.ROLLBACK_BUTTON_LABEL}</span>
        </button>
      ) : null}
    </>
  );
}

/** 渲染待授权态操作按钮栏，支持 S 尺寸卡片呼出 340px 侧边安全审查 Popover 与回滚。 */
function PendingGateActions(props: RustPluginGateCardProps) {
  const { plugin, isPending, isCompactCard, onOpenSecurityReview, onRollbackPlugin } = props;
  const busy = isPending === true;
  const canRollback = (plugin.snapshotCount ?? 0) > 0 && onRollbackPlugin !== undefined;
  return (
    <div className="sd-plugin-gate-actions">
      <GateCommonActions
        pluginId={plugin.id}
        busy={busy}
        canRollback={canRollback}
        onRemovePlugin={props.onRemovePlugin}
        onRollbackPlugin={onRollbackPlugin}
      />
      {isCompactCard === true && onOpenSecurityReview !== undefined ? (
        <button
          type="button"
          disabled={busy}
          data-plugin-action="review"
          className="sd-plugin-btn sd-plugin-btn--secondary sd-focus-ring"
          onClick={() => onOpenSecurityReview(plugin.id)}
        >
          {INSP_C.REVIEW_AND_ENABLE_LABEL}
        </button>
      ) : null}
      <button
        type="button"
        disabled={busy}
        data-plugin-action="approve"
        className="sd-plugin-btn sd-plugin-btn--primary sd-focus-ring"
        onClick={() => void props.onApprovePlugin?.(plugin.id)}
      >
        {busy ? C.APPROVE_LOADING_LABEL : C.APPROVE_BUTTON_LABEL}
      </button>
    </div>
  );
}

/** 渲染异常态与停用态底部操作按钮栏，异常态优先呈现「AI 一键诊断修复」主按钮。 */
function NonPendingGateActions(props: RustPluginGateCardProps) {
  const { plugin, isPending, onRollbackPlugin, onDiagnoseWithAI } = props;
  const busy = isPending === true;
  const isStopped = plugin.status === "stopped";
  const canRollback =
    !isStopped && (plugin.snapshotCount ?? 0) > 0 && onRollbackPlugin !== undefined;
  const enableLabel = busy
    ? isStopped
      ? C.APPROVE_LOADING_LABEL
      : C.PROCESSING_LABEL
    : isStopped
      ? C.START_PLUGIN_LABEL
      : C.RETRY_ENABLE_LABEL;
  return (
    <div className="sd-plugin-gate-actions">
      <GateCommonActions
        pluginId={plugin.id}
        busy={busy}
        canRollback={canRollback}
        onRemovePlugin={props.onRemovePlugin}
        onRollbackPlugin={onRollbackPlugin}
      />
      <button
        type="button"
        disabled={busy}
        data-plugin-action="enable"
        className={
          isStopped
            ? "sd-plugin-btn sd-plugin-btn--primary sd-focus-ring"
            : "sd-plugin-btn sd-plugin-btn--secondary sd-focus-ring"
        }
        onClick={() => void props.onSetPluginEnabled?.(plugin.id, true)}
      >
        {enableLabel}
      </button>
      {!isStopped && onDiagnoseWithAI !== undefined ? (
        <button
          type="button"
          disabled={busy}
          data-plugin-action="ai-fix"
          className="sd-plugin-btn sd-plugin-btn--primary sd-focus-ring"
          onClick={() => onDiagnoseWithAI(plugin)}
        >
          <SparklesIcon size={11} />
          <span>{INSP_C.AI_FIX_BUTTON_LABEL}</span>
        </button>
      ) : null}
    </div>
  );
}

/** 渲染待授权且具备 samplePayloads 时的真实 Mock 预览容器与顶部 28px 琥珀授权浮带。 */
export function PluginMockPreviewShell({
  plugin,
  isPending,
  onOpenSecurityReview,
  onRemovePlugin,
  children,
}: {
  plugin: RustPluginSummary;
  isPending?: boolean;
  onOpenSecurityReview: (pluginId: string) => void;
  onRemovePlugin?: (pluginId: string) => Promise<void> | void;
  children: ReactNode;
}) {
  const busy = isPending === true;
  return (
    <div
      data-plugin-mock-preview={plugin.id}
      data-plugin-gate-status={plugin.status}
      className="sd-plugin-preview-shell"
    >
      <div className="sd-plugin-preview-banner">
        <span className="sd-plugin-preview-lead sd-truncate">
          <ShieldIcon size={12} className="shrink-0" />
          <span className="sd-truncate">{INSP_C.PREVIEW_BANNER_TEXT}</span>
        </span>
        <div className="sd-plugin-preview-actions">
          <button
            type="button"
            disabled={busy}
            data-plugin-action="review"
            className="sd-plugin-preview-btn sd-focus-ring"
            onClick={() => onOpenSecurityReview(plugin.id)}
          >
            {INSP_C.REVIEW_AND_ENABLE_LABEL}
          </button>
          <button
            type="button"
            disabled={busy}
            data-plugin-action="remove"
            className="sd-plugin-preview-btn sd-plugin-preview-btn--ghost sd-focus-ring"
            onClick={() => void onRemovePlugin?.(plugin.id)}
          >
            {C.REMOVE_BUTTON_LABEL}
          </button>
        </div>
      </div>
      <div className="sd-plugin-preview-body">{children}</div>
    </div>
  );
}

/** 渲染遵循 Apple Liquid Glass 规范的 Rust 插件待授权双栏审查与异常恢复卡片主体。 */
export function RustPluginGateCard(props: RustPluginGateCardProps) {
  const { plugin, isCompactCard } = props;
  return (
    <div
      data-plugin-gate-status={plugin.status}
      data-plugin-id={plugin.id}
      className={
        isCompactCard === true ? "sd-plugin-gate sd-plugin-gate--compact" : "sd-plugin-gate"
      }
    >
      <PluginGateHeader plugin={plugin} />
      {plugin.status === "pending_approval" ? (
        <div className="sd-plugin-gate-body sd-widget-scroll">
          <p className="sd-plugin-gate-desc">{plugin.description}</p>
          <PluginSecurityMatrix plugin={plugin} defaultSourceExpanded={false} />
        </div>
      ) : plugin.status === "stopped" ? (
        <div className="sd-plugin-gate-body sd-widget-scroll">
          <p className="sd-plugin-gate-desc">{plugin.description}</p>
          <p className="sd-plugin-gate-desc">{C.STOPPED_NOTICE_TEXT}</p>
        </div>
      ) : (
        <ErrorDiagnosticBody plugin={plugin} />
      )}
      {plugin.status === "pending_approval" ? (
        <PendingGateActions {...props} />
      ) : (
        <NonPendingGateActions {...props} />
      )}
    </div>
  );
}

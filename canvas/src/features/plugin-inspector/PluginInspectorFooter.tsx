// 渲染插件参数 Inspector 底部常驻状态指示、最近轮转日志展开区与一键版本快照回滚按钮。
import type {
  PluginGetLogsParams,
  PluginGetLogsResult,
  PluginRollbackParams,
  PluginRuntimeStatus,
  RustPluginSummary,
} from "@bridge/types";
import { RestoreIcon, TerminalIcon } from "@design-system/Icons";
import { useState } from "react";
import { PluginExecutionEngineBadge } from "./PluginExecutionEngineBadge";
import { PLUGIN_INSPECTOR_CONSTANTS as C } from "./constants";

/** 插件参数 Inspector 底栏属性契约。 */
export interface PluginInspectorFooterProps {
  plugin: RustPluginSummary;
  isBusy: boolean;
  onGetPluginLogs: (params: PluginGetLogsParams) => Promise<PluginGetLogsResult | null>;
  onRollbackPlugin: (params: PluginRollbackParams) => Promise<boolean>;
  onNotifyToast?: (message: string) => void;
}

/** 根据插件运行状态返回紧凑底栏圆点类名与中文状态标签。 */
function resolveFooterStatus(status: PluginRuntimeStatus): { dotClass: string; label: string } {
  if (status === "running") {
    return {
      dotClass: "sd-plugin-footer-dot sd-plugin-footer-dot--running",
      label: C.STATUS_RUNNING_LABEL,
    };
  }
  if (status === "pending_approval") {
    return {
      dotClass: "sd-plugin-footer-dot sd-plugin-footer-dot--pending",
      label: C.STATUS_PENDING_LABEL,
    };
  }
  if (status === "stopped") {
    return {
      dotClass: "sd-plugin-footer-dot sd-plugin-footer-dot--stopped",
      label: C.STATUS_STOPPED_LABEL,
    };
  }
  return {
    dotClass: "sd-plugin-footer-dot sd-plugin-footer-dot--error",
    label: C.STATUS_ERROR_LABEL,
  };
}

/** 渲染插件最近轮转日志的等宽可滚动展开区域。 */
function PluginFooterLogsPanel({
  loadingLogs,
  logLines,
}: {
  loadingLogs: boolean;
  logLines: readonly string[] | null;
}) {
  const content = loadingLogs
    ? C.LOGS_LOADING_TEXT
    : logLines !== null && logLines.length > 0
      ? logLines.join("\n")
      : C.LOGS_EMPTY_TEXT;
  return (
    <pre
      data-plugin-logs-box="true"
      className="sd-plugin-logs-box sd-mono-tabular sd-widget-scroll"
    >
      {content}
    </pre>
  );
}

/** 渲染底栏右侧的日志折叠切换与可选快照回滚按钮组。 */
function PluginFooterActionButtons({
  logsOpen,
  canRollback,
  isBusy,
  onToggleLogs,
  onRollback,
}: {
  logsOpen: boolean;
  canRollback: boolean;
  isBusy: boolean;
  onToggleLogs: () => void;
  onRollback: () => void;
}) {
  return (
    <div className="sd-plugin-footer-actions">
      <button
        type="button"
        aria-expanded={logsOpen}
        data-plugin-logs-toggle="true"
        className="sd-plugin-mini-btn sd-focus-ring"
        onClick={onToggleLogs}
      >
        <TerminalIcon size={11} />
        <span>{logsOpen ? C.LOGS_TOGGLE_HIDE : C.LOGS_TOGGLE_SHOW}</span>
      </button>
      {canRollback ? (
        <button
          type="button"
          disabled={isBusy}
          data-plugin-action="rollback"
          className="sd-plugin-mini-btn sd-focus-ring"
          onClick={onRollback}
        >
          <RestoreIcon size={11} />
          <span>{C.ROLLBACK_BUTTON_LABEL}</span>
        </button>
      ) : null}
    </div>
  );
}

/** 渲染包含实时运行状态、最近轮转日志折叠视图与快照回滚入口的运维底栏。 */
export function PluginInspectorFooter({
  plugin,
  isBusy,
  onGetPluginLogs,
  onRollbackPlugin,
  onNotifyToast,
}: PluginInspectorFooterProps) {
  const [logsOpen, setLogsOpen] = useState<boolean>(false);
  const [loadingLogs, setLoadingLogs] = useState<boolean>(false);
  const [logLines, setLogLines] = useState<string[] | null>(null);
  const statusInfo = resolveFooterStatus(plugin.status);
  const canRollback = (plugin.snapshotCount ?? 0) > 0;
  const handleToggleLogs = (): void => {
    const nextOpen = !logsOpen;
    setLogsOpen(nextOpen);
    if (nextOpen) {
      setLoadingLogs(true);
      void onGetPluginLogs({ pluginId: plugin.id, limit: C.LOG_FETCH_LIMIT }).then((res) => {
        setLogLines(res?.lines ?? []);
        setLoadingLogs(false);
      });
    }
  };
  const handleRollback = (): void => {
    void onRollbackPlugin({ pluginId: plugin.id }).then((ok) => {
      if (ok) {
        onNotifyToast?.(C.ROLLBACK_SUCCESS_TOAST);
      }
    });
  };
  return (
    <div className="sd-plugin-inspector-footer-wrap">
      {logsOpen ? <PluginFooterLogsPanel loadingLogs={loadingLogs} logLines={logLines} /> : null}
      <div className="sd-plugin-inspector-footer">
        <div className="sd-plugin-footer-meta">
          <span className="sd-plugin-footer-status">
            <span className={statusInfo.dotClass} aria-hidden="true" />
            <span>{statusInfo.label}</span>
          </span>
          <PluginExecutionEngineBadge executionEngine={plugin.executionEngine} />
        </div>
        <PluginFooterActionButtons
          logsOpen={logsOpen}
          canRollback={canRollback}
          isBusy={isBusy}
          onToggleLogs={handleToggleLogs}
          onRollback={handleRollback}
        />
      </div>
    </div>
  );
}

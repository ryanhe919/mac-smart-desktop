// 渲染 Rust 插件权限与系统安全护栏双栏能力对比矩阵及点击权限联动高亮源码审阅区。
import type { PluginCommandSpec, PluginPermissions, RustPluginSummary } from "@bridge/types";
import { LockIcon, ShieldIcon } from "@design-system/Icons";
import { RUST_PLUGIN_GATE_CONSTANTS as GATE_C } from "@widgets/core/constants";
import { useEffect, useRef, useState } from "react";
import {
  PLUGIN_INSPECTOR_CONSTANTS as C,
  PLUGIN_PERM_SOURCE_KEYWORDS,
  PLUGIN_SECURITY_GUARDRAILS,
  PLUGIN_SENSITIVE_SOURCE_KEYWORDS,
  PLUGIN_WASM_SECURITY_GUARDRAILS,
  type PluginGuardrailItem,
} from "./constants";

/** 单条声明权限胶囊展示项结构。 */
export interface PluginPermissionBadge {
  readonly key: string;
  readonly label: string;
}

/** 将插件权限配置解析为可交互点击联动源码高亮的权限胶囊数组。 */
export function buildPluginPermissionBadges(
  permissions: PluginPermissions,
): PluginPermissionBadge[] {
  const items: PluginPermissionBadge[] = [];
  if (permissions.readSystemMetrics) {
    items.push({ key: "metrics", label: GATE_C.PERM_SYSTEM_METRICS_LABEL });
  }
  if (permissions.spawnSubprocess) {
    items.push({ key: "subprocess", label: GATE_C.PERM_SUBPROCESS_LABEL });
  }
  if (permissions.networkLocalhost) {
    items.push({ key: "localhost", label: GATE_C.PERM_LOCALHOST_LABEL });
  }
  if (permissions.readFilesystemPaths.length > 0) {
    items.push({ key: "fs", label: GATE_C.PERM_FS_READ_LABEL });
  }
  return items.length > 0 ? items : [{ key: "minimal", label: GATE_C.PERM_MINIMAL_LABEL }];
}

/** 判断某行 Rust 源码是否命中当前聚焦权限或全局敏感调用关键字。 */
function isSourceLineHighlighted(line: string, focusedPermKey: string | null): boolean {
  const keywords =
    focusedPermKey !== null
      ? (PLUGIN_PERM_SOURCE_KEYWORDS[focusedPermKey] ?? PLUGIN_SENSITIVE_SOURCE_KEYWORDS)
      : PLUGIN_SENSITIVE_SOURCE_KEYWORDS;
  return keywords.some((kw) => line.includes(kw));
}

/** 渲染带行号、敏感调用琥珀高亮与自动滚动定位的等宽 Rust 源码审阅块。 */
function HighlightedSourceCode({
  source,
  focusedPermKey,
}: {
  source: string;
  focusedPermKey: string | null;
}) {
  const firstMatchRef = useRef<HTMLDivElement | null>(null);
  const lines = source.split("\n");
  const firstMatchIndex = lines.findIndex((line) => isSourceLineHighlighted(line, focusedPermKey));

  useEffect(() => {
    if (focusedPermKey !== null && firstMatchRef.current !== null) {
      firstMatchRef.current.scrollIntoView?.({ block: "nearest", behavior: "auto" });
    }
  }, [focusedPermKey]);

  return (
    <pre className="sd-plugin-source-code sd-mono-tabular sd-widget-scroll">
      {lines.map((line, idx) => {
        const highlighted = isSourceLineHighlighted(line, focusedPermKey);
        return (
          <div
            key={`${idx}-${line.slice(0, 12)}`}
            ref={idx === firstMatchIndex ? firstMatchRef : undefined}
            data-source-highlighted={highlighted ? "true" : undefined}
            className={
              highlighted
                ? "sd-plugin-source-line sd-plugin-source-line--hit"
                : "sd-plugin-source-line"
            }
          >
            <span className="sd-plugin-source-ln">{idx + 1}</span>
            <span className="sd-plugin-source-text">{line.length > 0 ? line : " "}</span>
          </div>
        );
      })}
    </pre>
  );
}

/** 渲染双栏能力矩阵左栏「本插件申请的权限」可点击胶囊列表。 */
function PermissionRequestColumn({
  permissions,
  focusedPermKey,
  onClickPermission,
}: {
  permissions: readonly PluginPermissionBadge[];
  focusedPermKey: string | null;
  onClickPermission: (key: string) => void;
}) {
  return (
    <div className="sd-plugin-matrix-col">
      <div className="sd-plugin-matrix-heading sd-plugin-matrix-heading--allow">
        <ShieldIcon size={11} />
        <span>{C.ALLOW_COLUMN_TITLE}</span>
      </div>
      <div className="sd-plugin-perm-row">
        {permissions.map((perm) => (
          <button
            key={perm.key}
            type="button"
            data-perm-key={perm.key}
            aria-pressed={focusedPermKey === perm.key}
            className={
              focusedPermKey === perm.key
                ? "sd-plugin-perm-pill sd-plugin-perm-pill--active sd-focus-ring"
                : "sd-plugin-perm-pill sd-focus-ring"
            }
            onClick={() => onClickPermission(perm.key)}
          >
            {perm.label}
          </button>
        ))}
      </div>
    </div>
  );
}

/** 渲染双栏能力矩阵右栏「系统强制安全护栏」常规或 WASM 专属硬隔离条目列表。 */
function SecurityGuardrailColumn({
  guardrails,
  isWasmSandbox,
}: {
  guardrails: readonly PluginGuardrailItem[];
  isWasmSandbox: boolean;
}) {
  const headingClass = isWasmSandbox
    ? "sd-plugin-matrix-heading sd-plugin-matrix-heading--guard-wasm"
    : "sd-plugin-matrix-heading sd-plugin-matrix-heading--guard";
  const pillClass = isWasmSandbox
    ? "sd-plugin-guardrail-pill sd-plugin-guardrail-pill--wasm"
    : "sd-plugin-guardrail-pill";
  return (
    <div className="sd-plugin-matrix-col" data-guardrail-engine={isWasmSandbox ? "wasm" : "native"}>
      <div className={headingClass}>
        <LockIcon locked={true} size={11} />
        <span>{C.GUARDRAIL_COLUMN_TITLE}</span>
      </div>
      <div className="sd-plugin-perm-row">
        {guardrails.map((rail) => (
          <span key={rail.key} data-guardrail-key={rail.key} className={pillClass}>
            {rail.label}
          </span>
        ))}
      </div>
    </div>
  );
}

/** 渲染「本插件申请的权限」与「系统强制安全护栏」双栏对比网格。 */
function CapabilityComparisonColumns({
  permissions,
  guardrails,
  isWasmSandbox,
  focusedPermKey,
  onClickPermission,
}: {
  permissions: readonly PluginPermissionBadge[];
  guardrails: readonly PluginGuardrailItem[];
  isWasmSandbox: boolean;
  focusedPermKey: string | null;
  onClickPermission: (key: string) => void;
}) {
  return (
    <div className="sd-plugin-matrix-grid">
      <PermissionRequestColumn
        permissions={permissions}
        focusedPermKey={focusedPermKey}
        onClickPermission={onClickPermission}
      />
      <SecurityGuardrailColumn guardrails={guardrails} isWasmSandbox={isWasmSandbox} />
    </div>
  );
}

/** 渲染插件声明的完整可读文件路径列表与双向命令白名单明细块。 */
function PluginDeclaredDetails({
  readPaths,
  commands,
}: {
  readPaths: readonly string[];
  commands: readonly PluginCommandSpec[];
}) {
  return (
    <>
      {readPaths.length > 0 ? (
        <div className="sd-plugin-detail-block">
          <div className="sd-plugin-detail-label">{C.PATHS_SECTION_LABEL}</div>
          <ul className="sd-plugin-path-list sd-mono-tabular">
            {readPaths.map((fsPath) => (
              <li key={fsPath} className="sd-plugin-path-item">
                {fsPath}
              </li>
            ))}
          </ul>
        </div>
      ) : null}
      {commands.length > 0 ? (
        <div className="sd-plugin-detail-block">
          <div className="sd-plugin-detail-label">{C.COMMANDS_SECTION_LABEL}</div>
          <div className="sd-plugin-perm-row">
            {commands.map((cmd) => (
              <span key={cmd.name} className="sd-plugin-cmd-pill sd-mono-tabular">
                {cmd.name}
                {cmd.mutating === true ? C.MUTATING_COMMAND_TAG : ""}
              </span>
            ))}
          </div>
        </div>
      ) : null}
    </>
  );
}

/** 渲染「允许申请能力 vs 系统强制安全护栏」双栏对比矩阵、完整路径与联动高亮源码区。 */
export function PluginSecurityMatrix({
  plugin,
  defaultSourceExpanded = false,
}: {
  plugin: RustPluginSummary;
  defaultSourceExpanded?: boolean;
}) {
  const [sourceExpanded, setSourceExpanded] = useState<boolean>(defaultSourceExpanded);
  const [focusedPermKey, setFocusedPermKey] = useState<string | null>(null);
  const permissions = buildPluginPermissionBadges(plugin.permissions);
  const isWasmSandbox = plugin.executionEngine === "wasm";
  const guardrails = isWasmSandbox ? PLUGIN_WASM_SECURITY_GUARDRAILS : PLUGIN_SECURITY_GUARDRAILS;
  const hasPreview = plugin.sourcePreview !== null && plugin.sourcePreview.length > 0;

  const handleClickPermission = (key: string): void => {
    setFocusedPermKey((prev) => (prev === key ? null : key));
    if (hasPreview) {
      setSourceExpanded(true);
    }
  };

  return (
    <div className="sd-plugin-security-body">
      <CapabilityComparisonColumns
        permissions={permissions}
        guardrails={guardrails}
        isWasmSandbox={isWasmSandbox}
        focusedPermKey={focusedPermKey}
        onClickPermission={handleClickPermission}
      />
      <PluginDeclaredDetails
        readPaths={plugin.permissions.readFilesystemPaths}
        commands={plugin.commands ?? []}
      />
      {hasPreview && plugin.sourcePreview !== null ? (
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
            <HighlightedSourceCode source={plugin.sourcePreview} focusedPermKey={focusedPermKey} />
          ) : null}
        </>
      ) : null}
    </div>
  );
}

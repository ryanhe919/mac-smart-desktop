// 渲染桌面助手对话流中 4 态实时与终态工具执行步骤轨迹胶囊行，支持多步完成项轻量折叠。
import type { AssistantToolCallStatus, AssistantToolName } from "@bridge/types";
import { ImageFileIcon, LockIcon, PaletteIcon, TerminalIcon } from "@design-system/Icons";
import { resolveRustForgeStep, useForgeStopwatch } from "@layout/GhostForgeCard";
import { useState } from "react";
import { isRustPluginForgeTool } from "./assistantTraceModel";
import { ASSISTANT_THREAD_CONSTANTS, ASSISTANT_TOOL_LABELS, RUST_FORGE_STAGES } from "./constants";

/** 单个工具步骤胶囊的统一展示数据结构。 */
export interface AssistantToolChipStep {
  callId: string;
  tool: AssistantToolName;
  status: "running" | AssistantToolCallStatus;
  summary: string;
}

/** 工具步骤胶囊行组件属性契约。 */
export interface AssistantToolChipsProps {
  steps: readonly AssistantToolChipStep[];
  isLive?: boolean;
  reducedMotion?: boolean;
}

/** 根据工具步骤状态渲染对应的圆点或琥珀锁图标指示器。 */
export function ToolStepIndicator({ status }: { status: AssistantToolChipStep["status"] }) {
  if (status === "skipped_locked") {
    return (
      <LockIcon
        locked={true}
        size={ASSISTANT_THREAD_CONSTANTS.TOOL_CHIP_ICON_SIZE_PX}
        className="sd-tool-chip-lock shrink-0"
      />
    );
  }
  return <span className={`sd-tool-chip-dot sd-tool-chip-dot--${status}`} aria-hidden="true" />;
}

/** 为壁纸生成与 Rust 插件编译工具渲染对应线性语义图标，其余工具维持状态圆点视觉。 */
export function ToolStepGlyph({ tool }: { tool: AssistantToolName }) {
  if (tool === ASSISTANT_THREAD_CONSTANTS.WALLPAPER_TOOL_NAME) {
    return (
      <ImageFileIcon
        size={ASSISTANT_THREAD_CONSTANTS.TOOL_CHIP_ICON_SIZE_PX}
        className="shrink-0"
      />
    );
  }
  if (isRustPluginForgeTool(tool)) {
    return (
      <TerminalIcon size={ASSISTANT_THREAD_CONSTANTS.TOOL_CHIP_ICON_SIZE_PX} className="shrink-0" />
    );
  }
  if (tool === ASSISTANT_THREAD_CONSTANTS.STYLE_WIDGET_TOOL_NAME) {
    return (
      <PaletteIcon size={ASSISTANT_THREAD_CONSTANTS.TOOL_CHIP_ICON_SIZE_PX} className="shrink-0" />
    );
  }
  return null;
}

/** 裁剪过长的工具步骤摘要以保持胶囊紧凑不挤占对话气泡宽度。 */
function formatStepSummary(summary: string, toolLabel: string): string | null {
  const trimmed = summary.trim();
  if (trimmed.length === 0 || trimmed === toolLabel) {
    return null;
  }
  const maxLen = ASSISTANT_THREAD_CONSTANTS.TOOL_SUMMARY_MAX_LENGTH;
  return trimmed.length > maxLen ? `${trimmed.slice(0, maxLen)}…` : trimmed;
}

/** 渲染单条带状态点、语义图标与 Rust 锻造五阶段实时秒表的通用工具执行项。 */
export function ToolExecutionStepItem({
  step,
  reducedMotion,
  baseClassName,
  formatSummary,
}: {
  step: AssistantToolChipStep;
  reducedMotion: boolean;
  baseClassName: string;
  formatSummary: (summary: string, label: string) => string | null;
}) {
  const isRustForging = isRustPluginForgeTool(step.tool) && step.status === "running";
  const elapsedLabel = useForgeStopwatch(isRustForging, reducedMotion);
  const label = ASSISTANT_TOOL_LABELS[step.tool];
  const forgeStep = isRustForging ? resolveRustForgeStep(step.summary) : null;
  const forgeMeta = forgeStep !== null ? RUST_FORGE_STAGES[forgeStep - 1] : undefined;
  const detail = isRustForging
    ? `${forgeMeta?.label ?? ASSISTANT_THREAD_CONSTANTS.RUST_FORGE_FALLBACK_STAGE_LABEL}${ASSISTANT_THREAD_CONSTANTS.RUST_FORGE_META_SEPARATOR}${elapsedLabel}`
    : formatSummary(step.summary, label);
  return (
    <li
      data-tool-name={step.tool}
      data-tool-status={step.status}
      title={step.summary}
      className={`${baseClassName} sd-tool-chip--${step.status}`}
    >
      <ToolStepIndicator status={step.status} />
      <ToolStepGlyph tool={step.tool} />
      <span className="sd-tool-chip-label">{label}</span>
      {detail !== null ? (
        <span className="sd-tool-chip-meta sd-mono-tabular sd-truncate">{detail}</span>
      ) : null}
    </li>
  );
}

/** 渲染单条工具执行步骤明细胶囊项，Rust 插件锻造运行中附带 5 阶段名称与实时秒表。 */
function ToolStepChipItem({
  step,
  reducedMotion,
}: {
  step: AssistantToolChipStep;
  reducedMotion: boolean;
}) {
  return (
    <ToolExecutionStepItem
      step={step}
      reducedMotion={reducedMotion}
      baseClassName="sd-tool-chip"
      formatSummary={formatStepSummary}
    />
  );
}

/** 渲染已完成多步工具轨迹的可点击 20px 轻量化折叠切换胶囊。 */
function CompletedStepsSummaryPill({
  completedCount,
  expanded,
  onToggle,
}: {
  completedCount: number;
  expanded: boolean;
  onToggle: () => void;
}) {
  const summaryText = `${ASSISTANT_THREAD_CONSTANTS.TOOL_SUMMARY_PREFIX}${completedCount}${ASSISTANT_THREAD_CONSTANTS.TOOL_SUMMARY_SUFFIX}`;
  const caret = expanded
    ? ASSISTANT_THREAD_CONSTANTS.TOOL_SUMMARY_CARET_EXPANDED
    : ASSISTANT_THREAD_CONSTANTS.TOOL_SUMMARY_CARET_COLLAPSED;

  return (
    <li className="sd-tool-chip-summary-item">
      <button
        type="button"
        aria-expanded={expanded}
        data-tool-summary="completed"
        className="sd-tool-chip sd-tool-chip--completed sd-tool-chip--summary sd-focus-ring"
        onClick={onToggle}
      >
        <span className="sd-tool-chip-check" aria-hidden="true">
          {ASSISTANT_THREAD_CONSTANTS.TOOL_SUMMARY_CHECK_MARK}
        </span>
        <span className="sd-tool-chip-label sd-tabular">{summaryText}</span>
        <span className="sd-tool-chip-caret" aria-hidden="true">
          {caret}
        </span>
      </button>
    </li>
  );
}

/** 渲染零二次模糊的 20px 高工具步骤轨迹胶囊集合，执行中全展开、终态自动收束多项完成步骤并外显警示项。 */
export function AssistantToolChips({
  steps,
  isLive = false,
  reducedMotion = false,
}: AssistantToolChipsProps) {
  const [expanded, setExpanded] = useState<boolean>(false);
  if (steps.length === 0) {
    return null;
  }
  const hasRunning = isLive || steps.some((step) => step.status === "running");
  const completedCount = steps.filter((step) => step.status === "completed").length;
  const collapsible =
    !hasRunning && completedCount >= ASSISTANT_THREAD_CONSTANTS.TOOL_COLLAPSE_MIN_COMPLETED;
  const visibleSteps =
    collapsible && !expanded ? steps.filter((step) => step.status !== "completed") : steps;

  return (
    <ul
      aria-label={ASSISTANT_THREAD_CONSTANTS.LIVE_TOOL_LIST_ARIA_LABEL}
      className="sd-tool-chip-row"
    >
      {collapsible ? (
        <CompletedStepsSummaryPill
          completedCount={completedCount}
          expanded={expanded}
          onToggle={() => setExpanded((prev) => !prev)}
        />
      ) : null}
      {visibleSteps.map((step) => (
        <ToolStepChipItem key={step.callId} step={step} reducedMotion={reducedMotion} />
      ))}
    </ul>
  );
}

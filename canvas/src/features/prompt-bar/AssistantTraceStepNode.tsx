// 渲染对话助手执行轨迹中的单步时间轴节点、流式思考区与含 Rust 锻造秒表的工具明细行。
import { resolveRustForgeStep, useForgeStopwatch } from "@layout/GhostForgeCard";
import type { RefObject, UIEvent } from "react";
import { ToolStepGlyph, ToolStepIndicator } from "./AssistantToolChips";
import {
  type TraceStepModel,
  type TraceToolItem,
  formatStepBadgeNumber,
  formatStepDuration,
  formatTraceToolSummary,
} from "./assistantTraceModel";
import {
  ASSISTANT_THREAD_CONSTANTS,
  ASSISTANT_TOOL_LABELS,
  ASSISTANT_TRACE_CONSTANTS,
  RUST_FORGE_STAGES,
} from "./constants";

/** 单个时间轴步骤节点属性契约。 */
export interface TraceStepNodeProps {
  step: TraceStepModel;
  isActiveStep: boolean;
  showCursor: boolean;
  reducedMotion: boolean;
  thinkingRef: RefObject<HTMLDivElement | null>;
  onThinkingScroll: (event: UIEvent<HTMLDivElement>) => void;
}

/** 渲染单条带语义图标、契约状态属性与 Rust 锻造五阶段实时秒表的工具执行明细行。 */
export function TraceToolRow({
  tool,
  reducedMotion,
}: {
  tool: TraceToolItem;
  reducedMotion: boolean;
}) {
  const isRustForging =
    tool.tool === ASSISTANT_THREAD_CONSTANTS.RUST_PLUGIN_TOOL_NAME && tool.status === "running";
  const elapsedLabel = useForgeStopwatch(isRustForging, reducedMotion);
  const label = ASSISTANT_TOOL_LABELS[tool.tool];
  const forgeStep = isRustForging ? resolveRustForgeStep(tool.summary) : null;
  const forgeMeta = forgeStep !== null ? RUST_FORGE_STAGES[forgeStep - 1] : undefined;
  const detail = isRustForging
    ? `${forgeMeta?.label ?? ASSISTANT_THREAD_CONSTANTS.RUST_FORGE_FALLBACK_STAGE_LABEL}${ASSISTANT_THREAD_CONSTANTS.RUST_FORGE_META_SEPARATOR}${elapsedLabel}`
    : formatTraceToolSummary(tool.summary, label);
  return (
    <li
      data-tool-name={tool.tool}
      data-tool-status={tool.status}
      title={tool.summary}
      className={`sd-trace-tool sd-tool-chip--${tool.status}`}
    >
      <ToolStepIndicator status={tool.status} />
      <ToolStepGlyph tool={tool.tool} />
      <span className="sd-tool-chip-label">{label}</span>
      {detail !== null ? (
        <span className="sd-tool-chip-meta sd-mono-tabular sd-truncate">{detail}</span>
      ) : null}
    </li>
  );
}

/** 渲染单个步骤的步号徽标、标题、状态指示器与等宽耗时顶栏。 */
function TraceStepHeader({ step }: { step: TraceStepModel }) {
  const badgeClass =
    step.status === "running"
      ? "sd-trace-step-badge sd-trace-step-badge--running"
      : "sd-trace-step-badge";
  return (
    <>
      <span className={badgeClass}>{formatStepBadgeNumber(step.displayOrder)}</span>
      <div className="sd-trace-step-header">
        <span className="sd-trace-step-title sd-truncate" title={step.title}>
          {step.title}
        </span>
        <span className="sd-trace-step-meta">
          <ToolStepIndicator status={step.status} />
          {step.durationMs !== null ? (
            <span className="sd-trace-step-duration sd-mono-tabular">
              {formatStepDuration(step.durationMs)}
            </span>
          ) : null}
        </span>
      </div>
    </>
  );
}

/** 渲染单个步骤的可滚动流式思考内衬块与受控闪烁光标。 */
function TraceStepThinking({
  thinking,
  isActiveStep,
  showCursor,
  thinkingRef,
  onThinkingScroll,
}: {
  thinking: string;
  isActiveStep: boolean;
  showCursor: boolean;
  thinkingRef: RefObject<HTMLDivElement | null>;
  onThinkingScroll: (event: UIEvent<HTMLDivElement>) => void;
}) {
  if (thinking.length === 0) {
    return null;
  }
  return (
    <div
      ref={isActiveStep ? thinkingRef : undefined}
      onScroll={isActiveStep ? onThinkingScroll : undefined}
      className="sd-trace-thinking sd-widget-scroll"
    >
      <span>{thinking}</span>
      {showCursor ? <span className="sd-trace-cursor" aria-hidden="true" /> : null}
    </div>
  );
}

/** 渲染时间轴单个步骤节点、步号徽标、流式思考区、工具明细行与二级子步骤日志。 */
export function TraceStepNode(props: TraceStepNodeProps) {
  const { step, isActiveStep, showCursor, reducedMotion, thinkingRef, onThinkingScroll } = props;
  return (
    <div data-step-index={step.stepIndex} data-step-status={step.status} className="sd-trace-step">
      <TraceStepHeader step={step} />
      <TraceStepThinking
        thinking={step.thinking}
        isActiveStep={isActiveStep}
        showCursor={showCursor}
        thinkingRef={thinkingRef}
        onThinkingScroll={onThinkingScroll}
      />
      {step.toolCalls.length > 0 ? (
        <ul aria-label={ASSISTANT_TRACE_CONSTANTS.TOOL_LIST_ARIA_LABEL} className="sd-trace-tools">
          {step.toolCalls.map((tool) => (
            <TraceToolRow key={tool.callId} tool={tool} reducedMotion={reducedMotion} />
          ))}
        </ul>
      ) : null}
      {step.logs.length > 0 ? (
        <ul aria-label={ASSISTANT_TRACE_CONSTANTS.LOG_LIST_ARIA_LABEL} className="sd-trace-logs">
          {step.logs.map((entry, idx) => (
            <li key={`${step.stepIndex}-log-${idx}`} className="sd-trace-log">
              {entry}
            </li>
          ))}
        </ul>
      ) : null}
    </div>
  );
}

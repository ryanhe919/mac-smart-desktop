// 将实时与持久化对话助手步骤数据规整为时间轴展示模型并计算摘要与耗时格式化文本。
import type {
  AssistantExecutionStep,
  AssistantToolCallStatus,
  AssistantToolName,
} from "@bridge/types";
import type { AssistantLiveExecutionStep } from "@store/assistantState";
import { ASSISTANT_THREAD_CONSTANTS, ASSISTANT_TRACE_CONSTANTS } from "./constants";

/** 轨迹视图内部统一消费的单条工具执行明细模型。 */
export interface TraceToolItem {
  callId: string;
  tool: AssistantToolName;
  status: "running" | AssistantToolCallStatus;
  summary: string;
}

/** 轨迹视图内部统一消费的单步时间轴节点模型。 */
export interface TraceStepModel {
  stepIndex: number;
  displayOrder: number;
  title: string;
  thinking: string;
  status: "running" | AssistantToolCallStatus;
  durationMs: number | null;
  toolCalls: readonly TraceToolItem[];
  logs: readonly string[];
}

/** 持久化轨迹汇总后的步数、操作数、总耗时与警示明细结构。 */
export interface SettledTraceSummary {
  stepCount: number;
  toolCount: number;
  totalDurationMs: number;
  alertTone: "failed" | "warning" | "normal";
  alertTools: TraceToolItem[];
}

/** 判断指定桌面助手工具是否属于触发 Rust 插件锻造流水线的创建或增量重编工具。 */
export function isRustPluginForgeTool(tool: AssistantToolName): boolean {
  return (
    tool === ASSISTANT_THREAD_CONSTANTS.RUST_PLUGIN_TOOL_NAME ||
    tool === ASSISTANT_THREAD_CONSTANTS.RUST_PLUGIN_EDIT_TOOL_NAME
  );
}

/** 将步骤序号零填充为固定两位数字字符串（如 01、02）。 */
export function formatStepBadgeNumber(order: number): string {
  return String(order).padStart(
    ASSISTANT_TRACE_CONSTANTS.STEP_BADGE_PAD_LENGTH,
    ASSISTANT_TRACE_CONSTANTS.STEP_BADGE_PAD_CHAR,
  );
}

/** 将步骤毫秒耗时格式化为等宽毫秒或保留一位小数的秒级字符串。 */
export function formatStepDuration(durationMs: number): string {
  if (durationMs < ASSISTANT_TRACE_CONSTANTS.DURATION_SECOND_THRESHOLD_MS) {
    return `${durationMs}${ASSISTANT_TRACE_CONSTANTS.DURATION_MS_UNIT}`;
  }
  const seconds = durationMs / ASSISTANT_TRACE_CONSTANTS.DURATION_SECOND_THRESHOLD_MS;
  return `${seconds.toFixed(ASSISTANT_TRACE_CONSTANTS.DURATION_DECIMAL_PLACES)}${ASSISTANT_TRACE_CONSTANTS.DURATION_SECONDS_UNIT}`;
}

/** 裁剪过长的工具执行摘要文本以保持时间轴工具行单行紧凑。 */
export function formatTraceToolSummary(summary: string, label: string): string | null {
  const trimmed = summary.trim();
  if (trimmed.length === 0 || trimmed === label) {
    return null;
  }
  const limit = ASSISTANT_TRACE_CONSTANTS.TOOL_SUMMARY_MAX_LENGTH;
  return trimmed.length > limit ? `${trimmed.slice(0, limit)}…` : trimmed;
}

/** 将运行期实时步骤数组规整为时间轴渲染模型列表。 */
export function normalizeLiveTraceSteps(
  liveSteps: readonly AssistantLiveExecutionStep[],
  liveThinkingMessage: string | null | undefined,
): TraceStepModel[] {
  return liveSteps.map((step, index) => {
    const order = index + 1;
    const fallbackTitle =
      liveThinkingMessage !== undefined && liveThinkingMessage !== null
        ? liveThinkingMessage
        : `${ASSISTANT_TRACE_CONSTANTS.STEP_DEFAULT_TITLE_PREFIX}${order}${ASSISTANT_TRACE_CONSTANTS.STEP_DEFAULT_TITLE_SUFFIX}`;
    return {
      stepIndex: step.stepIndex,
      displayOrder: order,
      title: step.title.length > 0 ? step.title : fallbackTitle,
      thinking: step.thinking,
      status: step.status,
      durationMs: null,
      toolCalls: step.toolCalls,
      logs: step.logs,
    };
  });
}

/** 将持久化步骤数组规整为时间轴渲染模型列表。 */
export function normalizeSettledTraceSteps(
  steps: readonly AssistantExecutionStep[],
): TraceStepModel[] {
  return steps.map((step, index) => {
    const order = index + 1;
    const fallbackTitle = `${ASSISTANT_TRACE_CONSTANTS.STEP_DEFAULT_TITLE_PREFIX}${order}${ASSISTANT_TRACE_CONSTANTS.STEP_DEFAULT_TITLE_SUFFIX}`;
    return {
      stepIndex: step.stepIndex,
      displayOrder: order,
      title: step.title !== undefined && step.title.length > 0 ? step.title : fallbackTitle,
      thinking: step.thinking ?? "",
      status: step.status,
      durationMs: step.durationMs ?? null,
      toolCalls: step.toolCalls,
      logs: step.logs ?? [],
    };
  });
}

/** 汇总持久化轨迹的步骤数、工具操作数、总耗时与最高警示级别。 */
export function summarizeTraceSteps(steps: readonly TraceStepModel[]): SettledTraceSummary {
  let toolCount = 0;
  let totalDurationMs = 0;
  let hasFailed = false;
  let hasWarning = false;
  const alertTools: TraceToolItem[] = [];
  for (const step of steps) {
    toolCount += step.toolCalls.length;
    totalDurationMs += step.durationMs ?? 0;
    hasFailed = hasFailed || step.status === "failed";
    hasWarning = hasWarning || step.status === "skipped_locked";
    for (const tool of step.toolCalls) {
      if (tool.status === "failed") {
        hasFailed = true;
        alertTools.push(tool);
      } else if (tool.status === "skipped_locked") {
        hasWarning = true;
        alertTools.push(tool);
      }
    }
  }
  const alertTone = hasFailed ? "failed" : hasWarning ? "warning" : "normal";
  return { stepCount: steps.length, toolCount, totalDurationMs, alertTone, alertTools };
}

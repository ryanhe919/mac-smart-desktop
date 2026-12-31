// 定义桌面对话助手线程展示模型并提供实时进度合并、涉锁确认与撤销状态纯函数。
import {
  type AssistantExecutionStep,
  type AssistantLockedConfirmation,
  type AssistantProgressPayload,
  type AssistantSendMessageParams,
  type AssistantSendMessageResult,
  type AssistantSuggestedAction,
  type AssistantToolCallStatus,
  type AssistantToolCallSummary,
  type AssistantToolName,
  BRIDGE_CONSTANTS,
  type TimestampMs,
} from "@bridge/index";

/** 对话流中单条工具步骤胶囊的实时或终态展示模型。 */
export interface AssistantLiveToolStep {
  callId: string;
  tool: AssistantToolName;
  status: "running" | AssistantToolCallStatus;
  summary: string;
  affectedWidgetIds: string[];
}

/** 对话流中单步实时流式思考过程与工具执行轨迹的运行期汇聚模型。 */
export interface AssistantLiveExecutionStep {
  stepIndex: number;
  title: string;
  thinking: string;
  status: "running" | AssistantToolCallStatus;
  toolCalls: AssistantLiveToolStep[];
  logs: string[];
}

/** 涉锁组件二次确认卡的当前交互解决状态。 */
export type LockedConfirmationResolution = "pending" | "confirmed" | "kept_locked";

/** 对话线程中单条用户或助手消息的界面模型。 */
export interface AssistantThreadMessage {
  id: string;
  role: "user" | "assistant";
  content: string;
  ts: TimestampMs;
  turnId?: string;
  toolCalls?: AssistantToolCallSummary[];
  steps?: readonly AssistantExecutionStep[];
  visualScore?: number | null;
  canUndo?: boolean;
  isUndone?: boolean;
  pendingConfirmation?: AssistantLockedConfirmation | null;
  confirmationResolution?: LockedConfirmationResolution;
  suggestions?: readonly AssistantSuggestedAction[];
}

/** 发送一轮桌面对话助手消息时的可选聚焦与确认参数。 */
export interface SendAssistantMessageOptions {
  focusedWidgetId?: string;
  confirmLockedIds?: string[];
}

/** 将工具进度事件阶段映射为对应的工具步骤展示状态。 */
function resolveToolStatusFromPhase(
  phase: AssistantProgressPayload["phase"],
): AssistantLiveToolStep["status"] | undefined {
  switch (phase) {
    case "tool_running":
      return "running";
    case "tool_done":
      return "completed";
    case "tool_skipped":
      return "skipped_locked";
    case "tool_error":
      return "failed";
    default:
      return undefined;
  }
}

/** 将单条实时工具进度事件合并进当前运行中步骤列表。 */
export function mergeLiveToolStep(
  prev: readonly AssistantLiveToolStep[],
  payload: AssistantProgressPayload,
): AssistantLiveToolStep[] {
  if (payload.tool === null) {
    return [...prev];
  }
  const nextStatus = resolveToolStatusFromPhase(payload.phase);
  if (nextStatus === undefined) {
    return [...prev];
  }
  const callId = payload.callId ?? `${payload.tool}-${payload.stepIndex}`;
  const index = prev.findIndex((item) => item.callId === callId);
  const nextStep: AssistantLiveToolStep = {
    callId,
    tool: payload.tool,
    status: nextStatus,
    summary: payload.message,
    affectedWidgetIds: [],
  };
  if (index === -1) {
    return [...prev, nextStep];
  }
  return prev.map((item, idx) => (idx === index ? nextStep : item));
}

/** 去重并受协议上限约束地向单步子日志数组追加一条进度文本。 */
function appendUniqueStepLog(logs: readonly string[], entry: string): string[] {
  const trimmed = entry.trim();
  if (
    trimmed.length === 0 ||
    logs.includes(trimmed) ||
    logs.length >= BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_LOGS
  ) {
    return [...logs];
  }
  return [...logs, trimmed];
}

/** 按上限截断并增量拼接单步思考文本。 */
function appendThinkingText(current: string, delta: string | undefined): string {
  if (delta === undefined || delta.length === 0) {
    return current;
  }
  const combined = `${current}${delta}`;
  return combined.length <= BRIDGE_CONSTANTS.MAX_ASSISTANT_THINKING_LENGTH
    ? combined
    : combined.slice(0, BRIDGE_CONSTANTS.MAX_ASSISTANT_THINKING_LENGTH);
}

/** 依据单步下全部工具调用状态推导该步在收敛时的聚合终态。 */
function settleStepStatusFromTools(
  toolCalls: readonly AssistantLiveToolStep[],
): AssistantToolCallStatus {
  if (toolCalls.some((item) => item.status === "failed")) {
    return "failed";
  }
  if (toolCalls.some((item) => item.status === "skipped_locked")) {
    return "skipped_locked";
  }
  return "completed";
}

/** 在收到终态或更大步号事件前自动收敛更早仍处于运行中的步骤状态。 */
function settleEarlierRunningSteps(
  prev: readonly AssistantLiveExecutionStep[],
  incomingStepIndex: number,
): AssistantLiveExecutionStep[] {
  return prev.map((step) => {
    if (step.stepIndex < incomingStepIndex && step.status === "running") {
      return { ...step, status: settleStepStatusFromTools(step.toolCalls) };
    }
    return step;
  });
}

/** 将 thinking 或 thinking_delta 事件合并至指定运行期步骤记录。 */
function applyThinkingPhase(
  step: AssistantLiveExecutionStep,
  payload: AssistantProgressPayload,
  isNew: boolean,
): AssistantLiveExecutionStep {
  if (payload.phase === "thinking_delta") {
    return {
      ...step,
      title: step.title.length > 0 ? step.title : payload.message,
      thinking: appendThinkingText(step.thinking, payload.thinking),
      status: "running",
    };
  }
  const nextThinking =
    payload.thinking === undefined || payload.thinking.length === 0
      ? step.thinking
      : step.thinking.length === 0
        ? payload.thinking.slice(0, BRIDGE_CONSTANTS.MAX_ASSISTANT_THINKING_LENGTH)
        : appendThinkingText(step.thinking, `\n${payload.thinking}`);
  const nextLogs =
    !isNew && step.toolCalls.length > 0 && payload.message !== step.title
      ? appendUniqueStepLog(step.logs, payload.message)
      : [...step.logs];
  return {
    ...step,
    title: payload.message,
    thinking: nextThinking,
    status: "running",
    logs: nextLogs,
  };
}

/** 将 tool_* 进度事件合并至指定运行期步骤的工具列表、子步骤日志与步骤状态。 */
function applyToolPhase(
  step: AssistantLiveExecutionStep,
  payload: AssistantProgressPayload,
  hasLaterStep: boolean,
): AssistantLiveExecutionStep {
  const nextToolStatus = resolveToolStatusFromPhase(payload.phase);
  if (payload.tool === null || nextToolStatus === undefined) {
    return step;
  }
  const callId = payload.callId ?? `${payload.tool}-${payload.stepIndex}`;
  const existing = step.toolCalls.find((item) => item.callId === callId);
  const nextLogs =
    payload.phase === "tool_running" &&
    existing !== undefined &&
    existing.summary !== payload.message
      ? appendUniqueStepLog(step.logs, payload.message)
      : [...step.logs];
  const nextToolCalls = mergeLiveToolStep(step.toolCalls, payload);
  let nextStepStatus: AssistantLiveExecutionStep["status"] = "running";
  if (payload.phase !== "tool_running") {
    if (nextToolCalls.some((item) => item.status === "failed")) {
      nextStepStatus = "failed";
    } else if (nextToolCalls.some((item) => item.status === "skipped_locked")) {
      nextStepStatus = "skipped_locked";
    } else if (hasLaterStep && !nextToolCalls.some((item) => item.status === "running")) {
      nextStepStatus = "completed";
    }
  }
  return {
    ...step,
    title: step.title.length > 0 ? step.title : payload.message,
    status: nextStepStatus,
    toolCalls: nextToolCalls,
    logs: nextLogs,
  };
}

/** 将单条 assistant.progress 实时事件按步骤索引汇聚至运行期执行轨迹列表。 */
export function mergeLiveExecutionStep(
  prev: readonly AssistantLiveExecutionStep[],
  payload: AssistantProgressPayload,
): AssistantLiveExecutionStep[] {
  if (payload.phase === "ready") {
    return prev.map((step) =>
      step.status === "running"
        ? { ...step, status: settleStepStatusFromTools(step.toolCalls) }
        : step,
    );
  }
  if (payload.phase === "error") {
    const lastRunningIdx = prev.reduce(
      (acc, step, idx) => (step.status === "running" ? idx : acc),
      -1,
    );
    return prev.map((step, idx) => {
      if (step.status !== "running") {
        return step;
      }
      return {
        ...step,
        status: idx === lastRunningIdx ? "failed" : settleStepStatusFromTools(step.toolCalls),
      };
    });
  }
  const settled = settleEarlierRunningSteps(prev, payload.stepIndex);
  const existingIndex = settled.findIndex((item) => item.stepIndex === payload.stepIndex);
  const existingStep = existingIndex === -1 ? undefined : settled[existingIndex];
  const baseStep: AssistantLiveExecutionStep = existingStep ?? {
    stepIndex: payload.stepIndex,
    title: payload.message,
    thinking: "",
    status: "running",
    toolCalls: [],
    logs: [],
  };
  const hasLaterStep = settled.some((item) => item.stepIndex > payload.stepIndex);
  const updated =
    payload.phase === "thinking" || payload.phase === "thinking_delta"
      ? applyThinkingPhase(baseStep, payload, existingStep === undefined)
      : applyToolPhase(baseStep, payload, hasLaterStep);
  const nextList =
    existingIndex === -1
      ? [...settled, updated]
      : settled.map((item, idx) => (idx === existingIndex ? updated : item));
  return nextList.sort((a, b) => a.stepIndex - b.stepIndex);
}

/** 根据新一轮回复与已处理组件集合同步更新历史待确认卡的已确认状态。 */
export function applyResolvedConfirmations(
  prev: readonly AssistantThreadMessage[],
  result: AssistantSendMessageResult,
  confirmedIds?: readonly string[],
): AssistantThreadMessage[] {
  const affectedSet = new Set<string>(confirmedIds ?? []);
  for (const call of result.toolCalls) {
    if (call.status === "completed") {
      for (const id of call.affectedWidgetIds) {
        affectedSet.add(id);
      }
    }
  }
  if (affectedSet.size === 0) {
    return [...prev];
  }
  return prev.map((msg) => {
    if (msg.confirmationResolution !== "pending" || !msg.pendingConfirmation) {
      return msg;
    }
    const matched = msg.pendingConfirmation.widgetIds.some((id) => affectedSet.has(id));
    return matched ? { ...msg, confirmationResolution: "confirmed" } : msg;
  });
}

/** 根据撤销结果将对应轮次及后续轮次标记为已撤销并按需收敛更早按钮状态。 */
export function applyUndoToMessages(
  prev: readonly AssistantThreadMessage[],
  undoneTurnId: string,
  hasMoreUndo: boolean,
): AssistantThreadMessage[] {
  const targetIdx = prev.findIndex((msg) => msg.turnId === undoneTurnId);
  return prev.map((msg, idx) => {
    if (targetIdx !== -1 && idx >= targetIdx && msg.canUndo) {
      return { ...msg, isUndone: true };
    }
    if (!hasMoreUndo && msg.canUndo && !msg.isUndone) {
      return { ...msg, canUndo: false };
    }
    return msg;
  });
}

/** 构造严格符合 exactOptionalPropertyTypes 的发送消息 RPC 参数对象。 */
export function buildSendParams(
  sessionId: string,
  message: string,
  options?: SendAssistantMessageOptions,
): AssistantSendMessageParams {
  const params: AssistantSendMessageParams = { sessionId, message };
  if (options?.focusedWidgetId !== undefined && options.focusedWidgetId.length > 0) {
    params.focusedWidgetId = options.focusedWidgetId;
  }
  if (options?.confirmLockedIds !== undefined && options.confirmLockedIds.length > 0) {
    params.confirmLockedIds = [...options.confirmLockedIds];
  }
  return params;
}

/** 将服务端回复结果转换为线程展示用的助手气泡对象。 */
export function createAssistantMessageFromResult(
  id: string,
  result: AssistantSendMessageResult,
): AssistantThreadMessage {
  const message: AssistantThreadMessage = {
    id,
    role: "assistant",
    content: result.reply,
    ts: Date.now(),
    turnId: result.turnId,
    toolCalls: result.toolCalls,
    visualScore: result.visualScore,
    canUndo: result.canUndo,
    isUndone: false,
    pendingConfirmation: result.pendingConfirmation,
  };
  if (result.pendingConfirmation !== null) {
    message.confirmationResolution = "pending";
  }
  if (result.suggestions !== undefined && result.suggestions.length > 0) {
    message.suggestions = result.suggestions.slice(0, BRIDGE_CONSTANTS.MAX_ASSISTANT_SUGGESTIONS);
  }
  if (result.steps !== undefined && result.steps.length > 0) {
    message.steps = result.steps;
  }
  return message;
}

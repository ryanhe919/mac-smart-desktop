// 定义桌面对话助手线程展示模型并提供实时进度合并、涉锁确认与撤销状态纯函数。
import {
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

/** 将单条实时工具进度事件合并进当前运行中步骤列表。 */
export function mergeLiveToolStep(
  prev: readonly AssistantLiveToolStep[],
  payload: AssistantProgressPayload,
): AssistantLiveToolStep[] {
  if (payload.tool === null) {
    return [...prev];
  }
  const statusMap: Partial<
    Record<AssistantProgressPayload["phase"], AssistantLiveToolStep["status"]>
  > = {
    tool_running: "running",
    tool_done: "completed",
    tool_skipped: "skipped_locked",
    tool_error: "failed",
  };
  const nextStatus = statusMap[payload.phase];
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
  return message;
}

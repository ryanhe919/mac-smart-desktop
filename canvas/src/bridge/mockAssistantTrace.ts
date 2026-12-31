// 为 Mock 对话助手模拟实时流式思考增量、工具子步骤进度日志并组装持久化执行轨迹。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_EVENT_TOPICS,
  MOCK_ASSISTANT_MESSAGES,
  MOCK_ASSISTANT_TRACE_CONSTANTS,
  MOCK_TOOL_SUBSTEP_LOGS,
} from "./constants";
import type { MockAssistantTurnContext, PendingLockedRecord } from "./mockAssistantHandlers";
import type {
  AssistantExecutionStep,
  AssistantProgressPayload,
  AssistantProgressPhase,
  AssistantToolCallStatus,
  AssistantToolCallSummary,
  AssistantToolName,
  BridgeEventMap,
  BridgeEventTopic,
  StateSnapshot,
} from "./types";

/** 单轮 Mock 助手思考流与步骤轨迹追踪器内部可变步骤记录。 */
interface MutableTraceStep {
  stepIndex: number;
  title: string;
  thinking: string;
  status: AssistantToolCallStatus;
  durationMs: number;
  toolCalls: AssistantToolCallSummary[];
  logs: string[];
}

/** 向 Mock 助手事件流发射单条进度事件的回调函数签名。 */
export type TraceProgressEmitter = (
  phase: AssistantProgressPhase,
  stepIndex: number,
  tool: AssistantToolName | null,
  callId: string | null,
  message: string,
  thinking?: string,
) => void;

/** 单轮 Mock 助手实时思考增量与持久化轨迹追踪器句柄。 */
export interface MockTurnTraceTracker {
  emitInitialThinking(userMessage: string, activeWidgetCount: number): void;
  recordToolStart(
    stepIndex: number,
    callId: string,
    tool: AssistantToolName,
    runningMessage: string,
  ): void;
  recordToolFinish(stepIndex: number, summary: AssistantToolCallSummary): void;
  buildSteps(): AssistantExecutionStep[];
}

/** 按工具计算复杂度推导确定性的模拟单步耗时毫秒数。 */
function resolveMockToolDurationMs(tool: AssistantToolName): number {
  const hasSubsteps = MOCK_TOOL_SUBSTEP_LOGS[tool] !== undefined;
  return hasSubsteps
    ? MOCK_ASSISTANT_TRACE_CONSTANTS.HEAVY_TOOL_STEP_DURATION_MS
    : MOCK_ASSISTANT_TRACE_CONSTANTS.DEFAULT_TOOL_STEP_DURATION_MS;
}

/** 合并同一步骤内多个工具调用的聚合终态（失败优先于涉锁跳过）。 */
function mergeStepStatus(
  current: AssistantToolCallStatus,
  incoming: AssistantToolCallStatus,
): AssistantToolCallStatus {
  if (current === "failed" || incoming === "failed") {
    return "failed";
  }
  if (current === "skipped_locked" || incoming === "skipped_locked") {
    return "skipped_locked";
  }
  return "completed";
}

/** 裁剪文本至协议允许的最大字符长度上限。 */
function clampText(text: string, maxLength: number): string {
  return text.length <= maxLength ? text : text.slice(0, maxLength);
}

/** 将内部可变步骤记录转换为严格满足协议边界约束的持久化轨迹对象。 */
function toExecutionStep(record: MutableTraceStep): AssistantExecutionStep {
  const step: AssistantExecutionStep = {
    stepIndex: Math.min(record.stepIndex, BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_INDEX),
    status: record.status,
    durationMs: Math.min(record.durationMs, BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_DURATION_MS),
    toolCalls: record.toolCalls,
  };
  const title = clampText(record.title.trim(), BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH);
  if (title.length > 0) {
    step.title = title;
  }
  const thinking = clampText(
    record.thinking.trim(),
    BRIDGE_CONSTANTS.MAX_ASSISTANT_THINKING_LENGTH,
  );
  if (thinking.length > 0) {
    step.thinking = thinking;
  }
  if (record.logs.length > 0) {
    step.logs = record.logs
      .slice(0, BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_LOGS)
      .map((line) => clampText(line, BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH));
  }
  return step;
}

/** 获取或创建指定步骤索引对应的可变轨迹记录。 */
function ensureStepRecord(
  stepsByIndex: Map<number, MutableTraceStep>,
  stepIndex: number,
  title: string,
  durationMs: number,
): MutableTraceStep {
  const existing = stepsByIndex.get(stepIndex);
  if (existing !== undefined) {
    return existing;
  }
  const created: MutableTraceStep = {
    stepIndex,
    title,
    thinking: "",
    status: "completed",
    durationMs,
    toolCalls: [],
    logs: [],
  };
  stepsByIndex.set(stepIndex, created);
  return created;
}

/** 发射单轮初始思考增量事件并初始化步骤 0 的思考记录。 */
function emitMockInitialThinking(
  stepsByIndex: Map<number, MutableTraceStep>,
  emit: TraceProgressEmitter,
  userMessage: string,
  activeWidgetCount: number,
): void {
  const excerpt = userMessage.slice(0, MOCK_ASSISTANT_TRACE_CONSTANTS.THINKING_MESSAGE_EXCERPT_LEN);
  const firstChunk =
    `${MOCK_ASSISTANT_TRACE_CONSTANTS.THINKING_DELTA_PREFIX}${activeWidgetCount}` +
    `${MOCK_ASSISTANT_TRACE_CONSTANTS.THINKING_DELTA_MID}${excerpt}` +
    `${MOCK_ASSISTANT_TRACE_CONSTANTS.THINKING_DELTA_SUFFIX}`;
  const secondChunk = MOCK_ASSISTANT_TRACE_CONSTANTS.THINKING_DELTA_PLAN_CHUNK;
  const step = ensureStepRecord(
    stepsByIndex,
    0,
    MOCK_ASSISTANT_TRACE_CONSTANTS.PLANNING_STEP_TITLE,
    MOCK_ASSISTANT_TRACE_CONSTANTS.DEFAULT_PLANNING_DURATION_MS,
  );
  step.thinking = `${firstChunk}${secondChunk}`;
  emit("thinking", 0, null, null, MOCK_ASSISTANT_MESSAGES.THINKING);
  emit("thinking_delta", 0, null, null, MOCK_ASSISTANT_MESSAGES.THINKING, firstChunk);
  emit("thinking_delta", 0, null, null, MOCK_ASSISTANT_MESSAGES.THINKING, secondChunk);
}

/** 记录单步工具开始执行并模拟推送思考文本与长耗时子步骤进度日志。 */
function recordMockToolStart(
  stepsByIndex: Map<number, MutableTraceStep>,
  emit: TraceProgressEmitter,
  stepIndex: number,
  callId: string,
  tool: AssistantToolName,
  runningMessage: string,
): void {
  const thought =
    `${MOCK_ASSISTANT_TRACE_CONSTANTS.STEP_TOOL_THINKING_PREFIX}${runningMessage}` +
    `${MOCK_ASSISTANT_TRACE_CONSTANTS.STEP_TOOL_THINKING_SUFFIX}`;
  const step = ensureStepRecord(
    stepsByIndex,
    stepIndex,
    runningMessage,
    resolveMockToolDurationMs(tool),
  );
  step.thinking = step.thinking.length > 0 ? `${step.thinking}\n${thought}` : thought;
  emit("thinking_delta", stepIndex, null, null, runningMessage, thought);
  emit("tool_running", stepIndex, tool, callId, runningMessage);
  const substeps = MOCK_TOOL_SUBSTEP_LOGS[tool] ?? [];
  for (const substep of substeps) {
    if (
      substep !== runningMessage &&
      !step.logs.includes(substep) &&
      step.logs.length < BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_LOGS
    ) {
      step.logs.push(substep);
    }
    emit("tool_running", stepIndex, tool, callId, substep);
  }
}

/** 将工具终态摘要合入对应步骤并更新该步聚合终态。 */
function recordMockToolFinish(
  stepsByIndex: Map<number, MutableTraceStep>,
  stepIndex: number,
  summary: AssistantToolCallSummary,
): void {
  const step = ensureStepRecord(
    stepsByIndex,
    stepIndex,
    summary.summary,
    resolveMockToolDurationMs(summary.tool),
  );
  step.toolCalls.push(summary);
  step.status = mergeStepStatus(step.status, summary.status);
}

/** 按步号排序并转换出满足协议边界的持久化执行轨迹数组。 */
function buildMockTraceSteps(
  stepsByIndex: Map<number, MutableTraceStep>,
): AssistantExecutionStep[] {
  const sorted = [...stepsByIndex.values()].sort((a, b) => a.stepIndex - b.stepIndex);
  return sorted.slice(0, BRIDGE_CONSTANTS.MAX_ASSISTANT_STEPS).map(toExecutionStep);
}

/** 创建单轮 Mock 对话助手的思考流发射与步骤轨迹汇聚追踪器。 */
export function createMockTurnTraceTracker(emit: TraceProgressEmitter): MockTurnTraceTracker {
  const stepsByIndex = new Map<number, MutableTraceStep>();
  return {
    emitInitialThinking: (userMessage, activeWidgetCount) =>
      emitMockInitialThinking(stepsByIndex, emit, userMessage, activeWidgetCount),
    recordToolStart: (stepIndex, callId, tool, runningMessage) =>
      recordMockToolStart(stepsByIndex, emit, stepIndex, callId, tool, runningMessage),
    recordToolFinish: (stepIndex, summary) =>
      recordMockToolFinish(stepsByIndex, stepIndex, summary),
    buildSteps: () => buildMockTraceSteps(stepsByIndex),
  };
}

/** 将工具终态映射为对应的 assistant.progress 阶段枚举。 */
function mapToolStatusToPhase(status: AssistantToolCallStatus): AssistantProgressPhase {
  switch (status) {
    case "completed":
      return "tool_done";
    case "skipped_locked":
      return "tool_skipped";
    case "failed":
      return "tool_error";
  }
}

/** 构建满足契约长度上限并支持可选思考增量文本的助手进度事件载荷。 */
function buildProgressPayload(
  sessionId: string,
  turnId: string,
  phase: AssistantProgressPhase,
  stepIndex: number,
  tool: AssistantProgressPayload["tool"],
  callId: string | null,
  message: string,
  thinking?: string,
): AssistantProgressPayload {
  const payload: AssistantProgressPayload = {
    sessionId,
    turnId,
    phase,
    stepIndex: Math.min(stepIndex, BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_INDEX),
    tool,
    callId,
    message: message.slice(0, BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH),
    errorCode: null,
  };
  if (thinking !== undefined && thinking.length > 0) {
    payload.thinking = thinking.slice(0, BRIDGE_CONSTANTS.MAX_ASSISTANT_THINKING_LENGTH);
  }
  return payload;
}

/** 创建单轮 Mock 助手上下文所需的会话与事件回调参数集合。 */
export interface MockTurnContextOptions {
  snapshot: StateSnapshot;
  sessionId: string;
  turnId: string;
  turnSeq: number;
  emit: <T extends BridgeEventTopic>(topic: T, payload: BridgeEventMap[T]) => void;
  nextWidgetSeq: () => number;
  toolCalls: AssistantToolCallSummary[];
  onSaveCheckpoint: () => void;
  onSetPendingConfirmation: (record: PendingLockedRecord | null) => void;
}

/** 构造按会话与轮次绑定后的助手进度事件发射回调。 */
function createTraceProgressEmitter(options: MockTurnContextOptions): TraceProgressEmitter {
  return (phase, targetStep, tool, callId, message, thinking) => {
    options.emit(
      BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
      buildProgressPayload(
        options.sessionId,
        options.turnId,
        phase,
        targetStep,
        tool,
        callId,
        message,
        thinking,
      ),
    );
  };
}

/** 构造保证每轮最多触发一次检查点落盘的幂等保存回调。 */
function createOnceCheckpointSaver(onSaveCheckpoint: () => void): () => void {
  let saved = false;
  return () => {
    if (saved) {
      return;
    }
    saved = true;
    onSaveCheckpoint();
  };
}

/** 为单轮 Mock 助手调用构建事件发射、思考轨迹追踪与单次检查点保存上下文。 */
export function createMockTurnExecutionContext(options: MockTurnContextOptions): {
  ctx: MockAssistantTurnContext;
  trace: MockTurnTraceTracker;
} {
  let stepIndex = 0;
  let callSeq = 0;
  const emitAtStep = createTraceProgressEmitter(options);
  const trace = createMockTurnTraceTracker(emitAtStep);
  const ctx: MockAssistantTurnContext = {
    snapshot: options.snapshot,
    now: Date.now(),
    nextWidgetSeq: options.nextWidgetSeq,
    saveCheckpoint: createOnceCheckpointSaver(options.onSaveCheckpoint),
    pushTheme: () => options.emit(BRIDGE_EVENT_TOPICS.THEME_UPDATED, options.snapshot.theme),
    pushSnapshot: () => options.emit(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, options.snapshot),
    beginTool: (tool, runningMessage) => {
      stepIndex += 1;
      callSeq += 1;
      const callId = `${BRIDGE_CONSTANTS.MOCK_ASSISTANT_CALL_ID_PREFIX}${options.turnSeq}-${callSeq}`;
      trace.recordToolStart(stepIndex, callId, tool, runningMessage);
      return callId;
    },
    finishTool: (callId, tool, status, summary, affectedWidgetIds) => {
      const record: AssistantToolCallSummary = {
        callId,
        tool,
        status,
        summary,
        affectedWidgetIds: [...new Set(affectedWidgetIds)],
      };
      options.toolCalls.push(record);
      trace.recordToolFinish(stepIndex, record);
      emitAtStep(mapToolStatusToPhase(status), stepIndex, tool, callId, summary);
    },
    setPendingConfirmation: options.onSetPendingConfirmation,
    emitProgress: (phase, tool, callId, message, thinking) => {
      emitAtStep(phase, stepIndex, tool, callId, message, thinking);
    },
  };
  return { ctx, trace };
}

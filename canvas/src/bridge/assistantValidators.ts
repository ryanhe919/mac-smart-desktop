// 在 Bridge 入站信任边界校验对话助手实时进度事件与三项 RPC 响应结构。
import {
  ASSISTANT_EXECUTION_STEP_KEYS,
  ASSISTANT_LOCKED_OPERATIONS,
  ASSISTANT_PROGRESS_PAYLOAD_KEYS,
  ASSISTANT_PROGRESS_PHASES,
  ASSISTANT_SEND_MESSAGE_RESULT_KEYS,
  ASSISTANT_SUGGESTED_ACTION_KEYS,
  ASSISTANT_TOOL_CALL_STATUSES,
  ASSISTANT_TOOL_NAMES,
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_CODES,
} from "./constants";
import type {
  AssistantExecutionStep,
  AssistantLockedConfirmation,
  AssistantProgressPayload,
  AssistantProgressPhase,
  AssistantResetSessionResult,
  AssistantSendMessageResult,
  AssistantSuggestedAction,
  AssistantToolCallSummary,
  AssistantToolName,
  AssistantUndoTurnResult,
  StateSnapshot,
} from "./types";

/** 状态快照校验函数签名类型。 */
export type SnapshotGuard = (value: unknown) => value is StateSnapshot;

/** 校验任意值是否为非数组普通对象。 */
function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** 校验任意值是否为指定长度区间内的非空字符串。 */
function isBoundedString(value: unknown, maxLength: number): value is string {
  return typeof value === "string" && value.length > 0 && value.length <= maxLength;
}

/** 校验任意值是否为指定闭区间内的整数。 */
function isBoundedInt(value: unknown, min: number, max: number): value is number {
  return typeof value === "number" && Number.isInteger(value) && value >= min && value <= max;
}

/** 校验任意值是否属于给定字符串字面量白名单。 */
function isOneOf<T extends string>(value: unknown, allowed: readonly T[]): value is T {
  return typeof value === "string" && allowed.some((item) => item === value);
}

/** 校验对象的所有自有键均位于允许白名单内且无多余未知属性。 */
function hasOnlyAllowedKeys(
  record: Record<string, unknown>,
  allowedKeys: readonly string[],
): boolean {
  return Object.keys(record).every((key) => allowedKeys.includes(key));
}

/** 校验可选字符串字段缺省或满足指定长度区间。 */
function isOptionalBoundedString(value: unknown, maxLength: number): boolean {
  return value === undefined || isBoundedString(value, maxLength);
}

/** 校验字符串数组元素均满足长度边界且可选要求非空与元素唯一。 */
function isBoundedStringArray(
  value: unknown,
  maxItemLength: number,
  requireNonEmpty: boolean,
  requireUnique: boolean,
): value is string[] {
  if (!Array.isArray(value)) {
    return false;
  }
  if (requireNonEmpty && value.length === 0) {
    return false;
  }
  const seen = requireUnique ? new Set<string>() : null;
  for (const item of value) {
    if (!isBoundedString(item, maxItemLength)) {
      return false;
    }
    if (seen !== null) {
      if (seen.has(item)) {
        return false;
      }
      seen.add(item);
    }
  }
  return true;
}

/** 校验任意值是否为合法的 16 项桌面助手原子工具名称。 */
export function isAssistantToolName(value: unknown): value is AssistantToolName {
  return isOneOf(value, ASSISTANT_TOOL_NAMES);
}

/** 校验任意值是否为合法的 8 态对话助手进度阶段枚举。 */
export function isAssistantProgressPhase(value: unknown): value is AssistantProgressPhase {
  return isOneOf(value, ASSISTANT_PROGRESS_PHASES);
}

/** 校验任意值是否为合法的 assistant.progress 实时进度事件载荷。 */
export function isAssistantProgressPayload(value: unknown): value is AssistantProgressPayload {
  if (!isPlainObject(value) || !hasOnlyAllowedKeys(value, ASSISTANT_PROGRESS_PAYLOAD_KEYS)) {
    return false;
  }
  const validIds =
    isBoundedString(value.sessionId, BRIDGE_CONSTANTS.MAX_ID_LENGTH) &&
    isBoundedString(value.turnId, BRIDGE_CONSTANTS.MAX_ID_LENGTH);
  const validTool = value.tool === null || isAssistantToolName(value.tool);
  const validCallId =
    value.callId === null || isBoundedString(value.callId, BRIDGE_CONSTANTS.MAX_CALL_ID_LENGTH);
  const validError = value.errorCode === null || isOneOf(value.errorCode, BRIDGE_ERROR_CODES);
  return (
    validIds &&
    isAssistantProgressPhase(value.phase) &&
    isBoundedInt(value.stepIndex, 0, BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_INDEX) &&
    validTool &&
    validCallId &&
    isBoundedString(value.message, BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH) &&
    isOptionalBoundedString(value.thinking, BRIDGE_CONSTANTS.MAX_ASSISTANT_THINKING_LENGTH) &&
    validError
  );
}

/** 校验任意值是否为合法的单次桌面助手工具调用摘要。 */
export function isAssistantToolCallSummary(value: unknown): value is AssistantToolCallSummary {
  if (!isPlainObject(value)) {
    return false;
  }
  return (
    isBoundedString(value.callId, BRIDGE_CONSTANTS.MAX_CALL_ID_LENGTH) &&
    isAssistantToolName(value.tool) &&
    isOneOf(value.status, ASSISTANT_TOOL_CALL_STATUSES) &&
    isBoundedString(value.summary, BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH) &&
    isBoundedStringArray(value.affectedWidgetIds, BRIDGE_CONSTANTS.MAX_ID_LENGTH, false, true)
  );
}

/** 校验任意值是否为合法的涉锁组件二次确认对象。 */
export function isAssistantLockedConfirmation(
  value: unknown,
): value is AssistantLockedConfirmation {
  if (!isPlainObject(value)) {
    return false;
  }
  return (
    isOneOf(value.operation, ASSISTANT_LOCKED_OPERATIONS) &&
    isBoundedStringArray(value.widgetIds, BRIDGE_CONSTANTS.MAX_ID_LENGTH, true, true) &&
    isBoundedStringArray(
      value.widgetTitles,
      BRIDGE_CONSTANTS.MAX_WIDGET_TITLE_LENGTH,
      true,
      false,
    ) &&
    isBoundedString(value.promptText, BRIDGE_CONSTANTS.MAX_ASSISTANT_UNDO_REPLY_LENGTH)
  );
}

/** 校验任意值是否为不含多余字段的合法一键创意提案条目。 */
export function isAssistantSuggestedAction(value: unknown): value is AssistantSuggestedAction {
  if (!isPlainObject(value)) {
    return false;
  }
  const keys = Object.keys(value);
  if (keys.length !== ASSISTANT_SUGGESTED_ACTION_KEYS.length) {
    return false;
  }
  if (
    !ASSISTANT_SUGGESTED_ACTION_KEYS.every((key) =>
      Object.prototype.hasOwnProperty.call(value, key),
    )
  ) {
    return false;
  }
  return (
    isBoundedString(value.label, BRIDGE_CONSTANTS.MAX_SUGGESTION_LABEL_LENGTH) &&
    isBoundedString(value.prompt, BRIDGE_CONSTANTS.MAX_SUGGESTION_PROMPT_LENGTH)
  );
}

/** 校验可选的一键创意提案数组是否满足最大条数与条目结构契约。 */
function isValidAssistantSuggestions(value: unknown): boolean {
  if (value === undefined) {
    return true;
  }
  return (
    Array.isArray(value) &&
    value.length <= BRIDGE_CONSTANTS.MAX_ASSISTANT_SUGGESTIONS &&
    value.every(isAssistantSuggestedAction)
  );
}

/** 校验可选的单步子步骤日志数组是否满足数量上限与单条长度约束。 */
function isValidStepLogs(value: unknown): boolean {
  if (value === undefined) {
    return true;
  }
  return (
    Array.isArray(value) &&
    value.length <= BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_LOGS &&
    value.every((item) => isBoundedString(item, BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH))
  );
}

/** 校验任意值是否为不含多余字段的合法单步思考与执行轨迹记录。 */
export function isAssistantExecutionStep(value: unknown): value is AssistantExecutionStep {
  if (!isPlainObject(value) || !hasOnlyAllowedKeys(value, ASSISTANT_EXECUTION_STEP_KEYS)) {
    return false;
  }
  const validDuration =
    value.durationMs === undefined ||
    isBoundedInt(value.durationMs, 0, BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_DURATION_MS);
  const validTools =
    Array.isArray(value.toolCalls) && value.toolCalls.every(isAssistantToolCallSummary);
  return (
    isBoundedInt(value.stepIndex, 0, BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_INDEX) &&
    isOptionalBoundedString(value.title, BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH) &&
    isOptionalBoundedString(value.thinking, BRIDGE_CONSTANTS.MAX_ASSISTANT_THINKING_LENGTH) &&
    isOneOf(value.status, ASSISTANT_TOOL_CALL_STATUSES) &&
    validDuration &&
    validTools &&
    isValidStepLogs(value.logs)
  );
}

/** 校验可选的持久化步骤轨迹数组是否满足数量上限与逐项结构契约。 */
function isValidAssistantSteps(value: unknown): boolean {
  if (value === undefined) {
    return true;
  }
  return (
    Array.isArray(value) &&
    value.length <= BRIDGE_CONSTANTS.MAX_ASSISTANT_STEPS &&
    value.every(isAssistantExecutionStep)
  );
}

/** 校验任意值是否为合法的 assistant.sendMessage 响应结果载荷。 */
export function isAssistantSendMessageResult(
  value: unknown,
  isSnapshot: SnapshotGuard,
): value is AssistantSendMessageResult {
  if (!isPlainObject(value) || !hasOnlyAllowedKeys(value, ASSISTANT_SEND_MESSAGE_RESULT_KEYS)) {
    return false;
  }
  const validIds =
    isBoundedString(value.sessionId, BRIDGE_CONSTANTS.MAX_ID_LENGTH) &&
    isBoundedString(value.turnId, BRIDGE_CONSTANTS.MAX_ID_LENGTH);
  const validScore =
    value.visualScore === null ||
    isBoundedInt(value.visualScore, 0, BRIDGE_CONSTANTS.MAX_VISUAL_SCORE);
  const validConfirm =
    value.pendingConfirmation === null || isAssistantLockedConfirmation(value.pendingConfirmation);
  const validTools =
    Array.isArray(value.toolCalls) && value.toolCalls.every(isAssistantToolCallSummary);
  return (
    validIds &&
    isBoundedString(value.reply, BRIDGE_CONSTANTS.MAX_ASSISTANT_REPLY_LENGTH) &&
    validTools &&
    typeof value.canUndo === "boolean" &&
    validScore &&
    validConfirm &&
    isValidAssistantSuggestions(value.suggestions) &&
    isValidAssistantSteps(value.steps) &&
    isSnapshot(value.snapshot)
  );
}

/** 校验任意值是否为合法的 assistant.undoTurn 响应结果载荷。 */
export function isAssistantUndoTurnResult(
  value: unknown,
  isSnapshot: SnapshotGuard,
): value is AssistantUndoTurnResult {
  if (!isPlainObject(value)) {
    return false;
  }
  return (
    isBoundedString(value.sessionId, BRIDGE_CONSTANTS.MAX_ID_LENGTH) &&
    isBoundedString(value.undoneTurnId, BRIDGE_CONSTANTS.MAX_ID_LENGTH) &&
    isBoundedString(value.reply, BRIDGE_CONSTANTS.MAX_ASSISTANT_UNDO_REPLY_LENGTH) &&
    typeof value.canUndo === "boolean" &&
    isSnapshot(value.snapshot)
  );
}

/** 校验任意值是否为合法的 assistant.resetSession 响应结果载荷。 */
export function isAssistantResetSessionResult(
  value: unknown,
): value is AssistantResetSessionResult {
  if (!isPlainObject(value)) {
    return false;
  }
  return isBoundedString(value.sessionId, BRIDGE_CONSTANTS.MAX_ID_LENGTH) && value.cleared === true;
}

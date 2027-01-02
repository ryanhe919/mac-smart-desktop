// 在校验失败路径定位对话式桌面助手 RPC 响应与实时进度事件中的首个不合规字段。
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
  DIAGNOSTIC_LABELS,
} from "./constants";
import {
  checkArrayItems,
  checkBoolean,
  checkBoundedInt,
  checkBoundedString,
  checkEnum,
  checkExactKeys,
  checkOptionalBoundedString,
  checkRecord,
  checkStringArray,
  checkUnexpectedKeys,
  formatFieldPath,
  formatIssue,
  runChecks,
} from "./diagnosticPrimitives";
import { isRecord } from "./validatorPrimitives";

/** 诊断单次桌面助手工具调用摘要对象中的首个不合规字段。 */
function diagnoseAssistantToolCall(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkBoundedString(value.callId, BRIDGE_CONSTANTS.MAX_CALL_ID_LENGTH, p("callId")),
    () => checkEnum(value.tool, ASSISTANT_TOOL_NAMES, p("tool")),
    () => checkEnum(value.status, ASSISTANT_TOOL_CALL_STATUSES, p("status")),
    () =>
      checkBoundedString(
        value.summary,
        BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH,
        p("summary"),
      ),
    () =>
      checkStringArray(value.affectedWidgetIds, p("affectedWidgetIds"), {
        requireNonEmpty: false,
        requireUnique: true,
        maxItemLength: BRIDGE_CONSTANTS.MAX_ID_LENGTH,
      }),
  ]);
}

/** 诊断涉锁组件二次确认对象中的首个不合规字段。 */
function diagnoseAssistantLockedConfirmation(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkEnum(value.operation, ASSISTANT_LOCKED_OPERATIONS, p("operation")),
    () =>
      checkStringArray(value.widgetIds, p("widgetIds"), {
        requireNonEmpty: true,
        requireUnique: true,
        maxItemLength: BRIDGE_CONSTANTS.MAX_ID_LENGTH,
      }),
    () =>
      checkStringArray(value.widgetTitles, p("widgetTitles"), {
        requireNonEmpty: true,
        requireUnique: false,
        maxItemLength: BRIDGE_CONSTANTS.MAX_WIDGET_TITLE_LENGTH,
      }),
    () =>
      checkBoundedString(
        value.promptText,
        BRIDGE_CONSTANTS.MAX_ASSISTANT_UNDO_REPLY_LENGTH,
        p("promptText"),
      ),
  ]);
}

/** 诊断单条一键创意提案条目中的首个不合规字段。 */
function diagnoseAssistantSuggestion(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkExactKeys(value, ASSISTANT_SUGGESTED_ACTION_KEYS, path),
    () => checkBoundedString(value.label, BRIDGE_CONSTANTS.MAX_SUGGESTION_LABEL_LENGTH, p("label")),
    () =>
      checkBoundedString(value.prompt, BRIDGE_CONSTANTS.MAX_SUGGESTION_PROMPT_LENGTH, p("prompt")),
  ]);
}

/** 诊断单步执行轨迹记录中的首个不合规字段。 */
function diagnoseAssistantExecutionStep(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkUnexpectedKeys(value, ASSISTANT_EXECUTION_STEP_KEYS, path),
    () =>
      checkBoundedInt(
        value.stepIndex,
        0,
        BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_INDEX,
        p("stepIndex"),
      ),
    () =>
      checkOptionalBoundedString(
        value.title,
        BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH,
        p("title"),
      ),
    () =>
      checkOptionalBoundedString(
        value.thinking,
        BRIDGE_CONSTANTS.MAX_ASSISTANT_THINKING_LENGTH,
        p("thinking"),
      ),
    () => checkEnum(value.status, ASSISTANT_TOOL_CALL_STATUSES, p("status")),
    () =>
      value.durationMs === undefined
        ? null
        : checkBoundedInt(
            value.durationMs,
            0,
            BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_DURATION_MS,
            p("durationMs"),
          ),
    () => checkArrayItems(value.toolCalls, p("toolCalls"), null, diagnoseAssistantToolCall),
    () =>
      value.logs === undefined
        ? null
        : checkStringArray(value.logs, p("logs"), {
            requireNonEmpty: false,
            maxItems: BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_LOGS,
            maxItemLength: BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH,
          }),
  ]);
}

/** 诊断 assistant.sendMessage RPC 响应载荷中的首个不合规字段。 */
export function diagnoseAssistantSendMessageResult(
  value: unknown,
  diagnoseSnapshot: (candidate: unknown, path: string) => string | null,
): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () => checkUnexpectedKeys(value, ASSISTANT_SEND_MESSAGE_RESULT_KEYS, ""),
    () => checkBoundedString(value.sessionId, BRIDGE_CONSTANTS.MAX_ID_LENGTH, "sessionId"),
    () => checkBoundedString(value.turnId, BRIDGE_CONSTANTS.MAX_ID_LENGTH, "turnId"),
    () => checkBoundedString(value.reply, BRIDGE_CONSTANTS.MAX_ASSISTANT_REPLY_LENGTH, "reply"),
    () => checkArrayItems(value.toolCalls, "toolCalls", null, diagnoseAssistantToolCall),
    () => checkBoolean(value.canUndo, "canUndo"),
    () =>
      value.visualScore === null
        ? null
        : checkBoundedInt(value.visualScore, 0, BRIDGE_CONSTANTS.MAX_VISUAL_SCORE, "visualScore"),
    () =>
      value.pendingConfirmation === null
        ? null
        : diagnoseAssistantLockedConfirmation(value.pendingConfirmation, "pendingConfirmation"),
    () =>
      value.suggestions === undefined
        ? null
        : checkArrayItems(
            value.suggestions,
            "suggestions",
            BRIDGE_CONSTANTS.MAX_ASSISTANT_SUGGESTIONS,
            diagnoseAssistantSuggestion,
          ),
    () =>
      value.steps === undefined
        ? null
        : checkArrayItems(
            value.steps,
            "steps",
            BRIDGE_CONSTANTS.MAX_ASSISTANT_STEPS,
            diagnoseAssistantExecutionStep,
          ),
    () => diagnoseSnapshot(value.snapshot, "snapshot"),
  ]);
}

/** 诊断 assistant.undoTurn RPC 响应载荷中的首个不合规字段。 */
export function diagnoseAssistantUndoTurnResult(
  value: unknown,
  diagnoseSnapshot: (candidate: unknown, path: string) => string | null,
): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () => checkBoundedString(value.sessionId, BRIDGE_CONSTANTS.MAX_ID_LENGTH, "sessionId"),
    () => checkBoundedString(value.undoneTurnId, BRIDGE_CONSTANTS.MAX_ID_LENGTH, "undoneTurnId"),
    () =>
      checkBoundedString(value.reply, BRIDGE_CONSTANTS.MAX_ASSISTANT_UNDO_REPLY_LENGTH, "reply"),
    () => checkBoolean(value.canUndo, "canUndo"),
    () => diagnoseSnapshot(value.snapshot, "snapshot"),
  ]);
}

/** 诊断 assistant.resetSession RPC 响应载荷中的首个不合规字段。 */
export function diagnoseAssistantResetSessionResult(value: unknown): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () => checkBoundedString(value.sessionId, BRIDGE_CONSTANTS.MAX_ID_LENGTH, "sessionId"),
    () => (value.cleared === true ? null : formatIssue("cleared", DIAGNOSTIC_LABELS.EXPECTED_TRUE)),
  ]);
}

/** 诊断 assistant.progress 实时进度事件载荷中的首个不合规字段。 */
export function diagnoseAssistantProgressPayload(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkUnexpectedKeys(value, ASSISTANT_PROGRESS_PAYLOAD_KEYS, path),
    () => checkBoundedString(value.sessionId, BRIDGE_CONSTANTS.MAX_ID_LENGTH, p("sessionId")),
    () => checkBoundedString(value.turnId, BRIDGE_CONSTANTS.MAX_ID_LENGTH, p("turnId")),
    () => checkEnum(value.phase, ASSISTANT_PROGRESS_PHASES, p("phase")),
    () =>
      checkBoundedInt(
        value.stepIndex,
        0,
        BRIDGE_CONSTANTS.MAX_ASSISTANT_STEP_INDEX,
        p("stepIndex"),
      ),
    () => (value.tool === null ? null : checkEnum(value.tool, ASSISTANT_TOOL_NAMES, p("tool"))),
    () =>
      value.callId === null
        ? null
        : checkBoundedString(value.callId, BRIDGE_CONSTANTS.MAX_CALL_ID_LENGTH, p("callId")),
    () =>
      checkBoundedString(
        value.message,
        BRIDGE_CONSTANTS.MAX_ASSISTANT_SUMMARY_LENGTH,
        p("message"),
      ),
    () =>
      checkOptionalBoundedString(
        value.thinking,
        BRIDGE_CONSTANTS.MAX_ASSISTANT_THINKING_LENGTH,
        p("thinking"),
      ),
    () =>
      value.errorCode === null
        ? null
        : checkEnum(value.errorCode, BRIDGE_ERROR_CODES, p("errorCode")),
  ]);
}

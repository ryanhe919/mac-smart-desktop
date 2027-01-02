// 仅在 Bridge 入站契约校验失败路径执行，精准定位 RPC 响应与事件封包的首个不合规字段及原因。
import {
  diagnoseWidgetPickBackdropAssetResult,
  diagnoseWidgetUpdateAppearanceResult,
} from "./appearanceDiagnostics";
import {
  diagnoseAssistantProgressPayload,
  diagnoseAssistantResetSessionResult,
  diagnoseAssistantSendMessageResult,
  diagnoseAssistantUndoTurnResult,
} from "./assistantDiagnostics";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ENVELOPE_KINDS,
  BRIDGE_ERROR_CODES,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_ENVELOPE_KEYS,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  CANVAS_COMMAND_NAMES,
  CANVAS_COMMAND_PAYLOAD_KEYS,
  CANVAS_REPORT_LOG_RESULT_KEYS,
  DIAGNOSTIC_LABELS,
  EMPTY_OBJECT_KEYS,
  PRESET_EXPORT_WIDGETS_RESULT_KEYS,
  SIGNAL_TOPICS,
} from "./constants";
import {
  checkArrayItems,
  checkBoolean,
  checkBoundedString,
  checkEnum,
  checkExactKeys,
  checkNonEmptyString,
  checkNonNegativeInt,
  checkRecord,
  checkUnexpectedKeys,
  formatFieldPath,
  formatIssue,
  runChecks,
  truncateDiagnostic,
} from "./diagnosticPrimitives";
import {
  diagnosePluginGetLogsResult,
  diagnosePluginInvokeCommandResult,
  diagnosePluginSignalData,
  diagnosePluginStateChangedPayload,
  diagnoseRustPluginSummary,
} from "./pluginDiagnostics";
import {
  diagnosePlannerStatus,
  diagnoseSignalUpdatedPayload,
  diagnoseStateSnapshot,
  diagnoseThemeState,
  diagnoseWidgetInstance,
  diagnoseWindowModeChanged,
} from "./snapshotDiagnostics";
import type { BridgeMethodName } from "./types";
import { isRecord } from "./validatorPrimitives";

/** 描述入站事件或响应封包校验失败时的主题与精简原因诊断结果。 */
export interface EnvelopeFailureDiagnosis {
  topic?: string;
  reason: string;
}

/** 诊断 canvas.command 事件载荷中的首个不合规字段。 */
function diagnoseCanvasCommandPayload(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  return runChecks([
    () => checkExactKeys(value, CANVAS_COMMAND_PAYLOAD_KEYS, path),
    () => checkEnum(value.command, CANVAS_COMMAND_NAMES, formatFieldPath(path, "command")),
  ]);
}

/** 诊断必须为空对象的 RPC 响应载荷，拒绝非对象或包含任意多余字段的结构。 */
function diagnoseEmptyObject(value: unknown): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return checkUnexpectedKeys(value, EMPTY_OBJECT_KEYS, "");
}

/** 诊断携带单个 snapshot 字段的 RPC 响应载荷中的首个不合规字段。 */
function diagnoseSnapshotResult(value: unknown): string | null {
  return !isRecord(value)
    ? checkRecord(value, "")
    : diagnoseStateSnapshot(value.snapshot, "snapshot");
}

/** 诊断携带单个 widget 字段的 RPC 响应载荷中的首个不合规字段。 */
function diagnoseWidgetResult(value: unknown): string | null {
  return !isRecord(value) ? checkRecord(value, "") : diagnoseWidgetInstance(value.widget, "widget");
}

/** 诊断携带 widgetId 与 snapshot 的 RPC 响应载荷中的首个不合规字段。 */
function diagnoseWidgetIdSnapshotResult(value: unknown): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () => checkBoundedString(value.widgetId, BRIDGE_CONSTANTS.MAX_ID_LENGTH, "widgetId"),
    () => diagnoseStateSnapshot(value.snapshot, "snapshot"),
  ]);
}

/** 诊断携带 widgetId 与 updatedAt 的组件状态回写 RPC 响应载荷。 */
function diagnoseWidgetStateResult(value: unknown): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () => checkBoundedString(value.widgetId, BRIDGE_CONSTANTS.MAX_ID_LENGTH, "widgetId"),
    () => checkNonNegativeInt(value.updatedAt, "updatedAt"),
  ]);
}

/** 诊断携带 plugin 与 snapshot 的插件变更类 RPC 响应载荷。 */
function diagnosePluginSnapshotResult(value: unknown): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () => diagnoseRustPluginSummary(value.plugin, "plugin"),
    () => diagnoseStateSnapshot(value.snapshot, "snapshot"),
  ]);
}

/** 诊断 plugin.scanLocal RPC 响应载荷中的首个不合规字段。 */
function diagnosePluginScanLocalResult(value: unknown): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () => diagnoseStateSnapshot(value.snapshot, "snapshot"),
    () => diagnosePluginStateChangedPayload(value, ""),
  ]);
}

/** 诊断严格单布尔字段 RPC 响应载荷中的首个不合规字段。 */
function diagnoseStrictFlagResult(
  value: unknown,
  allowedKeys: readonly string[],
  field: string,
  requireTrue: boolean,
): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () => checkExactKeys(value, allowedKeys, ""),
    () =>
      requireTrue
        ? value[field] === true
          ? null
          : formatIssue(field, DIAGNOSTIC_LABELS.EXPECTED_TRUE)
        : checkBoolean(value[field], field),
  ]);
}

/** 诊断 signal.refresh RPC 响应载荷中的首个不合规字段。 */
function diagnoseSignalRefreshResult(value: unknown): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return checkArrayItems(value.refreshedTopics, "refreshedTopics", null, (item, itemPath) =>
    checkEnum(item, SIGNAL_TOPICS, itemPath),
  );
}

/** 诊断 action.invoke RPC 响应载荷中的首个不合规字段。 */
function diagnoseActionInvokeResult(value: unknown): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return value.executed === true ? null : formatIssue("executed", DIAGNOSTIC_LABELS.EXPECTED_TRUE);
}

/** 按全部标准 RPC 方法名索引的入站响应字段级诊断器映射表。 */
const METHOD_RESULT_DIAGNOSERS: Record<BridgeMethodName, (rawResult: unknown) => string | null> = {
  [BRIDGE_METHODS.CANVAS_READY]: (raw) => diagnoseStateSnapshot(raw, ""),
  [BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS]: diagnoseEmptyObject,
  [BRIDGE_METHODS.CANVAS_ENTER_HUD]: diagnoseEmptyObject,
  [BRIDGE_METHODS.CANVAS_DISMISS_HUD]: diagnoseEmptyObject,
  [BRIDGE_METHODS.CANVAS_CLEAR_PLANNER_STATUS]: diagnoseEmptyObject,
  [BRIDGE_METHODS.CANVAS_REPORT_LOG]: (raw) =>
    diagnoseStrictFlagResult(raw, CANVAS_REPORT_LOG_RESULT_KEYS, "recorded", false),
  [BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT]: diagnoseWidgetIdSnapshotResult,
  [BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]: diagnoseWidgetResult,
  [BRIDGE_METHODS.WIDGET_SET_LOCKED]: diagnoseWidgetResult,
  [BRIDGE_METHODS.WIDGET_UPDATE_STATE]: diagnoseWidgetStateResult,
  [BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE]: (raw) =>
    diagnoseWidgetUpdateAppearanceResult(raw, diagnoseWidgetInstance, diagnoseStateSnapshot),
  [BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET]: (raw) =>
    diagnoseWidgetPickBackdropAssetResult(raw, diagnoseWidgetInstance, diagnoseStateSnapshot),
  [BRIDGE_METHODS.WIDGET_ARCHIVE]: diagnoseSnapshotResult,
  [BRIDGE_METHODS.WIDGET_RESTORE]: diagnoseWidgetIdSnapshotResult,
  [BRIDGE_METHODS.WIDGET_DELETE]: diagnoseSnapshotResult,
  [BRIDGE_METHODS.SIGNAL_REFRESH]: diagnoseSignalRefreshResult,
  [BRIDGE_METHODS.ACTION_INVOKE]: diagnoseActionInvokeResult,
  [BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE]: (raw) =>
    diagnoseAssistantSendMessageResult(raw, diagnoseStateSnapshot),
  [BRIDGE_METHODS.ASSISTANT_UNDO_TURN]: (raw) =>
    diagnoseAssistantUndoTurnResult(raw, diagnoseStateSnapshot),
  [BRIDGE_METHODS.ASSISTANT_RESET_SESSION]: diagnoseAssistantResetSessionResult,
  [BRIDGE_METHODS.PLUGIN_LIST]: (raw) => diagnosePluginStateChangedPayload(raw, ""),
  [BRIDGE_METHODS.PLUGIN_APPROVE]: diagnosePluginSnapshotResult,
  [BRIDGE_METHODS.PLUGIN_SET_ENABLED]: diagnosePluginSnapshotResult,
  [BRIDGE_METHODS.PLUGIN_REMOVE]: diagnoseSnapshotResult,
  [BRIDGE_METHODS.PLUGIN_SCAN_LOCAL]: diagnosePluginScanLocalResult,
  [BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND]: diagnosePluginInvokeCommandResult,
  [BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG]: diagnosePluginSnapshotResult,
  [BRIDGE_METHODS.PLUGIN_GET_LOGS]: diagnosePluginGetLogsResult,
  [BRIDGE_METHODS.PLUGIN_ROLLBACK]: diagnosePluginSnapshotResult,
  [BRIDGE_METHODS.PRESET_EXPORT_WIDGETS]: (raw) =>
    diagnoseStrictFlagResult(raw, PRESET_EXPORT_WIDGETS_RESULT_KEYS, "opened", true),
};

/** 仅在 RPC 响应校验失败时调用，返回精确定位首个不合规字段路径与原因的精简诊断文案。 */
export function diagnoseMethodResultFailure(method: BridgeMethodName, rawResult: unknown): string {
  const issue = METHOD_RESULT_DIAGNOSERS[method](rawResult);
  return truncateDiagnostic(issue ?? BRIDGE_ERROR_MESSAGES.DIAGNOSTIC_UNKNOWN_REASON);
}

/** 诊断不合规的原生 RPC 响应封包顶层结构。 */
function diagnoseResponseEnvelope(envelope: Record<string, unknown>): string {
  const issue = runChecks([
    () => checkBoundedString(envelope.id, BRIDGE_CONSTANTS.MAX_ID_LENGTH, "id"),
    () => checkBoolean(envelope.ok, "ok"),
    () => {
      if (envelope.ok === true) {
        return runChecks([
          () => checkRecord(envelope.result, "result"),
          () => ("error" in envelope ? DIAGNOSTIC_LABELS.MUTUALLY_EXCLUSIVE_ERROR : null),
        ]);
      }
      const errorObj = envelope.error;
      if (!isRecord(errorObj)) {
        return checkRecord(errorObj, "error");
      }
      return runChecks([
        () => checkEnum(errorObj.code, BRIDGE_ERROR_CODES, "error.code"),
        () => checkNonEmptyString(errorObj.message, "error.message"),
        () => ("result" in envelope ? DIAGNOSTIC_LABELS.MUTUALLY_EXCLUSIVE_RESULT : null),
      ]);
    },
  ]);
  return truncateDiagnostic(issue ?? BRIDGE_ERROR_MESSAGES.DIAGNOSTIC_UNKNOWN_REASON);
}

/** 根据事件主题分派诊断事件载荷内部的首个不合规字段。 */
function diagnoseEventPayloadByTopic(topic: unknown, payload: unknown): string | null {
  const prefix = DIAGNOSTIC_LABELS.PAYLOAD_PREFIX;
  switch (topic) {
    case BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT:
      return diagnoseStateSnapshot(payload, prefix);
    case BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED:
      return diagnoseSignalUpdatedPayload(payload, prefix);
    case BRIDGE_EVENT_TOPICS.PLANNER_STATUS:
      return diagnosePlannerStatus(payload, prefix);
    case BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED:
      return diagnoseWindowModeChanged(payload, prefix);
    case BRIDGE_EVENT_TOPICS.THEME_UPDATED:
      return diagnoseThemeState(payload, prefix);
    case BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS:
      return diagnoseAssistantProgressPayload(payload, prefix);
    case BRIDGE_EVENT_TOPICS.CANVAS_COMMAND:
      return diagnoseCanvasCommandPayload(payload, prefix);
    case BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED:
      return diagnosePluginSignalData(payload, prefix);
    case BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED:
      return diagnosePluginStateChangedPayload(payload, prefix);
    default:
      return formatIssue("topic", `${DIAGNOSTIC_LABELS.UNKNOWN_TOPIC} "${String(topic)}"`);
  }
}

/** 仅在原生入站事件封包校验失败时调用，解析主题并精确定位首个失效字段路径与原因。 */
export function diagnoseBridgeEnvelopeFailure(envelope: unknown): EnvelopeFailureDiagnosis {
  if (!isRecord(envelope)) {
    return {
      reason: truncateDiagnostic(
        checkRecord(envelope, "") ?? BRIDGE_ERROR_MESSAGES.DIAGNOSTIC_UNKNOWN_REASON,
      ),
    };
  }
  if (envelope.kind === BRIDGE_ENVELOPE_KINDS.RESPONSE) {
    return { reason: diagnoseResponseEnvelope(envelope) };
  }
  if (envelope.kind !== BRIDGE_ENVELOPE_KINDS.EVENT) {
    return {
      reason: truncateDiagnostic(
        formatIssue("kind", `${DIAGNOSTIC_LABELS.INVALID_VALUE} "${String(envelope.kind)}"`),
      ),
    };
  }
  const topic =
    typeof envelope.topic === "string" && envelope.topic.length > 0 ? envelope.topic : undefined;
  const issue = runChecks([
    () => checkExactKeys(envelope, BRIDGE_EVENT_ENVELOPE_KEYS, ""),
    () => checkNonNegativeInt(envelope.ts, "ts"),
    () => diagnoseEventPayloadByTopic(envelope.topic, envelope.payload),
  ]);
  const reason = truncateDiagnostic(issue ?? BRIDGE_ERROR_MESSAGES.DIAGNOSTIC_UNKNOWN_REASON);
  return topic === undefined ? { reason } : { topic, reason };
}

// 在 Bridge 唯一信任边界校验外部入站响应、事件封包与全部 RPC 方法返回结构。
import {
  isWidgetAppearance,
  isWidgetBackdropConfig,
  isWidgetBackdropImageConfig,
  isWidgetBackdropMeshConfig,
  isWidgetDecorationsConfig,
  isWidgetPickBackdropAssetParams,
  isWidgetPickBackdropAssetResult,
  isWidgetUpdateAppearanceResult,
} from "./appearanceValidators";
import {
  isAssistantExecutionStep,
  isAssistantLockedConfirmation,
  isAssistantProgressPayload,
  isAssistantProgressPhase,
  isAssistantResetSessionResult,
  isAssistantSendMessageResult,
  isAssistantSuggestedAction,
  isAssistantToolCallSummary,
  isAssistantToolName,
  isAssistantUndoTurnResult,
} from "./assistantValidators";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ENVELOPE_KINDS,
  BRIDGE_ERROR_CODES,
  BRIDGE_EVENT_ENVELOPE_KEYS,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  CANVAS_COMMAND_NAMES,
  CANVAS_COMMAND_PAYLOAD_KEYS,
  CANVAS_REPORT_LOG_RESULT_KEYS,
  PRESET_EXPORT_WIDGETS_RESULT_KEYS,
} from "./constants";
import {
  isPluginApproveResult,
  isPluginCommandName,
  isPluginCommandSpec,
  isPluginFieldSpec,
  isPluginGetLogsResult,
  isPluginId,
  isPluginInvokeCommandResult,
  isPluginListResult,
  isPluginPermissions,
  isPluginRollbackResult,
  isPluginScanLocalResult,
  isPluginSetEnabledResult,
  isPluginSignalData,
  isPluginSignalTopic,
  isPluginSignalsMap,
  isPluginStateChangedPayload,
  isPluginUpdateConfigResult,
  isRustPluginSummary,
  isRustToolchainStatus,
} from "./pluginValidators";
import {
  isGridConfig,
  isGridRect,
  isHexColor,
  isHitRegion,
  isNonEmptyString,
  isNonNegativeInt,
  isOneOf,
  isPlannerStatusPayload as isPlannerStatusWithGuard,
  isRecord,
  isSafeAction,
  isSignalTopic,
  isSignalUpdatedPayload,
  isStateSnapshotWithErrorGuard,
  isThemeState,
  isWidgetInstance,
  isWindowModeChangedPayload,
} from "./snapshotValidators";
import type {
  AssistantSendMessageResult,
  AssistantUndoTurnResult,
  BridgeError,
  BridgeErrorCode,
  BridgeMethodMap,
  BridgeMethodName,
  BridgeResponse,
  CanvasCommandName,
  CanvasCommandPayload,
  CanvasReportLogResult,
  EmptyObject,
  KnownBridgeEvent,
  PlannerStatusPayload,
  PluginApproveResult,
  PluginRollbackResult,
  PluginScanLocalResult,
  PluginSetEnabledResult,
  PluginUpdateConfigResult,
  PresetExportWidgetsResult,
  SignalTopic,
  StateSnapshot,
  WidgetInstance,
  WidgetPickBackdropAssetResult,
  WidgetUpdateAppearanceResult,
} from "./types";

export {
  isAssistantExecutionStep,
  isAssistantLockedConfirmation,
  isAssistantProgressPayload,
  isAssistantProgressPhase,
  isAssistantResetSessionResult,
  isAssistantSuggestedAction,
  isAssistantToolCallSummary,
  isAssistantToolName,
  isGridConfig,
  isGridRect,
  isHexColor,
  isHitRegion,
  isPluginCommandName,
  isPluginCommandSpec,
  isPluginFieldSpec,
  isPluginId,
  isPluginPermissions,
  isPluginSignalData,
  isPluginSignalTopic,
  isPluginSignalsMap,
  isPluginStateChangedPayload,
  isRecord,
  isRustPluginSummary,
  isRustToolchainStatus,
  isSafeAction,
  isSignalTopic,
  isSignalUpdatedPayload,
  isThemeState,
  isWidgetAppearance,
  isWidgetBackdropConfig,
  isWidgetBackdropImageConfig,
  isWidgetBackdropMeshConfig,
  isWidgetDecorationsConfig,
  isWidgetInstance,
  isWidgetPickBackdropAssetParams,
  isWindowModeChangedPayload,
};

/** 校验字符串值是否匹配规范的错误码白名单。 */
export function isBridgeErrorCode(value: unknown): value is BridgeErrorCode {
  return isOneOf(value, BRIDGE_ERROR_CODES);
}

/** 校验任意值是否为合法的规划器进度事件载荷。 */
export function isPlannerStatusPayload(value: unknown): value is PlannerStatusPayload {
  return isPlannerStatusWithGuard(value, isBridgeErrorCode);
}

/** 校验任意值是否为合法的桌面全量状态快照。 */
export function isStateSnapshot(value: unknown): value is StateSnapshot {
  return isStateSnapshotWithErrorGuard(value, isBridgeErrorCode);
}

/** 校验任意值是否为合法的结构化 Bridge 错误对象。 */
export function isBridgeError(value: unknown): value is BridgeError {
  if (!isRecord(value)) {
    return false;
  }
  return isBridgeErrorCode(value.code) && isNonEmptyString(value.message);
}

/** 校验任意值是否为合法的原生 RPC 响应封包且 result 与 error 互斥。 */
export function isBridgeResponse(value: unknown): value is BridgeResponse<Record<string, unknown>> {
  if (!isRecord(value) || value.kind !== BRIDGE_ENVELOPE_KINDS.RESPONSE) {
    return false;
  }
  if (!isNonEmptyString(value.id) || value.id.length > BRIDGE_CONSTANTS.MAX_ID_LENGTH) {
    return false;
  }
  if (value.ok === true) {
    return isRecord(value.result) && !("error" in value);
  }
  if (value.ok === false) {
    return isBridgeError(value.error) && !("result" in value);
  }
  return false;
}

/** 校验普通对象的自有属性键集合与白名单完全一致且不含多余未知字段。 */
function hasExactKeys(record: Record<string, unknown>, allowedKeys: readonly string[]): boolean {
  const keys = Object.keys(record);
  if (keys.length !== allowedKeys.length) {
    return false;
  }
  return allowedKeys.every((key) => Object.prototype.hasOwnProperty.call(record, key));
}

/** 校验字符串值是否匹配规范的画布命令名称闭合白名单。 */
export function isCanvasCommandName(value: unknown): value is CanvasCommandName {
  return isOneOf(value, CANVAS_COMMAND_NAMES);
}

/** 校验任意值是否为不含缺省或多余字段的合法 canvas.command 事件载荷。 */
export function isCanvasCommandPayload(value: unknown): value is CanvasCommandPayload {
  return (
    isRecord(value) &&
    hasExactKeys(value, CANVAS_COMMAND_PAYLOAD_KEYS) &&
    isCanvasCommandName(value.command)
  );
}

/** 根据已校验事件主题校验对应载荷并构造强类型事件封包。 */
function parseBridgeEventByTopic(
  topic: unknown,
  payload: unknown,
  ts: number,
): KnownBridgeEvent | null {
  switch (topic) {
    case BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT:
      return isStateSnapshot(payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED:
      return isSignalUpdatedPayload(payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.PLANNER_STATUS:
      return isPlannerStatusPayload(payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.PLANNER_STATUS, payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED:
      return isWindowModeChangedPayload(payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.THEME_UPDATED:
      return isThemeState(payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.THEME_UPDATED, payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS:
      return isAssistantProgressPayload(payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS, payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.CANVAS_COMMAND:
      return isCanvasCommandPayload(payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.CANVAS_COMMAND, payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED:
      return isPluginSignalData(payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED, payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED:
      return isPluginStateChangedPayload(payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, payload, ts }
        : null;
    default:
      return null;
  }
}

/** 在入站边界解析并校验原生推送的强类型事件封包。 */
export function parseBridgeEvent(value: unknown): KnownBridgeEvent | null {
  if (
    !isRecord(value) ||
    !hasExactKeys(value, BRIDGE_EVENT_ENVELOPE_KEYS) ||
    value.kind !== BRIDGE_ENVELOPE_KINDS.EVENT ||
    !isNonNegativeInt(value.ts)
  ) {
    return null;
  }
  return parseBridgeEventByTopic(value.topic, value.payload, value.ts);
}

/** 校验空结果对象结构。 */
function isEmptyObject(value: unknown): value is EmptyObject {
  return isRecord(value);
}

/** 校验 canvas.reportLog RPC 返回结果是否仅含布尔型 recorded 字段。 */
export function validateCanvasReportLogResult(value: unknown): value is CanvasReportLogResult {
  return (
    isRecord(value) &&
    hasExactKeys(value, CANVAS_REPORT_LOG_RESULT_KEYS) &&
    typeof value.recorded === "boolean"
  );
}

/** 校验 preset.exportWidgets RPC 返回结果是否严格满足仅含 opened: true 的契约约束。 */
export function isPresetExportWidgetsResult(value: unknown): value is PresetExportWidgetsResult {
  return (
    isRecord(value) &&
    hasExactKeys(value, PRESET_EXPORT_WIDGETS_RESULT_KEYS) &&
    value.opened === true
  );
}

/** 校验携带单个更新后小组件实例的 RPC 结果。 */
function isWidgetResult(value: unknown): value is { widget: WidgetInstance } {
  return isRecord(value) && isWidgetInstance(value.widget);
}

/** 校验携带快照的 RPC 结果。 */
function isSnapshotResult(value: unknown): value is { snapshot: StateSnapshot } {
  return isRecord(value) && isStateSnapshot(value.snapshot);
}

/** 校验携带组件编号与快照的 RPC 结果。 */
function isWidgetIdSnapshotResult(
  value: unknown,
): value is { widgetId: string; snapshot: StateSnapshot } {
  return (
    isRecord(value) &&
    isNonEmptyString(value.widgetId) &&
    value.widgetId.length <= BRIDGE_CONSTANTS.MAX_ID_LENGTH &&
    isStateSnapshot(value.snapshot)
  );
}

/** 校验组件状态持久化 RPC 返回结果。 */
function isWidgetStateResult(value: unknown): value is { widgetId: string; updatedAt: number } {
  return (
    isRecord(value) &&
    isNonEmptyString(value.widgetId) &&
    value.widgetId.length <= BRIDGE_CONSTANTS.MAX_ID_LENGTH &&
    isNonNegativeInt(value.updatedAt)
  );
}

/** 校验信号刷新 RPC 返回结果。 */
function isSignalRefreshResult(value: unknown): value is { refreshedTopics: SignalTopic[] } {
  return (
    isRecord(value) &&
    Array.isArray(value.refreshedTopics) &&
    value.refreshedTopics.every(isSignalTopic)
  );
}

/** 校验安全动作执行 RPC 返回结果。 */
function isActionInvokeResult(value: unknown): value is { executed: true } {
  return isRecord(value) && value.executed === true;
}

/** 校验携带状态快照的 assistant.sendMessage RPC 返回结果。 */
function isSendMessageResult(value: unknown): value is AssistantSendMessageResult {
  return isAssistantSendMessageResult(value, isStateSnapshot);
}

/** 校验携带状态快照的 assistant.undoTurn RPC 返回结果。 */
function isUndoTurnResult(value: unknown): value is AssistantUndoTurnResult {
  return isAssistantUndoTurnResult(value, isStateSnapshot);
}

/** 校验携带状态快照的 plugin.approve RPC 返回结果。 */
function isApprovePluginResult(value: unknown): value is PluginApproveResult {
  return isPluginApproveResult(value, isStateSnapshot);
}

/** 校验携带状态快照的 plugin.setEnabled RPC 返回结果。 */
function isSetPluginEnabledResult(value: unknown): value is PluginSetEnabledResult {
  return isPluginSetEnabledResult(value, isStateSnapshot);
}

/** 校验携带状态快照的 plugin.scanLocal RPC 返回结果。 */
function isScanLocalPluginResult(value: unknown): value is PluginScanLocalResult {
  return isPluginScanLocalResult(value, isStateSnapshot);
}

/** 校验携带状态快照的 plugin.updateConfig RPC 返回结果。 */
function isUpdatePluginConfigResult(value: unknown): value is PluginUpdateConfigResult {
  return isPluginUpdateConfigResult(value, isStateSnapshot);
}

/** 校验携带状态快照的 plugin.rollback RPC 返回结果。 */
function isRollbackPluginResult(value: unknown): value is PluginRollbackResult {
  return isPluginRollbackResult(value, isStateSnapshot);
}

/** 校验携带状态快照的 widget.updateAppearance RPC 返回结果。 */
function isUpdateAppearanceResult(value: unknown): value is WidgetUpdateAppearanceResult {
  return isWidgetUpdateAppearanceResult(value, isWidgetInstance, isStateSnapshot);
}

/** 校验携带可选快照的 widget.pickBackdropAsset RPC 返回结果。 */
function isPickBackdropAssetResult(value: unknown): value is WidgetPickBackdropAssetResult {
  return isWidgetPickBackdropAssetResult(value, isWidgetInstance, isStateSnapshot);
}

/** 每个 RPC 方法对应的入站结果校验守卫映射表。 */
type MethodResultValidatorMap = {
  [K in BridgeMethodName]: (value: unknown) => value is BridgeMethodMap[K]["result"];
};

const METHOD_RESULT_VALIDATORS: MethodResultValidatorMap = {
  [BRIDGE_METHODS.CANVAS_READY]: isStateSnapshot,
  [BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS]: isEmptyObject,
  [BRIDGE_METHODS.CANVAS_ENTER_HUD]: isEmptyObject,
  [BRIDGE_METHODS.CANVAS_DISMISS_HUD]: isEmptyObject,
  [BRIDGE_METHODS.CANVAS_CLEAR_PLANNER_STATUS]: isEmptyObject,
  [BRIDGE_METHODS.CANVAS_REPORT_LOG]: validateCanvasReportLogResult,
  [BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT]: isWidgetIdSnapshotResult,
  [BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]: isWidgetResult,
  [BRIDGE_METHODS.WIDGET_SET_LOCKED]: isWidgetResult,
  [BRIDGE_METHODS.WIDGET_UPDATE_STATE]: isWidgetStateResult,
  [BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE]: isUpdateAppearanceResult,
  [BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET]: isPickBackdropAssetResult,
  [BRIDGE_METHODS.WIDGET_ARCHIVE]: isSnapshotResult,
  [BRIDGE_METHODS.WIDGET_RESTORE]: isWidgetIdSnapshotResult,
  [BRIDGE_METHODS.WIDGET_DELETE]: isSnapshotResult,
  [BRIDGE_METHODS.SIGNAL_REFRESH]: isSignalRefreshResult,
  [BRIDGE_METHODS.ACTION_INVOKE]: isActionInvokeResult,
  [BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE]: isSendMessageResult,
  [BRIDGE_METHODS.ASSISTANT_UNDO_TURN]: isUndoTurnResult,
  [BRIDGE_METHODS.ASSISTANT_RESET_SESSION]: isAssistantResetSessionResult,
  [BRIDGE_METHODS.PLUGIN_LIST]: isPluginListResult,
  [BRIDGE_METHODS.PLUGIN_APPROVE]: isApprovePluginResult,
  [BRIDGE_METHODS.PLUGIN_SET_ENABLED]: isSetPluginEnabledResult,
  [BRIDGE_METHODS.PLUGIN_REMOVE]: isSnapshotResult,
  [BRIDGE_METHODS.PLUGIN_SCAN_LOCAL]: isScanLocalPluginResult,
  [BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND]: isPluginInvokeCommandResult,
  [BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG]: isUpdatePluginConfigResult,
  [BRIDGE_METHODS.PLUGIN_GET_LOGS]: isPluginGetLogsResult,
  [BRIDGE_METHODS.PLUGIN_ROLLBACK]: isRollbackPluginResult,
  [BRIDGE_METHODS.PRESET_EXPORT_WIDGETS]: isPresetExportWidgetsResult,
};

/** 依据目标 RPC 方法名在边界校验并返回强类型结果对象。 */
export function validateMethodResult<M extends BridgeMethodName>(
  method: M,
  result: unknown,
): BridgeMethodMap[M]["result"] | null {
  const validator = METHOD_RESULT_VALIDATORS[method];
  return validator(result) ? result : null;
}

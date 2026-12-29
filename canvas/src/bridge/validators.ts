// 在 Bridge 唯一信任边界校验外部入站响应、事件封包与核心状态结构。
import {
  APPEARANCES,
  BRIDGE_CONSTANTS,
  BRIDGE_ENVELOPE_KINDS,
  BRIDGE_ERROR_CODES,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  HIT_REGION_GLASS_STYLES,
  PLANNER_STATES,
  SIGNAL_TOPICS,
  WALLPAPER_TONES,
  WINDOW_MODES,
} from "./constants";
import type {
  BridgeError,
  BridgeErrorCode,
  BridgeMethodMap,
  BridgeMethodName,
  BridgeResponse,
  EmptyObject,
  GridConfig,
  GridRect,
  HitRegion,
  KnownBridgeEvent,
  PlannerStatusPayload,
  SafeAction,
  SignalTopic,
  SignalUpdatedPayload,
  SignalsMap,
  StateSnapshot,
  ThemeState,
  WidgetInstance,
  WindowModeChangedPayload,
} from "./types";

/** 校验任意值是否为非数组普通对象。 */
export function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** 校验任意值是否为非空字符串。 */
function isNonEmptyString(value: unknown): value is string {
  return typeof value === "string" && value.length > 0;
}

/** 校验任意值是否为有限数字。 */
function isFiniteNumber(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

/** 校验任意值是否为非负整数。 */
function isNonNegativeInt(value: unknown): value is number {
  return typeof value === "number" && Number.isInteger(value) && value >= 0;
}

/** 校验任意值是否属于给定字符串字面量白名单。 */
function isOneOf<T extends string>(value: unknown, allowed: readonly T[]): value is T {
  return typeof value === "string" && allowed.some((item) => item === value);
}

/** 校验字符串值是否匹配规范的错误码白名单。 */
export function isBridgeErrorCode(value: unknown): value is BridgeErrorCode {
  return isOneOf(value, BRIDGE_ERROR_CODES);
}

/** 校验任意值是否为合法的只读信号主题。 */
export function isSignalTopic(value: unknown): value is SignalTopic {
  return isOneOf(value, SIGNAL_TOPICS);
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

/** 校验任意值是否为符合白名单契约的安全原生动作载荷。 */
export function isSafeAction(value: unknown): value is SafeAction {
  if (!isRecord(value) || !isNonEmptyString(value.type)) {
    return false;
  }
  switch (value.type) {
    case "open_project_editor":
      return (
        isNonEmptyString(value.projectPath) &&
        (value.editorId === undefined || isNonEmptyString(value.editorId))
      );
    case "open_in_iterm2":
      return isNonEmptyString(value.directoryPath);
    case "open_in_chrome":
      return (
        typeof value.url === "string" &&
        value.url.length <= BRIDGE_CONSTANTS.MAX_URL_LENGTH &&
        BRIDGE_CONSTANTS.HTTP_URL_PATTERN.test(value.url)
      );
    case "reveal_in_finder":
    case "quick_look_file":
      return isNonEmptyString(value.filePath);
    case "copy_text":
      return (
        isNonEmptyString(value.text) && value.text.length <= BRIDGE_CONSTANTS.MAX_COPY_TEXT_LENGTH
      );
    default:
      return false;
  }
}

/** 校验任意值是否为合法的 6 位十六进制 sRGB 颜色字符串。 */
export function isHexColor(value: unknown): value is string {
  return typeof value === "string" && BRIDGE_CONSTANTS.HEX_COLOR_PATTERN.test(value);
}

/** 校验任意值是否为符合协议契约的原生交互热区与玻璃背板描述对象。 */
export function isHitRegion(value: unknown): value is HitRegion {
  if (!isRecord(value)) {
    return false;
  }
  const hasGeometry =
    isFiniteNumber(value.x) &&
    isFiniteNumber(value.y) &&
    isFiniteNumber(value.width) &&
    value.width >= 0 &&
    isFiniteNumber(value.height) &&
    value.height >= 0;
  const hasId =
    value.id === undefined ||
    (isNonEmptyString(value.id) && value.id.length <= BRIDGE_CONSTANTS.MAX_ID_LENGTH);
  const hasRadius =
    value.cornerRadius === undefined ||
    (isFiniteNumber(value.cornerRadius) &&
      value.cornerRadius >= 0 &&
      value.cornerRadius <= BRIDGE_CONSTANTS.MAX_CORNER_RADIUS_PX);
  const hasStyle =
    value.glassStyle === undefined || isOneOf(value.glassStyle, HIT_REGION_GLASS_STYLES);
  const hasTint = value.tintColor === undefined || isHexColor(value.tintColor);
  const hasHovered = value.isHovered === undefined || typeof value.isHovered === "boolean";
  return hasGeometry && hasId && hasRadius && hasStyle && hasTint && hasHovered;
}

/** 校验任意值是否为合法的原生 ThemeState 载荷。 */
export function isThemeState(value: unknown): value is ThemeState {
  if (!isRecord(value)) {
    return false;
  }
  const hasAppearance = isOneOf(value.appearance, APPEARANCES);
  const hasAccent = isHexColor(value.accentColor);
  const hasTone = isOneOf(value.wallpaperTone, WALLPAPER_TONES);
  const hasLuminance =
    isFiniteNumber(value.wallpaperLuminance) &&
    value.wallpaperLuminance >= 0 &&
    value.wallpaperLuminance <= 1;
  return (
    hasAppearance &&
    hasAccent &&
    hasTone &&
    hasLuminance &&
    typeof value.reducedTransparency === "boolean" &&
    typeof value.reducedMotion === "boolean"
  );
}

/** 校验任意值是否为合法的画布网格配置。 */
export function isGridConfig(value: unknown): value is GridConfig {
  if (!isRecord(value)) {
    return false;
  }
  return (
    isNonNegativeInt(value.columns) &&
    isNonNegativeInt(value.rows) &&
    isNonNegativeInt(value.cellGapPx) &&
    isNonNegativeInt(value.safePaddingPx) &&
    isFiniteNumber(value.maxCoverageRatio) &&
    value.maxCoverageRatio > 0 &&
    value.maxCoverageRatio <= 1
  );
}

/** 校验任意值是否为合法的组件 0-based 网格矩形。 */
export function isGridRect(value: unknown): value is GridRect {
  if (!isRecord(value)) {
    return false;
  }
  return (
    isNonNegativeInt(value.x) &&
    isNonNegativeInt(value.y) &&
    isNonNegativeInt(value.w) &&
    value.w >= 1 &&
    isNonNegativeInt(value.h) &&
    value.h >= 1
  );
}

/** 校验任意值是否为合法的小组件实例结构。 */
export function isWidgetInstance(value: unknown): value is WidgetInstance {
  if (!isRecord(value) || !isGridRect(value.grid) || !isRecord(value.capabilities)) {
    return false;
  }
  const hasCore =
    isNonEmptyString(value.id) &&
    isNonEmptyString(value.title) &&
    typeof value.locked === "boolean" &&
    isFiniteNumber(value.priorityScore) &&
    isRecord(value.state) &&
    isNonNegativeInt(value.version);
  if (!hasCore) {
    return false;
  }
  if (value.renderMode === "schema") {
    return isRecord(value.spec) && isNonEmptyString(value.spec.template);
  }
  if (value.renderMode === "sandbox") {
    return (
      isRecord(value.sandbox) &&
      value.sandbox.bundleVersion === BRIDGE_CONSTANTS.SANDBOX_BUNDLE_VERSION &&
      isNonEmptyString(value.sandbox.html) &&
      value.sandbox.cspProfile === BRIDGE_CONSTANTS.SANDBOX_CSP_PROFILE &&
      isNonNegativeInt(value.sandbox.auditedAt) &&
      typeof value.sandbox.contentHash === "string" &&
      BRIDGE_CONSTANTS.SHA256_HEX_PATTERN.test(value.sandbox.contentHash)
    );
  }
  return false;
}

/** 校验任意值是否为合法的规划器进度事件载荷。 */
export function isPlannerStatusPayload(value: unknown): value is PlannerStatusPayload {
  if (!isRecord(value) || !isOneOf(value.state, PLANNER_STATES)) {
    return false;
  }
  const validError = value.errorCode === null || isBridgeErrorCode(value.errorCode);
  const validRequest = value.requestId === null || typeof value.requestId === "string";
  const validTarget = value.targetWidgetId === null || typeof value.targetWidgetId === "string";
  const validMessage = value.message === null || typeof value.message === "string";
  return validError && validRequest && validTarget && validMessage;
}

/** 校验任意值是否为合法的窗口双态切换载荷。 */
export function isWindowModeChangedPayload(value: unknown): value is WindowModeChangedPayload {
  return isRecord(value) && isOneOf(value.mode, WINDOW_MODES);
}

/** 校验单个信号主题对应的数据载荷是否符合基本结构。 */
function isSignalDataValid(topic: SignalTopic, data: unknown): boolean {
  if (!isRecord(data)) {
    return false;
  }
  switch (topic) {
    case "projects.recent":
    case "ports.listening":
    case "inbox.recent":
    case "chrome.recent":
      return Array.isArray(data.items) && isNonNegativeInt(data.updatedAt);
    case "context.brief":
      return (
        typeof data.summary === "string" &&
        Array.isArray(data.workstreams) &&
        isNonNegativeInt(data.generatedAt)
      );
    case "system.time":
      return (
        isNonNegativeInt(data.now) &&
        isNonEmptyString(data.timezone) &&
        isNonEmptyString(data.isoDate)
      );
  }
}

/** 校验任意值是否为合法的信号增量更新事件载荷。 */
export function isSignalUpdatedPayload(value: unknown): value is SignalUpdatedPayload {
  if (!isRecord(value) || !isSignalTopic(value.signal)) {
    return false;
  }
  return isSignalDataValid(value.signal, value.data);
}

/** 校验任意值是否包含全部 6 个主题的信号映射表。 */
function isSignalsMap(value: unknown): value is SignalsMap {
  if (!isRecord(value)) {
    return false;
  }
  return SIGNAL_TOPICS.every((topic) => isSignalDataValid(topic, value[topic]));
}

/** 校验任意值是否为合法的桌面全量状态快照。 */
export function isStateSnapshot(value: unknown): value is StateSnapshot {
  if (!isRecord(value)) {
    return false;
  }
  const hasWidgets = Array.isArray(value.widgets) && value.widgets.every(isWidgetInstance);
  const hasArchived =
    Array.isArray(value.archivedWidgets) && value.archivedWidgets.every(isWidgetInstance);
  return (
    isGridConfig(value.grid) &&
    isOneOf(value.windowMode, WINDOW_MODES) &&
    isThemeState(value.theme) &&
    isPlannerStatusPayload(value.plannerStatus) &&
    hasWidgets &&
    hasArchived &&
    isSignalsMap(value.signals) &&
    isNonNegativeInt(value.generatedAt)
  );
}

/** 在入站边界解析并校验原生推送的强类型事件封包。 */
export function parseBridgeEvent(value: unknown): KnownBridgeEvent | null {
  if (
    !isRecord(value) ||
    value.kind !== BRIDGE_ENVELOPE_KINDS.EVENT ||
    !isNonNegativeInt(value.ts)
  ) {
    return null;
  }
  const ts = value.ts;
  switch (value.topic) {
    case BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT:
      return isStateSnapshot(value.payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, payload: value.payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED:
      return isSignalUpdatedPayload(value.payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, payload: value.payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.PLANNER_STATUS:
      return isPlannerStatusPayload(value.payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.PLANNER_STATUS, payload: value.payload, ts }
        : null;
    case BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED:
      return isWindowModeChangedPayload(value.payload)
        ? {
            kind: "event",
            topic: BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED,
            payload: value.payload,
            ts,
          }
        : null;
    case BRIDGE_EVENT_TOPICS.THEME_UPDATED:
      return isThemeState(value.payload)
        ? { kind: "event", topic: BRIDGE_EVENT_TOPICS.THEME_UPDATED, payload: value.payload, ts }
        : null;
    default:
      return null;
  }
}

/** 校验空结果对象结构。 */
function isEmptyObject(value: unknown): value is EmptyObject {
  return isRecord(value);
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

/** 每个 RPC 方法对应的入站结果校验守卫映射表。 */
type MethodResultValidatorMap = {
  [K in BridgeMethodName]: (value: unknown) => value is BridgeMethodMap[K]["result"];
};

const METHOD_RESULT_VALIDATORS: MethodResultValidatorMap = {
  [BRIDGE_METHODS.CANVAS_READY]: isStateSnapshot,
  [BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS]: isEmptyObject,
  [BRIDGE_METHODS.CANVAS_DISMISS_HUD]: isEmptyObject,
  [BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT]: isWidgetIdSnapshotResult,
  [BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]: isWidgetResult,
  [BRIDGE_METHODS.WIDGET_SET_LOCKED]: isWidgetResult,
  [BRIDGE_METHODS.WIDGET_UPDATE_STATE]: isWidgetStateResult,
  [BRIDGE_METHODS.WIDGET_ARCHIVE]: isSnapshotResult,
  [BRIDGE_METHODS.WIDGET_RESTORE]: isWidgetIdSnapshotResult,
  [BRIDGE_METHODS.WIDGET_DELETE]: isSnapshotResult,
  [BRIDGE_METHODS.SIGNAL_REFRESH]: isSignalRefreshResult,
  [BRIDGE_METHODS.ACTION_INVOKE]: isActionInvokeResult,
};

/** 依据目标 RPC 方法名在边界校验并返回强类型结果对象。 */
export function validateMethodResult<M extends BridgeMethodName>(
  method: M,
  result: unknown,
): BridgeMethodMap[M]["result"] | null {
  const validator = METHOD_RESULT_VALIDATORS[method];
  return validator(result) ? result : null;
}

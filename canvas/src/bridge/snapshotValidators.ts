// 校验安全动作、热区几何、主题状态、网格配置、小组件实例与六大只读信号数据结构。
import { isWidgetAppearance } from "./appearanceValidators";
import {
  ACTION_TYPES,
  APPEARANCES,
  BRIDGE_CONSTANTS,
  HIT_REGION_GLASS_STYLES,
  PLANNER_STATES,
  SCHEMA_SPEC_CONSTANTS,
  SCHEMA_WIDGET_TEMPLATES,
  SIGNAL_TOPICS,
  WALLPAPER_TONES,
  WIDGET_CAPABILITIES_KEYS,
  WIDGET_SIZE_HINTS,
  WIDGET_SOURCES,
  WIDGET_STATUSES,
  WINDOW_MODES,
} from "./constants";
import {
  isPluginId,
  isPluginSignalsMap,
  isRustPluginSummary,
  isRustToolchainStatus,
  isUniquePluginCommandArray,
  isUniquePluginTopicArray,
} from "./pluginValidators";
import type {
  ActionType,
  GridConfig,
  GridRect,
  HitRegion,
  PlannerStatusPayload,
  SafeAction,
  SandboxMetadata,
  SchemaSpec,
  SignalTopic,
  SignalUpdatedPayload,
  SignalsMap,
  StateSnapshot,
  ThemeState,
  WidgetCapabilities,
  WidgetInstance,
  WindowModeChangedPayload,
} from "./types";
import {
  hasOnlyAllowedKeys,
  isBoundedString,
  isFiniteNumber,
  isHexColor,
  isNonEmptyString,
  isNonNegativeInt,
  isNumberInRange,
  isOneOf,
  isRecord,
} from "./validatorPrimitives";

export { isFiniteNumber, isHexColor, isNonEmptyString, isNonNegativeInt, isOneOf, isRecord };

/** 校验任意值是否为合法的只读信号主题。 */
export function isSignalTopic(value: unknown): value is SignalTopic {
  return isOneOf(value, SIGNAL_TOPICS);
}

/** 校验任意值是否为合法的白名单安全原生动作类型名称。 */
export function isActionType(value: unknown): value is ActionType {
  return isOneOf(value, ACTION_TYPES);
}

/** 校验任意值是否为元素全部属于给定枚举白名单且无重复项的数组。 */
function isUniqueAllowedArray<T extends string>(
  value: unknown,
  allowed: readonly T[],
): value is T[] {
  if (!Array.isArray(value)) {
    return false;
  }
  const seen = new Set<T>();
  for (const item of value) {
    if (!isOneOf(item, allowed) || seen.has(item)) {
      return false;
    }
    seen.add(item);
  }
  return true;
}

/** 校验任意值是否为符合 capabilities.schema.json 契约的小组件能力清单对象。 */
export function isWidgetCapabilities(value: unknown): value is WidgetCapabilities {
  if (!isRecord(value) || !hasOnlyAllowedKeys(value, WIDGET_CAPABILITIES_KEYS)) {
    return false;
  }
  const hasValidPluginSubs =
    value.pluginSubscriptions === undefined ||
    isUniquePluginTopicArray(value.pluginSubscriptions, false);
  const hasValidPluginCommands =
    value.pluginCommands === undefined || isUniquePluginCommandArray(value.pluginCommands);
  return (
    isUniqueAllowedArray(value.subscriptions, SIGNAL_TOPICS) &&
    isUniqueAllowedArray(value.actions, ACTION_TYPES) &&
    typeof value.storage === "boolean" &&
    hasValidPluginSubs &&
    hasValidPluginCommands
  );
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
      return isBoundedString(value.text, BRIDGE_CONSTANTS.MAX_COPY_TEXT_LENGTH);
    default:
      return false;
  }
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
  const hasId = value.id === undefined || isBoundedString(value.id, BRIDGE_CONSTANTS.MAX_ID_LENGTH);
  const hasRadius =
    value.cornerRadius === undefined ||
    isNumberInRange(value.cornerRadius, 0, BRIDGE_CONSTANTS.MAX_CORNER_RADIUS_PX);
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
  return (
    isOneOf(value.appearance, APPEARANCES) &&
    isHexColor(value.accentColor) &&
    isOneOf(value.wallpaperTone, WALLPAPER_TONES) &&
    isNumberInRange(value.wallpaperLuminance, 0, 1) &&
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

/** 校验任意值是否为合法的 Schema 声明式组件规格对象。 */
function isSchemaSpec(value: unknown): value is SchemaSpec {
  if (
    !isRecord(value) ||
    value.schemaVersion !== SCHEMA_SPEC_CONSTANTS.SCHEMA_VERSION ||
    !isOneOf(value.template, SCHEMA_WIDGET_TEMPLATES)
  ) {
    return false;
  }
  if (value.template === SCHEMA_SPEC_CONSTANTS.BLOCKS_TEMPLATE) {
    return isRecord(value.root);
  }
  return isRecord(value.config);
}

/** 校验任意值是否为合法的隔离沙箱微组件包元数据对象。 */
function isSandboxMetadata(value: unknown): value is SandboxMetadata {
  return (
    isRecord(value) &&
    value.bundleVersion === BRIDGE_CONSTANTS.SANDBOX_BUNDLE_VERSION &&
    isNonEmptyString(value.html) &&
    value.cspProfile === BRIDGE_CONSTANTS.SANDBOX_CSP_PROFILE &&
    isNonNegativeInt(value.auditedAt) &&
    typeof value.contentHash === "string" &&
    BRIDGE_CONSTANTS.SHA256_HEX_PATTERN.test(value.contentHash)
  );
}

/** 校验小组件实例共享的身份、状态、能力、外观与时间戳基础字段。 */
function hasValidWidgetCoreFields(value: Record<string, unknown>): boolean {
  const hasValidPrompt =
    value.userPrompt === null ||
    (typeof value.userPrompt === "string" &&
      value.userPrompt.length <= BRIDGE_CONSTANTS.MAX_PROMPT_LENGTH);
  const hasValidPluginId =
    value.pluginId === undefined || value.pluginId === null || isPluginId(value.pluginId);
  const hasValidAppearance =
    value.appearance === undefined ||
    value.appearance === null ||
    isWidgetAppearance(value.appearance);
  const hasValidTimestamps =
    isNonNegativeInt(value.createdAt) &&
    isNonNegativeInt(value.updatedAt) &&
    isNonNegativeInt(value.lastInteractedAt);
  const hasValidMeta =
    isBoundedString(value.id, BRIDGE_CONSTANTS.MAX_ID_LENGTH) &&
    isBoundedString(value.title, BRIDGE_CONSTANTS.MAX_WIDGET_TITLE_LENGTH) &&
    isOneOf(value.source, WIDGET_SOURCES) &&
    isOneOf(value.status, WIDGET_STATUSES) &&
    typeof value.locked === "boolean" &&
    isOneOf(value.sizeHint, WIDGET_SIZE_HINTS) &&
    isNumberInRange(
      value.priorityScore,
      SCHEMA_SPEC_CONSTANTS.MIN_PRIORITY_SCORE,
      SCHEMA_SPEC_CONSTANTS.MAX_PRIORITY_SCORE,
    );
  return (
    hasValidMeta &&
    hasValidPrompt &&
    hasValidPluginId &&
    isWidgetCapabilities(value.capabilities) &&
    isRecord(value.state) &&
    hasValidAppearance &&
    isNonNegativeInt(value.version) &&
    value.version >= SCHEMA_SPEC_CONSTANTS.MIN_WIDGET_VERSION &&
    hasValidTimestamps
  );
}

/** 校验任意值是否为合法的小组件实例结构，向后兼容省略 pluginId 与 pluginSubscriptions 的旧实例。 */
export function isWidgetInstance(value: unknown): value is WidgetInstance {
  if (!isRecord(value) || !isGridRect(value.grid) || !hasValidWidgetCoreFields(value)) {
    return false;
  }
  if (value.renderMode === "schema") {
    return value.sandbox === undefined && isSchemaSpec(value.spec);
  }
  if (value.renderMode === "sandbox") {
    return value.spec === undefined && isSandboxMetadata(value.sandbox);
  }
  return false;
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

/** 校验任意值是否为合法的规划器进度事件载荷。 */
export function isPlannerStatusPayload(
  value: unknown,
  isErrorCode: (candidate: unknown) => boolean,
): value is PlannerStatusPayload {
  if (!isRecord(value) || !isOneOf(value.state, PLANNER_STATES)) {
    return false;
  }
  const validError = value.errorCode === null || isErrorCode(value.errorCode);
  const validRequest = value.requestId === null || typeof value.requestId === "string";
  const validTarget = value.targetWidgetId === null || typeof value.targetWidgetId === "string";
  const validMessage = value.message === null || typeof value.message === "string";
  return validError && validRequest && validTarget && validMessage;
}

/** 校验任意值是否为合法的桌面全量状态快照。 */
export function isStateSnapshotWithErrorGuard(
  value: unknown,
  isErrorCode: (candidate: unknown) => boolean,
): value is StateSnapshot {
  if (!isRecord(value)) {
    return false;
  }
  const hasWidgets = Array.isArray(value.widgets) && value.widgets.every(isWidgetInstance);
  const hasArchived =
    Array.isArray(value.archivedWidgets) && value.archivedWidgets.every(isWidgetInstance);
  const hasPlugins = Array.isArray(value.plugins) && value.plugins.every(isRustPluginSummary);
  return (
    isGridConfig(value.grid) &&
    isOneOf(value.windowMode, WINDOW_MODES) &&
    isThemeState(value.theme) &&
    isPlannerStatusPayload(value.plannerStatus, isErrorCode) &&
    hasWidgets &&
    hasArchived &&
    isSignalsMap(value.signals) &&
    hasPlugins &&
    isPluginSignalsMap(value.pluginSignals) &&
    isRustToolchainStatus(value.rustToolchain) &&
    isNonNegativeInt(value.generatedAt)
  );
}

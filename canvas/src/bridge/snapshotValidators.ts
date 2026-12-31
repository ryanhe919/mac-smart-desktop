// 校验安全动作、热区几何、主题状态、网格配置、小组件实例与六大只读信号数据结构。
import { isWidgetAppearance } from "./appearanceValidators";
import {
  APPEARANCES,
  BRIDGE_CONSTANTS,
  HIT_REGION_GLASS_STYLES,
  PLANNER_STATES,
  SIGNAL_TOPICS,
  WALLPAPER_TONES,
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
  GridConfig,
  GridRect,
  HitRegion,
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
export function isNonEmptyString(value: unknown): value is string {
  return typeof value === "string" && value.length > 0;
}

/** 校验任意值是否为有限数字。 */
export function isFiniteNumber(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

/** 校验任意值是否为非负整数。 */
export function isNonNegativeInt(value: unknown): value is number {
  return typeof value === "number" && Number.isInteger(value) && value >= 0;
}

/** 校验任意值是否属于给定字符串字面量白名单。 */
export function isOneOf<T extends string>(value: unknown, allowed: readonly T[]): value is T {
  return typeof value === "string" && allowed.some((item) => item === value);
}

/** 校验任意值是否为合法的只读信号主题。 */
export function isSignalTopic(value: unknown): value is SignalTopic {
  return isOneOf(value, SIGNAL_TOPICS);
}

/** 校验任意值是否为合法的 6 位十六进制 sRGB 颜色字符串。 */
export function isHexColor(value: unknown): value is string {
  return typeof value === "string" && BRIDGE_CONSTANTS.HEX_COLOR_PATTERN.test(value);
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

/** 校验任意值是否为合法的小组件实例结构，向后兼容省略 pluginId 与 pluginSubscriptions 的旧实例。 */
export function isWidgetInstance(value: unknown): value is WidgetInstance {
  if (!isRecord(value) || !isGridRect(value.grid) || !isRecord(value.capabilities)) {
    return false;
  }
  const hasValidPluginId =
    value.pluginId === undefined || value.pluginId === null || isPluginId(value.pluginId);
  const hasValidPluginSubs =
    value.capabilities.pluginSubscriptions === undefined ||
    isUniquePluginTopicArray(value.capabilities.pluginSubscriptions, false);
  const hasValidPluginCommands =
    value.capabilities.pluginCommands === undefined ||
    isUniquePluginCommandArray(value.capabilities.pluginCommands);
  const hasValidAppearance =
    value.appearance === undefined ||
    value.appearance === null ||
    isWidgetAppearance(value.appearance);
  const hasCore =
    isNonEmptyString(value.id) &&
    isNonEmptyString(value.title) &&
    typeof value.locked === "boolean" &&
    isFiniteNumber(value.priorityScore) &&
    isRecord(value.state) &&
    isNonNegativeInt(value.version) &&
    hasValidPluginId &&
    hasValidPluginSubs &&
    hasValidPluginCommands &&
    hasValidAppearance;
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

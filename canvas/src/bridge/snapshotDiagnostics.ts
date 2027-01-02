// 在校验失败路径定位 StateSnapshot、小组件实例、主题、规划器状态与本地信号中的首个不合规字段。
import { diagnoseWidgetAppearance } from "./appearanceDiagnostics";
import {
  ACTION_TYPES,
  APPEARANCES,
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_CODES,
  DIAGNOSTIC_LABELS,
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
  checkArrayItems,
  checkBoolean,
  checkBoundedString,
  checkEnum,
  checkFiniteNumber,
  checkMinInt,
  checkNonEmptyString,
  checkNonNegativeInt,
  checkNullableBoundedString,
  checkNumberInRange,
  checkPattern,
  checkRecord,
  checkStringArray,
  checkUnexpectedKeys,
  checkUniqueEnumArray,
  describeValueType,
  formatFieldPath,
  formatIssue,
  runChecks,
} from "./diagnosticPrimitives";
import {
  diagnosePluginSignalsMap,
  diagnoseRustPluginSummary,
  diagnoseRustToolchainStatus,
} from "./pluginDiagnostics";
import { isGridRect, isSignalTopic } from "./snapshotValidators";
import type { SignalTopic } from "./types";
import { isRecord } from "./validatorPrimitives";

/** 诊断小组件能力声明中的订阅、动作、存储与插件白名单字段。 */
function diagnoseWidgetCapabilities(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkUnexpectedKeys(value, WIDGET_CAPABILITIES_KEYS, path),
    () => checkUniqueEnumArray(value.subscriptions, SIGNAL_TOPICS, p("subscriptions")),
    () => checkUniqueEnumArray(value.actions, ACTION_TYPES, p("actions")),
    () => checkBoolean(value.storage, p("storage")),
    () =>
      value.pluginSubscriptions === undefined
        ? null
        : checkStringArray(value.pluginSubscriptions, p("pluginSubscriptions"), {
            requireNonEmpty: false,
            requireUnique: true,
            pattern: BRIDGE_CONSTANTS.PLUGIN_SIGNAL_TOPIC_PATTERN,
            patternLabel: DIAGNOSTIC_LABELS.PLUGIN_SIGNAL_TOPIC,
          }),
    () =>
      value.pluginCommands === undefined
        ? null
        : checkStringArray(value.pluginCommands, p("pluginCommands"), {
            requireNonEmpty: false,
            requireUnique: true,
            pattern: BRIDGE_CONSTANTS.PLUGIN_COMMAND_NAME_PATTERN,
            patternLabel: DIAGNOSTIC_LABELS.PLUGIN_COMMAND_NAME,
          }),
  ]);
}

/** 诊断沙箱渲染模式小组件的专属安全包字段。 */
function diagnoseSandboxPayload(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () =>
      value.bundleVersion === BRIDGE_CONSTANTS.SANDBOX_BUNDLE_VERSION
        ? null
        : formatIssue(
            p("bundleVersion"),
            `${DIAGNOSTIC_LABELS.INVALID_VALUE} "${String(value.bundleVersion)}"`,
          ),
    () => checkNonEmptyString(value.html, p("html")),
    () =>
      value.cspProfile === BRIDGE_CONSTANTS.SANDBOX_CSP_PROFILE
        ? null
        : formatIssue(
            p("cspProfile"),
            `${DIAGNOSTIC_LABELS.INVALID_VALUE} "${String(value.cspProfile)}"`,
          ),
    () => checkNonNegativeInt(value.auditedAt, p("auditedAt")),
    () =>
      checkPattern(
        value.contentHash,
        BRIDGE_CONSTANTS.SHA256_HEX_PATTERN,
        DIAGNOSTIC_LABELS.SHA256_HEX,
        p("contentHash"),
      ),
  ]);
}

/** 诊断 Schema 声明式组件规格对象中的版本、模板与根配置载荷。 */
function diagnoseSchemaSpec(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () =>
      value.schemaVersion === SCHEMA_SPEC_CONSTANTS.SCHEMA_VERSION
        ? null
        : formatIssue(
            p("schemaVersion"),
            `${DIAGNOSTIC_LABELS.INVALID_VALUE} "${String(value.schemaVersion)}"`,
          ),
    () => checkEnum(value.template, SCHEMA_WIDGET_TEMPLATES, p("template")),
    () =>
      value.template === SCHEMA_SPEC_CONSTANTS.BLOCKS_TEMPLATE
        ? checkRecord(value.root, p("root"))
        : checkRecord(value.config, p("config")),
  ]);
}

/** 诊断小组件按 renderMode 分流的 schema 或 sandbox 专属字段。 */
function diagnoseWidgetRenderPayload(value: Record<string, unknown>, path: string): string | null {
  const p = (field: string): string => formatFieldPath(path, field);
  if (value.renderMode === "schema") {
    return runChecks([
      () =>
        value.sandbox === undefined
          ? null
          : formatIssue(p("sandbox"), DIAGNOSTIC_LABELS.MUTUALLY_EXCLUSIVE_SANDBOX),
      () => diagnoseSchemaSpec(value.spec, p("spec")),
    ]);
  }
  if (value.renderMode === "sandbox") {
    return runChecks([
      () =>
        value.spec === undefined
          ? null
          : formatIssue(p("spec"), DIAGNOSTIC_LABELS.MUTUALLY_EXCLUSIVE_SPEC),
      () => diagnoseSandboxPayload(value.sandbox, p("sandbox")),
    ]);
  }
  return formatIssue(
    p("renderMode"),
    `${DIAGNOSTIC_LABELS.INVALID_VALUE} "${String(value.renderMode)}"`,
  );
}

/** 诊断小组件实例的身份、来源、生命周期、尺寸档位、优先级与需求描述字段。 */
function diagnoseWidgetMetaFields(value: Record<string, unknown>, path: string): string | null {
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkBoundedString(value.id, BRIDGE_CONSTANTS.MAX_ID_LENGTH, p("id")),
    () => checkBoundedString(value.title, BRIDGE_CONSTANTS.MAX_WIDGET_TITLE_LENGTH, p("title")),
    () => checkEnum(value.source, WIDGET_SOURCES, p("source")),
    () => checkEnum(value.status, WIDGET_STATUSES, p("status")),
    () => checkBoolean(value.locked, p("locked")),
    () => checkEnum(value.sizeHint, WIDGET_SIZE_HINTS, p("sizeHint")),
    () =>
      checkNumberInRange(
        value.priorityScore,
        SCHEMA_SPEC_CONSTANTS.MIN_PRIORITY_SCORE,
        SCHEMA_SPEC_CONSTANTS.MAX_PRIORITY_SCORE,
        p("priorityScore"),
      ),
    () =>
      checkNullableBoundedString(
        value.userPrompt,
        BRIDGE_CONSTANTS.MAX_PROMPT_LENGTH,
        p("userPrompt"),
        true,
      ),
  ]);
}

/** 诊断小组件实例的乐观锁版本号与创建、更新及最近交互时间戳字段。 */
function diagnoseWidgetVersionAndTimestamps(
  value: Record<string, unknown>,
  path: string,
): string | null {
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkMinInt(value.version, SCHEMA_SPEC_CONSTANTS.MIN_WIDGET_VERSION, p("version")),
    () => checkNonNegativeInt(value.createdAt, p("createdAt")),
    () => checkNonNegativeInt(value.updatedAt, p("updatedAt")),
    () => checkNonNegativeInt(value.lastInteractedAt, p("lastInteractedAt")),
  ]);
}

/** 诊断单个小组件实例中的核心元数据、网格、能力声明与渲染载荷字段。 */
export function diagnoseWidgetInstance(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => (isGridRect(value.grid) ? null : formatIssue(p("grid"), DIAGNOSTIC_LABELS.INVALID_RECT)),
    () => diagnoseWidgetCapabilities(value.capabilities, p("capabilities")),
    () => diagnoseWidgetMetaFields(value, path),
    () => checkRecord(value.state, p("state")),
    () => diagnoseWidgetVersionAndTimestamps(value, path),
    () =>
      value.pluginId === undefined || value.pluginId === null
        ? null
        : checkPattern(
            value.pluginId,
            BRIDGE_CONSTANTS.PLUGIN_ID_PATTERN,
            DIAGNOSTIC_LABELS.PLUGIN_ID,
            p("pluginId"),
          ),
    () =>
      value.appearance === undefined || value.appearance === null
        ? null
        : diagnoseWidgetAppearance(value.appearance, p("appearance")),
    () => diagnoseWidgetRenderPayload(value, path),
  ]);
}

/** 诊断画布网格配置对象中的首个不合规字段。 */
export function diagnoseGridConfig(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkNonNegativeInt(value.columns, p("columns")),
    () => checkNonNegativeInt(value.rows, p("rows")),
    () => checkNonNegativeInt(value.cellGapPx, p("cellGapPx")),
    () => checkNonNegativeInt(value.safePaddingPx, p("safePaddingPx")),
    () => {
      const ratioPath = p("maxCoverageRatio");
      if (typeof value.maxCoverageRatio !== "number" || !Number.isFinite(value.maxCoverageRatio)) {
        return checkFiniteNumber(value.maxCoverageRatio, ratioPath);
      }
      if (value.maxCoverageRatio <= 0 || value.maxCoverageRatio > 1) {
        return formatIssue(
          ratioPath,
          `${DIAGNOSTIC_LABELS.OUT_OF_RANGE} (${value.maxCoverageRatio}, expected (0..1])`,
        );
      }
      return null;
    },
  ]);
}

/** 诊断原生 ThemeState 主题与无障碍状态载荷中的首个不合规字段。 */
export function diagnoseThemeState(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkEnum(value.appearance, APPEARANCES, p("appearance")),
    () =>
      checkPattern(
        value.accentColor,
        BRIDGE_CONSTANTS.HEX_COLOR_PATTERN,
        DIAGNOSTIC_LABELS.HEX_COLOR,
        p("accentColor"),
      ),
    () => checkEnum(value.wallpaperTone, WALLPAPER_TONES, p("wallpaperTone")),
    () => checkNumberInRange(value.wallpaperLuminance, 0, 1, p("wallpaperLuminance")),
    () => checkBoolean(value.reducedTransparency, p("reducedTransparency")),
    () => checkBoolean(value.reducedMotion, p("reducedMotion")),
  ]);
}

/** 诊断可空字符串字段是否为 null 或字符串类型。 */
function checkNullableString(value: unknown, path: string): string | null {
  if (value === null || typeof value === "string") {
    return null;
  }
  return formatIssue(path, `${DIAGNOSTIC_LABELS.EXPECTED_STRING}, got ${describeValueType(value)}`);
}

/** 诊断规划器进度状态载荷中的首个不合规字段。 */
export function diagnosePlannerStatus(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkEnum(value.state, PLANNER_STATES, p("state")),
    () =>
      value.errorCode === null
        ? null
        : checkEnum(value.errorCode, BRIDGE_ERROR_CODES, p("errorCode")),
    () => checkNullableString(value.requestId, p("requestId")),
    () => checkNullableString(value.targetWidgetId, p("targetWidgetId")),
    () => checkNullableString(value.message, p("message")),
  ]);
}

/** 诊断窗口双态切换事件载荷中的首个不合规字段。 */
export function diagnoseWindowModeChanged(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  return checkEnum(value.mode, WINDOW_MODES, formatFieldPath(path, "mode"));
}

/** 诊断单个只读本地信号主题对应的数据结构。 */
function diagnoseSignalData(topic: SignalTopic, data: unknown, path: string): string | null {
  if (!isRecord(data)) {
    return checkRecord(data, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  if (topic === "context.brief") {
    return runChecks([
      () =>
        typeof data.summary === "string"
          ? null
          : formatIssue(
              p("summary"),
              `${DIAGNOSTIC_LABELS.EXPECTED_STRING}, got ${describeValueType(data.summary)}`,
            ),
      () =>
        Array.isArray(data.workstreams)
          ? null
          : formatIssue(
              p("workstreams"),
              `${DIAGNOSTIC_LABELS.EXPECTED_ARRAY}, got ${describeValueType(data.workstreams)}`,
            ),
      () => checkNonNegativeInt(data.generatedAt, p("generatedAt")),
    ]);
  }
  if (topic === "system.time") {
    return runChecks([
      () => checkNonNegativeInt(data.now, p("now")),
      () => checkNonEmptyString(data.timezone, p("timezone")),
      () => checkNonEmptyString(data.isoDate, p("isoDate")),
    ]);
  }
  return runChecks([
    () =>
      Array.isArray(data.items)
        ? null
        : formatIssue(
            p("items"),
            `${DIAGNOSTIC_LABELS.EXPECTED_ARRAY}, got ${describeValueType(data.items)}`,
          ),
    () => checkNonNegativeInt(data.updatedAt, p("updatedAt")),
  ]);
}

/** 诊断 signal.updated 增量事件载荷中的首个不合规字段。 */
export function diagnoseSignalUpdatedPayload(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  if (!isSignalTopic(value.signal)) {
    return checkEnum(value.signal, SIGNAL_TOPICS, formatFieldPath(path, "signal"));
  }
  return diagnoseSignalData(value.signal, value.data, formatFieldPath(path, "data"));
}

/** 诊断 6 项只读本地信号映射表中的首个不合规主题或字段。 */
function diagnoseSignalsMap(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  return runChecks(
    SIGNAL_TOPICS.map(
      (topic) => () => diagnoseSignalData(topic, value[topic], formatFieldPath(path, topic)),
    ),
  );
}

/** 诊断桌面全量状态快照 StateSnapshot 中的首个不合规字段。 */
export function diagnoseStateSnapshot(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => diagnoseGridConfig(value.grid, p("grid")),
    () => checkEnum(value.windowMode, WINDOW_MODES, p("windowMode")),
    () => diagnoseThemeState(value.theme, p("theme")),
    () => diagnosePlannerStatus(value.plannerStatus, p("plannerStatus")),
    () => checkArrayItems(value.widgets, p("widgets"), null, diagnoseWidgetInstance, true),
    () =>
      checkArrayItems(
        value.archivedWidgets,
        p("archivedWidgets"),
        null,
        diagnoseWidgetInstance,
        true,
      ),
    () => diagnoseSignalsMap(value.signals, p("signals")),
    () => checkArrayItems(value.plugins, p("plugins"), null, diagnoseRustPluginSummary, true),
    () => diagnosePluginSignalsMap(value.pluginSignals, p("pluginSignals")),
    () => diagnoseRustToolchainStatus(value.rustToolchain, p("rustToolchain")),
    () => checkNonNegativeInt(value.generatedAt, p("generatedAt")),
  ]);
}

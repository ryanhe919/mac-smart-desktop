// 在校验失败路径定位 Rust 插件摘要、工具链状态、插件信号与插件专用 RPC 响应中的首个不合规字段。
import {
  BRIDGE_CONSTANTS,
  DIAGNOSTIC_LABELS,
  PLUGIN_APPROVAL_STATES,
  PLUGIN_BUILD_KINDS,
  PLUGIN_EXECUTION_ENGINES,
  PLUGIN_FIELD_TYPES,
  PLUGIN_PROTOCOL_VERSIONS,
  PLUGIN_RUNTIME_STATUSES,
  PLUGIN_SOURCES,
  RUST_TOOLCHAIN_SOURCES,
} from "./constants";
import {
  checkArrayItems,
  checkBoolean,
  checkBoundedInt,
  checkBoundedString,
  checkEnum,
  checkFiniteNumber,
  checkNonNegativeInt,
  checkNullableBoundedString,
  checkOptionalBoundedString,
  checkPattern,
  checkRecord,
  checkStringArray,
  describeValueType,
  formatFieldPath,
  formatIssue,
  runChecks,
} from "./diagnosticPrimitives";
import { isRecord } from "./validatorPrimitives";

/** 诊断插件声明式字段规格对象中的首个不合规字段。 */
export function diagnosePluginFieldSpec(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkBoundedString(value.key, BRIDGE_CONSTANTS.MAX_PLUGIN_FIELD_KEY_LENGTH, p("key")),
    () =>
      checkBoundedString(value.label, BRIDGE_CONSTANTS.MAX_PLUGIN_FIELD_LABEL_LENGTH, p("label")),
    () => checkEnum(value.type, PLUGIN_FIELD_TYPES, p("type")),
    () => (value.required === undefined ? null : checkBoolean(value.required, p("required"))),
    () => (value.min === undefined ? null : checkFiniteNumber(value.min, p("min"))),
    () => (value.max === undefined ? null : checkFiniteNumber(value.max, p("max"))),
    () =>
      value.options === undefined
        ? null
        : checkStringArray(value.options, p("options"), {
            requireNonEmpty: false,
          }),
    () =>
      checkOptionalBoundedString(
        value.description,
        BRIDGE_CONSTANTS.MAX_PLUGIN_FIELD_DESC_LENGTH,
        p("description"),
        false,
        true,
      ),
  ]);
}

/** 诊断插件双向命令规格对象中的首个不合规字段。 */
export function diagnosePluginCommandSpec(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () =>
      checkPattern(
        value.name,
        BRIDGE_CONSTANTS.PLUGIN_COMMAND_NAME_PATTERN,
        DIAGNOSTIC_LABELS.PLUGIN_COMMAND_NAME,
        p("name"),
      ),
    () =>
      checkBoundedString(value.label, BRIDGE_CONSTANTS.MAX_PLUGIN_FIELD_LABEL_LENGTH, p("label")),
    () =>
      checkOptionalBoundedString(
        value.description,
        BRIDGE_CONSTANTS.MAX_PLUGIN_FIELD_DESC_LENGTH,
        p("description"),
        false,
        true,
      ),
    () => (value.mutating === undefined ? null : checkBoolean(value.mutating, p("mutating"))),
    () =>
      value.paramsSchema === undefined
        ? null
        : checkArrayItems(value.paramsSchema, p("paramsSchema"), null, diagnosePluginFieldSpec),
    () =>
      value.timeoutMs === undefined
        ? null
        : checkBoundedInt(
            value.timeoutMs,
            BRIDGE_CONSTANTS.PLUGIN_COMMAND_MIN_TIMEOUT_MS,
            BRIDGE_CONSTANTS.PLUGIN_COMMAND_MAX_TIMEOUT_MS,
            p("timeoutMs"),
          ),
  ]);
}

/** 诊断 Rust 插件权限清单对象中的首个不合规字段。 */
export function diagnosePluginPermissions(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkBoolean(value.readSystemMetrics, p("readSystemMetrics")),
    () =>
      checkStringArray(value.readFilesystemPaths, p("readFilesystemPaths"), {
        requireNonEmpty: false,
        requireUnique: true,
        maxItems: BRIDGE_CONSTANTS.MAX_PLUGIN_FS_PATHS,
        maxItemLength: BRIDGE_CONSTANTS.MAX_PLUGIN_PATH_LENGTH,
      }),
    () => checkBoolean(value.networkLocalhost, p("networkLocalhost")),
    () => checkBoolean(value.spawnSubprocess, p("spawnSubprocess")),
  ]);
}

/** 诊断本机 Rust 工具链可执行路径与版本字符串字段。 */
function diagnoseRustToolchainBinaries(
  value: Record<string, unknown>,
  path: string,
): string | null {
  const p = (field: string): string => formatFieldPath(path, field);
  const pathMax = BRIDGE_CONSTANTS.MAX_PLUGIN_PATH_LENGTH;
  const verMax = BRIDGE_CONSTANTS.MAX_ID_LENGTH;
  return runChecks([
    () => checkNullableBoundedString(value.rustcPath, pathMax, p("rustcPath")),
    () => checkNullableBoundedString(value.rustcVersion, verMax, p("rustcVersion")),
    () => checkNullableBoundedString(value.cargoPath, pathMax, p("cargoPath")),
    () => checkNullableBoundedString(value.cargoVersion, verMax, p("cargoVersion")),
  ]);
}

/** 诊断本机 Rust 工具链探测状态对象中的首个不合规字段。 */
export function diagnoseRustToolchainStatus(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () => checkBoolean(value.available, p("available")),
    () => diagnoseRustToolchainBinaries(value, path),
    () =>
      checkBoundedString(
        value.installHint,
        BRIDGE_CONSTANTS.MAX_ASSISTANT_UNDO_REPLY_LENGTH,
        p("installHint"),
      ),
    () => checkNonNegativeInt(value.checkedAt, p("checkedAt")),
    () =>
      value.source === undefined
        ? null
        : checkEnum(value.source, RUST_TOOLCHAIN_SOURCES, p("source")),
    () =>
      checkOptionalBoundedString(
        value.diagnostic,
        BRIDGE_CONSTANTS.MAX_TOOLCHAIN_DIAGNOSTIC_LENGTH,
        p("diagnostic"),
        true,
        true,
      ),
    () =>
      value.wasmTargetAvailable === undefined
        ? null
        : checkBoolean(value.wasmTargetAvailable, p("wasmTargetAvailable")),
  ]);
}

/** 诊断 Rust 插件摘要的身份元数据、来源、主题与权限字段。 */
function diagnosePluginIdentity(value: Record<string, unknown>, path: string): string | null {
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () =>
      checkPattern(
        value.id,
        BRIDGE_CONSTANTS.PLUGIN_ID_PATTERN,
        DIAGNOSTIC_LABELS.PLUGIN_ID,
        p("id"),
      ),
    () => checkBoundedString(value.name, BRIDGE_CONSTANTS.MAX_WIDGET_TITLE_LENGTH, p("name")),
    () =>
      checkBoundedString(
        value.description,
        BRIDGE_CONSTANTS.MAX_ASSISTANT_UNDO_REPLY_LENGTH,
        p("description"),
      ),
    () =>
      checkBoundedString(value.version, BRIDGE_CONSTANTS.MAX_PLUGIN_VERSION_LENGTH, p("version")),
    () => checkEnum(value.buildKind, PLUGIN_BUILD_KINDS, p("buildKind")),
    () => checkEnum(value.source, PLUGIN_SOURCES, p("source")),
    () =>
      checkStringArray(value.topics, p("topics"), {
        requireNonEmpty: true,
        requireUnique: true,
        pattern: BRIDGE_CONSTANTS.PLUGIN_SIGNAL_TOPIC_PATTERN,
        patternLabel: DIAGNOSTIC_LABELS.PLUGIN_SIGNAL_TOPIC,
      }),
    () => diagnosePluginPermissions(value.permissions, p("permissions")),
  ]);
}

/** 诊断 Rust 插件摘要的采样间隔、授权态、运行态、哈希与时间戳字段。 */
function diagnosePluginRuntime(value: Record<string, unknown>, path: string): string | null {
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () =>
      checkBoundedInt(
        value.intervalMs,
        BRIDGE_CONSTANTS.MIN_PLUGIN_INTERVAL_MS,
        BRIDGE_CONSTANTS.MAX_PLUGIN_INTERVAL_MS,
        p("intervalMs"),
      ),
    () => checkEnum(value.approvalState, PLUGIN_APPROVAL_STATES, p("approvalState")),
    () => checkBoolean(value.enabled, p("enabled")),
    () => checkEnum(value.status, PLUGIN_RUNTIME_STATUSES, p("status")),
    () =>
      checkPattern(
        value.sourceHash,
        BRIDGE_CONSTANTS.SHA256_HEX_PATTERN,
        DIAGNOSTIC_LABELS.SHA256_HEX,
        p("sourceHash"),
      ),
    () =>
      checkNullableBoundedString(
        value.sourcePreview,
        BRIDGE_CONSTANTS.MAX_COPY_TEXT_LENGTH,
        p("sourcePreview"),
        true,
      ),
    () =>
      checkNullableBoundedString(
        value.lastError,
        BRIDGE_CONSTANTS.MAX_PLUGIN_ERROR_LENGTH,
        p("lastError"),
        true,
      ),
    () =>
      value.lastSignalAt === null
        ? null
        : checkNonNegativeInt(value.lastSignalAt, p("lastSignalAt")),
    () => checkNonNegativeInt(value.createdAt, p("createdAt")),
    () => checkNonNegativeInt(value.updatedAt, p("updatedAt")),
  ]);
}

/** 诊断可选的插件 samplePayloads 示例载荷字典结构。 */
function diagnoseSamplePayloads(value: unknown, path: string): string | null {
  if (value === undefined || value === null) {
    return null;
  }
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  for (const [key, entry] of Object.entries(value)) {
    const entryIssue = checkRecord(entry, formatFieldPath(path, key));
    if (entryIssue !== null) {
      return entryIssue;
    }
  }
  return null;
}

/** 诊断 Rust 插件摘要中的 v2 协议版本、命令表、配置与执行引擎扩展字段。 */
function diagnosePluginV2Extensions(value: Record<string, unknown>, path: string): string | null {
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () =>
      value.protocolVersion === undefined ||
      PLUGIN_PROTOCOL_VERSIONS.some((ver) => ver === value.protocolVersion)
        ? null
        : formatIssue(
            p("protocolVersion"),
            `${DIAGNOSTIC_LABELS.INVALID_VALUE} "${String(value.protocolVersion)}"`,
          ),
    () =>
      value.commands === undefined
        ? null
        : checkArrayItems(value.commands, p("commands"), null, diagnosePluginCommandSpec),
    () =>
      value.configSchema === undefined
        ? null
        : checkArrayItems(value.configSchema, p("configSchema"), null, diagnosePluginFieldSpec),
    () => (value.config === undefined ? null : checkRecord(value.config, p("config"))),
    () =>
      value.snapshotCount === undefined
        ? null
        : checkBoundedInt(
            value.snapshotCount,
            0,
            BRIDGE_CONSTANTS.PLUGIN_MAX_SNAPSHOT_COUNT,
            p("snapshotCount"),
          ),
    () => diagnoseSamplePayloads(value.samplePayloads, p("samplePayloads")),
    () =>
      value.executionEngine === undefined
        ? null
        : checkEnum(value.executionEngine, PLUGIN_EXECUTION_ENGINES, p("executionEngine")),
  ]);
}

/** 诊断单个 Rust 插件元数据与运行状态摘要对象中的首个不合规字段。 */
export function diagnoseRustPluginSummary(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  return runChecks([
    () => diagnosePluginIdentity(value, path),
    () => diagnosePluginRuntime(value, path),
    () => diagnosePluginV2Extensions(value, path),
  ]);
}

/** 诊断单帧 Rust 插件实时信号数据载荷中的首个不合规字段。 */
export function diagnosePluginSignalData(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  const p = (field: string): string => formatFieldPath(path, field);
  return runChecks([
    () =>
      checkPattern(
        value.topic,
        BRIDGE_CONSTANTS.PLUGIN_SIGNAL_TOPIC_PATTERN,
        DIAGNOSTIC_LABELS.PLUGIN_SIGNAL_TOPIC,
        p("topic"),
      ),
    () => checkRecord(value.data, p("data")),
    () => checkNonNegativeInt(value.ts, p("ts")),
  ]);
}

/** 诊断插件实时信号主题缓存映射表中的首个不合规键或载荷字段。 */
export function diagnosePluginSignalsMap(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  for (const [key, entry] of Object.entries(value)) {
    const entryPath = formatFieldPath(path, key);
    if (!BRIDGE_CONSTANTS.PLUGIN_SIGNAL_TOPIC_PATTERN.test(key)) {
      return formatIssue(entryPath, `invalid ${DIAGNOSTIC_LABELS.PLUGIN_SIGNAL_TOPIC}`);
    }
    const entryIssue = diagnosePluginSignalData(entry, entryPath);
    if (entryIssue !== null) {
      return entryIssue;
    }
  }
  return null;
}

/** 诊断 plugin.stateChanged 事件与 plugin.list RPC 响应载荷中的首个不合规字段。 */
export function diagnosePluginStateChangedPayload(value: unknown, path: string): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, path);
  }
  return runChecks([
    () =>
      checkArrayItems(
        value.plugins,
        formatFieldPath(path, "plugins"),
        null,
        diagnoseRustPluginSummary,
        true,
      ),
    () => diagnoseRustToolchainStatus(value.rustToolchain, formatFieldPath(path, "rustToolchain")),
  ]);
}

/** 诊断 plugin.getLogs RPC 响应中的首个不合规字段。 */
export function diagnosePluginGetLogsResult(value: unknown): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () =>
      checkPattern(
        value.pluginId,
        BRIDGE_CONSTANTS.PLUGIN_ID_PATTERN,
        DIAGNOSTIC_LABELS.PLUGIN_ID,
        "pluginId",
      ),
    () =>
      checkArrayItems(value.lines, "lines", null, (item, itemPath) =>
        typeof item === "string"
          ? null
          : formatIssue(
              itemPath,
              `${DIAGNOSTIC_LABELS.EXPECTED_STRING}, got ${describeValueType(item)}`,
            ),
      ),
    () => checkBoolean(value.truncated, "truncated"),
  ]);
}

/** 诊断 plugin.invokeCommand RPC 响应中的首个不合规字段。 */
export function diagnosePluginInvokeCommandResult(value: unknown): string | null {
  if (!isRecord(value)) {
    return checkRecord(value, "");
  }
  return runChecks([
    () =>
      checkPattern(
        value.pluginId,
        BRIDGE_CONSTANTS.PLUGIN_ID_PATTERN,
        DIAGNOSTIC_LABELS.PLUGIN_ID,
        "pluginId",
      ),
    () =>
      checkPattern(
        value.command,
        BRIDGE_CONSTANTS.PLUGIN_COMMAND_NAME_PATTERN,
        DIAGNOSTIC_LABELS.PLUGIN_COMMAND_NAME,
        "command",
      ),
    () => checkRecord(value.data, "data"),
    () => checkNonNegativeInt(value.durationMs, "durationMs"),
  ]);
}

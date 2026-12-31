// 在 Bridge 入站唯一信任边界校验 Rust 插件、工具链、插件信号与插件 RPC 返回结构。
import type { SnapshotGuard } from "./assistantValidators";
import {
  BRIDGE_CONSTANTS,
  PLUGIN_APPROVAL_STATES,
  PLUGIN_BUILD_KINDS,
  PLUGIN_EXECUTION_ENGINES,
  PLUGIN_FIELD_TYPES,
  PLUGIN_PROTOCOL_VERSIONS,
  PLUGIN_RUNTIME_STATUSES,
  PLUGIN_SOURCES,
  RUST_TOOLCHAIN_SOURCES,
} from "./constants";
import type {
  PluginApproveResult,
  PluginCommandSpec,
  PluginFieldSpec,
  PluginGetLogsResult,
  PluginInvokeCommandResult,
  PluginListResult,
  PluginPermissions,
  PluginRollbackResult,
  PluginScanLocalResult,
  PluginSetEnabledResult,
  PluginSignalData,
  PluginSignalsMap,
  PluginStateChangedPayload,
  PluginUpdateConfigResult,
  RustPluginSummary,
  RustToolchainSource,
  RustToolchainStatus,
} from "./types";

/** 校验任意值是否为非数组普通对象。 */
function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** 校验任意值是否为指定上限内的非空字符串。 */
function isBoundedString(value: unknown, maxLength: number): value is string {
  return typeof value === "string" && value.length > 0 && value.length <= maxLength;
}

/** 校验任意值是否为可空且满足长度上限的非空字符串。 */
function isNullableBoundedString(value: unknown, maxLength: number): value is string | null {
  return value === null || isBoundedString(value, maxLength);
}

/** 校验任意值是否为非负整数时间戳。 */
function isNonNegativeInt(value: unknown): value is number {
  return typeof value === "number" && Number.isInteger(value) && value >= 0;
}

/** 校验任意值是否属于给定字符串字面量枚举白名单。 */
function isOneOf<T extends string>(value: unknown, allowed: readonly T[]): value is T {
  return typeof value === "string" && allowed.some((item) => item === value);
}

/** 校验任意值是否为满足规范正则的 Rust 插件标识符。 */
export function isPluginId(value: unknown): value is string {
  return typeof value === "string" && BRIDGE_CONSTANTS.PLUGIN_ID_PATTERN.test(value);
}

/** 校验任意值是否为满足 plugin.<id>.<metric> 命名空间的插件信号主题。 */
export function isPluginSignalTopic(value: unknown): value is string {
  return typeof value === "string" && BRIDGE_CONSTANTS.PLUGIN_SIGNAL_TOPIC_PATTERN.test(value);
}

/** 校验任意值是否为满足规范正则的 Rust 插件双向命令名称。 */
export function isPluginCommandName(value: unknown): value is string {
  return typeof value === "string" && BRIDGE_CONSTANTS.PLUGIN_COMMAND_NAME_PATTERN.test(value);
}

/** 校验任意值是否为无重复元素的合法插件双向命令名称数组。 */
export function isUniquePluginCommandArray(value: unknown): value is string[] {
  if (!Array.isArray(value)) {
    return false;
  }
  const seen = new Set<string>();
  for (const item of value) {
    if (!isPluginCommandName(item) || seen.has(item)) {
      return false;
    }
    seen.add(item);
  }
  return true;
}

/** 校验任意值是否为合法的插件声明式字段规格对象。 */
export function isPluginFieldSpec(value: unknown): value is PluginFieldSpec {
  if (!isPlainObject(value)) {
    return false;
  }
  const validRequired = value.required === undefined || typeof value.required === "boolean";
  const validMin =
    value.min === undefined || (typeof value.min === "number" && Number.isFinite(value.min));
  const validMax =
    value.max === undefined || (typeof value.max === "number" && Number.isFinite(value.max));
  const validOptions =
    value.options === undefined ||
    (Array.isArray(value.options) &&
      value.options.every((opt) => typeof opt === "string" && opt.length > 0));
  const validDesc =
    value.description === undefined ||
    (typeof value.description === "string" &&
      value.description.length <= BRIDGE_CONSTANTS.MAX_PLUGIN_FIELD_DESC_LENGTH);
  return (
    isBoundedString(value.key, BRIDGE_CONSTANTS.MAX_PLUGIN_FIELD_KEY_LENGTH) &&
    isBoundedString(value.label, BRIDGE_CONSTANTS.MAX_PLUGIN_FIELD_LABEL_LENGTH) &&
    isOneOf(value.type, PLUGIN_FIELD_TYPES) &&
    validRequired &&
    validMin &&
    validMax &&
    validOptions &&
    validDesc
  );
}

/** 校验任意值是否为合法的 v2 Rust 插件声明式双向命令规格对象。 */
export function isPluginCommandSpec(value: unknown): value is PluginCommandSpec {
  if (!isPlainObject(value)) {
    return false;
  }
  const validDesc =
    value.description === undefined ||
    (typeof value.description === "string" &&
      value.description.length <= BRIDGE_CONSTANTS.MAX_PLUGIN_FIELD_DESC_LENGTH);
  const validMutating = value.mutating === undefined || typeof value.mutating === "boolean";
  const validParams =
    value.paramsSchema === undefined ||
    (Array.isArray(value.paramsSchema) && value.paramsSchema.every(isPluginFieldSpec));
  const validTimeout =
    value.timeoutMs === undefined ||
    (typeof value.timeoutMs === "number" &&
      Number.isInteger(value.timeoutMs) &&
      value.timeoutMs >= BRIDGE_CONSTANTS.PLUGIN_COMMAND_MIN_TIMEOUT_MS &&
      value.timeoutMs <= BRIDGE_CONSTANTS.PLUGIN_COMMAND_MAX_TIMEOUT_MS);
  return (
    isPluginCommandName(value.name) &&
    isBoundedString(value.label, BRIDGE_CONSTANTS.MAX_PLUGIN_FIELD_LABEL_LENGTH) &&
    validDesc &&
    validMutating &&
    validParams &&
    validTimeout
  );
}

/** 校验任意值是否为无重复元素的合法插件信号主题数组。 */
export function isUniquePluginTopicArray(
  value: unknown,
  requireNonEmpty: boolean,
): value is string[] {
  if (!Array.isArray(value) || (requireNonEmpty && value.length === 0)) {
    return false;
  }
  const seen = new Set<string>();
  for (const item of value) {
    if (!isPluginSignalTopic(item) || seen.has(item)) {
      return false;
    }
    seen.add(item);
  }
  return true;
}

/** 校验只读文件系统路径白名单数组元素非空、无重复且不超长度与条目上限。 */
function isUniquePathArray(value: unknown): value is string[] {
  if (!Array.isArray(value) || value.length > BRIDGE_CONSTANTS.MAX_PLUGIN_FS_PATHS) {
    return false;
  }
  const seen = new Set<string>();
  for (const item of value) {
    if (!isBoundedString(item, BRIDGE_CONSTANTS.MAX_PLUGIN_PATH_LENGTH) || seen.has(item)) {
      return false;
    }
    seen.add(item);
  }
  return true;
}

/** 校验任意值是否为合法的 Rust 插件声明权限清单对象。 */
export function isPluginPermissions(value: unknown): value is PluginPermissions {
  if (!isPlainObject(value)) {
    return false;
  }
  return (
    typeof value.readSystemMetrics === "boolean" &&
    isUniquePathArray(value.readFilesystemPaths) &&
    typeof value.networkLocalhost === "boolean" &&
    typeof value.spawnSubprocess === "boolean"
  );
}

/** 校验可选的本机 Rust 工具链解析来源层级枚举字段。 */
function isOptionalRustToolchainSource(value: unknown): value is RustToolchainSource | undefined {
  return value === undefined || isOneOf(value, RUST_TOOLCHAIN_SOURCES);
}

/** 校验可选的本机 Rust 工具链可空诊断信息字段。 */
function isOptionalToolchainDiagnostic(value: unknown): value is string | null | undefined {
  return (
    value === undefined ||
    value === null ||
    (typeof value === "string" && value.length <= BRIDGE_CONSTANTS.MAX_TOOLCHAIN_DIAGNOSTIC_LENGTH)
  );
}

/** 校验任意值是否为合法的本机 Rust 工具链无侵入探测状态对象。 */
export function isRustToolchainStatus(value: unknown): value is RustToolchainStatus {
  if (!isPlainObject(value)) {
    return false;
  }
  return (
    typeof value.available === "boolean" &&
    isNullableBoundedString(value.rustcPath, BRIDGE_CONSTANTS.MAX_PLUGIN_PATH_LENGTH) &&
    isNullableBoundedString(value.rustcVersion, BRIDGE_CONSTANTS.MAX_ID_LENGTH) &&
    isNullableBoundedString(value.cargoPath, BRIDGE_CONSTANTS.MAX_PLUGIN_PATH_LENGTH) &&
    isNullableBoundedString(value.cargoVersion, BRIDGE_CONSTANTS.MAX_ID_LENGTH) &&
    isBoundedString(value.installHint, BRIDGE_CONSTANTS.MAX_ASSISTANT_UNDO_REPLY_LENGTH) &&
    isNonNegativeInt(value.checkedAt) &&
    isOptionalRustToolchainSource(value.source) &&
    isOptionalToolchainDiagnostic(value.diagnostic) &&
    (value.wasmTargetAvailable === undefined || typeof value.wasmTargetAvailable === "boolean")
  );
}

/** 校验 Rust 插件摘要中的身份元数据、构建来源与权限配置字段。 */
function hasValidPluginIdentity(value: Record<string, unknown>): boolean {
  return (
    isPluginId(value.id) &&
    isBoundedString(value.name, BRIDGE_CONSTANTS.MAX_WIDGET_TITLE_LENGTH) &&
    isBoundedString(value.description, BRIDGE_CONSTANTS.MAX_ASSISTANT_UNDO_REPLY_LENGTH) &&
    isBoundedString(value.version, BRIDGE_CONSTANTS.MAX_PLUGIN_VERSION_LENGTH) &&
    isOneOf(value.buildKind, PLUGIN_BUILD_KINDS) &&
    isOneOf(value.source, PLUGIN_SOURCES) &&
    isUniquePluginTopicArray(value.topics, true) &&
    isPluginPermissions(value.permissions)
  );
}

/** 校验 Rust 插件摘要中的采样周期、授权状态、源码哈希与时间戳字段。 */
function hasValidPluginRuntime(value: Record<string, unknown>): boolean {
  const validInterval =
    typeof value.intervalMs === "number" &&
    Number.isInteger(value.intervalMs) &&
    value.intervalMs >= BRIDGE_CONSTANTS.MIN_PLUGIN_INTERVAL_MS &&
    value.intervalMs <= BRIDGE_CONSTANTS.MAX_PLUGIN_INTERVAL_MS;
  const validPreview =
    value.sourcePreview === null ||
    (typeof value.sourcePreview === "string" &&
      value.sourcePreview.length <= BRIDGE_CONSTANTS.MAX_COPY_TEXT_LENGTH);
  const validError =
    value.lastError === null ||
    (typeof value.lastError === "string" &&
      value.lastError.length <= BRIDGE_CONSTANTS.MAX_PLUGIN_ERROR_LENGTH);
  const validLastSignal = value.lastSignalAt === null || isNonNegativeInt(value.lastSignalAt);
  return (
    validInterval &&
    isOneOf(value.approvalState, PLUGIN_APPROVAL_STATES) &&
    typeof value.enabled === "boolean" &&
    isOneOf(value.status, PLUGIN_RUNTIME_STATUSES) &&
    typeof value.sourceHash === "string" &&
    BRIDGE_CONSTANTS.SHA256_HEX_PATTERN.test(value.sourceHash) &&
    validPreview &&
    validError &&
    validLastSignal &&
    isNonNegativeInt(value.createdAt) &&
    isNonNegativeInt(value.updatedAt)
  );
}

/** 校验可选的 samplePayloads 预览载荷字典是否为可空且各项为普通对象。 */
function isOptionalSamplePayloads(value: unknown): boolean {
  if (value === undefined || value === null) {
    return true;
  }
  if (!isPlainObject(value)) {
    return false;
  }
  return Object.values(value).every(isPlainObject);
}

/** 校验 Rust 插件摘要中 v2 可选协议版本、命令表、配置表单、配置值、快照数与示例载荷字段。 */
function hasValidPluginV2Extensions(value: Record<string, unknown>): boolean {
  const validVersion =
    value.protocolVersion === undefined ||
    (typeof value.protocolVersion === "number" &&
      PLUGIN_PROTOCOL_VERSIONS.some((ver) => ver === value.protocolVersion));
  const validCommands =
    value.commands === undefined ||
    (Array.isArray(value.commands) && value.commands.every(isPluginCommandSpec));
  const validSchema =
    value.configSchema === undefined ||
    (Array.isArray(value.configSchema) && value.configSchema.every(isPluginFieldSpec));
  const validConfig = value.config === undefined || isPlainObject(value.config);
  const validSnapshotCount =
    value.snapshotCount === undefined ||
    (isNonNegativeInt(value.snapshotCount) &&
      value.snapshotCount <= BRIDGE_CONSTANTS.PLUGIN_MAX_SNAPSHOT_COUNT);
  const validExecutionEngine =
    value.executionEngine === undefined || isOneOf(value.executionEngine, PLUGIN_EXECUTION_ENGINES);
  return (
    validVersion &&
    validCommands &&
    validSchema &&
    validConfig &&
    validSnapshotCount &&
    isOptionalSamplePayloads(value.samplePayloads) &&
    validExecutionEngine
  );
}

/** 校验任意值是否为合法的 Rust 插件元数据与运行状态摘要对象。 */
export function isRustPluginSummary(value: unknown): value is RustPluginSummary {
  if (!isPlainObject(value)) {
    return false;
  }
  return (
    hasValidPluginIdentity(value) &&
    hasValidPluginRuntime(value) &&
    hasValidPluginV2Extensions(value)
  );
}

/** 校验任意值是否为合法的单帧 Rust 插件实时信号数据载荷。 */
export function isPluginSignalData(value: unknown): value is PluginSignalData {
  if (!isPlainObject(value)) {
    return false;
  }
  return (
    isPluginSignalTopic(value.topic) && isPlainObject(value.data) && isNonNegativeInt(value.ts)
  );
}

/** 校验任意值是否为合法的插件实时信号主题缓存映射表。 */
export function isPluginSignalsMap(value: unknown): value is PluginSignalsMap {
  if (!isPlainObject(value)) {
    return false;
  }
  for (const [key, entry] of Object.entries(value)) {
    if (!isPluginSignalTopic(key) || !isPluginSignalData(entry)) {
      return false;
    }
  }
  return true;
}

/** 校验任意值是否为合法的 plugin.stateChanged 事件载荷。 */
export function isPluginStateChangedPayload(value: unknown): value is PluginStateChangedPayload {
  if (!isPlainObject(value)) {
    return false;
  }
  return (
    Array.isArray(value.plugins) &&
    value.plugins.every(isRustPluginSummary) &&
    isRustToolchainStatus(value.rustToolchain)
  );
}

/** 校验任意值是否为合法的 plugin.list RPC 返回结果。 */
export function isPluginListResult(value: unknown): value is PluginListResult {
  return isPluginStateChangedPayload(value);
}

/** 校验任意值是否为合法的 plugin.approve RPC 返回结果。 */
export function isPluginApproveResult(
  value: unknown,
  isSnapshot: SnapshotGuard,
): value is PluginApproveResult {
  return isPlainObject(value) && isRustPluginSummary(value.plugin) && isSnapshot(value.snapshot);
}

/** 校验任意值是否为合法的 plugin.setEnabled RPC 返回结果。 */
export function isPluginSetEnabledResult(
  value: unknown,
  isSnapshot: SnapshotGuard,
): value is PluginSetEnabledResult {
  return isPlainObject(value) && isRustPluginSummary(value.plugin) && isSnapshot(value.snapshot);
}

/** 校验任意值是否为合法的 plugin.scanLocal RPC 返回结果。 */
export function isPluginScanLocalResult(
  value: unknown,
  isSnapshot: SnapshotGuard,
): value is PluginScanLocalResult {
  return isPlainObject(value) && isSnapshot(value.snapshot) && isPluginStateChangedPayload(value);
}

/** 校验任意值是否为合法的 plugin.invokeCommand RPC 返回结果。 */
export function isPluginInvokeCommandResult(value: unknown): value is PluginInvokeCommandResult {
  return (
    isPlainObject(value) &&
    isPluginId(value.pluginId) &&
    isPluginCommandName(value.command) &&
    isPlainObject(value.data) &&
    isNonNegativeInt(value.durationMs)
  );
}

/** 校验任意值是否为合法的 plugin.updateConfig RPC 返回结果。 */
export function isPluginUpdateConfigResult(
  value: unknown,
  isSnapshot: SnapshotGuard,
): value is PluginUpdateConfigResult {
  return isPlainObject(value) && isRustPluginSummary(value.plugin) && isSnapshot(value.snapshot);
}

/** 校验任意值是否为合法的 plugin.getLogs RPC 返回结果。 */
export function isPluginGetLogsResult(value: unknown): value is PluginGetLogsResult {
  return (
    isPlainObject(value) &&
    isPluginId(value.pluginId) &&
    Array.isArray(value.lines) &&
    value.lines.every((line) => typeof line === "string") &&
    typeof value.truncated === "boolean"
  );
}

/** 校验任意值是否为合法的 plugin.rollback RPC 返回结果。 */
export function isPluginRollbackResult(
  value: unknown,
  isSnapshot: SnapshotGuard,
): value is PluginRollbackResult {
  return isPlainObject(value) && isRustPluginSummary(value.plugin) && isSnapshot(value.snapshot);
}

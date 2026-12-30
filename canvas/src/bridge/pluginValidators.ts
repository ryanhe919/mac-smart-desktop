// 在 Bridge 入站唯一信任边界校验 Rust 插件、工具链、插件信号与插件 RPC 返回结构。
import type { SnapshotGuard } from "./assistantValidators";
import {
  BRIDGE_CONSTANTS,
  PLUGIN_APPROVAL_STATES,
  PLUGIN_BUILD_KINDS,
  PLUGIN_RUNTIME_STATUSES,
  PLUGIN_SOURCES,
} from "./constants";
import type {
  PluginApproveResult,
  PluginListResult,
  PluginPermissions,
  PluginScanLocalResult,
  PluginSetEnabledResult,
  PluginSignalData,
  PluginSignalsMap,
  PluginStateChangedPayload,
  RustPluginSummary,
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
    isNonNegativeInt(value.checkedAt)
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

/** 校验任意值是否为合法的 Rust 插件元数据与运行状态摘要对象。 */
export function isRustPluginSummary(value: unknown): value is RustPluginSummary {
  if (!isPlainObject(value)) {
    return false;
  }
  return hasValidPluginIdentity(value) && hasValidPluginRuntime(value);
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

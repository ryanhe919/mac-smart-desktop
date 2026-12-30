// 定义与 shared/protocol 及 capabilities 契约对齐的 Rust 插件、工具链与实时信号类型。
import type {
  PLUGIN_APPROVAL_STATES,
  PLUGIN_BUILD_KINDS,
  PLUGIN_RUNTIME_STATUSES,
  PLUGIN_SOURCES,
} from "./constants";
import type { StateSnapshot, TimestampMs } from "./widgetTypes";

/** Rust 插件构建形态联合类型。 */
export type PluginBuildKind = (typeof PLUGIN_BUILD_KINDS)[number];

/** Rust 插件来源分类联合类型。 */
export type PluginSource = (typeof PLUGIN_SOURCES)[number];

/** Rust 插件用户安全授权门禁状态联合类型。 */
export type PluginApprovalState = (typeof PLUGIN_APPROVAL_STATES)[number];

/** Rust 插件由宿主管理的运行时生命周期状态联合类型。 */
export type PluginRuntimeStatus = (typeof PLUGIN_RUNTIME_STATUSES)[number];

/** Rust 插件声明并经静态审计核验的本机能力权限清单。 */
export interface PluginPermissions {
  readSystemMetrics: boolean;
  readFilesystemPaths: string[];
  networkLocalhost: boolean;
  spawnSubprocess: boolean;
}

/** 本机 Rust 编译器与 Cargo 工具链的无侵入只读探测状态。 */
export interface RustToolchainStatus {
  available: boolean;
  rustcPath: string | null;
  rustcVersion: string | null;
  cargoPath: string | null;
  cargoVersion: string | null;
  installHint: string;
  checkedAt: TimestampMs;
}

/** 单个已注册 Rust 插件的权威元数据、权限、源码预览与运行状态摘要。 */
export interface RustPluginSummary {
  id: string;
  name: string;
  description: string;
  version: string;
  buildKind: PluginBuildKind;
  source: PluginSource;
  topics: string[];
  permissions: PluginPermissions;
  intervalMs: number;
  approvalState: PluginApprovalState;
  enabled: boolean;
  status: PluginRuntimeStatus;
  sourceHash: string;
  sourcePreview: string | null;
  lastError: string | null;
  lastSignalAt: TimestampMs | null;
  createdAt: TimestampMs;
  updatedAt: TimestampMs;
}

/** 已批准 Rust 插件经 NDJSON 输出并通过宿主信任边界校验的单帧信号数据。 */
export interface PluginSignalData {
  topic: string;
  data: Record<string, unknown>;
  ts: TimestampMs;
}

/** 以原始 PluginSignalTopic 为键的最新 Rust 插件实时信号缓存映射表。 */
export type PluginSignalsMap = Record<string, PluginSignalData>;

/** 原生向画布推送插件列表与工具链状态变更的事件载荷。 */
export interface PluginStateChangedPayload {
  plugins: RustPluginSummary[];
  rustToolchain: RustToolchainStatus;
}

/** plugin.list RPC 返回的插件列表与工具链状态结果载荷。 */
export interface PluginListResult {
  plugins: RustPluginSummary[];
  rustToolchain: RustToolchainStatus;
}

/** plugin.approve RPC 的请求参数结构。 */
export interface PluginApproveParams {
  pluginId: string;
}

/** plugin.approve RPC 返回的批准后插件摘要与最新桌面状态快照。 */
export interface PluginApproveResult {
  plugin: RustPluginSummary;
  snapshot: StateSnapshot;
}

/** plugin.setEnabled RPC 的请求参数结构。 */
export interface PluginSetEnabledParams {
  pluginId: string;
  enabled: boolean;
}

/** plugin.setEnabled RPC 返回的启停后插件摘要与最新桌面状态快照。 */
export interface PluginSetEnabledResult {
  plugin: RustPluginSummary;
  snapshot: StateSnapshot;
}

/** plugin.remove RPC 的请求参数结构。 */
export interface PluginRemoveParams {
  pluginId: string;
}

/** plugin.remove RPC 返回的清理后最新桌面状态快照。 */
export interface PluginRemoveResult {
  snapshot: StateSnapshot;
}

/** plugin.scanLocal RPC 返回的重扫后插件列表、工具链状态与桌面快照。 */
export interface PluginScanLocalResult {
  plugins: RustPluginSummary[];
  rustToolchain: RustToolchainStatus;
  snapshot: StateSnapshot;
}

// 实现 Mock Bridge 的 v2 双向插件命令执行、热更新配置、轮转日志拉取与快照回滚模拟。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  MOCK_PLUGIN_SAMPLE_CONSTANTS,
} from "./constants";
import type { MockPluginEventEmitter } from "./mockPluginOps";
import { requireActiveWidget } from "./mockWidgetOps";
import { BridgeRpcError } from "./nativeBridge";
import type {
  PluginCommandSpec,
  PluginFieldSpec,
  PluginGetLogsParams,
  PluginGetLogsResult,
  PluginInvokeCommandParams,
  PluginInvokeCommandResult,
  PluginRollbackParams,
  PluginRollbackResult,
  PluginSignalData,
  PluginUpdateConfigParams,
  PluginUpdateConfigResult,
  RustPluginSummary,
  StateSnapshot,
  TimestampMs,
} from "./types";

/** 构造 v2 Mock Rust 插件默认声明的双向命令规格列表。 */
export function buildMockPluginCommands(): PluginCommandSpec[] {
  return [
    {
      name: "refresh",
      label: "立即采样",
      description: "触发插件立即采集并返回最新一帧本机遥测指标",
      mutating: false,
      timeoutMs: 3000,
    },
    {
      name: "reset_baseline",
      label: "重置峰值基线",
      description: "清除本次会话记录的 CPU 与温度峰值基线",
      mutating: true,
      timeoutMs: 5000,
    },
  ];
}

/** 构造 v2 Mock Rust 插件默认声明的可视化配置表单规格列表。 */
export function buildMockPluginConfigSchema(): PluginFieldSpec[] {
  return [
    {
      key: "unit",
      label: "温度单位",
      type: "enum",
      defaultValue: "celsius",
      options: ["celsius", "fahrenheit"],
      description: "切换核心温度读数展示单位",
    },
    {
      key: "alertThreshold",
      label: "高负载阈值 (%)",
      type: "integer",
      defaultValue: 80,
      min: 30,
      max: 100,
      description: "CPU 超过此百分比时高亮告警",
    },
    {
      key: "showBattery",
      label: "显示电池读数",
      type: "boolean",
      defaultValue: true,
      description: "是否在底栏展示电池剩余电量",
    },
  ];
}

/** 构造 v2 Mock Rust 插件的默认持久化配置键值对象。 */
export function buildMockPluginDefaultConfig(): Record<string, unknown> {
  return {
    unit: "celsius",
    alertThreshold: 80,
    showBattery: true,
  };
}

/** 构造 v2 Mock Rust 插件按主题索引的已验真模拟预览载荷。 */
export function buildMockSamplePayloads(topic: string): Record<string, Record<string, unknown>> {
  return {
    [topic]: {
      cpuPercent: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_CPU_PERCENT,
      memoryUsedGb: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_MEMORY_USED_GB,
      memoryTotalGb: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_MEMORY_TOTAL_GB,
      batteryPercent: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_BATTERY_PERCENT,
      tempC: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_TEMP_C,
      diskFreeGb: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_DISK_FREE_GB,
    },
  };
}

/** 在快照中定位指定标识的插件并在不存在时抛出 PLUGIN_NOT_FOUND 异常。 */
function requirePluginInSnapshot(snapshot: StateSnapshot, pluginId: string): RustPluginSummary {
  const found = snapshot.plugins.find((item) => item.id === pluginId);
  if (found === undefined) {
    throw new BridgeRpcError("PLUGIN_NOT_FOUND", BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_FOUND);
  }
  return found;
}

/** 构造带插件最新配置标记的模拟实时信号帧并同步写入快照与事件流。 */
function emitUpdatedSignalFrame(
  snapshot: StateSnapshot,
  plugin: RustPluginSummary,
  emit: MockPluginEventEmitter,
  now: TimestampMs,
): PluginSignalData | null {
  const primaryTopic = plugin.topics[0];
  if (primaryTopic === undefined) {
    return null;
  }
  const frame: PluginSignalData = {
    topic: primaryTopic,
    data: {
      cpuPercent: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_CPU_PERCENT,
      memoryUsedGb: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_MEMORY_USED_GB,
      memoryTotalGb: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_MEMORY_TOTAL_GB,
      batteryPercent: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_BATTERY_PERCENT,
      tempC: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_TEMP_C,
      diskFreeGb: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_DISK_FREE_GB,
      configApplied: plugin.config ?? {},
    },
    ts: now,
  };
  snapshot.pluginSignals[primaryTopic] = frame;
  plugin.lastSignalAt = now;
  emit(BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED, frame);
  return frame;
}

/** 处理 Mock 模式下的 plugin.invokeCommand RPC 请求并校验能力白名单与运行状态。 */
export function invokeMockPluginCommand(
  snapshot: StateSnapshot,
  params: PluginInvokeCommandParams,
  emit: MockPluginEventEmitter,
): PluginInvokeCommandResult {
  const widget = requireActiveWidget(snapshot, params.widgetId);
  const pluginId = widget.pluginId;
  if (pluginId === undefined || pluginId === null) {
    throw new BridgeRpcError("PLUGIN_NOT_FOUND", BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_FOUND);
  }
  const allowedCommands = widget.capabilities.pluginCommands ?? [];
  if (!allowedCommands.includes(params.command)) {
    throw new BridgeRpcError("CAPABILITY_DENIED", BRIDGE_ERROR_MESSAGES.PLUGIN_COMMAND_DENIED);
  }
  const plugin = requirePluginInSnapshot(snapshot, pluginId);
  if (plugin.status !== "running") {
    throw new BridgeRpcError("PLUGIN_NOT_RUNNING", BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_RUNNING);
  }
  const now = Date.now();
  const frame = emitUpdatedSignalFrame(snapshot, plugin, emit, now);
  return {
    pluginId: plugin.id,
    command: params.command,
    data: {
      ok: true,
      command: params.command,
      echoParams: params.params ?? {},
      telemetry: frame?.data ?? {},
      executedAt: now,
    },
    durationMs: 14,
  };
}

/** 处理 Mock 模式下的 plugin.updateConfig RPC 请求并热更新插件配置与采样周期。 */
export function updateMockPluginConfig(
  snapshot: StateSnapshot,
  params: PluginUpdateConfigParams,
  emit: MockPluginEventEmitter,
): PluginUpdateConfigResult {
  const plugin = requirePluginInSnapshot(snapshot, params.pluginId);
  const now = Date.now();
  plugin.config = { ...(plugin.config ?? {}), ...params.config };
  if (typeof params.intervalMs === "number" && Number.isInteger(params.intervalMs)) {
    plugin.intervalMs = Math.min(
      BRIDGE_CONSTANTS.MAX_PLUGIN_INTERVAL_MS,
      Math.max(BRIDGE_CONSTANTS.MIN_PLUGIN_INTERVAL_MS, params.intervalMs),
    );
  }
  plugin.updatedAt = now;
  snapshot.generatedAt = now;
  emit(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, {
    plugins: snapshot.plugins,
    rustToolchain: snapshot.rustToolchain,
  });
  if (plugin.status === "running") {
    emitUpdatedSignalFrame(snapshot, plugin, emit, now);
  }
  return {
    plugin: structuredClone(plugin),
    snapshot: structuredClone(snapshot),
  };
}

/** 处理 Mock 模式下的 plugin.getLogs RPC 请求并返回脱敏示例轮转日志行。 */
export function getMockPluginLogs(
  snapshot: StateSnapshot,
  params: PluginGetLogsParams,
): PluginGetLogsResult {
  const plugin = requirePluginInSnapshot(snapshot, params.pluginId);
  const limit = Math.min(
    BRIDGE_CONSTANTS.PLUGIN_MAX_LOG_LIMIT,
    Math.max(1, params.limit ?? BRIDGE_CONSTANTS.PLUGIN_DEFAULT_LOG_LIMIT),
  );
  const baseTime = new Date(plugin.updatedAt).toISOString();
  const allLines = [
    `[${baseTime}] [INFO] plugin=${plugin.id} protocol=v${plugin.protocolVersion ?? 1} interval=${plugin.intervalMs}ms`,
    `[${baseTime}] [INFO] audit=passed sha256=${plugin.sourceHash.slice(0, 12)}`,
    `[${baseTime}] [INFO] status=${plugin.status} topics=${plugin.topics.join(",")}`,
    ...(plugin.lastError !== null ? [`[${baseTime}] [ERROR] ${plugin.lastError}`] : []),
    `[${baseTime}] [INFO] heartbeat ok (sample latency 14ms)`,
  ];
  const truncated = allLines.length > limit;
  const lines = truncated ? allLines.slice(allLines.length - limit) : allLines;
  return {
    pluginId: plugin.id,
    lines,
    truncated,
  };
}

/** 处理 Mock 模式下的 plugin.rollback RPC 请求并恢复至上一个已批准版本快照。 */
export function rollbackMockPlugin(
  snapshot: StateSnapshot,
  params: PluginRollbackParams,
  emit: MockPluginEventEmitter,
): PluginRollbackResult {
  const plugin = requirePluginInSnapshot(snapshot, params.pluginId);
  const currentSnapshots = plugin.snapshotCount ?? 0;
  if (currentSnapshots <= 0) {
    throw new BridgeRpcError(
      "PLUGIN_ROLLBACK_FAILED",
      BRIDGE_ERROR_MESSAGES.PLUGIN_ROLLBACK_FAILED,
    );
  }
  const now = Date.now();
  plugin.snapshotCount = currentSnapshots - 1;
  plugin.config = buildMockPluginDefaultConfig();
  plugin.lastError = null;
  if (plugin.status === "compile_error" || plugin.status === "runtime_error") {
    plugin.approvalState = "approved";
    plugin.enabled = true;
    plugin.status = "running";
  }
  plugin.updatedAt = now;
  snapshot.generatedAt = now;
  emit(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, {
    plugins: snapshot.plugins,
    rustToolchain: snapshot.rustToolchain,
  });
  if (plugin.status === "running") {
    emitUpdatedSignalFrame(snapshot, plugin, emit, now);
  }
  return {
    plugin: structuredClone(plugin),
    snapshot: structuredClone(snapshot),
  };
}

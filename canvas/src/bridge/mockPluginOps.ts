// 实现 Mock Bridge 的 Rust 插件生成、源码预览、五项插件 RPC 处理与实时信号推送模拟。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  MOCK_ASSISTANT_MESSAGES,
  MOCK_PLUGIN_SAMPLE_CONSTANTS,
  MOCK_RUST_PLUGIN_KEYWORDS,
} from "./constants";
import type { MockAssistantOutcome, MockAssistantTurnContext } from "./mockAssistantHandlers";
import {
  buildMockPluginCommands,
  buildMockPluginConfigSchema,
  buildMockPluginDefaultConfig,
  buildMockSamplePayloads,
} from "./mockPluginCommandOps";
import { allocateMockPromptSlot, archiveEvictedWidgets, derivePromptTitle } from "./mockPromptOps";
import { computeDeterministicHex64, escapeHtml } from "./mockPromptTemplates";
import { BridgeRpcError } from "./nativeBridge";
import type {
  BridgeEventMap,
  BridgeEventTopic,
  PluginApproveResult,
  PluginListResult,
  PluginRemoveResult,
  PluginScanLocalResult,
  PluginSetEnabledResult,
  PluginSignalData,
  RustPluginSummary,
  SandboxWidgetInstance,
  StateSnapshot,
  TimestampMs,
} from "./types";

/** Mock 插件事件发射函数签名。 */
export type MockPluginEventEmitter = <T extends BridgeEventTopic>(
  topic: T,
  payload: BridgeEventMap[T],
) => void;

/** 生成 Rust 插件与绑定沙箱小组件后的组合产物结构。 */
export interface MockRustPluginBundle {
  plugin: RustPluginSummary;
  widget: SandboxWidgetInstance;
}

/** 判断用户需求文本是否命中 Rust 或底层系统监控插件生成关键词。 */
export function isMockRustPluginPrompt(prompt: string): boolean {
  const lowered = prompt.toLowerCase();
  return MOCK_RUST_PLUGIN_KEYWORDS.some((keyword) => lowered.includes(keyword));
}

/** 在当前快照中定位指定编号的 Rust 插件并在缺失时抛出 PLUGIN_NOT_FOUND 异常。 */
function requireMockPlugin(snapshot: StateSnapshot, pluginId: string): RustPluginSummary {
  const found = snapshot.plugins.find((item) => item.id === pluginId);
  if (found === undefined) {
    throw new BridgeRpcError("PLUGIN_NOT_FOUND", BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_FOUND);
  }
  return found;
}

/** 构造真实可审阅的零外部依赖 Rust 采集源码预览文本。 */
function buildMockRustPluginSource(pluginId: string, topic: string): string {
  return [
    "use std::thread;",
    "use std::time::{Duration, SystemTime, UNIX_EPOCH};",
    "",
    "fn main() {",
    `    let topic = "${topic}";`,
    `    let plugin = "${pluginId}";`,
    "    loop {",
    "        let ts = SystemTime::now()",
    "            .duration_since(UNIX_EPOCH)",
    "            .map(|d| d.as_millis())",
    "            .unwrap_or(0);",
    "        println!(",
    '            r#"{{"topic":"{}","data":{{"plugin":"{}","cpuPercent":24.6,"memoryUsedGb":18.4,"memoryTotalGb":32,"batteryPercent":86,"tempC":48.2,"diskFreeGb":246}},"ts":{}}}"#,',
    "            topic, plugin, ts",
    "        );",
    "        thread::sleep(Duration::from_millis(2000));",
    "    }",
    "}",
  ].join("\n");
}

/** 构造订阅指定 Rust 插件实时信号主题的 Apple Liquid Glass 沙箱小组件 HTML。 */
function buildMockRustPluginSandboxHtml(title: string, topic: string): string {
  const safeTitle = escapeHtml(title);
  const topicJson = JSON.stringify(topic).replace(/</g, "\\u003c");
  return [
    '<div style="height:100%;display:flex;flex-direction:column;justify-content:space-between;gap:8px;">',
    '<div style="display:flex;align-items:center;justify-content:space-between;gap:6px;min-width:0;">',
    `<span class="sd-truncate" style="font-size:12px;font-weight:600;color:var(--sd-text-primary);">${safeTitle}</span>`,
    '<span class="sd-accent-pill"><span class="sd-status-dot"></span><span>Rust Live</span></span>',
    "</div>",
    '<div class="sd-bento-grid sd-bento-grid--3">',
    '<div class="sd-bento-tile"><div class="sd-sub-label">CPU</div><div id="sd-cpu" class="sd-hero-value sd-mono-tabular" style="font-size:18px;line-height:22px;">--%</div></div>',
    '<div class="sd-bento-tile"><div class="sd-sub-label">内存</div><div id="sd-mem" class="sd-hero-value sd-mono-tabular" style="font-size:18px;line-height:22px;">-- GB</div></div>',
    '<div class="sd-bento-tile"><div class="sd-sub-label">温度</div><div id="sd-temp" class="sd-hero-value sd-mono-tabular" style="font-size:18px;line-height:22px;">--°C</div></div>',
    "</div>",
    '<div style="display:flex;align-items:center;justify-content:space-between;gap:8px;">',
    '<span id="sd-battery" class="sd-sub-label sd-mono-tabular">电池 --%</span>',
    '<span id="sd-disk" class="sd-sub-label sd-mono-tabular">磁盘可用 -- GB</span>',
    "</div>",
    "</div>",
    `<script>(function(){var cpuEl=document.getElementById("sd-cpu");var memEl=document.getElementById("sd-mem");var tempEl=document.getElementById("sd-temp");var batEl=document.getElementById("sd-battery");var diskEl=document.getElementById("sd-disk");if(window.SmartDesktop){window.SmartDesktop.subscribe(${topicJson},function(d){if(!d){return;}if(cpuEl&&typeof d.cpuPercent==="number"){cpuEl.textContent=d.cpuPercent.toFixed(1)+"%";}if(memEl&&typeof d.memoryUsedGb==="number"){memEl.textContent=d.memoryUsedGb.toFixed(1)+" GB";}if(tempEl&&typeof d.tempC==="number"){tempEl.textContent=d.tempC.toFixed(1)+"°C";}if(batEl&&typeof d.batteryPercent==="number"){batEl.textContent="电池 "+d.batteryPercent+"%";}if(diskEl&&typeof d.diskFreeGb==="number"){diskEl.textContent="磁盘可用 "+d.diskFreeGb+" GB";}});}})();</script>`,
  ].join("");
}

/** 构造模拟的本机实时监控指标信号帧数据对象。 */
function buildMockPluginSignalFrame(topic: string, now: TimestampMs): PluginSignalData {
  return {
    topic,
    data: {
      cpuPercent: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_CPU_PERCENT,
      memoryUsedGb: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_MEMORY_USED_GB,
      memoryTotalGb: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_MEMORY_TOTAL_GB,
      batteryPercent: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_BATTERY_PERCENT,
      tempC: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_TEMP_C,
      diskFreeGb: MOCK_PLUGIN_SAMPLE_CONSTANTS.SAMPLE_DISK_FREE_GB,
    },
    ts: now,
  };
}

/** 在 Mock 模式下同步确保工具链探测状态反映可用的示例编译器信息。 */
function ensureMockToolchainAvailable(snapshot: StateSnapshot, now: TimestampMs): void {
  if (snapshot.rustToolchain.available) {
    snapshot.rustToolchain.checkedAt = now;
    if (snapshot.rustToolchain.wasmTargetAvailable === undefined) {
      snapshot.rustToolchain.wasmTargetAvailable = true;
    }
    return;
  }
  snapshot.rustToolchain = {
    available: true,
    rustcPath: MOCK_PLUGIN_SAMPLE_CONSTANTS.MOCK_RUSTC_PATH,
    rustcVersion: MOCK_PLUGIN_SAMPLE_CONSTANTS.MOCK_RUSTC_VERSION,
    cargoPath: MOCK_PLUGIN_SAMPLE_CONSTANTS.MOCK_CARGO_PATH,
    cargoVersion: MOCK_PLUGIN_SAMPLE_CONSTANTS.MOCK_CARGO_VERSION,
    installHint: BRIDGE_CONSTANTS.PLUGIN_INSTALL_HINT,
    checkedAt: now,
    source: MOCK_PLUGIN_SAMPLE_CONSTANTS.MOCK_TOOLCHAIN_SOURCE,
    diagnostic: null,
    wasmTargetAvailable: true,
  };
}

/** 构造待人工授权的 Mock Rust 插件元数据摘要对象。 */
function buildMockRustPluginSummary(
  pluginId: string,
  title: string,
  prompt: string,
  topic: string,
  sourcePreview: string,
  now: TimestampMs,
): RustPluginSummary {
  return {
    id: pluginId,
    name: title,
    description: prompt.slice(0, BRIDGE_CONSTANTS.MAX_ASSISTANT_UNDO_REPLY_LENGTH),
    version: MOCK_PLUGIN_SAMPLE_CONSTANTS.DEFAULT_VERSION,
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: [topic],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: [MOCK_PLUGIN_SAMPLE_CONSTANTS.DEFAULT_FS_PATH],
      networkLocalhost: false,
      spawnSubprocess: true,
    },
    intervalMs: BRIDGE_CONSTANTS.MOCK_PLUGIN_DEFAULT_INTERVAL_MS,
    approvalState: "pending",
    enabled: false,
    status: "pending_approval",
    sourceHash: computeDeterministicHex64(sourcePreview),
    sourcePreview,
    lastError: null,
    lastSignalAt: null,
    createdAt: now,
    updatedAt: now,
    protocolVersion: 2,
    commands: buildMockPluginCommands(),
    configSchema: buildMockPluginConfigSchema(),
    config: buildMockPluginDefaultConfig(),
    snapshotCount: 1,
    samplePayloads: buildMockSamplePayloads(topic),
  };
}

/** 构造绑定指定 Rust 插件标识符与订阅主题的沙箱小组件实例。 */
function buildMockRustPluginWidget(
  widgetId: string,
  pluginId: string,
  title: string,
  prompt: string,
  topic: string,
  grid: SandboxWidgetInstance["grid"],
  now: TimestampMs,
): SandboxWidgetInstance {
  const html = buildMockRustPluginSandboxHtml(title, topic);
  return {
    id: widgetId,
    title,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid,
    priorityScore: BRIDGE_CONSTANTS.MOCK_PROMPT_DEFAULT_PRIORITY,
    userPrompt: prompt,
    pluginId,
    capabilities: {
      subscriptions: [],
      pluginSubscriptions: [topic],
      pluginCommands: ["refresh", "reset_baseline"],
      actions: ["copy_text"],
      storage: false,
    },
    state: {},
    version: 1,
    createdAt: now,
    updatedAt: now,
    lastInteractedAt: now,
    sandbox: {
      bundleVersion: 1,
      html,
      cspProfile: "strict_no_network",
      auditedAt: now,
      contentHash: computeDeterministicHex64(html),
    },
  };
}

/** 为指定需求构造待人工授权的 Rust 插件摘要与绑定沙箱小组件并写入快照。 */
export function createMockRustPluginBundle(
  snapshot: StateSnapshot,
  prompt: string,
  sequence: number,
  now: TimestampMs,
): MockRustPluginBundle {
  ensureMockToolchainAvailable(snapshot, now);
  const allocation = allocateMockPromptSlot(snapshot, "M");
  archiveEvictedWidgets(snapshot, allocation.evictedIds, now);
  const pluginId = `${BRIDGE_CONSTANTS.MOCK_PLUGIN_ID_PREFIX}${sequence}`;
  const topic = `plugin.${pluginId}.${MOCK_PLUGIN_SAMPLE_CONSTANTS.DEFAULT_METRIC_NAME}`;
  const title = derivePromptTitle(prompt, "Rust 系统监控");
  const sourcePreview = buildMockRustPluginSource(pluginId, topic);
  const plugin = buildMockRustPluginSummary(pluginId, title, prompt, topic, sourcePreview, now);
  const widgetId = `${BRIDGE_CONSTANTS.MOCK_PLUGIN_WIDGET_PREFIX}${sequence}`;
  const widget = buildMockRustPluginWidget(
    widgetId,
    pluginId,
    title,
    prompt,
    topic,
    allocation.grid,
    now,
  );
  snapshot.plugins.push(plugin);
  snapshot.widgets.push(widget);
  snapshot.generatedAt = now;
  return { plugin, widget };
}

/** 处理 Mock 模式下的 plugin.list RPC 请求。 */
export function listMockPlugins(snapshot: StateSnapshot): PluginListResult {
  return {
    plugins: structuredClone(snapshot.plugins),
    rustToolchain: structuredClone(snapshot.rustToolchain),
  };
}

/** 向快照写入并派发指定插件所有声明主题的实时模拟信号帧。 */
function pushMockSignalsForPlugin(
  snapshot: StateSnapshot,
  plugin: RustPluginSummary,
  emit: MockPluginEventEmitter,
  now: TimestampMs,
): void {
  for (const topic of plugin.topics) {
    const frame = buildMockPluginSignalFrame(topic, now);
    snapshot.pluginSignals[topic] = frame;
    emit(BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED, frame);
  }
}

/** 处理 Mock 模式下的 plugin.approve RPC 请求并立即切换为运行态推送首帧信号。 */
export function approveMockPlugin(
  snapshot: StateSnapshot,
  pluginId: string,
  emit: MockPluginEventEmitter,
): PluginApproveResult {
  const plugin = requireMockPlugin(snapshot, pluginId);
  const now = Date.now();
  plugin.approvalState = "approved";
  plugin.enabled = true;
  plugin.status = "running";
  plugin.lastError = null;
  plugin.lastSignalAt = now;
  plugin.updatedAt = now;
  snapshot.generatedAt = now;
  emit(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, {
    plugins: snapshot.plugins,
    rustToolchain: snapshot.rustToolchain,
  });
  pushMockSignalsForPlugin(snapshot, plugin, emit, now);
  return {
    plugin: structuredClone(plugin),
    snapshot: structuredClone(snapshot),
  };
}

/** 处理 Mock 模式下的 plugin.setEnabled RPC 请求并同步运行状态与信号推送。 */
export function setMockPluginEnabled(
  snapshot: StateSnapshot,
  pluginId: string,
  enabled: boolean,
  emit: MockPluginEventEmitter,
): PluginSetEnabledResult {
  const plugin = requireMockPlugin(snapshot, pluginId);
  const now = Date.now();
  plugin.enabled = enabled;
  plugin.updatedAt = now;
  if (enabled) {
    plugin.status = plugin.approvalState === "approved" ? "running" : "pending_approval";
    plugin.lastError = null;
    if (plugin.status === "running") {
      plugin.lastSignalAt = now;
    }
  } else {
    plugin.status = "stopped";
  }
  snapshot.generatedAt = now;
  emit(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, {
    plugins: snapshot.plugins,
    rustToolchain: snapshot.rustToolchain,
  });
  if (plugin.status === "running") {
    pushMockSignalsForPlugin(snapshot, plugin, emit, now);
  }
  return {
    plugin: structuredClone(plugin),
    snapshot: structuredClone(snapshot),
  };
}

/** 处理 Mock 模式下的 plugin.remove RPC 请求并清理关联信号与桌面绑定组件。 */
export function removeMockPlugin(
  snapshot: StateSnapshot,
  pluginId: string,
  emit: MockPluginEventEmitter,
): PluginRemoveResult {
  const index = snapshot.plugins.findIndex((item) => item.id === pluginId);
  const removed = index === -1 ? undefined : snapshot.plugins[index];
  if (removed === undefined) {
    throw new BridgeRpcError("PLUGIN_NOT_FOUND", BRIDGE_ERROR_MESSAGES.PLUGIN_NOT_FOUND);
  }
  snapshot.plugins.splice(index, 1);
  for (const topic of removed.topics) {
    delete snapshot.pluginSignals[topic];
  }
  snapshot.widgets = snapshot.widgets.filter((item) => item.pluginId !== pluginId);
  snapshot.archivedWidgets = snapshot.archivedWidgets.filter((item) => item.pluginId !== pluginId);
  snapshot.generatedAt = Date.now();
  emit(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, {
    plugins: snapshot.plugins,
    rustToolchain: snapshot.rustToolchain,
  });
  return { snapshot: structuredClone(snapshot) };
}

/** 处理 Mock 模式下的 plugin.scanLocal RPC 请求并刷新工具链探测时间戳。 */
export function scanLocalMockPlugins(
  snapshot: StateSnapshot,
  emit: MockPluginEventEmitter,
): PluginScanLocalResult {
  const now = Date.now();
  snapshot.rustToolchain.checkedAt = now;
  snapshot.generatedAt = now;
  emit(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, {
    plugins: snapshot.plugins,
    rustToolchain: snapshot.rustToolchain,
  });
  return {
    plugins: structuredClone(snapshot.plugins),
    rustToolchain: structuredClone(snapshot.rustToolchain),
    snapshot: structuredClone(snapshot),
  };
}

/** 执行 Mock 对话助手的 Rust 插件编译与绑定沙箱小组件生成场景。 */
export function executeMockRustPluginIntent(
  ctx: MockAssistantTurnContext,
  message: string,
): MockAssistantOutcome {
  ctx.saveCheckpoint();
  const callId = ctx.beginTool(
    "design_rust_plugin_widget",
    MOCK_ASSISTANT_MESSAGES.DESIGNING_RUST_PLUGIN,
  );
  const bundle = createMockRustPluginBundle(ctx.snapshot, message, ctx.nextWidgetSeq(), ctx.now);
  ctx.pushSnapshot();
  ctx.finishTool(
    callId,
    "design_rust_plugin_widget",
    "completed",
    `${bundle.plugin.name}（待授权）`,
    [bundle.widget.id],
  );
  return {
    reply: `已为你编写并编译 Rust 采集插件「${bundle.plugin.name}」并绑定液态玻璃小组件。为保障本机安全，请先在桌面卡片中审阅权限与源码，点击「批准并运行」后即可实时接收指标流。`,
    canUndo: true,
    visualScore: BRIDGE_CONSTANTS.MOCK_PLUGIN_SCORE,
    pendingConfirmation: null,
  };
}

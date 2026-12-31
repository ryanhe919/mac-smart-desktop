// 提供 Stage 4 集成测试复用的绑定插件沙箱组件、v2 插件摘要与可拦截 BridgeClient 构造辅助函数。
import {
  type BridgeClient,
  type PluginGetLogsParams,
  type PluginGetLogsResult,
  type PluginRollbackParams,
  type PluginUpdateConfigParams,
  type RustPluginSummary,
  type SandboxWidgetInstance,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { act } from "@testing-library/react";
import { vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { STAGE4_MOTION_TEST_CONSTANTS as C } from "./pluginStage4MotionConstants";

/** 模拟沙箱 iframe contentWindow 最小 postMessage 观测对象。 */
export interface FakeFrameWindow {
  postMessage: ReturnType<typeof vi.fn>;
}

/** 构造 Stage 4 绑定 Rust 插件的沙箱小组件测试样本。 */
export function makeStage4SandboxWidget(
  overrides: Partial<SandboxWidgetInstance> = {},
): SandboxWidgetInstance {
  return {
    id: C.WIDGET_MEDIUM_ID,
    title: C.WIDGET_TITLE,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid: { x: 4, y: 0, w: 4, h: 2 },
    priorityScore: 0.92,
    userPrompt: "GPU thermal monitor",
    pluginId: C.PLUGIN_ID,
    capabilities: {
      subscriptions: [],
      pluginSubscriptions: [C.PLUGIN_TOPIC],
      pluginCommands: [C.ALLOWED_COMMAND],
      actions: [],
      storage: false,
    },
    state: {},
    version: 1,
    createdAt: C.VALID_TS_MS,
    updatedAt: C.VALID_TS_MS,
    lastInteractedAt: C.VALID_TS_MS,
    sandbox: {
      bundleVersion: 1,
      html: C.SANDBOX_HTML,
      cspProfile: "strict_no_network",
      auditedAt: C.VALID_TS_MS,
      contentHash: C.PLUGIN_HASH,
    },
    ...overrides,
  };
}

/** 构造携带完整 Stage 4 v2 字段的 RustPluginSummary 样本。 */
export function makeStage4Plugin(overrides: Partial<RustPluginSummary> = {}): RustPluginSummary {
  return {
    id: C.PLUGIN_ID,
    name: C.PLUGIN_NAME,
    description: C.PLUGIN_DESC,
    version: C.PLUGIN_VERSION,
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: [C.PLUGIN_TOPIC],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: ["/System/Library/CoreServices/SystemVersion.plist"],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    intervalMs: C.INITIAL_INTERVAL_MS,
    approvalState: "approved",
    enabled: true,
    status: "running",
    sourceHash: C.PLUGIN_HASH,
    sourcePreview: C.SOURCE_PREVIEW,
    lastError: null,
    lastSignalAt: C.VALID_TS_MS,
    createdAt: C.VALID_TS_MS,
    updatedAt: C.VALID_TS_MS,
    protocolVersion: 2,
    commands: [{ name: C.ALLOWED_COMMAND, label: "立即刷新", mutating: false }],
    configSchema: [
      {
        key: "threshold",
        label: "告警阈值",
        type: "integer",
        min: 40,
        max: 100,
        defaultValue: C.INITIAL_THRESHOLD,
      },
    ],
    config: { threshold: C.INITIAL_THRESHOLD },
    snapshotCount: 2,
    samplePayloads: { [C.PLUGIN_TOPIC]: { tempC: 52.4 } },
    ...overrides,
  };
}

/** 构造无高危权限且运行于 WASM 沙箱引擎的待授权插件摘要样本。 */
export function makeStage4WasmPlugin(
  overrides: Partial<RustPluginSummary> = {},
): RustPluginSummary {
  return makeStage4Plugin({
    executionEngine: "wasm",
    approvalState: "pending",
    enabled: false,
    status: "pending_approval",
    permissions: {
      readSystemMetrics: false,
      readFilesystemPaths: [],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    ...overrides,
  });
}

/** 构造注入自定义插件组件、插件摘要与可拦截 RPC 桩的 BridgeClient 封装。 */
export function makeStage4AppBridge(
  widget: SandboxWidgetInstance,
  plugin: RustPluginSummary,
  options: { reducedMotion?: boolean } = {},
) {
  const base = createMockBridge();
  const snapshot: StateSnapshot = structuredClone(desktopSnapshotFixture as StateSnapshot);
  snapshot.widgets = [snapshot.widgets[0], widget].filter((w) => w !== undefined);
  snapshot.plugins = [plugin];
  snapshot.theme = { ...snapshot.theme, reducedMotion: options.reducedMotion === true };

  const spyApprove = vi.fn<(id: string) => void>();
  const spyUpdateConfig = vi.fn<(params: PluginUpdateConfigParams) => void>();
  const spyGetLogs = vi.fn<(params: PluginGetLogsParams) => void>();
  const spyRollback = vi.fn<(params: PluginRollbackParams) => void>();

  const client: BridgeClient = {
    ...base,
    request: async (method, params) => {
      if (method === "canvas.ready") {
        return structuredClone(snapshot) as never;
      }
      if (method === "plugin.approve") {
        const p = params as { pluginId: string };
        spyApprove(p.pluginId);
        const approved: RustPluginSummary = {
          ...plugin,
          approvalState: "approved",
          enabled: true,
          status: "running",
        };
        snapshot.plugins = [approved];
        return { plugin: approved, snapshot: structuredClone(snapshot) } as never;
      }
      if (method === "plugin.updateConfig") {
        const p = params as PluginUpdateConfigParams;
        spyUpdateConfig(p);
        const updated: RustPluginSummary = {
          ...plugin,
          config: p.config,
          intervalMs: p.intervalMs ?? plugin.intervalMs,
        };
        snapshot.plugins = [updated];
        return { plugin: updated, snapshot: structuredClone(snapshot) } as never;
      }
      if (method === "plugin.getLogs") {
        const p = params as PluginGetLogsParams;
        spyGetLogs(p);
        const res: PluginGetLogsResult = {
          pluginId: p.pluginId,
          lines: [C.SAMPLE_LOG_LINE],
          truncated: false,
        };
        return res as never;
      }
      if (method === "plugin.rollback") {
        const p = params as PluginRollbackParams;
        spyRollback(p);
        snapshot.plugins = [{ ...plugin, lastError: null }];
        return { plugin: snapshot.plugins[0], snapshot: structuredClone(snapshot) } as never;
      }
      return base.request(method, params);
    },
  };
  return { client, spyApprove, spyUpdateConfig, spyGetLogs, spyRollback };
}

/** 向窗口派发附带沙箱信道令牌的入站 postMessage 模拟事件。 */
export function dispatchSandboxMessage(
  frameWindow: FakeFrameWindow,
  channelToken: string,
  payload: Record<string, unknown>,
): void {
  act(() => {
    window.dispatchEvent(
      new MessageEvent("message", {
        source: frameWindow as unknown as MessageEventSource,
        data: { channelToken, ...payload },
      }),
    );
  });
}

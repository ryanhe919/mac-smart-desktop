// 提供全局浮层仲裁、沙箱右键与空桌面恢复回归测试复用的桥接桩与插件夹具构造器。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  type RustPluginSummary,
  type SandboxWidgetInstance,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { fireEvent, screen } from "@testing-library/react";
import { cloneFixtureSnapshot } from "./bentoTestSupport";
import { SANDBOX_PROMPT_TEST_CONSTANTS } from "./constants";
import { INTERACTION_CLOSURE_CONSTANTS as IC } from "./interactionClosureConstants";

/** 构造带可自定义快照推送与 RPC 录制的集成测试桥接句柄。 */
export interface ControlledOverlayBridge {
  client: BridgeClient;
  calls: { method: BridgeMethodName; params: unknown }[];
  pushSnapshot: (next: StateSnapshot) => void;
  setWindowMode: (mode: "desktop" | "hud") => void;
}

/** 构造已批准运行中的 Rust 插件摘要夹具。 */
function makeApprovedPluginSummary(): RustPluginSummary {
  return {
    id: IC.PLUGIN_ID,
    name: IC.PLUGIN_WIDGET_TITLE,
    description: "GPU 温度监控",
    version: "1.0.0",
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: [IC.PLUGIN_TOPIC],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: [],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    intervalMs: 2000,
    approvalState: "approved",
    enabled: true,
    status: "running",
    sourceHash: IC.PLUGIN_HASH,
    sourcePreview: "fn main() {}",
    lastError: null,
    lastSignalAt: IC.VALID_TS_MS,
    createdAt: IC.VALID_TS_MS,
    updatedAt: IC.VALID_TS_MS,
    configSchema: [
      { key: "unit", label: "温度单位", type: "enum", options: ["C", "F"], defaultValue: "C" },
    ],
    config: { unit: "C" },
  };
}

/** 构造绑定目标插件的沙箱小组件实例夹具。 */
function makePluginSandboxWidget(): SandboxWidgetInstance {
  return {
    id: IC.PLUGIN_WIDGET_ID,
    title: IC.PLUGIN_WIDGET_TITLE,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid: { x: 4, y: 0, w: 4, h: 2 },
    priorityScore: 0.9,
    userPrompt: IC.PLUGIN_WIDGET_TITLE,
    pluginId: IC.PLUGIN_ID,
    capabilities: {
      subscriptions: [],
      pluginSubscriptions: [IC.PLUGIN_TOPIC],
      actions: [],
      storage: false,
    },
    state: {},
    version: 1,
    createdAt: IC.VALID_TS_MS,
    updatedAt: IC.VALID_TS_MS,
    lastInteractedAt: IC.VALID_TS_MS,
    sandbox: {
      bundleVersion: 1,
      html: IC.SANDBOX_HTML,
      cspProfile: "strict_no_network",
      auditedAt: IC.VALID_TS_MS,
      contentHash: IC.PLUGIN_HASH,
    },
  };
}

/** 构造携带单张已批准运行中 Rust 插件小组件的完整桌面快照夹具。 */
export function makePluginAwareSnapshot(): StateSnapshot {
  const snapshot = cloneFixtureSnapshot();
  snapshot.plugins = [makeApprovedPluginSummary()];
  snapshot.widgets = [...snapshot.widgets, makePluginSandboxWidget()];
  return snapshot;
}

/** 响应可控桥接桩的单项 RPC 请求并在需要时触发局部事件通知。 */
async function handleControlledRequest<M extends BridgeMethodName>(
  method: M,
  params: BridgeMethodMap[M]["params"],
  getCurrent: () => StateSnapshot,
  setCurrent: (next: StateSnapshot) => void,
  fallback: BridgeClient,
): Promise<BridgeMethodMap[M]["result"]> {
  const current = getCurrent();
  if (method === BRIDGE_METHODS.CANVAS_READY) {
    return current as BridgeMethodMap[M]["result"];
  }
  if (method === BRIDGE_METHODS.CANVAS_ENTER_HUD) {
    setCurrent({ ...current, windowMode: "hud" });
    fallback.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, { mode: "hud" });
    return {} as BridgeMethodMap[M]["result"];
  }
  if (method === BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET) {
    const payload = params as { widgetId: string };
    const target = current.widgets.find((item) => item.id === payload.widgetId) ?? null;
    return {
      cancelled: false,
      assetRef: IC.DROP_ASSET_REF,
      dominantColor: IC.DROP_DOMINANT_HEX,
      avgLuminance: 0.22,
      p90Luminance: 0.35,
      widget: target,
      snapshot: current,
    } as BridgeMethodMap[M]["result"];
  }
  if (method === BRIDGE_METHODS.PLUGIN_GET_LOGS) {
    return {
      pluginId: IC.PLUGIN_ID,
      lines: [],
      truncated: false,
    } as BridgeMethodMap[M]["result"];
  }
  return fallback.request(method, params);
}

/** 构造可注入初始快照、推送增量快照并截获 inline_data 与 enterHUD RPC 的桥接桩。 */
export function createControlledOverlayBridge(
  initialSnapshot: StateSnapshot,
): ControlledOverlayBridge {
  const mock = createMockBridge();
  const calls: { method: BridgeMethodName; params: unknown }[] = [];
  let current = initialSnapshot;
  const client: BridgeClient = {
    mode: "native",
    request: async <M extends BridgeMethodName>(
      method: M,
      params: BridgeMethodMap[M]["params"],
    ): Promise<BridgeMethodMap[M]["result"]> => {
      calls.push({ method, params });
      return handleControlledRequest(
        method,
        params,
        () => current,
        (next) => {
          current = next;
        },
        mock,
      );
    },
    subscribe: (topic, handler) => mock.subscribe(topic, handler),
    dispose: () => {
      mock.dispose();
    },
  };
  return {
    client,
    calls,
    pushSnapshot: (next) => {
      current = next;
      mock.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, next);
    },
    setWindowMode: (mode) => {
      current = { ...current, windowMode: mode };
      mock.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, { mode });
    },
  };
}

/** 在指定无障碍标签的小组件区域上右键打开菜单并返回菜单容器节点。 */
export async function openMenuOnWidget(ariaLabel: string): Promise<HTMLElement> {
  const card = await screen.findByRole("region", { name: ariaLabel });
  fireEvent.contextMenu(card, { clientX: IC.MENU_ANCHOR_X, clientY: IC.MENU_ANCHOR_Y });
  return screen.findByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });
}

/** 从已渲染沙箱 iframe 的 srcdoc 属性中提取一次性随机信道令牌。 */
export function extractChannelTokenFromIframe(iframe: HTMLIFrameElement): string {
  const match = SANDBOX_PROMPT_TEST_CONSTANTS.TOKEN_EXTRACT_REGEX.exec(
    iframe.getAttribute("srcdoc") ?? "",
  );
  if (match?.[1] === undefined) {
    throw new Error("Unable to locate channelToken in sandbox iframe srcdoc");
  }
  return match[1];
}

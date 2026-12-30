// 验证沙箱 Rust 插件信号订阅边界、RustPluginGateCard 四态交互与 RUST_TOOLCHAIN_MISSING 指引展示。
import {
  type BridgeClient,
  BridgeRpcError,
  type PluginSignalsMap,
  type RustPluginSummary,
  type SafeAction,
  type SandboxWidgetInstance,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { SmartPromptBar } from "@features/prompt-bar/SmartPromptBar";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { resolveErrorMessage } from "@store/widgetMutations";
import { act, cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { RustPluginGateCard } from "@widgets/core/RustPluginGateCard";
import { RUST_PLUGIN_GATE_CONSTANTS as GATE_C } from "@widgets/core/constants";
import { SandboxWidgetHost } from "@widgets/sandbox/SandboxWidgetHost";
import {
  DEFAULT_SANDBOX_THEME,
  SANDBOX_CONSTANTS,
  SANDBOX_MESSAGE_TYPES,
} from "@widgets/sandbox/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { App } from "../../src/App";
import { BRIDGE_INTEGRATION_CONSTANTS } from "./constants";
import { RUST_PLUGIN_FLOW_TEST_CONSTANTS as C } from "./pluginConstants";

/** 模拟沙箱 iframe contentWindow 最小 postMessage 观测对象。 */
interface FakeFrameWindow {
  postMessage: ReturnType<typeof vi.fn>;
}

/** 构造绑定 Rust 插件并声明 pluginSubscriptions 的沙箱小组件夹具。 */
function makePluginSandboxWidget(): SandboxWidgetInstance {
  return {
    id: C.WIDGET_ID,
    title: C.WIDGET_TITLE,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid: { x: 4, y: 0, w: 4, h: 2 },
    priorityScore: 0.9,
    userPrompt: C.TOOLCHAIN_MISSING_PROMPT,
    pluginId: C.PLUGIN_ID,
    capabilities: {
      subscriptions: [],
      pluginSubscriptions: [C.DECLARED_TOPIC],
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
  };
}

/** 构造指定生命周期状态的 RustPluginSummary 测试夹具。 */
function makePluginSummary(overrides: Partial<RustPluginSummary> = {}): RustPluginSummary {
  return {
    id: C.PLUGIN_ID,
    name: C.PLUGIN_NAME,
    description: C.PLUGIN_DESC,
    version: C.PLUGIN_VERSION,
    buildKind: "rustc_single",
    source: "ai_generated",
    topics: [C.DECLARED_TOPIC],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: ["/System/Library/CoreServices/SystemVersion.plist"],
      networkLocalhost: false,
      spawnSubprocess: true,
    },
    intervalMs: C.INTERVAL_MS,
    approvalState: "pending",
    enabled: false,
    status: "pending_approval",
    sourceHash: C.PLUGIN_HASH,
    sourcePreview: C.SOURCE_PREVIEW,
    lastError: null,
    lastSignalAt: null,
    createdAt: C.VALID_TS_MS,
    updatedAt: C.VALID_TS_MS,
    ...overrides,
  };
}

/** 向窗口派发伪造来源与信道令牌的沙箱入站消息。 */
function dispatchSandboxInbound(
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

afterEach(() => {
  cleanup();
});

describe("Rust plugin frontend integration flows", () => {
  it("delivers initial and incremental declared plugin signals to SandboxWidgetHost and denies undeclared topics", () => {
    const widget = makePluginSandboxWidget();
    const signals = structuredClone((desktopSnapshotFixture as StateSnapshot).signals);
    const initialPluginSignals: PluginSignalsMap = {
      [C.DECLARED_TOPIC]: {
        topic: C.DECLARED_TOPIC,
        data: { tempC: C.INITIAL_TEMP_C },
        ts: C.VALID_TS_MS,
      },
    };
    const onInvokeAction = vi.fn<(id: string, action: SafeAction) => Promise<void>>(() =>
      Promise.resolve(),
    );
    const onUpdateState = vi.fn<(id: string, patch: Record<string, unknown>) => Promise<void>>(() =>
      Promise.resolve(),
    );

    const view = render(
      <SandboxWidgetHost
        widget={widget}
        signals={signals}
        pluginSignals={initialPluginSignals}
        theme={DEFAULT_SANDBOX_THEME}
        isEditing={false}
        isInteracting={false}
        onInvokeAction={onInvokeAction}
        onUpdateState={onUpdateState}
      />,
    );
    const iframe = view.container.querySelector("iframe");
    expect(iframe).not.toBeNull();
    const tokenMatch = C.TOKEN_EXTRACT_REGEX.exec(iframe?.getAttribute("srcdoc") ?? "");
    const channelToken = tokenMatch?.[1] ?? "";
    const frameWindow: FakeFrameWindow = { postMessage: vi.fn() };
    Object.defineProperty(iframe, "contentWindow", { value: frameWindow, configurable: true });

    dispatchSandboxInbound(frameWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.SUBSCRIBE,
      topic: C.DECLARED_TOPIC,
    });
    expect(frameWindow.postMessage).toHaveBeenCalledWith(
      {
        channelToken,
        type: SANDBOX_MESSAGE_TYPES.SIGNAL,
        topic: C.DECLARED_TOPIC,
        data: { tempC: C.INITIAL_TEMP_C },
      },
      SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
    );

    const updatedPluginSignals: PluginSignalsMap = {
      [C.DECLARED_TOPIC]: {
        topic: C.DECLARED_TOPIC,
        data: { tempC: C.UPDATED_TEMP_C },
        ts: C.UPDATED_TS_MS,
      },
    };
    view.rerender(
      <SandboxWidgetHost
        widget={widget}
        signals={signals}
        pluginSignals={updatedPluginSignals}
        theme={DEFAULT_SANDBOX_THEME}
        isEditing={false}
        isInteracting={false}
        onInvokeAction={onInvokeAction}
        onUpdateState={onUpdateState}
      />,
    );
    expect(frameWindow.postMessage).toHaveBeenCalledWith(
      {
        channelToken,
        type: SANDBOX_MESSAGE_TYPES.SIGNAL,
        topic: C.DECLARED_TOPIC,
        data: { tempC: C.UPDATED_TEMP_C },
      },
      SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
    );

    frameWindow.postMessage.mockClear();
    dispatchSandboxInbound(frameWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.SUBSCRIBE,
      topic: C.UNDECLARED_TOPIC,
    });
    expect(frameWindow.postMessage).toHaveBeenCalledWith(
      expect.objectContaining({
        channelToken,
        type: SANDBOX_MESSAGE_TYPES.ERROR,
        code: SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
        requestType: SANDBOX_MESSAGE_TYPES.SUBSCRIBE,
      }),
      SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
    );
  });

  it("renders all four RustPluginGateCard states and drives source preview, approve, enable, and remove callbacks", () => {
    const onApprove = vi.fn();
    const onSetEnabled = vi.fn();
    const onRemove = vi.fn();

    const view = render(
      <RustPluginGateCard
        plugin={makePluginSummary({ status: "pending_approval" })}
        onApprovePlugin={onApprove}
        onSetPluginEnabled={onSetEnabled}
        onRemovePlugin={onRemove}
      />,
    );
    expect(screen.getByText(C.PLUGIN_NAME)).toBeTruthy();
    expect(screen.getByText(GATE_C.STATUS_PENDING_LABEL)).toBeTruthy();
    expect(screen.getByText(GATE_C.PERM_SYSTEM_METRICS_LABEL)).toBeTruthy();
    expect(screen.queryByText(/gpu-thermal-live/)).toBeNull();

    fireEvent.click(screen.getByRole("button", { name: GATE_C.SOURCE_SHOW_LABEL }));
    expect(screen.getByText(/gpu-thermal-live/)).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: GATE_C.SOURCE_HIDE_LABEL }));
    expect(screen.queryByText(/gpu-thermal-live/)).toBeNull();

    fireEvent.click(screen.getByRole("button", { name: GATE_C.APPROVE_BUTTON_LABEL }));
    expect(onApprove).toHaveBeenCalledWith(C.PLUGIN_ID);
    fireEvent.click(screen.getByRole("button", { name: GATE_C.REMOVE_BUTTON_LABEL }));
    expect(onRemove).toHaveBeenCalledWith(C.PLUGIN_ID);

    view.rerender(
      <RustPluginGateCard
        plugin={makePluginSummary({
          status: "compile_error",
          lastError: C.COMPILE_ERROR_TEXT,
        })}
        onApprovePlugin={onApprove}
        onSetPluginEnabled={onSetEnabled}
        onRemovePlugin={onRemove}
      />,
    );
    expect(screen.getByText(GATE_C.STATUS_COMPILE_ERROR_LABEL)).toBeTruthy();
    expect(screen.getByText(C.COMPILE_ERROR_TEXT)).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: GATE_C.RETRY_ENABLE_LABEL }));
    expect(onSetEnabled).toHaveBeenCalledWith(C.PLUGIN_ID, true);

    view.rerender(
      <RustPluginGateCard
        plugin={makePluginSummary({
          status: "runtime_error",
          approvalState: "approved",
          lastError: C.RUNTIME_ERROR_TEXT,
        })}
        onApprovePlugin={onApprove}
        onSetPluginEnabled={onSetEnabled}
        onRemovePlugin={onRemove}
      />,
    );
    expect(screen.getByText(GATE_C.STATUS_RUNTIME_ERROR_LABEL)).toBeTruthy();
    expect(screen.getByText(C.RUNTIME_ERROR_TEXT)).toBeTruthy();

    onSetEnabled.mockClear();
    view.rerender(
      <RustPluginGateCard
        plugin={makePluginSummary({
          status: "stopped",
          approvalState: "approved",
          enabled: false,
        })}
        onApprovePlugin={onApprove}
        onSetPluginEnabled={onSetEnabled}
        onRemovePlugin={onRemove}
      />,
    );
    expect(screen.getByText(GATE_C.STATUS_STOPPED_LABEL)).toBeTruthy();
    expect(screen.getByText(GATE_C.STOPPED_NOTICE_TEXT)).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: GATE_C.START_PLUGIN_LABEL }));
    expect(onSetEnabled).toHaveBeenCalledWith(C.PLUGIN_ID, true);
  });

  it("displays rustup install guidance for RUST_TOOLCHAIN_MISSING in SmartPromptBar and App RPC failures", async () => {
    const resolved = resolveErrorMessage(
      new BridgeRpcError("RUST_TOOLCHAIN_MISSING", C.TOOLCHAIN_RAW_ERROR),
      "fallback",
    );
    expect(resolved.toLowerCase()).toContain(C.RUSTUP_KEYWORD);

    const view = render(
      <SmartPromptBar
        isHudMode={true}
        reducedMotion={true}
        targetWidget={null}
        plannerStatus={{
          state: "error",
          requestId: "req-rt-1",
          targetWidgetId: null,
          message: C.TOOLCHAIN_RAW_ERROR,
          errorCode: "RUST_TOOLCHAIN_MISSING",
        }}
        isSubmitting={false}
        errorMessage={null}
        archivedCount={0}
        isDrawerOpen={false}
        assistantMessages={[]}
        liveToolProgress={[]}
        liveThinkingMessage={null}
        isAssistantBusy={false}
        isAssistantExpanded={false}
        assistantErrorMessage={null}
        onSendAssistantMessage={() => Promise.resolve(true)}
        onConfirmLocked={() => Promise.resolve(true)}
        onKeepLocked={() => undefined}
        onUndoTurn={() => Promise.resolve(true)}
        onResetSession={() => Promise.resolve()}
        onSetAssistantExpanded={() => undefined}
        onClearTarget={() => undefined}
        onToggleDrawer={() => undefined}
        onDismissHUD={() => undefined}
      />,
    );
    expect(screen.getByText(/rustup/i)).toBeTruthy();
    view.unmount();

    const mockClient = createMockBridge();
    const failingClient: BridgeClient = {
      ...mockClient,
      request: async (method, params) => {
        if (method === "assistant.sendMessage") {
          throw new BridgeRpcError("RUST_TOOLCHAIN_MISSING", C.TOOLCHAIN_RAW_ERROR);
        }
        return mockClient.request(method, params);
      },
    };
    render(<App bridgeClient={failingClient} />);
    await screen.findByLabelText(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);
    act(() => {
      mockClient.mockControls?.setWindowMode("hud");
    });
    const input = await screen.findByLabelText(PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL);
    fireEvent.change(input, { target: { value: C.TOOLCHAIN_MISSING_PROMPT } });
    fireEvent.click(screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL }));
    await waitFor(() => {
      expect(screen.getByText(/rustup/i)).toBeTruthy();
    });
  });
});

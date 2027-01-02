// 验证隔离沙箱 postMessage 安全边界攻防、主题免重载同步、SmartPromptBar 与五层 Escape 关闭链。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  type MockBridgeControls,
  type SafeAction,
  type SandboxWidgetInstance,
  type SignalsMap,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { DRAWER_CONSTANTS } from "@features/drawer/constants";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { SandboxWidgetHost } from "@widgets/sandbox/SandboxWidgetHost";
import {
  DEFAULT_SANDBOX_THEME,
  SANDBOX_CONSTANTS,
  SANDBOX_MESSAGE_TYPES,
} from "@widgets/sandbox/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import {
  BRIDGE_INTEGRATION_CONSTANTS,
  LIGHT_REDUCED_THEME,
  SANDBOX_PROMPT_TEST_CONSTANTS,
} from "./constants";

/** 记录测试期间发往原生 Bridge 的 RPC 请求明细。 */
interface RecordedRpcCall {
  method: BridgeMethodName;
  params: unknown;
}

/** 模拟沙箱 iframe contentWindow 最小 postMessage 观测对象。 */
interface FakeFrameWindow {
  postMessage: ReturnType<typeof vi.fn>;
}

/** 构造具备指定存储开关的隔离沙箱微组件测试夹具。 */
function makeSandboxWidget(storageAllowed: boolean): SandboxWidgetInstance {
  return {
    id: SANDBOX_PROMPT_TEST_CONSTANTS.WIDGET_ID,
    title: SANDBOX_PROMPT_TEST_CONSTANTS.WIDGET_TITLE,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "S",
    grid: { x: 4, y: 0, w: 2, h: 2 },
    priorityScore: 0.9,
    userPrompt: SANDBOX_PROMPT_TEST_CONSTANTS.CREATE_SANDBOX_PROMPT,
    capabilities: {
      subscriptions: [SANDBOX_PROMPT_TEST_CONSTANTS.VALID_SUB_TOPIC],
      actions: ["copy_text"],
      storage: storageAllowed,
    },
    state: {},
    version: 1,
    createdAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    updatedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    lastInteractedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    sandbox: {
      bundleVersion: 1,
      html: SANDBOX_PROMPT_TEST_CONSTANTS.SANDBOX_HTML,
      cspProfile: "strict_no_network",
      auditedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
      contentHash: SANDBOX_PROMPT_TEST_CONSTANTS.CONTENT_HASH,
    },
  };
}

/** 挂载 SandboxWidgetHost 并提取真实信道令牌与可观测伪子窗口句柄。 */
function mountSandboxHarness(storageAllowed: boolean) {
  const onInvokeAction = vi.fn<(id: string, action: SafeAction) => Promise<void>>(() =>
    Promise.resolve(),
  );
  const onUpdateState = vi.fn<(id: string, patch: Record<string, unknown>) => Promise<void>>(() =>
    Promise.resolve(),
  );
  const widget = makeSandboxWidget(storageAllowed);
  const signals = structuredClone((desktopSnapshotFixture as StateSnapshot).signals);
  const view = render(
    <SandboxWidgetHost
      widget={widget}
      signals={signals}
      theme={DEFAULT_SANDBOX_THEME}
      isEditing={false}
      isInteracting={false}
      onInvokeAction={onInvokeAction}
      onUpdateState={onUpdateState}
    />,
  );
  const iframe = view.container.querySelector("iframe");
  if (iframe === null) {
    throw new Error("Expected sandbox iframe to be rendered");
  }
  const match = SANDBOX_PROMPT_TEST_CONSTANTS.TOKEN_EXTRACT_REGEX.exec(
    iframe.getAttribute("srcdoc") ?? "",
  );
  const channelToken = match?.[1] ?? "";
  expect(channelToken.startsWith(SANDBOX_CONSTANTS.CHANNEL_TOKEN_PREFIX)).toBe(true);
  const frameWindow: FakeFrameWindow = { postMessage: vi.fn() };
  Object.defineProperty(iframe, "contentWindow", { value: frameWindow, configurable: true });
  return {
    widget,
    signals,
    iframe,
    channelToken,
    frameWindow,
    onInvokeAction,
    onUpdateState,
    view,
  };
}

/** 向全局窗口派发指定来源与载荷的模拟沙箱 MessageEvent。 */
function sendSandboxMessage(source: unknown, data: Record<string, unknown>): void {
  window.dispatchEvent(new MessageEvent("message", { data, source: source as MessageEventSource }));
}

/** 断言伪子窗口收到指定错误码的 sd:error 诊断回执。 */
function expectSandboxError(frameWindow: FakeFrameWindow, code: string): void {
  expect(frameWindow.postMessage).toHaveBeenLastCalledWith(
    expect.objectContaining({ type: SANDBOX_MESSAGE_TYPES.ERROR, code }),
    SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
  );
}

/** 构造记录全部 RPC 调用并透传至 MockBridge 的原生模式测试客户端。 */
function createRecordingNativeBridge(): {
  client: BridgeClient;
  controls: MockBridgeControls;
  calls: RecordedRpcCall[];
} {
  const inner = createMockBridge();
  const controls = inner.mockControls;
  if (controls === undefined) {
    throw new Error("Expected mockControls on createMockBridge()");
  }
  const calls: RecordedRpcCall[] = [];
  const client: BridgeClient = {
    mode: "native",
    request: <M extends BridgeMethodName>(method: M, params: BridgeMethodMap[M]["params"]) => {
      calls.push({ method, params });
      return inner.request(method, params);
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return { client, controls, calls };
}

/** 通过右键点击指定无障碍标签的小组件卡片打开上下文菜单。 */
async function openWidgetMenu(widgetAriaLabel: string): Promise<HTMLElement> {
  const card = await screen.findByRole("region", { name: widgetAriaLabel });
  fireEvent.contextMenu(card, {
    clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
    clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
  });
  return screen.findByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });
}

/** 在 SmartPromptBar 中输入需求文本并点击提交按钮。 */
async function submitPromptText(promptText: string): Promise<void> {
  const input = await screen.findByLabelText(PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL);
  fireEvent.change(input, { target: { value: promptText } });
  fireEvent.click(screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL }));
}

/** 清理测试遗留全局属性与文档根节点样式。 */
function resetDom(): void {
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-render-surface");
}

describe("SandboxWidgetHost security boundary and theme sync", () => {
  afterEach(() => {
    cleanup();
    resetDom();
  });

  it("ignores forged source and wrong channelToken with zero callback leaks", () => {
    const { iframe, channelToken, frameWindow, onInvokeAction, onUpdateState } =
      mountSandboxHarness(false);
    expect(iframe.getAttribute("sandbox")).toBe(SANDBOX_CONSTANTS.SANDBOX_ATTR);

    sendSandboxMessage(window, {
      channelToken,
      type: SANDBOX_MESSAGE_TYPES.ACTION,
      action: { type: "copy_text", text: SANDBOX_PROMPT_TEST_CONSTANTS.ALLOWED_COPY_TEXT },
    });
    sendSandboxMessage(frameWindow, {
      channelToken: SANDBOX_PROMPT_TEST_CONSTANTS.WRONG_CHANNEL_TOKEN,
      type: SANDBOX_MESSAGE_TYPES.ACTION,
      action: { type: "copy_text", text: SANDBOX_PROMPT_TEST_CONSTANTS.ALLOWED_COPY_TEXT },
    });

    expect(frameWindow.postMessage).not.toHaveBeenCalled();
    expect(onInvokeAction).not.toHaveBeenCalled();
    expect(onUpdateState).not.toHaveBeenCalled();
  });

  it("denies undeclared topic, storage write when storage=false, run_shell, and undeclared SafeAction", () => {
    const { channelToken, frameWindow, onInvokeAction, onUpdateState } = mountSandboxHarness(false);

    sendSandboxMessage(frameWindow, {
      channelToken,
      type: SANDBOX_MESSAGE_TYPES.SUBSCRIBE,
      topic: SANDBOX_PROMPT_TEST_CONSTANTS.DENIED_SUB_TOPIC,
    });
    expectSandboxError(frameWindow, SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED);

    sendSandboxMessage(frameWindow, {
      channelToken,
      type: SANDBOX_MESSAGE_TYPES.STORAGE_SET,
      patch: SANDBOX_PROMPT_TEST_CONSTANTS.STORAGE_PATCH,
    });
    expect(frameWindow.postMessage).toHaveBeenCalledWith(
      expect.objectContaining({
        type: SANDBOX_MESSAGE_TYPES.ERROR,
        code: SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
        requestType: SANDBOX_MESSAGE_TYPES.STORAGE_SET,
      }),
      SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
    );

    sendSandboxMessage(frameWindow, {
      channelToken,
      type: SANDBOX_MESSAGE_TYPES.ACTION,
      action: SANDBOX_PROMPT_TEST_CONSTANTS.FORGED_SHELL_ACTION,
    });
    expectSandboxError(frameWindow, SANDBOX_CONSTANTS.ERROR_CODE_ACTION_FORBIDDEN);

    sendSandboxMessage(frameWindow, {
      channelToken,
      type: SANDBOX_MESSAGE_TYPES.ACTION,
      action: { type: "open_in_chrome", url: SANDBOX_PROMPT_TEST_CONSTANTS.DENIED_CHROME_URL },
    });
    expectSandboxError(frameWindow, SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED);
    expect(onInvokeAction).not.toHaveBeenCalled();
    expect(onUpdateState).not.toHaveBeenCalled();
  });

  it("allows declared subscribe/action/storage, pushes sd:theme without iframe reload, and toggles edit class", () => {
    const {
      widget,
      signals,
      iframe,
      channelToken,
      frameWindow,
      onInvokeAction,
      onUpdateState,
      view,
    } = mountSandboxHarness(true);
    const initialSrcDoc = iframe.getAttribute("srcdoc");
    expect(iframe.className).toBe(SANDBOX_CONSTANTS.FRAME_CLASS);

    sendSandboxMessage(frameWindow, {
      channelToken,
      type: SANDBOX_MESSAGE_TYPES.SUBSCRIBE,
      topic: SANDBOX_PROMPT_TEST_CONSTANTS.VALID_SUB_TOPIC,
    });
    expect(frameWindow.postMessage).toHaveBeenLastCalledWith(
      expect.objectContaining({
        type: SANDBOX_MESSAGE_TYPES.SIGNAL,
        topic: SANDBOX_PROMPT_TEST_CONSTANTS.VALID_SUB_TOPIC,
      }),
      SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
    );

    const allowedAction: SafeAction = {
      type: "copy_text",
      text: SANDBOX_PROMPT_TEST_CONSTANTS.ALLOWED_COPY_TEXT,
    };
    sendSandboxMessage(frameWindow, {
      channelToken,
      type: SANDBOX_MESSAGE_TYPES.ACTION,
      action: allowedAction,
    });
    sendSandboxMessage(frameWindow, {
      channelToken,
      type: SANDBOX_MESSAGE_TYPES.STORAGE_SET,
      patch: SANDBOX_PROMPT_TEST_CONSTANTS.STORAGE_PATCH,
    });
    expect(onInvokeAction).toHaveBeenCalledWith(widget.id, allowedAction);
    expect(onUpdateState).toHaveBeenCalledWith(
      widget.id,
      SANDBOX_PROMPT_TEST_CONSTANTS.STORAGE_PATCH,
    );

    const nextSignals: SignalsMap = {
      ...signals,
      "system.time": {
        ...signals["system.time"],
        now: SANDBOX_PROMPT_TEST_CONSTANTS.UPDATED_SYSTEM_TIME_NOW,
      },
    };
    frameWindow.postMessage.mockClear();
    view.rerender(
      <SandboxWidgetHost
        widget={widget}
        signals={nextSignals}
        theme={LIGHT_REDUCED_THEME}
        isEditing={true}
        isInteracting={false}
        onInvokeAction={onInvokeAction}
        onUpdateState={onUpdateState}
      />,
    );
    const afterIframe = view.container.querySelector("iframe");
    expect(afterIframe).toBe(iframe);
    expect(afterIframe?.getAttribute("srcdoc")).toBe(initialSrcDoc);
    expect(afterIframe?.className).toBe(SANDBOX_CONSTANTS.FRAME_EDITING_CLASS);
    expect(frameWindow.postMessage).toHaveBeenCalledWith(
      expect.objectContaining({
        channelToken,
        type: SANDBOX_MESSAGE_TYPES.THEME,
        theme: LIGHT_REDUCED_THEME,
      }),
      SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
    );
  });
});

describe("SmartPromptBar integration and 5-layer Escape priority chain", () => {
  afterEach(() => {
    cleanup();
    resetDom();
  });

  it("hides prompt bar on desktop idle, creates widget in HUD, and tweaks locked widget in place", async () => {
    const { client, controls, calls } = createRecordingNativeBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      await screen.findByLabelText(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);
      expect(screen.queryByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL)).toBeNull();

      act(() => controls.setWindowMode("hud"));
      await submitPromptText(SANDBOX_PROMPT_TEST_CONSTANTS.CREATE_SANDBOX_PROMPT);
      await waitFor(() => {
        expect(container.querySelectorAll("[data-widget-id]")).toHaveLength(
          SANDBOX_PROMPT_TEST_CONSTANTS.AFTER_CREATE_WIDGET_COUNT,
        );
      });
      expect(calls).toContainEqual({
        method: BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
        params: expect.objectContaining({
          sessionId: expect.any(String),
          message: SANDBOX_PROMPT_TEST_CONSTANTS.CREATE_SANDBOX_PROMPT,
        }),
      });

      act(() => controls.setWindowMode("desktop"));
      const noteSelector = `[data-widget-id="${BRIDGE_INTEGRATION_CONSTANTS.QUICK_NOTE_WIDGET_ID}"]`;
      const noteBefore = container.querySelector<HTMLElement>(noteSelector);
      const gridColBefore = noteBefore?.style.gridColumn;
      const gridRowBefore = noteBefore?.style.gridRow;

      const menu = await openWidgetMenu(BRIDGE_INTEGRATION_CONSTANTS.QUICK_NOTE_ARIA_LABEL);
      fireEvent.click(
        within(menu).getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.TWEAK_PROMPT_LABEL }),
      );
      await submitPromptText(SANDBOX_PROMPT_TEST_CONSTANTS.TWEAK_NOTE_PROMPT);
      await waitFor(() => {
        expect(calls).toContainEqual({
          method: BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
          params: expect.objectContaining({
            sessionId: expect.any(String),
            message: SANDBOX_PROMPT_TEST_CONSTANTS.TWEAK_NOTE_PROMPT,
            focusedWidgetId: BRIDGE_INTEGRATION_CONSTANTS.QUICK_NOTE_WIDGET_ID,
          }),
        });
      });

      const noteAfter = container.querySelector<HTMLElement>(noteSelector);
      expect(noteAfter?.style.gridColumn).toBe(gridColBefore);
      expect(noteAfter?.style.gridRow).toBe(gridRowBefore);
      expect(noteAfter?.getAttribute("data-locked")).toBe("true");
    } finally {
      client.dispose();
    }
  });

  it("closes overlays in Escape order across mutually exclusive modes: menu, drawer, tweak bar, edit mode, then HUD", async () => {
    const { client, controls, calls } = createRecordingNativeBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      const tweakMenu = await openWidgetMenu(BRIDGE_INTEGRATION_CONSTANTS.QUICK_NOTE_ARIA_LABEL);
      fireEvent.click(
        within(tweakMenu).getByRole("menuitem", {
          name: CONTEXT_MENU_CONSTANTS.TWEAK_PROMPT_LABEL,
        }),
      );
      const drawerMenu = await openWidgetMenu(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      fireEvent.click(
        within(drawerMenu).getByRole("menuitem", {
          name: new RegExp(CONTEXT_MENU_CONSTANTS.VIEW_DRAWER_LABEL_PREFIX),
        }),
      );
      await openWidgetMenu(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => expect(screen.queryByRole("menu")).toBeNull());
      expect(
        screen.queryByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL }),
      ).not.toBeNull();
      expect(screen.queryByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL)).not.toBeNull();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
      expect(screen.queryByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL)).not.toBeNull();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() =>
        expect(screen.queryByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL)).toBeNull(),
      );

      const editMenu = await openWidgetMenu(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);
      fireEvent.click(
        within(editMenu).getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL }),
      );
      expect(container.querySelector('[data-edit-mode="true"]')).not.toBeNull();
      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() =>
        expect(container.querySelector('[data-edit-mode="false"]')).not.toBeNull(),
      );

      act(() => controls.setWindowMode("hud"));
      await screen.findByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL);
      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => {
        expect(calls.some((item) => item.method === BRIDGE_METHODS.CANVAS_DISMISS_HUD)).toBe(true);
      });
    } finally {
      client.dispose();
    }
  });
});

// 验证协议边界校验器、NativeBridge 传输往返及 App 全链路桌面渲染交互闭环。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  BridgeRpcError,
  type MockBridgeControls,
  type ThemeState,
  createMockBridge,
  createNativeBridge,
  hasNativeWebKitBridge,
  isBridgeResponse,
  parseBridgeEvent,
  validateMethodResult,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { act, cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import {
  BRIDGE_INTEGRATION_CONSTANTS,
  INVALID_BRIDGE_EVENTS,
  INVALID_BRIDGE_RESPONSES,
  LIGHT_REDUCED_THEME,
} from "./constants";

/** 记录测试期间通过 BridgeClient 发出的每次 RPC 请求记录。 */
interface RecordedRpcCall {
  method: BridgeMethodName;
  params: unknown;
}

/** 构造用于验证热区采集的非零矩形对象。 */
function makeNonZeroRect(): DOMRect {
  const { MOCK_CARD_LEFT_PX, MOCK_CARD_TOP_PX, MOCK_CARD_WIDTH_PX, MOCK_CARD_HEIGHT_PX } =
    BRIDGE_INTEGRATION_CONSTANTS;
  return {
    x: MOCK_CARD_LEFT_PX,
    y: MOCK_CARD_TOP_PX,
    left: MOCK_CARD_LEFT_PX,
    top: MOCK_CARD_TOP_PX,
    width: MOCK_CARD_WIDTH_PX,
    height: MOCK_CARD_HEIGHT_PX,
    right: MOCK_CARD_LEFT_PX + MOCK_CARD_WIDTH_PX,
    bottom: MOCK_CARD_TOP_PX + MOCK_CARD_HEIGHT_PX,
    toJSON: () => ({}),
  };
}

/** 构造全零默认矩形对象用于非热区元素。 */
function makeZeroRect(): DOMRect {
  return {
    x: 0,
    y: 0,
    left: 0,
    top: 0,
    width: 0,
    height: 0,
    right: 0,
    bottom: 0,
    toJSON: () => ({}),
  };
}

/** 安装对 data-hit-region="true" 元素返回非零尺寸的 getBoundingClientRect 模拟桩。 */
function mockHitRegionBoundingRects(): () => void {
  const spy = vi.spyOn(HTMLElement.prototype, "getBoundingClientRect").mockImplementation(function (
    this: HTMLElement,
  ) {
    return this.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR) ===
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE
      ? makeNonZeroRect()
      : makeZeroRect();
  });
  return () => spy.mockRestore();
}

/** 创建包裹确定性 MockBridge 并记录全部 RPC 调用历史的测试客户端。 */
function createSpiedMockBridge(): {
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
    mode: inner.mode,
    mockControls: controls,
    request: <M extends BridgeMethodName>(method: M, params: BridgeMethodMap[M]["params"]) => {
      calls.push({ method, params });
      return inner.request(method, params);
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return { client, controls, calls };
}

/** 在全局 window 上安装模拟 WKWebView messageHandler 并返回 postMessage 监听函数。 */
function installMockWebKitHandler(): ReturnType<typeof vi.fn<(message: string) => void>> {
  const postMessage = vi.fn<(message: string) => void>();
  window.webkit = {
    messageHandlers: {
      [BRIDGE_CONSTANTS.NATIVE_MESSAGE_HANDLER_NAME]: { postMessage },
    },
  };
  return postMessage;
}

/** 清理测试遗留的 window.webkit、全局接收器与 documentElement 样式属性。 */
function cleanupGlobalBrowserState(): void {
  Reflect.deleteProperty(window, "webkit");
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY);
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-appearance");
  document.documentElement.removeAttribute("data-wallpaper-tone");
  document.documentElement.removeAttribute("data-reduced-transparency");
  document.documentElement.removeAttribute("data-reduced-motion");
  document.documentElement.removeAttribute("data-render-surface");
}

describe("validators boundary enforcement", () => {
  it("accepts valid responses and rejects malformed response envelopes", () => {
    expect(
      isBridgeResponse({
        kind: "response",
        id: BRIDGE_INTEGRATION_CONSTANTS.FIRST_REQUEST_ID,
        ok: true,
        result: {},
      }),
    ).toBe(true);
    expect(
      isBridgeResponse({
        kind: "response",
        id: BRIDGE_INTEGRATION_CONSTANTS.FIRST_REQUEST_ID,
        ok: false,
        error: {
          code: "WIDGET_NOT_FOUND",
          message: BRIDGE_INTEGRATION_CONSTANTS.MISSING_WIDGET_MSG,
        },
      }),
    ).toBe(true);

    for (const candidate of INVALID_BRIDGE_RESPONSES) {
      expect(isBridgeResponse(candidate)).toBe(false);
    }
  });

  it("parses valid events and rejects malformed event envelopes and method results", () => {
    const validEvent = parseBridgeEvent({
      kind: "event",
      topic: BRIDGE_EVENT_TOPICS.THEME_UPDATED,
      payload: LIGHT_REDUCED_THEME,
      ts: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    });
    expect(validEvent?.topic).toBe(BRIDGE_EVENT_TOPICS.THEME_UPDATED);

    for (const candidate of INVALID_BRIDGE_EVENTS) {
      expect(parseBridgeEvent(candidate)).toBeNull();
    }

    expect(
      validateMethodResult(BRIDGE_METHODS.SIGNAL_REFRESH, { refreshedTopics: ["system.time"] }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.SIGNAL_REFRESH, { refreshedTopics: ["bad.topic"] }),
    ).toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.ACTION_INVOKE, { executed: true })).not.toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.ACTION_INVOKE, { executed: false })).toBeNull();
    expect(validateMethodResult(BRIDGE_METHODS.CANVAS_READY, { widgets: [] })).toBeNull();
  });
});

describe("createNativeBridge transport", () => {
  afterEach(() => {
    vi.useRealTimers();
    cleanupGlobalBrowserState();
  });

  it("posts JSON requests to webkit and settles success and error responses via __SD_BRIDGE__", async () => {
    const postMessage = installMockWebKitHandler();
    expect(hasNativeWebKitBridge()).toBe(true);
    const bridge = createNativeBridge();

    const dismissPromise = bridge.request(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {});
    expect(postMessage).toHaveBeenCalledTimes(1);
    const firstSent = postMessage.mock.calls[0]?.[0];
    expect(typeof firstSent).toBe("string");
    expect(JSON.parse(firstSent ?? "")).toEqual({
      kind: "request",
      id: BRIDGE_INTEGRATION_CONSTANTS.FIRST_REQUEST_ID,
      method: BRIDGE_METHODS.CANVAS_DISMISS_HUD,
      params: {},
    });

    const receiver = window[BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY];
    receiver?.receive({
      kind: "response",
      id: BRIDGE_INTEGRATION_CONSTANTS.FIRST_REQUEST_ID,
      ok: true,
      result: {},
    });
    await expect(dismissPromise).resolves.toEqual({});

    const lockPromise = bridge.request(BRIDGE_METHODS.WIDGET_SET_LOCKED, {
      widgetId: BRIDGE_INTEGRATION_CONSTANTS.MISSING_WIDGET_ID,
      locked: true,
    });
    receiver?.receive({
      kind: "response",
      id: BRIDGE_INTEGRATION_CONSTANTS.SECOND_REQUEST_ID,
      ok: false,
      error: {
        code: "WIDGET_NOT_FOUND",
        message: BRIDGE_INTEGRATION_CONSTANTS.MISSING_WIDGET_MSG,
      },
    });
    await expect(lockPromise).rejects.toMatchObject({
      name: "BridgeRpcError",
      code: "WIDGET_NOT_FOUND",
      message: BRIDGE_INTEGRATION_CONSTANTS.MISSING_WIDGET_MSG,
    });
    bridge.dispose();
  });

  it("rejects timed-out requests and dispatches subscribed events until unsubscribed", async () => {
    vi.useFakeTimers();
    installMockWebKitHandler();
    const bridge = createNativeBridge(BRIDGE_INTEGRATION_CONSTANTS.SHORT_TIMEOUT_MS);

    const timedOut = bridge.request(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {});
    const expectation = expect(timedOut).rejects.toBeInstanceOf(BridgeRpcError);
    vi.advanceTimersByTime(BRIDGE_INTEGRATION_CONSTANTS.TIMEOUT_ADVANCE_MS);
    await expectation;

    const receivedThemes: ThemeState[] = [];
    const unsubscribe = bridge.subscribe(BRIDGE_EVENT_TOPICS.THEME_UPDATED, (theme) => {
      receivedThemes.push(theme);
    });
    const receiver = window[BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY];
    receiver?.receive({
      kind: "event",
      topic: BRIDGE_EVENT_TOPICS.THEME_UPDATED,
      payload: LIGHT_REDUCED_THEME,
      ts: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    });
    receiver?.receive({
      kind: "event",
      topic: BRIDGE_INTEGRATION_CONSTANTS.UNKNOWN_TOPIC,
      payload: {},
      ts: 1,
    });
    expect(receivedThemes).toEqual([LIGHT_REDUCED_THEME]);

    unsubscribe();
    receiver?.receive({
      kind: "event",
      topic: BRIDGE_EVENT_TOPICS.THEME_UPDATED,
      payload: LIGHT_REDUCED_THEME,
      ts: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    });
    expect(receivedThemes).toHaveLength(1);

    bridge.dispose();
    expect(window[BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY]).toBeUndefined();
  });
});

describe("App end-to-end canvas integration", () => {
  afterEach(() => {
    cleanup();
    cleanupGlobalBrowserState();
  });

  it("loads fixture cards via canvas.ready, reports HitRegions, and toggles widget lock via menu", async () => {
    const restoreRects = mockHitRegionBoundingRects();
    const { client, controls, calls } = createSpiedMockBridge();
    try {
      render(<App bridgeClient={client} />);
      for (const eyebrow of BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_FIXTURE_EYEBROWS) {
        expect(await screen.findByText(eyebrow)).toBeTruthy();
      }
      expect(
        screen.getByRole("textbox", {
          name: BRIDGE_INTEGRATION_CONSTANTS.QUICK_NOTE_ARIA_LABEL,
        }),
      ).toBeTruthy();
      expect(calls.some((entry) => entry.method === BRIDGE_METHODS.CANVAS_READY)).toBe(true);

      await waitFor(() => {
        const lastReported = controls.getLastHitRegions();
        expect(lastReported.isDragging).toBe(false);
        expect(lastReported.regions.length).toBeGreaterThanOrEqual(
          BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_FIXTURE_WIDGET_IDS.length,
        );
      });

      const targetCard = screen.getByLabelText(BRIDGE_INTEGRATION_CONSTANTS.TEST_WIDGET_ARIA_LABEL);
      fireEvent.contextMenu(targetCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      const lockItem = await screen.findByRole("menuitem", {
        name: CONTEXT_MENU_CONSTANTS.LOCK_POSITION_LABEL,
      });
      fireEvent.click(lockItem);

      const expectedParams = JSON.stringify({
        widgetId: BRIDGE_INTEGRATION_CONSTANTS.TEST_WIDGET_ID,
        locked: true,
      });
      await waitFor(() => {
        expect(
          calls.some(
            (entry) =>
              entry.method === BRIDGE_METHODS.WIDGET_SET_LOCKED &&
              JSON.stringify(entry.params) === expectedParams,
          ),
        ).toBe(true);
      });
    } finally {
      restoreRects();
      client.dispose();
    }
  });

  it("dismisses HUD mode on both Escape key and blank backdrop click", async () => {
    const restoreRects = mockHitRegionBoundingRects();
    const { client, controls, calls } = createSpiedMockBridge();
    const selector = BRIDGE_INTEGRATION_CONSTANTS.HUD_BACKDROP_SELECTOR;
    try {
      const { container } = render(<App bridgeClient={client} />);
      await screen.findByLabelText(BRIDGE_INTEGRATION_CONSTANTS.TEST_WIDGET_ARIA_LABEL);

      act(() => {
        controls.setWindowMode("hud");
      });
      expect(container.querySelector(selector)).not.toBeNull();
      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => {
        expect(container.querySelector(selector)).toBeNull();
      });

      act(() => {
        controls.setWindowMode("hud");
      });
      const backdrop = container.querySelector(selector);
      expect(backdrop).not.toBeNull();
      if (backdrop !== null) {
        fireEvent.click(backdrop);
      }
      await waitFor(() => {
        expect(container.querySelector(selector)).toBeNull();
      });
      const dismissCalls = calls.filter(
        (entry) => entry.method === BRIDGE_METHODS.CANVAS_DISMISS_HUD,
      );
      expect(dismissCalls).toHaveLength(BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_DISMISS_CALL_COUNT);
    } finally {
      restoreRects();
      client.dispose();
    }
  });

  it("refreshes root Liquid Glass tokens immediately when theme.updated arrives", async () => {
    const restoreRects = mockHitRegionBoundingRects();
    const { client, controls } = createSpiedMockBridge();
    try {
      render(<App bridgeClient={client} />);
      await screen.findByLabelText(BRIDGE_INTEGRATION_CONSTANTS.TEST_WIDGET_ARIA_LABEL);

      const root = document.documentElement;
      await waitFor(() => {
        expect(root.style.getPropertyValue("--sd-glass-blur")).toBe(
          BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_DARK_BLUR,
        );
      });
      expect(root.style.getPropertyValue("--sd-glass-saturate")).toBe(
        BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_DARK_SATURATE,
      );

      act(() => {
        controls.setTheme(LIGHT_REDUCED_THEME);
      });
      await waitFor(() => {
        expect(root.style.getPropertyValue("--sd-glass-blur")).toBe(
          BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_REDUCED_BLUR,
        );
      });
      expect(root.style.getPropertyValue("--sd-glass-saturate")).toBe(
        BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_REDUCED_SATURATE,
      );
      expect(root.style.getPropertyValue("--sd-glass-bg")).toBe(
        BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_LIGHT_REDUCED_BG,
      );
      expect(root.style.getPropertyValue("--sd-accent")).toBe(LIGHT_REDUCED_THEME.accentColor);
      expect(root.dataset.appearance).toBe("light");
      expect(root.dataset.reducedTransparency).toBe("true");
      expect(root.dataset.reducedMotion).toBe("true");
    } finally {
      restoreRects();
      client.dispose();
    }
  });
});

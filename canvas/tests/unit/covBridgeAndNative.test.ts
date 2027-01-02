// 覆盖 Bridge 入口路由、单例生命周期与原生通道并发、事件分发及销毁异常边界。
import { BRIDGE_ENVELOPE_KINDS } from "@bridge/constants";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  BridgeRpcError,
  CANVAS_COMMANDS,
  createBridgeClient,
  createNativeBridge,
  getBridgeClient,
  hasNativeWebKitBridge,
  resetBridgeClient,
} from "@bridge/index";
import { canvasLogger } from "@bridge/logger";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import {
  cleanupNativeGlobals,
  expectBridgeErrorContaining,
  installMockWebKit,
  pushFromNative,
} from "./nativeBridgeTestSupport";

const TEST_REQUEST_ID_1 = "sd-req-1"; // 首个原生 RPC 请求编号
const TEST_REQUEST_ID_2 = "sd-req-2"; // 第二个原生 RPC 请求编号
const TEST_UNKNOWN_REQUEST_ID = "sd-req-999"; // 未登记的孤立响应请求编号
const TEST_EVENT_TS = 1_760_000_000_000; // 测试事件时间戳毫秒值
const TEST_PLUGIN_ID = "sys-monitor-1"; // 测试用 Rust 插件标识符
const TEST_PLUGIN_TOPIC = "plugin.sys-monitor-1.metrics"; // 测试用 Rust 插件信号主题
const TEST_WIDGET_ID = "w-project-pods"; // 测试用活跃组件标识符
const TEST_CUSTOM_ERROR_MSG = "custom native failure"; // 测试用原生失败错误文案
const TEST_POST_THROW_MSG = "webkit channel crashed"; // 模拟 postMessage 同步抛错文案
const TEST_SCOPE = "cov.bridge"; // 测试日志作用域标识
const TEST_SHORT_TIMEOUT_MS = 50; // 快速超时分支验证毫秒数
const TEST_INVALID_RECORDED_REASON = "recorded: expected boolean, got string"; // canvas.reportLog 非布尔响应的预期字段级诊断原因

/** 构造深拷贝后的标准桌面快照夹具对象。 */
function cloneDesktopSnapshot() {
  return structuredClone(desktopSnapshotFixture);
}

/** 创建调用 postMessage 时同步抛错的模拟原生消息通道并挂载至全局窗口。 */
function installThrowingWebKit(errorMessage: string): void {
  window.webkit = {
    messageHandlers: {
      [BRIDGE_CONSTANTS.NATIVE_MESSAGE_HANDLER_NAME]: {
        postMessage: () => {
          throw new Error(errorMessage);
        },
      },
    },
  };
}

describe("bridge/index client routing and singleton lifecycle", () => {
  afterEach(() => {
    resetBridgeClient();
    cleanupNativeGlobals();
  });

  it("creates mock bridge when webkit handler is missing and native bridge when available", () => {
    cleanupNativeGlobals();
    expect(hasNativeWebKitBridge()).toBe(false);
    const mockClient = createBridgeClient();
    expect(mockClient.mode).toBe("mock");
    mockClient.dispose();

    window.webkit = { messageHandlers: {} };
    expect(hasNativeWebKitBridge()).toBe(false);

    installMockWebKit();
    expect(hasNativeWebKitBridge()).toBe(true);
    const nativeClient = createBridgeClient();
    expect(nativeClient.mode).toBe("native");
    nativeClient.dispose();
  });

  it("caches singleton client via getBridgeClient and disposes cleanly on resetBridgeClient", () => {
    resetBridgeClient();
    const first = getBridgeClient();
    const second = getBridgeClient();
    expect(first).toBe(second);
    const disposeSpy = vi.spyOn(first, "dispose");
    resetBridgeClient();
    expect(disposeSpy).toHaveBeenCalledTimes(1);
    resetBridgeClient();
    const third = getBridgeClient();
    expect(third).not.toBe(first);
  });
});

describe("bridge/nativeBridge edge cases, events and convenience methods", () => {
  afterEach(() => {
    vi.restoreAllMocks();
    vi.useRealTimers();
    cleanupNativeGlobals();
    canvasLogger.clear();
  });

  it("rejects with INTERNAL_ERROR when transport is unavailable or postMessage throws", async () => {
    cleanupNativeGlobals();
    const bridge = createNativeBridge(TEST_SHORT_TIMEOUT_MS);
    await expect(bridge.request(BRIDGE_METHODS.CANVAS_READY, {})).rejects.toMatchObject({
      name: "BridgeRpcError",
      code: "INTERNAL_ERROR",
      message: BRIDGE_ERROR_MESSAGES.TRANSPORT_UNAVAILABLE,
    });

    installThrowingWebKit(TEST_POST_THROW_MSG);
    await expect(bridge.request(BRIDGE_METHODS.CANVAS_READY, {})).rejects.toThrow(
      TEST_POST_THROW_MSG,
    );
    bridge.dispose();
  });

  it("handles out-of-order concurrent requests, error responses, invalid results and unknown ids", async () => {
    installMockWebKit();
    const warnSpy = vi.spyOn(canvasLogger, "warn");
    const bridge = createNativeBridge();
    const p1 = bridge.request(BRIDGE_METHODS.CANVAS_REPORT_LOG, {
      level: "warn",
      scope: TEST_SCOPE,
      message: "m1",
    });
    const p2 = bridge.request(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {});

    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: TEST_UNKNOWN_REQUEST_ID,
      ok: true,
      result: {},
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: TEST_REQUEST_ID_2,
      ok: false,
      error: { code: "ACTION_FAILED", message: TEST_CUSTOM_ERROR_MSG },
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: TEST_REQUEST_ID_1,
      ok: true,
      result: { recorded: "not-boolean" },
    });

    await expect(p2).rejects.toEqual(new BridgeRpcError("ACTION_FAILED", TEST_CUSTOM_ERROR_MSG));
    const p1Error = await p1.catch((error: unknown) => error);
    expectBridgeErrorContaining(p1Error, "INTERNAL_ERROR", [
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      TEST_INVALID_RECORDED_REASON,
    ]);
    expect(warnSpy).toHaveBeenCalledWith(
      BRIDGE_CONSTANTS.LOGGER_SCOPE_VALIDATOR,
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      { method: BRIDGE_METHODS.CANVAS_REPORT_LOG, reason: TEST_INVALID_RECORDED_REASON },
    );
    bridge.dispose();
  });

  it("dispatches all 9 validated event topics, respects unsubscribe and warns on malformed envelopes", () => {
    installMockWebKit();
    const bridge = createNativeBridge();
    const snapshot = cloneDesktopSnapshot();
    const receivedTopics: string[] = [];

    const unsubSnapshot = bridge.subscribe(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, () => {
      receivedTopics.push(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, () => {
      receivedTopics.push(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.PLANNER_STATUS, () => {
      receivedTopics.push(BRIDGE_EVENT_TOPICS.PLANNER_STATUS);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, () => {
      receivedTopics.push(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.THEME_UPDATED, () => {
      receivedTopics.push(BRIDGE_EVENT_TOPICS.THEME_UPDATED);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS, () => {
      receivedTopics.push(BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.CANVAS_COMMAND, () => {
      receivedTopics.push(BRIDGE_EVENT_TOPICS.CANVAS_COMMAND);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED, () => {
      receivedTopics.push(BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED);
    });
    bridge.subscribe(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, () => {
      receivedTopics.push(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED);
    });

    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT,
      payload: snapshot,
      ts: TEST_EVENT_TS,
    });
    unsubSnapshot();
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT,
      payload: snapshot,
      ts: TEST_EVENT_TS,
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED,
      payload: { signal: "system.time", data: snapshot.signals["system.time"] },
      ts: TEST_EVENT_TS,
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.PLANNER_STATUS,
      payload: snapshot.plannerStatus,
      ts: TEST_EVENT_TS,
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED,
      payload: { mode: "hud" },
      ts: TEST_EVENT_TS,
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.THEME_UPDATED,
      payload: snapshot.theme,
      ts: TEST_EVENT_TS,
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
      payload: {
        sessionId: "s-1",
        turnId: "t-1",
        phase: "thinking",
        tool: null,
        callId: null,
        message: "thinking",
        stepIndex: 0,
        errorCode: null,
      },
      ts: TEST_EVENT_TS,
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.CANVAS_COMMAND,
      payload: { command: CANVAS_COMMANDS.OPEN_DRAWER },
      ts: TEST_EVENT_TS,
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED,
      payload: { topic: TEST_PLUGIN_TOPIC, data: { cpu: 12 }, ts: TEST_EVENT_TS },
      ts: TEST_EVENT_TS,
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED,
      payload: { plugins: snapshot.plugins, rustToolchain: snapshot.rustToolchain },
      ts: TEST_EVENT_TS,
    });
    pushFromNative({ kind: "invalid-envelope" });

    expect(receivedTopics).toEqual([
      BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT,
      BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED,
      BRIDGE_EVENT_TOPICS.PLANNER_STATUS,
      BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED,
      BRIDGE_EVENT_TOPICS.THEME_UPDATED,
      BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
      BRIDGE_EVENT_TOPICS.CANVAS_COMMAND,
      BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED,
      BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED,
    ]);
    expect(
      canvasLogger
        .getEntries()
        .some((item) => item.message === BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE),
    ).toBe(true);
    bridge.dispose();
  });

  it("routes all convenience RPC wrapper methods and rejects pending requests on dispose", async () => {
    const postSpy = installMockWebKit();
    const bridge = createNativeBridge();
    const rawCalls: Array<Promise<unknown> | undefined> = [
      bridge.reportLog?.({ level: "error", scope: TEST_SCOPE, message: "e" }),
      bridge.listPlugins?.(),
      bridge.approvePlugin?.(TEST_PLUGIN_ID),
      bridge.setPluginEnabled?.(TEST_PLUGIN_ID, true),
      bridge.removePlugin?.(TEST_PLUGIN_ID),
      bridge.scanLocalPlugins?.(),
      bridge.invokePluginCommand?.({ widgetId: TEST_WIDGET_ID, command: "refresh" }),
      bridge.updatePluginConfig?.({ pluginId: TEST_PLUGIN_ID, config: { unit: "celsius" } }),
      bridge.getPluginLogs?.({ pluginId: TEST_PLUGIN_ID }),
      bridge.rollbackPlugin?.({ pluginId: TEST_PLUGIN_ID }),
      bridge.updateWidgetAppearance?.({ widgetId: TEST_WIDGET_ID, appearance: null }),
      bridge.pickBackdropAsset?.({ widgetId: TEST_WIDGET_ID, mode: "file_picker" }),
      bridge.exportWidgetsPreset?.(),
      bridge.exportWidgetsPreset?.({ widgetIds: [TEST_WIDGET_ID] }),
    ];
    const calls = rawCalls.filter((item): item is Promise<unknown> => item !== undefined);

    expect(postSpy).toHaveBeenCalledTimes(calls.length);
    const methods = postSpy.mock.calls.map(
      ([raw]) => (JSON.parse(raw) as { method: string }).method,
    );
    expect(methods).toContain(BRIDGE_METHODS.PLUGIN_LIST);
    expect(methods).toContain(BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND);
    expect(methods).toContain(BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE);
    expect(methods).toContain(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS);

    bridge.dispose();
    expect(window[BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY]).toBeUndefined();
    for (const pending of calls) {
      await expect(pending).rejects.toMatchObject({
        code: "INTERNAL_ERROR",
        message: BRIDGE_ERROR_MESSAGES.DISPOSED,
      });
    }
  });

  it("handles fixed timeout, idle heartbeat renewal and max timeout expiration cleanly", async () => {
    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createNativeBridge(40, 60, 110, 50);

    const fixedReq = bridge.request(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {});
    const fixedCatch = fixedReq.catch((err: unknown) => err);
    vi.advanceTimersByTime(45);
    expect(await fixedCatch).toMatchObject({ code: "INTERNAL_ERROR" });

    const promptReq = bridge.request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
      sessionId: "s-timeout",
      message: "hi",
    });
    const promptCatch = promptReq.catch((err: unknown) => err);
    vi.advanceTimersByTime(45);
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
      payload: {
        sessionId: "s-timeout",
        turnId: "t-1",
        phase: "thinking",
        tool: null,
        callId: null,
        message: "alive",
        stepIndex: 0,
        errorCode: null,
      },
      ts: TEST_EVENT_TS,
    });
    vi.advanceTimersByTime(45);
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.EVENT,
      topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
      payload: {
        sessionId: "s-timeout",
        turnId: "t-1",
        phase: "thinking",
        tool: null,
        callId: null,
        message: "still alive",
        stepIndex: 1,
        errorCode: null,
      },
      ts: TEST_EVENT_TS + 1,
    });
    vi.advanceTimersByTime(30);
    expect(await promptCatch).toMatchObject({ code: "INTERNAL_ERROR" });

    const idleReq = bridge.request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
      sessionId: "s-idle",
      message: "idle",
    });
    const idleCatch = idleReq.catch((err: unknown) => err);
    vi.advanceTimersByTime(65);
    expect(await idleCatch).toMatchObject({ code: "INTERNAL_ERROR" });
    bridge.dispose();
  });
});

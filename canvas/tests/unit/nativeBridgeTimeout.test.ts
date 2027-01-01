// 验证原生 Bridge 默认 AI 长任务无超时、常规短 RPC 超时、自定义正数心跳续期与定时器彻底清理。
import { BRIDGE_CONSTANTS, BRIDGE_ENVELOPE_KINDS } from "@bridge/constants";
import {
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_METHODS,
  createNativeBridge,
  parseBridgeEvent,
} from "@bridge/index";
import { resolveRpcTimeoutPolicy } from "@bridge/nativeTimeout";
import { afterEach, describe, expect, it, vi } from "vitest";
import { NATIVE_BRIDGE_TIMEOUT_TEST_CONSTANTS as C } from "./nativeBridgeConstants";
import {
  cleanupNativeGlobals,
  cloneSnapshot,
  createShortTimeoutBridge,
  expectBridgeErrorContaining,
  installMockWebKit,
  makeAssistantProgressEvent,
  makeAssistantSuccessResult,
  makeMalformedAssistantProgressEvent,
  makePlannerStatusEvent,
  makePluginApproveResult,
  makePluginScanResult,
  makeSignalUpdatedEvent,
  makeSubmitPromptSuccessResult,
  pushFromNative,
  trackRejection,
} from "./nativeBridgeTestSupport";

describe("createNativeBridge tiered timeout and heartbeat renewal", () => {
  afterEach(() => {
    vi.useRealTimers();
    cleanupNativeGlobals();
  });

  it("disables idle and max timeouts by default for assistant.sendMessage and widget.submitPrompt", async () => {
    expect(BRIDGE_CONSTANTS.PROMPT_RPC_IDLE_TIMEOUT_MS).toBeNull();
    expect(BRIDGE_CONSTANTS.PROMPT_RPC_MAX_TIMEOUT_MS).toBeNull();
    const defaultConfig = {
      defaultTimeoutMs: BRIDGE_CONSTANTS.RPC_TIMEOUT_MS,
      promptIdleTimeoutMs: BRIDGE_CONSTANTS.PROMPT_RPC_IDLE_TIMEOUT_MS,
      maxPromptTimeoutMs: BRIDGE_CONSTANTS.PROMPT_RPC_MAX_TIMEOUT_MS,
      pluginBuildTimeoutMs: BRIDGE_CONSTANTS.PLUGIN_BUILD_RPC_TIMEOUT_MS,
    };
    const assistantPolicy = resolveRpcTimeoutPolicy(
      BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
      defaultConfig,
    );
    const submitPolicy = resolveRpcTimeoutPolicy(
      BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT,
      defaultConfig,
    );
    expect(assistantPolicy.idleTimeoutMs).toBeNull();
    expect(assistantPolicy.maxTimeoutMs).toBeNull();
    expect(submitPolicy.idleTimeoutMs).toBeNull();
    expect(submitPolicy.maxTimeoutMs).toBeNull();

    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createNativeBridge();

    const assistantPending = bridge.request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
      sessionId: C.SESSION_ID,
      message: C.PROMPT_TEXT,
    });
    const submitPending = bridge.request(BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT, {
      prompt: C.PROMPT_TEXT,
    });
    expect(vi.getTimerCount()).toBe(C.ZERO_TIMERS);
    vi.advanceTimersByTime(C.LONG_PENDING_WAIT_MS);
    await Promise.resolve();

    const expectedAssistant = makeAssistantSuccessResult();
    const expectedSubmit = makeSubmitPromptSuccessResult();
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: C.FIRST_REQUEST_ID,
      ok: true,
      result: expectedAssistant,
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: C.SECOND_REQUEST_ID,
      ok: true,
      result: expectedSubmit,
    });
    await expect(assistantPending).resolves.toEqual(expectedAssistant);
    await expect(submitPending).resolves.toEqual(expectedSubmit);
    expect(vi.getTimerCount()).toBe(C.ZERO_TIMERS);
    bridge.dispose();
  });

  it("treats Infinity timeout config as unlimited instead of firing timers immediately", async () => {
    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createNativeBridge(
      Number.POSITIVE_INFINITY,
      Number.POSITIVE_INFINITY,
      Number.POSITIVE_INFINITY,
    );

    const assistantPending = bridge.request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
      sessionId: C.SESSION_ID,
      message: C.PROMPT_TEXT,
    });
    const readyPending = bridge.request(BRIDGE_METHODS.CANVAS_READY, {});
    expect(vi.getTimerCount()).toBe(C.ZERO_TIMERS);
    vi.advanceTimersByTime(C.LONG_PENDING_WAIT_MS);
    await Promise.resolve();

    const expectedAssistant = makeAssistantSuccessResult();
    const expectedSnapshot = cloneSnapshot();
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: C.FIRST_REQUEST_ID,
      ok: true,
      result: expectedAssistant,
    });
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: C.SECOND_REQUEST_ID,
      ok: true,
      result: expectedSnapshot,
    });
    await expect(assistantPending).resolves.toEqual(expectedAssistant);
    await expect(readyPending).resolves.toEqual(expectedSnapshot);
    expect(vi.getTimerCount()).toBe(C.ZERO_TIMERS);
    bridge.dispose();
  });

  it("still times out canvas.ready and plugin.invokeCommand under default native bridge config", async () => {
    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createNativeBridge();

    const readyTracker = trackRejection(bridge.request(BRIDGE_METHODS.CANVAS_READY, {}));
    vi.advanceTimersByTime(C.CANVAS_READY_BEFORE_TIMEOUT_MS);
    await Promise.resolve();
    expect(readyTracker.settled()).toBe(false);
    vi.advanceTimersByTime(C.ONE_MILLISECOND);
    expectBridgeErrorContaining(await readyTracker.errorPromise, "INTERNAL_ERROR", [
      BRIDGE_METHODS.CANVAS_READY,
      C.EXPECTED_CANVAS_READY_TIMEOUT_DURATION,
    ]);

    const commandTracker = trackRejection(
      bridge.request(BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND, {
        widgetId: C.PLUGIN_WIDGET_ID,
        command: C.PLUGIN_COMMAND_NAME,
      }),
    );
    vi.advanceTimersByTime(C.PLUGIN_COMMAND_BEFORE_TIMEOUT_MS);
    await Promise.resolve();
    expect(commandTracker.settled()).toBe(false);
    vi.advanceTimersByTime(C.ONE_MILLISECOND);
    expectBridgeErrorContaining(await commandTracker.errorPromise, "INTERNAL_ERROR", [
      BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND,
      C.EXPECTED_PLUGIN_COMMAND_TIMEOUT_DURATION,
    ]);
    expect(vi.getTimerCount()).toBe(C.ZERO_TIMERS);
    bridge.dispose();
  });

  it("renews assistant.sendMessage idle window on valid assistant.progress heartbeats and resolves", async () => {
    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createShortTimeoutBridge();

    const pending = bridge.request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
      sessionId: C.SESSION_ID,
      message: C.PROMPT_TEXT,
    });
    vi.advanceTimersByTime(C.HEARTBEAT_STEP_MS);
    pushFromNative(makeAssistantProgressEvent(0));
    vi.advanceTimersByTime(C.HEARTBEAT_STEP_MS);
    pushFromNative(makeAssistantProgressEvent(1));
    vi.advanceTimersByTime(C.HEARTBEAT_STEP_MS);

    const expectedResult = makeAssistantSuccessResult();
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: C.FIRST_REQUEST_ID,
      ok: true,
      result: expectedResult,
    });
    await expect(pending).resolves.toEqual(expectedResult);
    vi.advanceTimersByTime(C.PAST_MAX_ADVANCE_MS);
    expect(vi.getTimerCount()).toBe(C.ZERO_TIMERS);
    bridge.dispose();
  });

  it("renews widget.submitPrompt idle window on valid planner.status heartbeats and resolves", async () => {
    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createShortTimeoutBridge();

    const pending = bridge.request(BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT, {
      prompt: C.PROMPT_TEXT,
    });
    vi.advanceTimersByTime(C.HEARTBEAT_STEP_MS);
    pushFromNative(makePlannerStatusEvent(C.FIRST_REQUEST_ID));
    vi.advanceTimersByTime(C.HEARTBEAT_STEP_MS);
    pushFromNative(makePlannerStatusEvent(C.FIRST_REQUEST_ID));
    vi.advanceTimersByTime(C.HEARTBEAT_STEP_MS);

    const expectedResult = makeSubmitPromptSuccessResult();
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: C.FIRST_REQUEST_ID,
      ok: true,
      result: expectedResult,
    });
    await expect(pending).resolves.toEqual(expectedResult);
    expect(vi.getTimerCount()).toBe(C.ZERO_TIMERS);
    bridge.dispose();
  });

  it("isolates heartbeat topics and ignores malformed progress events without renewing idle timeout", async () => {
    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createShortTimeoutBridge();

    const tracker = trackRejection(
      bridge.request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
        sessionId: C.SESSION_ID,
        message: C.PROMPT_TEXT,
      }),
    );
    vi.advanceTimersByTime(C.MID_WINDOW_STEP_MS);
    const plannerEvent = makePlannerStatusEvent(C.FIRST_REQUEST_ID);
    const signalEvent = makeSignalUpdatedEvent();
    const malformedEvent = makeMalformedAssistantProgressEvent();
    expect(parseBridgeEvent(plannerEvent)).not.toBeNull();
    expect(parseBridgeEvent(signalEvent)).not.toBeNull();
    expect(parseBridgeEvent(malformedEvent)).toBeNull();
    pushFromNative(plannerEvent);
    pushFromNative(signalEvent);
    pushFromNative(malformedEvent);
    vi.advanceTimersByTime(C.MID_WINDOW_STEP_MS);

    expectBridgeErrorContaining(await tracker.errorPromise, "INTERNAL_ERROR", [
      BRIDGE_ERROR_MESSAGES.TIMEOUT,
      BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
      BRIDGE_ERROR_MESSAGES.TIMEOUT_IDLE_SUFFIX,
      C.EXPECTED_IDLE_TIMEOUT_DURATION,
    ]);
    bridge.dispose();
  });

  it("enforces maxPromptTimeoutMs hard ceiling even under continuous valid heartbeats", async () => {
    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createShortTimeoutBridge();

    const tracker = trackRejection(
      bridge.request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
        sessionId: C.SESSION_ID,
        message: C.PROMPT_TEXT,
      }),
    );
    for (let tick = 0; tick < C.HIGH_FREQ_HEARTBEAT_TICKS; tick += 1) {
      vi.advanceTimersByTime(C.HIGH_FREQ_HEARTBEAT_STEP_MS);
      if (tick < C.HIGH_FREQ_HEARTBEAT_TICKS - 1) {
        pushFromNative(makeAssistantProgressEvent(tick));
      }
    }

    expectBridgeErrorContaining(await tracker.errorPromise, "INTERNAL_ERROR", [
      BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
      BRIDGE_ERROR_MESSAGES.TIMEOUT_MAX_PREFIX,
      C.EXPECTED_MAX_TIMEOUT_DURATION,
    ]);
    expect(vi.getTimerCount()).toBe(C.ZERO_TIMERS);
    bridge.dispose();
  });

  it("applies default 150s pluginBuildTimeoutMs to plugin.scanLocal and plugin.approve", async () => {
    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createNativeBridge();

    const scanOk = bridge.request(BRIDGE_METHODS.PLUGIN_SCAN_LOCAL, {});
    vi.advanceTimersByTime(C.PLUGIN_MID_RESPONSE_MS);
    const scanResult = makePluginScanResult();
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: C.FIRST_REQUEST_ID,
      ok: true,
      result: scanResult,
    });
    await expect(scanOk).resolves.toEqual(scanResult);

    const approveTracker = trackRejection(
      bridge.request(BRIDGE_METHODS.PLUGIN_APPROVE, { pluginId: C.PLUGIN_ID }),
    );
    vi.advanceTimersByTime(C.PLUGIN_BEFORE_BUILD_TIMEOUT_MS);
    await Promise.resolve();
    expect(approveTracker.settled()).toBe(false);
    vi.advanceTimersByTime(C.ONE_MILLISECOND);
    expectBridgeErrorContaining(await approveTracker.errorPromise, "INTERNAL_ERROR", [
      BRIDGE_METHODS.PLUGIN_APPROVE,
      C.EXPECTED_PLUGIN_TIMEOUT_DURATION,
    ]);
    bridge.dispose();
  });

  it("times out plugin.scanLocal at 150s and resolves plugin.approve beyond default 10s", async () => {
    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createNativeBridge();

    const scanTracker = trackRejection(bridge.request(BRIDGE_METHODS.PLUGIN_SCAN_LOCAL, {}));
    vi.advanceTimersByTime(C.PLUGIN_BEFORE_BUILD_TIMEOUT_MS);
    await Promise.resolve();
    expect(scanTracker.settled()).toBe(false);
    vi.advanceTimersByTime(C.ONE_MILLISECOND);
    expectBridgeErrorContaining(await scanTracker.errorPromise, "INTERNAL_ERROR", [
      BRIDGE_METHODS.PLUGIN_SCAN_LOCAL,
      C.EXPECTED_PLUGIN_TIMEOUT_DURATION,
    ]);

    const approveOk = bridge.request(BRIDGE_METHODS.PLUGIN_APPROVE, { pluginId: C.PLUGIN_ID });
    vi.advanceTimersByTime(C.PLUGIN_MID_RESPONSE_MS);
    const approveResult = makePluginApproveResult();
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: C.SECOND_REQUEST_ID,
      ok: true,
      result: approveResult,
    });
    await expect(approveOk).resolves.toEqual(approveResult);
    bridge.dispose();
  });

  it("formats regular RPC timeout errors with method name and leaves no timers after settlement or dispose", async () => {
    vi.useFakeTimers();
    installMockWebKit();
    const bridge = createShortTimeoutBridge();

    const regularTracker = trackRejection(bridge.request(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {}));
    vi.advanceTimersByTime(C.SHORT_DEFAULT_TIMEOUT_MS);
    expectBridgeErrorContaining(await regularTracker.errorPromise, "INTERNAL_ERROR", [
      BRIDGE_METHODS.CANVAS_DISMISS_HUD,
      C.EXPECTED_DEFAULT_TIMEOUT_DURATION,
    ]);

    const onFail = vi.fn();
    const failPromise = bridge
      .request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
        sessionId: C.SESSION_ID,
        message: C.PROMPT_TEXT,
      })
      .catch((error: unknown) => onFail(error));
    pushFromNative({
      kind: BRIDGE_ENVELOPE_KINDS.RESPONSE,
      id: C.SECOND_REQUEST_ID,
      ok: false,
      error: { code: "LLM_UNAVAILABLE", message: C.BACKEND_ERROR_MESSAGE },
    });
    await failPromise;
    vi.advanceTimersByTime(C.PAST_MAX_ADVANCE_MS);
    expect(onFail).toHaveBeenCalledTimes(C.EXPECTED_SINGLE_CALLBACK_COUNT);
    expect(vi.getTimerCount()).toBe(C.ZERO_TIMERS);

    const onDisposed = vi.fn();
    const disposedPromise = bridge
      .request(BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE, {
        sessionId: C.SESSION_ID,
        message: C.PROMPT_TEXT,
      })
      .catch((error: unknown) => onDisposed(error));
    bridge.dispose();
    await disposedPromise;
    expectBridgeErrorContaining(onDisposed.mock.calls[0]?.[0], "INTERNAL_ERROR", [
      BRIDGE_ERROR_MESSAGES.DISPOSED,
    ]);
    vi.advanceTimersByTime(C.PAST_MAX_ADVANCE_MS);
    expect(onDisposed).toHaveBeenCalledTimes(C.EXPECTED_SINGLE_CALLBACK_COUNT);
    expect(vi.getTimerCount()).toBe(C.ZERO_TIMERS);
  });
});

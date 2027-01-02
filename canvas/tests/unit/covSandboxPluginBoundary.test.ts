// 覆盖 sandboxPluginBoundary 的双向插件命令白名单校验、超时裁剪、错误映射与指针转发分支。
import { canvasLogger } from "@bridge/logger";
import { BridgeRpcError } from "@bridge/nativeBridge";
import type {
  PluginInvokeCommandParams,
  PluginInvokeCommandResult,
  SandboxWidgetInstance,
  SignalsMap,
} from "@bridge/types";
import { SANDBOX_CONSTANTS, SANDBOX_MESSAGE_TYPES } from "@widgets/sandbox/constants";
import {
  type SandboxBoundaryContext,
  type SandboxPointerEvent,
  dispatchSandboxMessage,
} from "@widgets/sandbox/sandboxBoundaryHandlers";
import {
  handleSandboxPluginInvoke,
  handleSandboxPointer,
} from "@widgets/sandbox/sandboxPluginBoundary";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const CHANNEL_TOKEN = "sd-sb-plugin-token"; // 测试用沙箱信道令牌
const CALL_ID = "sd-pc-1"; // 测试用双向插件命令调用编号
const VALID_SHA256 = "c".repeat(64); // 合法 64 位摘要
const SAMPLE_TS = 1_760_000_000_000; // 测试时间戳

/** 创建捕获 postMessage 封包的模拟子窗口对象。 */
function createMockFrameWindow() {
  const posted: Array<{ payload: Record<string, unknown>; targetOrigin: string }> = [];
  const frameWindow = {
    postMessage: (payload: Record<string, unknown>, targetOrigin: string) => {
      posted.push({ payload, targetOrigin });
    },
  } as unknown as Window;
  return { frameWindow, posted };
}

/** 构造具备指定插件命令能力的沙箱边界测试上下文。 */
function createPluginBoundaryContext(
  overrides?: Partial<SandboxBoundaryContext> & {
    capabilities?: Partial<SandboxWidgetInstance["capabilities"]>;
  },
): SandboxBoundaryContext {
  const widget: SandboxWidgetInstance = {
    id: "w-sb-plugin",
    title: "插件沙箱",
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid: { x: 0, y: 0, w: 4, h: 2 },
    priorityScore: 0.9,
    userPrompt: null,
    capabilities: {
      subscriptions: [],
      pluginCommands: ["refresh"],
      actions: [],
      storage: false,
      ...overrides?.capabilities,
    },
    state: {},
    version: 1,
    createdAt: SAMPLE_TS,
    updatedAt: SAMPLE_TS,
    lastInteractedAt: SAMPLE_TS,
    sandbox: {
      bundleVersion: 1,
      html: "<div>plugin</div>",
      cspProfile: "strict_no_network",
      auditedAt: SAMPLE_TS,
      contentHash: VALID_SHA256,
    },
  };
  return {
    widget,
    signals: structuredClone(desktopSnapshotFixture.signals) as SignalsMap,
    pluginSignals: {},
    subscribedTopics: new Set<string>(),
    lastPushedSignals: {},
    isPointerRelayBlocked: false,
    onInvokeAction: vi.fn(() => Promise.resolve()),
    onUpdateState: vi.fn(() => Promise.resolve()),
    ...overrides,
  };
}

describe("sandboxPluginBoundary plugin invoke and pointer relay guards", () => {
  afterEach(() => {
    canvasLogger.clear();
  });

  it("rejects invalid callId, command, capability, params and unavailable host callback", () => {
    const { frameWindow, posted } = createMockFrameWindow();
    const ctx = createPluginBoundaryContext();

    handleSandboxPluginInvoke(frameWindow, CHANNEL_TOKEN, { callId: "", command: "refresh" }, ctx);
    expect(posted).toHaveLength(0);

    handleSandboxPluginInvoke(
      frameWindow,
      CHANNEL_TOKEN,
      { callId: CALL_ID, command: "INVALID CMD!" },
      ctx,
    );
    expect(posted[0]?.payload).toMatchObject({
      type: SANDBOX_MESSAGE_TYPES.PLUGIN_RESULT,
      ok: false,
      error: { code: SANDBOX_CONSTANTS.ERROR_CODE_INVALID_PARAMS },
    });

    handleSandboxPluginInvoke(
      frameWindow,
      CHANNEL_TOKEN,
      { callId: CALL_ID, command: "reset_baseline" },
      ctx,
    );
    expect(posted[1]?.payload).toMatchObject({
      ok: false,
      error: { code: SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED },
    });

    handleSandboxPluginInvoke(
      frameWindow,
      CHANNEL_TOKEN,
      { callId: CALL_ID, command: "refresh", params: ["not-record"] },
      ctx,
    );
    expect(posted[2]?.payload).toMatchObject({
      ok: false,
      error: { code: SANDBOX_CONSTANTS.ERROR_CODE_INVALID_PARAMS },
    });

    handleSandboxPluginInvoke(
      frameWindow,
      CHANNEL_TOKEN,
      { callId: CALL_ID, command: "refresh" },
      ctx,
    );
    expect(posted[3]?.payload).toMatchObject({
      ok: false,
      error: {
        code: SANDBOX_CONSTANTS.ERROR_CODE_PLUGIN_COMMAND_FAILED,
        message: SANDBOX_CONSTANTS.ERROR_MSG_PLUGIN_COMMAND_UNAVAILABLE,
      },
    });
  });

  it("clamps timeoutMs, forwards invoke success and maps BridgeRpcError, Error and non-Error failures", async () => {
    const { frameWindow, posted } = createMockFrameWindow();
    const capturedParams: PluginInvokeCommandParams[] = [];
    const invokeMock = vi
      .fn<(params: PluginInvokeCommandParams) => Promise<PluginInvokeCommandResult>>()
      .mockImplementationOnce((params) => {
        capturedParams.push(params);
        return Promise.resolve({
          pluginId: "sys-monitor-1",
          command: params.command,
          data: { ok: true },
          durationMs: 11,
        });
      })
      .mockImplementationOnce((params) => {
        capturedParams.push(params);
        return Promise.reject(new BridgeRpcError("PLUGIN_NOT_RUNNING", "stopped"));
      })
      .mockImplementationOnce(() => Promise.reject(new Error("generic failure")))
      .mockImplementationOnce(() => Promise.reject("raw failure"));

    const ctx = createPluginBoundaryContext({
      iframeRef: { current: { contentWindow: frameWindow } as unknown as HTMLIFrameElement },
      onInvokePluginCommand: invokeMock,
    });
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      {
        type: SANDBOX_MESSAGE_TYPES.PLUGIN_INVOKE,
        callId: "c1",
        command: "refresh",
        params: { force: true },
        timeoutMs: 999_999,
      },
      ctx,
    );
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      {
        type: SANDBOX_MESSAGE_TYPES.PLUGIN_INVOKE,
        callId: "c2",
        command: "refresh",
        timeoutMs: 10,
      },
      ctx,
    );
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.PLUGIN_INVOKE, callId: "c3", command: "refresh" },
      ctx,
    );
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.PLUGIN_INVOKE, callId: "c4", command: "refresh" },
      ctx,
    );

    await Promise.resolve();
    await Promise.resolve();

    expect(capturedParams[0]).toEqual({
      widgetId: "w-sb-plugin",
      command: "refresh",
      params: { force: true },
      timeoutMs: SANDBOX_CONSTANTS.PLUGIN_INVOKE_MAX_TIMEOUT_MS,
    });
    expect(capturedParams[1]).toEqual({
      widgetId: "w-sb-plugin",
      command: "refresh",
      timeoutMs: SANDBOX_CONSTANTS.PLUGIN_INVOKE_MIN_TIMEOUT_MS,
    });
    expect(posted[0]?.payload).toMatchObject({
      callId: "c1",
      ok: true,
      data: { ok: true },
      durationMs: 11,
    });
    expect(posted[1]?.payload).toMatchObject({
      callId: "c2",
      ok: false,
      error: { code: "PLUGIN_NOT_RUNNING", message: "stopped" },
    });
    expect(posted[2]?.payload).toMatchObject({
      callId: "c3",
      ok: false,
      error: {
        code: SANDBOX_CONSTANTS.ERROR_CODE_PLUGIN_COMMAND_FAILED,
        message: "generic failure",
      },
    });
    expect(posted[3]?.payload).toMatchObject({
      callId: "c4",
      ok: false,
      error: {
        code: SANDBOX_CONSTANTS.ERROR_CODE_PLUGIN_COMMAND_FAILED,
        message: "raw failure",
      },
    });
  });

  it("relays valid pointer coordinates and drops blocked or non-finite pointer payloads", () => {
    const { frameWindow } = createMockFrameWindow();
    const events: SandboxPointerEvent[] = [];
    const ctx = createPluginBoundaryContext({
      onSandboxPointer: (pointer) => events.push(pointer),
    });

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      {
        type: SANDBOX_MESSAGE_TYPES.POINTER,
        active: true,
        rx: 12,
        ry: 24,
        ratioX: 0.2,
        ratioY: 0.8,
      },
      ctx,
    );
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.POINTER, active: false },
      ctx,
    );
    handleSandboxPointer({ active: true, rx: Number.NaN, ry: 1, ratioX: 0.5, ratioY: 0.5 }, ctx);

    const blockedCtx = createPluginBoundaryContext({
      isPointerRelayBlocked: true,
      onSandboxPointer: (pointer) => events.push(pointer),
    });
    handleSandboxPointer({ active: true, rx: 10, ry: 20, ratioX: 0.5, ratioY: 0.5 }, blockedCtx);
    handleSandboxPointer({ active: false }, blockedCtx);

    expect(events).toEqual([
      { active: true, rx: 12, ry: 24, ratioX: 0.2, ratioY: 0.8 },
      { active: false },
      { active: false },
    ]);
  });

  it("drops async plugin invoke results when iframe unmounts or reloads before resolution", async () => {
    const staleFrame = createMockFrameWindow();
    const freshFrame = createMockFrameWindow();
    let resolveUnmounted: ((value: PluginInvokeCommandResult) => void) | undefined;
    let rejectReloaded: ((reason?: unknown) => void) | undefined;

    const unmountedRef = {
      current: { contentWindow: staleFrame.frameWindow } as unknown as HTMLIFrameElement | null,
    };
    const unmountedCtx = createPluginBoundaryContext({
      iframeRef: unmountedRef,
      onInvokePluginCommand: () =>
        new Promise<PluginInvokeCommandResult>((resolve) => {
          resolveUnmounted = resolve;
        }),
    });
    handleSandboxPluginInvoke(
      staleFrame.frameWindow,
      CHANNEL_TOKEN,
      { callId: "c-unmount", command: "refresh" },
      unmountedCtx,
    );
    unmountedRef.current = null;
    resolveUnmounted?.({
      pluginId: "sys-monitor-1",
      command: "refresh",
      data: { ok: true },
      durationMs: 5,
    });

    const reloadedRef = {
      current: { contentWindow: staleFrame.frameWindow } as unknown as HTMLIFrameElement | null,
    };
    const reloadedCtx = createPluginBoundaryContext({
      iframeRef: reloadedRef,
      onInvokePluginCommand: () =>
        new Promise<PluginInvokeCommandResult>((_, reject) => {
          rejectReloaded = reject;
        }),
    });
    handleSandboxPluginInvoke(
      staleFrame.frameWindow,
      CHANNEL_TOKEN,
      { callId: "c-reload", command: "refresh" },
      reloadedCtx,
    );
    reloadedRef.current = {
      contentWindow: freshFrame.frameWindow,
    } as unknown as HTMLIFrameElement;
    rejectReloaded?.(new Error("late failure"));

    const missingRefCtx = createPluginBoundaryContext({
      onInvokePluginCommand: () =>
        Promise.resolve({
          pluginId: "sys-monitor-1",
          command: "refresh",
          data: { ok: true },
          durationMs: 4,
        }),
    });
    handleSandboxPluginInvoke(
      staleFrame.frameWindow,
      CHANNEL_TOKEN,
      { callId: "c-no-ref", command: "refresh" },
      missingRefCtx,
    );

    await Promise.resolve();
    await Promise.resolve();

    expect(staleFrame.posted).toHaveLength(0);
    expect(freshFrame.posted).toHaveLength(0);
  });
});

// 覆盖 sandboxBoundaryHandlers 的主题推送、内置与插件信号订阅、私有存储、安全动作与健康遥测守卫。
import { canvasLogger } from "@bridge/logger";
import type { SandboxWidgetInstance, SignalsMap, ThemeState } from "@bridge/types";
import { SANDBOX_CONSTANTS, SANDBOX_MESSAGE_TYPES } from "@widgets/sandbox/constants";
import {
  type SandboxBoundaryContext,
  type SandboxHealthReport,
  dispatchSandboxMessage,
  postThemeToSandbox,
  postToSandboxWindow,
} from "@widgets/sandbox/sandboxBoundaryHandlers";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const CHANNEL_TOKEN = "sd-sb-cov-token"; // 测试用沙箱信道令牌
const PLUGIN_TOPIC = "plugin.sys-monitor-1.metrics"; // 测试用插件实时信号主题
const DENIED_PLUGIN_TOPIC = "plugin.other-plugin.metrics"; // 未声明权限的插件信号主题
const VALID_SHA256 = "b".repeat(64); // 合法 64 位摘要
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

/** 构造具备指定能力声明的沙箱边界测试上下文。 */
function createBoundaryContext(
  overrides?: Partial<SandboxBoundaryContext> & {
    capabilities?: Partial<SandboxWidgetInstance["capabilities"]>;
  },
): SandboxBoundaryContext {
  const widget: SandboxWidgetInstance = {
    id: "w-sb-cov",
    title: "沙箱监控",
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid: { x: 0, y: 0, w: 4, h: 2 },
    priorityScore: 0.9,
    userPrompt: null,
    capabilities: {
      subscriptions: ["system.time"],
      pluginSubscriptions: [PLUGIN_TOPIC],
      pluginCommands: ["refresh"],
      actions: ["copy_text"],
      storage: true,
      ...overrides?.capabilities,
    },
    state: { count: 1 },
    version: 1,
    createdAt: SAMPLE_TS,
    updatedAt: SAMPLE_TS,
    lastInteractedAt: SAMPLE_TS,
    sandbox: {
      bundleVersion: 1,
      html: "<div>sandbox</div>",
      cspProfile: "strict_no_network",
      auditedAt: SAMPLE_TS,
      contentHash: VALID_SHA256,
    },
  };
  return {
    widget,
    signals: structuredClone(desktopSnapshotFixture.signals) as SignalsMap,
    pluginSignals: {
      [PLUGIN_TOPIC]: { topic: PLUGIN_TOPIC, data: { cpuPercent: 32 }, ts: SAMPLE_TS },
    },
    subscribedTopics: new Set<string>(),
    lastPushedSignals: {},
    loggedRuntimeErrors: new Set<string>(),
    isPointerRelayBlocked: false,
    onInvokeAction: vi.fn(() => Promise.resolve()),
    onUpdateState: vi.fn(() => Promise.resolve()),
    ...overrides,
  };
}

describe("sandboxBoundaryHandlers post, subscribe, storage, action and health guards", () => {
  afterEach(() => {
    canvasLogger.clear();
  });

  it("handles null frameWindow safely and posts theme with and without appearanceSync", () => {
    expect(() => postToSandboxWindow(null, CHANNEL_TOKEN, { type: "x" })).not.toThrow();
    expect(() => postToSandboxWindow(undefined, CHANNEL_TOKEN, { type: "x" })).not.toThrow();
    expect(() =>
      postThemeToSandbox(null, CHANNEL_TOKEN, desktopSnapshotFixture.theme as ThemeState),
    ).not.toThrow();

    const { frameWindow, posted } = createMockFrameWindow();
    const fakeIframe = { contentWindow: frameWindow } as HTMLIFrameElement;
    postThemeToSandbox(fakeIframe, CHANNEL_TOKEN, desktopSnapshotFixture.theme as ThemeState);
    postThemeToSandbox(fakeIframe, CHANNEL_TOKEN, desktopSnapshotFixture.theme as ThemeState, {
      preset: "liquid_glass",
      cardInk: "light",
      hasBackdrop: false,
      density: "comfortable",
      cssVars: {},
    });

    expect(posted).toHaveLength(2);
    expect(posted[0]?.payload.type).toBe(SANDBOX_MESSAGE_TYPES.THEME);
    expect(posted[0]?.payload.appearanceSync).toBeUndefined();
    expect(posted[1]?.payload.appearanceSync).toBeDefined();
  });

  it("validates builtin and plugin signal subscriptions, unsubscriptions and unauthorized topics", () => {
    const { frameWindow, posted } = createMockFrameWindow();
    const ctx = createBoundaryContext();

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.SUBSCRIBE, topic: "system.time" },
      ctx,
    );
    expect(ctx.subscribedTopics.has("system.time")).toBe(true);
    expect(posted[0]?.payload.type).toBe(SANDBOX_MESSAGE_TYPES.SIGNAL);

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.SUBSCRIBE, topic: "ports.listening" },
      ctx,
    );
    expect(posted[1]?.payload).toMatchObject({
      type: SANDBOX_MESSAGE_TYPES.ERROR,
      code: SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
    });

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.SUBSCRIBE, topic: PLUGIN_TOPIC },
      ctx,
    );
    expect(ctx.subscribedTopics.has(PLUGIN_TOPIC)).toBe(true);
    expect(posted[2]?.payload).toMatchObject({
      type: SANDBOX_MESSAGE_TYPES.SIGNAL,
      topic: PLUGIN_TOPIC,
      data: { cpuPercent: 32 },
    });

    const ctxWithoutFrame = createBoundaryContext({ pluginSignals: {} });
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.SUBSCRIBE, topic: PLUGIN_TOPIC },
      ctxWithoutFrame,
    );
    expect(ctxWithoutFrame.subscribedTopics.has(PLUGIN_TOPIC)).toBe(true);
    expect(posted).toHaveLength(3);

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.SUBSCRIBE, topic: DENIED_PLUGIN_TOPIC },
      ctx,
    );
    expect(posted[3]?.payload).toMatchObject({
      type: SANDBOX_MESSAGE_TYPES.ERROR,
      code: SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
    });

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.SUBSCRIBE, topic: "not-a-valid-topic" },
      ctx,
    );
    expect(posted[4]?.payload).toMatchObject({
      type: SANDBOX_MESSAGE_TYPES.ERROR,
      code: SANDBOX_CONSTANTS.ERROR_CODE_INVALID_PARAMS,
    });

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.UNSUBSCRIBE, topic: PLUGIN_TOPIC },
      ctx,
    );
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.UNSUBSCRIBE, topic: "invalid" },
      ctx,
    );
    expect(ctx.subscribedTopics.has(PLUGIN_TOPIC)).toBe(false);
    expect(ctx.lastPushedSignals[PLUGIN_TOPIC]).toBeUndefined();
  });

  it("enforces storage capability rollback, patch validation and action whitelisting", () => {
    const { frameWindow, posted } = createMockFrameWindow();
    const deniedStorageCtx = createBoundaryContext({ capabilities: { storage: false } });
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.STORAGE_SET, patch: { a: 1 } },
      deniedStorageCtx,
    );
    expect(posted[0]?.payload).toMatchObject({
      type: SANDBOX_MESSAGE_TYPES.ERROR,
      code: SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
    });
    expect(posted[1]?.payload).toMatchObject({
      type: SANDBOX_MESSAGE_TYPES.STORAGE_SYNC,
      state: { count: 1 },
    });

    const ctx = createBoundaryContext();
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.STORAGE_SET, patch: "not-an-object" },
      ctx,
    );
    expect(posted[2]?.payload).toMatchObject({
      type: SANDBOX_MESSAGE_TYPES.ERROR,
      code: SANDBOX_CONSTANTS.ERROR_CODE_INVALID_PARAMS,
    });

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.STORAGE_SET, patch: { count: 2 } },
      ctx,
    );
    expect(ctx.onUpdateState).toHaveBeenCalledWith("w-sb-cov", { count: 2 });

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.ACTION, action: { type: "exec_shell" } },
      ctx,
    );
    expect(posted[3]?.payload).toMatchObject({
      type: SANDBOX_MESSAGE_TYPES.ERROR,
      code: SANDBOX_CONSTANTS.ERROR_CODE_ACTION_FORBIDDEN,
    });

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      {
        type: SANDBOX_MESSAGE_TYPES.ACTION,
        action: { type: "open_in_iterm2", directoryPath: "/" },
      },
      ctx,
    );
    expect(posted[4]?.payload).toMatchObject({
      type: SANDBOX_MESSAGE_TYPES.ERROR,
      code: SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
    });

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      { type: SANDBOX_MESSAGE_TYPES.ACTION, action: { type: "copy_text", text: "ok" } },
      ctx,
    );
    expect(ctx.onInvokeAction).toHaveBeenCalledWith("w-sb-cov", { type: "copy_text", text: "ok" });
  });

  it("validates health reports, deduplicates runtime error logs and ignores unknown message types", () => {
    const { frameWindow } = createMockFrameWindow();
    const reports: SandboxHealthReport[] = [];
    const ctx = createBoundaryContext({
      onReportHealth: (health) => reports.push(health),
    });

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      {
        type: SANDBOX_MESSAGE_TYPES.HEALTH,
        runtimeError: 123,
        isBlank: false,
        isOverflowing: false,
      },
      ctx,
    );
    expect(reports).toHaveLength(0);

    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      {
        type: SANDBOX_MESSAGE_TYPES.HEALTH,
        runtimeError: "   ",
        isBlank: false,
        isOverflowing: true,
      },
      ctx,
    );
    const longErr = "e".repeat(SANDBOX_CONSTANTS.HEALTH_MAX_ERROR_LENGTH + 30);
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      {
        type: SANDBOX_MESSAGE_TYPES.HEALTH,
        runtimeError: longErr,
        isBlank: true,
        isOverflowing: false,
      },
      ctx,
    );
    dispatchSandboxMessage(
      frameWindow,
      CHANNEL_TOKEN,
      {
        type: SANDBOX_MESSAGE_TYPES.HEALTH,
        runtimeError: longErr,
        isBlank: true,
        isOverflowing: false,
      },
      ctx,
    );
    dispatchSandboxMessage(frameWindow, CHANNEL_TOKEN, { type: "sd:unknown" }, ctx);

    expect(reports).toHaveLength(3);
    expect(reports[0]?.runtimeError).toBeNull();
    expect(reports[1]?.runtimeError?.length).toBe(SANDBOX_CONSTANTS.HEALTH_MAX_ERROR_LENGTH);
    const loggedErrors = canvasLogger
      .getEntries()
      .filter((entry) => entry.scope === SANDBOX_CONSTANTS.RUNTIME_ERROR_LOG_SCOPE);
    expect(loggedErrors).toHaveLength(1);
  });
});

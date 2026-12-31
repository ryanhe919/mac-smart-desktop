// 提供原生 Bridge 分级超时与心跳续期单元测试共用的模拟 WebKit 句柄、封包构造器与断言辅助函数。
import { BRIDGE_ENVELOPE_KINDS } from "@bridge/constants";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_EVENT_TOPICS,
  BridgeRpcError,
  createNativeBridge,
} from "@bridge/index";
import type {
  AssistantSendMessageResult,
  BridgeMethodMap,
  PluginApproveResult,
  PluginScanLocalResult,
  RustPluginSummary,
  RustToolchainStatus,
  StateSnapshot,
} from "@bridge/types";
import { expect, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { NATIVE_BRIDGE_TIMEOUT_TEST_CONSTANTS as C } from "./nativeBridgeConstants";

/** 在全局 window 上安装模拟 WKWebView messageHandler 并返回 postMessage 监听函数。 */
export function installMockWebKit(): ReturnType<typeof vi.fn<(message: string) => void>> {
  const postMessage = vi.fn<(message: string) => void>();
  window.webkit = {
    messageHandlers: {
      [BRIDGE_CONSTANTS.NATIVE_MESSAGE_HANDLER_NAME]: { postMessage },
    },
  };
  return postMessage;
}

/** 清理单测遗留的全局 webkit 句柄与原生桥接接收器。 */
export function cleanupNativeGlobals(): void {
  Reflect.deleteProperty(window, "webkit");
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY);
}

/** 向已挂载的全局原生桥接接收器投递一条入站封包。 */
export function pushFromNative(envelope: unknown): void {
  const receiver = window[BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY];
  if (receiver === undefined) {
    throw new Error("Expected global __SD_BRIDGE__ receiver to be mounted");
  }
  receiver.receive(envelope);
}

/** 返回共享桌面快照夹具的深拷贝对象。 */
export function cloneSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

/** 构造通过契约校验的合法 assistant.progress 心跳事件封包。 */
export function makeAssistantProgressEvent(stepIndex: number): Record<string, unknown> {
  return {
    kind: BRIDGE_ENVELOPE_KINDS.EVENT,
    topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
    payload: {
      sessionId: C.SESSION_ID,
      turnId: C.TURN_ID,
      phase: "tool_running",
      stepIndex,
      tool: null,
      callId: null,
      message: C.PROGRESS_MSG,
      errorCode: null,
    },
    ts: C.VALID_TS_MS + stepIndex,
  };
}

/** 构造通过契约校验的合法 planner.status 心跳事件封包。 */
export function makePlannerStatusEvent(requestId: string): Record<string, unknown> {
  return {
    kind: BRIDGE_ENVELOPE_KINDS.EVENT,
    topic: BRIDGE_EVENT_TOPICS.PLANNER_STATUS,
    payload: {
      state: "generating",
      requestId,
      targetWidgetId: null,
      message: C.PLANNER_MSG,
      errorCode: null,
    },
    ts: C.VALID_TS_MS,
  };
}

/** 构造通过契约校验的合法 signal.updated 非心跳事件封包。 */
export function makeSignalUpdatedEvent(): Record<string, unknown> {
  return {
    kind: BRIDGE_ENVELOPE_KINDS.EVENT,
    topic: BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED,
    payload: {
      signal: "system.time",
      data: { now: C.VALID_TS_MS, timezone: C.SYSTEM_TIME_TZ, isoDate: C.SYSTEM_TIME_ISO_DATE },
    },
    ts: C.VALID_TS_MS,
  };
}

/** 构造带非法 phase 的畸形 assistant.progress 事件封包用于验证防误续期。 */
export function makeMalformedAssistantProgressEvent(): Record<string, unknown> {
  return {
    kind: BRIDGE_ENVELOPE_KINDS.EVENT,
    topic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
    payload: {
      sessionId: C.SESSION_ID,
      turnId: C.TURN_ID,
      phase: C.INVALID_PROGRESS_PHASE,
      stepIndex: 0,
      tool: null,
      callId: null,
      message: C.PROGRESS_MSG,
      errorCode: null,
    },
    ts: C.VALID_TS_MS,
  };
}

/** 构造通过契约校验的合法 assistant.sendMessage 成功响应结果。 */
export function makeAssistantSuccessResult(): AssistantSendMessageResult {
  return {
    sessionId: C.SESSION_ID,
    turnId: C.TURN_ID,
    reply: C.ASSISTANT_REPLY,
    toolCalls: [],
    canUndo: false,
    visualScore: null,
    pendingConfirmation: null,
    snapshot: cloneSnapshot(),
  };
}

/** 构造通过契约校验的合法 widget.submitPrompt 成功响应结果。 */
export function makeSubmitPromptSuccessResult(): BridgeMethodMap["widget.submitPrompt"]["result"] {
  return { widgetId: C.CREATED_WIDGET_ID, snapshot: cloneSnapshot() };
}

/** 构造通过契约校验的合法 Rust 工具链状态测试对象。 */
function makeToolchainStatus(): RustToolchainStatus {
  return {
    available: true,
    rustcPath: C.RUSTC_PATH,
    rustcVersion: C.RUSTC_VERSION,
    cargoPath: C.CARGO_PATH,
    cargoVersion: C.CARGO_VERSION,
    installHint: C.INSTALL_HINT,
    checkedAt: C.VALID_TS_MS,
  };
}

/** 构造通过契约校验的合法 Rust 插件摘要对象。 */
function makeApprovedPluginSummary(): RustPluginSummary {
  return {
    id: C.PLUGIN_ID,
    name: C.PLUGIN_NAME,
    description: C.PLUGIN_DESC,
    version: C.PLUGIN_VERSION,
    buildKind: "rustc_single",
    source: "local",
    topics: [C.PLUGIN_TOPIC],
    permissions: {
      readSystemMetrics: true,
      readFilesystemPaths: [],
      networkLocalhost: false,
      spawnSubprocess: false,
    },
    intervalMs: C.PLUGIN_INTERVAL_MS,
    approvalState: "approved",
    enabled: true,
    status: "running",
    sourceHash: C.PLUGIN_SOURCE_HASH,
    sourcePreview: C.PLUGIN_SOURCE_PREVIEW,
    lastError: null,
    lastSignalAt: C.VALID_TS_MS,
    createdAt: C.VALID_TS_MS,
    updatedAt: C.VALID_TS_MS,
  };
}

/** 构造通过契约校验的合法 plugin.scanLocal 成功响应结果。 */
export function makePluginScanResult(): PluginScanLocalResult {
  return {
    plugins: [makeApprovedPluginSummary()],
    rustToolchain: makeToolchainStatus(),
    snapshot: cloneSnapshot(),
  };
}

/** 构造通过契约校验的合法 plugin.approve 成功响应结果。 */
export function makePluginApproveResult(): PluginApproveResult {
  return { plugin: makeApprovedPluginSummary(), snapshot: cloneSnapshot() };
}

/** 构造自定义短超时预算的原生 Bridge 测试客户端实例。 */
export function createShortTimeoutBridge() {
  return createNativeBridge(
    C.SHORT_DEFAULT_TIMEOUT_MS,
    C.SHORT_PROMPT_IDLE_TIMEOUT_MS,
    C.SHORT_PROMPT_MAX_TIMEOUT_MS,
    C.SHORT_PLUGIN_BUILD_TIMEOUT_MS,
  );
}

/** 捕获异步 RPC 失败时的错误对象并记录是否在超时边界前提前结算。 */
export function trackRejection(promise: Promise<unknown>): {
  settled: () => boolean;
  errorPromise: Promise<unknown>;
} {
  let isSettled = false;
  const errorPromise = promise.then(
    () => {
      isSettled = true;
      return null;
    },
    (error: unknown) => {
      isSettled = true;
      return error;
    },
  );
  return { settled: () => isSettled, errorPromise };
}

/** 断言捕获异常为指定错误码且包含全部预期片段的 BridgeRpcError。 */
export function expectBridgeErrorContaining(
  error: unknown,
  expectedCode: string,
  fragments: readonly string[],
): void {
  expect(error).toBeInstanceOf(BridgeRpcError);
  if (error instanceof BridgeRpcError) {
    expect(error.code).toBe(expectedCode);
    for (const fragment of fragments) {
      expect(error.message).toContain(fragment);
    }
  }
}

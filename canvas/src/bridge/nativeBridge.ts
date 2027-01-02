// 封装 macOS WKWebView 原生双向异步 RPC 请求与服务端事件订阅通道。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ENVELOPE_KINDS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_METHODS,
} from "./constants";
import { canvasLogger } from "./logger";
import {
  type NativeTimeoutConfig,
  type RpcTimeoutPolicy,
  type RpcTimeoutReason,
  formatTimeoutErrorMessage,
  resolveRpcTimeoutPolicy,
} from "./nativeTimeout";
import type {
  BridgeClient,
  BridgeErrorCode,
  BridgeEventMap,
  BridgeEventTopic,
  BridgeMethodMap,
  BridgeMethodName,
  BridgeRequest,
  KnownBridgeEvent,
  TimestampMs,
} from "./types";
import {
  diagnoseBridgeEnvelopeFailure,
  diagnoseMethodResultFailure,
} from "./validationDiagnostics";
import { isBridgeResponse, parseBridgeEvent, validateMethodResult } from "./validators";

/** 描述 WKWebView 注入的脚本消息处理器接口。 */
export interface WebKitScriptMessageHandler {
  postMessage(message: string): void;
}

/** 描述原生层回调 Web 画布所调用的全局接收器接口。 */
export interface NativeBridgeReceiver {
  receive(envelope: unknown): void;
}

declare global {
  interface Window {
    webkit?: {
      messageHandlers?: {
        [BRIDGE_CONSTANTS.NATIVE_MESSAGE_HANDLER_NAME]?: WebKitScriptMessageHandler;
      };
    };
    [BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY]?: NativeBridgeReceiver;
  }
}

/** 携带跨端机器可读错误码的 Bridge RPC 异常类。 */
export class BridgeRpcError extends Error {
  readonly code: BridgeErrorCode;

  /** 构造携带结构化错误码与提示文案的 Bridge 异常实例。 */
  constructor(code: BridgeErrorCode, message: string) {
    super(message);
    this.name = "BridgeRpcError";
    this.code = code;
  }
}

/** 记录单个挂起中异步 RPC 请求的结果回调、心跳主题与双层超时句柄。 */
interface PendingRpcEntry {
  method: BridgeMethodName;
  idleTimeoutMs: number | null;
  heartbeatTopic: BridgeEventTopic | null;
  idleTimeoutId: number | null;
  maxTimeoutId: number | null;
  settleSuccess: (rawResult: Record<string, unknown>) => void;
  reject: (reason: BridgeRpcError) => void;
}

/** 事件监听器集合存储类型。 */
type TopicListenersMap = {
  [K in BridgeEventTopic]: Set<(payload: BridgeEventMap[K], ts: TimestampMs) => void>;
};

/** 检测当前运行时是否具备真实 macOS WKWebView 原生消息通道。 */
export function hasNativeWebKitBridge(): boolean {
  return resolveMessageHandler() !== null;
}

/** 获取原生 WKWebView 消息处理器并在缺失时返回空值。 */
function resolveMessageHandler(): WebKitScriptMessageHandler | null {
  if (typeof window === "undefined") {
    return null;
  }
  const handler = window.webkit?.messageHandlers?.[BRIDGE_CONSTANTS.NATIVE_MESSAGE_HANDLER_NAME];
  return typeof handler?.postMessage === "function" ? handler : null;
}

/** 创建各事件主题对应的空订阅器集合映射表。 */
function createTopicListenersMap(): TopicListenersMap {
  return {
    "state.snapshot": new Set(),
    "signal.updated": new Set(),
    "planner.status": new Set(),
    "window.modeChanged": new Set(),
    "theme.updated": new Set(),
    "assistant.progress": new Set(),
    "canvas.command": new Set(),
    "plugin.signalUpdated": new Set(),
    "plugin.stateChanged": new Set(),
  };
}

/** 将经过边界校验的事件封包分发给对应主题的全部监听器。 */
function dispatchValidatedEvent(listeners: TopicListenersMap, event: KnownBridgeEvent): void {
  switch (event.topic) {
    case "state.snapshot":
      for (const fn of listeners["state.snapshot"]) {
        fn(event.payload, event.ts);
      }
      return;
    case "signal.updated":
      for (const fn of listeners["signal.updated"]) {
        fn(event.payload, event.ts);
      }
      return;
    case "planner.status":
      for (const fn of listeners["planner.status"]) {
        fn(event.payload, event.ts);
      }
      return;
    case "window.modeChanged":
      for (const fn of listeners["window.modeChanged"]) {
        fn(event.payload, event.ts);
      }
      return;
    case "theme.updated":
      for (const fn of listeners["theme.updated"]) {
        fn(event.payload, event.ts);
      }
      return;
    case "assistant.progress":
      for (const fn of listeners["assistant.progress"]) {
        fn(event.payload, event.ts);
      }
      return;
    case "canvas.command":
      for (const fn of listeners["canvas.command"]) {
        fn(event.payload, event.ts);
      }
      return;
    case "plugin.signalUpdated":
      for (const fn of listeners["plugin.signalUpdated"]) {
        fn(event.payload, event.ts);
      }
      return;
    case "plugin.stateChanged":
      for (const fn of listeners["plugin.stateChanged"]) {
        fn(event.payload, event.ts);
      }
      return;
  }
}

/** 清理单个挂起 RPC 请求关联的空闲与绝对上限定时器。 */
function clearPendingTimers(entry: PendingRpcEntry): void {
  if (entry.idleTimeoutId !== null) {
    window.clearTimeout(entry.idleTimeoutId);
  }
  if (entry.maxTimeoutId !== null) {
    window.clearTimeout(entry.maxTimeoutId);
  }
}

/** 在固定、空闲或绝对上限超时触发时清理定时器并拒绝对应挂起请求。 */
function rejectPendingOnTimeout(
  pending: Map<string, PendingRpcEntry>,
  requestId: string,
  reason: RpcTimeoutReason,
  durationMs: number,
): void {
  const entry = pending.get(requestId);
  if (entry === undefined) {
    return;
  }
  clearPendingTimers(entry);
  pending.delete(requestId);
  const message = formatTimeoutErrorMessage(entry.method, reason, durationMs);
  entry.reject(new BridgeRpcError("INTERNAL_ERROR", message));
}

/** 在收到匹配的进度心跳事件时重置对应挂起 RPC 的空闲超时定时器。 */
function renewPendingTimeoutsForEvent(
  pending: Map<string, PendingRpcEntry>,
  topic: BridgeEventTopic,
): void {
  for (const [requestId, entry] of pending.entries()) {
    if (entry.heartbeatTopic !== topic || entry.idleTimeoutMs === null) {
      continue;
    }
    if (entry.idleTimeoutId !== null) {
      window.clearTimeout(entry.idleTimeoutId);
    }
    const idleTimeoutMs = entry.idleTimeoutMs;
    entry.idleTimeoutId = window.setTimeout(() => {
      rejectPendingOnTimeout(pending, requestId, "idle", idleTimeoutMs);
    }, idleTimeoutMs);
  }
}

/** 尝试将原生推入的封包作为 RPC 响应匹配并完成对应挂起请求。 */
function trySettlePendingResponse(
  pending: Map<string, PendingRpcEntry>,
  rawEnvelope: unknown,
): boolean {
  if (!isBridgeResponse(rawEnvelope)) {
    return false;
  }
  const entry = pending.get(rawEnvelope.id);
  if (entry === undefined) {
    return true;
  }
  clearPendingTimers(entry);
  pending.delete(rawEnvelope.id);
  if (!rawEnvelope.ok) {
    entry.reject(new BridgeRpcError(rawEnvelope.error.code, rawEnvelope.error.message));
    return true;
  }
  entry.settleSuccess(rawEnvelope.result);
  return true;
}

/** 校验单次 RPC 入站响应结果并驱动对应 Promise 兑现或拒绝。 */
function settleValidatedResult<M extends BridgeMethodName>(
  method: M,
  rawResult: Record<string, unknown>,
  resolve: (value: BridgeMethodMap[M]["result"]) => void,
  reject: (reason: BridgeRpcError) => void,
): void {
  const validated = validateMethodResult(method, rawResult);
  if (validated === null) {
    const reason = diagnoseMethodResultFailure(method, rawResult);
    const errorMessage = `${BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE}${BRIDGE_ERROR_MESSAGES.DIAGNOSTIC_OPEN_PAREN}${reason}${BRIDGE_ERROR_MESSAGES.DIAGNOSTIC_CLOSE_PAREN}`;
    canvasLogger.warn(
      BRIDGE_CONSTANTS.LOGGER_SCOPE_VALIDATOR,
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      { method, reason },
    );
    reject(new BridgeRpcError("INTERNAL_ERROR", errorMessage));
    return;
  }
  resolve(validated);
}

/** 注册挂起中的 RPC 请求并启动对应的空闲与绝对上限定时器。 */
function schedulePendingRequest<M extends BridgeMethodName>(
  pending: Map<string, PendingRpcEntry>,
  requestId: string,
  method: M,
  policy: RpcTimeoutPolicy,
  resolve: (value: BridgeMethodMap[M]["result"]) => void,
  reject: (reason: BridgeRpcError) => void,
): void {
  const initialReason: RpcTimeoutReason = policy.heartbeatTopic !== null ? "idle" : "fixed";
  const idleTimeoutMs =
    policy.idleTimeoutMs !== null &&
    Number.isFinite(policy.idleTimeoutMs) &&
    policy.idleTimeoutMs > 0
      ? policy.idleTimeoutMs
      : null;
  const idleTimeoutId =
    idleTimeoutMs !== null
      ? window.setTimeout(() => {
          rejectPendingOnTimeout(pending, requestId, initialReason, idleTimeoutMs);
        }, idleTimeoutMs)
      : null;
  const maxTimeoutMs =
    policy.maxTimeoutMs !== null && Number.isFinite(policy.maxTimeoutMs) && policy.maxTimeoutMs > 0
      ? policy.maxTimeoutMs
      : null;
  const maxTimeoutId =
    maxTimeoutMs !== null
      ? window.setTimeout(() => {
          rejectPendingOnTimeout(pending, requestId, "max", maxTimeoutMs);
        }, maxTimeoutMs)
      : null;
  pending.set(requestId, {
    method,
    idleTimeoutMs,
    heartbeatTopic: policy.heartbeatTopic,
    idleTimeoutId,
    maxTimeoutId,
    settleSuccess: (rawResult) => settleValidatedResult(method, rawResult, resolve, reject),
    reject,
  });
}

/** 创建带分级超时与心跳续期保护的原生 WKWebView 异步 RPC 发送函数。 */
function createNativeRequestSender(
  pending: Map<string, PendingRpcEntry>,
  timeoutConfig: NativeTimeoutConfig,
): BridgeClient["request"] {
  let sequence = 0;
  return <M extends BridgeMethodName>(
    method: M,
    params: BridgeMethodMap[M]["params"],
  ): Promise<BridgeMethodMap[M]["result"]> => {
    const handler = resolveMessageHandler();
    if (handler === null) {
      return Promise.reject(
        new BridgeRpcError("INTERNAL_ERROR", BRIDGE_ERROR_MESSAGES.TRANSPORT_UNAVAILABLE),
      );
    }
    sequence += 1;
    const id = `${BRIDGE_CONSTANTS.REQUEST_ID_PREFIX}${sequence}`;
    const payload: BridgeRequest<M, BridgeMethodMap[M]["params"]> = {
      kind: BRIDGE_ENVELOPE_KINDS.REQUEST,
      id,
      method,
      params,
    };
    const policy = resolveRpcTimeoutPolicy(method, timeoutConfig);
    return new Promise<BridgeMethodMap[M]["result"]>((resolve, reject) => {
      schedulePendingRequest(pending, id, method, policy, resolve, reject);
      handler.postMessage(JSON.stringify(payload));
    });
  };
}

/** 构造处理原生入站 RPC 响应与事件推送的统一封包接收函数。 */
function createNativeEnvelopeReceiver(
  pending: Map<string, PendingRpcEntry>,
  listeners: TopicListenersMap,
): (envelope: unknown) => void {
  return (envelope: unknown): void => {
    if (trySettlePendingResponse(pending, envelope)) {
      return;
    }
    const event = parseBridgeEvent(envelope);
    if (event !== null) {
      renewPendingTimeoutsForEvent(pending, event.topic);
      dispatchValidatedEvent(listeners, event);
      return;
    }
    const diagnosis = diagnoseBridgeEnvelopeFailure(envelope);
    const detail =
      diagnosis.topic === undefined
        ? { reason: diagnosis.reason }
        : { topic: diagnosis.topic, reason: diagnosis.reason };
    canvasLogger.warn(
      BRIDGE_CONSTANTS.LOGGER_SCOPE_NATIVE,
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      detail,
    );
  };
}

/** 清理全部挂起 RPC 定时器并卸载全局原生桥接接收器。 */
function disposeNativeBridgeState(pending: Map<string, PendingRpcEntry>): void {
  for (const entry of pending.values()) {
    clearPendingTimers(entry);
    entry.reject(new BridgeRpcError("INTERNAL_ERROR", BRIDGE_ERROR_MESSAGES.DISPOSED));
  }
  pending.clear();
  if (typeof window !== "undefined") {
    delete window[BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY];
  }
}

/** 创建连接真实 WKWebView 的原生 Bridge 客户端实例。 */
export function createNativeBridge(
  timeoutMs: number = BRIDGE_CONSTANTS.RPC_TIMEOUT_MS,
  promptTimeoutMs: number | null = BRIDGE_CONSTANTS.PROMPT_RPC_IDLE_TIMEOUT_MS,
  maxPromptTimeoutMs: number | null = BRIDGE_CONSTANTS.PROMPT_RPC_MAX_TIMEOUT_MS,
  pluginBuildTimeoutMs: number = BRIDGE_CONSTANTS.PLUGIN_BUILD_RPC_TIMEOUT_MS,
): BridgeClient {
  const pending = new Map<string, PendingRpcEntry>();
  const listeners = createTopicListenersMap();
  const timeoutConfig: NativeTimeoutConfig = {
    defaultTimeoutMs: timeoutMs,
    promptIdleTimeoutMs: promptTimeoutMs,
    maxPromptTimeoutMs,
    pluginBuildTimeoutMs,
  };
  if (typeof window !== "undefined") {
    window[BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY] = {
      receive: createNativeEnvelopeReceiver(pending, listeners),
    };
  }
  const request = createNativeRequestSender(pending, timeoutConfig);
  const subscribe: BridgeClient["subscribe"] = (topic, listener) => {
    listeners[topic].add(listener);
    return () => {
      listeners[topic].delete(listener);
    };
  };
  return {
    mode: "native",
    request,
    subscribe,
    reportLog: (params) => request(BRIDGE_METHODS.CANVAS_REPORT_LOG, params),
    enterHUD: () => request(BRIDGE_METHODS.CANVAS_ENTER_HUD, {}),
    clearPlannerStatus: () => request(BRIDGE_METHODS.CANVAS_CLEAR_PLANNER_STATUS, {}),
    listPlugins: () => request(BRIDGE_METHODS.PLUGIN_LIST, {}),
    approvePlugin: (pluginId) => request(BRIDGE_METHODS.PLUGIN_APPROVE, { pluginId }),
    setPluginEnabled: (pluginId, enabled) =>
      request(BRIDGE_METHODS.PLUGIN_SET_ENABLED, { pluginId, enabled }),
    removePlugin: (pluginId) => request(BRIDGE_METHODS.PLUGIN_REMOVE, { pluginId }),
    scanLocalPlugins: () => request(BRIDGE_METHODS.PLUGIN_SCAN_LOCAL, {}),
    invokePluginCommand: (params) => request(BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND, params),
    updatePluginConfig: (params) => request(BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG, params),
    getPluginLogs: (params) => request(BRIDGE_METHODS.PLUGIN_GET_LOGS, params),
    rollbackPlugin: (params) => request(BRIDGE_METHODS.PLUGIN_ROLLBACK, params),
    updateWidgetAppearance: (params) => request(BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE, params),
    pickBackdropAsset: (params) => request(BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET, params),
    exportWidgetsPreset: (params = {}) => request(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, params),
    dispose: () => disposeNativeBridgeState(pending),
  };
}

// 封装 macOS WKWebView 原生双向异步 RPC 请求与服务端事件订阅通道。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ENVELOPE_KINDS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_METHODS,
} from "./constants";
import { canvasLogger } from "./logger";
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

/** 记录单个挂起中异步 RPC 请求的结果回调与超时句柄。 */
interface PendingRpcEntry {
  timeoutId: number;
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
  window.clearTimeout(entry.timeoutId);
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
    canvasLogger.warn(
      BRIDGE_CONSTANTS.LOGGER_SCOPE_VALIDATOR,
      BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE,
      { method },
    );
    reject(new BridgeRpcError("INTERNAL_ERROR", BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE));
    return;
  }
  resolve(validated);
}

/** 按 RPC 方法类型为慢速 AI 生成请求与常规高频请求分级分配超时阈值。 */
function resolveRpcTimeoutMs(
  method: BridgeMethodName,
  defaultTimeoutMs: number,
  promptTimeoutMs: number,
): number {
  return method === BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT ||
    method === BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE
    ? promptTimeoutMs
    : defaultTimeoutMs;
}

/** 创建带分级超时保护的原生 WKWebView 异步 RPC 发送函数。 */
function createNativeRequestSender(
  pending: Map<string, PendingRpcEntry>,
  timeoutMs: number,
  promptTimeoutMs: number,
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
    const effectiveTimeoutMs = resolveRpcTimeoutMs(method, timeoutMs, promptTimeoutMs);
    return new Promise<BridgeMethodMap[M]["result"]>((resolve, reject) => {
      const timeoutId = window.setTimeout(() => {
        pending.delete(id);
        reject(new BridgeRpcError("INTERNAL_ERROR", BRIDGE_ERROR_MESSAGES.TIMEOUT));
      }, effectiveTimeoutMs);
      pending.set(id, {
        timeoutId,
        settleSuccess: (rawResult) => settleValidatedResult(method, rawResult, resolve, reject),
        reject,
      });
      handler.postMessage(JSON.stringify(payload));
    });
  };
}

/** 创建连接真实 WKWebView 的原生 Bridge 客户端实例。 */
export function createNativeBridge(
  timeoutMs: number = BRIDGE_CONSTANTS.RPC_TIMEOUT_MS,
  promptTimeoutMs: number = BRIDGE_CONSTANTS.PROMPT_RPC_TIMEOUT_MS,
): BridgeClient {
  const pending = new Map<string, PendingRpcEntry>();
  const listeners = createTopicListenersMap();

  const receive = (envelope: unknown): void => {
    if (trySettlePendingResponse(pending, envelope)) {
      return;
    }
    const event = parseBridgeEvent(envelope);
    if (event !== null) {
      dispatchValidatedEvent(listeners, event);
      return;
    }
    canvasLogger.warn(BRIDGE_CONSTANTS.LOGGER_SCOPE_NATIVE, BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE);
  };

  if (typeof window !== "undefined") {
    window[BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY] = { receive };
  }

  const request = createNativeRequestSender(pending, timeoutMs, promptTimeoutMs);

  const subscribe: BridgeClient["subscribe"] = (topic, listener) => {
    listeners[topic].add(listener);
    return () => {
      listeners[topic].delete(listener);
    };
  };

  const dispose = (): void => {
    for (const entry of pending.values()) {
      window.clearTimeout(entry.timeoutId);
      entry.reject(new BridgeRpcError("INTERNAL_ERROR", BRIDGE_ERROR_MESSAGES.DISPOSED));
    }
    pending.clear();
    if (typeof window !== "undefined") {
      delete window[BRIDGE_CONSTANTS.GLOBAL_BRIDGE_RECEIVER_KEY];
    }
  };

  return {
    mode: "native",
    request,
    subscribe,
    listPlugins: () => request(BRIDGE_METHODS.PLUGIN_LIST, {}),
    approvePlugin: (pluginId) => request(BRIDGE_METHODS.PLUGIN_APPROVE, { pluginId }),
    setPluginEnabled: (pluginId, enabled) =>
      request(BRIDGE_METHODS.PLUGIN_SET_ENABLED, { pluginId, enabled }),
    removePlugin: (pluginId) => request(BRIDGE_METHODS.PLUGIN_REMOVE, { pluginId }),
    scanLocalPlugins: () => request(BRIDGE_METHODS.PLUGIN_SCAN_LOCAL, {}),
    dispose,
  };
}

// 封装原生 Bridge 的分级超时策略解析与可读超时错误文案格式化逻辑。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
} from "./constants";
import type { BridgeEventTopic, BridgeMethodName } from "./types";

/** 描述单个 RPC 请求的分级超时策略与可选心跳续期主题。 */
export interface RpcTimeoutPolicy {
  idleTimeoutMs: number | null;
  maxTimeoutMs: number | null;
  heartbeatTopic: BridgeEventTopic | null;
}

/** 汇总原生 Bridge 各分级超时预算配置参数。 */
export interface NativeTimeoutConfig {
  defaultTimeoutMs: number;
  promptIdleTimeoutMs: number | null;
  maxPromptTimeoutMs: number | null;
  pluginBuildTimeoutMs: number;
}

/** 区分触发 RPC 超时的具体原因类别。 */
export type RpcTimeoutReason = "fixed" | "idle" | "max";

/** 按 RPC 方法类型解析对应的分级超时策略与心跳续期事件主题。 */
export function resolveRpcTimeoutPolicy(
  method: BridgeMethodName,
  config: NativeTimeoutConfig,
): RpcTimeoutPolicy {
  if (method === BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE) {
    return {
      idleTimeoutMs: config.promptIdleTimeoutMs,
      maxTimeoutMs: config.maxPromptTimeoutMs,
      heartbeatTopic: BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS,
    };
  }
  if (method === BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT) {
    return {
      idleTimeoutMs: config.promptIdleTimeoutMs,
      maxTimeoutMs: config.maxPromptTimeoutMs,
      heartbeatTopic: BRIDGE_EVENT_TOPICS.PLANNER_STATUS,
    };
  }
  if (
    method === BRIDGE_METHODS.PLUGIN_SCAN_LOCAL ||
    method === BRIDGE_METHODS.PLUGIN_APPROVE ||
    method === BRIDGE_METHODS.PLUGIN_ROLLBACK
  ) {
    return {
      idleTimeoutMs: config.pluginBuildTimeoutMs,
      maxTimeoutMs: null,
      heartbeatTopic: null,
    };
  }
  if (method === BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND) {
    return {
      idleTimeoutMs: BRIDGE_CONSTANTS.PLUGIN_COMMAND_RPC_TIMEOUT_MS,
      maxTimeoutMs: null,
      heartbeatTopic: null,
    };
  }
  if (method === BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET) {
    return {
      idleTimeoutMs: BRIDGE_CONSTANTS.BACKDROP_PICK_RPC_TIMEOUT_MS,
      maxTimeoutMs: null,
      heartbeatTopic: null,
    };
  }
  return {
    idleTimeoutMs: config.defaultTimeoutMs,
    maxTimeoutMs: null,
    heartbeatTopic: null,
  };
}

/** 将超时毫秒数格式化为可读的秒或毫秒时长文本。 */
function formatTimeoutDuration(timeoutMs: number): string {
  if (timeoutMs < BRIDGE_CONSTANTS.MS_PER_SECOND) {
    return `${timeoutMs}${BRIDGE_ERROR_MESSAGES.TIMEOUT_UNIT_MILLISECONDS}`;
  }
  const seconds = Math.round(timeoutMs / BRIDGE_CONSTANTS.MS_PER_SECOND);
  return `${seconds}${BRIDGE_ERROR_MESSAGES.TIMEOUT_UNIT_SECONDS}`;
}

/** 按超时类别拼接对应的时长原因明细片段。 */
function formatTimeoutReasonDetail(reason: RpcTimeoutReason, duration: string): string {
  if (reason === "idle") {
    return `${duration}${BRIDGE_ERROR_MESSAGES.TIMEOUT_IDLE_SUFFIX}`;
  }
  if (reason === "max") {
    return `${BRIDGE_ERROR_MESSAGES.TIMEOUT_MAX_PREFIX}${duration}`;
  }
  return `${BRIDGE_ERROR_MESSAGES.TIMEOUT_EXCEEDED_PREFIX}${duration}`;
}

/** 格式化包含具体 RPC 方法名与超时原因时长的可读超时错误提示文本。 */
export function formatTimeoutErrorMessage(
  method: BridgeMethodName,
  reason: RpcTimeoutReason,
  durationMs: number,
): string {
  const duration = formatTimeoutDuration(durationMs);
  const detail = formatTimeoutReasonDetail(reason, duration);
  return `${BRIDGE_ERROR_MESSAGES.TIMEOUT}${BRIDGE_ERROR_MESSAGES.TIMEOUT_OPEN_PAREN}${method}${BRIDGE_ERROR_MESSAGES.TIMEOUT_SEPARATOR}${detail}${BRIDGE_ERROR_MESSAGES.TIMEOUT_CLOSE_PAREN}`;
}

// 在沙箱唯一信任边界执行内置与 Rust 插件只读信号订阅、私有存储与安全动作白名单校验。
import { canvasLogger } from "@bridge/logger";
import type {
  PluginInvokeCommandParams,
  PluginInvokeCommandResult,
  PluginSignalsMap,
  SafeAction,
  SandboxWidgetInstance,
  SignalsMap,
  ThemeState,
} from "@bridge/types";
import { isPluginSignalTopic, isRecord, isSafeAction, isSignalTopic } from "@bridge/validators";
import { resolveLiquidGlassTokens } from "@design-system/themeTokens";
import type { SandboxAppearanceSyncPayload } from "@design-system/widgetAppearance";
import { SANDBOX_CONSTANTS, SANDBOX_MESSAGE_TYPES } from "./constants";
import {
  handleSandboxContextMenu,
  handleSandboxEscape,
  handleSandboxPluginInvoke,
  handleSandboxPointer,
} from "./sandboxPluginBoundary";

/** 沙箱经认证信道上报的运行期脚本异常、空白渲染与布局溢出健康遥测。 */
export interface SandboxHealthReport {
  runtimeError: string | null;
  isBlank: boolean;
  isOverflowing: boolean;
}

/** 沙箱以 30fps 节流向宿主透传的相对指针坐标与离焦事件结构。 */
export interface SandboxPointerEvent {
  active: boolean;
  rx?: number;
  ry?: number;
  ratioX?: number;
  ratioY?: number;
}

/** 供边界消息处理器读取当前组件权威配置与回调的上下文对象。 */
export interface SandboxBoundaryContext {
  widget: SandboxWidgetInstance;
  signals: SignalsMap;
  pluginSignals: PluginSignalsMap;
  subscribedTopics: Set<string>;
  lastPushedSignals: Record<string, unknown>;
  loggedRuntimeErrors?: Set<string>;
  iframeRef?: { readonly current: HTMLIFrameElement | null } | undefined;
  isPointerRelayBlocked: boolean;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<unknown>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<unknown>;
  onInvokePluginCommand?:
    | ((params: PluginInvokeCommandParams) => Promise<PluginInvokeCommandResult>)
    | undefined;
  onSandboxPointer?: ((pointer: SandboxPointerEvent) => void) | undefined;
  onSandboxContextMenu?: ((pos: { clientX: number; clientY: number }) => void) | undefined;
  onReportHealth?: (health: SandboxHealthReport) => void;
}

/** 向沙箱子窗口投递附带信道令牌的结构化消息。 */
export function postToSandboxWindow(
  frameWindow: Window | null | undefined,
  channelToken: string,
  payload: Record<string, unknown>,
): void {
  if (frameWindow === null || frameWindow === undefined) {
    return;
  }
  frameWindow.postMessage(
    { channelToken, ...payload },
    SANDBOX_CONSTANTS.POST_MESSAGE_TARGET_ORIGIN,
  );
}

/** 向沙箱子窗口回传能力拒绝或参数非法诊断错误封包。 */
export function replySandboxError(
  frameWindow: Window,
  channelToken: string,
  code: string,
  message: string,
  requestType: string,
): void {
  postToSandboxWindow(frameWindow, channelToken, {
    type: SANDBOX_MESSAGE_TYPES.ERROR,
    code,
    message,
    requestType,
  });
}

/** 向沙箱子窗口实时推送最新 Apple Liquid Glass 变量、系统外观与单卡风格同步载荷。 */
export function postThemeToSandbox(
  iframe: HTMLIFrameElement | null,
  channelToken: string,
  theme: ThemeState,
  appearanceSync?: SandboxAppearanceSyncPayload,
): void {
  postToSandboxWindow(iframe?.contentWindow, channelToken, {
    type: SANDBOX_MESSAGE_TYPES.THEME,
    tokens: resolveLiquidGlassTokens(theme),
    theme,
    ...(appearanceSync === undefined ? {} : { appearanceSync }),
  });
}

/** 校验并响应沙箱对内置 6 个只读信号主题的订阅请求。 */
function subscribeBuiltinSignal(
  frameWindow: Window,
  channelToken: string,
  topic: keyof SignalsMap,
  ctx: SandboxBoundaryContext,
): void {
  if (!ctx.widget.capabilities.subscriptions.includes(topic)) {
    canvasLogger.warn(SANDBOX_CONSTANTS.LOG_SCOPE, SANDBOX_CONSTANTS.ERROR_MSG_SUBSCRIBE_DENIED, {
      widgetId: ctx.widget.id,
      topic,
    });
    replySandboxError(
      frameWindow,
      channelToken,
      SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
      SANDBOX_CONSTANTS.ERROR_MSG_SUBSCRIBE_DENIED,
      SANDBOX_MESSAGE_TYPES.SUBSCRIBE,
    );
    return;
  }
  ctx.subscribedTopics.add(topic);
  const signalData = ctx.signals[topic];
  ctx.lastPushedSignals[topic] = signalData;
  postToSandboxWindow(frameWindow, channelToken, {
    type: SANDBOX_MESSAGE_TYPES.SIGNAL,
    topic,
    data: signalData,
  });
}

/** 校验并响应沙箱对 Rust 插件只读信号主题的订阅请求。 */
function subscribePluginSignal(
  frameWindow: Window,
  channelToken: string,
  topic: string,
  ctx: SandboxBoundaryContext,
): void {
  if (ctx.widget.capabilities.pluginSubscriptions?.includes(topic) !== true) {
    canvasLogger.warn(SANDBOX_CONSTANTS.LOG_SCOPE, SANDBOX_CONSTANTS.ERROR_MSG_SUBSCRIBE_DENIED, {
      widgetId: ctx.widget.id,
      topic,
    });
    replySandboxError(
      frameWindow,
      channelToken,
      SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
      SANDBOX_CONSTANTS.ERROR_MSG_SUBSCRIBE_DENIED,
      SANDBOX_MESSAGE_TYPES.SUBSCRIBE,
    );
    return;
  }
  ctx.subscribedTopics.add(topic);
  const frame = ctx.pluginSignals[topic];
  if (frame !== undefined) {
    ctx.lastPushedSignals[topic] = frame.data;
    postToSandboxWindow(frameWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.SIGNAL,
      topic,
      data: frame.data,
    });
  }
}

/** 校验并处理来自沙箱的内置或 Rust 插件只读信号订阅请求，未声明能力即拒绝。 */
function handleSandboxSubscribe(
  frameWindow: Window,
  channelToken: string,
  data: Record<string, unknown>,
  ctx: SandboxBoundaryContext,
): void {
  if (isSignalTopic(data.topic)) {
    subscribeBuiltinSignal(frameWindow, channelToken, data.topic, ctx);
    return;
  }
  if (isPluginSignalTopic(data.topic)) {
    subscribePluginSignal(frameWindow, channelToken, data.topic, ctx);
    return;
  }
  replySandboxError(
    frameWindow,
    channelToken,
    SANDBOX_CONSTANTS.ERROR_CODE_INVALID_PARAMS,
    SANDBOX_CONSTANTS.ERROR_MSG_INVALID_TOPIC,
    SANDBOX_MESSAGE_TYPES.SUBSCRIBE,
  );
}

/** 校验并处理来自沙箱的组件私有状态写入请求，未声明存储能力即拒绝并回滚。 */
function handleSandboxStorageSet(
  frameWindow: Window,
  channelToken: string,
  data: Record<string, unknown>,
  ctx: SandboxBoundaryContext,
): void {
  if (!ctx.widget.capabilities.storage) {
    canvasLogger.warn(SANDBOX_CONSTANTS.LOG_SCOPE, SANDBOX_CONSTANTS.ERROR_MSG_STORAGE_DENIED, {
      widgetId: ctx.widget.id,
    });
    replySandboxError(
      frameWindow,
      channelToken,
      SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
      SANDBOX_CONSTANTS.ERROR_MSG_STORAGE_DENIED,
      SANDBOX_MESSAGE_TYPES.STORAGE_SET,
    );
    postToSandboxWindow(frameWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.STORAGE_SYNC,
      state: ctx.widget.state,
    });
    return;
  }
  if (!isRecord(data.patch)) {
    replySandboxError(
      frameWindow,
      channelToken,
      SANDBOX_CONSTANTS.ERROR_CODE_INVALID_PARAMS,
      SANDBOX_CONSTANTS.ERROR_MSG_STORAGE_INVALID,
      SANDBOX_MESSAGE_TYPES.STORAGE_SET,
    );
    return;
  }
  void ctx.onUpdateState(ctx.widget.id, data.patch);
}

/** 校验并处理来自沙箱的白名单安全动作请求，拦截一切越权或伪造动作。 */
function handleSandboxAction(
  frameWindow: Window,
  channelToken: string,
  data: Record<string, unknown>,
  ctx: SandboxBoundaryContext,
): void {
  if (!isSafeAction(data.action)) {
    canvasLogger.warn(SANDBOX_CONSTANTS.LOG_SCOPE, SANDBOX_CONSTANTS.ERROR_MSG_ACTION_FORBIDDEN, {
      widgetId: ctx.widget.id,
    });
    replySandboxError(
      frameWindow,
      channelToken,
      SANDBOX_CONSTANTS.ERROR_CODE_ACTION_FORBIDDEN,
      SANDBOX_CONSTANTS.ERROR_MSG_ACTION_FORBIDDEN,
      SANDBOX_MESSAGE_TYPES.ACTION,
    );
    return;
  }
  if (!ctx.widget.capabilities.actions.includes(data.action.type)) {
    canvasLogger.warn(SANDBOX_CONSTANTS.LOG_SCOPE, SANDBOX_CONSTANTS.ERROR_MSG_ACTION_DENIED, {
      widgetId: ctx.widget.id,
      actionType: data.action.type,
    });
    replySandboxError(
      frameWindow,
      channelToken,
      SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
      SANDBOX_CONSTANTS.ERROR_MSG_ACTION_DENIED,
      SANDBOX_MESSAGE_TYPES.ACTION,
    );
    return;
  }
  void ctx.onInvokeAction(ctx.widget.id, data.action);
}

/** 校验并分发来自沙箱认证信道的运行期错误、空白渲染与溢出健康遥测。 */
function handleSandboxHealth(data: Record<string, unknown>, ctx: SandboxBoundaryContext): void {
  const validError = data.runtimeError === null || typeof data.runtimeError === "string";
  if (!validError || typeof data.isBlank !== "boolean" || typeof data.isOverflowing !== "boolean") {
    return;
  }
  const rawError = typeof data.runtimeError === "string" ? data.runtimeError.trim() : "";
  const runtimeError =
    rawError.length > 0 ? rawError.slice(0, SANDBOX_CONSTANTS.HEALTH_MAX_ERROR_LENGTH) : null;
  if (runtimeError !== null && ctx.loggedRuntimeErrors?.has(runtimeError) !== true) {
    ctx.loggedRuntimeErrors?.add(runtimeError);
    canvasLogger.error(SANDBOX_CONSTANTS.RUNTIME_ERROR_LOG_SCOPE, runtimeError, {
      widgetId: ctx.widget.id,
      title: ctx.widget.title,
      isBlank: data.isBlank,
      isOverflowing: data.isOverflowing,
    });
  }
  ctx.onReportHealth?.({
    runtimeError,
    isBlank: data.isBlank,
    isOverflowing: data.isOverflowing,
  });
}

/** 在沙箱唯一信任边界分发已通过来源与令牌校验的入站消息。 */
export function dispatchSandboxMessage(
  frameWindow: Window,
  channelToken: string,
  data: Record<string, unknown>,
  ctx: SandboxBoundaryContext,
): void {
  switch (data.type) {
    case SANDBOX_MESSAGE_TYPES.SUBSCRIBE:
      handleSandboxSubscribe(frameWindow, channelToken, data, ctx);
      return;
    case SANDBOX_MESSAGE_TYPES.UNSUBSCRIBE:
      if (isSignalTopic(data.topic) || isPluginSignalTopic(data.topic)) {
        ctx.subscribedTopics.delete(data.topic);
        delete ctx.lastPushedSignals[data.topic];
      }
      return;
    case SANDBOX_MESSAGE_TYPES.STORAGE_SET:
      handleSandboxStorageSet(frameWindow, channelToken, data, ctx);
      return;
    case SANDBOX_MESSAGE_TYPES.ACTION:
      handleSandboxAction(frameWindow, channelToken, data, ctx);
      return;
    case SANDBOX_MESSAGE_TYPES.HEALTH:
      handleSandboxHealth(data, ctx);
      return;
    case SANDBOX_MESSAGE_TYPES.PLUGIN_INVOKE:
      handleSandboxPluginInvoke(frameWindow, channelToken, data, ctx);
      return;
    case SANDBOX_MESSAGE_TYPES.POINTER:
      handleSandboxPointer(data, ctx);
      return;
    case SANDBOX_MESSAGE_TYPES.CONTEXT_MENU:
      handleSandboxContextMenu(data, ctx);
      return;
    case SANDBOX_MESSAGE_TYPES.ESCAPE:
      handleSandboxEscape(ctx);
      return;
    default:
      return;
  }
}

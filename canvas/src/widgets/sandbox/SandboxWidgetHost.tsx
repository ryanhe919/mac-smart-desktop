// 渲染严格隔离的沙箱微组件 iframe 并在唯一信任边界执行来源、令牌与能力白名单双重校验。
import { canvasLogger } from "@bridge/logger";
import type {
  SafeAction,
  SandboxWidgetInstance,
  SignalTopic,
  SignalsMap,
  ThemeState,
} from "@bridge/types";
import { isRecord, isSafeAction, isSignalTopic } from "@bridge/validators";
import { resolveLiquidGlassTokens } from "@design-system/themeTokens";
import { type RefObject, useCallback, useEffect, useMemo, useRef } from "react";
import { SANDBOX_CONSTANTS, SANDBOX_MESSAGE_TYPES } from "./constants";
import { assembleSandboxDocument } from "./sandboxDocument";

/** 隔离沙箱微组件宿主组件属性契约。 */
export interface SandboxWidgetHostProps {
  widget: SandboxWidgetInstance;
  signals: SignalsMap;
  theme: ThemeState;
  isEditing: boolean;
  isInteracting: boolean;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<void>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<void>;
}

/** 供边界消息处理器读取当前组件权威配置与回调的上下文对象。 */
interface SandboxBoundaryContext {
  widget: SandboxWidgetInstance;
  signals: SignalsMap;
  subscribedTopics: Set<SignalTopic>;
  lastPushedSignals: Partial<Record<SignalTopic, unknown>>;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<void>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<void>;
}

/** 为单个沙箱微组件实例生成不可预测的 postMessage 信道令牌。 */
function createChannelToken(widgetId: string, contentHash: string): string {
  const randomPart =
    typeof crypto !== "undefined" && typeof crypto.randomUUID === "function"
      ? crypto.randomUUID()
      : `${Date.now().toString(SANDBOX_CONSTANTS.FALLBACK_TOKEN_RADIX)}-${Math.random()
          .toString(SANDBOX_CONSTANTS.FALLBACK_TOKEN_RADIX)
          .slice(SANDBOX_CONSTANTS.FALLBACK_TOKEN_SLICE_START)}`;
  return `${SANDBOX_CONSTANTS.CHANNEL_TOKEN_PREFIX}${widgetId}-${contentHash.slice(0, 8)}-${randomPart}`;
}

/** 向沙箱子窗口投递附带信道令牌的结构化消息。 */
function postToSandboxWindow(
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
function replySandboxError(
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

/** 向沙箱子窗口实时推送最新 Apple Liquid Glass 变量与系统外观状态。 */
function postThemeToSandbox(
  iframe: HTMLIFrameElement | null,
  channelToken: string,
  theme: ThemeState,
): void {
  postToSandboxWindow(iframe?.contentWindow, channelToken, {
    type: SANDBOX_MESSAGE_TYPES.THEME,
    tokens: resolveLiquidGlassTokens(theme),
    theme,
  });
}

/** 校验并处理来自沙箱的只读信号订阅请求，未声明能力即拒绝。 */
function handleSandboxSubscribe(
  frameWindow: Window,
  channelToken: string,
  data: Record<string, unknown>,
  ctx: SandboxBoundaryContext,
): void {
  if (!isSignalTopic(data.topic)) {
    replySandboxError(
      frameWindow,
      channelToken,
      SANDBOX_CONSTANTS.ERROR_CODE_INVALID_PARAMS,
      SANDBOX_CONSTANTS.ERROR_MSG_INVALID_TOPIC,
      SANDBOX_MESSAGE_TYPES.SUBSCRIBE,
    );
    return;
  }
  if (!ctx.widget.capabilities.subscriptions.includes(data.topic)) {
    canvasLogger.warn(SANDBOX_CONSTANTS.LOG_SCOPE, SANDBOX_CONSTANTS.ERROR_MSG_SUBSCRIBE_DENIED, {
      widgetId: ctx.widget.id,
      topic: data.topic,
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
  ctx.subscribedTopics.add(data.topic);
  const signalData = ctx.signals[data.topic];
  ctx.lastPushedSignals[data.topic] = signalData;
  postToSandboxWindow(frameWindow, channelToken, {
    type: SANDBOX_MESSAGE_TYPES.SIGNAL,
    topic: data.topic,
    data: signalData,
  });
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

/** 在沙箱唯一信任边界分发已通过来源与令牌校验的入站消息。 */
function dispatchSandboxMessage(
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
      if (isSignalTopic(data.topic)) {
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
    default:
      return;
  }
}

/** 绑定窗口 message 事件并执行 iframe 来源与信道令牌双重校验的辅助 Hook。 */
function useSandboxMessageBridge(
  iframeRef: RefObject<HTMLIFrameElement | null>,
  channelToken: string,
  boundaryCtxRef: RefObject<SandboxBoundaryContext>,
): void {
  useEffect(() => {
    boundaryCtxRef.current.subscribedTopics.clear();
    for (const key of Object.keys(boundaryCtxRef.current.lastPushedSignals)) {
      if (isSignalTopic(key)) {
        delete boundaryCtxRef.current.lastPushedSignals[key];
      }
    }
    const handleMessage = (event: MessageEvent<unknown>): void => {
      const frameWindow = iframeRef.current?.contentWindow;
      if (frameWindow === null || frameWindow === undefined || event.source !== frameWindow) {
        return;
      }
      if (!isRecord(event.data) || event.data.channelToken !== channelToken) {
        return;
      }
      dispatchSandboxMessage(frameWindow, channelToken, event.data, boundaryCtxRef.current);
    };
    window.addEventListener("message", handleMessage);
    return () => window.removeEventListener("message", handleMessage);
  }, [iframeRef, channelToken, boundaryCtxRef]);
}

/** 将最新主题、已授权信号变更与私有存储状态实时推送至沙箱的辅助 Hook。 */
function useSandboxHostSync(
  iframeRef: RefObject<HTMLIFrameElement | null>,
  channelToken: string,
  widget: SandboxWidgetInstance,
  signals: SignalsMap,
  theme: ThemeState,
  subscribedTopicsRef: RefObject<Set<SignalTopic>>,
  lastPushedSignalsRef: RefObject<Partial<Record<SignalTopic, unknown>>>,
): void {
  useEffect(() => {
    postThemeToSandbox(iframeRef.current, channelToken, theme);
  }, [iframeRef, channelToken, theme]);

  useEffect(() => {
    const frameWindow = iframeRef.current?.contentWindow;
    if (frameWindow === null || frameWindow === undefined) {
      return;
    }
    for (const topic of subscribedTopicsRef.current) {
      if (!widget.capabilities.subscriptions.includes(topic)) {
        continue;
      }
      const nextData = signals[topic];
      if (lastPushedSignalsRef.current[topic] !== nextData) {
        lastPushedSignalsRef.current[topic] = nextData;
        postToSandboxWindow(frameWindow, channelToken, {
          type: SANDBOX_MESSAGE_TYPES.SIGNAL,
          topic,
          data: nextData,
        });
      }
    }
  }, [
    iframeRef,
    signals,
    channelToken,
    widget.capabilities.subscriptions,
    subscribedTopicsRef,
    lastPushedSignalsRef,
  ]);

  useEffect(() => {
    postToSandboxWindow(iframeRef.current?.contentWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.STORAGE_SYNC,
      state: widget.state,
    });
  }, [iframeRef, widget.state, channelToken]);
}

/** 维护供沙箱消息边界处理器读取的最新组件与回调引用集合。 */
function useSandboxBoundaryRef(
  props: SandboxWidgetHostProps,
  subscribedTopicsRef: RefObject<Set<SignalTopic>>,
  lastPushedSignalsRef: RefObject<Partial<Record<SignalTopic, unknown>>>,
): RefObject<SandboxBoundaryContext> {
  const ctxRef = useRef<SandboxBoundaryContext>({
    widget: props.widget,
    signals: props.signals,
    subscribedTopics: subscribedTopicsRef.current,
    lastPushedSignals: lastPushedSignalsRef.current,
    onInvokeAction: props.onInvokeAction,
    onUpdateState: props.onUpdateState,
  });
  ctxRef.current = {
    widget: props.widget,
    signals: props.signals,
    subscribedTopics: subscribedTopicsRef.current,
    lastPushedSignals: lastPushedSignalsRef.current,
    onInvokeAction: props.onInvokeAction,
    onUpdateState: props.onUpdateState,
  };
  return ctxRef;
}

/** 渲染零网络权限隔离 iframe 并实时同步主题、已授权只读信号与受控状态回写。 */
export function SandboxWidgetHost(props: SandboxWidgetHostProps) {
  const { widget, signals, theme, isEditing, isInteracting } = props;
  const iframeRef = useRef<HTMLIFrameElement | null>(null);
  const subscribedTopicsRef = useRef<Set<SignalTopic>>(new Set());
  const lastPushedSignalsRef = useRef<Partial<Record<SignalTopic, unknown>>>({});
  const latestThemeRef = useRef<ThemeState>(theme);
  latestThemeRef.current = theme;
  const latestStateRef = useRef<Record<string, unknown>>(widget.state);
  latestStateRef.current = widget.state;
  const boundaryCtxRef = useSandboxBoundaryRef(props, subscribedTopicsRef, lastPushedSignalsRef);

  const channelToken = useMemo(
    () => createChannelToken(widget.id, widget.sandbox.contentHash),
    [widget.id, widget.sandbox.contentHash],
  );
  const srcDoc = useMemo(
    () =>
      assembleSandboxDocument({
        html: widget.sandbox.html,
        channelToken,
        theme: latestThemeRef.current,
        initialState: latestStateRef.current,
      }),
    [widget.sandbox.html, channelToken],
  );

  useSandboxMessageBridge(iframeRef, channelToken, boundaryCtxRef);
  useSandboxHostSync(
    iframeRef,
    channelToken,
    widget,
    signals,
    theme,
    subscribedTopicsRef,
    lastPushedSignalsRef,
  );

  const handleIframeLoad = useCallback((): void => {
    postThemeToSandbox(iframeRef.current, channelToken, latestThemeRef.current);
  }, [channelToken]);

  return (
    <iframe
      ref={iframeRef}
      title={widget.title}
      sandbox={SANDBOX_CONSTANTS.SANDBOX_ATTR}
      srcDoc={srcDoc}
      onLoad={handleIframeLoad}
      className={
        isEditing || isInteracting
          ? SANDBOX_CONSTANTS.FRAME_EDITING_CLASS
          : SANDBOX_CONSTANTS.FRAME_CLASS
      }
    />
  );
}

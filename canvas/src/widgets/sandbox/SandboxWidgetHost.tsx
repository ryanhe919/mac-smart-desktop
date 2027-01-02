// 渲染严格隔离的沙箱微组件 iframe 并在唯一信任边界同步主题、内置信号与 Rust 插件信号。
import type {
  PluginInvokeCommandParams,
  PluginInvokeCommandResult,
  PluginSignalsMap,
  SafeAction,
  SandboxWidgetInstance,
  SignalsMap,
  ThemeState,
} from "@bridge/types";
import { isPluginSignalTopic, isRecord, isSignalTopic } from "@bridge/validators";
import type { SandboxAppearanceSyncPayload } from "@design-system/widgetAppearance";
import { type RefObject, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { SandboxFallbackOverlay } from "./SandboxFallbackOverlay";
import {
  EMPTY_SANDBOX_PLUGIN_SIGNALS,
  SANDBOX_CONSTANTS,
  SANDBOX_MESSAGE_TYPES,
} from "./constants";
import {
  type SandboxBoundaryContext,
  type SandboxHealthReport,
  type SandboxPointerEvent,
  dispatchSandboxMessage,
  postThemeToSandbox,
  postToSandboxWindow,
} from "./sandboxBoundaryHandlers";
import { assembleSandboxDocument } from "./sandboxDocument";

export type { SandboxHealthReport, SandboxPointerEvent } from "./sandboxBoundaryHandlers";

/** 隔离沙箱微组件宿主组件属性契约。 */
export interface SandboxWidgetHostProps {
  widget: SandboxWidgetInstance;
  signals: SignalsMap;
  pluginSignals?: PluginSignalsMap;
  pluginConfig?: Record<string, unknown>;
  theme: ThemeState;
  appearanceSync?: SandboxAppearanceSyncPayload;
  isEditing: boolean;
  isInteracting: boolean;
  onInvokeAction: (widgetId: string, action: SafeAction) => Promise<unknown>;
  onUpdateState: (widgetId: string, statePatch: Record<string, unknown>) => Promise<unknown>;
  onInvokePluginCommand?: (params: PluginInvokeCommandParams) => Promise<PluginInvokeCommandResult>;
  onSandboxPointer?: (pointer: SandboxPointerEvent) => void;
  onSandboxContextMenu?: (anchor: { x: number; y: number }) => void;
  onTweakPrompt?: (widgetId: string) => void;
  onReportHealth?: (health: SandboxHealthReport) => void;
}

/** 将沙箱 iframe 局部指针坐标换算到外层液态玻璃卡片坐标系以消除微标偏移跳变。 */
function translateSandboxPointerToCard(
  iframe: HTMLIFrameElement | null,
  pointer: SandboxPointerEvent,
): SandboxPointerEvent {
  if (!pointer.active || iframe === null || pointer.rx === undefined || pointer.ry === undefined) {
    return pointer;
  }
  const cardEl = iframe.closest<HTMLElement>(SANDBOX_CONSTANTS.GLASS_CARD_SELECTOR);
  if (cardEl === null) {
    return pointer;
  }
  const iframeRect = iframe.getBoundingClientRect();
  const cardRect = cardEl.getBoundingClientRect();
  if (cardRect.width <= 0 || cardRect.height <= 0) {
    return pointer;
  }
  const rx = Math.round(pointer.rx + (iframeRect.left - cardRect.left));
  const ry = Math.round(pointer.ry + (iframeRect.top - cardRect.top));
  return {
    active: true,
    rx,
    ry,
    ratioX: Math.max(0, Math.min(1, rx / cardRect.width)),
    ratioY: Math.max(0, Math.min(1, ry / cardRect.height)),
  };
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

/** 绑定窗口 message 事件并执行 iframe 来源与信道令牌双重校验的辅助 Hook。 */
function useSandboxMessageBridge(
  iframeRef: RefObject<HTMLIFrameElement | null>,
  channelToken: string,
  boundaryCtxRef: RefObject<SandboxBoundaryContext>,
): void {
  useEffect(() => {
    boundaryCtxRef.current.subscribedTopics.clear();
    boundaryCtxRef.current.loggedRuntimeErrors?.clear();
    for (const key of Object.keys(boundaryCtxRef.current.lastPushedSignals)) {
      delete boundaryCtxRef.current.lastPushedSignals[key];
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

/** 实时向沙箱推送已订阅内置 6 主题只读信号变更的辅助 Hook。 */
function useSandboxBuiltinSignalSync(
  iframeRef: RefObject<HTMLIFrameElement | null>,
  channelToken: string,
  widget: SandboxWidgetInstance,
  signals: SignalsMap,
  subscribedTopicsRef: RefObject<Set<string>>,
  lastPushedSignalsRef: RefObject<Record<string, unknown>>,
): void {
  useEffect(() => {
    const frameWindow = iframeRef.current?.contentWindow;
    if (frameWindow === null || frameWindow === undefined) {
      return;
    }
    for (const topic of subscribedTopicsRef.current) {
      if (!isSignalTopic(topic) || !widget.capabilities.subscriptions.includes(topic)) {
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
}

/** 实时向沙箱推送已授权 Rust 插件信号主题增量数据的辅助 Hook。 */
function useSandboxPluginSignalSync(
  iframeRef: RefObject<HTMLIFrameElement | null>,
  channelToken: string,
  widget: SandboxWidgetInstance,
  pluginSignals: PluginSignalsMap,
  subscribedTopicsRef: RefObject<Set<string>>,
  lastPushedSignalsRef: RefObject<Record<string, unknown>>,
): void {
  useEffect(() => {
    const frameWindow = iframeRef.current?.contentWindow;
    if (frameWindow === null || frameWindow === undefined) {
      return;
    }
    for (const topic of subscribedTopicsRef.current) {
      if (
        !isPluginSignalTopic(topic) ||
        widget.capabilities.pluginSubscriptions?.includes(topic) !== true
      ) {
        continue;
      }
      const nextFrame = pluginSignals[topic];
      if (nextFrame !== undefined && lastPushedSignalsRef.current[topic] !== nextFrame.data) {
        lastPushedSignalsRef.current[topic] = nextFrame.data;
        postToSandboxWindow(frameWindow, channelToken, {
          type: SANDBOX_MESSAGE_TYPES.SIGNAL,
          topic,
          data: nextFrame.data,
        });
      }
    }
  }, [
    iframeRef,
    pluginSignals,
    channelToken,
    widget.capabilities.pluginSubscriptions,
    subscribedTopicsRef,
    lastPushedSignalsRef,
  ]);
}

/** 将最新主题、已授权内置信号、插件信号与私有存储状态实时推送至沙箱的辅助 Hook。 */
function useSandboxHostSync(
  iframeRef: RefObject<HTMLIFrameElement | null>,
  channelToken: string,
  widget: SandboxWidgetInstance,
  signals: SignalsMap,
  pluginSignals: PluginSignalsMap,
  pluginConfig: Record<string, unknown> | undefined,
  theme: ThemeState,
  appearanceSync: SandboxAppearanceSyncPayload | undefined,
  subscribedTopicsRef: RefObject<Set<string>>,
  lastPushedSignalsRef: RefObject<Record<string, unknown>>,
): void {
  useEffect(() => {
    postThemeToSandbox(iframeRef.current, channelToken, theme, appearanceSync);
  }, [iframeRef, channelToken, theme, appearanceSync]);

  useSandboxBuiltinSignalSync(
    iframeRef,
    channelToken,
    widget,
    signals,
    subscribedTopicsRef,
    lastPushedSignalsRef,
  );
  useSandboxPluginSignalSync(
    iframeRef,
    channelToken,
    widget,
    pluginSignals,
    subscribedTopicsRef,
    lastPushedSignalsRef,
  );

  useEffect(() => {
    postToSandboxWindow(iframeRef.current?.contentWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.STORAGE_SYNC,
      state: widget.state,
    });
  }, [iframeRef, widget.state, channelToken]);

  useEffect(() => {
    if (pluginConfig === undefined) {
      return;
    }
    postToSandboxWindow(iframeRef.current?.contentWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.PLUGIN_CONFIG,
      config: pluginConfig,
    });
  }, [iframeRef, pluginConfig, channelToken]);
}

/** 维护供沙箱消息边界处理器读取的最新组件与回调引用集合。 */
function useSandboxBoundaryRef(
  props: SandboxWidgetHostProps,
  iframeRef: RefObject<HTMLIFrameElement | null>,
  resolvedPluginSignals: PluginSignalsMap,
  subscribedTopicsRef: RefObject<Set<string>>,
  lastPushedSignalsRef: RefObject<Record<string, unknown>>,
  loggedRuntimeErrorsRef: RefObject<Set<string>>,
  onReportHealth: (health: SandboxHealthReport) => void,
): RefObject<SandboxBoundaryContext> {
  const isPointerRelayBlocked =
    props.isEditing ||
    props.isInteracting ||
    props.theme.reducedMotion ||
    props.theme.reducedTransparency;
  const translatedPointer = useCallback(
    (pointer: SandboxPointerEvent): void => {
      props.onSandboxPointer?.(translateSandboxPointerToCard(iframeRef.current, pointer));
    },
    [iframeRef, props.onSandboxPointer],
  );
  const translatedContextMenu = useCallback(
    (pos: { clientX: number; clientY: number }): void => {
      if (props.onSandboxContextMenu === undefined) {
        return;
      }
      const rect = iframeRef.current?.getBoundingClientRect();
      const x = Math.round((rect?.left ?? 0) + pos.clientX);
      const y = Math.round((rect?.top ?? 0) + pos.clientY);
      props.onSandboxContextMenu({ x, y });
    },
    [iframeRef, props.onSandboxContextMenu],
  );
  const nextCtx: SandboxBoundaryContext = {
    widget: props.widget,
    signals: props.signals,
    pluginSignals: resolvedPluginSignals,
    subscribedTopics: subscribedTopicsRef.current,
    lastPushedSignals: lastPushedSignalsRef.current,
    loggedRuntimeErrors: loggedRuntimeErrorsRef.current,
    iframeRef,
    isPointerRelayBlocked,
    onInvokeAction: props.onInvokeAction,
    onUpdateState: props.onUpdateState,
    onInvokePluginCommand: props.onInvokePluginCommand,
    onSandboxPointer: props.onSandboxPointer === undefined ? undefined : translatedPointer,
    onSandboxContextMenu:
      props.onSandboxContextMenu === undefined ? undefined : translatedContextMenu,
    onReportHealth,
  };
  const ctxRef = useRef<SandboxBoundaryContext>(nextCtx);
  ctxRef.current = nextCtx;
  return ctxRef;
}

/** 维护按当前信道令牌隔离的沙箱运行期健康遥测状态辅助 Hook。 */
function useSandboxHealthState(
  channelToken: string,
  onReportHealth?: (health: SandboxHealthReport) => void,
): {
  health: SandboxHealthReport | null;
  reportHealth: (nextHealth: SandboxHealthReport) => void;
} {
  const [entry, setEntry] = useState<{ token: string; report: SandboxHealthReport } | null>(null);
  const reportHealth = useCallback(
    (nextHealth: SandboxHealthReport): void => {
      setEntry({ token: channelToken, report: nextHealth });
      onReportHealth?.(nextHealth);
    },
    [channelToken, onReportHealth],
  );
  return {
    health: entry?.token === channelToken ? entry.report : null,
    reportHealth,
  };
}

/** 聚合沙箱 iframe 信道、安全文档组装、双向同步与健康状态管理 Hook。 */
function useSandboxHostController(props: SandboxWidgetHostProps) {
  const { widget, signals, theme, appearanceSync, onReportHealth } = props;
  const resolvedPluginSignals = props.pluginSignals ?? EMPTY_SANDBOX_PLUGIN_SIGNALS;
  const iframeRef = useRef<HTMLIFrameElement | null>(null);
  const subscribedTopicsRef = useRef<Set<string>>(new Set());
  const lastPushedSignalsRef = useRef<Record<string, unknown>>({});
  const loggedRuntimeErrorsRef = useRef<Set<string>>(new Set());
  const latestThemeRef = useRef<ThemeState>(theme);
  latestThemeRef.current = theme;
  const latestAppearanceRef = useRef<SandboxAppearanceSyncPayload | undefined>(appearanceSync);
  latestAppearanceRef.current = appearanceSync;
  const latestStateRef = useRef<Record<string, unknown>>(widget.state);
  latestStateRef.current = widget.state;
  const latestPluginConfigRef = useRef<Record<string, unknown> | undefined>(props.pluginConfig);
  latestPluginConfigRef.current = props.pluginConfig;
  const channelToken = useMemo(
    () => createChannelToken(widget.id, widget.sandbox.contentHash),
    [widget.id, widget.sandbox.contentHash],
  );
  const { health, reportHealth } = useSandboxHealthState(channelToken, onReportHealth);
  const boundaryCtxRef = useSandboxBoundaryRef(
    props,
    iframeRef,
    resolvedPluginSignals,
    subscribedTopicsRef,
    lastPushedSignalsRef,
    loggedRuntimeErrorsRef,
    reportHealth,
  );
  const srcDoc = useMemo(
    () =>
      assembleSandboxDocument({
        html: widget.sandbox.html,
        channelToken,
        theme: latestThemeRef.current,
        initialState: latestStateRef.current,
        ...(latestPluginConfigRef.current === undefined
          ? {}
          : { initialPluginConfig: latestPluginConfigRef.current }),
        ...(latestAppearanceRef.current === undefined
          ? {}
          : { appearanceSync: latestAppearanceRef.current }),
      }),
    [widget.sandbox.html, channelToken],
  );
  useSandboxMessageBridge(iframeRef, channelToken, boundaryCtxRef);
  useSandboxHostSync(
    iframeRef,
    channelToken,
    widget,
    signals,
    resolvedPluginSignals,
    props.pluginConfig,
    theme,
    appearanceSync,
    subscribedTopicsRef,
    lastPushedSignalsRef,
  );
  const handleIframeLoad = useCallback((): void => {
    postThemeToSandbox(
      iframeRef.current,
      channelToken,
      latestThemeRef.current,
      latestAppearanceRef.current,
    );
    postToSandboxWindow(iframeRef.current?.contentWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.STORAGE_SYNC,
      state: latestStateRef.current,
    });
    if (latestPluginConfigRef.current !== undefined) {
      postToSandboxWindow(iframeRef.current?.contentWindow, channelToken, {
        type: SANDBOX_MESSAGE_TYPES.PLUGIN_CONFIG,
        config: latestPluginConfigRef.current,
      });
    }
  }, [channelToken]);
  return { iframeRef, srcDoc, health, handleIframeLoad };
}

/** 渲染零网络权限隔离 iframe 并实时同步主题、已授权只读信号、健康遥测与受控状态回写。 */
export function SandboxWidgetHost(props: SandboxWidgetHostProps) {
  const { widget, isEditing, isInteracting, onTweakPrompt } = props;
  const { iframeRef, srcDoc, health, handleIframeLoad } = useSandboxHostController(props);
  const activeAttr = SANDBOX_CONSTANTS.HEALTH_ACTIVE_ATTR_VALUE;
  const frameClass =
    isEditing || isInteracting
      ? SANDBOX_CONSTANTS.FRAME_EDITING_CLASS
      : SANDBOX_CONSTANTS.FRAME_CLASS;
  const showFallback =
    !isEditing && health !== null && (health.runtimeError !== null || health.isBlank);

  return (
    <div
      data-sandbox-host={activeAttr}
      data-sandbox-error={health?.runtimeError ?? undefined}
      data-sandbox-blank={health?.isBlank === true ? activeAttr : undefined}
      data-sandbox-overflow={health?.isOverflowing === true ? activeAttr : undefined}
      className={SANDBOX_CONSTANTS.SANDBOX_HOST_WRAPPER_CLASS}
    >
      <iframe
        ref={iframeRef}
        title={widget.title}
        sandbox={SANDBOX_CONSTANTS.SANDBOX_ATTR}
        srcDoc={srcDoc}
        onLoad={handleIframeLoad}
        className={frameClass}
      />
      {showFallback ? (
        <SandboxFallbackOverlay
          health={health}
          {...(onTweakPrompt === undefined ? {} : { onAiFix: () => onTweakPrompt(widget.id) })}
        />
      ) : null}
    </div>
  );
}

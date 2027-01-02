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
import { isRecord } from "@bridge/validators";
import type { SandboxAppearanceSyncPayload } from "@design-system/widgetAppearance";
import { type RefObject, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { SandboxFallbackOverlay } from "./SandboxFallbackOverlay";
import { EMPTY_SANDBOX_PLUGIN_SIGNALS, SANDBOX_CONSTANTS } from "./constants";
import {
  type SandboxBoundaryContext,
  type SandboxHealthReport,
  type SandboxPointerEvent,
  dispatchSandboxMessage,
} from "./sandboxBoundaryHandlers";
import { assembleSandboxDocument } from "./sandboxDocument";
import {
  type SyncedSandboxSnapshot,
  syncChangedSandboxFieldsOnLoad,
  useSandboxHostSync,
} from "./sandboxHostSync";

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

/** 组装沙箱 srcDoc 并返回对应已内嵌主机态快照与去重引用集合。 */
function useAssembledSandboxDocument(
  html: string,
  channelToken: string,
  latestSnapshot: SyncedSandboxSnapshot,
): {
  srcDoc: string;
  bakedSnapshotRef: RefObject<SyncedSandboxSnapshot>;
  lastSyncedRef: RefObject<SyncedSandboxSnapshot>;
} {
  const latestRef = useRef<SyncedSandboxSnapshot>(latestSnapshot);
  latestRef.current = latestSnapshot;
  const assembled = useMemo(() => {
    const baked: SyncedSandboxSnapshot = { ...latestRef.current };
    const srcDoc = assembleSandboxDocument({
      html,
      channelToken,
      theme: baked.theme,
      initialState: baked.state,
      ...(baked.pluginConfig === undefined ? {} : { initialPluginConfig: baked.pluginConfig }),
      ...(baked.appearanceSync === undefined ? {} : { appearanceSync: baked.appearanceSync }),
    });
    return { srcDoc, baked };
  }, [html, channelToken]);

  const appliedSrcDocRef = useRef<string | null>(null);
  const bakedSnapshotRef = useRef<SyncedSandboxSnapshot>({ ...assembled.baked });
  const lastSyncedRef = useRef<SyncedSandboxSnapshot>({ ...assembled.baked });
  if (appliedSrcDocRef.current !== assembled.srcDoc) {
    appliedSrcDocRef.current = assembled.srcDoc;
    bakedSnapshotRef.current = { ...assembled.baked };
    lastSyncedRef.current = { ...assembled.baked };
  }
  return { srcDoc: assembled.srcDoc, bakedSnapshotRef, lastSyncedRef };
}

/** 聚合沙箱 iframe 信道、安全文档组装、去重双向同步与健康状态管理 Hook。 */
function useSandboxHostController(props: SandboxWidgetHostProps) {
  const { widget, signals, theme, appearanceSync, onReportHealth } = props;
  const resolvedPluginSignals = props.pluginSignals ?? EMPTY_SANDBOX_PLUGIN_SIGNALS;
  const iframeRef = useRef<HTMLIFrameElement | null>(null);
  const subscribedTopicsRef = useRef<Set<string>>(new Set());
  const lastPushedSignalsRef = useRef<Record<string, unknown>>({});
  const loggedRuntimeErrorsRef = useRef<Set<string>>(new Set());
  const latestSnapshot: SyncedSandboxSnapshot = {
    theme,
    appearanceSync,
    state: widget.state,
    pluginConfig: props.pluginConfig,
  };
  const latestSnapshotRef = useRef<SyncedSandboxSnapshot>(latestSnapshot);
  latestSnapshotRef.current = latestSnapshot;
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
  const { srcDoc, bakedSnapshotRef, lastSyncedRef } = useAssembledSandboxDocument(
    widget.sandbox.html,
    channelToken,
    latestSnapshot,
  );
  useSandboxMessageBridge(iframeRef, channelToken, boundaryCtxRef);
  useSandboxHostSync({
    iframeRef,
    channelToken,
    widget,
    signals,
    pluginSignals: resolvedPluginSignals,
    pluginConfig: props.pluginConfig,
    theme,
    appearanceSync,
    subscribedTopicsRef,
    lastPushedSignalsRef,
    lastSyncedRef,
  });
  const handleIframeLoad = useCallback(
    (): void =>
      syncChangedSandboxFieldsOnLoad(
        iframeRef.current,
        channelToken,
        bakedSnapshotRef.current,
        lastSyncedRef.current,
        latestSnapshotRef.current,
      ),
    [channelToken, bakedSnapshotRef, lastSyncedRef],
  );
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

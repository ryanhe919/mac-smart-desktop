// 管理沙箱微组件主机态差异比对、增量信号推送与首载去重同步逻辑。
import type {
  PluginSignalsMap,
  SandboxWidgetInstance,
  SignalsMap,
  ThemeState,
} from "@bridge/types";
import { isPluginSignalTopic, isSignalTopic } from "@bridge/validators";
import type { SandboxAppearanceSyncPayload } from "@design-system/widgetAppearance";
import { type RefObject, useEffect } from "react";
import { SANDBOX_MESSAGE_TYPES } from "./constants";
import { postThemeToSandbox, postToSandboxWindow } from "./sandboxBoundaryHandlers";

/** 记录 srcDoc 已内嵌或已通过 postMessage 同步至沙箱的主机态快照。 */
export interface SyncedSandboxSnapshot {
  theme: ThemeState;
  appearanceSync: SandboxAppearanceSyncPayload | undefined;
  state: Record<string, unknown>;
  pluginConfig: Record<string, unknown> | undefined;
}

/** 驱动沙箱增量主机态与只读信号同步所需的参数集合。 */
export interface SandboxHostSyncParams {
  iframeRef: RefObject<HTMLIFrameElement | null>;
  channelToken: string;
  widget: SandboxWidgetInstance;
  signals: SignalsMap;
  pluginSignals: PluginSignalsMap;
  pluginConfig: Record<string, unknown> | undefined;
  theme: ThemeState;
  appearanceSync: SandboxAppearanceSyncPayload | undefined;
  subscribedTopicsRef: RefObject<Set<string>>;
  lastPushedSignalsRef: RefObject<Record<string, unknown>>;
  lastSyncedRef: RefObject<SyncedSandboxSnapshot>;
}

/** 判断两份系统视觉主题状态是否完全一致。 */
function areSandboxThemesEqual(a: ThemeState, b: ThemeState): boolean {
  return (
    a === b ||
    (a.appearance === b.appearance &&
      a.accentColor === b.accentColor &&
      a.wallpaperTone === b.wallpaperTone &&
      a.wallpaperLuminance === b.wallpaperLuminance &&
      a.reducedTransparency === b.reducedTransparency &&
      a.reducedMotion === b.reducedMotion)
  );
}

/** 判断两份普通键值记录对象在引用或序列化内容上是否完全一致。 */
function areSandboxRecordsEqual(
  a: Record<string, unknown> | undefined,
  b: Record<string, unknown> | undefined,
): boolean {
  if (a === b) {
    return true;
  }
  if (a === undefined || b === undefined) {
    return false;
  }
  return JSON.stringify(a) === JSON.stringify(b);
}

/** 判断两份沙箱外观同步载荷是否在枚举字段与变量映射表上完全一致。 */
function areSandboxAppearanceSyncEqual(
  a: SandboxAppearanceSyncPayload | undefined,
  b: SandboxAppearanceSyncPayload | undefined,
): boolean {
  if (a === b) {
    return true;
  }
  if (a === undefined || b === undefined) {
    return false;
  }
  if (
    a.preset !== b.preset ||
    a.cardInk !== b.cardInk ||
    a.hasBackdrop !== b.hasBackdrop ||
    a.density !== b.density
  ) {
    return false;
  }
  const keysA = Object.keys(a.cssVars);
  if (keysA.length !== Object.keys(b.cssVars).length) {
    return false;
  }
  return keysA.every((key) => a.cssVars[key] === b.cssVars[key]);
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

/** 仅在组件私有存储或插件配置相对上次同步快照变化时向沙箱投递增量更新。 */
function useSandboxStateAndConfigSync(
  iframeRef: RefObject<HTMLIFrameElement | null>,
  channelToken: string,
  widgetState: Record<string, unknown>,
  pluginConfig: Record<string, unknown> | undefined,
  lastSyncedRef: RefObject<SyncedSandboxSnapshot>,
): void {
  useEffect(() => {
    const synced = lastSyncedRef.current;
    if (areSandboxRecordsEqual(synced.state, widgetState)) {
      return;
    }
    synced.state = widgetState;
    postToSandboxWindow(iframeRef.current?.contentWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.STORAGE_SYNC,
      state: widgetState,
    });
  }, [iframeRef, widgetState, channelToken, lastSyncedRef]);

  useEffect(() => {
    if (pluginConfig === undefined) {
      return;
    }
    const synced = lastSyncedRef.current;
    if (areSandboxRecordsEqual(synced.pluginConfig, pluginConfig)) {
      return;
    }
    synced.pluginConfig = pluginConfig;
    postToSandboxWindow(iframeRef.current?.contentWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.PLUGIN_CONFIG,
      config: pluginConfig,
    });
  }, [iframeRef, pluginConfig, channelToken, lastSyncedRef]);
}

/** 仅在主题、外观、状态或插件配置相对已同步快照发生实质变更时向沙箱推送更新。 */
export function useSandboxHostSync(params: SandboxHostSyncParams): void {
  const { iframeRef, channelToken, widget, theme, appearanceSync, lastSyncedRef } = params;

  useEffect(() => {
    const synced = lastSyncedRef.current;
    if (
      areSandboxThemesEqual(synced.theme, theme) &&
      areSandboxAppearanceSyncEqual(synced.appearanceSync, appearanceSync)
    ) {
      return;
    }
    synced.theme = theme;
    synced.appearanceSync = appearanceSync;
    postThemeToSandbox(iframeRef.current, channelToken, theme, appearanceSync);
  }, [iframeRef, channelToken, theme, appearanceSync, lastSyncedRef]);

  useSandboxBuiltinSignalSync(
    iframeRef,
    channelToken,
    widget,
    params.signals,
    params.subscribedTopicsRef,
    params.lastPushedSignalsRef,
  );
  useSandboxPluginSignalSync(
    iframeRef,
    channelToken,
    widget,
    params.pluginSignals,
    params.subscribedTopicsRef,
    params.lastPushedSignalsRef,
  );
  useSandboxStateAndConfigSync(
    iframeRef,
    channelToken,
    widget.state,
    params.pluginConfig,
    lastSyncedRef,
  );
}

/** 在 iframe 完成加载时仅补发自 srcDoc 组装后实际发生变更的主机态字段。 */
export function syncChangedSandboxFieldsOnLoad(
  iframe: HTMLIFrameElement | null,
  channelToken: string,
  baked: SyncedSandboxSnapshot,
  lastSynced: SyncedSandboxSnapshot,
  latest: SyncedSandboxSnapshot,
): void {
  if (
    !areSandboxThemesEqual(baked.theme, latest.theme) ||
    !areSandboxAppearanceSyncEqual(baked.appearanceSync, latest.appearanceSync)
  ) {
    baked.theme = latest.theme;
    baked.appearanceSync = latest.appearanceSync;
    lastSynced.theme = latest.theme;
    lastSynced.appearanceSync = latest.appearanceSync;
    postThemeToSandbox(iframe, channelToken, latest.theme, latest.appearanceSync);
  }
  if (!areSandboxRecordsEqual(baked.state, latest.state)) {
    baked.state = latest.state;
    lastSynced.state = latest.state;
    postToSandboxWindow(iframe?.contentWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.STORAGE_SYNC,
      state: latest.state,
    });
  }
  if (
    latest.pluginConfig !== undefined &&
    !areSandboxRecordsEqual(baked.pluginConfig, latest.pluginConfig)
  ) {
    baked.pluginConfig = latest.pluginConfig;
    lastSynced.pluginConfig = latest.pluginConfig;
    postToSandboxWindow(iframe?.contentWindow, channelToken, {
      type: SANDBOX_MESSAGE_TYPES.PLUGIN_CONFIG,
      config: latest.pluginConfig,
    });
  }
}

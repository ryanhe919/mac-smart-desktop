// 管理桌面权威状态快照同步、事件增量订阅、主题变量挂载与核心交互动作。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMode,
  type CanvasUpdateHitRegionsParams,
  type MockBridgeControls,
  type SignalTopic,
  type SignalUpdatedPayload,
  type SignalsMap,
  type StateSnapshot,
  type WidgetInstance,
  canvasLogger,
  getBridgeClient,
} from "@bridge/index";
import { applyThemeTokensToRoot } from "@design-system/themeTokens";
import {
  type Dispatch,
  type SetStateAction,
  useCallback,
  useEffect,
  useMemo,
  useState,
} from "react";
import { STORE_CONSTANTS } from "./constants";

/** 画布核心状态与强类型操作动作返回契约。 */
export interface DesktopStateHandle {
  snapshot: StateSnapshot | null;
  bridgeMode: BridgeMode;
  mockControls?: MockBridgeControls;
  isLoading: boolean;
  errorMessage: string | null;
  pendingWidgetIds: ReadonlySet<string>;
  isRefreshingSignals: boolean;
  toggleWidgetLock(widgetId: string): Promise<void>;
  dismissHUD(): Promise<void>;
  refreshSignals(topics?: SignalTopic[]): Promise<void>;
  reportHitRegions(payload: CanvasUpdateHitRegionsParams): void;
}

/** 将单个信号主题增量更新载荷合并至全量信号映射表。 */
function mergeSignalUpdate(signals: SignalsMap, update: SignalUpdatedPayload): SignalsMap {
  switch (update.signal) {
    case "projects.recent":
      return { ...signals, "projects.recent": update.data };
    case "ports.listening":
      return { ...signals, "ports.listening": update.data };
    case "context.brief":
      return { ...signals, "context.brief": update.data };
    case "inbox.recent":
      return { ...signals, "inbox.recent": update.data };
    case "chrome.recent":
      return { ...signals, "chrome.recent": update.data };
    case "system.time":
      return { ...signals, "system.time": update.data };
  }
}

/** 在活跃组件列表中替换为最新返回的小组件实例。 */
function replaceActiveWidget(widgets: WidgetInstance[], updated: WidgetInstance): WidgetInstance[] {
  return widgets.map((item) => (item.id === updated.id ? updated : item));
}

/** 提取未知异常对象的用户可读提示文案。 */
function resolveErrorMessage(error: unknown, fallback: string): string {
  return error instanceof Error && error.message.length > 0 ? error.message : fallback;
}

/** 向 Bridge 订阅全部原生推送事件并返回统一退订清理函数。 */
function subscribeBridgeEvents(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
): () => void {
  const unsubscribers = [
    client.subscribe(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, (nextSnapshot) => {
      setSnapshot(nextSnapshot);
      setErrorMessage(null);
    }),
    client.subscribe(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, ({ mode }) => {
      setSnapshot((prev) => (prev === null ? null : { ...prev, windowMode: mode }));
    }),
    client.subscribe(BRIDGE_EVENT_TOPICS.THEME_UPDATED, (theme) => {
      setSnapshot((prev) => (prev === null ? null : { ...prev, theme }));
    }),
    client.subscribe(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, (update) => {
      setSnapshot((prev) =>
        prev === null ? null : { ...prev, signals: mergeSignalUpdate(prev.signals, update) },
      );
    }),
    client.subscribe(BRIDGE_EVENT_TOPICS.PLANNER_STATUS, (plannerStatus) => {
      setSnapshot((prev) => (prev === null ? null : { ...prev, plannerStatus }));
    }),
  ];
  return () => {
    for (const unsubscribe of unsubscribers) {
      unsubscribe();
    }
  };
}

/** 负责挂载拉取初始快照与订阅 Bridge 增量事件生命周期的辅助 Hook。 */
function useBridgeSnapshotLifecycle(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
  setIsLoading: Dispatch<SetStateAction<boolean>>,
): void {
  useEffect(() => {
    let active = true;
    const unsubscribeAll = subscribeBridgeEvents(client, setSnapshot, setErrorMessage);
    client
      .request(BRIDGE_METHODS.CANVAS_READY, {})
      .then((initialSnapshot) => {
        if (!active) {
          return;
        }
        setSnapshot(initialSnapshot);
        setErrorMessage(null);
        setIsLoading(false);
      })
      .catch((error: unknown) => {
        if (!active) {
          return;
        }
        const message = resolveErrorMessage(error, STORE_CONSTANTS.SYNC_FAILED_MESSAGE);
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message);
        setErrorMessage(message);
        setIsLoading(false);
      });
    return () => {
      active = false;
      unsubscribeAll();
    };
  }, [client, setSnapshot, setErrorMessage, setIsLoading]);
}

/** 构造用于切换小组件锚点锁定状态的异步回调。 */
function useLockToggleAction(
  client: BridgeClient,
  snapshot: StateSnapshot | null,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setPendingWidgetIds: Dispatch<SetStateAction<ReadonlySet<string>>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
): (widgetId: string) => Promise<void> {
  return useCallback(
    async (widgetId: string): Promise<void> => {
      const target = snapshot?.widgets.find((item) => item.id === widgetId);
      if (target === undefined) {
        return;
      }
      setPendingWidgetIds((prev) => new Set([...prev, widgetId]));
      try {
        const result = await client.request(BRIDGE_METHODS.WIDGET_SET_LOCKED, {
          widgetId,
          locked: !target.locked,
        });
        setSnapshot((prev) =>
          prev === null
            ? null
            : { ...prev, widgets: replaceActiveWidget(prev.widgets, result.widget) },
        );
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message, { widgetId });
        setErrorMessage(message);
      } finally {
        setPendingWidgetIds((prev) => {
          const next = new Set(prev);
          next.delete(widgetId);
          return next;
        });
      }
    },
    [client, snapshot, setSnapshot, setPendingWidgetIds, setErrorMessage],
  );
}

/** 构造退出 HUD、刷新信号与上报点击穿透热区三个高频 RPC 动作回调。 */
function useCanvasRpcActions(
  client: BridgeClient,
  setIsRefreshingSignals: Dispatch<SetStateAction<boolean>>,
) {
  const dismissHUD = useCallback(async (): Promise<void> => {
    try {
      await client.request(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {});
    } catch (error: unknown) {
      const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
      canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message);
    }
  }, [client]);

  const refreshSignals = useCallback(
    async (topics?: SignalTopic[]): Promise<void> => {
      setIsRefreshingSignals(true);
      try {
        await client.request(BRIDGE_METHODS.SIGNAL_REFRESH, topics === undefined ? {} : { topics });
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message);
      } finally {
        setIsRefreshingSignals(false);
      }
    },
    [client, setIsRefreshingSignals],
  );

  const reportHitRegions = useCallback(
    (payload: CanvasUpdateHitRegionsParams): void => {
      client.request(BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS, payload).catch((error: unknown) => {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
        canvasLogger.warn(STORE_CONSTANTS.LOG_SCOPE, message);
      });
    },
    [client],
  );

  return { dismissHUD, refreshSignals, reportHitRegions };
}

/** 挂载时拉取权威快照并持续响应全部原生 Bridge 增量事件的桌面状态 Hook。 */
export function useDesktopState(injectedClient?: BridgeClient): DesktopStateHandle {
  const client = useMemo(() => injectedClient ?? getBridgeClient(), [injectedClient]);
  const [snapshot, setSnapshot] = useState<StateSnapshot | null>(null);
  const [isLoading, setIsLoading] = useState<boolean>(true);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [pendingWidgetIds, setPendingWidgetIds] = useState<ReadonlySet<string>>(new Set());
  const [isRefreshingSignals, setIsRefreshingSignals] = useState<boolean>(false);

  useBridgeSnapshotLifecycle(client, setSnapshot, setErrorMessage, setIsLoading);

  const currentTheme = snapshot?.theme;
  useEffect(() => {
    if (currentTheme !== undefined && typeof document !== "undefined") {
      applyThemeTokensToRoot(currentTheme, document.documentElement);
    }
  }, [currentTheme]);

  const toggleWidgetLock = useLockToggleAction(
    client,
    snapshot,
    setSnapshot,
    setPendingWidgetIds,
    setErrorMessage,
  );
  const { dismissHUD, refreshSignals, reportHitRegions } = useCanvasRpcActions(
    client,
    setIsRefreshingSignals,
  );

  const baseHandle: DesktopStateHandle = {
    snapshot,
    bridgeMode: client.mode,
    isLoading,
    errorMessage,
    pendingWidgetIds,
    isRefreshingSignals,
    toggleWidgetLock,
    dismissHUD,
    refreshSignals,
    reportHitRegions,
  };
  return client.mockControls === undefined
    ? baseHandle
    : { ...baseHandle, mockControls: client.mockControls };
}

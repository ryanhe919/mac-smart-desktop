// 管理桌面权威状态快照同步、编辑模式、主题变量挂载与全部交互动作回写。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMode,
  type CanvasUpdateHitRegionsParams,
  type GridRect,
  type MockBridgeControls,
  type SafeAction,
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
  isEditMode: boolean;
  setEditMode(editing: boolean): void;
  toggleWidgetLock(widgetId: string): Promise<void>;
  updateWidgetPlacement(widgetId: string, grid: GridRect, locked: boolean): Promise<void>;
  updateWidgetState(widgetId: string, state: Record<string, unknown>): Promise<void>;
  archiveWidget(widgetId: string): Promise<void>;
  invokeAction(widgetId: string, action: SafeAction): Promise<void>;
  dismissHUD(): Promise<void>;
  refreshSignals(topics?: SignalTopic[]): Promise<void>;
  reportHitRegions(payload: CanvasUpdateHitRegionsParams): void;
}

/** 组件异步突变动作共享的状态写入依赖集合。 */
interface WidgetMutationDeps {
  client: BridgeClient;
  snapshot: StateSnapshot | null;
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>;
  setPendingWidgetIds: Dispatch<SetStateAction<ReadonlySet<string>>>;
  setErrorMessage: Dispatch<SetStateAction<string | null>>;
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

/** 在活跃组件列表中局部合并指定小组件的私有持久化状态与时间戳。 */
function mergeWidgetPersistedState(
  widgets: WidgetInstance[],
  widgetId: string,
  statePatch: Record<string, unknown>,
  updatedAt: number,
): WidgetInstance[] {
  return widgets.map((item) =>
    item.id === widgetId
      ? { ...item, state: { ...item.state, ...statePatch }, updatedAt, lastInteractedAt: updatedAt }
      : item,
  );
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

/** 包装单个组件的待处理标记与异常日志记录执行器。 */
async function runPendingWidgetTask(
  widgetId: string,
  setPendingWidgetIds: Dispatch<SetStateAction<ReadonlySet<string>>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
  task: () => Promise<void>,
): Promise<void> {
  setPendingWidgetIds((prev) => new Set([...prev, widgetId]));
  try {
    await task();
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
}

/** 构造小组件锁定、落位更新与收纳归档三项布局突变回调。 */
function useWidgetLayoutMutations(deps: WidgetMutationDeps) {
  const { client, snapshot, setSnapshot, setPendingWidgetIds, setErrorMessage } = deps;

  const toggleWidgetLock = useCallback(
    async (widgetId: string): Promise<void> => {
      const target = snapshot?.widgets.find((item) => item.id === widgetId);
      if (target === undefined) {
        return;
      }
      await runPendingWidgetTask(widgetId, setPendingWidgetIds, setErrorMessage, async () => {
        const result = await client.request(BRIDGE_METHODS.WIDGET_SET_LOCKED, {
          widgetId,
          locked: !target.locked,
        });
        setSnapshot((prev) =>
          prev === null
            ? null
            : { ...prev, widgets: replaceActiveWidget(prev.widgets, result.widget) },
        );
      });
    },
    [client, snapshot, setSnapshot, setPendingWidgetIds, setErrorMessage],
  );

  const updateWidgetPlacement = useCallback(
    async (widgetId: string, grid: GridRect, locked: boolean): Promise<void> => {
      await runPendingWidgetTask(widgetId, setPendingWidgetIds, setErrorMessage, async () => {
        const result = await client.request(BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT, {
          widgetId,
          grid,
          locked,
        });
        setSnapshot((prev) =>
          prev === null
            ? null
            : { ...prev, widgets: replaceActiveWidget(prev.widgets, result.widget) },
        );
      });
    },
    [client, setSnapshot, setPendingWidgetIds, setErrorMessage],
  );

  const archiveWidget = useCallback(
    async (widgetId: string): Promise<void> => {
      await runPendingWidgetTask(widgetId, setPendingWidgetIds, setErrorMessage, async () => {
        const result = await client.request(BRIDGE_METHODS.WIDGET_ARCHIVE, { widgetId });
        setSnapshot(result.snapshot);
      });
    },
    [client, setSnapshot, setPendingWidgetIds, setErrorMessage],
  );

  return { toggleWidgetLock, updateWidgetPlacement, archiveWidget };
}

/** 构造小组件私有状态回写与白名单安全原生动作调用回调。 */
function useWidgetInteractionActions(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
) {
  const updateWidgetState = useCallback(
    async (widgetId: string, state: Record<string, unknown>): Promise<void> => {
      try {
        const result = await client.request(BRIDGE_METHODS.WIDGET_UPDATE_STATE, {
          widgetId,
          state,
        });
        setSnapshot((prev) =>
          prev === null
            ? null
            : {
                ...prev,
                widgets: mergeWidgetPersistedState(
                  prev.widgets,
                  result.widgetId,
                  state,
                  result.updatedAt,
                ),
              },
        );
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message, { widgetId });
      }
    },
    [client, setSnapshot],
  );

  const invokeAction = useCallback(
    async (widgetId: string, action: SafeAction): Promise<void> => {
      try {
        await client.request(BRIDGE_METHODS.ACTION_INVOKE, { widgetId, action });
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message, {
          widgetId,
          actionType: action.type,
        });
      }
    },
    [client],
  );

  return { updateWidgetState, invokeAction };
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
  const [isEditMode, setIsEditMode] = useState<boolean>(false);

  useBridgeSnapshotLifecycle(client, setSnapshot, setErrorMessage, setIsLoading);

  const currentTheme = snapshot?.theme;
  useEffect(() => {
    if (currentTheme !== undefined && typeof document !== "undefined") {
      applyThemeTokensToRoot(currentTheme, document.documentElement, client.mode);
    }
  }, [currentTheme, client.mode]);

  useEffect(() => {
    if (snapshot?.windowMode === "hud") {
      setIsEditMode(false);
    }
  }, [snapshot?.windowMode]);

  const layoutMutations = useWidgetLayoutMutations({
    client,
    snapshot,
    setSnapshot,
    setPendingWidgetIds,
    setErrorMessage,
  });
  const interactionActions = useWidgetInteractionActions(client, setSnapshot);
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
    isEditMode,
    setEditMode: setIsEditMode,
    ...layoutMutations,
    ...interactionActions,
    dismissHUD,
    refreshSignals,
    reportHitRegions,
  };
  return client.mockControls === undefined
    ? baseHandle
    : { ...baseHandle, mockControls: client.mockControls };
}

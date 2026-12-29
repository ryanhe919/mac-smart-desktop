// 管理桌面权威状态快照同步、编辑模式、历史收纳抽屉、主题变量挂载与全部交互动作回写。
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
  type WindowMode,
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
  useRef,
  useState,
} from "react";
import { STORE_CONSTANTS } from "./constants";
import {
  resolveErrorMessage,
  useWidgetInteractionActions,
  useWidgetLayoutMutations,
} from "./widgetMutations";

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
  isDrawerOpen: boolean;
  setDrawerOpen(open: boolean): void;
  toggleWidgetLock(widgetId: string): Promise<void>;
  updateWidgetPlacement(widgetId: string, grid: GridRect, locked: boolean): Promise<void>;
  updateWidgetState(widgetId: string, state: Record<string, unknown>): Promise<void>;
  archiveWidget(widgetId: string): Promise<void>;
  restoreWidget(widgetId: string, locked: boolean): Promise<void>;
  deleteWidget(widgetId: string): Promise<void>;
  invokeAction(widgetId: string, action: SafeAction): Promise<void>;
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

/** 构造退出 HUD、刷新信号与上报点击穿透热区三个高频 RPC 动作回调。 */
function useCanvasRpcActions(
  client: BridgeClient,
  setIsRefreshingSignals: Dispatch<SetStateAction<boolean>>,
  setIsDrawerOpen: Dispatch<SetStateAction<boolean>>,
) {
  const dismissHUD = useCallback(async (): Promise<void> => {
    setIsDrawerOpen(false);
    try {
      await client.request(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {});
    } catch (error: unknown) {
      const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
      canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message);
    }
  }, [client, setIsDrawerOpen]);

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

/** 在窗口模式切换进入或退出 HUD 时联动清理编辑态与历史抽屉的辅助 Hook。 */
function useWindowModeTransitions(
  windowMode: WindowMode | undefined,
  setIsEditMode: Dispatch<SetStateAction<boolean>>,
  setIsDrawerOpen: Dispatch<SetStateAction<boolean>>,
): void {
  const prevWindowModeRef = useRef<WindowMode | undefined>(windowMode);
  useEffect(() => {
    const prev = prevWindowModeRef.current;
    prevWindowModeRef.current = windowMode;
    if (windowMode === "hud") {
      setIsEditMode(false);
    }
    if (prev === "hud" && windowMode !== "hud") {
      setIsDrawerOpen(false);
    }
  }, [windowMode, setIsEditMode, setIsDrawerOpen]);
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
  const [isDrawerOpen, setIsDrawerOpen] = useState<boolean>(false);

  useBridgeSnapshotLifecycle(client, setSnapshot, setErrorMessage, setIsLoading);

  const currentTheme = snapshot?.theme;
  useEffect(() => {
    if (currentTheme !== undefined && typeof document !== "undefined") {
      applyThemeTokensToRoot(currentTheme, document.documentElement, client.mode);
    }
  }, [currentTheme, client.mode]);

  useWindowModeTransitions(snapshot?.windowMode, setIsEditMode, setIsDrawerOpen);

  const isEditModeRef = useRef<boolean>(isEditMode);
  isEditModeRef.current = isEditMode;

  const setEditMode = useCallback((editing: boolean): void => {
    if (isEditModeRef.current && !editing) {
      setIsDrawerOpen(false);
    }
    setIsEditMode(editing);
  }, []);

  const setDrawerOpen = useCallback((open: boolean): void => {
    setIsDrawerOpen(open);
    if (!open) {
      setErrorMessage(null);
    }
  }, []);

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
    setIsDrawerOpen,
  );

  const baseHandle: DesktopStateHandle = {
    snapshot,
    bridgeMode: client.mode,
    isLoading,
    errorMessage,
    pendingWidgetIds,
    isRefreshingSignals,
    isEditMode,
    setEditMode,
    isDrawerOpen,
    setDrawerOpen,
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

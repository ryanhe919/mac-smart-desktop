// 管理桌面权威状态快照同步、编辑模式、历史收纳抽屉、主题变量挂载与全部交互动作回写。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMode,
  CANVAS_COMMANDS,
  type CanvasCommandName,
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
import { type AssistantSessionHandle, useAssistantSession } from "./assistantState";
import { STORE_CONSTANTS } from "./constants";
import {
  resolveErrorMessage,
  usePromptSubmissionAction,
  useWidgetInteractionActions,
  useWidgetLayoutMutations,
} from "./widgetMutations";

export type {
  AssistantLiveToolStep,
  AssistantSessionHandle,
  AssistantThreadMessage,
  LockedConfirmationResolution,
  SendAssistantMessageOptions,
} from "./assistantState";

/** 画布核心状态与强类型操作动作返回契约。 */
export interface DesktopStateHandle extends AssistantSessionHandle {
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
  canvasCommandSeq: number;
  tweakTargetWidgetId: string | null;
  isSubmittingPrompt: boolean;
  promptErrorMessage: string | null;
  openPromptForWidget(widgetId: string): void;
  closePromptTweak(): void;
  clearPromptError(): void;
  submitPrompt(prompt: string, targetWidgetId?: string): Promise<boolean>;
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
  onCanvasCommand: (command: CanvasCommandName) => void,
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
    client.subscribe(BRIDGE_EVENT_TOPICS.CANVAS_COMMAND, ({ command }) => onCanvasCommand(command)),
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
  onCanvasCommand: (command: CanvasCommandName) => void,
): void {
  useEffect(() => {
    let active = true;
    const unsubscribeAll = subscribeBridgeEvents(
      client,
      setSnapshot,
      setErrorMessage,
      onCanvasCommand,
    );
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
  }, [client, setSnapshot, setErrorMessage, setIsLoading, onCanvasCommand]);
}

/** 将快照中已确认关闭的规划器错误态归位为空闲态避免下次打开重现旧报错。 */
function clearStalePlannerError(prev: StateSnapshot | null): StateSnapshot | null {
  if (prev === null || prev.plannerStatus.state !== "error") {
    return prev;
  }
  return {
    ...prev,
    plannerStatus: {
      state: "idle",
      requestId: null,
      targetWidgetId: null,
      message: null,
      errorCode: null,
    },
  };
}

/** 构造退出 HUD、刷新信号与上报点击穿透热区三个高频 RPC 动作回调。 */
function useCanvasRpcActions(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setIsRefreshingSignals: Dispatch<SetStateAction<boolean>>,
  setIsDrawerOpen: Dispatch<SetStateAction<boolean>>,
  setTweakTargetWidgetId: Dispatch<SetStateAction<string | null>>,
  setPromptErrorMessage: Dispatch<SetStateAction<string | null>>,
  collapseAssistant: () => void,
) {
  const dismissHUD = useCallback(async (): Promise<void> => {
    setIsDrawerOpen(false);
    setTweakTargetWidgetId(null);
    setPromptErrorMessage(null);
    collapseAssistant();
    setSnapshot(clearStalePlannerError);
    try {
      await client.request(BRIDGE_METHODS.CANVAS_DISMISS_HUD, {});
    } catch (error: unknown) {
      const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
      canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message);
    }
  }, [
    client,
    setSnapshot,
    setIsDrawerOpen,
    setTweakTargetWidgetId,
    setPromptErrorMessage,
    collapseAssistant,
  ]);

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

/** 在窗口模式切换进入或退出 HUD 时联动清理编辑态、历史抽屉、微调状态并折叠对话面板。 */
function useWindowModeTransitions(
  windowMode: WindowMode | undefined,
  setIsEditMode: Dispatch<SetStateAction<boolean>>,
  setIsDrawerOpen: Dispatch<SetStateAction<boolean>>,
  setTweakTargetWidgetId: Dispatch<SetStateAction<string | null>>,
  setPromptErrorMessage: Dispatch<SetStateAction<string | null>>,
  collapseAssistant: () => void,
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
      setTweakTargetWidgetId(null);
      setPromptErrorMessage(null);
      collapseAssistant();
    }
  }, [
    windowMode,
    setIsEditMode,
    setIsDrawerOpen,
    setTweakTargetWidgetId,
    setPromptErrorMessage,
    collapseAssistant,
  ]);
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
  const [canvasCommandSeq, setCanvasCommandSeq] = useState<number>(0);
  const [tweakTargetWidgetId, setTweakTargetWidgetId] = useState<string | null>(null);
  const [isSubmittingPrompt, setIsSubmittingPrompt] = useState<boolean>(false);
  const [promptErrorMessage, setPromptErrorMessage] = useState<string | null>(null);
  const assistant = useAssistantSession(client, setSnapshot);
  const collapseAssistant = useCallback((): void => {
    assistant.setAssistantExpanded(false);
    assistant.clearAssistantError();
  }, [assistant.setAssistantExpanded, assistant.clearAssistantError]);

  const isEditModeRef = useRef<boolean>(isEditMode);
  isEditModeRef.current = isEditMode;
  const windowModeRef = useRef<WindowMode | undefined>(snapshot?.windowMode);
  windowModeRef.current = snapshot?.windowMode;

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

  const onCanvasCommand = useCallback(
    (command: CanvasCommandName): void => {
      switch (command) {
        case CANVAS_COMMANDS.OPEN_DRAWER:
          setDrawerOpen(true);
          setCanvasCommandSeq((seq) => seq + 1);
          return;
        case CANVAS_COMMANDS.ENTER_EDIT_MODE:
          setDrawerOpen(false);
          setTweakTargetWidgetId(null);
          setEditMode(true);
          setCanvasCommandSeq((seq) => seq + 1);
          return;
      }
    },
    [setDrawerOpen, setEditMode],
  );

  useBridgeSnapshotLifecycle(client, setSnapshot, setErrorMessage, setIsLoading, onCanvasCommand);

  const currentTheme = snapshot?.theme;
  useEffect(() => {
    if (currentTheme !== undefined && typeof document !== "undefined") {
      applyThemeTokensToRoot(currentTheme, document.documentElement, client.mode);
    }
  }, [currentTheme, client.mode]);

  useWindowModeTransitions(
    snapshot?.windowMode,
    setIsEditMode,
    setIsDrawerOpen,
    setTweakTargetWidgetId,
    setPromptErrorMessage,
    collapseAssistant,
  );

  const openPromptForWidget = useCallback(
    (widgetId: string): void => {
      setTweakTargetWidgetId(widgetId);
      setPromptErrorMessage(null);
      assistant.clearAssistantError();
      setSnapshot(clearStalePlannerError);
    },
    [assistant.clearAssistantError],
  );

  const closePromptTweak = useCallback((): void => {
    setTweakTargetWidgetId(null);
    setPromptErrorMessage(null);
    assistant.clearAssistantError();
    if (windowModeRef.current !== "hud") {
      assistant.setAssistantExpanded(false);
    }
    setSnapshot(clearStalePlannerError);
  }, [assistant.clearAssistantError, assistant.setAssistantExpanded]);

  const clearPromptError = useCallback((): void => {
    setPromptErrorMessage(null);
    assistant.clearAssistantError();
    setSnapshot(clearStalePlannerError);
  }, [assistant.clearAssistantError]);

  const layoutMutations = useWidgetLayoutMutations({
    client,
    snapshot,
    setSnapshot,
    setPendingWidgetIds,
    setErrorMessage,
  });
  const interactionActions = useWidgetInteractionActions(client, setSnapshot);
  const submitPrompt = usePromptSubmissionAction(
    client,
    setSnapshot,
    setTweakTargetWidgetId,
    setIsSubmittingPrompt,
    setPromptErrorMessage,
  );
  const { dismissHUD, refreshSignals, reportHitRegions } = useCanvasRpcActions(
    client,
    setSnapshot,
    setIsRefreshingSignals,
    setIsDrawerOpen,
    setTweakTargetWidgetId,
    setPromptErrorMessage,
    collapseAssistant,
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
    canvasCommandSeq,
    tweakTargetWidgetId,
    isSubmittingPrompt,
    promptErrorMessage,
    openPromptForWidget,
    closePromptTweak,
    clearPromptError,
    submitPrompt,
    ...assistant,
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

// 封装进入/退出 HUD、重置原生规划状态、刷新信号与上报热区的画布级 RPC 动作 Hook。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  type CanvasUpdateHitRegionsParams,
  type SignalTopic,
  type StateSnapshot,
  canvasLogger,
} from "@bridge/index";
import { type Dispatch, type SetStateAction, useCallback } from "react";
import { STORE_CONSTANTS } from "./constants";
import { resolveErrorMessage } from "./widgetMutations";

/** 请求从桌面常态平滑切入 HUD 态时的可选联动配置。 */
export interface EnterHUDOptions {
  expandAssistant?: boolean;
}

/** 构造画布级高频 RPC 动作所需的共享状态与回调依赖集合。 */
export interface CanvasRpcActionsDeps {
  client: BridgeClient;
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>;
  setIsRefreshingSignals: Dispatch<SetStateAction<boolean>>;
  setIsDrawerOpen: Dispatch<SetStateAction<boolean>>;
  setTweakTargetWidgetId: Dispatch<SetStateAction<string | null>>;
  setPromptErrorMessage: Dispatch<SetStateAction<string | null>>;
  setAssistantExpanded: (expanded: boolean) => void;
  collapseAssistant: () => void;
  preserveAssistantExpandRef: { current: boolean };
  hasPendingErrorRef: { readonly current: boolean };
}

/** 将快照中已确认关闭的规划器错误态归位为空闲态避免下次打开重现旧报错。 */
export function clearStalePlannerError(prev: StateSnapshot | null): StateSnapshot | null {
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

/** 静默通知原生将权威规划器状态重置为空闲态以防止下次推送快照复活旧报错。 */
export function clearNativePlannerStatusSilently(client: BridgeClient): void {
  void client.request(BRIDGE_METHODS.CANVAS_CLEAR_PLANNER_STATUS, {}).catch(() => undefined);
}

/** 构造进入与退出 HUD 模式两个窗口切换 RPC 动作回调。 */
function useHudTransitionActions(deps: CanvasRpcActionsDeps) {
  const {
    client,
    setSnapshot,
    setIsDrawerOpen,
    setTweakTargetWidgetId,
    setPromptErrorMessage,
    setAssistantExpanded,
    collapseAssistant,
    preserveAssistantExpandRef,
    hasPendingErrorRef,
  } = deps;

  const enterHUD = useCallback(
    async (options?: EnterHUDOptions): Promise<void> => {
      if (options?.expandAssistant === true) {
        preserveAssistantExpandRef.current = true;
        setAssistantExpanded(true);
      }
      try {
        await client.request(BRIDGE_METHODS.CANVAS_ENTER_HUD, {});
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message);
      }
    },
    [client, setAssistantExpanded, preserveAssistantExpandRef],
  );

  const dismissHUD = useCallback(async (): Promise<void> => {
    const hadError = hasPendingErrorRef.current;
    setIsDrawerOpen(false);
    setTweakTargetWidgetId(null);
    setPromptErrorMessage(null);
    collapseAssistant();
    setSnapshot(clearStalePlannerError);
    if (hadError) {
      clearNativePlannerStatusSilently(client);
    }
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
    hasPendingErrorRef,
  ]);

  return { enterHUD, dismissHUD };
}

/** 构造进入或退出 HUD、刷新信号与上报点击穿透热区四个高频 RPC 动作回调。 */
export function useCanvasRpcActions(deps: CanvasRpcActionsDeps) {
  const { client, setIsRefreshingSignals } = deps;
  const hudActions = useHudTransitionActions(deps);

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

  return { ...hudActions, refreshSignals, reportHitRegions };
}

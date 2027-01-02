// 封装桌面状态核心生命周期同步、窗口模式切换清场、命令分发与单卡微调控制辅助 Hook。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMode,
  type CanvasCommandName,
  type StateSnapshot,
  type WindowMode,
  canvasLogger,
} from "@bridge/index";
import { applyCircadianSpecularAngle, applyThemeTokensToRoot } from "@design-system/themeTokens";
import { type Dispatch, type SetStateAction, useCallback, useEffect, useRef } from "react";
import type { AssistantSessionHandle } from "./assistantState";
import { subscribeBridgeEvents } from "./bridgeEventSync";
import { clearNativePlannerStatusSilently, clearStalePlannerError } from "./canvasRpcActions";
import { STORE_CONSTANTS } from "./constants";
import { resolveErrorMessage } from "./storeHelpers";

/** 负责挂载拉取初始快照与订阅 Bridge 增量事件生命周期的辅助 Hook。 */
export function useBridgeSnapshotLifecycle(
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

/** 在窗口模式切换进入或退出 HUD 时清场编辑态、抽屉、微调与次级浮层并保护主动展开的对话流。 */
export function useWindowModeTransitions(
  windowMode: WindowMode | undefined,
  setEditMode: (editing: boolean) => void,
  setIsDrawerOpen: Dispatch<SetStateAction<boolean>>,
  setTweakTargetWidgetId: Dispatch<SetStateAction<string | null>>,
  setPromptErrorMessage: Dispatch<SetStateAction<string | null>>,
  setModeTransitionSeq: Dispatch<SetStateAction<number>>,
  collapseAssistant: () => void,
  preserveAssistantExpandRef: { current: boolean },
): void {
  const prevWindowModeRef = useRef<WindowMode | undefined>(windowMode);
  useEffect(() => {
    const prev = prevWindowModeRef.current;
    prevWindowModeRef.current = windowMode;
    if (prev !== undefined && windowMode !== undefined && prev !== windowMode) {
      setModeTransitionSeq((seq) => seq + 1);
    }
    if (windowMode === "hud") {
      setEditMode(false);
      setIsDrawerOpen(false);
      if (preserveAssistantExpandRef.current) {
        preserveAssistantExpandRef.current = false;
      }
    }
    if (prev === "hud" && windowMode !== "hud") {
      setIsDrawerOpen(false);
      setTweakTargetWidgetId(null);
      setPromptErrorMessage(null);
      collapseAssistant();
    }
  }, [
    windowMode,
    setEditMode,
    setIsDrawerOpen,
    setTweakTargetWidgetId,
    setPromptErrorMessage,
    setModeTransitionSeq,
    collapseAssistant,
    preserveAssistantExpandRef,
  ]);
}

/** 同步原生 ThemeState 19 项 Liquid Glass 变量与 30 分钟离散昼夜高光角度至画布根节点。 */
export function useThemeAndCircadianEffects(
  theme: StateSnapshot["theme"] | undefined,
  systemTimeNow: number | undefined,
  bridgeMode: BridgeMode,
): void {
  useEffect(() => {
    if (theme !== undefined && typeof document !== "undefined") {
      applyThemeTokensToRoot(theme, document.documentElement, bridgeMode);
    }
  }, [theme, bridgeMode]);

  useEffect(() => {
    if (systemTimeNow !== undefined && typeof document !== "undefined") {
      applyCircadianSpecularAngle(systemTimeNow, document.documentElement);
    }
  }, [systemTimeNow]);
}

/** 构造单卡微调呼出、退出与清空规划器历史报错三项 Prompt 生命周期控制回调。 */
export function usePromptTweakControls(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setEditMode: (editing: boolean) => void,
  setIsDrawerOpen: Dispatch<SetStateAction<boolean>>,
  setTweakTargetWidgetId: Dispatch<SetStateAction<string | null>>,
  setPromptErrorMessage: Dispatch<SetStateAction<string | null>>,
  windowModeRef: { readonly current: WindowMode | undefined },
  hasPendingErrorRef: { readonly current: boolean },
  assistant: Pick<AssistantSessionHandle, "clearAssistantError" | "setAssistantExpanded">,
) {
  const openPromptForWidget = useCallback(
    (widgetId: string): void => {
      setEditMode(false);
      setIsDrawerOpen(false);
      setTweakTargetWidgetId(widgetId);
      setPromptErrorMessage(null);
      assistant.clearAssistantError();
      setSnapshot(clearStalePlannerError);
    },
    [
      setEditMode,
      setIsDrawerOpen,
      setTweakTargetWidgetId,
      setPromptErrorMessage,
      setSnapshot,
      assistant.clearAssistantError,
    ],
  );

  const closePromptTweak = useCallback((): void => {
    const hadError = hasPendingErrorRef.current;
    setTweakTargetWidgetId(null);
    setPromptErrorMessage(null);
    assistant.clearAssistantError();
    if (windowModeRef.current !== "hud") {
      assistant.setAssistantExpanded(false);
    }
    setSnapshot(clearStalePlannerError);
    if (hadError) {
      clearNativePlannerStatusSilently(client);
    }
  }, [
    client,
    setSnapshot,
    setTweakTargetWidgetId,
    setPromptErrorMessage,
    windowModeRef,
    hasPendingErrorRef,
    assistant.clearAssistantError,
    assistant.setAssistantExpanded,
  ]);

  const clearPromptError = useCallback((): void => {
    setPromptErrorMessage(null);
    assistant.clearAssistantError();
    setSnapshot(clearStalePlannerError);
    clearNativePlannerStatusSilently(client);
  }, [client, setSnapshot, setPromptErrorMessage, assistant.clearAssistantError]);

  return { openPromptForWidget, closePromptTweak, clearPromptError };
}

// 封装桌面小组件的锁定、落位、收纳、恢复、永久删除、私有状态回写与安全动作调用 Hook。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  BridgeRpcError,
  type GridRect,
  type SafeAction,
  type StateSnapshot,
  type WidgetInstance,
  canvasLogger,
} from "@bridge/index";
import { type Dispatch, type SetStateAction, useCallback, useRef } from "react";
import { STORE_CONSTANTS } from "./constants";

/** 组件异步突变动作共享的状态写入依赖集合。 */
export interface WidgetMutationDeps {
  client: BridgeClient;
  snapshot: StateSnapshot | null;
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>;
  setPendingWidgetIds: Dispatch<SetStateAction<ReadonlySet<string>>>;
  setErrorMessage: Dispatch<SetStateAction<string | null>>;
}

/** 记录乐观位置提交前需用于局部回滚的网格与锁定快照。 */
interface PlacementRollbackSnapshot {
  readonly grid: GridRect;
  readonly locked: boolean;
}

/** 在活跃组件列表中替换为最新返回的小组件实例。 */
function replaceActiveWidget(widgets: WidgetInstance[], updated: WidgetInstance): WidgetInstance[] {
  return widgets.map((item) => (item.id === updated.id ? updated : item));
}

/** 在发起位置同步请求前乐观更新目标小组件的网格坐标与锁定状态。 */
function applyOptimisticPlacement(
  widgets: WidgetInstance[],
  widgetId: string,
  grid: GridRect,
  locked: boolean,
): WidgetInstance[] {
  return widgets.map((item) => (item.id === widgetId ? { ...item, grid, locked } : item));
}

/** 在乐观位置提交失败时仅回滚目标小组件的网格与锁定字段并保留并发状态更新。 */
function rollbackOptimisticPlacement(
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  widgetId: string,
  previous: PlacementRollbackSnapshot | null,
): void {
  if (previous === null) {
    return;
  }
  setSnapshot((prev) =>
    prev === null
      ? null
      : {
          ...prev,
          widgets: applyOptimisticPlacement(prev.widgets, widgetId, previous.grid, previous.locked),
        },
  );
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
      ? {
          ...item,
          state: { ...item.state, ...statePatch },
          updatedAt,
          lastInteractedAt: updatedAt,
        }
      : item,
  );
}

/** 提取未知异常对象的用户可读提示文案，并为缺失 Rust 工具链错误补全 rustup 安装指引。 */
export function resolveErrorMessage(error: unknown, fallback: string): string {
  if (
    error instanceof BridgeRpcError &&
    error.code === STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE
  ) {
    if (error.message.toLowerCase().includes(STORE_CONSTANTS.RUSTUP_KEYWORD)) {
      return error.message;
    }
    return STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE;
  }
  return error instanceof Error && error.message.length > 0 ? error.message : fallback;
}

/** 包装单个组件的待处理标记、错误清除与异常日志记录执行器。 */
async function runPendingWidgetTask(
  widgetId: string,
  setPendingWidgetIds: Dispatch<SetStateAction<ReadonlySet<string>>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
  task: () => Promise<void>,
): Promise<void> {
  setPendingWidgetIds((prev) => new Set([...prev, widgetId]));
  try {
    await task();
    setErrorMessage(null);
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

/** 构造带并发乱序保护与局部回滚能力的乐观小组件位置更新回调。 */
function useOptimisticPlacementMutation(
  deps: WidgetMutationDeps,
  snapshotRef: { readonly current: StateSnapshot | null },
) {
  const { client, setSnapshot, setPendingWidgetIds, setErrorMessage } = deps;
  const placementSeqRef = useRef<Map<string, number>>(new Map());

  return useCallback(
    async (widgetId: string, grid: GridRect, locked: boolean): Promise<void> => {
      const current = snapshotRef.current?.widgets.find((item) => item.id === widgetId);
      const previous: PlacementRollbackSnapshot | null =
        current === undefined ? null : { grid: current.grid, locked: current.locked };
      const seq = (placementSeqRef.current.get(widgetId) ?? 0) + 1;
      placementSeqRef.current.set(widgetId, seq);

      await runPendingWidgetTask(widgetId, setPendingWidgetIds, setErrorMessage, async () => {
        setSnapshot((prev) =>
          prev === null
            ? null
            : { ...prev, widgets: applyOptimisticPlacement(prev.widgets, widgetId, grid, locked) },
        );
        try {
          const result = await client.request(BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT, {
            widgetId,
            grid,
            locked,
          });
          if (placementSeqRef.current.get(widgetId) !== seq) {
            return;
          }
          setSnapshot((prev) =>
            prev === null
              ? null
              : { ...prev, widgets: replaceActiveWidget(prev.widgets, result.widget) },
          );
        } catch (error: unknown) {
          if (placementSeqRef.current.get(widgetId) !== seq) {
            return;
          }
          rollbackOptimisticPlacement(setSnapshot, widgetId, previous);
          throw error;
        }
      });
    },
    [client, snapshotRef, setSnapshot, setPendingWidgetIds, setErrorMessage],
  );
}

/** 构造小组件收纳、恢复与永久删除三项全量快照替换回调。 */
function useArchiveLifecycleMutations(deps: WidgetMutationDeps) {
  const { client, setSnapshot, setPendingWidgetIds, setErrorMessage } = deps;

  const archiveWidget = useCallback(
    async (widgetId: string): Promise<void> => {
      await runPendingWidgetTask(widgetId, setPendingWidgetIds, setErrorMessage, async () => {
        const result = await client.request(BRIDGE_METHODS.WIDGET_ARCHIVE, { widgetId });
        setSnapshot(result.snapshot);
      });
    },
    [client, setSnapshot, setPendingWidgetIds, setErrorMessage],
  );

  const restoreWidget = useCallback(
    async (widgetId: string, locked: boolean): Promise<void> => {
      await runPendingWidgetTask(widgetId, setPendingWidgetIds, setErrorMessage, async () => {
        const result = await client.request(BRIDGE_METHODS.WIDGET_RESTORE, { widgetId, locked });
        setSnapshot(result.snapshot);
      });
    },
    [client, setSnapshot, setPendingWidgetIds, setErrorMessage],
  );

  const deleteWidget = useCallback(
    async (widgetId: string): Promise<void> => {
      await runPendingWidgetTask(widgetId, setPendingWidgetIds, setErrorMessage, async () => {
        const result = await client.request(BRIDGE_METHODS.WIDGET_DELETE, { widgetId });
        setSnapshot(result.snapshot);
      });
    },
    [client, setSnapshot, setPendingWidgetIds, setErrorMessage],
  );

  return { archiveWidget, restoreWidget, deleteWidget };
}

/** 构造小组件锁定、落位更新、收纳、恢复与永久删除五项布局生命周期突变回调。 */
export function useWidgetLayoutMutations(deps: WidgetMutationDeps) {
  const { client, snapshot, setSnapshot, setPendingWidgetIds, setErrorMessage } = deps;
  const snapshotRef = useRef<StateSnapshot | null>(snapshot);
  snapshotRef.current = snapshot;

  const toggleWidgetLock = useCallback(
    async (widgetId: string): Promise<void> => {
      const target = snapshotRef.current?.widgets.find((item) => item.id === widgetId);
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
    [client, setSnapshot, setPendingWidgetIds, setErrorMessage],
  );

  const updateWidgetPlacement = useOptimisticPlacementMutation(deps, snapshotRef);
  const lifecycle = useArchiveLifecycleMutations(deps);

  return { toggleWidgetLock, updateWidgetPlacement, ...lifecycle };
}

/** 构造小组件私有状态回写与白名单安全原生动作调用回调。 */
export function useWidgetInteractionActions(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
) {
  const updateWidgetState = useCallback(
    async (widgetId: string, state: Record<string, unknown>): Promise<boolean> => {
      try {
        const res = await client.request(BRIDGE_METHODS.WIDGET_UPDATE_STATE, { widgetId, state });
        setSnapshot((prev) =>
          prev === null
            ? null
            : {
                ...prev,
                widgets: mergeWidgetPersistedState(
                  prev.widgets,
                  res.widgetId,
                  state,
                  res.updatedAt,
                ),
              },
        );
        return true;
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message, { widgetId });
        return false;
      }
    },
    [client, setSnapshot],
  );

  const invokeAction = useCallback(
    async (widgetId: string, action: SafeAction): Promise<boolean> => {
      try {
        await client.request(BRIDGE_METHODS.ACTION_INVOKE, { widgetId, action });
        return true;
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.ACTION_FAILED_MESSAGE);
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message, {
          widgetId,
          actionType: action.type,
        });
        return false;
      }
    },
    [client],
  );

  return { updateWidgetState, invokeAction };
}

/** 合并权威响应快照并在整桌布局重排时保留已下发的审校评分反馈文案。 */
function applyPromptResultSnapshot(
  prev: StateSnapshot | null,
  resultWidgetId: string,
  nextSnapshot: StateSnapshot,
): StateSnapshot {
  if (resultWidgetId !== STORE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID) {
    return nextSnapshot;
  }
  const hasIncomingMessage =
    nextSnapshot.plannerStatus.message !== null && nextSnapshot.plannerStatus.message.length > 0;
  if (hasIncomingMessage || prev === null || prev.plannerStatus.message === null) {
    return nextSnapshot;
  }
  return {
    ...nextSnapshot,
    plannerStatus: {
      ...nextSnapshot.plannerStatus,
      state: "ready",
      targetWidgetId: STORE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID,
      message: prev.plannerStatus.message,
      errorCode: null,
    },
  };
}

/** 构造提交自然语言新建、微调或整桌布局美化需求的异步 RPC 回调与提交状态管理。 */
export function usePromptSubmissionAction(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setTweakTargetWidgetId: Dispatch<SetStateAction<string | null>>,
  setIsSubmittingPrompt: Dispatch<SetStateAction<boolean>>,
  setPromptErrorMessage: Dispatch<SetStateAction<string | null>>,
) {
  return useCallback(
    async (prompt: string, targetWidgetId?: string): Promise<boolean> => {
      const trimmed = prompt.trim();
      if (trimmed.length === 0) {
        return false;
      }
      setIsSubmittingPrompt(true);
      setPromptErrorMessage(null);
      try {
        const params =
          targetWidgetId === undefined ? { prompt: trimmed } : { prompt: trimmed, targetWidgetId };
        const result = await client.request(BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT, params);
        setSnapshot((prev) => applyPromptResultSnapshot(prev, result.widgetId, result.snapshot));
        setTweakTargetWidgetId(null);
        setPromptErrorMessage(null);
        return true;
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.PROMPT_SUBMIT_FAILED_MESSAGE);
        canvasLogger.error(
          STORE_CONSTANTS.LOG_SCOPE,
          message,
          targetWidgetId === undefined ? undefined : { targetWidgetId },
        );
        setPromptErrorMessage(message);
        return false;
      } finally {
        setIsSubmittingPrompt(false);
      }
    },
    [client, setSnapshot, setTweakTargetWidgetId, setIsSubmittingPrompt, setPromptErrorMessage],
  );
}

/** 构造唤起原生 .sdpreset 单卡导出面板并向错误提示通路反馈结果的异步 RPC 回调。 */
export function usePresetExportAction(
  client: BridgeClient,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
  setPromptErrorMessage: Dispatch<SetStateAction<string | null>>,
) {
  return useCallback(
    async (widgetId: string, onOpened?: () => void): Promise<void> => {
      try {
        await client.request(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, { widgetIds: [widgetId] });
        setErrorMessage(null);
        setPromptErrorMessage(null);
        onOpened?.();
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.PRESET_EXPORT_FAILED_MESSAGE);
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message, { widgetId });
        setErrorMessage(message);
        setPromptErrorMessage(message);
      }
    },
    [client, setErrorMessage, setPromptErrorMessage],
  );
}

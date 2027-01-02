// 管理小组件外观 60fps 瞬态预览、外观防抖落盘、批量应用单次快照撤销与受控背景图采集 Hook。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  type StateSnapshot,
  type WidgetAppearance,
  type WidgetPickBackdropAssetParams,
  type WidgetPickBackdropAssetResult,
  type WidgetUpdateAppearanceParams,
  type WidgetUpdateAppearanceResult,
  canvasLogger,
} from "@bridge/index";
import { type Dispatch, type SetStateAction, useCallback, useState } from "react";
import { STORE_CONSTANTS } from "./constants";
import { deduplicateSnapshot } from "./snapshotEquality";
import { resolveErrorMessage } from "./widgetMutations";

/** 单张小组件在样式工坊拖动滑块或切预设期间的瞬态预览条目。 */
export interface AppearancePreviewEntry {
  readonly appearance: WidgetAppearance | null;
  readonly isBlurPreviewing: boolean;
}

/** 暴露给画布与样式工坊的外观预览、落盘与背景图采集动作集合。 */
export interface WidgetAppearanceActions {
  previewAppearances: Readonly<Record<string, AppearancePreviewEntry>>;
  setWidgetAppearancePreview(
    widgetId: string,
    appearance: WidgetAppearance | null,
    isBlurPreviewing?: boolean,
  ): void;
  clearWidgetAppearancePreview(widgetId: string): void;
  updateWidgetAppearance(
    params: WidgetUpdateAppearanceParams,
  ): Promise<WidgetUpdateAppearanceResult | null>;
  pickBackdropAsset(
    params: WidgetPickBackdropAssetParams,
  ): Promise<WidgetPickBackdropAssetResult | null>;
  restoreBatchAppearances(
    previousByWidgetId: Readonly<Record<string, WidgetAppearance | null>>,
  ): Promise<void>;
}

/** 批量撤销外观更新请求汇总后的最终权威快照与待清理条目结果。 */
interface BatchRestoreOutcome {
  readonly finalSnapshot: StateSnapshot | null;
  readonly restoredIds: readonly string[];
  readonly lastError: string | null;
}

/** 从预览映射中移除指定组件标识条目，保持其余预览条目引用稳定。 */
function omitPreviewKey(
  prev: Readonly<Record<string, AppearancePreviewEntry>>,
  widgetId: string,
): Readonly<Record<string, AppearancePreviewEntry>> {
  if (!(widgetId in prev)) {
    return prev;
  }
  const next: Record<string, AppearancePreviewEntry> = { ...prev };
  delete next[widgetId];
  return next;
}

/** 从预览映射中一次性移除多个组件标识条目，无命中时返回原映射引用。 */
function omitPreviewKeys(
  prev: Readonly<Record<string, AppearancePreviewEntry>>,
  widgetIds: readonly string[],
): Readonly<Record<string, AppearancePreviewEntry>> {
  const hasAny = widgetIds.some((id) => id in prev);
  if (!hasAny) {
    return prev;
  }
  const next: Record<string, AppearancePreviewEntry> = { ...prev };
  for (const id of widgetIds) {
    delete next[id];
  }
  return next;
}

/** 顺序向原生提交批量外观还原请求并汇总最终快照以避免中间帧重渲染。 */
async function executeBatchAppearanceRestore(
  client: BridgeClient,
  entries: readonly (readonly [string, WidgetAppearance | null])[],
): Promise<BatchRestoreOutcome> {
  let finalSnapshot: StateSnapshot | null = null;
  let lastError: string | null = null;
  const restoredIds: string[] = [];
  for (const [widgetId, appearance] of entries) {
    try {
      const result = await client.request(BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE, {
        widgetId,
        appearance,
      });
      finalSnapshot = result.snapshot;
      restoredIds.push(widgetId);
    } catch (error: unknown) {
      const message = resolveErrorMessage(error, STORE_CONSTANTS.APPEARANCE_UPDATE_FAILED_MESSAGE);
      canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message, { widgetId });
      lastError = message;
    }
  }
  return { finalSnapshot, restoredIds, lastError };
}

/** 构造执行 widget.updateAppearance RPC 并清理对应瞬态预览的回调 Hook。 */
function useUpdateAppearanceCallback(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setPreviewAppearances: Dispatch<SetStateAction<Readonly<Record<string, AppearancePreviewEntry>>>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
) {
  return useCallback(
    async (params: WidgetUpdateAppearanceParams): Promise<WidgetUpdateAppearanceResult | null> => {
      try {
        const result = await client.request(BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE, params);
        setSnapshot((prev) => deduplicateSnapshot(prev, result.snapshot));
        setPreviewAppearances((prev) =>
          params.applyToAll === true ? {} : omitPreviewKey(prev, params.widgetId),
        );
        setErrorMessage(null);
        return result;
      } catch (error: unknown) {
        const message = resolveErrorMessage(
          error,
          STORE_CONSTANTS.APPEARANCE_UPDATE_FAILED_MESSAGE,
        );
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message, { widgetId: params.widgetId });
        setErrorMessage(message);
        return null;
      }
    },
    [client, setSnapshot, setPreviewAppearances, setErrorMessage],
  );
}

/** 构造执行 widget.pickBackdropAsset RPC 并更新快照与清理预览的回调 Hook。 */
function usePickBackdropCallback(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setPreviewAppearances: Dispatch<SetStateAction<Readonly<Record<string, AppearancePreviewEntry>>>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
) {
  return useCallback(
    async (
      params: WidgetPickBackdropAssetParams,
    ): Promise<WidgetPickBackdropAssetResult | null> => {
      try {
        const result = await client.request(BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET, params);
        if (!result.cancelled && result.snapshot !== undefined && result.snapshot !== null) {
          const nextSnapshot = result.snapshot;
          setSnapshot((prev) => deduplicateSnapshot(prev, nextSnapshot));
          setPreviewAppearances((prev) => omitPreviewKey(prev, params.widgetId));
        }
        setErrorMessage(null);
        return result;
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.BACKDROP_PICK_FAILED_MESSAGE);
        canvasLogger.error(STORE_CONSTANTS.LOG_SCOPE, message, {
          widgetId: params.widgetId,
          mode: params.mode,
        });
        setErrorMessage(message);
        return null;
      }
    },
    [client, setSnapshot, setPreviewAppearances, setErrorMessage],
  );
}

/** 构造批量撤销外观更新并仅在末尾提交单次最终快照的回调 Hook。 */
function useRestoreBatchAppearancesCallback(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setPreviewAppearances: Dispatch<SetStateAction<Readonly<Record<string, AppearancePreviewEntry>>>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
) {
  return useCallback(
    async (
      previousByWidgetId: Readonly<Record<string, WidgetAppearance | null>>,
    ): Promise<void> => {
      const entries = Object.entries(previousByWidgetId);
      if (entries.length === 0) {
        return;
      }
      const outcome = await executeBatchAppearanceRestore(client, entries);
      if (outcome.finalSnapshot !== null) {
        const finalSnapshot = outcome.finalSnapshot;
        setSnapshot((prev) => deduplicateSnapshot(prev, finalSnapshot));
        setPreviewAppearances((prev) => omitPreviewKeys(prev, outcome.restoredIds));
      }
      setErrorMessage(outcome.lastError);
    },
    [client, setSnapshot, setPreviewAppearances, setErrorMessage],
  );
}

/** 构造管理小组件外观 60fps 预览状态、RPC 落盘、选图与批量单次撤销的组合 Hook。 */
export function useWidgetAppearanceMutations(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
): WidgetAppearanceActions {
  const [previewAppearances, setPreviewAppearances] = useState<
    Readonly<Record<string, AppearancePreviewEntry>>
  >({});

  const setWidgetAppearancePreview = useCallback(
    (widgetId: string, appearance: WidgetAppearance | null, isBlurPreviewing = false): void => {
      setPreviewAppearances((prev) => ({
        ...prev,
        [widgetId]: { appearance, isBlurPreviewing },
      }));
    },
    [],
  );

  const clearWidgetAppearancePreview = useCallback((widgetId: string): void => {
    setPreviewAppearances((prev) => omitPreviewKey(prev, widgetId));
  }, []);

  const updateWidgetAppearance = useUpdateAppearanceCallback(
    client,
    setSnapshot,
    setPreviewAppearances,
    setErrorMessage,
  );
  const pickBackdropAsset = usePickBackdropCallback(
    client,
    setSnapshot,
    setPreviewAppearances,
    setErrorMessage,
  );
  const restoreBatchAppearances = useRestoreBatchAppearancesCallback(
    client,
    setSnapshot,
    setPreviewAppearances,
    setErrorMessage,
  );

  return {
    previewAppearances,
    setWidgetAppearancePreview,
    clearWidgetAppearancePreview,
    updateWidgetAppearance,
    pickBackdropAsset,
    restoreBatchAppearances,
  };
}

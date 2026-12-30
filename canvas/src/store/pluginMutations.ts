// 封装 Rust 插件批准运行、启停切换与移除操作的异步 RPC 调用与加载态管理 Hook。
import { BRIDGE_METHODS, type BridgeClient, type StateSnapshot, canvasLogger } from "@bridge/index";
import { type Dispatch, type SetStateAction, useCallback, useState } from "react";
import { STORE_CONSTANTS } from "./constants";
import { resolveErrorMessage } from "./widgetMutations";

/** Rust 插件生命周期异步操作与待处理标识集合返回契约。 */
export interface PluginLifecycleActions {
  pendingPluginIds: ReadonlySet<string>;
  approvePlugin(pluginId: string): Promise<void>;
  setPluginEnabled(pluginId: string, enabled: boolean): Promise<void>;
  removePlugin(pluginId: string): Promise<void>;
}

/** 包装单个插件的加载中标记、错误清理与异常日志上报执行器。 */
async function runPendingPluginTask(
  pluginId: string,
  setPendingPluginIds: Dispatch<SetStateAction<ReadonlySet<string>>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
  task: () => Promise<void>,
): Promise<void> {
  setPendingPluginIds((prev) => new Set([...prev, pluginId]));
  try {
    await task();
    setErrorMessage(null);
  } catch (error: unknown) {
    const message = resolveErrorMessage(error, STORE_CONSTANTS.PLUGIN_ACTION_FAILED_MESSAGE);
    canvasLogger.error(STORE_CONSTANTS.PLUGIN_LOG_SCOPE, message, { pluginId });
    setErrorMessage(message);
  } finally {
    setPendingPluginIds((prev) => {
      const next = new Set(prev);
      next.delete(pluginId);
      return next;
    });
  }
}

/** 构造批准插件、启停插件与移除插件三项同步快照的状态突变回调 Hook。 */
export function usePluginLifecycleMutations(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
): PluginLifecycleActions {
  const [pendingPluginIds, setPendingPluginIds] = useState<ReadonlySet<string>>(new Set());

  const approvePlugin = useCallback(
    async (pluginId: string): Promise<void> => {
      await runPendingPluginTask(pluginId, setPendingPluginIds, setErrorMessage, async () => {
        const result = await client.request(BRIDGE_METHODS.PLUGIN_APPROVE, { pluginId });
        setSnapshot(result.snapshot);
      });
    },
    [client, setSnapshot, setErrorMessage],
  );

  const setPluginEnabled = useCallback(
    async (pluginId: string, enabled: boolean): Promise<void> => {
      await runPendingPluginTask(pluginId, setPendingPluginIds, setErrorMessage, async () => {
        const result = await client.request(BRIDGE_METHODS.PLUGIN_SET_ENABLED, {
          pluginId,
          enabled,
        });
        setSnapshot(result.snapshot);
      });
    },
    [client, setSnapshot, setErrorMessage],
  );

  const removePlugin = useCallback(
    async (pluginId: string): Promise<void> => {
      await runPendingPluginTask(pluginId, setPendingPluginIds, setErrorMessage, async () => {
        const result = await client.request(BRIDGE_METHODS.PLUGIN_REMOVE, { pluginId });
        setSnapshot(result.snapshot);
      });
    },
    [client, setSnapshot, setErrorMessage],
  );

  return { pendingPluginIds, approvePlugin, setPluginEnabled, removePlugin };
}

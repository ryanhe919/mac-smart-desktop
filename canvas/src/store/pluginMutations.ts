// 封装 Rust 插件批准运行、启停切换与移除操作的异步 RPC 调用与加载态管理 Hook。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  type PluginGetLogsParams,
  type PluginGetLogsResult,
  type PluginInvokeCommandParams,
  type PluginInvokeCommandResult,
  type PluginRollbackParams,
  type PluginUpdateConfigParams,
  type StateSnapshot,
  canvasLogger,
} from "@bridge/index";
import { type Dispatch, type SetStateAction, useCallback, useState } from "react";
import { STORE_CONSTANTS } from "./constants";
import { deduplicateSnapshot } from "./snapshotEquality";
import { resolveErrorMessage, runPendingTask } from "./storeHelpers";

/** Rust 插件生命周期、双向命令、热更新配置、日志查询与回滚异步操作返回契约。 */
export interface PluginLifecycleActions {
  pendingPluginIds: ReadonlySet<string>;
  approvePlugin(pluginId: string): Promise<void>;
  setPluginEnabled(pluginId: string, enabled: boolean): Promise<void>;
  removePlugin(pluginId: string): Promise<void>;
  invokePluginCommand(params: PluginInvokeCommandParams): Promise<PluginInvokeCommandResult>;
  updatePluginConfig(params: PluginUpdateConfigParams): Promise<boolean>;
  getPluginLogs(params: PluginGetLogsParams): Promise<PluginGetLogsResult | null>;
  rollbackPlugin(params: PluginRollbackParams): Promise<boolean>;
}

/** 包装单个插件的加载中标记、错误清理与异常日志上报执行器。 */
function runPendingPluginTask(
  pluginId: string,
  setPendingPluginIds: Dispatch<SetStateAction<ReadonlySet<string>>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
  task: () => Promise<void>,
): Promise<void> {
  return runPendingTask(
    {
      id: pluginId,
      idLogKey: STORE_CONSTANTS.PLUGIN_ID_LOG_KEY,
      logScope: STORE_CONSTANTS.PLUGIN_LOG_SCOPE,
      fallbackError: STORE_CONSTANTS.PLUGIN_ACTION_FAILED_MESSAGE,
      setPendingIds: setPendingPluginIds,
      setErrorMessage,
    },
    task,
  );
}

/** 执行返回最新快照的插件突变请求并返回是否成功回写的布尔结果。 */
async function runBooleanPluginSnapshotTask(
  pluginId: string,
  setPendingPluginIds: Dispatch<SetStateAction<ReadonlySet<string>>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  requestSnapshot: () => Promise<{ snapshot: StateSnapshot }>,
): Promise<boolean> {
  let succeeded = false;
  await runPendingPluginTask(pluginId, setPendingPluginIds, setErrorMessage, async () => {
    const result = await requestSnapshot();
    setSnapshot((prev) => deduplicateSnapshot(prev, result.snapshot));
    succeeded = true;
  });
  return succeeded;
}

/** 构造双向插件指令调用、热更新配置、日志查询与版本回滚四项 v2 操作回调 Hook。 */
function usePluginV2Mutations(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setPendingPluginIds: Dispatch<SetStateAction<ReadonlySet<string>>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
) {
  const invokePluginCommand = useCallback(
    async (params: PluginInvokeCommandParams): Promise<PluginInvokeCommandResult> =>
      client.request(BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND, params),
    [client],
  );
  const updatePluginConfig = useCallback(
    (params: PluginUpdateConfigParams): Promise<boolean> =>
      runBooleanPluginSnapshotTask(
        params.pluginId,
        setPendingPluginIds,
        setErrorMessage,
        setSnapshot,
        () => client.request(BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG, params),
      ),
    [client, setSnapshot, setPendingPluginIds, setErrorMessage],
  );
  const getPluginLogs = useCallback(
    async (params: PluginGetLogsParams): Promise<PluginGetLogsResult | null> => {
      try {
        return await client.request(BRIDGE_METHODS.PLUGIN_GET_LOGS, params);
      } catch (error: unknown) {
        const message = resolveErrorMessage(error, STORE_CONSTANTS.PLUGIN_LOGS_FAILED_MESSAGE);
        canvasLogger.warn(STORE_CONSTANTS.PLUGIN_LOG_SCOPE, message, { pluginId: params.pluginId });
        return null;
      }
    },
    [client],
  );
  const rollbackPlugin = useCallback(
    (params: PluginRollbackParams): Promise<boolean> =>
      runBooleanPluginSnapshotTask(
        params.pluginId,
        setPendingPluginIds,
        setErrorMessage,
        setSnapshot,
        () => client.request(BRIDGE_METHODS.PLUGIN_ROLLBACK, params),
      ),
    [client, setSnapshot, setPendingPluginIds, setErrorMessage],
  );
  return { invokePluginCommand, updatePluginConfig, getPluginLogs, rollbackPlugin };
}

/** 构造批准、启停、移除及 v2 双向命令与配置回滚全部插件状态突变回调 Hook。 */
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
        setSnapshot((prev) => deduplicateSnapshot(prev, result.snapshot));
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
        setSnapshot((prev) => deduplicateSnapshot(prev, result.snapshot));
      });
    },
    [client, setSnapshot, setErrorMessage],
  );

  const removePlugin = useCallback(
    async (pluginId: string): Promise<void> => {
      await runPendingPluginTask(pluginId, setPendingPluginIds, setErrorMessage, async () => {
        const result = await client.request(BRIDGE_METHODS.PLUGIN_REMOVE, { pluginId });
        setSnapshot((prev) => deduplicateSnapshot(prev, result.snapshot));
      });
    },
    [client, setSnapshot, setErrorMessage],
  );

  const v2 = usePluginV2Mutations(client, setSnapshot, setPendingPluginIds, setErrorMessage);
  return { pendingPluginIds, approvePlugin, setPluginEnabled, removePlugin, ...v2 };
}

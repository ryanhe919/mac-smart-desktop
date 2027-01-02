// 订阅全部原生 Bridge 增量事件并将内置信号、插件信号与插件运行态合并至桌面状态快照。
import {
  BRIDGE_EVENT_TOPICS,
  type BridgeClient,
  type CanvasCommandName,
  type SignalUpdatedPayload,
  type SignalsMap,
  type StateSnapshot,
} from "@bridge/index";
import type { Dispatch, SetStateAction } from "react";
import {
  arePlannerStatusesEquivalent,
  arePluginListsEquivalent,
  areRustToolchainsEquivalent,
  areThemesEquivalent,
  deduplicateSnapshot,
} from "./snapshotEquality";

/** 将单个内置信号主题增量更新载荷合并至全量信号映射表。 */
export function mergeSignalUpdate(signals: SignalsMap, update: SignalUpdatedPayload): SignalsMap {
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

/** 订阅 Rust 插件增量信号与插件状态事件并返回退订函数列表。 */
function subscribePluginBridgeEvents(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
): Array<() => void> {
  return [
    client.subscribe(BRIDGE_EVENT_TOPICS.PLUGIN_SIGNAL_UPDATED, (signalData) => {
      setSnapshot((prev) =>
        prev === null
          ? null
          : {
              ...prev,
              pluginSignals: { ...prev.pluginSignals, [signalData.topic]: signalData },
            },
      );
    }),
    client.subscribe(BRIDGE_EVENT_TOPICS.PLUGIN_STATE_CHANGED, ({ plugins, rustToolchain }) => {
      setSnapshot((prev) =>
        prev === null ||
        (arePluginListsEquivalent(prev.plugins, plugins) &&
          areRustToolchainsEquivalent(prev.rustToolchain, rustToolchain))
          ? prev
          : { ...prev, plugins, rustToolchain },
      );
    }),
  ];
}

/** 向 Bridge 订阅全部原生推送事件并在等价状态到达时跳过多余快照替换。 */
export function subscribeBridgeEvents(
  client: BridgeClient,
  setSnapshot: Dispatch<SetStateAction<StateSnapshot | null>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
  onCanvasCommand: (command: CanvasCommandName) => void,
): () => void {
  const unsubscribers = [
    client.subscribe(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, (nextSnapshot) => {
      setSnapshot((prev) => deduplicateSnapshot(prev, nextSnapshot));
      setErrorMessage(null);
    }),
    client.subscribe(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, ({ mode }) => {
      setSnapshot((prev) =>
        prev === null || prev.windowMode === mode ? prev : { ...prev, windowMode: mode },
      );
    }),
    client.subscribe(BRIDGE_EVENT_TOPICS.THEME_UPDATED, (theme) => {
      setSnapshot((prev) =>
        prev === null || areThemesEquivalent(prev.theme, theme) ? prev : { ...prev, theme },
      );
    }),
    client.subscribe(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, (update) => {
      setSnapshot((prev) =>
        prev === null ? null : { ...prev, signals: mergeSignalUpdate(prev.signals, update) },
      );
    }),
    client.subscribe(BRIDGE_EVENT_TOPICS.PLANNER_STATUS, (plannerStatus) => {
      setSnapshot((prev) =>
        prev === null || arePlannerStatusesEquivalent(prev.plannerStatus, plannerStatus)
          ? prev
          : { ...prev, plannerStatus },
      );
    }),
    client.subscribe(BRIDGE_EVENT_TOPICS.CANVAS_COMMAND, ({ command }) => onCanvasCommand(command)),
    ...subscribePluginBridgeEvents(client, setSnapshot),
  ];
  return () => {
    for (const unsubscribe of unsubscribers) {
      unsubscribe();
    }
  };
}

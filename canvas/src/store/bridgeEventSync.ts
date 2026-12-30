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

/** 向 Bridge 订阅全部原生推送事件并返回统一退订清理函数。 */
export function subscribeBridgeEvents(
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
      setSnapshot((prev) => (prev === null ? null : { ...prev, plugins, rustToolchain }));
    }),
  ];
  return () => {
    for (const unsubscribe of unsubscribers) {
      unsubscribe();
    }
  };
}

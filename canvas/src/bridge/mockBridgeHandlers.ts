// 实现 Mock Bridge 的强类型 RPC 方法处理器、信号增量刷新与安全动作记录分发。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  SIGNAL_TOPICS,
} from "./constants";
import { canvasLogger } from "./logger";
import { createMockAppearanceController } from "./mockAppearanceOps";
import { createMockAssistantController } from "./mockAssistantOps";
import { updateMockWidgetPlacement } from "./mockLayoutOps";
import {
  getMockPluginLogs,
  invokeMockPluginCommand,
  rollbackMockPlugin,
  updateMockPluginConfig,
} from "./mockPluginCommandOps";
import {
  approveMockPlugin,
  listMockPlugins,
  removeMockPlugin,
  scanLocalMockPlugins,
  setMockPluginEnabled,
} from "./mockPluginOps";
import {
  archiveMockWidget,
  deleteMockWidget,
  exportMockWidgetsPreset,
  mutateMockWidget,
  requireActiveWidget,
  restoreMockWidget,
  submitMockPrompt,
  updateMockWidgetState,
} from "./mockWidgetOps";
import { BridgeRpcError } from "./nativeBridge";
import type {
  ActionInvokeParams,
  BridgeEventMap,
  BridgeEventTopic,
  BridgeMethodMap,
  BridgeMethodName,
  CanvasUpdateHitRegionsParams,
  MockExecutedAction,
  SignalTopic,
  StateSnapshot,
  TimestampMs,
} from "./types";
import { isSafeAction } from "./validators";

/** 强类型 Mock RPC 方法分发表类型。 */
export type MockMethodHandlerMap = {
  [K in BridgeMethodName]: (params: BridgeMethodMap[K]["params"]) => BridgeMethodMap[K]["result"];
};

/** Mock 事件派发函数签名类型。 */
export type MockEventEmitter = <T extends BridgeEventTopic>(
  topic: T,
  payload: BridgeEventMap[T],
) => void;

/** Mock 处理器所需的共享快照、事件派发与观测回调集合。 */
export interface MockHandlerDeps {
  snapshot: StateSnapshot;
  emit: MockEventEmitter;
  onUpdateHitRegions: (params: CanvasUpdateHitRegionsParams) => void;
  onRecordAction: (entry: MockExecutedAction) => void;
}

/** 刷新单个信号主题时间戳并派发对应的增量更新事件。 */
function refreshAndEmitSignal(
  snapshot: StateSnapshot,
  emit: MockEventEmitter,
  topic: SignalTopic,
  now: TimestampMs,
): void {
  switch (topic) {
    case "projects.recent": {
      const next = { ...snapshot.signals["projects.recent"], updatedAt: now };
      snapshot.signals["projects.recent"] = next;
      emit(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, { signal: "projects.recent", data: next });
      return;
    }
    case "ports.listening": {
      const next = { ...snapshot.signals["ports.listening"], updatedAt: now };
      snapshot.signals["ports.listening"] = next;
      emit(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, { signal: "ports.listening", data: next });
      return;
    }
    case "context.brief": {
      const next = { ...snapshot.signals["context.brief"], generatedAt: now };
      snapshot.signals["context.brief"] = next;
      emit(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, { signal: "context.brief", data: next });
      return;
    }
    case "inbox.recent": {
      const next = { ...snapshot.signals["inbox.recent"], updatedAt: now };
      snapshot.signals["inbox.recent"] = next;
      emit(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, { signal: "inbox.recent", data: next });
      return;
    }
    case "chrome.recent": {
      const next = { ...snapshot.signals["chrome.recent"], updatedAt: now };
      snapshot.signals["chrome.recent"] = next;
      emit(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, { signal: "chrome.recent", data: next });
      return;
    }
    case "system.time": {
      const next = { ...snapshot.signals["system.time"], now };
      snapshot.signals["system.time"] = next;
      emit(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, { signal: "system.time", data: next });
      return;
    }
  }
}

/** 校验并记录 Mock 模式下执行的安全动作同时派发可观测窗口事件。 */
function handleMockActionInvoke(
  snapshot: StateSnapshot,
  params: ActionInvokeParams,
  onRecordAction: (entry: MockExecutedAction) => void,
): { executed: true } {
  requireActiveWidget(snapshot, params.widgetId);
  if (!isSafeAction(params.action)) {
    throw new BridgeRpcError("INVALID_PARAMS", BRIDGE_ERROR_MESSAGES.INVALID_ACTION);
  }
  const entry: MockExecutedAction = {
    widgetId: params.widgetId,
    action: structuredClone(params.action),
    ts: Date.now(),
  };
  onRecordAction(entry);
  canvasLogger.info(BRIDGE_CONSTANTS.LOGGER_SCOPE_MOCK, BRIDGE_METHODS.ACTION_INVOKE, {
    widgetId: entry.widgetId,
    actionType: entry.action.type,
  });
  if (typeof window !== "undefined" && typeof CustomEvent === "function") {
    window.dispatchEvent(
      new CustomEvent<MockExecutedAction>(BRIDGE_CONSTANTS.MOCK_ACTION_EVENT_NAME, {
        detail: entry,
      }),
    );
  }
  return { executed: true };
}

/** 批量刷新指定或全部本地只读信号主题并返回实际刷新的主题列表。 */
function refreshMockSignalTopics(
  snapshot: StateSnapshot,
  emit: MockEventEmitter,
  topics?: readonly SignalTopic[],
): { refreshedTopics: SignalTopic[] } {
  const targetTopics: SignalTopic[] =
    topics !== undefined && topics.length > 0 ? [...topics] : [...SIGNAL_TOPICS];
  const now = Date.now();
  for (const topic of targetTopics) {
    refreshAndEmitSignal(snapshot, emit, topic, now);
  }
  return { refreshedTopics: targetTopics };
}

/** 构建画布窗口模式、热区同步、信号刷新与安全动作相关的 Mock RPC 处理子表。 */
function createCanvasMockHandlers(deps: MockHandlerDeps) {
  const { snapshot, emit, onUpdateHitRegions, onRecordAction } = deps;
  return {
    [BRIDGE_METHODS.CANVAS_READY]: () => structuredClone(snapshot),
    [BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS]: (params: CanvasUpdateHitRegionsParams) => {
      onUpdateHitRegions(structuredClone(params));
      return {};
    },
    [BRIDGE_METHODS.CANVAS_ENTER_HUD]: () => {
      if (snapshot.windowMode !== "hud") {
        snapshot.windowMode = "hud";
        emit(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, { mode: "hud" });
      }
      return {};
    },
    [BRIDGE_METHODS.CANVAS_DISMISS_HUD]: () => {
      if (snapshot.windowMode === "hud") {
        snapshot.windowMode = "desktop";
        emit(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, { mode: "desktop" });
      }
      return {};
    },
    [BRIDGE_METHODS.CANVAS_CLEAR_PLANNER_STATUS]: () => {
      snapshot.plannerStatus = {
        state: "idle",
        requestId: null,
        targetWidgetId: null,
        message: null,
        errorCode: null,
      };
      return {};
    },
    [BRIDGE_METHODS.CANVAS_REPORT_LOG]: () => ({ recorded: true as const }),
    [BRIDGE_METHODS.SIGNAL_REFRESH]: (params: BridgeMethodMap["signal.refresh"]["params"]) =>
      refreshMockSignalTopics(snapshot, emit, params.topics),
    [BRIDGE_METHODS.ACTION_INVOKE]: (params: ActionInvokeParams) =>
      handleMockActionInvoke(snapshot, params, onRecordAction),
    [BRIDGE_METHODS.PRESET_EXPORT_WIDGETS]: (
      params: BridgeMethodMap["preset.exportWidgets"]["params"],
    ) => exportMockWidgetsPreset(snapshot, params),
  };
}

/** 构建小组件位置、锁定、私有状态、外观、背景图与生命周期相关的 Mock RPC 处理子表。 */
function createWidgetMockHandlers(snapshot: StateSnapshot, emit: MockEventEmitter) {
  const appearanceController = createMockAppearanceController(snapshot);
  let promptSequence = 0;
  return {
    [BRIDGE_METHODS.WIDGET_SET_LOCKED]: (params: BridgeMethodMap["widget.setLocked"]["params"]) =>
      mutateMockWidget(snapshot, params.widgetId, params.locked),
    [BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]: (
      params: BridgeMethodMap["widget.updatePlacement"]["params"],
    ) =>
      updateMockWidgetPlacement(snapshot, params.widgetId, params.grid, params.locked, (next) =>
        emit(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, next),
      ),
    [BRIDGE_METHODS.WIDGET_UPDATE_STATE]: (
      params: BridgeMethodMap["widget.updateState"]["params"],
    ) => updateMockWidgetState(snapshot, params.widgetId, params.state),
    [BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE]: (
      params: BridgeMethodMap["widget.updateAppearance"]["params"],
    ) => appearanceController.updateAppearance(params),
    [BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET]: (
      params: BridgeMethodMap["widget.pickBackdropAsset"]["params"],
    ) => appearanceController.pickBackdropAsset(params),
    [BRIDGE_METHODS.WIDGET_ARCHIVE]: (params: BridgeMethodMap["widget.archive"]["params"]) =>
      archiveMockWidget(snapshot, params.widgetId),
    [BRIDGE_METHODS.WIDGET_RESTORE]: (params: BridgeMethodMap["widget.restore"]["params"]) =>
      restoreMockWidget(snapshot, params.widgetId, params.locked),
    [BRIDGE_METHODS.WIDGET_DELETE]: (params: BridgeMethodMap["widget.delete"]["params"]) =>
      deleteMockWidget(snapshot, params.widgetId),
    [BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT]: (
      params: BridgeMethodMap["widget.submitPrompt"]["params"],
    ) => {
      promptSequence += 1;
      return submitMockPrompt(snapshot, params, emit, promptSequence);
    },
  };
}

/** 构建对话助手与 Rust 插件全生命周期相关的 Mock RPC 处理子表。 */
function createAssistantAndPluginMockHandlers(snapshot: StateSnapshot, emit: MockEventEmitter) {
  const assistantController = createMockAssistantController(snapshot, emit);
  return {
    [BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE]: (
      params: BridgeMethodMap["assistant.sendMessage"]["params"],
    ) => assistantController.sendMessage(params),
    [BRIDGE_METHODS.ASSISTANT_UNDO_TURN]: (
      params: BridgeMethodMap["assistant.undoTurn"]["params"],
    ) => assistantController.undoTurn(params),
    [BRIDGE_METHODS.ASSISTANT_RESET_SESSION]: (
      params: BridgeMethodMap["assistant.resetSession"]["params"],
    ) => assistantController.resetSession(params),
    [BRIDGE_METHODS.PLUGIN_LIST]: () => listMockPlugins(snapshot),
    [BRIDGE_METHODS.PLUGIN_APPROVE]: (params: BridgeMethodMap["plugin.approve"]["params"]) =>
      approveMockPlugin(snapshot, params.pluginId, emit),
    [BRIDGE_METHODS.PLUGIN_SET_ENABLED]: (params: BridgeMethodMap["plugin.setEnabled"]["params"]) =>
      setMockPluginEnabled(snapshot, params.pluginId, params.enabled, emit),
    [BRIDGE_METHODS.PLUGIN_REMOVE]: (params: BridgeMethodMap["plugin.remove"]["params"]) =>
      removeMockPlugin(snapshot, params.pluginId, emit),
    [BRIDGE_METHODS.PLUGIN_SCAN_LOCAL]: () => scanLocalMockPlugins(snapshot, emit),
    [BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND]: (
      params: BridgeMethodMap["plugin.invokeCommand"]["params"],
    ) => invokeMockPluginCommand(snapshot, params, emit),
    [BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG]: (
      params: BridgeMethodMap["plugin.updateConfig"]["params"],
    ) => updateMockPluginConfig(snapshot, params, emit),
    [BRIDGE_METHODS.PLUGIN_GET_LOGS]: (params: BridgeMethodMap["plugin.getLogs"]["params"]) =>
      getMockPluginLogs(snapshot, params),
    [BRIDGE_METHODS.PLUGIN_ROLLBACK]: (params: BridgeMethodMap["plugin.rollback"]["params"]) =>
      rollbackMockPlugin(snapshot, params, emit),
  };
}

/** 构建 Mock Bridge 支持的强类型 RPC 完整处理函数表。 */
export function createMockHandlers(deps: MockHandlerDeps): MockMethodHandlerMap {
  return {
    ...createCanvasMockHandlers(deps),
    ...createWidgetMockHandlers(deps.snapshot, deps.emit),
    ...createAssistantAndPluginMockHandlers(deps.snapshot, deps.emit),
  };
}

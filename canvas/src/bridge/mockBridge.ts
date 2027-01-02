// 提供浏览器独立开发与测试使用的确定性 Mock Bridge 调试桩实现。
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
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
  BridgeClient,
  BridgeEventMap,
  BridgeEventTopic,
  BridgeMethodMap,
  BridgeMethodName,
  CanvasCommandName,
  CanvasUpdateHitRegionsParams,
  MockBridgeControls,
  MockExecutedAction,
  SignalTopic,
  StateSnapshot,
  ThemeState,
  TimestampMs,
  WindowMode,
} from "./types";
import { isSafeAction, isStateSnapshot } from "./validators";

declare global {
  interface Window {
    [BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY]?: MockBridgeControls;
  }
}

/** 事件监听器集合存储类型。 */
type MockListenersMap = {
  [K in BridgeEventTopic]: Set<(payload: BridgeEventMap[K], ts: TimestampMs) => void>;
};

/** 强类型 Mock RPC 方法分发表类型。 */
type MockMethodHandlerMap = {
  [K in BridgeMethodName]: (params: BridgeMethodMap[K]["params"]) => BridgeMethodMap[K]["result"];
};

/** 事件派发函数签名类型。 */
type MockEventEmitter = <T extends BridgeEventTopic>(topic: T, payload: BridgeEventMap[T]) => void;

/** Mock 处理器所需的回调依赖集合。 */
interface MockHandlerDeps {
  snapshot: StateSnapshot;
  emit: MockEventEmitter;
  onUpdateHitRegions: (params: CanvasUpdateHitRegionsParams) => void;
  onRecordAction: (entry: MockExecutedAction) => void;
}

/** 克隆并通过边界校验加载跨端共享的初始桌面状态夹具。 */
function loadValidatedFixture(initial?: StateSnapshot): StateSnapshot {
  if (initial !== undefined) {
    return structuredClone(initial);
  }
  const cloned: unknown = structuredClone(desktopSnapshotFixture);
  if (!isStateSnapshot(cloned)) {
    throw new BridgeRpcError("INTERNAL_ERROR", BRIDGE_ERROR_MESSAGES.INVALID_FIXTURE);
  }
  return cloned;
}

/** 创建各事件主题对应的空监听器集合映射表。 */
function createMockListenersMap(): MockListenersMap {
  return {
    "state.snapshot": new Set(),
    "signal.updated": new Set(),
    "planner.status": new Set(),
    "window.modeChanged": new Set(),
    "theme.updated": new Set(),
    "assistant.progress": new Set(),
    "canvas.command": new Set(),
    "plugin.signalUpdated": new Set(),
    "plugin.stateChanged": new Set(),
  };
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

/** 构建 Mock Bridge 支持的强类型 RPC 处理函数表。 */
function createMockHandlers(deps: MockHandlerDeps): MockMethodHandlerMap {
  const { snapshot, emit, onUpdateHitRegions, onRecordAction } = deps;
  const assistantController = createMockAssistantController(snapshot, emit);
  const appearanceController = createMockAppearanceController(snapshot, (next) =>
    emit(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, next),
  );
  let promptSequence = 0;
  return {
    [BRIDGE_METHODS.CANVAS_READY]: () => structuredClone(snapshot),
    [BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS]: (params) => {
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
    [BRIDGE_METHODS.CANVAS_REPORT_LOG]: () => ({ recorded: true }),
    [BRIDGE_METHODS.WIDGET_SET_LOCKED]: (params) =>
      mutateMockWidget(snapshot, params.widgetId, params.locked),
    [BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]: (params) =>
      updateMockWidgetPlacement(snapshot, params.widgetId, params.grid, params.locked, (next) =>
        emit(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, next),
      ),
    [BRIDGE_METHODS.WIDGET_UPDATE_STATE]: (params) =>
      updateMockWidgetState(snapshot, params.widgetId, params.state),
    [BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE]: (params) =>
      appearanceController.updateAppearance(params),
    [BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET]: (params) =>
      appearanceController.pickBackdropAsset(params),
    [BRIDGE_METHODS.WIDGET_ARCHIVE]: (params) => archiveMockWidget(snapshot, params.widgetId),
    [BRIDGE_METHODS.SIGNAL_REFRESH]: (params) => {
      const targetTopics: SignalTopic[] =
        params.topics !== undefined && params.topics.length > 0
          ? [...params.topics]
          : [...SIGNAL_TOPICS];
      const now = Date.now();
      for (const topic of targetTopics) {
        refreshAndEmitSignal(snapshot, emit, topic, now);
      }
      return { refreshedTopics: targetTopics };
    },
    [BRIDGE_METHODS.ACTION_INVOKE]: (params) =>
      handleMockActionInvoke(snapshot, params, onRecordAction),
    [BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT]: (params) => {
      promptSequence += 1;
      return submitMockPrompt(snapshot, params, emit, promptSequence);
    },
    [BRIDGE_METHODS.WIDGET_RESTORE]: (params) =>
      restoreMockWidget(snapshot, params.widgetId, params.locked),
    [BRIDGE_METHODS.WIDGET_DELETE]: (params) => deleteMockWidget(snapshot, params.widgetId),
    [BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE]: (params) => assistantController.sendMessage(params),
    [BRIDGE_METHODS.ASSISTANT_UNDO_TURN]: (params) => assistantController.undoTurn(params),
    [BRIDGE_METHODS.ASSISTANT_RESET_SESSION]: (params) => assistantController.resetSession(params),
    [BRIDGE_METHODS.PLUGIN_LIST]: () => listMockPlugins(snapshot),
    [BRIDGE_METHODS.PLUGIN_APPROVE]: (params) => approveMockPlugin(snapshot, params.pluginId, emit),
    [BRIDGE_METHODS.PLUGIN_SET_ENABLED]: (params) =>
      setMockPluginEnabled(snapshot, params.pluginId, params.enabled, emit),
    [BRIDGE_METHODS.PLUGIN_REMOVE]: (params) => removeMockPlugin(snapshot, params.pluginId, emit),
    [BRIDGE_METHODS.PLUGIN_SCAN_LOCAL]: () => scanLocalMockPlugins(snapshot, emit),
    [BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND]: (params) =>
      invokeMockPluginCommand(snapshot, params, emit),
    [BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG]: (params) =>
      updateMockPluginConfig(snapshot, params, emit),
    [BRIDGE_METHODS.PLUGIN_GET_LOGS]: (params) => getMockPluginLogs(snapshot, params),
    [BRIDGE_METHODS.PLUGIN_ROLLBACK]: (params) => rollbackMockPlugin(snapshot, params, emit),
    [BRIDGE_METHODS.PRESET_EXPORT_WIDGETS]: (params) => exportMockWidgetsPreset(snapshot, params),
  };
}

/** 构建浏览器预览与集成测试专用的 Mock 状态切换与动作检查控制对象。 */
function createMockControls(
  snapshot: StateSnapshot,
  emit: MockEventEmitter,
  readHitRegions: () => CanvasUpdateHitRegionsParams,
  readActions: () => readonly MockExecutedAction[],
): MockBridgeControls {
  return {
    setTheme: (patch: Partial<ThemeState>): ThemeState => {
      snapshot.theme = { ...snapshot.theme, ...patch };
      emit(BRIDGE_EVENT_TOPICS.THEME_UPDATED, snapshot.theme);
      return structuredClone(snapshot.theme);
    },
    setWindowMode: (mode: WindowMode): WindowMode => {
      snapshot.windowMode = mode;
      emit(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, { mode });
      return mode;
    },
    emitCanvasCommand: (command: CanvasCommandName): void => {
      emit(BRIDGE_EVENT_TOPICS.CANVAS_COMMAND, { command });
    },
    getLastHitRegions: (): CanvasUpdateHitRegionsParams => structuredClone(readHitRegions()),
    getLastAction: (): MockExecutedAction | null => {
      const actions = readActions();
      const latest = actions[actions.length - 1];
      return latest === undefined ? null : structuredClone(latest);
    },
    getExecutedActions: (): readonly MockExecutedAction[] => structuredClone([...readActions()]),
    pushEvent: (topic, payload) => {
      emit(topic, payload);
    },
  };
}

/** 创建基于共享夹具且支持完整往返交互的确定性 Mock Bridge 客户端。 */
export function createMockBridge(initialSnapshot?: StateSnapshot): BridgeClient {
  const snapshot = loadValidatedFixture(initialSnapshot);
  const listeners = createMockListenersMap();
  let lastHitRegions: CanvasUpdateHitRegionsParams = { regions: [], isDragging: false };
  const executedActions: MockExecutedAction[] = [];

  const emit: MockEventEmitter = (topic, payload) => {
    const ts = Date.now();
    const clonedPayload = structuredClone(payload);
    for (const listener of listeners[topic]) {
      listener(clonedPayload, ts);
    }
  };

  const handlers = createMockHandlers({
    snapshot,
    emit,
    onUpdateHitRegions: (next) => {
      lastHitRegions = next;
    },
    onRecordAction: (entry) => {
      executedActions.push(entry);
      if (executedActions.length > BRIDGE_CONSTANTS.MAX_MOCK_ACTION_HISTORY) {
        executedActions.shift();
      }
    },
  });

  const request: BridgeClient["request"] = (method, params) => {
    try {
      const result = handlers[method](params);
      canvasLogger.debug(BRIDGE_CONSTANTS.LOGGER_SCOPE_MOCK, method);
      return Promise.resolve(result);
    } catch (error) {
      if (error instanceof BridgeRpcError) {
        return Promise.reject(error);
      }
      return Promise.reject(
        new BridgeRpcError("INTERNAL_ERROR", BRIDGE_ERROR_MESSAGES.INVALID_RESPONSE),
      );
    }
  };

  const subscribe: BridgeClient["subscribe"] = (topic, listener) => {
    listeners[topic].add(listener);
    return () => {
      listeners[topic].delete(listener);
    };
  };

  const mockControls = createMockControls(
    snapshot,
    emit,
    () => lastHitRegions,
    () => executedActions,
  );
  if (typeof window !== "undefined") {
    window[BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY] = mockControls;
  }

  const dispose = (): void => {
    for (const set of Object.values(listeners)) {
      set.clear();
    }
    if (
      typeof window !== "undefined" &&
      window[BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY] === mockControls
    ) {
      delete window[BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY];
    }
  };

  return {
    mode: "mock",
    mockControls,
    request,
    subscribe,
    reportLog: (params) => request(BRIDGE_METHODS.CANVAS_REPORT_LOG, params),
    enterHUD: () => request(BRIDGE_METHODS.CANVAS_ENTER_HUD, {}),
    clearPlannerStatus: () => request(BRIDGE_METHODS.CANVAS_CLEAR_PLANNER_STATUS, {}),
    listPlugins: () => request(BRIDGE_METHODS.PLUGIN_LIST, {}),
    approvePlugin: (pluginId) => request(BRIDGE_METHODS.PLUGIN_APPROVE, { pluginId }),
    setPluginEnabled: (pluginId, enabled) =>
      request(BRIDGE_METHODS.PLUGIN_SET_ENABLED, { pluginId, enabled }),
    removePlugin: (pluginId) => request(BRIDGE_METHODS.PLUGIN_REMOVE, { pluginId }),
    scanLocalPlugins: () => request(BRIDGE_METHODS.PLUGIN_SCAN_LOCAL, {}),
    invokePluginCommand: (params) => request(BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND, params),
    updatePluginConfig: (params) => request(BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG, params),
    getPluginLogs: (params) => request(BRIDGE_METHODS.PLUGIN_GET_LOGS, params),
    rollbackPlugin: (params) => request(BRIDGE_METHODS.PLUGIN_ROLLBACK, params),
    updateWidgetAppearance: (params) => request(BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE, params),
    pickBackdropAsset: (params) => request(BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET, params),
    exportWidgetsPreset: (params = {}) => request(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, params),
    dispose,
  };
}

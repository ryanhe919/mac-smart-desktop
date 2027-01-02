// 提供浏览器独立开发与测试使用的确定性 Mock Bridge 调试桩实现。
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
} from "./constants";
import { canvasLogger } from "./logger";
import {
  type MockEventEmitter,
  type MockMethodHandlerMap,
  createMockHandlers,
} from "./mockBridgeHandlers";
import { BridgeRpcError } from "./nativeBridge";
import type {
  BridgeClient,
  BridgeEventMap,
  BridgeEventTopic,
  BridgeMethodMap,
  CanvasCommandName,
  CanvasUpdateHitRegionsParams,
  MockBridgeControls,
  MockExecutedAction,
  StateSnapshot,
  ThemeState,
  TimestampMs,
  WindowMode,
} from "./types";
import { isStateSnapshot } from "./validators";

declare global {
  interface Window {
    [BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY]?: MockBridgeControls;
  }
}

/** 事件监听器集合存储类型。 */
type MockListenersMap = {
  [K in BridgeEventTopic]: Set<(payload: BridgeEventMap[K], ts: TimestampMs) => void>;
};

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

/** 基于统一 request 分发器构造 Mock Bridge 客户端全部语义便捷调用方法。 */
function buildMockClientMethods(request: BridgeClient["request"]) {
  return {
    reportLog: (params: BridgeMethodMap["canvas.reportLog"]["params"]) =>
      request(BRIDGE_METHODS.CANVAS_REPORT_LOG, params),
    enterHUD: () => request(BRIDGE_METHODS.CANVAS_ENTER_HUD, {}),
    clearPlannerStatus: () => request(BRIDGE_METHODS.CANVAS_CLEAR_PLANNER_STATUS, {}),
    listPlugins: () => request(BRIDGE_METHODS.PLUGIN_LIST, {}),
    approvePlugin: (pluginId: string) => request(BRIDGE_METHODS.PLUGIN_APPROVE, { pluginId }),
    setPluginEnabled: (pluginId: string, enabled: boolean) =>
      request(BRIDGE_METHODS.PLUGIN_SET_ENABLED, { pluginId, enabled }),
    removePlugin: (pluginId: string) => request(BRIDGE_METHODS.PLUGIN_REMOVE, { pluginId }),
    scanLocalPlugins: () => request(BRIDGE_METHODS.PLUGIN_SCAN_LOCAL, {}),
    invokePluginCommand: (params: BridgeMethodMap["plugin.invokeCommand"]["params"]) =>
      request(BRIDGE_METHODS.PLUGIN_INVOKE_COMMAND, params),
    updatePluginConfig: (params: BridgeMethodMap["plugin.updateConfig"]["params"]) =>
      request(BRIDGE_METHODS.PLUGIN_UPDATE_CONFIG, params),
    getPluginLogs: (params: BridgeMethodMap["plugin.getLogs"]["params"]) =>
      request(BRIDGE_METHODS.PLUGIN_GET_LOGS, params),
    rollbackPlugin: (params: BridgeMethodMap["plugin.rollback"]["params"]) =>
      request(BRIDGE_METHODS.PLUGIN_ROLLBACK, params),
    updateWidgetAppearance: (params: BridgeMethodMap["widget.updateAppearance"]["params"]) =>
      request(BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE, params),
    pickBackdropAsset: (params: BridgeMethodMap["widget.pickBackdropAsset"]["params"]) =>
      request(BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET, params),
    exportWidgetsPreset: (params: BridgeMethodMap["preset.exportWidgets"]["params"] = {}) =>
      request(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, params),
  };
}

/** 构造在单次 Mock RPC 调用中执行处理器并统一包装异常的请求分发函数。 */
function createMockRequestDispatcher(handlers: MockMethodHandlerMap): BridgeClient["request"] {
  return (method, params) => {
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
}

/** 构造清理全部主题监听并注销全局 Mock 调试句柄的释放函数。 */
function createMockDisposer(
  listeners: MockListenersMap,
  mockControls: MockBridgeControls,
): () => void {
  return () => {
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
}

/** 构造向全部已注册主题监听器深拷贝广播事件的派发函数。 */
function createMockEventEmitter(listeners: MockListenersMap): MockEventEmitter {
  return (topic, payload) => {
    const ts = Date.now();
    const clonedPayload = structuredClone(payload);
    for (const listener of listeners[topic]) {
      listener(clonedPayload, ts);
    }
  };
}

/** 创建基于共享夹具且支持完整往返交互的确定性 Mock Bridge 客户端。 */
export function createMockBridge(initialSnapshot?: StateSnapshot): BridgeClient {
  const snapshot = loadValidatedFixture(initialSnapshot);
  const listeners = createMockListenersMap();
  const emit = createMockEventEmitter(listeners);
  let lastHitRegions: CanvasUpdateHitRegionsParams = { regions: [], isDragging: false };
  const executedActions: MockExecutedAction[] = [];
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
  const request = createMockRequestDispatcher(handlers);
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
  return {
    mode: "mock",
    mockControls,
    request,
    subscribe,
    ...buildMockClientMethods(request),
    dispose: createMockDisposer(listeners, mockControls),
  };
}

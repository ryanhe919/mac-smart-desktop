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
import { BridgeRpcError } from "./nativeBridge";
import type {
  BridgeClient,
  BridgeEventMap,
  BridgeEventTopic,
  BridgeMethodMap,
  BridgeMethodName,
  CanvasUpdateHitRegionsParams,
  MockBridgeControls,
  SignalTopic,
  StateSnapshot,
  ThemeState,
  TimestampMs,
  WidgetInstance,
  WindowMode,
} from "./types";
import { isStateSnapshot } from "./validators";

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
  };
}

/** 在当前快照活跃组件列表中定位目标组件并在缺失时抛出领域错误。 */
function requireActiveWidget(snapshot: StateSnapshot, widgetId: string): WidgetInstance {
  const found = snapshot.widgets.find((item) => item.id === widgetId);
  if (found === undefined) {
    throw new BridgeRpcError("WIDGET_NOT_FOUND", BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND);
  }
  return found;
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

/** 抛出尚未在 M0 Mock 桩实现的标准错误。 */
function throwUnimplementedMethod(): never {
  throw new BridgeRpcError("UNKNOWN_METHOD", BRIDGE_ERROR_MESSAGES.METHOD_NOT_IMPLEMENTED);
}

/** 更新 Mock 快照内目标组件的锁定或坐标属性并返回深拷贝副本。 */
function mutateMockWidget(
  snapshot: StateSnapshot,
  widgetId: string,
  locked: boolean,
  grid?: WidgetInstance["grid"],
): { widget: WidgetInstance } {
  const widget = requireActiveWidget(snapshot, widgetId);
  const now = Date.now();
  widget.locked = locked;
  if (grid !== undefined) {
    widget.grid = structuredClone(grid);
  }
  widget.updatedAt = now;
  widget.lastInteractedAt = now;
  snapshot.generatedAt = now;
  return { widget: structuredClone(widget) };
}

/** 构建 Mock Bridge 支持的强类型 RPC 处理函数表。 */
function createMockHandlers(
  snapshot: StateSnapshot,
  emit: MockEventEmitter,
  onUpdateHitRegions: (params: CanvasUpdateHitRegionsParams) => void,
): MockMethodHandlerMap {
  return {
    [BRIDGE_METHODS.CANVAS_READY]: () => structuredClone(snapshot),
    [BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS]: (params) => {
      onUpdateHitRegions(structuredClone(params));
      return {};
    },
    [BRIDGE_METHODS.CANVAS_DISMISS_HUD]: () => {
      if (snapshot.windowMode === "hud") {
        snapshot.windowMode = "desktop";
        emit(BRIDGE_EVENT_TOPICS.WINDOW_MODE_CHANGED, { mode: "desktop" });
      }
      return {};
    },
    [BRIDGE_METHODS.WIDGET_SET_LOCKED]: (params) =>
      mutateMockWidget(snapshot, params.widgetId, params.locked),
    [BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]: (params) =>
      mutateMockWidget(snapshot, params.widgetId, params.locked, params.grid),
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
    [BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT]: throwUnimplementedMethod,
    [BRIDGE_METHODS.WIDGET_UPDATE_STATE]: throwUnimplementedMethod,
    [BRIDGE_METHODS.WIDGET_ARCHIVE]: throwUnimplementedMethod,
    [BRIDGE_METHODS.WIDGET_RESTORE]: throwUnimplementedMethod,
    [BRIDGE_METHODS.WIDGET_DELETE]: throwUnimplementedMethod,
    [BRIDGE_METHODS.ACTION_INVOKE]: throwUnimplementedMethod,
  };
}

/** 构建浏览器预览与集成测试专用的 Mock 状态切换控制对象。 */
function createMockControls(
  snapshot: StateSnapshot,
  emit: MockEventEmitter,
  readHitRegions: () => CanvasUpdateHitRegionsParams,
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
    getLastHitRegions: (): CanvasUpdateHitRegionsParams => structuredClone(readHitRegions()),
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

  const emit: MockEventEmitter = (topic, payload) => {
    const ts = Date.now();
    const clonedPayload = structuredClone(payload);
    for (const listener of listeners[topic]) {
      listener(clonedPayload, ts);
    }
  };

  const handlers = createMockHandlers(snapshot, emit, (next) => {
    lastHitRegions = next;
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

  const dispose = (): void => {
    for (const set of Object.values(listeners)) {
      set.clear();
    }
  };

  const mockControls = createMockControls(snapshot, emit, () => lastHitRegions);
  return { mode: "mock", mockControls, request, subscribe, dispose };
}

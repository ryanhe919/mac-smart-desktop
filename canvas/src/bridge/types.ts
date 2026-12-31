// 定义与 shared/protocol 契约对齐的 Bridge 封包、RPC 方法映射、事件与客户端接口。
import type { CANVAS_COMMAND_NAMES } from "./constants";
import type {
  BridgeErrorCode,
  ChromeRecentData,
  ContextBriefData,
  GridRect,
  InboxRecentData,
  PlannerStatusPayload,
  PluginApproveParams,
  PluginApproveResult,
  PluginListResult,
  PluginRemoveParams,
  PluginRemoveResult,
  PluginScanLocalResult,
  PluginSetEnabledParams,
  PluginSetEnabledResult,
  PluginSignalData,
  PluginStateChangedPayload,
  PortsListeningData,
  ProjectsRecentData,
  SafeAction,
  SignalTopic,
  StateSnapshot,
  SystemTimeData,
  ThemeState,
  TimestampMs,
  WidgetInstance,
  WindowMode,
} from "./widgetTypes";

export type * from "./widgetTypes";

/** Bridge 通道运行模式标识。 */
export type BridgeMode = "native" | "mock";

/** Bridge 结构化错误载荷。 */
export interface BridgeError {
  code: BridgeErrorCode;
  message: string;
}

/** Web 向 Native 发送的 RPC 请求封包。 */
export interface BridgeRequest<M extends string = string, P = Record<string, unknown>> {
  kind: "request";
  id: string;
  method: M;
  params?: P;
}

/** Native 返回的成功 RPC 响应封包。 */
export interface BridgeSuccessResponse<R = Record<string, unknown>> {
  kind: "response";
  id: string;
  ok: true;
  result: R;
}

/** Native 返回的失败 RPC 响应封包。 */
export interface BridgeErrorResponse {
  kind: "response";
  id: string;
  ok: false;
  error: BridgeError;
}

/** Native 返回的 RPC 响应封包联合类型。 */
export type BridgeResponse<R = Record<string, unknown>> =
  | BridgeSuccessResponse<R>
  | BridgeErrorResponse;

/** Native 主动推送的通用事件封包。 */
export interface BridgeEvent<T extends string = string, P = unknown> {
  kind: "event";
  topic: T;
  payload: P;
  ts: TimestampMs;
}

/** 原生玻璃背板渲染样式联合类型。 */
export type HitRegionGlassStyle = "clear" | "regular" | "none";

/** 上报给原生点击穿透层与玻璃背板池的视口交互矩形区域。 */
export interface HitRegion {
  x: number;
  y: number;
  width: number;
  height: number;
  id?: string;
  cornerRadius?: number;
  glassStyle?: HitRegionGlassStyle;
  tintColor?: string;
  isHovered?: boolean;
}

/** Mock Bridge 记录的单次安全动作执行快照。 */
export interface MockExecutedAction {
  widgetId: string;
  action: SafeAction;
  ts: TimestampMs;
}

/** 单个数据源增量推送的事件载荷联合类型。 */
export type SignalUpdatedPayload =
  | { signal: "projects.recent"; data: ProjectsRecentData }
  | { signal: "ports.listening"; data: PortsListeningData }
  | { signal: "context.brief"; data: ContextBriefData }
  | { signal: "inbox.recent"; data: InboxRecentData }
  | { signal: "chrome.recent"; data: ChromeRecentData }
  | { signal: "system.time"; data: SystemTimeData };

/** 窗口双态切换事件载荷。 */
export interface WindowModeChangedPayload {
  mode: WindowMode;
}

/** 原生菜单栏向画布下发的受控界面命令名称联合类型。 */
export type CanvasCommandName = (typeof CANVAS_COMMAND_NAMES)[number];

/** 原生向画布推送打开抽屉或进入编辑态命令的事件载荷。 */
export interface CanvasCommandPayload {
  command: CanvasCommandName;
}

/** 原生向画布推送 canvas.command 界面命令的强类型事件封包。 */
export type CanvasCommandEvent = BridgeEvent<"canvas.command", CanvasCommandPayload>;

/** 空参数或空结果占位对象类型。 */
export type EmptyObject = Record<string, never>;

/** 同步点击穿透热区的 RPC 请求参数。 */
export interface CanvasUpdateHitRegionsParams {
  regions: HitRegion[];
  isDragging: boolean;
}

/** 提交用户自然语言需求的 RPC 请求参数。 */
export interface WidgetSubmitPromptParams {
  prompt: string;
  targetWidgetId?: string;
}

/** 调整组件网格坐标与锁定状态的 RPC 请求参数。 */
export interface WidgetUpdatePlacementParams {
  widgetId: string;
  grid: GridRect;
  locked: boolean;
}

/** 切换组件锁定状态的 RPC 请求参数。 */
export interface WidgetSetLockedParams {
  widgetId: string;
  locked: boolean;
}

/** 持久化组件私有 JSON 状态的 RPC 请求参数。 */
export interface WidgetUpdateStateParams {
  widgetId: string;
  state: Record<string, unknown>;
}

/** 手动触发本地信号刷新的 RPC 请求参数。 */
export interface SignalRefreshParams {
  topics?: SignalTopic[];
}

/** 触发安全动作执行的 RPC 请求参数。 */
export interface ActionInvokeParams {
  widgetId: string;
  action: SafeAction;
}

/** 对话式桌面助手可调用的 15 个正交原子工具名称联合类型。 */
export type AssistantToolName =
  | "list_widgets"
  | "get_widget_detail"
  | "capture_widget_snapshot"
  | "capture_desktop_snapshot"
  | "archive_widgets"
  | "restore_widgets"
  | "delete_widgets"
  | "set_widget_lock"
  | "move_resize_widgets"
  | "arrange_desktop_layout"
  | "design_widget"
  | "beautify_or_edit_widget"
  | "generate_and_apply_wallpaper"
  | "design_rust_plugin_widget"
  | "save_user_preference";

/** 对话式桌面助手实时进度事件执行阶段 7 态联合类型。 */
export type AssistantProgressPhase =
  | "thinking"
  | "tool_running"
  | "tool_done"
  | "tool_skipped"
  | "tool_error"
  | "ready"
  | "error";

/** 原生向画布实时推送的对话助手执行进度事件载荷。 */
export interface AssistantProgressPayload {
  sessionId: string;
  turnId: string;
  phase: AssistantProgressPhase;
  stepIndex: number;
  tool: AssistantToolName | null;
  callId: string | null;
  message: string;
  errorCode: BridgeErrorCode | null;
}

/** 单次桌面助手工具调用的终态枚举类型。 */
export type AssistantToolCallStatus = "completed" | "skipped_locked" | "failed";

/** 单次桌面助手工具调用的结构化摘要。 */
export interface AssistantToolCallSummary {
  callId: string;
  tool: AssistantToolName;
  status: AssistantToolCallStatus;
  summary: string;
  affectedWidgetIds: string[];
}

/** 涉锁组件二次确认允许的操作类别联合类型。 */
export type AssistantLockedOperation = "archive" | "delete" | "move_resize" | "arrange_layout";

/** 涉及已锁定组件时由服务端返回的二次确认请求对象。 */
export interface AssistantLockedConfirmation {
  operation: AssistantLockedOperation;
  widgetIds: string[];
  widgetTitles: string[];
  promptText: string;
}

/** 助手回复气泡内渲染的可一键点击发起下一轮创造或排布的创意提案条目。 */
export interface AssistantSuggestedAction {
  readonly label: string;
  readonly prompt: string;
}

/** 发送一轮桌面对话助手消息的 RPC 请求参数。 */
export interface AssistantSendMessageParams {
  sessionId: string;
  message: string;
  focusedWidgetId?: string;
  confirmLockedIds?: string[];
}

/** 桌面对话助手完成一轮回复后返回的权威结果载荷。 */
export interface AssistantSendMessageResult {
  sessionId: string;
  turnId: string;
  reply: string;
  toolCalls: AssistantToolCallSummary[];
  canUndo: boolean;
  visualScore: number | null;
  pendingConfirmation: AssistantLockedConfirmation | null;
  suggestions?: readonly AssistantSuggestedAction[];
  snapshot: StateSnapshot;
}

/** 撤销指定或最近一轮桌面调整的 RPC 请求参数。 */
export interface AssistantUndoTurnParams {
  sessionId: string;
  turnId?: string;
}

/** 撤销桌面调整后返回的回滚快照与状态结果载荷。 */
export interface AssistantUndoTurnResult {
  sessionId: string;
  undoneTurnId: string;
  reply: string;
  canUndo: boolean;
  snapshot: StateSnapshot;
}

/** 清空桌面对话助手会话上下文与撤销栈的 RPC 请求参数。 */
export interface AssistantResetSessionParams {
  sessionId: string;
}

/** 重置桌面对话助手会话后返回的确认结果载荷。 */
export interface AssistantResetSessionResult {
  sessionId: string;
  cleared: true;
}

/** 全部 Web -> Native RPC 方法参数与返回值的强类型映射表。 */
export interface BridgeMethodMap {
  "canvas.ready": { params: EmptyObject; result: StateSnapshot };
  "canvas.updateHitRegions": {
    params: CanvasUpdateHitRegionsParams;
    result: EmptyObject;
  };
  "canvas.dismissHUD": { params: EmptyObject; result: EmptyObject };
  "widget.submitPrompt": {
    params: WidgetSubmitPromptParams;
    result: { widgetId: string; snapshot: StateSnapshot };
  };
  "widget.updatePlacement": {
    params: WidgetUpdatePlacementParams;
    result: { widget: WidgetInstance };
  };
  "widget.setLocked": {
    params: WidgetSetLockedParams;
    result: { widget: WidgetInstance };
  };
  "widget.updateState": {
    params: WidgetUpdateStateParams;
    result: { widgetId: string; updatedAt: TimestampMs };
  };
  "widget.archive": {
    params: { widgetId: string };
    result: { snapshot: StateSnapshot };
  };
  "widget.restore": {
    params: { widgetId: string; locked: boolean };
    result: { widgetId: string; snapshot: StateSnapshot };
  };
  "widget.delete": {
    params: { widgetId: string };
    result: { snapshot: StateSnapshot };
  };
  "signal.refresh": {
    params: SignalRefreshParams;
    result: { refreshedTopics: SignalTopic[] };
  };
  "action.invoke": {
    params: ActionInvokeParams;
    result: { executed: true };
  };
  "assistant.sendMessage": {
    params: AssistantSendMessageParams;
    result: AssistantSendMessageResult;
  };
  "assistant.undoTurn": {
    params: AssistantUndoTurnParams;
    result: AssistantUndoTurnResult;
  };
  "assistant.resetSession": {
    params: AssistantResetSessionParams;
    result: AssistantResetSessionResult;
  };
  "plugin.list": {
    params: EmptyObject;
    result: PluginListResult;
  };
  "plugin.approve": {
    params: PluginApproveParams;
    result: PluginApproveResult;
  };
  "plugin.setEnabled": {
    params: PluginSetEnabledParams;
    result: PluginSetEnabledResult;
  };
  "plugin.remove": {
    params: PluginRemoveParams;
    result: PluginRemoveResult;
  };
  "plugin.scanLocal": {
    params: EmptyObject;
    result: PluginScanLocalResult;
  };
}

/** 全部标准 RPC 方法名称联合类型。 */
export type BridgeMethodName = keyof BridgeMethodMap;

/** 全部 Native -> Web 事件主题与载荷的强类型映射表。 */
export interface BridgeEventMap {
  "state.snapshot": StateSnapshot;
  "signal.updated": SignalUpdatedPayload;
  "planner.status": PlannerStatusPayload;
  "window.modeChanged": WindowModeChangedPayload;
  "theme.updated": ThemeState;
  "assistant.progress": AssistantProgressPayload;
  "canvas.command": CanvasCommandPayload;
  "plugin.signalUpdated": PluginSignalData;
  "plugin.stateChanged": PluginStateChangedPayload;
}

/** 全部标准事件主题名称联合类型。 */
export type BridgeEventTopic = keyof BridgeEventMap;

/** 经过边界校验的强类型事件封包联合体。 */
export type KnownBridgeEvent = {
  [K in BridgeEventTopic]: BridgeEvent<K, BridgeEventMap[K]>;
}[BridgeEventTopic];

/** 浏览器 Mock 模式下供预览与测试使用的辅助控制接口。 */
export interface MockBridgeControls {
  setTheme(patch: Partial<ThemeState>): ThemeState;
  setWindowMode(mode: WindowMode): WindowMode;
  emitCanvasCommand(command: CanvasCommandName): void;
  getLastHitRegions(): CanvasUpdateHitRegionsParams;
  getLastAction(): MockExecutedAction | null;
  getExecutedActions(): readonly MockExecutedAction[];
  pushEvent<T extends BridgeEventTopic>(topic: T, payload: BridgeEventMap[T]): void;
}

/** Web 画布消费的唯一 Bridge 客户端接口。 */
export interface BridgeClient {
  readonly mode: BridgeMode;
  readonly mockControls?: MockBridgeControls;
  request<M extends BridgeMethodName>(
    method: M,
    params: BridgeMethodMap[M]["params"],
  ): Promise<BridgeMethodMap[M]["result"]>;
  subscribe<T extends BridgeEventTopic>(
    topic: T,
    listener: (payload: BridgeEventMap[T], ts: TimestampMs) => void,
  ): () => void;
  listPlugins?(): Promise<PluginListResult>;
  approvePlugin?(pluginId: string): Promise<PluginApproveResult>;
  setPluginEnabled?(pluginId: string, enabled: boolean): Promise<PluginSetEnabledResult>;
  removePlugin?(pluginId: string): Promise<PluginRemoveResult>;
  scanLocalPlugins?(): Promise<PluginScanLocalResult>;
  dispose(): void;
}

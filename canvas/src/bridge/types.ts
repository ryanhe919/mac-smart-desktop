// 定义与 shared/protocol 契约对齐的 Bridge 封包、RPC 方法映射、事件与客户端接口。
import type {
  AssistantProgressPayload,
  AssistantResetSessionParams,
  AssistantResetSessionResult,
  AssistantSendMessageParams,
  AssistantSendMessageResult,
  AssistantUndoTurnParams,
  AssistantUndoTurnResult,
} from "./assistantTypes";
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
  PluginGetLogsParams,
  PluginGetLogsResult,
  PluginInvokeCommandParams,
  PluginInvokeCommandResult,
  PluginListResult,
  PluginRemoveParams,
  PluginRemoveResult,
  PluginRollbackParams,
  PluginRollbackResult,
  PluginScanLocalResult,
  PluginSetEnabledParams,
  PluginSetEnabledResult,
  PluginSignalData,
  PluginStateChangedPayload,
  PluginUpdateConfigParams,
  PluginUpdateConfigResult,
  PortsListeningData,
  ProjectsRecentData,
  SafeAction,
  SignalTopic,
  StateSnapshot,
  SystemTimeData,
  ThemeState,
  TimestampMs,
  WidgetInstance,
  WidgetPickBackdropAssetParams,
  WidgetPickBackdropAssetResult,
  WidgetUpdateAppearanceParams,
  WidgetUpdateAppearanceResult,
  WindowMode,
} from "./widgetTypes";

export type * from "./assistantTypes";
export type * from "./widgetTypes";

/** Bridge 通道运行模式标识。 */
export type BridgeMode = "native" | "mock";

/** 画布结构化日志级别联合类型。 */
export type CanvasLogLevel = "debug" | "info" | "warn" | "error";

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

/** 向原生日志文件上报画布警告与未捕获异常的 RPC 请求参数。 */
export interface CanvasReportLogParams {
  level: CanvasLogLevel;
  scope: string;
  message: string;
  detail?: string | null;
}

/** 原生日志文件记录画布诊断日志后的 RPC 返回结果。 */
export interface CanvasReportLogResult {
  recorded: boolean;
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

/** 唤起原生 .sdpreset 桌面或单卡方案导出弹窗的 RPC 请求参数。 */
export interface PresetExportWidgetsParams {
  readonly widgetIds?: readonly string[];
}

/** 唤起原生 .sdpreset 方案导出弹窗后的 RPC 返回结果。 */
export interface PresetExportWidgetsResult {
  readonly opened: true;
}

/** 全部 Web -> Native RPC 方法参数与返回值的强类型映射表。 */
export interface BridgeMethodMap {
  "canvas.ready": { params: EmptyObject; result: StateSnapshot };
  "canvas.updateHitRegions": {
    params: CanvasUpdateHitRegionsParams;
    result: EmptyObject;
  };
  "canvas.enterHUD": { params: EmptyObject; result: EmptyObject };
  "canvas.dismissHUD": { params: EmptyObject; result: EmptyObject };
  "canvas.clearPlannerStatus": { params: EmptyObject; result: EmptyObject };
  "canvas.reportLog": {
    params: CanvasReportLogParams;
    result: CanvasReportLogResult;
  };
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
  "widget.updateAppearance": {
    params: WidgetUpdateAppearanceParams;
    result: WidgetUpdateAppearanceResult;
  };
  "widget.pickBackdropAsset": {
    params: WidgetPickBackdropAssetParams;
    result: WidgetPickBackdropAssetResult;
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
  "plugin.invokeCommand": {
    params: PluginInvokeCommandParams;
    result: PluginInvokeCommandResult;
  };
  "plugin.updateConfig": {
    params: PluginUpdateConfigParams;
    result: PluginUpdateConfigResult;
  };
  "plugin.getLogs": {
    params: PluginGetLogsParams;
    result: PluginGetLogsResult;
  };
  "plugin.rollback": {
    params: PluginRollbackParams;
    result: PluginRollbackResult;
  };
  "preset.exportWidgets": {
    params: PresetExportWidgetsParams;
    result: PresetExportWidgetsResult;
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
  reportLog?(params: CanvasReportLogParams): Promise<CanvasReportLogResult>;
  enterHUD?(): Promise<EmptyObject>;
  clearPlannerStatus?(): Promise<EmptyObject>;
  listPlugins?(): Promise<PluginListResult>;
  approvePlugin?(pluginId: string): Promise<PluginApproveResult>;
  setPluginEnabled?(pluginId: string, enabled: boolean): Promise<PluginSetEnabledResult>;
  removePlugin?(pluginId: string): Promise<PluginRemoveResult>;
  scanLocalPlugins?(): Promise<PluginScanLocalResult>;
  invokePluginCommand?(params: PluginInvokeCommandParams): Promise<PluginInvokeCommandResult>;
  updatePluginConfig?(params: PluginUpdateConfigParams): Promise<PluginUpdateConfigResult>;
  getPluginLogs?(params: PluginGetLogsParams): Promise<PluginGetLogsResult>;
  rollbackPlugin?(params: PluginRollbackParams): Promise<PluginRollbackResult>;
  updateWidgetAppearance?(
    params: WidgetUpdateAppearanceParams,
  ): Promise<WidgetUpdateAppearanceResult>;
  pickBackdropAsset?(params: WidgetPickBackdropAssetParams): Promise<WidgetPickBackdropAssetResult>;
  exportWidgetsPreset?(params?: PresetExportWidgetsParams): Promise<PresetExportWidgetsResult>;
  dispose(): void;
}

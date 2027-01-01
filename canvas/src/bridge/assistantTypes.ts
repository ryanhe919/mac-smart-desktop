// 定义与 shared/protocol 对齐的对话式桌面助手工具名称、进度事件、确认卡与 RPC 契约类型。
import type { BridgeErrorCode, StateSnapshot } from "./widgetTypes";

/** 对话式桌面助手可调用的 17 个正交原子工具名称联合类型。 */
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
  | "edit_rust_plugin_widget"
  | "save_user_preference"
  | "style_widget";

/** 对话式桌面助手实时进度事件执行阶段 8 态联合类型。 */
export type AssistantProgressPhase =
  | "thinking"
  | "thinking_delta"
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
  thinking?: string;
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

/** 单轮对话中单步思考过程与工具执行轨迹的结构化记录。 */
export interface AssistantExecutionStep {
  stepIndex: number;
  title?: string;
  thinking?: string;
  status: AssistantToolCallStatus;
  durationMs?: number;
  toolCalls: AssistantToolCallSummary[];
  logs?: string[];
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
  steps?: AssistantExecutionStep[];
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

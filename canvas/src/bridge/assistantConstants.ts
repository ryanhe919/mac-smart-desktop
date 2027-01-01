// 定义与 shared/protocol 对齐的对话式桌面助手工具名称、阶段枚举与严格字段白名单常量。

/** 对话式桌面助手可调用的 17 个正交原子工具名称白名单列表。 */
export const ASSISTANT_TOOL_NAMES = [
  "list_widgets",
  "get_widget_detail",
  "capture_widget_snapshot",
  "capture_desktop_snapshot",
  "archive_widgets",
  "restore_widgets",
  "delete_widgets",
  "set_widget_lock",
  "move_resize_widgets",
  "arrange_desktop_layout",
  "design_widget",
  "beautify_or_edit_widget",
  "generate_and_apply_wallpaper",
  "design_rust_plugin_widget",
  "edit_rust_plugin_widget",
  "save_user_preference",
  "style_widget",
] as const; // 与 events.schema.json 对齐的 17 项桌面助手原子工具集合

/** 对话式桌面助手实时进度事件执行阶段白名单列表。 */
export const ASSISTANT_PROGRESS_PHASES = [
  "thinking",
  "thinking_delta",
  "tool_running",
  "tool_done",
  "tool_skipped",
  "tool_error",
  "ready",
  "error",
] as const; // 与 events.schema.json 对齐的 8 态进度阶段集合

/** 对话式桌面助手工具调用终态枚举值列表。 */
export const ASSISTANT_TOOL_CALL_STATUSES = ["completed", "skipped_locked", "failed"] as const; // 与 methods.schema.json 对齐的工具终态集合

/** 涉锁组件二次确认允许的操作类别枚举值列表。 */
export const ASSISTANT_LOCKED_OPERATIONS = [
  "archive",
  "delete",
  "move_resize",
  "arrange_layout",
] as const; // 与 methods.schema.json 对齐的涉锁确认操作集合

/** 一键创意提案条目允许的唯一属性键名白名单列表。 */
export const ASSISTANT_SUGGESTED_ACTION_KEYS = ["label", "prompt"] as const; // 与 methods.schema.json AssistantSuggestedAction additionalProperties: false 对齐的键列表

/** assistant.progress 实时事件载荷允许的属性键名白名单列表。 */
export const ASSISTANT_PROGRESS_PAYLOAD_KEYS = [
  "sessionId",
  "turnId",
  "phase",
  "stepIndex",
  "tool",
  "callId",
  "message",
  "thinking",
  "errorCode",
] as const; // 与 events.schema.json AssistantProgressPayload additionalProperties: false 对齐的键列表

/** 单步执行轨迹记录允许的属性键名白名单列表。 */
export const ASSISTANT_EXECUTION_STEP_KEYS = [
  "stepIndex",
  "title",
  "thinking",
  "status",
  "durationMs",
  "toolCalls",
  "logs",
] as const; // 与 methods.schema.json AssistantExecutionStep additionalProperties: false 对齐的键列表

/** 对话助手单轮响应载荷允许的属性键名白名单列表。 */
export const ASSISTANT_SEND_MESSAGE_RESULT_KEYS = [
  "sessionId",
  "turnId",
  "reply",
  "toolCalls",
  "canUndo",
  "visualScore",
  "pendingConfirmation",
  "suggestions",
  "steps",
  "snapshot",
] as const; // 与 methods.schema.json AssistantSendMessageResult additionalProperties: false 对齐的键列表

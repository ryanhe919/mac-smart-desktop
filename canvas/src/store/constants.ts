// 定义画布状态管理模块使用的日志作用域与兜底错误提示常量。

/** 画布状态同步与异常提示常量集合。 */
export const STORE_CONSTANTS = {
  LOG_SCOPE: "store.desktop", // 画布状态管理模块日志作用域标识
  ASSISTANT_LOG_SCOPE: "store.assistant", // 桌面对话助手状态管理模块日志作用域标识
  LAYOUT_PLAN_WIDGET_ID: "layout-plan", // 整桌 AI 布局美化结果使用的稳定哨兵组件标识
  SYNC_FAILED_MESSAGE: "同步桌面状态失败", // 初始化拉取快照失败时的兜底提示文案
  ACTION_FAILED_MESSAGE: "执行桌面操作失败", // 调用原生 RPC 动作失败时的兜底提示文案
  PROMPT_SUBMIT_FAILED_MESSAGE: "生成或微调小组件失败，请稍后重试", // 提交自然语言组件需求失败时的兜底提示文案
  ASSISTANT_SESSION_PREFIX: "sd-session-", // 桌面对话助手默认会话标识前缀
  ASSISTANT_MSG_ID_PREFIX: "msg-", // 桌面对话流气泡唯一编号递增前缀
  ASSISTANT_CONFIRM_MESSAGE: "确认一并处理上述已锁定组件", // 点击锁定确认卡主按钮时发往助手的标准确认文本
  ASSISTANT_SEND_FAILED_MESSAGE: "桌面助手未能完成处理，请稍后重试", // 对话助手发送消息失败时的兜底错误提示
  ASSISTANT_UNDO_FAILED_MESSAGE: "撤销桌面调整失败，请稍后重试", // 对话助手撤销轮次失败时的兜底错误提示
  ASSISTANT_RESET_FAILED_MESSAGE: "清空对话会话失败，请稍后重试", // 对话助手重置会话失败时的兜底错误提示
} as const;

// 定义画布状态管理模块使用的日志作用域与兜底错误提示常量。

/** 画布状态同步与异常提示常量集合。 */
export const STORE_CONSTANTS = {
  LOG_SCOPE: "store.desktop", // 画布状态管理模块日志作用域标识
  LAYOUT_PLAN_WIDGET_ID: "layout-plan", // 整桌 AI 布局美化结果使用的稳定哨兵组件标识
  SYNC_FAILED_MESSAGE: "同步桌面状态失败", // 初始化拉取快照失败时的兜底提示文案
  ACTION_FAILED_MESSAGE: "执行桌面操作失败", // 调用原生 RPC 动作失败时的兜底提示文案
  PROMPT_SUBMIT_FAILED_MESSAGE: "生成或微调小组件失败，请稍后重试", // 提交自然语言组件需求失败时的兜底提示文案
} as const;

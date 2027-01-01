// 定义画布状态管理模块使用的日志作用域、空值常量与兜底错误提示常量。
import type { PluginSignalsMap, RustPluginSummary } from "@bridge/types";

/** 画布状态同步与异常提示常量集合。 */
export const STORE_CONSTANTS = {
  LOG_SCOPE: "store.desktop", // 画布状态管理模块日志作用域标识
  ASSISTANT_LOG_SCOPE: "store.assistant", // 桌面对话助手状态管理模块日志作用域标识
  PLUGIN_LOG_SCOPE: "store.plugin", // Rust 插件状态管理模块日志作用域标识
  LAYOUT_PLAN_WIDGET_ID: "layout-plan", // 整桌 AI 布局美化结果使用的稳定哨兵组件标识
  SYNC_FAILED_MESSAGE: "同步桌面状态失败", // 初始化拉取快照失败时的兜底提示文案
  ACTION_FAILED_MESSAGE: "执行桌面操作失败", // 调用原生 RPC 动作失败时的兜底提示文案
  PLUGIN_ACTION_FAILED_MESSAGE: "执行 Rust 插件操作失败", // 调用插件生命周期 RPC 失败时的兜底提示文案
  PLUGIN_CONFIG_FAILED_MESSAGE: "热更新 Rust 插件参数失败", // 调用 plugin.updateConfig 失败时的兜底提示文案
  PLUGIN_ROLLBACK_FAILED_MESSAGE: "回滚 Rust 插件版本失败", // 调用 plugin.rollback 失败时的兜底提示文案
  PLUGIN_LOGS_FAILED_MESSAGE: "获取 Rust 插件运行日志失败", // 调用 plugin.getLogs 失败时的兜底提示文案
  PROMPT_SUBMIT_FAILED_MESSAGE: "生成或微调小组件失败，请稍后重试", // 提交自然语言组件需求失败时的兜底提示文案
  ASSISTANT_SESSION_PREFIX: "sd-session-", // 桌面对话助手默认会话标识前缀
  ASSISTANT_MSG_ID_PREFIX: "msg-", // 桌面对话流气泡唯一编号递增前缀
  ASSISTANT_CONFIRM_MESSAGE: "确认一并处理上述已锁定组件", // 点击锁定确认卡主按钮时发往助手的标准确认文本
  ASSISTANT_SEND_FAILED_MESSAGE: "桌面助手未能完成处理，请稍后重试", // 对话助手发送消息失败时的兜底错误提示
  ASSISTANT_UNDO_FAILED_MESSAGE: "撤销桌面调整失败，请稍后重试", // 对话助手撤销轮次失败时的兜底错误提示
  ASSISTANT_RESET_FAILED_MESSAGE: "清空对话会话失败，请稍后重试", // 对话助手重置会话失败时的兜底错误提示
  RUST_TOOLCHAIN_MISSING_CODE: "RUST_TOOLCHAIN_MISSING", // 缺失本机 Rust 编译工具链时的机器可读错误码
  RUSTUP_KEYWORD: "rustup", // 检测错误说明是否已携带 rustup 安装指引的关键词
  RUST_TOOLCHAIN_MISSING_GUIDE:
    "未检测到本机 Rust 工具链（rustc），请先在终端安装 rustup：curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh", // 缺失 Rust 工具链时的友好安装引导提示文案
  APPEARANCE_UPDATE_FAILED_MESSAGE: "更新小组件外观失败，请稍后重试", // 提交外观预设或光学参数失败时的兜底提示
  BACKDROP_PICK_FAILED_MESSAGE: "获取背景图片失败，请稍后重试", // 唤起本地选图或 AI 生成氛围图失败时的兜底提示
  PRESET_EXPORT_FAILED_MESSAGE: "打开小组件方案导出面板失败，请稍后重试", // 唤起原生 .sdpreset 导出面板失败时的兜底提示
} as const;

/** 快照未就绪时共享的空 Rust 插件只读数组引用。 */
export const EMPTY_PLUGINS: readonly RustPluginSummary[] = [] as const; // 避免未加载快照期间每次渲染创建新数组引用

/** 快照未就绪时共享的空 Rust 插件信号只读映射引用。 */
export const EMPTY_PLUGIN_SIGNALS: PluginSignalsMap = {} as const; // 避免未加载快照期间每次渲染创建新对象引用

// 定义 Smart Prompt Bar 智能需求输入条的长度上限、热区标识、提示文案与快捷建议常量。

/** 快捷示例建议芯片单条数据结构定义。 */
export interface PromptSuggestionItem {
  readonly id: string;
  readonly label: string;
  readonly prompt: string;
}

/** Smart Prompt Bar 输入限制、原生玻璃热区属性与状态文案常量集合。 */
export const PROMPT_BAR_CONSTANTS = {
  MAX_PROMPT_LENGTH: 1000, // 与 methods.schema.json 对齐的自然语言需求最大字符长度
  HIT_REGION_ID: "sd-prompt-bar", // 智能需求输入条同步原生玻璃背板池的稳定热区标识
  STATUS_HIT_REGION_ID: "sd-prompt-status", // 规划进度轻提示胶囊的稳定热区标识
  ERROR_HIT_REGION_ID: "sd-prompt-error", // 错误反馈与重试条的稳定热区标识
  CORNER_RADIUS_PX: 9999, // 全胶囊悬浮输入条同步给原生层的圆角像素值
  ERROR_CORNER_RADIUS_PX: 14, // 错误反馈条同步给原生层的同心圆角像素值
  GLASS_STYLE: "regular", // 悬浮输入条挂载的原生液态玻璃风格
  BAR_ARIA_LABEL: "Smart Prompt Bar 智能需求输入条", // 智能输入条整体容器的无障碍名称
  INPUT_ARIA_LABEL: "输入你想新建或微调的小组件需求", // 文本输入框的无障碍标签
  DEFAULT_PLACEHOLDER: "一句话造个小组件，例如：做一个发布倒计时或端口监控卡片…", // 新建模式下的输入框占位文案
  TWEAK_PLACEHOLDER_PREFIX: "微调需求（原需求：", // 微调模式回显原组件需求时的占位前缀
  TWEAK_PLACEHOLDER_SUFFIX: "）", // 微调模式回显原组件需求时的占位后缀
  TWEAK_FALLBACK_PLACEHOLDER: "描述你想如何调整当前小组件的样式、内容或交互…", // 目标组件无历史需求时的微调占位文案
  TWEAK_CHIP_PREFIX: "微调：", // 微调胶囊标签标题前缀文案
  TWEAK_CLEAR_ARIA_LABEL: "取消微调目标小组件", // 微调胶囊右侧关闭按钮无障碍标签
  SUBMIT_CREATE_LABEL: "生成", // 新建小组件模式下的发送按钮文案
  SUBMIT_TWEAK_LABEL: "应用", // 原位微调小组件模式下的发送按钮文案
  SUBMIT_BUSY_LABEL: "生成中", // 规划或生成进行中的按钮状态文案
  SUBMIT_ARIA_LABEL: "提交小组件需求", // 发送按钮无障碍标签
  CANCEL_LABEL: "取消", // 桌面态独立呼出微调条时的右侧取消按钮文案
  CANCEL_ARIA_LABEL: "取消微调并关闭输入条", // 桌面态取消微调按钮的无障碍标签
  RETRY_LABEL: "重试", // 规划出错后错误反馈条内的重试按钮文案
  RETRY_ARIA_LABEL: "重试提交上次小组件需求", // 错误反馈重试按钮无障碍标签
  STATUS_THINKING_FALLBACK: "正在理解需求并规划组件…", // planner.status 处于 thinking 时的兜底文案
  STATUS_GENERATING_FALLBACK: "正在生成 Apple Liquid Glass 小组件…", // planner.status 处于 generating 时的兜底文案
  STATUS_ERROR_FALLBACK: "未能完成组件生成，请调整描述后重试", // 规划器进入 error 态且无详细说明时的兜底文案
  SUGGESTION_ARIA_PREFIX: "填充示例需求：", // 快捷示例建议芯片按钮无障碍标签前缀
} as const;

/** HUD 新建模式下展示的快捷示例建议芯片列表。 */
export const PROMPT_SUGGESTIONS: readonly PromptSuggestionItem[] = [
  { id: "countdown", label: "发布倒计时", prompt: "做一个 V1.0 发布倒计时卡片" },
  { id: "note", label: "命令速记便签", prompt: "建一个速记便签记录常用调试命令" },
  { id: "monitor", label: "自定义监控卡片", prompt: "做一个本机工作流自定义监控卡片" },
] as const; // 覆盖沙箱倒计时、便签与自定义监控三类高频示例需求

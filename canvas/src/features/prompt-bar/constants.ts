// 定义 Smart Prompt Bar 长度上限、热区标识、四阶段审校进度阈值、提示文案与快捷建议常量。

/** 快捷示例建议芯片单条数据结构定义。 */
export interface PromptSuggestionItem {
  readonly id: string;
  readonly label: string;
  readonly prompt: string;
}

/** Smart Prompt Bar 输入限制、原生玻璃热区属性与四阶段审校状态常量集合。 */
export const PROMPT_BAR_CONSTANTS = {
  MAX_PROMPT_LENGTH: 1000, // 与 methods.schema.json 对齐的自然语言需求最大字符长度
  HIT_REGION_ID: "sd-prompt-bar", // 智能需求输入条同步原生玻璃背板池的稳定热区标识
  STATUS_HIT_REGION_ID: "sd-prompt-status", // 规划进度与可视化审校提示胶囊的稳定热区标识
  ERROR_HIT_REGION_ID: "sd-prompt-error", // 错误反馈与重试条的稳定热区标识
  CORNER_RADIUS_PX: 9999, // 全胶囊悬浮输入条同步给原生层的圆角像素值
  ERROR_CORNER_RADIUS_PX: 14, // 错误反馈条同步给原生层的同心圆角像素值
  GLASS_STYLE: "regular", // 悬浮输入条挂载的原生液态玻璃风格
  LAYOUT_PLAN_WIDGET_ID: "layout-plan", // 整桌 AI 布局设计结果使用的稳定哨兵组件标识
  BAR_ARIA_LABEL: "Smart Prompt Bar 智能需求输入条", // 智能输入条整体容器的无障碍名称
  INPUT_ARIA_LABEL: "输入你想新建或微调的小组件需求", // 文本输入框的无障碍标签
  DEFAULT_PLACEHOLDER: "一句话造个小组件，例如：做一个发布倒计时或端口监控卡片…", // 新建模式下的输入框占位文案
  TWEAK_PLACEHOLDER_PREFIX: "输入微调要求，回车应用（原：", // 微调模式回显原组件需求时的占位前缀
  TWEAK_PLACEHOLDER_SUFFIX: "）", // 微调模式回显原组件需求时的占位后缀
  TWEAK_FALLBACK_PLACEHOLDER: "输入微调要求，回车应用（如调整样式、内容或交互）…", // 目标组件无历史需求时的微调占位文案
  FORM_IGNORE_FOCUS_SELECTOR: "button, input", // 点击表单空白区自动聚焦输入框时需跳过的原生交互子元素选择器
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
  STATUS_THINKING_FALLBACK: "正在构思 4-4-4 Bento 版式…", // planner.status 处于 thinking 时的兜底文案
  STATUS_GENERATING_FALLBACK: "正在离屏渲染并执行可视化美学审校…", // planner.status 处于 generating 时的兜底文案
  STATUS_READY_FALLBACK: "美学验证通过", // 审校完成态缺少文案时的兜底展示文案
  STATUS_ERROR_FALLBACK: "未能完成组件生成，请调整描述后重试", // 规划器进入 error 态且无详细说明时的兜底文案
  SUGGESTION_ARIA_PREFIX: "填充示例需求：", // 快捷示例建议芯片按钮无障碍标签前缀
  REVIEW_PROGRESS_THINKING: 0.25, // Stage 1 构思版式阶段的进度条缩放比例
  REVIEW_PROGRESS_VERIFYING: 0.55, // Stage 2 离屏审校阶段的进度条缩放比例
  REVIEW_PROGRESS_REFINING: 0.82, // Stage 3 自动精修阶段的进度条缩放比例
  REVIEW_PROGRESS_READY: 1, // Stage 4 验证通过阶段的进度条缩放比例
  REVIEW_STAGE_THINKING: 1, // Stage 1 构思版式阶段序号
  REVIEW_STAGE_VERIFYING: 2, // Stage 2 离屏审校阶段序号
  REVIEW_STAGE_REFINING: 3, // Stage 3 自动精修阶段序号
  REVIEW_STAGE_READY: 4, // Stage 4 验证通过阶段序号
  REVIEW_PASS_SCORE_THRESHOLD: 82, // 美学评审直接准予呈现并亮翡翠评分胶囊的最低分阈值
  REVIEW_READY_DISPLAY_MS: 2400, // 审校完成评分胶囊停留展示后自动淡出的毫秒数
  REVIEW_SCORE_PATTERN: /(\d{1,3})\s*\/\s*100/, // 从规划器状态文案中提取百分制美学评分的正则
  REVIEW_SCORE_DENOMINATOR: "/100", // 美学评分微胶囊展示的满分后缀
} as const;

/** 四阶段可视化审校圆点序号固定列表。 */
export const REVIEW_STEP_INDICES: readonly number[] = [1, 2, 3, 4] as const; // 四阶段节点圆点顺序

/** 判定当前 generating 状态已进入第 3 阶段自动精修的中文关键词集合。 */
export const REVIEW_REFINE_KEYWORDS: readonly string[] = ["精修", "2/2", "偏低", "二次"] as const; // 命中任意关键词时进度条推进至 82% 精修阶段

/** HUD 新建模式下展示的快捷示例建议芯片列表。 */
export const PROMPT_SUGGESTIONS: readonly PromptSuggestionItem[] = [
  {
    id: "beautify",
    label: "美观整理布局",
    prompt: "帮我重新排布并美化整个桌面小组件布局",
  },
  {
    id: "countdown",
    label: "发布倒计时",
    prompt: "做一个 V1.0 发布倒计时卡片",
  },
  {
    id: "note",
    label: "命令速记便签",
    prompt: "建一个速记便签记录常用调试命令",
  },
  {
    id: "monitor",
    label: "自定义监控卡片",
    prompt: "做一个本机工作流自定义监控卡片",
  },
] as const; // 覆盖一键美化布局、沙箱倒计时、便签与自定义监控四类高频示例需求

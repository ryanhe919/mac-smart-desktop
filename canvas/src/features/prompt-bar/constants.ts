// 定义 Smart Prompt Bar 与 Liquid Glass 悬浮对话助手面板的热区属性、文案、审校阈值与 14 工具标签常量。
import type { AssistantToolName } from "@bridge/types";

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
  DEFAULT_PLACEHOLDER: "描述你想做的调整：移除多余组件、整理布局、设计或美化小组件…", // 多意图默认输入框占位文案
  TWEAK_PLACEHOLDER_PREFIX: "输入微调要求，回车应用（原：", // 微调模式回显原组件需求时的占位前缀
  TWEAK_PLACEHOLDER_SUFFIX: "）", // 微调模式回显原组件需求时的占位后缀
  TWEAK_FALLBACK_PLACEHOLDER: "输入微调要求，回车应用（如调整样式、内容或交互）…", // 目标组件无历史需求时的微调占位文案
  FORM_IGNORE_FOCUS_SELECTOR: "button, input", // 点击表单空白区自动聚焦输入框时需跳过的原生交互子元素选择器
  TWEAK_CHIP_PREFIX: "🎯 ", // 右键微调焦点锚定胶囊的靶心前缀文案
  TWEAK_CLEAR_ARIA_LABEL: "取消微调目标小组件", // 微调胶囊右侧关闭按钮无障碍标签
  SUBMIT_CREATE_LABEL: "发送", // 对话输入条默认发送按钮文案
  SUBMIT_TWEAK_LABEL: "发送", // 锚定微调目标时的发送按钮文案
  SUBMIT_BUSY_LABEL: "处理中", // 规划或助手执行中的按钮状态文案
  SUBMIT_ARIA_LABEL: "提交小组件需求", // 发送按钮无障碍标签
  CANCEL_LABEL: "取消", // 桌面态独立呼出微调条时的右侧取消按钮文案
  CANCEL_ARIA_LABEL: "取消微调并关闭输入条", // 桌面态取消微调按钮的无障碍标签
  RETRY_LABEL: "重试", // 规划出错后错误反馈条内的重试按钮文案
  RETRY_ARIA_LABEL: "重试提交上次小组件需求", // 错误反馈重试按钮无障碍标签
  STATUS_THINKING_FALLBACK: "正在构思 4-4-4 Bento 版式…", // planner.status 处于 thinking 时的兜底文案
  STATUS_GENERATING_FALLBACK: "正在离屏渲染并执行可视化美学审校…", // planner.status 处于 generating 时的兜底文案
  STATUS_READY_FALLBACK: "美学验证通过", // 审校完成态缺少文案时的兜底展示文案
  STATUS_ERROR_FALLBACK: "未能完成组件生成，请调整描述后重试", // 规划器进入 error 态且无详细说明时的兜底文案
  RUST_TOOLCHAIN_MISSING_CODE: "RUST_TOOLCHAIN_MISSING", // 本机缺失 Rust 工具链时的领域错误码标识
  RUSTUP_KEYWORD: "rustup", // 检测错误文案是否已包含 rustup 安装说明的关键词
  RUST_TOOLCHAIN_MISSING_GUIDE:
    "未检测到本机 Rust 工具链（rustc），请先在终端安装 rustup：curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh", // 收到 RUST_TOOLCHAIN_MISSING 错误时的友好安装引导提示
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

/** Liquid Glass 悬浮对话助手面板的热区标识、按钮文案与交互状态常量集合。 */
export const ASSISTANT_THREAD_CONSTANTS = {
  HIT_REGION_ID: "sd-assistant-thread", // 悬浮对话流面板同步原生 NSGlassEffectView 的稳定热区标识
  CORNER_RADIUS_PX: 22, // 悬浮对话流面板同步原生层的同心外圆角像素值
  GLASS_STYLE: "regular", // 悬浮对话流面板挂载的原生液态玻璃风格
  EXPAND_HIT_REGION_ID: "sd-assistant-expand", // 对话流收起态快捷重展轻胶囊的稳定热区标识
  PANEL_ARIA_LABEL: "AI 桌面助手对话流", // 悬浮对话流面板无障碍区域名称
  HEADER_TITLE: "AI 桌面助手", // 悬浮对话流紧凑顶栏标题文案
  NEW_CHAT_LABEL: "新对话", // 紧凑顶栏清空当前会话并收起面板的按钮文案
  NEW_CHAT_ARIA_LABEL: "开启新对话并清空历史", // 新对话按钮的无障碍标签
  COLLAPSE_LABEL: "收起", // 紧凑顶栏折叠对话面板并保留会话的按钮文案
  COLLAPSE_ARIA_LABEL: "收起对话流面板", // 收起按钮的无障碍标签
  EXPAND_LABEL_PREFIX: "对话 (", // 对话面板折叠后重展轻胶囊的计数前缀
  EXPAND_LABEL_SUFFIX: ")", // 对话面板折叠后重展轻胶囊的计数后缀
  EXPAND_ARIA_LABEL: "展开 AI 桌面助手对话流", // 折叠态重展轻胶囊的无障碍标签
  CONFIRM_LOCKED_LABEL: "确认一并处理", // 锁定组件二次确认卡实心主按钮文案
  KEEP_LOCKED_LABEL: "保持锁定", // 锁定组件二次确认卡次操作按钮文案
  LOCKED_CONFIRMED_STATUS: "已确认一并处理", // 锁定组件二次确认卡确认执行后的收敛状态文案
  LOCKED_KEPT_STATUS: "已保持锁定", // 锁定组件二次确认卡选择保持锁定后的收敛状态文案
  UNDO_LABEL: "↩ 撤销此次调整", // 助手气泡底栏一键撤销轮次调整的胶囊按钮文案
  UNDO_ARIA_LABEL: "撤销此次桌面调整", // 一键撤销按钮的无障碍标签
  UNDONE_LABEL: "已撤销", // 已完成回滚轮次的禁用状态标签文案
  THINKING_FALLBACK_LABEL: "正在分析桌面状态并规划工具步骤…", // 助手首步思考尚未产出工具胶囊时的占位提示
  LIVE_TOOL_LIST_ARIA_LABEL: "桌面助手工具执行轨迹", // 工具步骤胶囊行的无障碍列表名称
  COLLAPSED_BUSY_REQUEST_ID: "assistant-live", // 面板收起且助手仍在执行时复用状态胶囊的请求标识
  TOOL_SUMMARY_MAX_LENGTH: 28, // 单个工具胶囊内嵌摘要的最大展示字符数
  WALLPAPER_TOOL_NAME: "generate_and_apply_wallpaper", // 生成并替换壁纸原子工具名称标识
  RUST_PLUGIN_TOOL_NAME: "design_rust_plugin_widget", // 编写并编译 Rust 插件原子工具名称标识
  TOOL_CHIP_ICON_SIZE_PX: 10, // 工具步骤胶囊内嵌线性语义图标尺寸像素值
  TOOL_COLLAPSE_MIN_COMPLETED: 2, // 已完成工具步骤默认收束为单枚轻胶囊的最小数量阈值
  TOOL_SUMMARY_CHECK_MARK: "✓", // 已完成工具步骤收束轻胶囊前置翡翠对勾符号
  TOOL_SUMMARY_PREFIX: "已完成 ", // 已完成工具步骤收束轻胶囊的计数前缀文案
  TOOL_SUMMARY_SUFFIX: " 步", // 已完成工具步骤收束轻胶囊的计数单位后缀文案
  TOOL_SUMMARY_CARET_COLLAPSED: "▾", // 工具步骤收束轻胶囊处于折叠态时的展开指示箭头
  TOOL_SUMMARY_CARET_EXPANDED: "▴", // 工具步骤收束轻胶囊处于展开态时的收起指示箭头
} as const;

/** 14 项桌面助手正交原子工具对应的简洁中文展示标签映射表。 */
export const ASSISTANT_TOOL_LABELS: Readonly<Record<AssistantToolName, string>> = {
  list_widgets: "读取桌面组件", // 查询当前活跃与归档小组件清单
  get_widget_detail: "查看组件详情", // 读取单个小组件配置与源码细节
  capture_widget_snapshot: "组件视觉自检", // 截取单组件渲染视图并执行视觉评审
  capture_desktop_snapshot: "整桌美学检视", // 截取整桌画布并评估排版覆盖率与美学分
  archive_widgets: "收纳组件", // 将多余小组件安全移入历史抽屉
  restore_widgets: "恢复组件", // 从历史抽屉恢复小组件至桌面空位
  delete_widgets: "删除组件", // 永久移除指定小组件实例
  set_widget_lock: "更新锁定状态", // 切换指定小组件的锁定锚点保护
  move_resize_widgets: "移动与缩放", // 调整指定小组件的网格坐标与尺寸
  arrange_desktop_layout: "整理桌面布局", // 按 4-4-4 Bento 规则重排桌面小组件
  design_widget: "设计新组件", // 生成全新 Apple Liquid Glass 小组件
  beautify_or_edit_widget: "美化与微调", // 原地升级或微调目标小组件样式与功能
  generate_and_apply_wallpaper: "生成并替换壁纸", // 调用生图模型生成适配壁纸并安全替换桌面背景
  design_rust_plugin_widget: "编写并编译 Rust 插件", // 编写、审计、编译 Rust 采集插件并生成绑定沙箱小组件
} as const;

/** 四阶段可视化审校圆点序号固定列表。 */
export const REVIEW_STEP_INDICES: readonly number[] = [1, 2, 3, 4] as const; // 四阶段节点圆点顺序

/** 判定当前 generating 状态已进入第 3 阶段自动精修或壁纸生图收口的中文关键词集合。 */
export const REVIEW_REFINE_KEYWORDS: readonly string[] = [
  "精修",
  "2/2",
  "偏低",
  "二次",
  "壁纸",
  "生图",
] as const; // 命中任意精修或壁纸生图关键词时进度条保持在 82% 第 3 阶段

/** HUD 态未展开对话流时展示的 4 类多意图高频快捷建议芯片列表。 */
export const PROMPT_SUGGESTIONS: readonly PromptSuggestionItem[] = [
  {
    id: "keep-clock-clean",
    label: "仅保留时钟/清理",
    prompt: "移除多余的组件，只保留带表盘的时钟",
  },
  {
    id: "beautify-layout",
    label: "美化整理布局",
    prompt: "帮我美化并整理整个桌面小组件布局",
  },
  {
    id: "design-clock",
    label: "设计模拟时钟",
    prompt: "设计一个 Apple Liquid Glass 极简模拟时钟小组件",
  },
  {
    id: "inspect-layout",
    label: "检查桌面排版",
    prompt: "检查当前桌面排版、覆盖率并给出美学建议",
  },
] as const; // 覆盖清理精简、美化布局、新建时钟与只读排版诊断四类多意图高频入口

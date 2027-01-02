// 定义 Smart Prompt Bar 与 Liquid Glass 悬浮对话助手面板的热区属性、文案、动态建议模板与 17 工具标签常量。
import type { AssistantToolName } from "@bridge/types";
import type { AssistantLiveExecutionStep } from "@store/assistantState";

/** 对话流与悬浮输入条缺省实时步骤数组复用的空只读常量。 */
export const EMPTY_LIVE_STEPS: readonly AssistantLiveExecutionStep[] = []; // 缺省 liveSteps 时复用的零分配空步骤数组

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
  SUGGESTION_HIT_PREFIX: "sd-prompt-suggestion-", // 动态创意建议芯片热区标识前缀
  CORNER_RADIUS_PX: 9999, // 全胶囊悬浮输入条同步给原生层的圆角像素值
  ERROR_CORNER_RADIUS_PX: 14, // 错误反馈条同步给原生层的同心圆角像素值
  GLASS_STYLE: "regular", // 悬浮输入条挂载的原生液态玻璃风格
  LAYOUT_PLAN_WIDGET_ID: "layout-plan", // 整桌 AI 布局设计结果使用的稳定哨兵组件标识
  BAR_ARIA_LABEL: "Smart Prompt Bar 智能需求输入条", // 智能输入条整体容器的无障碍名称
  INPUT_ARIA_LABEL: "输入你想新建或微调的小组件需求", // 文本输入框的无障碍标签
  DEFAULT_PLACEHOLDER: "告诉我你的需求：定制实用小组件、搭一套工作台，或调整桌面布局…", // 创造导向默认输入框占位文案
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
  DISMISS_ERROR_ARIA_LABEL: "关闭错误提示", // 错误反馈条右侧关闭按钮的无障碍标签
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
  FORGE_STOPWATCH_TICK_MS: 100, // 正常动效下锻造实时秒表刷新毫秒间隔
  FORGE_STOPWATCH_REDUCED_TICK_MS: 1000, // 减弱动效下锻造秒表降频刷新毫秒间隔
  FORGE_STOPWATCH_UNIT: "s", // 锻造秒表数值后缀单位
  RUST_FORGE_DETECT_KEYWORDS: ["rust", "插件", "rustc"] as const, // 判定状态胶囊处于 Rust 插件锻造编译流水线的关键词集合
} as const;

/** Rust 插件 5 阶段精细锻造进度匹配关键词与展示文案表。 */
export const RUST_FORGE_STAGES = [
  { step: 1, label: "规划协议", keywords: ["规划", "协议", "契约", "contract"] },
  { step: 2, label: "编写 Rust", keywords: ["编写", "源码", "rust", "生成代码"] },
  { step: 3, label: "静态审计", keywords: ["审计", "检查", "audit", "安全"] },
  { step: 4, label: "编译中", keywords: ["编译", "rustc", "cargo", "自动修复", "修复"] },
  { step: 5, label: "生成液态玻璃界面", keywords: ["界面", "渲染", "审校", "液态玻璃", "组件"] },
] as const; // 与 06 规范 §11.2.1 对齐的 5 阶段 Ghost Forge 锻造流转步骤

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
  EXPAND_PENDING_PREFIX: "待确认 · ", // 存在未处理涉锁二次确认卡时重展胶囊的前置提醒文案
  EXPAND_CARET_SYMBOL: "▴", // 重展对话胶囊右侧的展开方向指示符
  EXPAND_STATUS_HINT: "查看对话 ▴", // 收起态执行中或审校中进度胶囊右侧的可点击展开提示
  EXPAND_BUSY_LABEL: "查看对话", // 尚无完整气泡但助手后台运行中时的重展胶囊文案
  EXPAND_ARIA_LABEL: "展开 AI 桌面助手对话流", // 折叠态重展轻胶囊的无障碍标签
  EXPAND_PENDING_ARIA_LABEL: "存在待确认的锁定组件操作，点击展开对话流", // 存在待确认锁定项时重展胶囊的无障碍标签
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
  RUST_PLUGIN_EDIT_TOOL_NAME: "edit_rust_plugin_widget", // 增量修改并重编已有 Rust 插件及绑定小组件的原子工具名称标识
  STYLE_WIDGET_TOOL_NAME: "style_widget", // 调整单个或全部小组件风格预设与模糊背景图的原子工具名称标识
  TOOL_CHIP_ICON_SIZE_PX: 10, // 工具步骤胶囊内嵌线性语义图标尺寸像素值
  TOOL_COLLAPSE_MIN_COMPLETED: 2, // 已完成工具步骤默认收束为单枚轻胶囊的最小数量阈值
  TOOL_SUMMARY_CHECK_MARK: "✓", // 已完成工具步骤收束轻胶囊前置翡翠对勾符号
  TOOL_SUMMARY_PREFIX: "已完成 ", // 已完成工具步骤收束轻胶囊的计数前缀文案
  TOOL_SUMMARY_SUFFIX: " 步", // 已完成工具步骤收束轻胶囊的计数单位后缀文案
  TOOL_SUMMARY_CARET_COLLAPSED: "▾", // 工具步骤收束轻胶囊处于折叠态时的展开指示箭头
  TOOL_SUMMARY_CARET_EXPANDED: "▴", // 工具步骤收束轻胶囊处于展开态时的收起指示箭头
  MAX_PROPOSAL_CHIPS: 3, // 单条助手气泡内最多呈现的一键创意提案胶囊数量上限
  PROPOSALS_ARIA_LABEL: "推荐创意操作", // 助手气泡内一键创意提案胶囊容器的无障碍区域标签
  PROPOSAL_CHIP_ARIA_PREFIX: "一键执行建议：", // 单枚一键创意提案胶囊按钮的无障碍标签前缀
  PROPOSAL_ICON_SIZE_PX: 11, // 一键创意提案胶囊前置微型星光图标像素尺寸
  AUTO_SCROLL_NEAR_BOTTOM_PX: 32, // 高频流式自动滚底判定用户仍停留在底部的像素容差阈值
  AUTO_SCROLL_PROGRAMMATIC_GUARD_MS: 280, // 程序触发平滑滚底期间屏蔽中间下降滚动事件的保护窗口毫秒数
  RUST_FORGE_FALLBACK_STAGE_LABEL: "编译中", // Rust 插件锻造阶段未命中关键词时的默认展示文案
  RUST_FORGE_META_SEPARATOR: " · ", // Rust 插件锻造阶段文案与实时秒表之间的分隔符
} as const;

/** 实时流式思考过程与每一步执行轨迹组件使用的文案、无障碍标签与格式化常量集合。 */
export const ASSISTANT_TRACE_CONSTANTS = {
  TRACE_ARIA_LABEL: "思考过程与执行轨迹", // 轨迹区域容器的无障碍名称
  LIVE_TITLE_PREFIX: "正在思考与执行 · 第 ", // 执行中顶部状态行标题前缀
  LIVE_TITLE_SUFFIX: " 步", // 执行中顶部状态行标题步数单位后缀
  SETTLED_TITLE_PREFIX: "思考与执行过程", // 完成后折叠切换条标题前缀
  META_SEPARATOR: " · ", // 摘要项之间使用的中点分隔符
  STEPS_UNIT_SUFFIX: " 步", // 步骤总数的中文计量单位后缀
  TOOLS_UNIT_SUFFIX: " 项操作", // 工具操作总数的中文计量单位后缀
  TOGGLE_ICON_SIZE_PX: 11, // 轨迹切换条左侧语义图标像素尺寸
  STEP_BADGE_PAD_LENGTH: 2, // 步号徽标零填充后的固定字符位数（如 01、02）
  STEP_BADGE_PAD_CHAR: "0", // 步号徽标左侧补位字符
  STEP_DEFAULT_TITLE_PREFIX: "第 ", // 步骤缺失显式标题时的兜底前缀
  STEP_DEFAULT_TITLE_SUFFIX: " 步执行", // 步骤缺失显式标题时的兜底后缀
  DURATION_SECOND_THRESHOLD_MS: 1000, // 耗时由毫秒切换为秒格式展示的阈值毫秒数
  DURATION_MS_UNIT: "ms", // 亚秒级耗时展示的毫秒单位后缀
  DURATION_SECONDS_UNIT: "s", // 秒级耗时展示的秒单位后缀
  DURATION_DECIMAL_PLACES: 1, // 秒级耗时保留的小数位数
  TOOL_LIST_ARIA_LABEL: "本步工具执行明细", // 单步工具明细列表的无障碍名称
  LOG_LIST_ARIA_LABEL: "本步子步骤进度日志", // 单步二级子日志列表的无障碍名称
  ALERT_LIST_ARIA_LABEL: "轨迹警示状态", // 折叠态外显涉锁或失败警示行的无障碍名称
  TOGGLE_EXPAND_ARIA: "展开思考过程与执行轨迹", // 切换条处于收起态时的无障碍动作说明
  TOGGLE_COLLAPSE_ARIA: "收起思考过程与执行轨迹", // 切换条处于展开态时的无障碍动作说明
  TOOL_SUMMARY_MAX_LENGTH: 40, // 轨迹工具行内嵌摘要最大展示字符数
} as const;

/** 助手回复轻量 Markdown 解析与安全渲染使用的标记与正则常量集合。 */
export const ASSISTANT_MARKDOWN_CONSTANTS = {
  LINE_BREAK_PATTERN: /\r\n?|\n/, // 统一拆分 CRLF、CR 与 LF 换行的分隔正则
  CODE_FENCE_OPEN_PATTERN: /^\s*```([^\s`]*)\s*$/, // 匹配围栏代码块起始行与可选语言标记的正则
  CODE_FENCE_CLOSE_PATTERN: /^\s*```\s*$/, // 匹配围栏代码块结束行的正则
  UNORDERED_LIST_PATTERN: /^\s*[-*•]\s+(.+)$/, // 匹配短横线、星号或圆点无序列表项的正则
  ORDERED_LIST_PATTERN: /^\s*(\d+)\.\s+(.+)$/, // 匹配数字序号有序列表项并提取起始编号的正则
  INLINE_CODE_MARKER: "`", // 行内代码起止反引号分隔标记
  INLINE_BOLD_MARKER: "**", // 行内加粗起止双星号分隔标记
  INLINE_CODE_MARKER_LENGTH: 1, // 行内代码单反引号标记字符长度
  INLINE_BOLD_MARKER_LENGTH: 2, // 行内加粗双星号标记字符长度
  DEFAULT_ORDERED_START: 1, // 有序列表默认起始序号
  RADIX_DECIMAL: 10, // 解析有序列表起始序号使用的十进制基数
  NOT_FOUND_INDEX: -1, // 字符串与数组查找未命中时的哨兵索引值
  NEWLINE_JOINER: "\n", // 拼接围栏代码块多行内容使用的换行符
} as const;

/** 17 项桌面助手正交原子工具对应的简洁中文展示标签映射表。 */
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
  edit_rust_plugin_widget: "增量修改并重编 Rust 插件", // 基于现有 Rust 插件源码执行增量修改、重编并可选同步更新绑定小组件
  save_user_preference: "记住偏好设置", // 将脱敏后的长期用户偏好持久化至本地记忆表
  style_widget: "定制外观风格", // 轻量切换小组件视觉风格预设、氛围背景图与细节样式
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

/** 上下文感知动态创意建议的候选胶囊模板字典。 */
export const CONTEXTUAL_SUGGESTION_ITEMS = {
  WORKBENCH_ACTIVE: {
    id: "contextual-workbench-active",
    label: "定制工作台",
    prompt: "结合我当前的活跃项目和端口，帮我新建 1-2 个实用创意小组件并美化桌面布局",
  }, // 存在活跃项目时槽位 1 主推的定制工作台提案
  WORKBENCH_FRESH: {
    id: "contextual-workbench-fresh",
    label: "打造高效桌面",
    prompt: "帮我规划一套适合高效工作的实用小组件并美化桌面布局",
  }, // 无活跃项目时槽位 1 主推的打造高效桌面提案
  GIT_SPRINT: {
    id: "contextual-git-sprint",
    label: "Git 冲刺看板",
    prompt:
      "基于我当前有未提交改动或待推送分支的项目，设计一个带状态筛选与快捷打开的 Git 冲刺看板沙箱小组件",
  }, // 检测到脏改或待推送项目且桌面缺少定制 Git 看板时槽位 2 推荐项
  SERVICE_HEALTH: {
    id: "contextual-service-health",
    label: "服务健康看板",
    prompt:
      "结合我本地监听的开发端口，设计一个带一键跳转、地址复制与服务状态分组的液态玻璃服务健康看板小组件",
  }, // 检测到本地监听端口且缺少定制服务看板时槽位 2 推荐项
  CHROME_SHELF: {
    id: "contextual-chrome-shelf",
    label: "Chrome 调研架",
    prompt:
      "把我的近期 Chrome 调研标签整理成一个支持按域名筛选与一键打开的液态玻璃调研资料架小组件",
  }, // 检测到近期 Chrome 标签且缺少调研架时槽位 2 推荐项
  FOCUS_POMODORO: {
    id: "contextual-focus-pomodoro",
    label: "专注番茄钟",
    prompt: "设计一个带倒计时切换、任务打卡与状态持久化的 Apple Liquid Glass 专注番茄钟小组件",
  }, // 无活数据空缺时槽位 2 兜底推荐的专注番茄钟提案
  RUST_HARDWARE: {
    id: "contextual-rust-hardware",
    label: "Rust 硬件监控",
    prompt: "用 Rust 插件做一个实时 CPU、内存与磁盘健康监控的液态玻璃小组件",
  }, // 探测到本机 Rust 工具链就绪且无运行中硬件监控插件时槽位 3 推荐项
  POMODORO_TODO: {
    id: "contextual-pomodoro-todo",
    label: "番茄钟与待办",
    prompt: "设计一个带任务勾选、专注计时与今日完成统计的 Liquid Glass 番茄钟小组件",
  }, // 桌面尚无番茄钟或计时组件时槽位 3 推荐项
  DEV_TOOLBOX: {
    id: "contextual-dev-toolbox",
    label: "开发者工具箱",
    prompt: "设计一个集时间戳转换、JSON 格式化校验和常用命令复制于一体的开发者小工具箱",
  }, // 已有硬件监控与番茄钟时槽位 3 推荐的互动效率工具箱提案
  BEAUTIFY_LAYOUT: {
    id: "contextual-beautify-layout",
    label: "美化桌面布局",
    prompt: "帮我美化并整理整个桌面小组件布局，保持清爽留白",
  }, // 槽位 4 始终提供的整桌 4-4-4 Bento 美化整理提案
} as const satisfies Record<string, PromptSuggestionItem>;

/** 上下文动态建议用于识别桌面已有定制组件与运行中硬件监控插件的关键词表。 */
export const CONTEXTUAL_SUGGESTION_MATCHERS = {
  GIT_SANDBOX_KEYWORDS: ["git", "冲刺", "sprint", "commit", "分支"], // 判断桌面是否已存在定制 Git 或冲刺看板沙箱组件的关键词
  SERVICE_SANDBOX_KEYWORDS: ["健康看板", "服务健康", "服务状态", "service health", "port monitor"], // 判断桌面是否已存在定制服务健康看板沙箱组件的关键词
  CHROME_SANDBOX_KEYWORDS: ["chrome", "调研架", "资料架", "标签架", "research shelf"], // 判断桌面是否已存在定制 Chrome 调研架沙箱组件的关键词
  POMODORO_WIDGET_KEYWORDS: ["番茄", "pomodoro", "专注计时", "倒计时", "timer"], // 判断桌面是否已存在番茄钟或专注计时类组件的关键词
  HARDWARE_PLUGIN_KEYWORDS: [
    "cpu",
    "mem",
    "memory",
    "disk",
    "temp",
    "battery",
    "hardware",
    "system",
    "sys",
    "硬件",
    "系统",
    "内存",
    "磁盘",
    "监控",
    "温度",
    "电池",
  ], // 判断是否存在运行中硬件或系统监控 Rust 插件的关键词
  RUNNING_PLUGIN_STATUS: "running", // 判定 Rust 插件当前处于活跃运行态的生命周期状态值
} as const;

/** 未传入动态上下文建议时的 4 枚创造导向兜底快捷建议芯片列表。 */
export const PROMPT_SUGGESTIONS: readonly PromptSuggestionItem[] = [
  CONTEXTUAL_SUGGESTION_ITEMS.WORKBENCH_FRESH,
  CONTEXTUAL_SUGGESTION_ITEMS.FOCUS_POMODORO,
  CONTEXTUAL_SUGGESTION_ITEMS.DEV_TOOLBOX,
  CONTEXTUAL_SUGGESTION_ITEMS.BEAUTIFY_LAYOUT,
] as const; // 独立测试或冷启动无快照时的 4 枚创造导向兜底建议

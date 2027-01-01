// 定义浏览器 Mock Bridge 规划器、对话助手意图路由、壁纸生成与 Rust 插件模拟常量。

/** Mock 对话助手在各类场景下使用的进度与回复文案常量集合。 */
export const MOCK_ASSISTANT_MESSAGES = {
  THINKING: "正在分析桌面组件与用户意图…", // 助手每轮开始思考时的实时进度文案
  LISTING_WIDGETS: "读取当前桌面活跃组件清单…", // 调用 list_widgets 时的实时进度文案
  CAPTURING_DESKTOP: "截取整桌画布并评估排版美学…", // 调用 capture_desktop_snapshot 时的实时进度文案
  CAPTURING_WIDGET: "对新建或调整后的组件执行视觉自检…", // 调用 capture_widget_snapshot 时的实时进度文案
  ARCHIVING_UNLOCKED: "正在收纳未锁定多余组件至历史抽屉…", // 收纳未锁定多余组件时的实时进度文案
  ARCHIVING_CONFIRMED: "正在按确认指令收纳已锁定组件…", // 确认后收纳已锁定组件时的实时进度文案
  ARRANGING_LAYOUT: "正在按 4-4-4 Bento 规则重排桌面布局…", // 整理桌面布局时的实时进度文案
  DESIGNING_CLOCK: "正在设计 Apple Liquid Glass 极简模拟时钟…", // 新建模拟时钟时的实时进度文案
  DESIGNING_WIDGET: "正在设计新的液态玻璃小组件…", // 新建自定义小组件时的实时进度文案
  DESIGNING_RUST_PLUGIN: "正在编写、审计并编译 Rust 采集插件…", // 调用 design_rust_plugin_widget 时的实时进度文案
  EDITING_WIDGET: "正在原地美化并微调目标小组件…", // 原地美化目标小组件时的实时进度文案
  MOVING_WIDGET: "正在调整目标小组件的网格位置与尺寸…", // 移动或缩放单个小组件时的实时进度文案
  LOCKING_WIDGET: "正在更新目标小组件的锁定状态…", // 切换目标小组件锁定状态时的实时进度文案
  RESTORING_WIDGET: "正在从历史抽屉恢复小组件…", // 恢复已归档小组件时的实时进度文案
  GENERATING_WALLPAPER: "正在调用生图模型生成适配壁纸并替换背景…", // 调用 generate_and_apply_wallpaper 时的实时进度文案
  SAVING_PREFERENCE: "正在脱敏并保存你的长期偏好至本地记忆…", // 调用 save_user_preference 时的实时进度文案
  PLANNING_WORKBENCH: "正在结合当前工作区与桌面空缺构思创意组件…", // 开放工作台定制与灵感建议时的实时进度文案
  WALLPAPER_CAPTURE_SUMMARY: "已检视壁纸与玻璃对比度", // 壁纸替换场景完成离屏截图后的工具摘要文案
  UNDO_REPLY: "已撤销上一轮桌面调整，恢复至变更前状态。", // 成功执行 assistant.undoTurn 后返回的提示文案
  KEEP_ONLY_CLOCK_SUMMARY: "已保留现有时钟组件，未重复新建。", // 桌面已存在时钟时去重提示片段
  LOCKED_CONFIRM_ARCHIVE_PREFIX: "以下已锁定组件默认受保护未自动收纳：", // 涉锁收纳二次确认卡提示前缀
  LOCKED_CONFIRM_ARCHIVE_SUFFIX: "。是否确认一并收纳至历史抽屉？", // 涉锁收纳二次确认卡提示后缀
  LOCKED_CONFIRM_MOVE_PREFIX: "目标组件处于锁定保护状态：", // 涉锁移动缩放二次确认卡提示前缀
  LOCKED_CONFIRM_MOVE_SUFFIX: "。是否确认调整其位置或尺寸？", // 涉锁移动缩放二次确认卡提示后缀
  LOCKED_CONFIRM_LAYOUT_PREFIX: "以下已锁定锚点默认保持原位：", // 涉锁布局重排二次确认卡提示前缀
  LOCKED_CONFIRM_LAYOUT_SUFFIX: "。是否确认将其一并纳入 4-4-4 重排？", // 涉锁布局重排二次确认卡提示后缀
} as const;

/** Mock 对话助手实时思考流增量与步骤轨迹组装使用的确定性常量集合。 */
export const MOCK_ASSISTANT_TRACE_CONSTANTS = {
  PLANNING_STEP_TITLE: "分析桌面状态与用户意图", // 思考规划首步的默认标题
  THINKING_DELTA_PREFIX: "正在结合当前桌面 ", // 思考增量流第一段前缀文案
  THINKING_DELTA_MID: " 个活跃组件、锁定锚点与主题参数拆解需求：「", // 思考增量流第一段衔接文案
  THINKING_DELTA_SUFFIX: "」。", // 思考增量流第一段收尾文案
  THINKING_DELTA_PLAN_CHUNK: "\n规划按原子工具分步执行，并在变更后校验视觉与排版边界。", // 思考增量流第二段增量文案
  THINKING_MESSAGE_EXCERPT_LEN: 36, // 思考增量流中摘录用户意图的最大字符数
  DEFAULT_PLANNING_DURATION_MS: 320, // Mock 首步思考规划的确定性耗时毫秒数
  DEFAULT_TOOL_STEP_DURATION_MS: 640, // Mock 常规工具步骤的确定性耗时毫秒数
  HEAVY_TOOL_STEP_DURATION_MS: 1280, // Mock 沙箱生成、壁纸或布局重排等重工具步骤的确定性耗时毫秒数
  STEP_TOOL_THINKING_PREFIX: "准备执行工具步骤：", // Mock 工具步骤的确定性思考过程说明前缀
  STEP_TOOL_THINKING_SUFFIX: "，保持已锁定锚点与单层 Liquid Glass 视觉规范。", // Mock 工具步骤的确定性思考过程说明后缀
  FALLBACK_THINKING_DELTA: "正在整理回复摘要与最终验证结果。", // 无工具调用时补充的确定性思考增量文案
} as const;

/** Mock 长耗时原子工具在执行期模拟推送的二级子步骤进度文案映射表。 */
export const MOCK_TOOL_SUBSTEP_LOGS: Readonly<Partial<Record<string, readonly string[]>>> = {
  design_widget: [
    "正在生成沙箱微组件代码与 Liquid Glass 交互原语…",
    "已完成 CSP 安全审计与桌面空位分配",
  ], // design_widget 执行期模拟推送的二级子步骤进度日志
  beautify_or_edit_widget: [
    "正在原地升级组件排版层次与语义配色…",
    "已完成同心圆角与高对比度文本核验",
  ], // beautify_or_edit_widget 执行期模拟推送的二级子步骤进度日志
  arrange_desktop_layout: [
    "正在按 4-4-4 黄金三栏与呼吸区规则计算网格槽位…",
    "已核验零碰撞、零越界且零侵犯锁定锚点",
  ], // arrange_desktop_layout 执行期模拟推送的二级子步骤进度日志
  generate_and_apply_wallpaper: [
    "正在结合当前玻璃微染参数生成低噪适配壁纸…",
    "已同步壁纸明暗度与外观对比度 Token",
  ], // generate_and_apply_wallpaper 执行期模拟推送的二级子步骤进度日志
  design_rust_plugin_widget: [
    "正在生成零依赖 Rust 采集源码并执行静态安全审计…",
    "已完成沙箱微组件绑定，等待用户授权运行",
  ], // design_rust_plugin_widget 执行期模拟推送的二级子步骤进度日志
  edit_rust_plugin_widget: [
    "正在读取现有 Rust 插件源码并应用增量修改与静态安全审计…",
    "已完成新版本编译，正在热更新插件版本与绑定沙箱组件",
  ], // edit_rust_plugin_widget 执行期模拟推送的二级子步骤进度日志
  capture_desktop_snapshot: ["离屏渲染 1440×900 画布并完成五维美学评审"], // capture_desktop_snapshot 模拟子步骤进度日志
  capture_widget_snapshot: ["离屏渲染单卡视图并完成零溢出与对比度核验"], // capture_widget_snapshot 模拟子步骤进度日志
} as const;

/** Mock 对话助手识别用户确认涉锁操作的中文短语集合。 */
export const MOCK_ASSISTANT_CONFIRM_PHRASES = [
  "确认",
  "确定",
  "确认一并处理",
  "一并处理",
  "是的",
  "好的",
  "好",
  "继续",
] as const; // 当会话存在待确认涉锁操作时命中即触发确认执行

/** Mock 对话助手识别清理或仅保留特定组件意图的关键词集合。 */
export const MOCK_ASSISTANT_CLEANUP_KEYWORDS = [
  "移除",
  "清理",
  "只保留",
  "仅保留",
  "多余",
  "清空",
  "删掉其余",
  "去掉其余",
] as const; // 命中清理或只保留语义时路由至收纳多余组件流程

/** Mock 对话助手识别只读检查与排版诊断意图的关键词集合。 */
export const MOCK_ASSISTANT_INSPECT_KEYWORDS = [
  "检查",
  "诊断",
  "有哪些",
  "列出",
  "看看桌面",
  "覆盖率",
  "评估",
] as const; // 命中只读检查意图时仅执行只读采集工具且零改动桌面

/** Mock 对话助手识别模拟时钟或表盘需求的关键词集合。 */
export const MOCK_ASSISTANT_CLOCK_KEYWORDS = ["时钟", "表盘", "clock"] as const; // 命中时钟关键词时优先匹配现有时钟或生成模拟时钟沙箱组件

/** Mock 对话助手识别单组件移动或缩放意图的关键词集合。 */
export const MOCK_ASSISTANT_MOVE_RESIZE_KEYWORDS = [
  "移动",
  "移到",
  "放到",
  "放大",
  "缩小",
  "调大",
  "调小",
  "改大",
  "改小",
  "加宽",
  "拉高",
] as const; // 命中位置或尺寸调整词时路由至单组件 move_resize_widgets 流程

/** Mock 对话助手识别显式要求一并调整已锁定组件的关键词集合。 */
export const MOCK_ASSISTANT_INCLUDE_LOCKED_KEYWORDS = [
  "含锁定",
  "包括锁定",
  "连同锁定",
  "强制重排",
] as const; // 显式要求包含已锁定组件重排时触发涉锁二次确认

/** Mock 对话助手识别恢复历史归档组件意图的关键词集合。 */
export const MOCK_ASSISTANT_RESTORE_KEYWORDS = ["恢复", "找回", "放回桌面"] as const; // 命中恢复关键词时从历史抽屉恢复小组件

/** Mock 对话助手识别新建小组件意图的动词关键词集合。 */
export const MOCK_ASSISTANT_CREATE_KEYWORDS = [
  "设计",
  "做一个",
  "新建",
  "创建",
  "建一个",
  "生成",
  "添加",
] as const; // 命中新建动词时路由至 design_widget 流程

/** Mock 决定生成隔离沙箱微组件的中文关键词集合。 */
export const MOCK_SANDBOX_KEYWORDS = [
  "倒计时",
  "计时",
  "热力图",
  "自定义",
  "沙箱",
  "监控",
  "图表",
] as const; // 命中任意关键词时 Mock 确定性生成沙箱微组件

/** Mock 决定生成紧凑小尺寸沙箱组件的计时类关键词集合。 */
export const MOCK_COMPACT_SANDBOX_KEYWORDS = ["倒计时", "计时"] as const; // 命中计时关键词时分配 S 档 2x2 网格尺寸

/** Mock 决定生成超大尺寸组件的关键词集合。 */
export const MOCK_XL_WIDGET_KEYWORDS = [
  "超大",
  "大型",
  "大尺寸",
  "全屏",
  "宽屏",
  "大型看板",
  "全景",
  "xl",
  "fullscreen",
  "widescreen",
] as const; // 命中超大、全屏、宽屏或大型看板关键词时分配 XL 档 6x4 网格尺寸

/** Mock 决定生成速记便签 Schema 组件的中文关键词集合。 */
export const MOCK_NOTE_KEYWORDS = ["便签", "便利贴", "备忘", "速记", "笔记"] as const; // 命中任意关键词时 Mock 确定性生成 quick_note 组件

/** Mock 识别需要生成 Rust 原生采集插件小组件的关键词集合。 */
export const MOCK_RUST_PLUGIN_KEYWORDS = [
  "rust",
  "cpu",
  "内存",
  "电池",
  "温度",
  "磁盘",
  "功耗",
  "docker",
] as const; // 命中 Rust 或底层系统监控关键词时生成待授权插件与绑定沙箱组件

/** Mock 识别整桌 AI 美化与 Bento 重排意图的关键词集合。 */
export const MOCK_LAYOUT_BEAUTIFY_KEYWORDS = [
  "美化",
  "整理布局",
  "重新排布",
  "重排",
  "排版",
  "排布",
  "bento",
  "移除多余",
  "清理小组件",
  "清理桌面",
  "删除多余",
  "去掉重复",
  "精简桌面",
  "精简小组件",
  "收纳多余",
] as const; // 命中任意关键词且未指定单组件目标时 Mock 路由至 4-4-4 Bento 美化闭环

/** Mock 识别需顺带清理收纳多余未锁定小组件的关键词集合。 */
export const MOCK_LAYOUT_PRUNE_KEYWORDS = [
  "移除",
  "清理",
  "删除",
  "精简",
  "去掉重复",
  "收纳",
] as const; // 命中任意关键词且存在超额未锁定自定义组件时先收纳多余组件再整理布局

/** Mock 桌面内置的 5 张核心小组件固定标识符集合。 */
export const MOCK_CORE_WIDGET_IDS = [
  "w-project-pods",
  "w-dev-ports",
  "w-context-brief",
  "w-inbox-dock",
  "w-quick-note",
] as const; // 与共享夹具对齐的 5 张核心小组件标识，清理多余组件时默认保留

/** Mock 识别需解锁并全桌重排所有活跃组件（含已锁定锚点）的关键词集合。 */
export const MOCK_FULL_DESKTOP_KEYWORDS = [
  "整个桌面",
  "全部",
  "所有",
  "整体",
  "全部重排",
  "全桌",
  "all widgets",
  "entire desktop",
  "whole desktop",
  "rearrange all",
] as const; // 与原生 fullDesktopMoveLockedKeywords 对齐，命中或全员锁定时触发全桌 AI 放置并解锁

/** 五大内置模板在 12x8 网格中的 4-4-4 黄金 Bento 基准坐标表。 */
export const MOCK_BENTO_TEMPLATE_SLOTS = {
  project_pods: { x: 0, y: 0, w: 4, h: 3 }, // 左轨主卡活跃项目舱黄金坐标
  context_brief: { x: 0, y: 3, w: 4, h: 2 }, // 左轨无缝衔接上下文简报黄金坐标
  dev_ports: { x: 8, y: 0, w: 4, h: 2 }, // 右轨顶部宽卡本地服务雷达黄金坐标
  inbox_dock: { x: 8, y: 2, w: 2, h: 2 }, // 右轨左半双联方砖最近文件黄金坐标
  quick_note: { x: 10, y: 2, w: 2, h: 2 }, // 右轨右半双联方砖快捷便签黄金坐标
} as const;

/** Mock 对话助手识别生成或替换适配桌面壁纸意图的关键词集合。 */
export const MOCK_ASSISTANT_WALLPAPER_KEYWORDS = [
  "壁纸",
  "桌面背景",
  "背景图",
  "换背景",
  "更换背景",
  "背景不搭",
  "wallpaper",
] as const; // 命中壁纸或桌面背景替换关键词时路由至 generate_and_apply_wallpaper 场景

/** Mock 对话助手识别保存长期用户偏好记忆意图的关键词集合。 */
export const MOCK_ASSISTANT_PREFERENCE_KEYWORDS = [
  "记住",
  "偏好",
  "习惯",
  "以后默认",
  "我的风格",
] as const; // 命中偏好或记忆语义时路由至 save_user_preference 原子工具

/** Mock 对话助手识别开放工作台定制或实用组件灵感咨询意图的关键词集合。 */
export const MOCK_ASSISTANT_WORKSPACE_KEYWORDS = [
  "定制工作台",
  "推荐小组件",
  "实用组件",
  "打造高效桌面",
  "实用创意小组件",
  "实用小组件",
  "推荐什么",
  "创意小组件",
] as const; // 命中开放工作台或灵感推荐关键词时创造创意组件并返回一键提案胶囊

/** Mock 对话助手在工作台场景中判定直接创造创意组件而非仅纯咨询的触发词集合。 */
export const MOCK_ASSISTANT_WORKBENCH_CREATE_KEYWORDS = [
  "定制工作台",
  "打造高效桌面",
  "新建",
  "规划",
  "帮我搭",
  "搭一套",
] as const; // 命中创造或搭建动作词时先创建互动工作台沙箱组件再附带跟进提案

/** Mock 对话助手保存偏好记忆与开放工作台场景使用的确定性提示参数集合。 */
export const MOCK_ASSISTANT_CREATIVE_CONSTANTS = {
  PREFERENCE_SUMMARY_MAX_LEN: 48, // save_user_preference 工具摘要中截断展示偏好内容的最大字符数
  PREFERENCE_SUMMARY_PREFIX: "已记住偏好：", // save_user_preference 工具摘要前缀
  WORKBENCH_WIDGET_TITLE: "专注冲刺工作台", // 开放工作台定制场景默认生成的互动创意沙箱标题
  WORKBENCH_WIDGET_SIZE: "M" as const, // 开放工作台定制场景生成沙箱组件使用的默认中尺寸档位
} as const;

/** Mock 对话助手在开放工作台与灵感咨询回复中返回的可点击一键创意提案列表。 */
export const MOCK_ASSISTANT_WORKBENCH_SUGGESTIONS = [
  {
    label: "定制专注番茄钟",
    prompt: "设计一个带倒计时切换、任务打卡与状态持久化的 Apple Liquid Glass 专注番茄钟小组件",
  },
  {
    label: "新建 Git 冲刺看板",
    prompt: "基于我当前有未提交改动的项目，设计一个带状态筛选与快捷打开的 Git 冲刺看板沙箱小组件",
  },
  {
    label: "美化桌面 4-4-4 布局",
    prompt: "帮我美化并整理整个桌面小组件布局，保持清爽留白",
  },
] as const; // 符合 label(1..40) 与 prompt(1..300) 契约的 3 条可一键点击执行提案

/** Mock 壁纸生成识别深色或暗色视觉偏好的关键词集合。 */
export const MOCK_WALLPAPER_DARK_KEYWORDS = ["暗色", "深色", "深邃", "夜景", "dark"] as const; // 命中暗色关键词时生成深色低反光玻璃适配壁纸

/** Mock 壁纸生成识别浅色或明亮视觉偏好的关键词集合。 */
export const MOCK_WALLPAPER_LIGHT_KEYWORDS = ["浅色", "亮色", "明亮", "暖浅", "light"] as const; // 命中浅色关键词时生成柔和浅色玻璃适配壁纸

/** Mock 壁纸色调标识对应的中文展示标签映射表。 */
export const MOCK_WALLPAPER_TONE_LABELS: Readonly<Record<"dark" | "light" | "vibrant", string>> = {
  dark: "深色低噪玻璃", // 深色壁纸色调中文描述
  light: "柔和浅色玻璃", // 浅色壁纸色调中文描述
  vibrant: "低饱和渐变玻璃", // 高彩渐变壁纸色调中文描述
} as const;

/** Mock 预览切换外观与壁纸色调时的确定性基准参数。 */
export const MOCK_THEME_DEFAULTS = {
  DARK_ACCENT_COLOR: "#80BEFF", // Mock 切换暗色外观时的默认系统强调色（OhMyMacTheme accentBlue）
  LIGHT_ACCENT_COLOR: "#005BC6", // Mock 切换亮色外观时的默认系统强调色（OhMyMacTheme accentBlue）
  LUMINANCE_DARK: 0.22, // Mock 切换深色壁纸时的默认相对亮度
  LUMINANCE_DARK_GENERATED: 0.16, // Mock 自动生成深色适配壁纸时的低反光相对亮度
  LUMINANCE_LIGHT: 0.82, // Mock 切换浅色壁纸时的默认相对亮度
  LUMINANCE_LIGHT_GENERATED: 0.78, // Mock 自动生成浅色适配壁纸时的柔和相对亮度
  LUMINANCE_VIBRANT: 0.48, // Mock 切换高彩壁纸时的默认相对亮度
} as const;

/** Mock Rust 插件模拟生成与实时推送信号使用的确定性默认参数集合。 */
export const MOCK_PLUGIN_SAMPLE_CONSTANTS = {
  DEFAULT_VERSION: "0.1.0", // Mock 生成 Rust 插件默认语义版本号
  DEFAULT_METRIC_NAME: "metrics", // Mock 生成 Rust 插件默认信号指标尾段名称
  DEFAULT_FS_PATH: "/System/Library/CoreServices/SystemVersion.plist", // Mock 插件声明的示例只读系统版本文件路径
  MOCK_RUSTC_PATH: "/Users/developer/.cargo/bin/rustc", // Mock 模拟本机探测到的 rustc 示例绝对路径
  MOCK_RUSTC_VERSION: "rustc 1.84.0 (mock)", // Mock 模拟 rustc --version 示例版本串
  MOCK_CARGO_PATH: "/Users/developer/.cargo/bin/cargo", // Mock 模拟本机探测到的 cargo 示例绝对路径
  MOCK_CARGO_VERSION: "cargo 1.84.0 (mock)", // Mock 模拟 cargo --version 示例版本串
  MOCK_TOOLCHAIN_SOURCE: "system" as const, // Mock 模拟本机探测到的工具链默认来源层级
  SAMPLE_CPU_PERCENT: 24.6, // Mock 插件批准运行后推送的示例 CPU 占用率
  SAMPLE_MEMORY_USED_GB: 18.4, // Mock 插件批准运行后推送的示例已用内存 GB
  SAMPLE_MEMORY_TOTAL_GB: 32, // Mock 插件批准运行后推送的示例总内存 GB
  SAMPLE_BATTERY_PERCENT: 86, // Mock 插件批准运行后推送的示例电池电量百分比
  SAMPLE_TEMP_C: 48.2, // Mock 插件批准运行后推送的示例芯片温度摄氏度
  SAMPLE_DISK_FREE_GB: 246, // Mock 插件批准运行后推送的示例磁盘可用空间 GB
} as const;

/** Mock 选图与 AI 生成氛围背景图使用的确定性模拟资产列表。 */
export const MOCK_BACKDROP_ASSETS = [
  {
    assetRef: "kyoto_rain", // 京都雨夜内置低频氛围图标识
    dominantColor: "#2E4769", // 提取的冷靛主色
    avgLuminance: 0.16, // 平均相对亮度
    p90Luminance: 0.34, // 90 分位高光相对亮度
  },
  {
    assetRef: "sunset_silk", // 落日暮丝内置低频氛围图标识
    dominantColor: "#8C4A3B", // 提取的暮色暖红主色
    avgLuminance: 0.25, // 平均相对亮度
    p90Luminance: 0.56, // 90 分位高光相对亮度
  },
  {
    assetRef: "aurora_fjord", // 极光峡湾内置低频氛围图标识
    dominantColor: "#225E66", // 提取的极光青主色
    avgLuminance: 0.18, // 平均相对亮度
    p90Luminance: 0.42, // 90 分位高光相对亮度
  },
  {
    assetRef: "nordic_mist", // 北欧晨雾内置低频氛围图标识
    dominantColor: "#4B677B", // 提取的冷雾蓝灰主色
    avgLuminance: 0.36, // 平均相对亮度
    p90Luminance: 0.62, // 90 分位高光相对亮度
  },
] as const;

/** Mock AI 生成氛围背景图按提示词关键词匹配的色系预设索引常量。 */
export const MOCK_BACKDROP_PROMPT_KEYWORDS = {
  WARM: ["暖", "落日", "黄昏", "夕阳", "日落", "琥珀", "warm", "sunset", "amber"], // 命中暖色提示词时优先返回落日暮丝资产
  AURORA: ["极光", "森林", "青", "绿", "aurora", "forest", "emerald"], // 命中极光森林提示词时优先返回极光峡湾资产
  BRIGHT: ["雾", "雪", "清晨", "薄雾", "mist", "snow", "dawn"], // 命中薄雾清晨提示词时优先返回北欧晨雾资产
} as const;

/** Mock 背景图资产默认焦点坐标与渐晕强度参数。 */
export const MOCK_BACKDROP_DEFAULTS = {
  FOCAL_CENTER_PCT: 50, // 默认居中焦点百分比坐标
  VIGNETTE_STRENGTH: 0.65, // 默认方向性暗角渐晕强度
} as const;

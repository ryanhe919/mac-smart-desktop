// 定义 Rust 插件安全审查浮层、可视化参数 Inspector、刷新周期预设与源码高亮常量。

/** 插件刷新频率分段胶囊单条选项结构。 */
export interface PluginIntervalPreset {
  readonly label: string;
  readonly ms: number;
}

/** 系统强制安全护栏单条只读展示项结构。 */
export interface PluginGuardrailItem {
  readonly key: string;
  readonly label: string;
}

/** 插件参数设置与安全审查浮层的尺寸、热区、防抖与文案常量集合。 */
export const PLUGIN_INSPECTOR_CONSTANTS = {
  INSPECTOR_WIDTH_PX: 280, // S 尺寸或超 4 项参数时侧边 Floating Inspector 浮层宽度像素值
  INSPECTOR_MAX_HEIGHT_PX: 440, // 侧边 Inspector 浮层最大高度像素上限
  REVIEW_WIDTH_PX: 340, // 侧边安全审查 Popover 宽度像素值
  REVIEW_MAX_HEIGHT_PX: 480, // 侧边安全审查 Popover 最大高度像素上限
  POPOVER_CORNER_RADIUS_PX: 18, // 侧边浮层同步原生玻璃背板的圆角像素值
  ANCHOR_GAP_PX: 12, // 侧边浮层距目标卡片边缘的防遮挡安全间距像素值
  VIEWPORT_MARGIN_PX: 16, // 侧边浮层距视口四边保留的最小安全边距像素值
  INSPECTOR_HIT_ID: "sd-plugin-inspector", // 侧边插件参数浮层稳定热区标识
  REVIEW_HIT_ID: "sd-plugin-review", // 侧边安全审查浮层稳定热区标识
  INSPECTOR_SCRIM_HIT_ID: "sd-plugin-inspector-scrim", // 侧边插件参数浮层外部透明捕获背板热区标识
  REVIEW_SCRIM_HIT_ID: "sd-plugin-review-scrim", // 侧边安全审查浮层外部透明捕获背板热区标识
  SCRIM_CORNER_RADIUS_PX: 0, // 点击外部透明捕获背板圆角像素值
  SCRIM_GLASS_STYLE: "none", // 点击外部透明捕获背板不绑定原生玻璃样式
  SCRIM_ARIA_LABEL: "点击空白关闭插件浮层", // 侧边插件浮层外部透明捕获背板无障碍标签
  EXIT_DURATION_MS: 120, // 侧边插件浮层对称退场动效时长毫秒数
  GLASS_STYLE: "regular", // 侧边浮层挂载的原生液态玻璃风格
  CONFIG_DEBOUNCE_MS: 300, // 插件参数修改后触发 plugin.updateConfig 热更新的防抖毫秒数
  CARD_FLIP_TOTAL_MS: 360, // M6 卡片正反面 3D Fluid Flip 总时长毫秒数
  CARD_FLIP_HALF_MS: 180, // M6 卡片翻转中点切换背面 DOM 的半程毫秒数
  CARD_FLIP_REDUCED_MS: 120, // 减弱动效模式下正反面纯透明度淡切时长毫秒数
  CARD_BACK_MAX_FIELDS: 4, // 允许直接翻转至 M/L 卡片背面展示的最大参数项数阈值
  CARD_BACK_MIN_GRID_W: 4, // 支持 M6 原地翻转至背面调参的最小卡片网格宽度
  CARD_BACK_MIN_GRID_H: 2, // 支持 M6 原地翻转至背面调参的最小卡片网格高度
  LOG_FETCH_LIMIT: 30, // 底栏展开日志时默认拉取的最近轮转日志行数
  INSPECTOR_TITLE: "插件参数设置", // 参数面板顶栏主标题文案
  REVIEW_TITLE: "安全审查与授权", // 安全审查浮层顶栏主标题文案
  BACK_TO_FRONT_LABEL: "返回正面", // 卡片背面顶栏翻转回正面按钮文案
  CLOSE_ARIA_LABEL: "关闭插件浮层", // 侧边浮层关闭按钮无障碍标签
  INTERVAL_LABEL: "采样频率", // 刷新频率分段胶囊控件标题文案
  NO_CONFIG_FIELDS_TEXT: "该插件暂无额外可调参数，可调整采样频率或查看运行日志。", // configSchema 为空时的友好说明
  SAVING_STATUS_TEXT: "同步中…", // 参数热更新请求进行中的状态提示
  SAVED_STATUS_TEXT: "已热生效", // 参数热更新完成后的状态提示
  LOGS_TOGGLE_SHOW: "运行日志", // 底栏展开最近日志按钮文案
  LOGS_TOGGLE_HIDE: "收起日志", // 底栏收起日志按钮文案
  LOGS_EMPTY_TEXT: "暂无运行日志记录。", // 拉取结果为空时的占位文案
  LOGS_LOADING_TEXT: "正在读取日志…", // 拉取日志请求进行中的占位文案
  ROLLBACK_BUTTON_LABEL: "回滚上一版本", // 底栏与审查卡快照回滚按钮文案
  ROLLBACK_SUCCESS_TOAST: "已回滚至上一个已批准插件快照", // 回滚成功后的轻提示文案
  ALLOW_COLUMN_TITLE: "本插件申请的权限", // 双栏能力矩阵左栏标题文案
  GUARDRAIL_COLUMN_TITLE: "系统强制安全护栏", // 双栏能力矩阵右栏标题文案
  COMMANDS_SECTION_LABEL: "声明双向指令", // 插件双向命令白名单标签文案
  PATHS_SECTION_LABEL: "声明可读路径", // 插件声明只读路径完整展示标题文案
  SOURCE_SHOW_LABEL: "查看 Rust 源码", // 折叠态展开源码按钮文案
  SOURCE_HIDE_LABEL: "收起源码", // 展开态收起源码按钮文案
  PREVIEW_BANNER_TEXT: "模拟预览 · 待授权运行", // Mock 预览态顶部 28px 琥珀浮带提示文案
  REVIEW_AND_ENABLE_LABEL: "审查并启用", // Mock 预览浮带打开审查浮层的主按钮文案
  APPROVE_RUN_LABEL: "批准并运行", // 安全审查浮层底栏批准主按钮文案
  KEEP_PREVIEW_LABEL: "保持预览", // 安全审查浮层底栏保持预览次按钮文案
  REJECT_REMOVE_LABEL: "拒绝并移除", // 安全审查浮层底栏移除危险按钮文案
  AI_FIX_BUTTON_LABEL: "AI 一键诊断修复", // 异常态卡片呼出对话助手自动修复的主按钮文案
  ERROR_LOGS_SHOW_LABEL: "展开完整日志", // 异常态折叠日志展开按钮文案
  ERROR_LOGS_HIDE_LABEL: "收起完整日志", // 异常态折叠日志收起按钮文案
  STATUS_RUNNING_LABEL: "运行中", // 底栏运行态状态文案
  STATUS_PENDING_LABEL: "待授权", // 底栏待授权态状态文案
  STATUS_STOPPED_LABEL: "已停用", // 底栏停用态状态文案
  STATUS_ERROR_LABEL: "异常", // 底栏异常态状态文案
  ENGINE_WASM_LABEL: "WASM 沙箱", // WASI 进程内硬沙箱执行引擎微标文案
  ENGINE_NATIVE_LABEL: "原生进程", // 原生 Mach-O 子进程执行引擎微标文案
  MS_PER_SECOND: 1000, // 插件采样频率毫秒换算秒的进制基数
  MS_PER_MINUTE: 60_000, // 插件采样频率毫秒换算分钟的进制基数
  SECOND_UNIT_SUFFIX: "s", // 插件采样频率秒级展示单位后缀
  MINUTE_UNIT_SUFFIX: "m", // 插件采样频率分钟级展示单位后缀
  MUTATING_COMMAND_TAG: " · 写操作", // 双向插件命令具有副作用时附加在胶囊末尾的标注后缀
  AI_FIX_ERROR_MAX_LENGTH: 260, // AI 一键诊断修复预填提示中摘录错误上下文的最大字符数
  AI_FIX_PROMPT_PREFIX: "请诊断并修复 Rust 插件「", // AI 一键诊断修复预填指令的插件名称前缀
  AI_FIX_PROMPT_ID_SEP: "」(pluginId: ", // AI 一键诊断修复预填指令的插件编号前缀分隔符
  AI_FIX_PROMPT_STATUS_SEP: ", 状态: ", // AI 一键诊断修复预填指令的运行状态前缀分隔符
  AI_FIX_PROMPT_ERROR_SEP: ") 的报错并重新编译运行。错误上下文：", // AI 一键诊断修复预填指令的错误上下文衔接后缀
} as const;

/** 插件参数面板提供的四档标准采样频率分段胶囊预设列表。 */
export const PLUGIN_INTERVAL_PRESETS: readonly PluginIntervalPreset[] = [
  { label: "1s", ms: 1000 },
  { label: "5s", ms: 5000 },
  { label: "30s", ms: 30_000 },
  { label: "5m", ms: 300_000 },
] as const; // 对齐规范的 1s / 5s / 30s / 5m 刷新频率分段胶囊

/** 系统静态审计与运行时强制封堵的四项安全护栏只读列表。 */
export const PLUGIN_SECURITY_GUARDRAILS: readonly PluginGuardrailItem[] = [
  { key: "no-internet", label: "禁止外部联网" },
  { key: "no-fs-write", label: "禁止写删文件" },
  { key: "no-privilege", label: "禁止提权" },
  { key: "circuit-breaker", label: "异常熔断" },
] as const; // 双栏能力矩阵右栏固定展示的 4 项系统强制安全护栏

/** WASM 沙箱执行引擎专属的四项 WASI 能力硬隔离安全护栏只读列表。 */
export const PLUGIN_WASM_SECURITY_GUARDRAILS: readonly PluginGuardrailItem[] = [
  { key: "wasi-capability-sandbox", label: "WASI 能力硬沙箱（零网络/零子进程）" },
  { key: "wasm-memory-limit", label: "内存硬上限 32 MB" },
  { key: "wasm-fuel-limit", label: "Fuel 步数限流防死循环" },
  { key: "wasm-readonly-dirs", label: "仅访问声明只读目录" },
] as const; // WASM 沙箱插件在双栏能力矩阵右栏展示的 4 项 WASI 硬隔离护栏

/** 点击权限胶囊时用于联动高亮并定位 Rust 源码敏感调用行的关键词映射表。 */
export const PLUGIN_PERM_SOURCE_KEYWORDS: Readonly<Record<string, readonly string[]>> = {
  metrics: ["sysctl", "vm_stat", "cpu", "memory", "battery", "temp", "SystemTime", "println!"], // 系统指标采集相关调用关键字
  subprocess: ["Command", "std::process", "spawn", "output"], // 子进程派生相关调用关键字
  localhost: ["TcpStream", "127.0.0.1", "localhost", "::1", "std::net"], // 本地回环网络相关调用关键字
  fs: ["std::fs", "File::open", "read_to_string", "read_dir", "Path"], // 只读文件系统访问相关调用关键字
  minimal: ["fn main", "println!"], // 最小权限默认聚焦主入口行关键字
} as const;

/** 无聚焦权限时自动高亮源码中全部敏感系统调用行的通用关键字集合。 */
export const PLUGIN_SENSITIVE_SOURCE_KEYWORDS: readonly string[] = [
  "Command",
  "std::process",
  "TcpStream",
  "std::net",
  "std::fs",
  "File::open",
  "read_to_string",
  "127.0.0.1",
  "localhost",
] as const; // 源码审阅区默认标注敏感系统调用的关键字集合

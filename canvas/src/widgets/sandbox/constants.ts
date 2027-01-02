// 定义隔离沙箱微组件宿主使用的 CSP 策略、通信消息类型、只读信号白名单与兜底主题常量。
import type { PluginSignalsMap, SignalTopic, ThemeState } from "@bridge/types";

/** 沙箱微组件隔离属性、严苛 CSP、错误文案与宿主样式常量集合。 */
export const SANDBOX_CONSTANTS = {
  STRICT_CSP:
    "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:; connect-src 'none';", // 零网络且零同源权限的沙箱 iframe 内容安全策略
  SANDBOX_ATTR: "allow-scripts", // 严格限定仅授予脚本执行权限的 iframe sandbox 属性值
  CHANNEL_TOKEN_PREFIX: "sd-sb-", // 单个沙箱实例 postMessage 信道令牌前缀
  POST_MESSAGE_TARGET_ORIGIN: "*", // 无同源权限沙箱 iframe 的 postMessage 目标源通配符
  LOG_SCOPE: "widgets.sandbox", // 沙箱宿主边界校验与安全审计日志作用域标识
  RUNTIME_ERROR_LOG_SCOPE: "sandbox", // 沙箱微组件运行期脚本崩溃上报至原生日志的作用域标识
  FRAME_CLASS: "sd-sandbox-frame", // 正常交互态沙箱 iframe 透明铺满样式类名
  FRAME_EDITING_CLASS: "sd-sandbox-frame sd-sandbox-frame--editing", // 编辑态或拖拽缩放期间禁用指针事件的沙箱 iframe 样式类名
  ERROR_CODE_CAPABILITY_DENIED: "CAPABILITY_DENIED", // 未声明订阅、存储或动作能力时的领域错误码
  ERROR_CODE_ACTION_FORBIDDEN: "ACTION_FORBIDDEN", // 调用非法或伪造非白名单动作时的领域错误码
  ERROR_CODE_INVALID_PARAMS: "INVALID_PARAMS", // 沙箱消息载荷不符合契约时的领域错误码
  ERROR_CODE_PLUGIN_COMMAND_TIMEOUT: "PLUGIN_COMMAND_TIMEOUT", // 沙箱调用插件命令客户端超时兜底错误码
  ERROR_CODE_PLUGIN_COMMAND_FAILED: "PLUGIN_COMMAND_FAILED", // 沙箱调用插件命令执行失败的兜底错误码
  ERROR_MSG_SUBSCRIBE_DENIED: "沙箱组件未声明该只读信号主题的订阅权限", // 越权订阅信号主题时的错误提示
  ERROR_MSG_INVALID_TOPIC: "沙箱订阅请求的信号主题不在只读白名单内", // 订阅非法主题时的错误提示
  ERROR_MSG_STORAGE_DENIED: "沙箱组件未声明私有状态存储权限", // 越权写入私有状态时的错误提示
  ERROR_MSG_STORAGE_INVALID: "沙箱私有存储载荷必须为普通对象", // 写入非对象存储载荷时的错误提示
  ERROR_MSG_ACTION_FORBIDDEN: "动作未通过白名单安全契约校验，已拒绝执行", // 伪造或非法安全动作被拦截时的错误提示
  ERROR_MSG_ACTION_DENIED: "沙箱组件未声明该安全动作的调用权限", // 越权调用未声明安全动作时的错误提示
  ERROR_MSG_PLUGIN_COMMAND_DENIED: "沙箱组件未声明该 Rust 插件命令的调用权限", // 越权调用未声明插件命令时的错误提示
  ERROR_MSG_PLUGIN_COMMAND_INVALID: "沙箱插件命令名称或参数未通过契约校验", // 非法插件命令名或非对象参数时的错误提示
  ERROR_MSG_PLUGIN_COMMAND_UNAVAILABLE: "当前宿主未启用双向插件命令通道", // 宿主未注入插件命令回调时的兜底提示
  ERROR_MSG_PLUGIN_COMMAND_TIMEOUT: "Rust 插件命令执行超时", // 客户端超时兜底触发时的错误提示
  PLUGIN_INVOKE_DEFAULT_TIMEOUT_MS: 10_000, // 沙箱调用插件命令的客户端默认超时毫秒数
  PLUGIN_INVOKE_MIN_TIMEOUT_MS: 500, // 沙箱调用插件命令允许的最小超时毫秒数
  PLUGIN_INVOKE_MAX_TIMEOUT_MS: 30_000, // 沙箱调用插件命令允许的最大超时毫秒数
  PLUGIN_CALL_ID_PREFIX: "sd-pc-", // 沙箱双向插件命令请求关联标识前缀
  POINTER_THROTTLE_MS: 33, // M1 沙箱内部指针坐标向宿主透传的 30fps 节流毫秒间隔
  FALLBACK_TOKEN_RADIX: 36, // 无 crypto.randomUUID 环境生成回退随机令牌的进制基数
  FALLBACK_TOKEN_SLICE_START: 2, // 截取回退随机小数字符串的起始偏移量
  DOCUMENT_SHELL_DETECT_PATTERN: /<!doctype|<html\b|<head\b|<body\b/i, // 检测 AI 沙箱片段是否误含完整 HTML 文档壳的正则
  DOCTYPE_STRIP_PATTERN: /<!doctype[^>]*>/gi, // 剥离冗余 DOCTYPE 声明的正则
  HEAD_BLOCK_PATTERN: /<head\b[^>]*>([\s\S]*?)<\/head>/gi, // 提取并剥离冗余 head 文档块的正则
  BODY_BLOCK_PATTERN: /<body\b[^>]*>([\s\S]*?)<\/body>/i, // 提取冗余 body 壳内部业务主体的正则
  STYLE_TAG_PATTERN: /<style\b[^>]*>([\s\S]*?)<\/style>/gi, // 提取文档壳内联 style 标签样式内容的正则
  SCRIPT_TAG_PATTERN: /<script\b[^>]*>[\s\S]*?<\/script>/gi, // 提取文档壳尾部游离 script 标签的正则
  HTML_COMMENT_PATTERN: /<!--[\s\S]*?-->/g, // 剥离沙箱 HTML 注释避免注释内标签或标题触发误判
  SHELL_TAG_STRIP_PATTERN: /<\/?(?:html|head|body)\b[^>]*>/gi, // 剥离残留 html、head 与 body 开闭标签的正则
  EMBEDDED_HEADING_PATTERN: /<(?:h[1-3]|header)\b/i, // 检测沙箱片段是否包含标题或语义头部标签的正则
  EMBEDDED_TITLE_CLASS_PATTERN:
    /\bclass\s*=\s*["'][^"']*\b(?:sd-sandbox-title|sd-widget-title|sd-w-header|sd-w-title)\b/i, // 检测沙箱片段是否标注标题语义类名或标准脚手架顶栏类名的正则
  HTML_TAG_STRIP_PATTERN: /<[^>]+>/g, // 剥离 HTML 标签以提取沙箱可见文本的正则
  WHITESPACE_COLLAPSE_PATTERN: /\s+/g, // 折叠连续空白字符以便稳定比对标题文本的正则
  TITLE_PREFIX_SEPARATOR_PATTERN: /[·\-—–(:（：]/, // 提取精简内嵌标题前缀的常见分隔符正则
  HTML_ENTITY_PATTERN: /&(?:amp|lt|gt|quot|#39);/gi, // 匹配常见转义 HTML 实体字符的正则
  ASCII_ONLY_PATTERN: /^[ -~]+$/, // 判断规范化候选题头是否仅含可打印 ASCII 字符的正则
  ASCII_WORD_START_PATTERN: /^[a-z0-9_]/i, // 判断纯 ASCII 候选题头是否以单词字符开头的正则
  ASCII_WORD_END_PATTERN: /[a-z0-9_]$/i, // 判断纯 ASCII 候选题头是否以单词字符结尾的正则
  REGEX_META_CHAR_PATTERN: /[.*+?^${}()|[\]\\]/g, // 转义正则特殊元字符以安全构造词边界匹配模式的正则
  WORD_BOUNDARY_TOKEN: "\\b", // 纯 ASCII 候选题头词边界正则锚点
  MIN_TITLE_MATCH_LENGTH: 2, // 完整标题文本去重比对所需的最小有效字符数
  MIN_ASCII_PREFIX_LENGTH: 4, // 纯 ASCII 标题前缀回退匹配所需的最小字符数
  MIN_NON_ASCII_PREFIX_LENGTH: 3, // 含非 ASCII 字符标题前缀回退匹配所需的最小字符数
  TITLE_HEADER_ZONE_MAX_OFFSET: 72, // 可见正文开头头部区域标题匹配允许的最大起始字符偏移量
  HEALTH_MAX_ERROR_LENGTH: 200, // 沙箱运行期首条错误信息上报截断字符上限
  HEALTH_PROBE_DELAY_MS: 250, // 沙箱挂载后执行首轮空白与溢出健康自检的延迟毫秒数
  HEALTH_OVERFLOW_TOLERANCE_PX: 8, // 判定沙箱视口发生内容溢出的像素容差阈值
  WIDGET_ROOT_SELECTOR: ".sd-widget-root", // 沙箱全高弹性布局根容器辅助类选择器
  ACCENT_INK_DARK: "#0F172A", // 浅色强调色主按钮上保障高对比度的深色前景墨色
  ACCENT_INK_LIGHT: "#FFFFFF", // 深色强调色主按钮上保障高对比度的纯白前景墨色
  ACCENT_INK_LUMINANCE_THRESHOLD: 0.2, // 沙箱主按钮依据强调色相对亮度切换深浅墨色的分界阈值
  ACCENT_INK_CSS_VAR: "--sd-rt-accent-ink", // 沙箱局部运行时注入的主按钮高对比度前景变量名
  SANDBOX_HOST_WRAPPER_CLASS: "relative h-full w-full", // 沙箱宿主薄容器外包层样式类名
  HEALTH_ACTIVE_ATTR_VALUE: "true", // 沙箱宿主 DOM 健康观测属性激活值
  HEX_COLOR_PATTERN: /^#[0-9A-Fa-f]{6}$/, // 六位十六进制强调色校验正则
  GLASS_CARD_SELECTOR: ".sd-glass-card", // 用于将沙箱指针相对坐标对齐至外层玻璃卡片坐标系的祖先选择器
  FALLBACK_ERROR_TITLE: "组件渲染异常", // 沙箱微组件发生运行期脚本异常时的降级主标题
  FALLBACK_BLANK_TITLE: "组件内容为空", // 沙箱微组件探测为空白渲染时的降级主标题
  FALLBACK_AI_FIX_LABEL: "AI 修复", // 沙箱降级浮层呼出 AI 助手修复组件的主按钮文案
  FALLBACK_DETAILS_SHOW_LABEL: "查看详情", // 沙箱降级浮层展开运行期错误摘要的按钮文案
  FALLBACK_DETAILS_HIDE_LABEL: "收起详情", // 沙箱降级浮层收起运行期错误摘要的按钮文案
  FALLBACK_BLANK_DETAIL: "未检测到可渲染内容，可点击「AI 修复」由助手诊断并重建组件。", // 沙箱空白态默认诊断详情说明
  ESCAPE_KEY: "Escape", // 沙箱内按键透传与宿主合成键盘事件使用的 Escape 键名
  IME_COMPOSING_KEY_CODE: 229, // 输入法组合态按键码，防止组合输入期间误透传 Escape
  SELECT_TAG_NAME: "SELECT", // 原生下拉选择框标签名，用于保留沙箱内下拉框自身的 Escape 退出行为
  KEYDOWN_EVENT_TYPE: "keydown", // 宿主接续沙箱 Escape 透传时派发的键盘按下事件类型
} as const;

/** 常见 HTML 实体解码到原始文本字符的映射表。 */
export const HTML_ENTITY_DECODE_MAP: Readonly<Record<string, string>> = {
  "&amp;": "&", // 解码和号实体
  "&lt;": "<", // 解码小于号实体
  "&gt;": ">", // 解码大于号实体
  "&quot;": '"', // 解码双引号实体
  "&#39;": "'", // 解码单引号实体
} as const;

/** 宿主画布与沙箱 iframe 双向 postMessage 通信消息类型常量表。 */
export const SANDBOX_MESSAGE_TYPES = {
  SUBSCRIBE: "sd:subscribe", // 沙箱向宿主请求订阅单个只读本地信号主题
  UNSUBSCRIBE: "sd:unsubscribe", // 沙箱向宿主请求取消订阅指定只读信号主题
  SIGNAL: "sd:signal", // 宿主向沙箱推送已授权主题的最新只读信号数据
  STORAGE_SET: "sd:storage:set", // 沙箱向宿主提交组件私有状态局部更新补丁
  STORAGE_SYNC: "sd:storage:sync", // 宿主向沙箱同步当前组件的权威持久化私有状态
  ACTION: "sd:action", // 沙箱向宿主请求执行白名单原生安全动作
  THEME: "sd:theme", // 宿主向沙箱实时推送 Apple Liquid Glass 变量与外观状态
  ERROR: "sd:error", // 宿主向沙箱返回能力越权或参数非法诊断错误
  HEALTH: "sd:sandbox:health", // 沙箱向宿主上报运行期脚本异常、空白渲染与布局溢出健康遥测
  PLUGIN_INVOKE: "sd:plugin:invoke", // 沙箱向宿主发起受控双向 Rust 插件命令调用
  PLUGIN_RESULT: "sd:plugin:result", // 宿主向沙箱回传双向插件命令执行结果或拒绝错误
  PLUGIN_CONFIG: "sd:plugin:config", // 宿主向沙箱实时推送热更新后的插件配置对象
  POINTER: "sd:pointer", // 沙箱以 30fps 节流向宿主透传相对指针坐标以接续 M1 追光与 M2 微倾
  CONTEXT_MENU: "sd:contextmenu", // 沙箱拦截右键菜单并向宿主上报 iframe 局部坐标以打开统一上下文菜单
  ESCAPE: "sd:escape", // 沙箱在聚焦态响应 Escape 按键并向宿主透传以复用九级退出链
} as const;

/** 沙箱微组件允许按能力白名单订阅的只读本地信号主题列表。 */
export const SANDBOX_READONLY_TOPICS: readonly SignalTopic[] = [
  "projects.recent",
  "ports.listening",
  "context.brief",
  "inbox.recent",
  "chrome.recent",
  "system.time",
] as const; // 与 capabilities.schema.json 严格一致的 6 项只读信号主题集合

/** 宿主未显式传入主题时用于初始化沙箱变量注入的默认暗色主题状态。 */
export const DEFAULT_SANDBOX_THEME: ThemeState = {
  appearance: "dark",
  accentColor: "#409CFF",
  wallpaperTone: "dark",
  wallpaperLuminance: 0.22,
  reducedTransparency: false,
  reducedMotion: false,
}; // 独立挂载沙箱宿主时的默认暗色 Apple Liquid Glass 主题兜底配置

/** 未传入插件实时信号映射时沙箱宿主使用的共享空映射引用。 */
export const EMPTY_SANDBOX_PLUGIN_SIGNALS: PluginSignalsMap = {} as const; // 保持独立渲染沙箱测试或无插件场景的稳定引用

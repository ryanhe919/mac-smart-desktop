// 定义 Native 与 Web 桥接通信通道、RPC 方法、事件主题与日志缓冲常量。

/** Bridge 通道标识、超时阈值与日志缓冲核心常量集合。 */
export const BRIDGE_CONSTANTS = {
  NATIVE_MESSAGE_HANDLER_NAME: "smartDesktop", // WKWebView 原生脚本消息处理器通道名称
  GLOBAL_BRIDGE_RECEIVER_KEY: "__SD_BRIDGE__", // 原生向 Web 推送封包的全局回调对象键名
  RPC_TIMEOUT_MS: 10_000, // 高频 Native RPC 请求默认快速超时毫秒数
  PROMPT_RPC_TIMEOUT_MS: 240_000, // 对齐 AI 沙箱长生成、双 CLI 故障降级与双轮可视化审校总预算的 RPC 专用长超时毫秒数
  REQUEST_ID_PREFIX: "sd-req-", // RPC 请求关联标识符递增前缀
  LOGGER_MAX_ENTRIES: 200, // 前端结构化日志环形缓冲区最大保留条数
  LOGGER_EVENT_NAME: "smartdesktop:log", // 结构化日志派发至窗口的自定义事件名
  MOCK_ACTION_EVENT_NAME: "smartdesktop:mock-action", // Mock 模式执行安全动作时派发给 E2E 测试的窗口事件名
  GLOBAL_MOCK_CONTROLS_KEY: "__SD_MOCK_BRIDGE__", // 浏览器 Mock 模式暴露给自动化测试的控制接口键名
  LOGGER_SCOPE_NATIVE: "bridge.native", // 原生桥接通道日志作用域标识
  LOGGER_SCOPE_MOCK: "bridge.mock", // 浏览器调试桩桥接日志作用域标识
  LOGGER_SCOPE_VALIDATOR: "bridge.validator", // 入站协议边界校验日志作用域标识
  HEX_COLOR_PATTERN: /^#[0-9A-Fa-f]{6}$/, // 6 位十六进制 sRGB 颜色校验正则
  HTTP_URL_PATTERN: /^https?:\/\/.+/, // 允许在浏览器打开的 HTTP 或 HTTPS 地址校验正则
  SHA256_HEX_PATTERN: /^[a-f0-9]{64}$/, // 沙箱微组件内容 SHA-256 64 位小写十六进制哈希校验正则
  SANDBOX_BUNDLE_VERSION: 1, // 沙箱微组件元数据契约版本号
  SANDBOX_CSP_PROFILE: "strict_no_network", // 沙箱微组件零网络 CSP 配置档案名称
  MAX_ID_LENGTH: 128, // 协议标识符最大字符长度上限
  MAX_PROMPT_LENGTH: 1000, // 用户提交自然语言小组件需求的最大字符长度上限
  MAX_CORNER_RADIUS_PX: 9999, // 热区圆角值最大允许像素上限
  MAX_URL_LENGTH: 2048, // 安全动作 URL 参数最大字符长度上限
  MAX_COPY_TEXT_LENGTH: 16384, // 剪贴板写入动作文本最大字符长度上限
  MAX_MOCK_ACTION_HISTORY: 100, // Mock 模式最多保留的安全动作历史记录条数
  SIZE_S_GRID_W: 2, // 小尺寸预设对应的网格宽度单元数
  SIZE_S_GRID_H: 2, // 小尺寸预设对应的网格高度单元数
  SIZE_M_GRID_W: 4, // 中尺寸预设对应的网格宽度单元数
  SIZE_M_GRID_H: 2, // 中尺寸预设对应的网格高度单元数
  SIZE_L_GRID_W: 4, // 大尺寸预设对应的网格宽度单元数
  SIZE_L_GRID_H: 3, // 大尺寸预设对应的网格高度单元数
  MOCK_PROMPT_WIDGET_ID_PREFIX: "w-prompt-", // Mock 生成用户需求小组件的递增标识符前缀
  MOCK_PROMPT_REQUEST_ID_PREFIX: "plan-mock-", // Mock 规划状态事件的请求关联标识符前缀
  MOCK_PROMPT_MAX_TITLE_LENGTH: 18, // Mock 根据自然语言需求推导小组件标题的最大字符数
  MOCK_PROMPT_DEFAULT_PRIORITY: 0.92, // Mock 新建用户需求小组件的初始高优先级评分
  MOCK_PROMPT_COUNTDOWN_OFFSET_MS: 604_800_000, // Mock 倒计时沙箱组件默认目标时间偏移（7 天毫秒数）
  MOCK_PLANNER_THINKING_MSG: "正在理解需求并规划组件…", // Mock 发射 thinking 规划状态时的提示文案
  MOCK_PLANNER_GENERATING_MSG: "正在生成 Apple Liquid Glass 小组件…", // Mock 发射 generating 规划状态时的提示文案
  LAYOUT_PLAN_WIDGET_ID: "layout-plan", // 整桌 AI 布局美化结果使用的稳定哨兵组件标识
  MOCK_LAYOUT_THINKING_MSG: "正在构思 4-4-4 Bento 版式…", // Mock 布局美化 Stage 1 构思版式提示文案
  MOCK_LAYOUT_VERIFYING_MSG: "正在离屏渲染并执行可视化美学审校…", // Mock 布局美化 Stage 2 离屏审校提示文案
  MOCK_LAYOUT_REFINING_MSG: "正在精修轨道对齐与黄金比例（第 2/2 轮）…", // Mock 布局美化 Stage 3 自动精修提示文案
  MOCK_LAYOUT_READY_MSG: "布局已通过可视化验证（评分 94/100）", // Mock 布局美化 Stage 4 验证通过评分提示文案
  MOCK_BENTO_LEFT_RAIL_X: 0, // 4-4-4 黄金 Bento 左轨标准起始列索引
  MOCK_BENTO_RIGHT_RAIL_X: 8, // 4-4-4 黄金 Bento 右轨标准起始列索引
  MOCK_BENTO_RIGHT_HALF_X: 10, // 4-4-4 黄金 Bento 右轨右半方砖起始列索引
} as const;

/** Bridge 通信封包类型常量表。 */
export const BRIDGE_ENVELOPE_KINDS = {
  REQUEST: "request", // Web 向 Native 发起的 RPC 请求封包类型
  RESPONSE: "response", // Native 返回的 RPC 响应封包类型
  EVENT: "event", // Native 主动推送的事件封包类型
} as const;

/** Web 调用 Native 的全部标准 RPC 方法名常量表。 */
export const BRIDGE_METHODS = {
  CANVAS_READY: "canvas.ready", // 画布初始化完成并拉取全量状态快照
  CANVAS_UPDATE_HIT_REGIONS: "canvas.updateHitRegions", // 同步画布交互热区与拖拽状态
  CANVAS_DISMISS_HUD: "canvas.dismissHUD", // 请求退出 HUD 态回归桌面层
  WIDGET_SUBMIT_PROMPT: "widget.submitPrompt", // 提交用户自然语言新建或微调组件请求
  WIDGET_UPDATE_PLACEMENT: "widget.updatePlacement", // 提交组件网格坐标与锁定状态变更
  WIDGET_SET_LOCKED: "widget.setLocked", // 切换指定小组件的锁定状态
  WIDGET_UPDATE_STATE: "widget.updateState", // 回写指定小组件的私有持久化 JSON 状态
  WIDGET_ARCHIVE: "widget.archive", // 将指定小组件收纳至历史抽屉
  WIDGET_RESTORE: "widget.restore", // 从历史抽屉恢复指定小组件至桌面
  WIDGET_DELETE: "widget.delete", // 永久删除指定小组件
  SIGNAL_REFRESH: "signal.refresh", // 手动触发指定或全部本地信号采集刷新
  ACTION_INVOKE: "action.invoke", // 触发受控白名单原生安全动作
} as const;

/** Native 推送至 Web 的全部标准事件主题名常量表。 */
export const BRIDGE_EVENT_TOPICS = {
  STATE_SNAPSHOT: "state.snapshot", // 全量桌面状态快照事件主题
  SIGNAL_UPDATED: "signal.updated", // 单个本地数据源增量更新事件主题
  PLANNER_STATUS: "planner.status", // 自动规划与生成进度状态事件主题
  WINDOW_MODE_CHANGED: "window.modeChanged", // 窗口桌面态与 HUD 态切换事件主题
  THEME_UPDATED: "theme.updated", // 系统外观、壁纸感知与无障碍状态事件主题
} as const;

/** 跨端共享的机器可读领域错误码白名单列表。 */
export const BRIDGE_ERROR_CODES = [
  "INVALID_PARAMS",
  "UNKNOWN_METHOD",
  "WIDGET_NOT_FOUND",
  "WIDGET_LOCKED",
  "LAYOUT_NO_SPACE",
  "CAPABILITY_DENIED",
  "ACTION_FORBIDDEN",
  "ACTION_FAILED",
  "LLM_UNAVAILABLE",
  "LLM_INVALID_OUTPUT",
  "INTERNAL_ERROR",
] as const; // 与 bridge-envelope.schema.json 对齐的全部错误码集合

/** 只读本地信号主题白名单列表。 */
export const SIGNAL_TOPICS = [
  "projects.recent",
  "ports.listening",
  "context.brief",
  "inbox.recent",
  "chrome.recent",
  "system.time",
] as const; // 与 capabilities.schema.json 对齐的全部信号主题集合

/** 合法窗口双态枚举值列表。 */
export const WINDOW_MODES = ["desktop", "hud"] as const; // 与 events.schema.json 对齐的窗口模式值集合

/** 合法系统外观枚举值列表。 */
export const APPEARANCES = ["dark", "light"] as const; // 与 theme-tokens.schema.json 对齐的外观值集合

/** 合法壁纸色调枚举值列表。 */
export const WALLPAPER_TONES = ["dark", "light", "vibrant"] as const; // 与 theme-tokens.schema.json 对齐的壁纸色调值集合

/** 合法规划器状态枚举值列表。 */
export const PLANNER_STATES = ["idle", "thinking", "generating", "ready", "error"] as const; // 与 events.schema.json 对齐的规划器状态值集合

/** 合法原生玻璃背板风格枚举值列表。 */
export const HIT_REGION_GLASS_STYLES = ["clear", "regular", "none"] as const; // 与 methods.schema.json 对齐的热区原生玻璃样式集合

/** Bridge 诊断与异常提示文案常量集合。 */
export const BRIDGE_ERROR_MESSAGES = {
  TIMEOUT: "原生 Bridge RPC 请求超时", // RPC 超过等待上限未收到响应时的错误说明
  TRANSPORT_UNAVAILABLE: "原生 WKWebView 消息通道不可用", // 缺失原生消息处理器时的错误说明
  INVALID_RESPONSE: "原生 Bridge 响应数据结构未通过契约校验", // 响应结果不合法时的错误说明
  INVALID_ACTION: "安全动作参数未通过白名单契约校验", // 动作载荷不合法时的错误说明
  DISPOSED: "Bridge 客户端已销毁，取消待处理请求", // 客户端释放时中止悬挂请求的说明
  WIDGET_NOT_FOUND: "未找到对应标识的小组件实例", // Mock 模式下目标组件不存在的错误说明
  LAYOUT_NO_SPACE: "当前桌面暂无可用空位，请先整理或收纳部分小组件", // 恢复小组件时桌面网格无非重叠空位的错误说明
  INVALID_PROMPT: "需求描述不能为空且长度不能超过 1000 字符", // 提交空需求或超长需求时的参数校验错误说明
  METHOD_NOT_IMPLEMENTED: "当前 Mock Bridge 尚未实现该 RPC 方法", // 未覆盖方法在 Mock 下的提示文案
  INVALID_FIXTURE: "桌面初始夹具数据未通过 StateSnapshot 契约校验", // 测试夹具与协议不匹配时的错误说明
} as const;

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

/** Mock 决定生成速记便签 Schema 组件的中文关键词集合。 */
export const MOCK_NOTE_KEYWORDS = ["便签", "便利贴", "备忘", "速记", "笔记"] as const; // 命中任意关键词时 Mock 确定性生成 quick_note 组件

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

/** Mock 预览切换外观与壁纸色调时的确定性基准参数。 */
export const MOCK_THEME_DEFAULTS = {
  DARK_ACCENT_COLOR: "#409CFF", // Mock 切换暗色外观时的默认系统强调色
  LIGHT_ACCENT_COLOR: "#0062CC", // Mock 切换亮色外观时的默认系统强调色
  LUMINANCE_DARK: 0.22, // Mock 切换深色壁纸时的默认相对亮度
  LUMINANCE_LIGHT: 0.82, // Mock 切换浅色壁纸时的默认相对亮度
  LUMINANCE_VIBRANT: 0.48, // Mock 切换高彩壁纸时的默认相对亮度
} as const;

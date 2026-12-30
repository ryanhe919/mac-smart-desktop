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
  MIN_GRID_SPAN: 1, // 小组件网格宽高允许的最小单元格跨度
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
  MAX_CALL_ID_LENGTH: 64, // 工具调用关联编号最大字符长度上限
  MAX_ASSISTANT_SUMMARY_LENGTH: 200, // 工具摘要与实时进度消息最大字符长度上限
  MAX_ASSISTANT_REPLY_LENGTH: 2000, // 对话助手单轮自然语言回复最大字符长度上限
  MAX_ASSISTANT_UNDO_REPLY_LENGTH: 240, // 撤销回滚与锁定确认提示文本最大字符长度上限
  MAX_WIDGET_TITLE_LENGTH: 80, // 锁定确认卡中单个小组件标题最大字符长度上限
  MAX_ASSISTANT_STEP_INDEX: 20, // 单轮助手进度事件允许的最大步骤索引上限
  MAX_VISUAL_SCORE: 100, // 可视化美学评分百分制满分上限
  MOCK_ASSISTANT_MAX_CHECKPOINTS: 10, // Mock 对话助手单会话最多保留的可撤销轮次检查点数量
  MOCK_ASSISTANT_TURN_ID_PREFIX: "turn-mock-", // Mock 对话助手轮次标识符递增前缀
  MOCK_ASSISTANT_CALL_ID_PREFIX: "call-mock-", // Mock 对话助手工具调用标识符递增前缀
  MOCK_ASSISTANT_CLOCK_WIDGET_PREFIX: "w-clock-", // Mock 对话助手新建模拟时钟组件标识前缀
  MOCK_ASSISTANT_CLOCK_TITLE: "极简模拟时钟", // Mock 对话助手默认创建的模拟时钟组件标题
  MOCK_ASSISTANT_CREATE_SCORE: 92, // Mock 对话助手新建小组件并通过视觉自检的确定性评分
  MOCK_ASSISTANT_EDIT_SCORE: 93, // Mock 对话助手原地美化或微调小组件的确定性评分
  MOCK_ASSISTANT_LAYOUT_SCORE: 94, // Mock 对话助手整桌 4-4-4 Bento 美化后的确定性评分
  MOCK_ASSISTANT_WALLPAPER_SCORE: 95, // Mock 对话助手生成并替换适配壁纸后的确定性美学评分
  MOCK_ASSISTANT_INSPECT_PASS_SCORE: 91, // Mock 对话助手检查健康覆盖率桌面时的确定性美学评分
  MOCK_ASSISTANT_INSPECT_WARN_SCORE: 78, // Mock 对话助手检查超覆盖率桌面时的确定性美学评分
  MOCK_ASSISTANT_RESIZE_MIN_SPAN: 2, // Mock 助手缩放单个小组件时允许的最小网格跨度
  MOCK_ASSISTANT_RESIZE_DELTA: 1, // Mock 助手单次放大或缩小组件的网格增量单元数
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
  ASSISTANT_SEND_MESSAGE: "assistant.sendMessage", // 向对话式桌面助手发送一轮自然语言消息或确认指令
  ASSISTANT_UNDO_TURN: "assistant.undoTurn", // 撤销对话助手最近或指定轮次的桌面变更检查点
  ASSISTANT_RESET_SESSION: "assistant.resetSession", // 重置对话助手会话上下文、确认态与撤销栈
} as const;

/** Native 推送至 Web 的全部标准事件主题名常量表。 */
export const BRIDGE_EVENT_TOPICS = {
  STATE_SNAPSHOT: "state.snapshot", // 全量桌面状态快照事件主题
  SIGNAL_UPDATED: "signal.updated", // 单个本地数据源增量更新事件主题
  PLANNER_STATUS: "planner.status", // 自动规划与生成进度状态事件主题
  WINDOW_MODE_CHANGED: "window.modeChanged", // 窗口桌面态与 HUD 态切换事件主题
  THEME_UPDATED: "theme.updated", // 系统外观、壁纸感知与无障碍状态事件主题
  ASSISTANT_PROGRESS: "assistant.progress", // 对话式桌面助手执行步骤的实时进度事件主题
  CANVAS_COMMAND: "canvas.command", // 原生菜单栏向画布下发打开抽屉或进入编辑态命令的事件主题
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

/** 原生菜单栏向画布下发的受控界面命令枚举值常量表。 */
export const CANVAS_COMMANDS = {
  OPEN_DRAWER: "open_drawer", // 打开历史收纳抽屉界面命令
  ENTER_EDIT_MODE: "enter_edit_mode", // 切换桌面画布进入自由排布编辑模式命令
} as const;

/** 合法原生画布界面命令枚举白名单列表。 */
export const CANVAS_COMMAND_NAMES = [
  CANVAS_COMMANDS.OPEN_DRAWER,
  CANVAS_COMMANDS.ENTER_EDIT_MODE,
] as const; // 与 events.schema.json 对齐的画布命令闭合枚举集合

/** canvas.command 事件载荷允许的唯一字段键名白名单。 */
export const CANVAS_COMMAND_PAYLOAD_KEYS = ["command"] as const; // 与 CanvasCommandPayload 契约 additionalProperties: false 对齐的键列表

/** 标准原生推送事件封包允许的顶层字段键名白名单。 */
export const BRIDGE_EVENT_ENVELOPE_KEYS = ["kind", "topic", "payload", "ts"] as const; // 与 events.schema.json 顶层 additionalProperties: false 对齐的键列表

/** 合法系统外观枚举值列表。 */
export const APPEARANCES = ["dark", "light"] as const; // 与 theme-tokens.schema.json 对齐的外观值集合

/** 合法壁纸色调枚举值列表。 */
export const WALLPAPER_TONES = ["dark", "light", "vibrant"] as const; // 与 theme-tokens.schema.json 对齐的壁纸色调值集合

/** 合法规划器状态枚举值列表。 */
export const PLANNER_STATES = ["idle", "thinking", "generating", "ready", "error"] as const; // 与 events.schema.json 对齐的规划器状态值集合

/** 合法原生玻璃背板风格枚举值列表。 */
export const HIT_REGION_GLASS_STYLES = ["clear", "regular", "none"] as const; // 与 methods.schema.json 对齐的热区原生玻璃样式集合

/** 对话式桌面助手可调用的 13 个正交原子工具名称白名单列表。 */
export const ASSISTANT_TOOL_NAMES = [
  "list_widgets",
  "get_widget_detail",
  "capture_widget_snapshot",
  "capture_desktop_snapshot",
  "archive_widgets",
  "restore_widgets",
  "delete_widgets",
  "set_widget_lock",
  "move_resize_widgets",
  "arrange_desktop_layout",
  "design_widget",
  "beautify_or_edit_widget",
  "generate_and_apply_wallpaper",
] as const; // 与 events.schema.json 对齐的 13 项桌面助手原子工具集合

/** 对话式桌面助手实时进度事件执行阶段白名单列表。 */
export const ASSISTANT_PROGRESS_PHASES = [
  "thinking",
  "tool_running",
  "tool_done",
  "tool_skipped",
  "tool_error",
  "ready",
  "error",
] as const; // 与 events.schema.json 对齐的 7 态进度阶段集合

/** 对话式桌面助手工具调用终态枚举值列表。 */
export const ASSISTANT_TOOL_CALL_STATUSES = ["completed", "skipped_locked", "failed"] as const; // 与 methods.schema.json 对齐的工具终态集合

/** 涉锁组件二次确认允许的操作类别枚举值列表。 */
export const ASSISTANT_LOCKED_OPERATIONS = [
  "archive",
  "delete",
  "move_resize",
  "arrange_layout",
] as const; // 与 methods.schema.json 对齐的涉锁确认操作集合

/** Bridge 诊断与异常提示文案常量集合。 */
export const BRIDGE_ERROR_MESSAGES = {
  TIMEOUT: "原生 Bridge RPC 请求超时", // RPC 超过等待上限未收到响应时的错误说明
  TRANSPORT_UNAVAILABLE: "原生 WKWebView 消息通道不可用", // 缺失原生消息处理器时的错误说明
  INVALID_RESPONSE: "原生 Bridge 响应数据结构未通过契约校验", // 响应结果不合法时的错误说明
  INVALID_ACTION: "安全动作参数未通过白名单契约校验", // 动作载荷不合法时的错误说明
  DISPOSED: "Bridge 客户端已销毁，取消待处理请求", // 客户端释放时中止悬挂请求的说明
  WIDGET_NOT_FOUND: "未找到对应标识的小组件实例", // Mock 模式下目标组件不存在的错误说明
  INVALID_GRID_PLACEMENT: "组件网格坐标或尺寸超出画布合法边界", // 提交越界或非法网格落位时的参数错误说明
  LAYOUT_NO_SPACE: "当前桌面暂无可用空位，请先整理或收纳部分小组件", // 恢复小组件时桌面网格无非重叠空位的错误说明
  INVALID_PROMPT: "需求描述不能为空且长度不能超过 1000 字符", // 提交空需求或超长需求时的参数校验错误说明
  METHOD_NOT_IMPLEMENTED: "当前 Mock Bridge 尚未实现该 RPC 方法", // 未覆盖方法在 Mock 下的提示文案
  INVALID_FIXTURE: "桌面初始夹具数据未通过 StateSnapshot 契约校验", // 测试夹具与协议不匹配时的错误说明
  INVALID_SESSION_ID: "会话标识不能为空且长度不能超过 128 字符", // 对话助手 sessionId 非法时的参数校验错误说明
  NO_UNDO_CHECKPOINT: "当前会话暂无可撤销的桌面变更记录", // 撤销栈为空或目标轮次不存在时的错误说明
} as const;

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
  EDITING_WIDGET: "正在原地美化并微调目标小组件…", // 原地美化目标小组件时的实时进度文案
  MOVING_WIDGET: "正在调整目标小组件的网格位置与尺寸…", // 移动或缩放单个小组件时的实时进度文案
  LOCKING_WIDGET: "正在更新目标小组件的锁定状态…", // 切换目标小组件锁定状态时的实时进度文案
  RESTORING_WIDGET: "正在从历史抽屉恢复小组件…", // 恢复已归档小组件时的实时进度文案
  GENERATING_WALLPAPER: "正在调用生图模型生成适配壁纸并替换背景…", // 调用 generate_and_apply_wallpaper 时的实时进度文案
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
  DARK_ACCENT_COLOR: "#409CFF", // Mock 切换暗色外观时的默认系统强调色
  LIGHT_ACCENT_COLOR: "#0062CC", // Mock 切换亮色外观时的默认系统强调色
  LUMINANCE_DARK: 0.22, // Mock 切换深色壁纸时的默认相对亮度
  LUMINANCE_DARK_GENERATED: 0.16, // Mock 自动生成深色适配壁纸时的低反光相对亮度
  LUMINANCE_LIGHT: 0.82, // Mock 切换浅色壁纸时的默认相对亮度
  LUMINANCE_LIGHT_GENERATED: 0.78, // Mock 自动生成浅色适配壁纸时的柔和相对亮度
  LUMINANCE_VIBRANT: 0.48, // Mock 切换高彩壁纸时的默认相对亮度
} as const;

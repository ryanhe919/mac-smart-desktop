// 定义 Native 与 Web 桥接通信通道、RPC 方法、事件主题、插件契约与错误码常量。
export {
  ASSISTANT_EXECUTION_STEP_KEYS,
  ASSISTANT_LOCKED_OPERATIONS,
  ASSISTANT_PROGRESS_PAYLOAD_KEYS,
  ASSISTANT_PROGRESS_PHASES,
  ASSISTANT_SEND_MESSAGE_RESULT_KEYS,
  ASSISTANT_SUGGESTED_ACTION_KEYS,
  ASSISTANT_TOOL_CALL_STATUSES,
  ASSISTANT_TOOL_NAMES,
} from "./assistantConstants";
export { DIAGNOSTIC_LABELS, EMPTY_OBJECT_KEYS } from "./diagnosticConstants";
export {
  MOCK_ASSISTANT_CLEANUP_KEYWORDS,
  MOCK_ASSISTANT_CLOCK_KEYWORDS,
  MOCK_ASSISTANT_CONFIRM_PHRASES,
  MOCK_ASSISTANT_CREATE_KEYWORDS,
  MOCK_ASSISTANT_CREATIVE_CONSTANTS,
  MOCK_ASSISTANT_INCLUDE_LOCKED_KEYWORDS,
  MOCK_ASSISTANT_INSPECT_KEYWORDS,
  MOCK_ASSISTANT_MESSAGES,
  MOCK_ASSISTANT_MOVE_RESIZE_KEYWORDS,
  MOCK_ASSISTANT_PREFERENCE_KEYWORDS,
  MOCK_ASSISTANT_RESTORE_KEYWORDS,
  MOCK_ASSISTANT_TRACE_CONSTANTS,
  MOCK_ASSISTANT_WALLPAPER_KEYWORDS,
  MOCK_ASSISTANT_WORKBENCH_CREATE_KEYWORDS,
  MOCK_ASSISTANT_WORKBENCH_SUGGESTIONS,
  MOCK_ASSISTANT_WORKSPACE_KEYWORDS,
  MOCK_BENTO_TEMPLATE_SLOTS,
  MOCK_COMPACT_SANDBOX_KEYWORDS,
  MOCK_CORE_WIDGET_IDS,
  MOCK_FULL_DESKTOP_KEYWORDS,
  MOCK_LAYOUT_BEAUTIFY_KEYWORDS,
  MOCK_LAYOUT_PRUNE_KEYWORDS,
  MOCK_NOTE_KEYWORDS,
  MOCK_PLUGIN_SAMPLE_CONSTANTS,
  MOCK_RUST_PLUGIN_KEYWORDS,
  MOCK_SANDBOX_KEYWORDS,
  MOCK_THEME_DEFAULTS,
  MOCK_TOOL_SUBSTEP_LOGS,
  MOCK_WALLPAPER_DARK_KEYWORDS,
  MOCK_WALLPAPER_LIGHT_KEYWORDS,
  MOCK_WALLPAPER_TONE_LABELS,
  MOCK_XL_WIDGET_KEYWORDS,
} from "./mock/constants";
export {
  ACTION_TYPES,
  SCHEMA_SPEC_CONSTANTS,
  SCHEMA_WIDGET_TEMPLATES,
  WIDGET_APPEARANCE_KEYS,
  WIDGET_BACKDROP_CONFIG_KEYS,
  WIDGET_BACKDROP_FOCAL_POINT_KEYS,
  WIDGET_BACKDROP_IMAGE_CONFIG_KEYS,
  WIDGET_BACKDROP_MESH_CONFIG_KEYS,
  WIDGET_CAPABILITIES_KEYS,
  WIDGET_DECORATIONS_CONFIG_KEYS,
  WIDGET_PICK_BACKDROP_ASSET_PARAMS_KEYS,
  WIDGET_PICK_BACKDROP_ASSET_RESULT_KEYS,
  WIDGET_SIZE_HINTS,
  WIDGET_SOURCES,
  WIDGET_STATUSES,
  WIDGET_UPDATE_APPEARANCE_RESULT_KEYS,
} from "./widgetSpecConstants";

/** Bridge 通道标识、超时阈值、插件正则与日志缓冲核心常量集合。 */
export const BRIDGE_CONSTANTS = {
  NATIVE_MESSAGE_HANDLER_NAME: "smartDesktop", // WKWebView 原生脚本消息处理器通道名称
  GLOBAL_BRIDGE_RECEIVER_KEY: "__SD_BRIDGE__", // 原生向 Web 推送封包的全局回调对象键名
  RPC_TIMEOUT_MS: 10_000, // 高频 Native RPC 请求默认快速超时毫秒数
  PLUGIN_BUILD_RPC_TIMEOUT_MS: 150_000, // Rust 插件本地扫描与批准触发编译及启动余量的专用超时毫秒数
  PROMPT_RPC_IDLE_TIMEOUT_MS: null, // AI 对话与生成长任务默认不设空闲超时截断，交由原生 AI 自主收敛
  PROMPT_RPC_MAX_TIMEOUT_MS: null, // AI 长任务默认不设绝对总时长上限截断，交由原生 AI 自主收敛
  PROMPT_RPC_TIMEOUT_MS: 300_000, // 向后兼容保留的 AI 生成与视觉审校总预算超时常量毫秒数
  MS_PER_SECOND: 1_000, // 毫秒与秒换算及超时提示格式化使用的单位进制常量
  REQUEST_ID_PREFIX: "sd-req-", // RPC 请求关联标识符递增前缀
  LOGGER_MAX_ENTRIES: 200, // 前端结构化日志环形缓冲区最大保留条数
  LOGGER_EVENT_NAME: "smartdesktop:log", // 结构化日志派发至窗口的自定义事件名
  MOCK_ACTION_EVENT_NAME: "smartdesktop:mock-action", // Mock 模式执行安全动作时派发给 E2E 测试的窗口事件名
  GLOBAL_MOCK_CONTROLS_KEY: "__SD_MOCK_BRIDGE__", // 浏览器 Mock 模式暴露给自动化测试的控制接口键名
  LOGGER_SCOPE_NATIVE: "bridge.native", // 原生桥接通道日志作用域标识
  LOGGER_SCOPE_MOCK: "bridge.mock", // 浏览器调试桩桥接日志作用域标识
  LOGGER_SCOPE_VALIDATOR: "bridge.validator", // 入站协议边界校验日志作用域标识
  LOGGER_SCOPE_WINDOW: "window", // 浏览器全局未捕获异常与未处理 Promise 拒绝日志作用域
  CANVAS_LOG_MAX_SCOPE_LENGTH: 64, // canvas.reportLog 作用域标识最大字符长度上限
  CANVAS_LOG_MAX_MESSAGE_LENGTH: 1024, // canvas.reportLog 日志主文案最大字符长度上限
  CANVAS_LOG_MAX_DETAIL_LENGTH: 2048, // canvas.reportLog 序列化附加明细最大字符长度上限
  WINDOW_ERROR_EVENT: "error", // 浏览器窗口同步运行时异常事件名
  WINDOW_UNHANDLED_REJECTION_EVENT: "unhandledrejection", // 浏览器窗口未处理 Promise 拒绝事件名
  FALLBACK_LOG_SCOPE: "canvas", // 空作用域兜底日志作用域标识
  FALLBACK_LOG_MESSAGE: "Unknown canvas error", // 空异常文案时的默认诊断兜底消息
  HEX_COLOR_PATTERN: /^#[0-9A-Fa-f]{6}$/, // 6 位十六进制 sRGB 颜色校验正则
  HTTP_URL_PATTERN: /^https?:\/\/.+/, // 允许在浏览器打开的 HTTP 或 HTTPS 地址校验正则
  SHA256_HEX_PATTERN: /^[a-f0-9]{64}$/, // 沙箱与插件源码 SHA-256 64 位小写十六进制哈希校验正则
  PLUGIN_ID_PATTERN: /^[a-z][a-z0-9_-]{1,31}$/, // Rust 插件小写标识符校验正则
  PLUGIN_SIGNAL_TOPIC_PATTERN: /^plugin\.[a-z][a-z0-9_-]{1,31}\.[a-z][a-z0-9_-]{1,31}$/, // Rust 插件信号主题校验正则
  PLUGIN_COMMAND_NAME_PATTERN: /^[a-z][a-z0-9_-]{0,31}$/, // Rust 插件双向命令名称白名单校验正则
  PLUGIN_COMMAND_MIN_TIMEOUT_MS: 500, // 单个双向插件命令允许的最小超时毫秒数
  PLUGIN_COMMAND_MAX_TIMEOUT_MS: 30_000, // 单个双向插件命令允许的最大超时毫秒数
  PLUGIN_COMMAND_RPC_TIMEOUT_MS: 35_000, // plugin.invokeCommand 原生 RPC 含余量超时毫秒数
  PLUGIN_MAX_LOG_LIMIT: 200, // plugin.getLogs 允许单次拉取的最大日志行数上限
  PLUGIN_DEFAULT_LOG_LIMIT: 30, // plugin.getLogs 默认拉取的最近日志行数
  PLUGIN_MAX_SNAPSHOT_COUNT: 10, // 单个 Rust 插件磁盘最多保留的回滚快照数量上限
  MAX_PLUGIN_FIELD_KEY_LENGTH: 64, // PluginFieldSpec 键名最大字符长度上限
  MAX_PLUGIN_FIELD_LABEL_LENGTH: 80, // PluginFieldSpec 与 PluginCommandSpec 标签最大字符长度上限
  MAX_PLUGIN_FIELD_DESC_LENGTH: 240, // PluginFieldSpec 与 PluginCommandSpec 说明最大字符长度上限
  SANDBOX_BUNDLE_VERSION: 1, // 沙箱微组件元数据契约版本号
  SANDBOX_CSP_PROFILE: "strict_no_network", // 沙箱微组件零网络 CSP 配置档案名称
  MAX_ID_LENGTH: 128, // 协议标识符最大字符长度上限
  MAX_PROMPT_LENGTH: 1000, // 用户提交自然语言小组件需求的最大字符长度上限
  MAX_CORNER_RADIUS_PX: 9999, // 热区圆角值最大允许像素上限
  MAX_URL_LENGTH: 2048, // 安全动作 URL 参数最大字符长度上限
  MAX_COPY_TEXT_LENGTH: 16384, // 剪贴板写入动作文本与源码预览最大字符长度上限
  MAX_PLUGIN_VERSION_LENGTH: 32, // Rust 插件语义化版本号最大字符长度上限
  MAX_PLUGIN_PATH_LENGTH: 512, // Rust 插件只读路径或工具链路径最大字符长度上限
  MAX_PLUGIN_FS_PATHS: 16, // Rust 插件声明只读路径数组最大条目数上限
  MAX_PLUGIN_ERROR_LENGTH: 500, // Rust 插件脱敏诊断错误信息最大字符长度上限
  MAX_TOOLCHAIN_DIAGNOSTIC_LENGTH: 500, // Rust 工具链不可用时的可选诊断说明最大字符长度上限
  MIN_PLUGIN_INTERVAL_MS: 500, // Rust 插件允许的最小采样间隔毫秒数
  MAX_PLUGIN_INTERVAL_MS: 3_600_000, // Rust 插件允许的最大采样间隔毫秒数
  PLUGIN_INSTALL_HINT: "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh", // 未安装 Rust 工具链时的非侵入安装命令指引
  MOCK_PLUGIN_DEFAULT_INTERVAL_MS: 2000, // Mock 生成 Rust 插件默认采样间隔毫秒数
  MOCK_PLUGIN_WIDGET_PREFIX: "w-rust-plugin-", // Mock 生成绑定 Rust 插件沙箱组件的编号前缀
  MOCK_PLUGIN_ID_PREFIX: "sys-monitor-", // Mock 生成 Rust 插件默认标识符前缀
  MOCK_PLUGIN_SCORE: 94, // Mock 对话助手生成 Rust 插件小组件的确定性视觉评分
  MAX_MOCK_ACTION_HISTORY: 100, // Mock 模式最多保留的安全动作历史记录条数
  SIZE_S_GRID_W: 2, // 小尺寸预设对应的网格宽度单元数
  SIZE_S_GRID_H: 2, // 小尺寸预设对应的网格高度单元数
  SIZE_M_GRID_W: 4, // 中尺寸预设对应的网格宽度单元数
  SIZE_M_GRID_H: 2, // 中尺寸预设对应的网格高度单元数
  SIZE_L_GRID_W: 4, // 大尺寸预设对应的网格宽度单元数
  SIZE_L_GRID_H: 3, // 大尺寸预设对应的网格高度单元数
  SIZE_XL_GRID_W: 6, // 超大尺寸预设对应的网格宽度单元数
  SIZE_XL_GRID_H: 4, // 超大尺寸预设对应的网格高度单元数
  SIZE_L_MAX_AREA: 16, // 大尺寸语义档位推断对应的最大网格面积阈值（超出归为 XL）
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
  MAX_CALL_ID_LENGTH: 64, // 工具调用关联编号最大字符长度上限
  MAX_ASSISTANT_SUMMARY_LENGTH: 200, // 工具摘要与实时进度消息最大字符长度上限
  MAX_ASSISTANT_THINKING_LENGTH: 4000, // 单步思考过程文本或 thinking_delta 增量最大字符长度上限
  MAX_ASSISTANT_STEP_DURATION_MS: 600_000, // 单步执行耗时最大毫秒数上限
  MAX_ASSISTANT_STEP_LOGS: 20, // 单步工具执行子步骤日志最大条数上限
  MAX_ASSISTANT_STEPS: 20, // 单轮助手回复最多附带的步骤轨迹条数上限
  MAX_ASSISTANT_REPLY_LENGTH: 2000, // 对话助手单轮自然语言回复最大字符长度上限
  MAX_ASSISTANT_SUGGESTIONS: 3, // 单轮对话助手回复最多附带的一键创意提案胶囊数量上限
  MAX_SUGGESTION_LABEL_LENGTH: 40, // 单条一键创意提案胶囊展示文案最大字符长度上限
  MAX_SUGGESTION_PROMPT_LENGTH: 300, // 单条一键创意提案触发执行的自然语言指令最大字符长度上限
  MAX_ASSISTANT_UNDO_REPLY_LENGTH: 240, // 撤销回滚与锁定确认提示文本最大字符长度上限
  MAX_WIDGET_TITLE_LENGTH: 80, // 锁定确认卡与插件名称最大字符长度上限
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
  BACKDROP_PICK_RPC_TIMEOUT_MS: 120_000, // 本地选图或 AI 生成氛围背景图 RPC 专用超时毫秒数
  MAX_ASSET_REF_LENGTH: 256, // 背景图资产引用标识最大字符长度上限
  MAX_BACKDROP_PROMPT_LENGTH: 400, // AI 生成背景图提示词最大字符长度上限
  MAX_INLINE_IMAGE_BASE64_LENGTH: 14_000_000, // 拖图直达 inline_data 的 Base64 字符串最大字符长度上限
  MAX_INLINE_IMAGE_BYTES: 10_485_760, // 拖图直达允许的单个本地图片文件最大字节数上限（10MB）
  MAX_BACKDROP_FILE_NAME_LENGTH: 256, // 拖图直达 inline_data 可选原始文件名最大字符长度上限
  MIN_BLUR_RADIUS_PX: 0, // 背景图预模糊半径最小像素下限
  MAX_BLUR_RADIUS_PX: 40, // 背景图预模糊半径最大像素上限
  DEFAULT_BLUR_RADIUS_PX: 22, // 背景图预模糊默认高斯半径像素值
  MIN_BACKDROP_OPACITY: 0.25, // 背景图不透明度最小合法下限
  MAX_BACKDROP_OPACITY: 1, // 背景图不透明度最大合法上限
  DEFAULT_BACKDROP_OPACITY: 0.68, // 背景图默认推荐不透明度
  MIN_SCRIM_OPACITY_FLOOR: 0.2, // WCAG 主色护盾最小硬下限不透明度
  MAX_SCRIM_OPACITY_FLOOR: 0.85, // WCAG 主色护盾不透明度最大合法上限
  MIN_SURFACE_OPACITY: 0.6, // 卡片表面透明度乘数最小合法下限
  MAX_SURFACE_OPACITY: 1.4, // 卡片表面透明度乘数最大合法上限
  MIN_FOCAL_PERCENT: 0, // 背景图焦点坐标最小百分比值
  MAX_FOCAL_PERCENT: 100, // 背景图焦点坐标最大百分比值
  MIN_MESH_COLORS: 2, // 极光柔光网颜色数组最小色标数量
  MAX_MESH_COLORS: 3, // 极光柔光网颜色数组最大色标数量
  MIN_MESH_ANGLE_DEG: 0, // 极光柔光网渐变角度最小值
  MAX_MESH_ANGLE_DEG: 360, // 极光柔光网渐变角度最大值
  PRESET_MAX_EXPORT_WIDGET_IDS: 64, // preset.exportWidgets 单次导出允许指定的最大活跃小组件数量上限
  MAX_DIAGNOSTIC_REASON_LENGTH: 240, // 契约校验失败字段级诊断原因文本最大字符长度上限
  MAX_DIAGNOSTIC_UNEXPECTED_KEYS: 5, // 契约诊断列举额外未知字段时最多展示的键名个数上限
  DIAGNOSTIC_ELLIPSIS: "...", // 契约诊断原因或未知键列表超长截断时使用的省略后缀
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
  CANVAS_ENTER_HUD: "canvas.enterHUD", // 请求原生平滑从桌面常态切入 HUD 浮现态
  CANVAS_DISMISS_HUD: "canvas.dismissHUD", // 请求退出 HUD 态回归桌面层
  CANVAS_CLEAR_PLANNER_STATUS: "canvas.clearPlannerStatus", // 请求原生将规划器权威状态重置为空闲态防止旧报错复活
  CANVAS_REPORT_LOG: "canvas.reportLog", // 将画布警告、未捕获异常与沙箱崩溃诊断日志上报至原生日志文件
  WIDGET_SUBMIT_PROMPT: "widget.submitPrompt", // 提交用户自然语言新建或微调组件请求
  WIDGET_UPDATE_PLACEMENT: "widget.updatePlacement", // 提交组件网格坐标与锁定状态变更
  WIDGET_SET_LOCKED: "widget.setLocked", // 切换指定小组件的锁定状态
  WIDGET_UPDATE_STATE: "widget.updateState", // 回写指定小组件的私有持久化 JSON 状态
  WIDGET_UPDATE_APPEARANCE: "widget.updateAppearance", // 更新单个或全部小组件的视觉风格与背景图配置
  WIDGET_PICK_BACKDROP_ASSET: "widget.pickBackdropAsset", // 唤起本地选图或 AI 生图以获取预烘焙背景图资产
  WIDGET_ARCHIVE: "widget.archive", // 将指定小组件收纳至历史抽屉
  WIDGET_RESTORE: "widget.restore", // 从历史抽屉恢复指定小组件至桌面
  WIDGET_DELETE: "widget.delete", // 永久删除指定小组件
  SIGNAL_REFRESH: "signal.refresh", // 手动触发指定或全部本地信号采集刷新
  ACTION_INVOKE: "action.invoke", // 触发受控白名单原生安全动作
  ASSISTANT_SEND_MESSAGE: "assistant.sendMessage", // 向对话式桌面助手发送一轮自然语言消息或确认指令
  ASSISTANT_UNDO_TURN: "assistant.undoTurn", // 撤销对话助手最近或指定轮次的桌面变更检查点
  ASSISTANT_RESET_SESSION: "assistant.resetSession", // 重置对话助手会话上下文、确认态与撤销栈
  PLUGIN_LIST: "plugin.list", // 查询全部已注册 Rust 插件列表与本机工具链探测状态
  PLUGIN_APPROVE: "plugin.approve", // 批准指定 Rust 插件并启动后台子进程采集信号
  PLUGIN_SET_ENABLED: "plugin.setEnabled", // 启用或停用指定已批准 Rust 插件子进程
  PLUGIN_REMOVE: "plugin.remove", // 移除指定 Rust 插件及其关联产物与桌面绑定组件
  PLUGIN_SCAN_LOCAL: "plugin.scanLocal", // 重新扫描本地 Plugins 目录并刷新工具链状态
  PLUGIN_INVOKE_COMMAND: "plugin.invokeCommand", // 向运行中 v2 Rust 插件下发受控双向指令并等待结构化结果
  PLUGIN_UPDATE_CONFIG: "plugin.updateConfig", // 热更新 Rust 插件持久化参数配置与可选采样周期
  PLUGIN_GET_LOGS: "plugin.getLogs", // 拉取指定 Rust 插件最近轮转诊断日志行
  PLUGIN_ROLLBACK: "plugin.rollback", // 将指定 Rust 插件回滚至已批准历史快照版本
  PRESET_EXPORT_WIDGETS: "preset.exportWidgets", // 唤起原生 .sdpreset 桌面或单卡方案导出弹窗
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
  PLUGIN_SIGNAL_UPDATED: "plugin.signalUpdated", // 已批准 Rust 插件实时输出的单帧信号更新事件主题
  PLUGIN_STATE_CHANGED: "plugin.stateChanged", // Rust 插件状态列表或工具链探测结果变更事件主题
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
  "RUST_TOOLCHAIN_MISSING",
  "PLUGIN_COMPILE_FAILED",
  "PLUGIN_AUDIT_FAILED",
  "PLUGIN_NOT_FOUND",
  "PLUGIN_NOT_RUNNING",
  "PLUGIN_COMMAND_TIMEOUT",
  "PLUGIN_COMMAND_FAILED",
  "PLUGIN_ROLLBACK_FAILED",
  "PRESET_INVALID_ARCHIVE",
  "PRESET_AUDIT_FAILED",
  "INTERNAL_ERROR",
] as const; // 与 bridge-envelope.schema.json 对齐的全部 21 项错误码集合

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

/** canvas.reportLog RPC 返回结果允许的唯一字段键名白名单。 */
export const CANVAS_REPORT_LOG_RESULT_KEYS = ["recorded"] as const; // 与 CanvasReportLogResult 契约 additionalProperties: false 对齐的键列表

/** preset.exportWidgets RPC 返回结果允许的唯一字段键名白名单。 */
export const PRESET_EXPORT_WIDGETS_RESULT_KEYS = ["opened"] as const; // 与 PresetExportWidgetsResult 契约 additionalProperties: false 对齐的键列表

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

/** Rust 插件支持的构建形态枚举值列表。 */
export const PLUGIN_BUILD_KINDS = ["rustc_single", "cargo"] as const; // 与 events.schema.json 对齐的插件构建形态集合

/** Rust 插件支持的底层执行引擎枚举值列表。 */
export const PLUGIN_EXECUTION_ENGINES = ["native", "wasm"] as const; // 与 events.schema.json 对齐的原生子进程或 WASI 沙箱执行引擎集合

/** Rust 插件支持的来源分类枚举值列表。 */
export const PLUGIN_SOURCES = ["ai_generated", "local"] as const; // 与 events.schema.json 对齐的插件来源分类集合

/** Rust 插件授权门禁状态枚举值列表。 */
export const PLUGIN_APPROVAL_STATES = ["pending", "approved", "rejected"] as const; // 与 events.schema.json 对齐的插件授权态集合

/** Rust 插件运行生命周期状态枚举值列表。 */
export const PLUGIN_RUNTIME_STATUSES = [
  "pending_approval",
  "running",
  "stopped",
  "compile_error",
  "runtime_error",
] as const; // 与 events.schema.json 对齐的插件运行状态集合

/** 本机 Rust 工具链解析来源层级枚举值列表。 */
export const RUST_TOOLCHAIN_SOURCES = ["bundled", "managed", "custom", "system", "none"] as const; // 与 events.schema.json 对齐的 Rust 工具链来源层级集合

/** 插件命令参数与配置表单声明支持的原子字段类型枚举值列表。 */
export const PLUGIN_FIELD_TYPES = [
  "string",
  "integer",
  "number",
  "boolean",
  "enum",
  "path",
] as const; // 与 events.schema.json 对齐的 6 项轻量字段类型集合

/** Rust 插件支持的 stdio NDJSON 协议版本号白名单列表。 */
export const PLUGIN_PROTOCOL_VERSIONS = [1, 2] as const; // 1 为只读单向 stdout，2 为双向 NDJSON-RPC v2

/** 7 套内置小组件视觉风格预设枚举白名单列表。 */
export const WIDGET_STYLE_PRESETS = [
  "liquid_glass",
  "frosted_photo",
  "aurora_mesh",
  "tinted_frost",
  "editorial_mono",
  "warm_paper",
  "neon_telemetry",
] as const; // 与 widget-spec.schema.json 对齐的 7 套小组件风格预设枚举集合

/** 外层卡片背景表面渲染类型白名单列表。 */
export const WIDGET_BACKDROP_KINDS = ["none", "image", "mesh", "solid"] as const; // 与 widget-spec.schema.json 对齐的背景种类集合

/** 小组件受控背景图片资产来源白名单列表。 */
export const WIDGET_BACKDROP_IMAGE_SOURCES = [
  "builtin",
  "user_file",
  "ai_generated",
  "plugin_signal",
] as const; // 与 widget-spec.schema.json 对齐的背景图来源集合

/** 主色护盾暗角强度档位白名单列表。 */
export const WIDGET_BACKDROP_SCRIM_STRENGTHS = ["auto", "light", "medium", "strong"] as const; // 与 widget-spec.schema.json 对齐的护盾强度集合

/** 单卡前景墨水极性策略白名单列表。 */
export const WIDGET_INK_MODES = ["auto", "system", "force_light", "force_dark"] as const; // 与 widget-spec.schema.json 对齐的墨水极性集合

/** 外层卡片描边视觉风格白名单列表。 */
export const WIDGET_BORDER_STYLES = ["specular", "hairline", "glow", "none"] as const; // 与 widget-spec.schema.json 对齐的边框风格集合

/** 外层卡片同心圆角档位白名单列表。 */
export const WIDGET_CORNER_STYLES = ["default", "compact", "sharp"] as const; // 与 widget-spec.schema.json 对齐的圆角档位集合

/** 卡片内容区留白密度档位白名单列表。 */
export const WIDGET_DENSITIES = ["compact", "comfortable", "spacious"] as const; // 与 widget-spec.schema.json 对齐的内容密度集合

/** 原生受控获取小组件背景图资产模式白名单列表。 */
export const WIDGET_PICK_BACKDROP_MODES = ["file_picker", "ai_generate", "inline_data"] as const; // 与 methods.schema.json 对齐的选图、AI 生图与拖图直达模式集合

/** Bridge 诊断与异常提示文案常量集合。 */
export const BRIDGE_ERROR_MESSAGES = {
  TIMEOUT: "原生 Bridge RPC 请求超时", // RPC 超过等待上限未收到响应时的统一错误前缀说明
  TIMEOUT_OPEN_PAREN: "（", // 超时诊断明细左括号分隔符
  TIMEOUT_CLOSE_PAREN: "）", // 超时诊断明细右括号分隔符
  TIMEOUT_SEPARATOR: "，", // 超时明细中方法名与时长原因之间的分隔符
  TIMEOUT_EXCEEDED_PREFIX: "超过 ", // 固定超时类 RPC 达到上限时的时长原因前缀
  TIMEOUT_IDLE_SUFFIX: " 无进度响应", // 心跳续期类 RPC 达到空闲超时窗口时的说明后缀
  TIMEOUT_MAX_PREFIX: "已达总时长上限 ", // 心跳续期类 RPC 达到绝对总时长上限时的时长原因前缀
  TIMEOUT_UNIT_SECONDS: "s", // 超时时长按秒展示的单位后缀
  TIMEOUT_UNIT_MILLISECONDS: "ms", // 亚秒级超时时长按毫秒展示的单位后缀
  TRANSPORT_UNAVAILABLE: "原生 WKWebView 消息通道不可用", // 缺失原生消息处理器时的错误说明
  INVALID_RESPONSE: "原生 Bridge 响应数据结构未通过契约校验", // 响应结果不合法时的错误说明
  DIAGNOSTIC_OPEN_PAREN: "（", // 契约校验诊断明细左括号连接符
  DIAGNOSTIC_CLOSE_PAREN: "）", // 契约校验诊断明细右括号连接符
  DIAGNOSTIC_UNKNOWN_REASON: "contract mismatch", // 无法定位具体字段时的兜底契约诊断原因
  INVALID_ACTION: "安全动作参数未通过白名单契约校验", // 动作载荷不合法时的错误说明
  DISPOSED: "Bridge 客户端已销毁，取消待处理请求", // 客户端释放时中止悬挂请求的说明
  WIDGET_NOT_FOUND: "未找到对应标识的小组件实例", // Mock 模式下目标组件不存在的错误说明
  INVALID_GRID_PLACEMENT: "组件网格坐标或尺寸超出画布合法边界", // 提交越界或非法网格落位时的参数错误说明
  LAYOUT_NO_SPACE: "当前桌面暂无可用空位，请先整理或收纳部分小组件", // 恢复小组件时桌面网格无非重叠空位的错误说明
  INVALID_PROMPT: "需求描述不能为空且长度不能超过 1000 字符", // 提交空需求或超长需求时的参数校验错误说明
  INVALID_FIXTURE: "桌面初始夹具数据未通过 StateSnapshot 契约校验", // 测试夹具与协议不匹配时的错误说明
  INVALID_SESSION_ID: "会话标识不能为空且长度不能超过 128 字符", // 对话助手 sessionId 非法时的参数校验错误说明
  NO_UNDO_CHECKPOINT: "当前会话暂无可撤销的桌面变更记录", // 撤销栈为空或目标轮次不存在时的错误说明
  PLUGIN_NOT_FOUND: "未找到对应标识的 Rust 插件", // 目标 Rust 插件不存在时的领域错误说明
  PLUGIN_NOT_RUNNING: "目标 Rust 插件当前未处于运行状态，无法执行指令", // 向未运行插件下发指令时的领域错误说明
  PLUGIN_COMMAND_DENIED: "当前小组件未声明该插件指令的调用权限", // 越权调用未声明插件指令时的错误说明
  PLUGIN_COMMAND_FAILED: "Rust 插件指令执行失败", // 插件命令返回业务错误时的兜底说明
  PLUGIN_ROLLBACK_FAILED: "当前插件没有可供回滚的历史快照版本", // 插件快照不足导致回滚失败时的领域错误说明
  INVALID_APPEARANCE: "小组件外观配置未通过契约边界校验", // 提交非法外观预设或越界光学参数时的错误说明
  INVALID_PRESET_WIDGET_IDS: "导出方案指定的组件编号列表不能为空、重复或超出合法长度上限", // Mock 模式校验 preset.exportWidgets 参数不合法时的错误说明
} as const;

// 定义 Web 画布桥接与全链路应用集成测试使用的协议夹具与交互常量。
import type { PlannerStatusPayload, ThemeState } from "@bridge/types";

/** 协议边界校验与原生 Bridge 往返测试使用的固定常量集合。 */
export const BRIDGE_INTEGRATION_CONSTANTS = {
  SHORT_TIMEOUT_MS: 30, // 验证 RPC 超时拒绝使用的短超时毫秒数
  TIMEOUT_ADVANCE_MS: 35, // 超过短超时阈值触发拒绝的时钟推进毫秒数
  VALID_TS_MS: 1_798_516_900_000, // 合法事件封包测试毫秒时间戳
  NEGATIVE_TS_MS: -5, // 非法负值事件时间戳
  FLOAT_TS_MS: 1234.5, // 非整数非法事件时间戳
  FIRST_REQUEST_ID: "sd-req-1", // 新建 NativeBridge 首次请求预期关联标识
  SECOND_REQUEST_ID: "sd-req-2", // 新建 NativeBridge 二次请求预期关联标识
  OVERLONG_ID_LENGTH: 130, // 超过 128 字符上限的非法请求标识长度
  OVERLONG_ID_CHAR: "x", // 构造超长非法标识使用的填充字符
  MISSING_WIDGET_ID: "w-missing-999", // 模拟组件缺失错误的测试标识
  MISSING_WIDGET_MSG: "Widget not found", // 模拟组件缺失错误的返回文案
  INVALID_ACCENT_HEX: "not-a-color", // 违反 6 位十六进制约束的非法强调色
  INVALID_LUMINANCE_HIGH: 1.5, // 超出 [0, 1] 范围的非法壁纸亮度
  UNKNOWN_ERROR_CODE: "NOT_A_REAL_CODE", // 不在错误码白名单中的非法错误码
  UNKNOWN_TOPIC: "unknown.topic", // 未注册的非法事件主题名
  INVALID_WINDOW_MODE: "fullscreen", // 不在双态枚举中的非法窗口模式
  TEST_WIDGET_ID: "w-dev-ports", // 集成测试目标未锁定组件标识
  TEST_WIDGET_ARIA_LABEL: "本地服务雷达", // 集成测试目标未锁定组件无障碍区域名称
  PROJECT_WIDGET_ID: "w-project-pods", // 活跃项目舱组件标识
  PROJECT_WIDGET_ARIA_LABEL: "活跃项目", // 活跃项目舱无障碍区域名称
  QUICK_NOTE_WIDGET_ID: "w-quick-note", // 速记便签组件标识
  QUICK_NOTE_ARIA_LABEL: "调试命令速记", // 速记便签文本域无障碍标签
  PRIMARY_PROJECT_NAME: "SmartDesktop", // 共享夹具首条活跃项目展示名称
  PRIMARY_PROJECT_ROOT_PATH: "/Users/developer/Projects/SmartDesktop", // 共享夹具首条活跃项目本地路径
  PRIMARY_FOLDER_BTN_ARIA: "打开项目文件夹 SmartDesktop", // 活跃项目首行左侧蓝色文件夹单击按钮无障碍标签
  PRIMARY_ITERM_BTN_ARIA: "iTerm2 SmartDesktop", // 活跃项目首行右侧 iTerm2 单击按钮无障碍标签
  PROJECT_PODS_TINT_HEX: "#0A84FF", // 常用项目模块预期上报的蓝宝石微染色值
  HOVERED_CARD_CLASS: "sd-widget-hovered", // 桌面常态小组件悬浮时玻璃卡片挂载的缩放微光类名
  UPDATED_NOTE_TEXT: "pnpm --dir canvas lint\npnpm --dir canvas test", // 便签内联编辑测试写入文本
  EXPECTED_FIXTURE_WIDGET_IDS: [
    "w-project-pods",
    "w-dev-ports",
    "w-context-brief",
    "w-inbox-dock",
    "w-quick-note",
  ] as const, // 共享夹具冷启动预期渲染的 5 张活跃组件标识列表
  EXPECTED_FIXTURE_EYEBROWS: ["常用项目", "本地端口", "上下文简报", "最近文件"] as const, // 桌面常态 4 个带极轻语义微标组件预期渲染的微标文案列表
  FORBIDDEN_TELEMETRY_SNIPPETS: ["桌面态", "刷新信号", "L 0.", "Mock 预览", "0,0"] as const, // 真机纯净桌面常态严禁出现的调试状态条与坐标文本
  WIDGET_CORNER_RADIUS: 22, // 小组件卡片同步原生玻璃背板的圆角像素值
  CONTEXT_MENU_CORNER_RADIUS: 14, // 右键上下文菜单同步原生玻璃背板的圆角像素值
  CONTEXT_MENU_HIT_ID: "sd-context-menu", // 右键上下文菜单热区稳定标识
  CONTEXT_MENU_ANCHOR_X: 240, // 右键菜单集成测试点击 X 坐标
  CONTEXT_MENU_ANCHOR_Y: 180, // 右键菜单集成测试点击 Y 坐标
  EXPECTED_INITIAL_UNLOCKED_COUNT: 3, // 共享夹具初始未锁定可显示缩放手柄的组件数量
  EXPECTED_UNLOCKED_AFTER_TOGGLE_COUNT: 4, // 解锁项目舱后可显示缩放手柄的组件数量
  MEDIUM_SIZE_GRID_W: 4, // 中尺寸预设预期网格宽度
  MEDIUM_SIZE_GRID_H: 2, // 中尺寸预设预期网格高度
  SMALL_SIZE_GRID_W: 2, // 小尺寸预设预期网格宽度
  SMALL_SIZE_GRID_H: 2, // 小尺寸预设预期网格高度
  MOCK_CARD_LEFT_PX: 24, // 集成测试模拟热区元素左偏移像素
  MOCK_CARD_TOP_PX: 24, // 集成测试模拟热区元素顶偏移像素
  MOCK_CARD_WIDTH_PX: 300, // 集成测试模拟热区元素宽度像素
  MOCK_CARD_HEIGHT_PX: 180, // 集成测试模拟热区元素高度像素
  HUD_BACKDROP_SELECTOR: ".sd-hud-backdrop", // HUD 全屏空白背板按钮 CSS 选择器
  EXPECTED_DARK_BLUR: "24px", // 初始暗色主题根元素预期模糊半径
  EXPECTED_DARK_SATURATE: "185%", // 初始暗色主题根元素预期饱和度
  EXPECTED_REDUCED_BLUR: "0px", // 降低透明度推送后根元素预期模糊半径
  EXPECTED_REDUCED_SATURATE: "100%", // 降低透明度推送后根元素预期饱和度
  EXPECTED_LIGHT_REDUCED_BG: "#FAFAFC", // 亮色降低透明度推送后根元素预期实面底色
  EXPECTED_DISMISS_CALL_COUNT: 2, // 按键与点击背板两次关闭 HUD 预期调用总次数
  ARCHIVED_BLOCKS_WIDGET_ID: "w-archived-blocks", // 共享夹具首条已收纳积木组件标识
  ARCHIVED_BLOCKS_WIDGET_TITLE: "本周交付进度", // 共享夹具首条已收纳积木组件标题
  ARCHIVED_SANDBOX_WIDGET_ID: "w-archived-sandbox", // 共享夹具次条已收纳沙箱组件标识
  ARCHIVED_SANDBOX_WIDGET_TITLE: "MVP 倒计时", // 共享夹具次条已收纳沙箱组件标题
  INITIAL_ARCHIVED_COUNT: 2, // 共享夹具初始历史抽屉归档小组件总数
  DRAWER_HIT_ID: "sd-history-drawer", // 历史收纳抽屉上报原生玻璃背板池的稳定标识
  DRAWER_CORNER_RADIUS: 22, // 历史收纳抽屉预期圆角像素值
  OVERLAY_HIT_SHELL_CLASS: "sd-overlay-hit-shell", // 无变换外层浮层热区定位壳体类名
  LAYOUT_NO_SPACE_ERROR_MSG: "桌面空间不足，请先解锁或收纳其他小组件", // 模拟恢复无空位错误提示文案
  PRIMARY_PROJECT_PORT_ARIA: "在浏览器打开端口 SmartDesktop :5173", // 项目舱首条项目活跃端口微标无障碍标签
  PRIMARY_PROJECT_PORT_URL: "http://localhost:5173", // 项目舱点击活跃端口微标预期打开的本地网址
  PRIMARY_PROJECT_PREFERRED_IDE: "com.microsoft.VSCode", // 共享夹具首条项目配置的偏好代码编辑器标识
  CONTEXT_MENU_VIEW_DRAWER_TEXT: "查看历史收纳 (2)", // 右键菜单包含两条归档卡片时的历史抽屉入口文案
  EMPTY_STATE_TEXT_EXPECTATIONS: [
    "暂无近期活跃项目",
    "在菜单栏设置中添加工作区目录",
    "暂无运行中的本地端口",
    "启动本地开发服务后自动出现",
    "暂无上下文摘要",
    "持续工作片刻后自动生成摘要",
    "暂无近期下载或截图",
    "新下载或截图会自动汇入此处",
  ] as const, // 四大内置组件在空信号下预期展示的全部主标题与引导副文案列表
} as const;

/** 集成测试推送 theme.updated 使用的亮色降低透明度目标主题对象。 */
export const LIGHT_REDUCED_THEME: ThemeState = {
  appearance: "light",
  accentColor: "#0062CC",
  wallpaperTone: "light",
  wallpaperLuminance: 0.82,
  reducedTransparency: true,
  reducedMotion: true,
}; // 用于验证 theme.updated 实时刷新根元素 Liquid Glass Token 与降级态的主题样本

/** 验证 isBridgeResponse 边界拦截使用的畸形响应封包负例集合。 */
export const INVALID_BRIDGE_RESPONSES: readonly unknown[] = [
  null,
  { kind: "event", id: "1", ok: true, result: {} },
  { kind: "response", id: "", ok: true, result: {} },
  {
    kind: "response",
    id: BRIDGE_INTEGRATION_CONSTANTS.OVERLONG_ID_CHAR.repeat(
      BRIDGE_INTEGRATION_CONSTANTS.OVERLONG_ID_LENGTH,
    ),
    ok: true,
    result: {},
  },
  { kind: "response", id: "1", ok: true, result: [] },
  {
    kind: "response",
    id: "1",
    ok: false,
    error: {
      code: BRIDGE_INTEGRATION_CONSTANTS.UNKNOWN_ERROR_CODE,
      message: "x",
    },
  },
  {
    kind: "response",
    id: "1",
    ok: false,
    error: { code: "INTERNAL_ERROR", message: "" },
  },
  { kind: "response", id: "1", ok: "yes", result: {} },
]; // 覆盖空值、错类型、越界标识与非法错误对象的响应负例列表

/** 验证 parseBridgeEvent 边界拦截使用的畸形事件封包负例集合。 */
export const INVALID_BRIDGE_EVENTS: readonly unknown[] = [
  {
    kind: "response",
    topic: "window.modeChanged",
    payload: { mode: "hud" },
    ts: 1,
  },
  {
    kind: "event",
    topic: "window.modeChanged",
    payload: { mode: "hud" },
    ts: BRIDGE_INTEGRATION_CONSTANTS.NEGATIVE_TS_MS,
  },
  {
    kind: "event",
    topic: "window.modeChanged",
    payload: { mode: "hud" },
    ts: BRIDGE_INTEGRATION_CONSTANTS.FLOAT_TS_MS,
  },
  {
    kind: "event",
    topic: BRIDGE_INTEGRATION_CONSTANTS.UNKNOWN_TOPIC,
    payload: {},
    ts: 1,
  },
  {
    kind: "event",
    topic: "window.modeChanged",
    payload: { mode: BRIDGE_INTEGRATION_CONSTANTS.INVALID_WINDOW_MODE },
    ts: 1,
  },
  {
    kind: "event",
    topic: "theme.updated",
    payload: {
      ...LIGHT_REDUCED_THEME,
      accentColor: BRIDGE_INTEGRATION_CONSTANTS.INVALID_ACCENT_HEX,
    },
    ts: 1,
  },
  {
    kind: "event",
    topic: "theme.updated",
    payload: {
      ...LIGHT_REDUCED_THEME,
      wallpaperLuminance: BRIDGE_INTEGRATION_CONSTANTS.INVALID_LUMINANCE_HIGH,
    },
    ts: 1,
  },
  {
    kind: "event",
    topic: "signal.updated",
    payload: { signal: "invalid.topic", data: {} },
    ts: 1,
  },
]; // 覆盖错封包、非法时间戳、未知主题与非法主题载荷的事件负例列表

/** 沙箱安全攻防与 Smart Prompt Bar 集成测试使用的载荷、消息与需求常量集合。 */
export const SANDBOX_PROMPT_TEST_CONSTANTS = {
  WIDGET_ID: "w-sandbox-sec-01", // 沙箱攻防测试使用的隔离微组件标识
  WIDGET_TITLE: "安全沙箱倒计时", // 沙箱攻防测试微组件标题
  CONTENT_HASH: "a".repeat(64), // 沙箱攻防测试 64 位小写十六进制内容摘要
  SANDBOX_HTML: '<div class="sd-glass-inset">countdown</div>', // 沙箱攻防测试微组件 HTML 内容
  WRONG_CHANNEL_TOKEN: "sd-sb-forged-token", // 用于验证错误信道令牌被静默丢弃的伪造令牌
  TOKEN_EXTRACT_REGEX: /var TOKEN="([^"]+)"/, // 从 srcdoc 提取真实信道令牌供攻防测试复用的正则
  VALID_SUB_TOPIC: "system.time", // 沙箱组件已声明允许订阅的只读信号主题
  DENIED_SUB_TOPIC: "ports.listening", // 沙箱组件未声明应被拒绝的只读信号主题
  ALLOWED_COPY_TEXT: "safe-copy-payload", // 沙箱组件合法声明并放行的剪贴板复制文本
  DENIED_CHROME_URL: "https://example.com", // 沙箱组件未声明应被拒绝的浏览器跳转地址
  FORGED_SHELL_ACTION: { type: "run_shell", command: "rm -rf /" }, // 应被沙箱边界拦截并报 ACTION_FORBIDDEN 的伪造 Shell 动作
  STORAGE_PATCH: { draft: "persisted" }, // 测试沙箱私有存储写入权限的状态补丁对象
  UPDATED_SYSTEM_TIME_NOW: 1_798_516_999_000, // 触发已授权订阅信号增量推送的新时间戳
  CREATE_SANDBOX_PROMPT: "做一个 V1.0 发布倒计时卡片", // HUD 态新建沙箱微组件使用的自然语言需求
  TWEAK_NOTE_PROMPT: "微调便签内容为 M2 验收命令", // 右键微调已锁定便签组件使用的自然语言需求
  INITIAL_WIDGET_COUNT: 5, // 共享夹具初始桌面活跃小组件总数
  AFTER_CREATE_WIDGET_COUNT: 6, // 提交新建需求后桌面预期活跃小组件总数
  PRIMARY_PROJECT_LINK_BADGE_TEXT: "github.com", // 含外部链接的 SmartDesktop 行预期渲染的精简域名微标文案
  PRIMARY_PROJECT_LINK_BADGE_ARIA: "在 Chrome 中打开关联网页 SmartDesktop github.com", // 外部域名微标单击按钮的无障碍标签
  PRIMARY_PROJECT_LINK_URL: "https://github.com/smartdesktop/smartdesktop", // 点击外部域名微标或右键打开关联网页预期跳转地址
  LOCALHOST_ONLY_PROJECT_ID: "proj-telemetry-api", // 仅含 localhost 链接不应渲染外部域名微标的项目标识
  NO_LINKS_PROJECT_ID: "proj-design-tokens", // 不含任何关联链接的项目标识
  LINK_BADGE_SELECTOR: ".sd-project-link-badge", // 项目行外部域名微标胶囊的 CSS 选择器
  SANDBOX_PILL_NOWRAP_RULE: ".sd-glass-pill {", // 沙箱注入样式中玻璃胶囊基础规则选择器前缀
  SANDBOX_NOWRAP_DECLARATION: "white-space: nowrap;", // 防止沙箱日期与徽章胶囊折行的关键 CSS 声明
  SANDBOX_WRAP_CHANNEL_TOKEN: "sd-sb-wrap-check-01", // 验证沙箱胶囊防折行规则使用的信道令牌
  TWEAK_DRAFT_BEFORE_CANCEL: "尚未提交的微调草稿文本", // 点击微调胶囊关闭按钮前键入以验证不会误触提交的草稿文本
  PROMPT_FORM_SELECTOR: "form", // 定位微调输入条内表单容器用于测试空白区点击聚焦的标签选择器
  WINDOW_FOCUS_EVENT_NAME: "focus", // 模拟原生桌面画布窗口重获焦点时向 window 派发的事件名称
} as const;

/** Apple WidgetKit Bento 组件、沙箱壳清洗与 AI 美化布局集成测试使用的常量集合。 */
export const BENTO_AI_TEST_CONSTANTS = {
  EXPECTED_PROJECTS_TRAILING: "3 项目 · 2 改动", // 共享夹具项目舱顶标右侧状态胶囊预期文案
  EXPECTED_PORTS_ONLINE_TRAILING: "3 在线", // 共享夹具端口雷达顶标右侧在线计数胶囊预期文案
  EXPECTED_BRIEF_AI_LABEL: "AI 聚焦", // 上下文简报为大模型生成模式时的来源胶囊预期文案
  EXPECTED_BRIEF_RULE_LABEL: "规则摘要", // 上下文简报为规则引擎模式时的来源胶囊预期文案
  EXPECTED_INBOX_COUNT_LABEL: "2 项", // 最近文件顶标右侧数量微胶囊预期文案
  FIRST_INBOX_NAME: "Screenshot 2026-12-29 at 11.42.10.png", // 共享夹具首条截图收件条目文件名
  FIRST_INBOX_PATH: "/Users/developer/Desktop/Screenshot 2026-12-29 at 11.42.10.png", // 共享夹具首条截图文件路径
  FIRST_WORKSTREAM_TITLE: "SmartDesktop 契约与画布", // 共享夹具首条上下文工作流主线标题
  EXPECTED_BLOCKS_TINT: "#5E5CE6", // 通用积木组件 AI Indigo 默认液态玻璃微染色值
  SANDBOX_SHELL_CHANNEL_TOKEN: "sd-sb-shell-strip-01", // 验证 HTML 文档壳清洗使用的信道令牌
  SANDBOX_WRAPPED_HTML:
    '<!DOCTYPE html><html><head><title>Ignored</title><style>.custom-badge{color:var(--sd-accent);}</style></head><body><div class="sd-bento-grid"><div class="sd-bento-tile"><span class="sd-hero-value">42</span></div></div></body><script>window.__sdTail=1;</script></html>', // 含冗余完整 HTML 文档壳的 AI 沙箱微组件样本
  SANDBOX_EXPECTED_CUSTOM_CSS: ".custom-badge{color:var(--sd-accent);}", // 文档壳清洗后必须保留的头部内联自定义样式片段
  SANDBOX_EXPECTED_TAIL_SCRIPT: "window.__sdTail=1;", // 文档壳清洗后必须保留的尾部脚本片段
  SANDBOX_REQUIRED_BENTO_CLASSES: [
    ".sd-bento-grid",
    ".sd-bento-tile",
    ".sd-hero-value",
    ".sd-sub-label",
    ".sd-accent-pill",
    ".sd-status-dot",
    ".sd-progress-track",
    ".sd-progress-fill",
  ] as const, // 沙箱文档必须自动注入的全部 8 个 Apple WidgetKit Bento 工具类选择器
  EXPECTED_FRAMEWORK_MODIFIERS: [
    "sd-port-framework-badge--vite",
    "sd-port-framework-badge--fastapi",
    "sd-port-framework-badge--ollama",
  ] as const, // 共享夹具三项监听服务预期匹配的差异化框架彩色微标签类名
  HUD_BEAUTIFY_CHIP_ARIA: "填充示例需求：美化整理布局", // HUD 态美化整理布局快捷建议芯片无障碍标签
  HUD_BEAUTIFY_PROMPT_TEXT: "帮我美化并整理整个桌面小组件布局", // 点击美化整理布局建议芯片填入的自然语言需求文案
  EXPECTED_LAYOUT_SCORE_BADGE: "94/100", // Mock AI 美化布局完成后状态胶囊预期展示的视觉评分微胶囊文案
  EXPECTED_LAYOUT_READY_STAGE: "4", // 四阶段可视化审校完成态在状态胶囊上的预期阶段序号属性
  WIDE_INBOX_GRID: { x: 8, y: 2, w: 3, h: 2 }, // 验证最近文件宽卡双形态使用的 3x2 网格坐标
  BLOCKS_WIDGET_ID: "w-bento-blocks", // 声明式 Bento 积木测试组件唯一标识
  BLOCKS_WIDGET_TITLE: "Bento 指标看板", // 声明式 Bento 积木测试组件标题
  BLOCKS_METRIC_A_VALUE: "96", // 声明式水平双列 Bento 网格首枚大数字瓷砖数值
  BLOCKS_METRIC_B_VALUE: "12ms", // 声明式水平双列 Bento 网格次枚大数字瓷砖数值
  BLOCKS_PROGRESS_LABEL: "视觉评分达成率", // 声明式流光渐变进度条测试标签文案
  DESKTOP_OVERLAY_REQUEST_ID: "req-desktop-status-1", // 桌面常态状态浮标回归测试使用的请求标识
  DESKTOP_OVERLAY_THINKING_MSG: "正在分析桌面组件与用户意图…", // 切回桌面态后顶部进度胶囊预期展示的助手思考阶段文案
  DESKTOP_OVERLAY_TOOL_SUMMARY: "正在按 4-4-4 Bento 规则重排桌面布局…", // 切回桌面态后顶部进度胶囊预期展示的工具执行阶段文案
  DESKTOP_OVERLAY_ERROR_MSG: "AI 布局规划超时，请稍后重试", // 桌面常态顶部报错浮标预期展示的失败提示文案
  DESKTOP_OVERLAY_VERIFYING_STAGE: "2", // 工具执行与离屏审校阶段在顶部状态胶囊上的预期阶段序号属性
  DESKTOP_OVERLAY_TURN_ID: "turn-desktop-status-1", // 桌面常态后台助手进度回归测试使用的轮次标识
  DESKTOP_OVERLAY_CALL_ID: "call-desktop-status-1", // 桌面常态后台助手进度回归测试使用的工具调用标识
  MOCK_PRUNE_PROMPT: "移除多余的小组件", // Mock Bridge 触发清理收纳额外未锁定组件与重排的自然语言指令
  MOCK_EXTRA_UNLOCKED_A_ID: "w-extra-unlocked-a", // 验证清理归档的首张额外未锁定自定义组件标识
  MOCK_EXTRA_UNLOCKED_B_ID: "w-extra-unlocked-b", // 验证清理归档的次张额外未锁定自定义组件标识
  MOCK_EXTRA_LOCKED_ANCHOR_ID: "w-extra-locked-anchor", // 验证清理时必须保留的额外已锁定锚点组件标识
  MOCK_EXTRA_UNLOCKED_A_GRID: { x: 4, y: 0, w: 2, h: 2 }, // 首张额外未锁定测试组件初始网格坐标
  MOCK_EXTRA_UNLOCKED_B_GRID: { x: 6, y: 0, w: 2, h: 2 }, // 次张额外未锁定测试组件初始网格坐标
  MOCK_EXTRA_LOCKED_ANCHOR_GRID: { x: 4, y: 6, w: 2, h: 2 }, // 额外已锁定锚点测试组件初始网格坐标
  MOCK_PRUNE_RETAINED_ACTIVE_COUNT: 6, // 清理两张额外未锁定组件后保留五张核心加一张锁定锚点的预期数量
} as const;

/** 提示词长超时预算与错误条完整文案 tooltip 回归测试使用的常量集合。 */
export const PROMPT_RELIABILITY_TEST_CONSTANTS = {
  EXPECTED_PROMPT_RPC_TIMEOUT_MS: 240_000, // 对齐后端沙箱生成与视觉审校总预算的预期 RPC 超时毫秒数
  LONG_ERROR_MESSAGE:
    "Antigravity CLI failed: rate limit exceeded while tweaking sandbox widget — please retry later or switch provider", // 用于验证单行截断错误条悬停完整呈现的长错误文案
  PLANNER_ERROR_MESSAGE:
    "Local LLM returned HTTP 404: model 'qwen2.5-coder:7b' not found in local runtime", // 用于验证 plannerStatus 错误态下同样完整输出 title 的错误文案
  IDLE_PLANNER_STATUS: {
    state: "idle",
    requestId: null,
    targetWidgetId: null,
    message: null,
    errorCode: null,
  } satisfies PlannerStatusPayload, // 验证 errorMessage 渲染错误条时使用的默认空闲规划器状态
  ERROR_PLANNER_STATUS: {
    state: "error",
    requestId: "req-prompt-err-1",
    targetWidgetId: "w-sandbox-tweak-01",
    message: "Local LLM returned HTTP 404: model 'qwen2.5-coder:7b' not found in local runtime",
    errorCode: "LLM_UNAVAILABLE",
  } satisfies PlannerStatusPayload, // 验证规划器 error 状态驱动错误条渲染与 title 属性的测试状态
  WALLPAPER_GENERATING_PLANNER_STATUS: {
    state: "generating",
    requestId: "req-wallpaper-gen-1",
    targetWidgetId: "layout-plan",
    message: "检测到当前壁纸与桌面风格不太搭配，正在调用生图模型生成适配壁纸…",
    errorCode: null,
  } satisfies PlannerStatusPayload, // 验证终检触发壁纸生图阶段保持 Stage 3 不倒退的规划器状态样本
  EXPECTED_WALLPAPER_REVIEW_STAGE: "3", // 壁纸生图收口阶段状态胶囊预期的 data-review-stage 序号属性
  EXPECTED_WALLPAPER_PROGRESS_TRANSFORM: "scaleX(0.82)", // 壁纸生图收口阶段进度条预期的 transform 缩放值
  REVIEW_BAR_FILL_SELECTOR: ".sd-review-bar-fill", // 定位四阶段可视化审校进度条填充层的 CSS 选择器
} as const;

/** 悬浮对话助手多轮交互、涉锁二次确认、撤销、重置、六级 Esc 与热区同步集成测试常量集合。 */
export const ASSISTANT_DIALOG_TEST_CONSTANTS = {
  DESIGN_CLOCK_CHIP_ARIA: "填充示例需求：设计模拟时钟", // HUD 设计模拟时钟建议芯片无障碍标签
  KEEP_CLOCK_CHIP_ARIA: "填充示例需求：仅保留时钟/清理", // HUD 仅保留时钟/清理建议芯片无障碍标签
  INSPECT_CHIP_ARIA: "填充示例需求：检查桌面排版", // HUD 检查桌面排版建议芯片无障碍标签
  KEEP_ONLY_CLOCK_PROMPT: "移除多余的组件，只保留带表盘的时钟", // 仅保留时钟清理多余组件测试指令
  INSPECT_LAYOUT_PROMPT: "检查当前桌面排版、覆盖率并给出美学建议", // 只读桌面排版检查测试指令
  CLOCK_WIDGET_TITLE: "极简模拟时钟", // 新建模拟时钟组件预期标题
  LOCKED_PROJECT_TITLE: "活跃项目", // 共享夹具已锁定活跃项目舱预期标题
  LOCKED_NOTE_TITLE: "调试命令速记", // 共享夹具已锁定速记便签预期标题
  EXPECTED_LOCKED_IDS: ["w-project-pods", "w-quick-note"] as const, // 共享夹具默认已锁定的两张组件标识
  EXPECTED_COUNT_AFTER_CLOCK: 6, // 新建模拟时钟后的预期桌面活跃组件总数
  EXPECTED_COUNT_AFTER_UNLOCKED_CLEANUP: 3, // 收纳未锁定项后保留时钟与两张锁定组件的活跃总数
  EXPECTED_COUNT_ONLY_CLOCK: 1, // 确认一并处理锁定项后仅余模拟时钟的活跃总数
  EXPECTED_INSPECT_SCORE_TEXT: "91/100", // 只读检查桌面排版预期返回的视觉评分微胶囊文案
  EXPECTED_SUGGESTION_CHIP_COUNT: 4, // 新对话重置后恢复展示的四类多意图建议芯片总数
  THREAD_RECT_LEFT_PX: 380, // 热区测试模拟悬浮对话面板左偏移像素
  THREAD_RECT_TOP_PX: 420, // 热区测试模拟悬浮对话面板顶偏移像素
  THREAD_RECT_WIDTH_PX: 680, // 热区测试模拟悬浮对话面板宽度像素
  THREAD_RECT_HEIGHT_PX: 280, // 热区测试模拟悬浮对话面板高度像素
  EXPECTED_EXPANDED_MSG_COUNT_TEXT: "对话 (2)", // 单轮问答收起后重展轻胶囊预期展示的消息计数文案
  WALLPAPER_REPLACE_PROMPT: "帮我生成一张浅色极简壁纸替换当前桌面背景", // 对话助手触发换浅色适配壁纸的测试指令
  WALLPAPER_TOOL_SELECTOR: 'li[data-tool-name="generate_and_apply_wallpaper"]', // 壁纸生图替换工具胶囊 DOM 选择器
  WALLPAPER_GLYPH_SVG_SELECTOR: 'li[data-tool-name="generate_and_apply_wallpaper"] svg', // 壁纸工具胶囊内嵌 ImageFileIcon 矢量图选择器
  COMPLETED_SUMMARY_BTN_SELECTOR: 'button[data-tool-summary="completed"]', // 多步已完成工具收束摘要按钮选择器
  WALLPAPER_TONE_INITIAL: "dark", // 共享夹具初始桌面壁纸色调数据属性值
  WALLPAPER_TONE_REPLACED: "light", // 替换浅色壁纸后由 theme.updated 驱动的新色调数据属性值
} as const;

/** 行级右键精准定位、主动作对齐编辑器与 canvas.command 集成测试常量集合。 */
export const CONTEXT_TARGETING_TEST_CONSTANTS = {
  PRIMARY_PROJECT_ID: "proj-smartdesktop", // 共享夹具首条活跃项目标识
  SECOND_PROJECT_ID: "proj-telemetry-api", // 共享夹具次条活跃项目标识（无外部网页与无偏好编辑器）
  SECOND_PROJECT_NAME: "telemetry-api", // 共享夹具次条活跃项目展示名
  SECOND_PROJECT_PATH: "/Users/developer/Projects/telemetry-api", // 共享夹具次条活跃项目本地路径
  THIRD_PROJECT_ID: "proj-design-tokens", // 共享夹具第三条活跃项目标识（无外部链接）
  THIRD_PROJECT_PATH: "/Users/developer/Projects/liquid-glass-kit", // 共享夹具第三条活跃项目本地路径
  PRIMARY_EDITOR_BTN_ARIA: "在编辑器中打开 SmartDesktop", // 首行项目右侧代码编辑器快捷按钮无障碍标签
  SECOND_EDITOR_BTN_ARIA: "在编辑器中打开 telemetry-api", // 次行项目右侧代码编辑器快捷按钮无障碍标签
  SECOND_FOLDER_BTN_ARIA: "打开项目文件夹 telemetry-api", // 次行项目左侧文件夹按钮无障碍标签
  SECOND_PORT_NUMBER: "8080", // 共享夹具次条有工作目录监听端口
  SECOND_PORT_URL: "http://localhost:8080", // 共享夹具次条监听服务地址
  THIRD_PORT_NUMBER: "11434", // 共享夹具第三条无工作目录监听端口（cwd 为 null）
  THIRD_PORT_URL: "http://localhost:11434", // 共享夹具第三条监听服务地址
  FIRST_PORT_URL: "http://localhost:5173", // 共享夹具首条监听服务地址
  INBOX_WIDGET_ID: "w-inbox-dock", // 临时收件浮岛组件标识
  INBOX_WIDGET_ARIA: "临时收件浮岛", // 临时收件浮岛组件无障碍区域名称
  SECOND_INBOX_ID: "inbox-dl-02", // 共享夹具次条 PDF 收件条目标识
  SECOND_INBOX_PATH: "/Users/developer/Downloads/smartdesktop-glass-audit.pdf", // 共享夹具次条收件文件路径
  BRIEF_WIDGET_ID: "w-context-brief", // 上下文简报组件标识
  BRIEF_WIDGET_ARIA: "上下文简报", // 上下文简报组件无障碍区域名称
  SECOND_WORKSTREAM_TITLE: "telemetry-api 背压修复", // 共享夹具次条上下文工作流主线标题
  FILE_ONLY_WORKSTREAM_TITLE: "本地规范文档审校", // 仅绑定文件路径无项目标识的工作流主线测试标题
  FILE_ONLY_WORKSTREAM_DETAIL: "直接定位规范文件", // 仅绑定文件路径主线的详情测试文案
  FILE_ONLY_WORKSTREAM_PATH: "/Users/developer/Documents/spec-review.md", // 仅绑定文件路径主线的测试路径
  DISABLED_WORKSTREAM_TITLE: "纯观察工作流", // 无关联项目且无文件路径的禁用态主线芯片标题
  DISABLED_WORKSTREAM_DETAIL: "仅展示上下文进展，无外部可打开目标", // 禁用态工作流主线芯片详情文案
  ARIA_DISABLED_ATTR: "aria-disabled", // 禁用芯片声明无障碍不可用状态的属性名
  DATA_DISABLED_ATTR: "data-disabled", // 禁用芯片声明视觉禁用态的数据属性名
  NATIVE_DISABLED_ATTR: "disabled", // 严禁挂载在芯片按钮上以防阻断右键冒泡的原生属性名
  ATTR_TRUE: "true", // 布尔属性启用预期字符串值
  INBOX_DOWNLOAD_ONLY_KINDS: ["download"] as const, // 收件浮岛仅展示下载分类时的配置白名单
  EXPECTED_DOWNLOAD_ONLY_COUNT_LABEL: "1 项", // 仅展示下载分类时收件浮岛顶标预期计数文案
  EDITOR_BTN_SELECTOR: ".sd-quick-btn--editor", // 项目行右侧编辑器快捷按钮样式类名选择器
  FOLDER_BTN_SELECTOR: ".sd-folder-btn", // 项目行左侧文件夹按钮样式类名选择器
  EXPECTED_PROJECT_MENU_ORDER: [
    "在编辑器中打开",
    "在 iTerm2 中打开",
    "在 Finder 中打开",
    "打开关联网页",
  ] as const, // 含外部链接的项目行右键菜单项预期严格顺序
} as const;

/** P1/P2 显示质感、指针镜面高光、全出血便签、统一复制确认、去重标题与微动效集成测试常量集合。 */
export const VISUAL_POLISH_TEST_CONSTANTS = {
  SURFACE_ARIA_LABEL: "光学高光测试卡片", // 指针跟随镜面高光测试使用的玻璃卡片无障碍标签
  CARD_RECT_LEFT: 100, // 模拟玻璃卡片左边界视口坐标像素值
  CARD_RECT_TOP: 50, // 模拟玻璃卡片顶边界视口坐标像素值
  CARD_RECT_WIDTH: 320, // 模拟玻璃卡片宽度像素值
  CARD_RECT_HEIGHT: 200, // 模拟玻璃卡片高度像素值
  POINTER_CLIENT_X: 164, // 模拟指针在卡片内移动的视口 X 坐标
  POINTER_CLIENT_Y: 92, // 模拟指针在卡片内移动的视口 Y 坐标
  EXPECTED_PTR_X: "64px", // 指针相对卡片左边界的预期水平坐标变量值
  EXPECTED_PTR_Y: "42px", // 指针相对卡片顶边界的预期垂直坐标变量值
  RAF_FLUSH_MS: 20, // 推进假时钟以冲洗单帧 requestAnimationFrame 的毫秒数
  FEEDBACK_BEFORE_RESET_MS: 999, // 复制确认复原前 1 毫秒检查点
  FEEDBACK_RESET_STEP_MS: 1, // 跨越 1000 毫秒复原阈值的最小推进步长
  DEV_PORT_COPY_ARIA: "复制 http://localhost:5173", // 端口雷达首行复制按钮无障碍标签
  INBOX_COPY_ARIA: "复制 Screenshot 2026-12-29 at 11.42.10.png", // 最近文件首行复制按钮无障碍标签
  BRIEF_META_PATTERN: /更新 \d{2}:\d{2}/, // 上下文简报元信息行更新时刻校验正则
  BRIEF_WORKSTREAM_COUNT_TEXT: "2 条主线", // 共享夹具上下文简报预期主线数量文案
  SANDBOX_WITH_TITLE_ID: "w-sb-dedup-titled", // 自带标题沙箱测试组件标识
  SANDBOX_WITH_TITLE_NAME: "极简模拟时钟", // 自带标题沙箱测试组件标题
  SANDBOX_WITH_TITLE_HTML: "<div><h2>极简模拟时钟</h2><span>12:00</span></div>", // 自带 h2 标题的沙箱片段
  SANDBOX_NO_TITLE_ID: "w-sb-dedup-plain", // 无标题沙箱测试组件标识
  SANDBOX_NO_TITLE_NAME: "自定义纯净指标", // 无标题沙箱测试组件预期保留外层顶标文案
  SANDBOX_NO_TITLE_HTML: '<div class="sd-bento-tile"><span class="sd-hero-value">42%</span></div>', // 纯指标无标题沙箱片段
  TOOL_SUMMARY_EXPECTED_TEXT: "已完成 2 步", // 终态多项完成工具步骤折叠按钮预期摘要文案
  TOOL_CALL_ID_1: "call-polish-1", // 工具步骤测试首条调用标识
  TOOL_CALL_ID_2: "call-polish-2", // 工具步骤测试次条调用标识
  TOOL_CALL_ID_3: "call-polish-3", // 工具步骤测试第三条涉锁跳过调用标识
  TOOL_CALL_ID_4: "call-polish-4", // 工具步骤测试第四条失败调用标识
  ASSISTANT_MSG_ID: "msg-polish-footer-1", // 底栏左撤销右评分测试助手消息标识
  ASSISTANT_TURN_ID: "turn-polish-footer-1", // 底栏左撤销右评分测试轮次标识
  ASSISTANT_REPLY_TEXT: "已完成桌面布局优化。", // 底栏左撤销右评分测试回复文案
  ASSISTANT_VISUAL_SCORE: 92, // 底栏左撤销右评分测试视觉评分样本
  STAGGER_MID_GRID: { x: 2, y: 1, w: 2, h: 2 }, // 验证 72ms 阶梯延迟使用的网格坐标
  STAGGER_CAPPED_GRID: { x: 8, y: 3, w: 2, h: 2 }, // 验证 240ms 上限封顶延迟使用的网格坐标
  EXPECTED_DELAY_ZERO: "0ms", // 原点卡片或减弱动效下预期的入场延迟变量值
  EXPECTED_DELAY_MID: "72ms", // 网格坐标 (2,1) 预期的入场延迟变量值
  EXPECTED_DELAY_CAPPED: "240ms", // 网格坐标 (8,3) 封顶预期的入场延迟变量值
  WIDGET_EYEBROW_SELECTOR: '[data-widget-eyebrow="true"]', // 小组件显式外层语义微标属性选择器
  GLASS_OPTICS_CSS_REL_PATH: "../../src/design-system/glassOptics.css", // 光学与错峰样式表相对当前集成测试文件的路径
  NATIVE_STAGGER_BLOCK_PATTERN:
    /\[data-render-surface="native"\]\s+\.sd-glass-card\.sd-widget-enter\s*\{[^}]*\}/, // 匹配原生渲染面归零入场错峰延迟规则块的正则
  NATIVE_STAGGER_ZERO_DECL: "animation-delay: 0ms;", // 原生渲染面预期归零入场错峰延迟的样式声明
  EXPECTED_COMPUTED_DELAY_ZERO: "0s", // CSSOM 计算样式归一化零入场延迟预期值
  MOCK_STAGGER_DECL: "animation-delay: var(--sd-enter-delay, 0ms);", // Mock 渲染面保留坐标错峰延迟的样式声明
} as const;

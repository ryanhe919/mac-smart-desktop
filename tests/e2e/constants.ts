// 定义 Playwright 业务全链路 E2E 测试使用的预设路由、选择器、坐标步长与断言常量。

/** 业务 E2E 测试使用的视口、预设路径、组件标识与拖拽参数常量集合。 */
export const E2E_CONSTANTS = {
  LIGHT_WARM_URL: "/?visualPreset=light-warm", // 亮色温暖波浪壁纸仿真预设访问路径
  VIEWPORT_WIDTH: 1440, // 基准桌面视口宽度像素值
  VIEWPORT_HEIGHT: 900, // 基准桌面视口高度像素值
  EXPECTED_WIDGET_COUNT: 5, // 共享夹具冷启动预期展示的桌面小组件总数
  PROJECT_WIDGET_ID: "w-project-pods", // 活跃项目舱小组件标识
  PROJECT_WIDGET_ARIA: "活跃项目", // 活跃项目舱无障碍区域名称
  PRIMARY_PROJECT_ID: "proj-smartdesktop", // 首条活跃项目行数据标识
  PRIMARY_PROJECT_PATH: "/Users/developer/Projects/SmartDesktop", // 首条活跃项目本地绝对路径
  PRIMARY_PROJECT_EDITOR_ID: "com.microsoft.VSCode", // 首条活跃项目偏好编辑器包标识
  PRIMARY_EDITOR_BTN_ARIA: "在编辑器中打开 SmartDesktop", // 首条项目行右侧编辑器快捷按钮无障碍标签
  PRIMARY_FOLDER_BTN_ARIA: "打开项目文件夹 SmartDesktop", // 首条项目行左侧蓝色文件夹按钮无障碍标签
  PRIMARY_ITERM_BTN_ARIA: "iTerm2 SmartDesktop", // 首条项目行右侧 iTerm2 按钮无障碍标签
  SECOND_PROJECT_ID: "proj-telemetry-api", // 次条活跃项目行数据标识
  SECOND_PROJECT_PATH: "/Users/developer/Projects/telemetry-api", // 次条活跃项目本地绝对路径
  OPEN_EDITOR_MENU_LABEL: "在编辑器中打开", // 右键菜单在编辑器中打开项目文案
  OPEN_LINKED_WEB_MENU_LABEL: "打开关联网页", // 右键菜单在浏览器中打开关联网页文案
  CANVAS_CMD_OPEN_DRAWER: "open_drawer", // 菜单栏下发打开历史收纳抽屉的画布指令枚举值
  CANVAS_CMD_ENTER_EDIT_MODE: "enter_edit_mode", // 菜单栏下发进入桌面编辑模式的画布指令枚举值
  PROJECT_PODS_TINT_HEX: "#0A84FF", // 常用项目模块预期上报的蓝宝石微染色值
  HOVERED_CARD_CLASS: "sd-widget-hovered", // 桌面常态悬浮小组件卡片挂载的缩放微光类名
  IDLE_CORNER_X: 2, // 将鼠标移离全部小组件的画布安全左上角横坐标
  IDLE_CORNER_Y: 2, // 将鼠标移离全部小组件的画布安全左上角纵坐标
  EXPECTED_POINTER_EVENTS_AUTO: "auto", // 常态无需预悬停即可直接单击按钮的预期 pointer-events 值
  EXPECTED_HOVER_SCALE: 1.02, // 桌面常态悬浮卡片预期的 CSS transform 缩放倍率
  HOVER_SCALE_TOLERANCE: 0.005, // 悬浮放大矩阵缩放系数允许的浮点误差
  UNSCALED_HIT_RECT_TOLERANCE_PX: 0.5, // 验证零双重缩放时热区宽高与未悬浮基础矩形允许的误差像素
  QUICK_NOTE_ARIA: "调试命令速记", // 速记便签文本域无障碍标签
  UPDATED_NOTE_TEXT: "pnpm --dir canvas build\n./scripts/test-e2e-visual.sh", // 便签持久化测试写入正文
  CONTEXT_MENU_WIDTH_PX: 188, // Apple 原生右键上下文菜单固定宽度像素值
  CONTEXT_MENU_RADIUS_CSS: "14px", // 右键上下文菜单预期圆角样式值
  CONTEXT_MENU_POSITION_CSS: "fixed", // 右键上下文菜单必须采用视口固定定位防止被画布裁切
  CONTEXT_MENU_SAFE_MARGIN_PX: 12, // 右键上下文菜单距离视口四边最小安全留白像素值
  CONTEXT_MENU_WIDTH_TOLERANCE_PX: 1.5, // 右键菜单宽度渲染测量允许像素误差
  HIT_REGION_HEIGHT_TOLERANCE_PX: 2.5, // 尺寸切换后热区高度同步允许像素误差
  MIN_RESIZE_HEIGHT_SHRINK_PX: 40, // 项目舱由大切换至中预期高度最小缩减像素
  DRAG_MOVE_DELTA_X_PX: 460, // 编辑态拖拽移动卡片的水平位移像素
  DRAG_MOVE_DELTA_Y_PX: 420, // 编辑态拖拽移动卡片至中下部开阔区的垂直位移像素
  DRAG_MOVE_MIN_SHIFT_X_PX: 200, // 拖拽移动落位后预期的最小水平位移像素
  DRAG_MOVE_MIN_SHIFT_Y_PX: 50, // 拖拽移动落位后预期的最小垂直位移像素
  RESIZE_HANDLE_DELTA_X_PX: 140, // 拖拽右下角缩放手柄的水平扩展像素
  RESIZE_HANDLE_DELTA_Y_PX: 120, // 拖拽右下角缩放手柄的垂直扩展像素
  RESIZE_MIN_GROWTH_PX: 60, // 手柄缩放落位后预期的宽高最小增长像素
  MOUSE_DRAG_STEPS: 12, // 模拟真实鼠标拖拽的分段移动步数
  EDIT_DESKTOP_MENU_LABEL: "编辑桌面…", // 右键菜单进入编辑模式文案
  UNLOCK_MENU_LABEL: "解除锁定", // 右键菜单解除已锁定卡片文案
  OPEN_FINDER_MENU_LABEL: "在 Finder 中打开", // 右键菜单项目舱专属打开 Finder 文案
  ARCHIVE_MENU_LABEL: "收纳到历史抽屉", // 右键菜单收纳归档文案
  SIZE_SMALL_LABEL: "小", // 右键菜单小尺寸档位文案
  SIZE_MEDIUM_LABEL: "中", // 右键菜单中尺寸档位文案
  SIZE_LARGE_LABEL: "大", // 右键菜单大尺寸档位文案
  EDIT_DONE_ARIA: "完成桌面编辑", // 编辑态顶部完成胶囊无障碍标签
  LOCK_BADGE_ARIA: "锁定小组件位置", // 编辑态未锁定圆标无障碍标签
  UNLOCK_BADGE_ARIA: "解锁小组件位置", // 编辑态已锁定圆标无障碍标签
  PROJECT_RESIZE_HANDLE_ARIA: "缩放小组件尺寸：活跃项目", // 项目舱右下角缩放手柄无障碍标签
  PRIMARY_PORT_BADGE_ARIA: "在浏览器打开端口 SmartDesktop :5173", // 项目舱首行活跃端口微标无障碍标签
  PRIMARY_PORT_URL: "http://localhost:5173", // 点击项目舱活跃端口微标预期跳转的本地地址
  PRIMARY_LINK_BADGE_ARIA: "在 Chrome 中打开关联网页 SmartDesktop github.com", // 项目舱首行外部关联域名微标无障碍标签
  PRIMARY_LINK_BADGE_TEXT: "github.com", // 项目舱首行外部关联域名微标预期精简文本
  PRIMARY_LINK_URL: "https://github.com/smartdesktop/smartdesktop", // 点击项目舱 github.com 微标预期跳转地址
  LOCALHOST_ONLY_PROJECT_ID: "proj-telemetry-api", // 仅含 localhost 关联链接的次条项目标识
  PROJECT_LINK_BADGE_SELECTOR: ".sd-project-link-badge", // 项目行外部关联域名微标胶囊的 CSS 选择器
  EDIT_DRAWER_ARIA: "切换历史收纳抽屉", // 编辑模式顶部历史收纳抽屉切换胶囊无障碍标签
  HISTORY_DRAWER_ARIA: "历史收纳抽屉", // 右侧历史收纳抽屉对话框无障碍标签
  HISTORY_DRAWER_HIT_ID: "sd-history-drawer", // 历史收纳抽屉同步原生玻璃背板池的热区标识
  HISTORY_DRAWER_CORNER_RADIUS: 22, // 历史收纳抽屉热区预期圆角像素值
  HISTORY_DRAWER_GLASS_STYLE: "regular", // 历史收纳抽屉热区预期原生玻璃样式
  ARCHIVED_BLOCKS_ID: "w-archived-blocks", // 共享夹具首条归档积木卡片标识
  ARCHIVED_BLOCKS_RESTORE_LOCKED_ARIA: "恢复并锁定小组件：本周交付进度", // 首条归档卡片锁定恢复按钮无障碍标签
  ARCHIVED_SANDBOX_DELETE_ARIA: "永久删除小组件：MVP 倒计时", // 次条归档卡片永久删除按钮无障碍标签
  INITIAL_ARCHIVED_CARD_COUNT: 2, // 共享夹具初始历史抽屉归档卡片数量
  EXPECTED_WIDGET_COUNT_AFTER_RESTORE: 6, // 恢复一张归档卡片后桌面预期活跃小组件总数
  DRAWER_EMPTY_TITLE: "暂无已收纳小组件", // 历史收纳抽屉清空后的预期空态提示文案
  ESCAPE_KEY: "Escape", // 逐层关闭浮层与编辑模式的键盘按键名
  FORBIDDEN_IDLE_TEXTS: ["桌面态", "刷新信号", "L 0.", "Mock 预览", "0,0", "4×3"] as const, // 纯净桌面常态严禁出现的调试文案与网格坐标列表
  PROMPT_BAR_ARIA: "Smart Prompt Bar 智能需求输入条", // Smart Prompt Bar 外层容器无障碍标签
  PROMPT_INPUT_ARIA: "输入你想新建或微调的小组件需求", // Smart Prompt Bar 输入框无障碍标签
  PROMPT_SUBMIT_ARIA: "提交小组件需求", // Smart Prompt Bar 提交按钮无障碍标签
  TWEAK_PROMPT_MENU_LABEL: "微调需求…", // 右键菜单微调组件需求入口文案
  LOCK_POSITION_MENU_LABEL: "锁定位置", // 右键菜单锁定未锁定小组件文案
  DEV_PORTS_WIDGET_ID: "w-dev-ports", // 本地端口雷达小组件标识
  QUICK_NOTE_WIDGET_ID: "w-quick-note", // 已锁定速记便签小组件标识
  PROMPT_NOTE_TEXT: "建一个发布前检查便签", // E2E 场景 1 生成便签 Schema 组件的需求文本
  PROMPT_BLOCKS_TEXT: "做一个交付里程碑清单卡片", // E2E 场景 1 生成通用积木 Schema 组件的需求文本
  PROMPT_SANDBOX_TEXT: "做一个 V1.0 发布倒计时卡片", // E2E 场景 1 生成隔离沙箱微组件的需求文本
  PROMPT_SANDBOX_WIDGET_ID: "w-prompt-3", // E2E 场景 1 第三条生成沙箱组件的确定性标识
  EXPECTED_COUNTDOWN_TEXT: "7d 00h", // 确定性夹具时间戳下沙箱倒计时预期展示文本
  EXPECTED_SANDBOX_DATE: "2026-12-29", // 确定性夹具时间戳下沙箱订阅系统日期预期文本
  EXPECTED_SANDBOX_ATTR: "allow-scripts", // 隔离沙箱 iframe 预期唯一 sandbox 属性值
  SANDBOX_BLOCKED_FETCH_URL: "https://example.com/blocked", // 验证严苛 CSP connect-src none 拦截的外网请求地址
  LOCK_STRESS_PROMPTS: [
    "做一个发布监控自定义卡片",
    "建一个回归排查便签",
    "做一个构建指标积木卡片",
    "做一个版本倒计时卡片",
  ] as const, // E2E 场景 2 触发多轮新增排布与腾挪的连续需求列表
  TWEAK_NOTE_NEW_CONTENT: "pnpm --dir canvas build && ./scripts/test-e2e-visual.sh", // E2E 场景 3 右键微调已锁定便签的新正文
  LOCK_GEOMETRY_TOLERANCE_PX: 0.5, // 验证锁定锚点绝对纹丝不动允许的像素浮点误差
  AI_REARRANGE_PROMPT: "帮我重新排布一下整个桌面小组件", // E2E 验证整桌重排走 layout-plan 的自然语言指令
  EDIT_BEAUTIFY_ARIA: "AI 美化布局", // 编辑模式顶部居中 AI 美化布局胶囊无障碍标签
  EXPECTED_REVIEW_STAGE_READY: "4", // 可视化审校状态胶囊完成态的阶段属性预期值
  EXPECTED_REVIEW_SCORE_TEXT: "94/100", // Mock 整桌美化布局完成后的视觉评分微胶囊预期文本
  FORBIDDEN_DUPLICATE_OVERVIEW_TEXT: "桌面总览", // 整桌重排后严禁误建重复桌面总览组件的文案
  CONTEXT_BRIEF_WIDGET_ID: "w-context-brief", // 左轨下方上下文简报组件标识
  INBOX_DOCK_WIDGET_ID: "w-inbox-dock", // 右轨窄方砖最近文件组件标识
  INBOX_FIRST_FILE_ID: "inbox-shot-01", // 共享夹具首条截图收件条目标识
  INBOX_FIRST_FILE_NAME: "Screenshot 2026-12-29 at 11.42.10.png", // 共享夹具首条截图文件名
  INBOX_FIRST_FILE_PATH: "/Users/developer/Desktop/Screenshot 2026-12-29 at 11.42.10.png", // 共享夹具首条截图绝对路径
  INBOX_QUICK_LOOK_BTN_ARIA: "快速预览 Screenshot 2026-12-29 at 11.42.10.png", // 窄方砖首条文件快速预览按钮无障碍标签
  INBOX_FINDER_BTN_ARIA: "在 Finder 中打开 Screenshot 2026-12-29 at 11.42.10.png", // 窄方砖首条文件浮囊 Finder 按钮无障碍标签
  INBOX_COPY_BTN_ARIA: "复制 Screenshot 2026-12-29 at 11.42.10.png", // 窄方砖首条文件浮囊复制路径按钮无障碍标签
  RAIL_ALIGN_TOLERANCE_PX: 2.0, // 验证 4-4-4 双轨左右边缘齐平允许的亚像素误差
  SCRAMBLE_DRAG_OFFSET_PX: 320, // 局部美化回归测试拖乱未锁定组件使用的像素位移步长
  ALL_FIXTURE_WIDGET_IDS: [
    "w-project-pods",
    "w-dev-ports",
    "w-context-brief",
    "w-inbox-dock",
    "w-quick-note",
  ] as const, // 共享夹具五张活跃小组件完整标识列表
  ASSISTANT_THREAD_ARIA: "AI 桌面助手对话流", // 悬浮对话助手面板无障碍区域名称
  ASSISTANT_THREAD_HIT_ID: "sd-assistant-thread", // 悬浮对话助手面板原生热区标识
  ASSISTANT_DESIGN_CLOCK_PROMPT: "设计一个带表盘的极简模拟时钟", // 对话助手新建模拟时钟自然语言测试指令
  ASSISTANT_CHIP_LABELS: ["定制工作台", "Git 冲刺看板", "番茄钟与待办", "美化桌面布局"] as const, // HUD 默认态由权威夹具动态推导的 4 枚创造导向建议芯片文案集合
  ASSISTANT_DEFAULT_PLACEHOLDER: "告诉我你的需求：定制实用小组件、搭一套工作台，或调整桌面布局…", // 创造导向默认占位文案
  ASSISTANT_PREFERENCE_PROMPT: "记住我偏好深色高信息密度布局，默认用 Cursor", // 触发偏好记忆保存工具的自然语言指令
  ASSISTANT_MEMORY_CHIP_SELECTOR: 'li[data-tool-name="save_user_preference"]', // 第十五号偏好记忆工具胶囊选择器
  ASSISTANT_MEMORY_CHIP_LABEL: "记住偏好设置", // 第十五号偏好记忆工具胶囊预期展示中文标签
  ASSISTANT_CONSULT_PROMPT: "有什么实用小组件灵感推荐给我吗", // 触发咨询回复并返回 3 枚提案胶囊的自然语言指令
  ASSISTANT_WORKBENCH_CREATE_PROMPT: "帮我定制工作台，新建实用创意小组件", // 触发互动专注冲刺工作台沙箱组件创建的指令
  ASSISTANT_PROPOSAL_CHIP_SELECTOR: ".sd-assistant-proposal-chip", // 助手气泡内一键创意提案胶囊选择器
  ASSISTANT_EXPECTED_PROPOSAL_COUNT: 3, // 咨询类回复预期渲染的一键创意提案胶囊数量
  ASSISTANT_AFTER_WORKBENCH_COUNT: 7, // 先点击提案新建组件再定制工作台后的预期活跃组件总数
  ASSISTANT_WORKBENCH_TITLE_SELECTOR: "[data-widget-id]:has(iframe)", // 隔离沙箱小组件宿主选择器
  ASSISTANT_WORKBENCH_CLOCK_ID: "#sd-wb-clock", // 互动专注冲刺工作台沙箱内倒计时读数元素选择器
  ASSISTANT_WORKBENCH_TOGGLE_ID: "#sd-wb-toggle", // 互动专注冲刺工作台沙箱内主强调按钮选择器
  ASSISTANT_WORKBENCH_RESET_ID: "#sd-wb-reset", // 互动专注冲刺工作台沙箱内次级重置按钮选择器
  ASSISTANT_WORKBENCH_REVIEW_TAB: '.sd-segmented-btn[data-mode="review"]', // 互动专注冲刺工作台分段控制器审校模式按钮选择器
  ASSISTANT_WORKBENCH_INITIAL_TIME: "25:00", // 互动工作台初始专注时长显示文案
  ASSISTANT_WORKBENCH_REVIEW_TIME: "10:00", // 切换审校分段后预期的时长显示文案
  ASSISTANT_WORKBENCH_START_LABEL: "开始专注", // 互动工作台主按钮初始文案
  ASSISTANT_WORKBENCH_PAUSE_LABEL: "暂停", // 点击主按钮后预期的暂停文案
  ASSISTANT_KEEP_CLOCK_PROMPT: "移除多余的组件，只保留带表盘的时钟", // 核心回归清理多余组件指令
  ASSISTANT_CONFIRM_LOCKED_LABEL: "确认一并处理", // 锁定二次确认卡主确认按钮文案
  ASSISTANT_KEEP_LOCKED_LABEL: "保持锁定", // 锁定二次确认卡次操作按钮文案
  ASSISTANT_UNDO_ARIA: "撤销此次桌面调整", // 助手气泡底栏一键撤销按钮无障碍标签
  ASSISTANT_UNDONE_LABEL: "已撤销", // 撤销完成后的禁用状态标签文案
  ASSISTANT_NEW_CHAT_ARIA: "开启新对话并清空历史", // 紧凑顶栏新对话清空按钮无障碍标签
  ASSISTANT_COLLAPSE_ARIA: "收起对话流面板", // 紧凑顶栏收起面板按钮无障碍标签
  ASSISTANT_EXPAND_ARIA: "展开 AI 桌面助手对话流", // 折叠态重展对话轻胶囊无障碍标签
  ASSISTANT_LOCKED_PROJECT_TITLE: "活跃项目", // 锁定确认卡中项目舱预期展示标题
  ASSISTANT_LOCKED_NOTE_TITLE: "调试命令速记", // 锁定确认卡中速记便签预期展示标题
  ASSISTANT_CLOCK_SELECTOR: '[data-widget-id^="w-clock-"]', // 新建模拟时钟组件宿主选择器
  ASSISTANT_AFTER_CLOCK_COUNT: 6, // 新建模拟时钟后的预期桌面活跃组件总数
  ASSISTANT_AFTER_UNLOCKED_CLEANUP_COUNT: 3, // 收纳未锁定项后保留时钟与两锁定项的总数
  ASSISTANT_ONLY_CLOCK_COUNT: 1, // 确认一并收纳锁定项后仅保留模拟时钟的总数
  ASSISTANT_WALLPAPER_PROMPT: "帮我换一张深色液态玻璃风格壁纸替换当前桌面背景", // E2E 触发对话壁纸生成替换的指令
  ASSISTANT_TRACE_SETTLED_SELECTOR: '.sd-assistant-trace[data-trace-mode="settled"]', // 完成后持久保留的思考与执行轨迹容器选择器
  ASSISTANT_TRACE_TOGGLE_SELECTOR: "button.sd-trace-toggle", // 轨迹折叠切换条按钮选择器
  ASSISTANT_TRACE_THINKING_SELECTOR: ".sd-trace-thinking", // 轨迹内思考过程文本区块选择器
  ASSISTANT_TRACE_STEP_SELECTOR: ".sd-trace-step", // 轨迹时间轴单步节点选择器
  ASSISTANT_TRACE_LOG_SELECTOR: ".sd-trace-log", // 轨迹时间轴工具子步骤日志选择器
  ASSISTANT_TOOL_SUMMARY_SELECTOR: 'button[data-tool-summary="completed"]', // 多步已完成工具步骤收束摘要按钮选择器
  ASSISTANT_CAPTURE_DESKTOP_CHIP_SELECTOR: 'li[data-tool-name="capture_desktop_snapshot"]', // 整桌美学检视工具胶囊选择器
  ASSISTANT_WALLPAPER_CHIP_SELECTOR: 'li[data-tool-name="generate_and_apply_wallpaper"]', // 生成并替换壁纸工具胶囊选择器
  ASSISTANT_WALLPAPER_GLYPH_SELECTOR: 'li[data-tool-name="generate_and_apply_wallpaper"] svg', // 壁纸工具胶囊内嵌 ImageFileIcon 图标选择器
  ASSISTANT_WALLPAPER_CHIP_LABEL: "生成并替换壁纸", // 第十三工具胶囊预期展示的中文标签文案
  ASSISTANT_WALLPAPER_INITIAL_TONE: "light", // 亮色暖壁纸预设初始 data-wallpaper-tone 属性值
  ASSISTANT_WALLPAPER_REPLACED_TONE: "dark", // 替换深色壁纸后预期的 data-wallpaper-tone 属性值
  REFLOW_EXPECTED_UNLOCKED_ATTR: "false", // 右键切尺寸后未锁定组件应保留的 data-locked 属性值
  REFLOW_MIN_HEIGHT_GROWTH_PX: 40, // 右轨端口组件由 M 扩至 L 预期的最小高度增长像素值
  REFLOW_MIN_NUDGE_Y_PX: 40, // 碰撞未锁定邻居向下局部轻推预期的最小纵向位移像素值
  REFLOW_SETTLE_WAIT_MS: 450, // 等待局部轻推 FLIP 动画落定后读取几何坐标的等待毫秒数
  RUST_PLUGIN_PROMPT: "做一个实时监控本机 CPU、内存与电池温度的 Rust 系统监控小组件", // 触发 Mock 生成待授权 Rust 插件与绑定沙箱组件的自然语言指令
  RUST_PLUGIN_TOOL_CHIP_SELECTOR: 'li[data-tool-name="design_rust_plugin_widget"]', // 对话助手第十四工具 Rust 插件编译胶囊选择器
  RUST_PLUGIN_GATE_PENDING_SELECTOR: '[data-plugin-gate-status="pending_approval"]', // 桌面待授权 Rust 插件液态玻璃门禁卡片选择器
  RUST_PLUGIN_REVIEW_BTN_SELECTOR: '[data-plugin-action="review"]', // Mock 预览琥珀浮带呼出 340px 安全审查浮层的按钮选择器
  RUST_PLUGIN_REVIEW_POPOVER_SELECTOR: "[data-plugin-review-popover]", // 340px 侧边安全审查与授权浮层选择器
  RUST_PLUGIN_SOURCE_TOGGLE_SELECTOR: '[data-plugin-source-toggle="true"]', // 待授权审查面板展开收起 Rust 源码预览按钮选择器
  RUST_PLUGIN_SOURCE_CODE_SELECTOR: ".sd-plugin-source-code", // 待授权卡片 SF Mono 源码预览代码块选择器
  RUST_PLUGIN_APPROVE_BTN_SELECTOR: '[data-plugin-action="approve"]', // 待授权卡片「批准并运行」主操作按钮选择器
  RUST_PLUGIN_REMOVE_BTN_SELECTOR: '[data-plugin-action="remove"]', // 待授权卡片「移除」清理操作按钮选择器
  RUST_PLUGIN_WIDGET_SELECTOR: '[data-widget-id^="w-rust-plugin-"]', // 绑定 Rust 插件的桌面沙箱小组件宿主选择器
  RUST_PLUGIN_SOURCE_SNIPPET: "fn main()", // 展开源码预览后预期可见的 Rust 入口函数片段
  RUST_PLUGIN_LIVE_CPU_TEXT: "24.6%", // 批准运行后由 plugin.signalUpdated 推送至沙箱的实时 CPU 指标
  RUST_PLUGIN_LIVE_MEM_TEXT: "18.4 GB", // 批准运行后由 plugin.signalUpdated 推送至沙箱的实时内存指标
  RUST_PLUGIN_LIVE_TEMP_TEXT: "48.2°C", // 批准运行后由 plugin.signalUpdated 推送至沙箱的实时温度指标
  RUST_PLUGIN_LIVE_BATTERY_TEXT: "电池 86%", // 批准运行后由 plugin.signalUpdated 推送至沙箱的实时电池指标
  RUST_PLUGIN_LIVE_DISK_TEXT: "磁盘可用 246 GB", // 批准运行后由 plugin.signalUpdated 推送至沙箱的实时磁盘指标
} as const;

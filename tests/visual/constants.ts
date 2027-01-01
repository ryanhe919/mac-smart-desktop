// 定义 Playwright Apple Liquid Glass 视觉回归测试的多分辨率视口、容差与十张基线截图常量。

/** 可视化回归测试的视口尺寸、容差阈值、预设路由与基线文件名常量集合。 */
export const VISUAL_CONSTANTS = {
  VIEWPORT_WIDTH: 1440, // 视觉基线验收标准 macOS 基准视口宽度像素值
  VIEWPORT_HEIGHT: 900, // 视觉基线验收标准 macOS 基准视口高度像素值
  MBP16_VIEWPORT_WIDTH: 1728, // MacBook Pro 16 英寸标准分辨率视口宽度像素值
  MBP16_VIEWPORT_HEIGHT: 1117, // MacBook Pro 16 英寸标准分辨率视口高度像素值
  DISPLAY_2K_VIEWPORT_WIDTH: 2560, // 外接 2K 显示器标准分辨率视口宽度像素值
  DISPLAY_2K_VIEWPORT_HEIGHT: 1440, // 外接 2K 显示器标准分辨率视口高度像素值
  MAX_DIFF_PIXEL_RATIO: 0.015, // 允许跨 macOS 版本 CJK 字体亚像素抗锯齿波动的最大像素差异比例阈值
  EXPECTED_WIDGET_COUNT: 5, // 桌面视觉基线预期完整渲染的小组件卡片数量
  LIGHT_SUBTLE_MAX_ALPHA: 0.2, // 亮色浅壁纸清玻璃卡片允许的最大底色不透明度上限
  OUTER_CORNER_RADIUS_CSS: "22px", // 桌面小组件与历史抽屉外层玻璃卡片预期同心圆角样式值
  MENU_WIDTH_PX: 188, // 右键上下文菜单预期固定宽度像素值
  MENU_CORNER_RADIUS_CSS: "14px", // 右键上下文菜单预期同心圆角样式值
  MENU_POSITION_CSS: "fixed", // 右键上下文菜单预期视口固定定位样式值
  MENU_SAFE_MARGIN_PX: 12, // 右键上下文菜单距离视口四边最小安全留白像素值
  MENU_ANCHOR_OFFSET_X: 200, // 打开右键上下文菜单时相对项目舱卡片左上角的水平偏移像素
  MENU_ANCHOR_OFFSET_Y: 110, // 打开右键上下文菜单时相对项目舱卡片左上角的垂直偏移像素
  DRAWER_WIDTH_PX: 320, // 右侧历史收纳抽屉预期固定宽度像素值
  DRAWER_EDGE_OFFSET_PX: 16, // 历史收纳抽屉距离视口边缘的预期安全留白像素值
  DRAWER_ARIA: "历史收纳抽屉", // 右侧历史收纳抽屉对话框无障碍标签
  DRAWER_CLOSE_ARIA: "关闭历史收纳抽屉", // 右侧历史收纳抽屉头部关闭按钮无障碍标签
  VIEW_DRAWER_MENU_LABEL: "查看历史收纳 (2)", // 右键菜单展开历史收纳抽屉项文案
  HOVER_OFFSET_X: 200, // 悬停常用项目卡片时相对左上角的水平偏移像素
  HOVER_OFFSET_Y: 20, // 悬停常用项目卡片顶部微标区以清晰呈现整卡缩放的垂直偏移像素
  HOVER_SETTLE_WAIT_MS: 260, // 等待 200ms 悬浮缩放缓动曲线完全落稳的附加毫秒数
  EXPECTED_HOVER_SCALE: 1.02, // 悬停态卡片预期的 CSS transform 缩放倍率
  EXPECTED_HOVER_SCALE_TOKEN: "1.02", // 悬停态计算样式 transform 矩阵字符串必须包含的缩放系数片段
  HOVER_SCALE_TOLERANCE: 0.002, // 悬停缩放矩阵落稳断言允许的浮点误差
  HOVERED_CARD_CLASS: "sd-widget-hovered", // 桌面常态小组件悬浮时挂载的缩放微光类名
  EDIT_DONE_TOP_PX: 16, // 编辑模式顶部完成胶囊预期距顶像素值
  EDIT_DONE_HEIGHT_PX: 34, // 编辑模式顶部完成胶囊预期高度像素值
  EDIT_LOCK_BADGE_SIZE_PX: 24, // 编辑模式左上角锁定圆标视觉直径像素值
  EDIT_RESIZE_HANDLE_SIZE_PX: 28, // 编辑模式右下角圆弧缩放手柄交互热区边长像素值
  GEOMETRY_TOLERANCE_PX: 1.5, // 截图前几何尺寸断言允许的浮点像素误差
  PROJECT_WIDGET_ID: "w-project-pods", // 悬停、右键菜单与编辑模式视觉用例目标项目舱标识
  PROJECT_WIDGET_ARIA: "活跃项目", // 右键菜单与编辑模式视觉用例触发的目标项目舱卡片
  EDIT_DESKTOP_MENU_LABEL: "编辑桌面…", // 右键菜单进入桌面编辑模式项文案
  MENU_XL_SIZE_LABEL: "超大", // 右键菜单超大尺寸档位单选项文案
  MENU_EXPORT_WIDGET_LABEL: "导出此小组件…", // 右键菜单导出单张小组件方案包项文案
  EDIT_DONE_ARIA: "完成桌面编辑", // 编辑模式顶部完成胶囊无障碍标签
  PROMPT_BAR_ARIA: "Smart Prompt Bar 智能需求输入条", // Smart Prompt Bar 外层容器无障碍标签
  PROMPT_INPUT_ARIA: "输入你想新建或微调的小组件需求", // Smart Prompt Bar 输入框无障碍标签
  PROMPT_SUBMIT_ARIA: "提交小组件需求", // Smart Prompt Bar 提交按钮无障碍标签
  PROMPT_FOCUS_SETTLE_MS: 220, // 等待输入框 140ms 聚焦边框与阴影过渡动画落稳的毫秒数
  SANDBOX_COUNTDOWN_PROMPT: "做一个 V1.0 发布倒计时卡片", // 视觉基线生成倒计时沙箱微组件的需求文案
  SANDBOX_WIDGET_ID: "w-prompt-1", // 视觉用例首个生成沙箱微组件的确定性标识
  EXPECTED_SANDBOX_COUNTDOWN: "7d 00h", // 确定性时间下沙箱微组件倒计时预期展示文案
  EXPECTED_SANDBOX_DATE: "2026-12-29", // 确定性时间下沙箱微组件日期徽章预期展示文案
  EXPECTED_WITH_SANDBOX_COUNT: 6, // 生成沙箱微组件后桌面预期小组件总数
  PROMPT_BAR_MAX_WIDTH_PX: 682, // 底部悬浮输入条容器最大允许宽度像素
  RENDER_SURFACE_NATIVE: "native", // 真机原生玻璃融合通道根属性标记值
  RENDER_SURFACE_MOCK: "mock", // 浏览器或降级清玻璃通道根属性标记值
  REDUCED_TRANSPARENCY_FALSE: "false", // 正常透明态根属性标记值
  REDUCED_TRANSPARENCY_TRUE: "true", // 系统降低透明度根属性标记值
  OVERLAY_BLUR_TOKEN: "blur(28px)", // 浮层磨砂遮蔽层计算 backdropFilter 必须包含的模糊半径片段
  TRANSPARENT_BG_CSS: "rgba(0, 0, 0, 0)", // 真机 native 模式下桌面底层卡片预期完全透明背景值
  STYLE_NONE: "none", // 关闭模糊滤镜或文字阴影时的标准计算样式值
  OVERLAY_ALPHA_PRECISION_DIGITS: 2, // 校验 8 位量化 CSS 透明度的小数精度位数
  MENU_OVERLAY_MIN_ALPHA: 0.8, // 右键上下文菜单磨砂遮蔽最低允许不透明度红线
  MENU_OVERLAY_EXACT_ALPHA: 0.84, // 右键上下文菜单磨砂遮蔽精确预期不透明度
  DRAWER_OVERLAY_MIN_ALPHA: 0.74, // 历史收纳抽屉磨砂遮蔽最低允许不透明度红线
  DRAWER_OVERLAY_EXACT_ALPHA: 0.78, // 历史收纳抽屉磨砂遮蔽精确预期不透明度
  PILL_OVERLAY_MIN_ALPHA: 0.74, // 顶层悬浮胶囊磨砂遮蔽最低允许不透明度红线
  PILL_OVERLAY_EXACT_ALPHA: 0.76, // 顶层悬浮胶囊磨砂遮蔽精确预期不透明度
  OPAQUE_ALPHA: 1, // 降透明实面模式下的完全不透明度数值
  LIGHT_REDUCED_MENU_RGB: "rgb(252, 252, 253)", // 亮色降透明右键菜单不透明实面计算背景色（#FCFCFD）
  DARK_REDUCED_MENU_RGB: "rgb(35, 38, 45)", // 暗色降透明右键菜单不透明实面计算背景色（#23262D）
  SUBTLE_CARD_SELECTOR: ".sd-glass-subtle", // 桌面底层清玻璃小组件选择器
  CONTEXT_MENU_SELECTOR: ".sd-context-menu", // 右键上下文菜单容器选择器
  HISTORY_DRAWER_SELECTOR: ".sd-history-drawer", // 历史收纳抽屉容器选择器
  EDIT_DONE_PILL_SELECTOR: ".sd-edit-done-pill", // 编辑模式顶部悬浮胶囊选择器
  PROMPT_BAR_SELECTOR: ".sd-prompt-bar", // HUD 底部 Smart Prompt Bar 顶层悬浮胶囊选择器
  ASSISTANT_THREAD_SELECTOR: ".sd-assistant-thread", // 悬浮对话助手面板外层容器选择器
  ASSISTANT_HEADER_SELECTOR: ".sd-assistant-header", // 悬浮对话助手面板 38px 紧凑顶栏选择器
  ASSISTANT_CONFIRM_CARD_SELECTOR: ".sd-locked-confirm-card", // 锁定组件二次确认卡容器选择器
  ASSISTANT_TOOL_CHIP_SELECTOR: ".sd-tool-chip", // 对话工具步骤胶囊选择器
  ASSISTANT_USER_MSG_SELECTOR: ".sd-assistant-msg--user", // 用户消息气泡选择器
  ASSISTANT_BOT_MSG_SELECTOR: ".sd-assistant-msg--assistant", // 助手消息气泡选择器
  ASSISTANT_THREAD_ARIA: "AI 桌面助手对话流", // 悬浮对话助手面板无障碍名称
  ASSISTANT_THREAD_HIT_ID: "sd-assistant-thread", // 悬浮对话助手面板原生热区标识
  ASSISTANT_THREAD_MAX_WIDTH_PX: 682, // 悬浮对话助手面板最大宽度像素上限
  ASSISTANT_THREAD_MAX_HEIGHT_PX: 362, // 悬浮对话助手面板在 900px 视口下的最大高度上限（min(44vh, 360px)）
  ASSISTANT_THREAD_MIN_VIEWPORT_OPEN_RATIO: 0.56, // 面板高度受 min(44vh, 360px) 约束后至少留出的桌面视野比例
  ASSISTANT_THREAD_MIN_TOP_CLEARANCE_RATIO: 0.5, // 含底部输入条整栈之上的最小桌面净空比例
  ASSISTANT_HEADER_HEIGHT_PX: 38, // 悬浮对话面板紧凑顶栏预期高度像素值
  ASSISTANT_MSG_RADIUS_CSS: "12px", // 用户与助手消息气泡同心圆角预期值
  ASSISTANT_CONFIRM_RADIUS_CSS: "10px", // 锁定二次确认卡同心圆角预期值
  ASSISTANT_TOOL_CHIP_HEIGHT_PX: 20, // 工具步骤胶囊预期高度像素值
  ASSISTANT_CONFIRM_BTN_HEIGHT_PX: 26, // 锁定二次确认卡操作胶囊预期高度像素值
  ASSISTANT_BAR_GAP_PX: 10, // 对话面板底缘与 SmartPromptBar 顶缘预期间距像素值
  ASSISTANT_LIGHT_REDUCED_BG_RGB: "rgb(252, 252, 253)", // 亮色降透明对话面板实面计算背景色（#FCFCFD）
  ASSISTANT_DARK_REDUCED_BG_RGB: "rgb(35, 38, 45)", // 暗色降透明对话面板实面计算背景色（#23262D）
  ASSISTANT_PLACEHOLDER: "告诉我你的需求：定制实用小组件、搭一套工作台，或调整桌面布局…", // 创造导向默认占位提示文案
  ASSISTANT_SUGGESTION_LABELS: [
    "定制工作台",
    "Git 冲刺看板",
    "番茄钟与待办",
    "美化桌面布局",
  ] as const, // HUD 默认态由共享夹具动态推导出的 4 枚创造导向建议芯片预期文案列表
  ASSISTANT_CONSULT_PROMPT: "有什么实用小组件灵感推荐给我吗", // 触发提案胶囊视觉红线核验的咨询指令
  ASSISTANT_PROPOSAL_CHIP_SELECTOR: ".sd-assistant-proposal-chip", // 助手气泡内一键创意提案胶囊选择器
  ASSISTANT_PROPOSAL_HEIGHT_PX: 24, // 提案胶囊预期固定高度像素值
  ASSISTANT_PROPOSAL_RADIUS_CSS: "9999px", // 提案胶囊预期全圆角样式值
  ASSISTANT_PROPOSAL_EXPECTED_COUNT: 3, // 咨询类回复预期渲染的提案胶囊数量
  SANDBOX_INTERACTIVE_PRIMITIVES: [
    "sd-btn",
    "sd-btn-primary",
    "sd-icon-btn",
    "sd-input",
    "sd-segmented",
    "sd-segmented-btn",
    "sd-segmented-btn--active",
    "sd-row",
    "sd-badge",
    "sd-divider",
    "sd-empty",
  ] as const, // 沙箱 iframe 内必须满足零二次模糊红线的全部 11 项 Liquid Glass 交互原语类名
  ASSISTANT_CLEANUP_PROMPT: "移除多余的组件，只保留带表盘的时钟", // 触发工具步骤与锁定二次确认卡视觉验收的指令
  NESTED_CARD_PILL_SELECTOR: ".sd-glass-card .sd-glass-pill", // 玻璃卡片内部嵌套次级胶囊选择器
  NESTED_PILL_IN_PILL_SELECTOR: ".sd-glass-pill .sd-glass-pill", // 顶层悬浮胶囊内部嵌套次级胶囊选择器
  QUICK_NOTE_WIDGET_ID: "w-quick-note", // 快捷便签全出血视觉校验目标组件标识
  CONTEXT_BRIEF_META_SELECTOR: ".sd-brief-meta", // 上下文简报紧凑元信息行选择器
  BRIEF_META_REGEX: /更新 \d{2}:\d{2}/, // 上下文简报元信息行更新时刻正则
  ZERO_PX_CSS: "0px", // 全出血便签外层宿主卡片预期零内边距样式值
  POINTER_ACTIVE_ATTR: "data-pointer-active", // 指针跟随高光激活数据属性名
  POINTER_ACTIVE_TRUE: "true", // 指针跟随高光激活属性值
  PTR_X_CSS_VAR: "--sd-ptr-x", // 指针高光水平相对坐标运行时 CSS 变量名
  PTR_Y_CSS_VAR: "--sd-ptr-y", // 指针高光垂直相对坐标运行时 CSS 变量名
  SANDBOX_EYEBROW_ICON_SELECTOR: ".sd-eyebrow-icon-sandbox", // 沙箱外层顶标图标选择器
  WIDGET_EYEBROW_SELECTOR: '[data-widget-eyebrow="true"]', // 小组件外层语义微标显式属性选择器
  WIDGET_BODY_SELECTOR: "[data-widget-body]", // 小组件主体容器选择器
  ASSISTANT_TOOL_SUMMARY_SELECTOR: 'button[data-tool-summary="completed"]', // 对话助手已完成多步折叠摘要胶囊选择器
  ASSISTANT_TRACE_SELECTOR: '.sd-assistant-trace[data-trace-mode="settled"]', // 对话助手持久化思考与执行轨迹容器选择器
  ASSISTANT_TRACE_TOGGLE_SELECTOR: "button.sd-trace-toggle", // 对话助手轨迹折叠切换条按钮选择器
  ASSISTANT_TRACE_THINKING_SELECTOR: ".sd-trace-thinking", // 对话助手轨迹内思考过程区块选择器
  ASSISTANT_TRACE_TOOL_SELECTOR: ".sd-trace-tool", // 对话助手轨迹内工具执行明细行选择器
  ASSISTANT_TRACE_LOG_SELECTOR: ".sd-trace-log", // 对话助手轨迹内工具子步骤日志选择器
  ASSISTANT_TRACE_CURSOR_SELECTOR: ".sd-trace-cursor", // 对话助手流式思考末尾光标选择器
  ASSISTANT_TRACE_TOGGLE_HEIGHT_PX: 24, // 轨迹折叠切换条预期固定高度像素值
  ASSISTANT_TRACE_RADIUS_CSS: "10px", // 轨迹外框预期同心圆角样式值
  ASSISTANT_TRACE_LIGHT_REDUCED_BG_RGB: "rgb(237, 240, 244)", // 亮色降透明轨迹外框不透明实面计算色（#EDF0F4）
  ASSISTANT_TRACE_DARK_REDUCED_BG_RGB: "rgb(30, 33, 40)", // 暗色降透明轨迹外框不透明实面计算色（#1E2128）
  ASSISTANT_TRACE_TOGGLE_LIGHT_REDUCED_BG_RGB: "rgb(230, 235, 242)", // 亮色降透明轨迹切换条实面计算色（#E6EBF2）
  ASSISTANT_TRACE_TOGGLE_DARK_REDUCED_BG_RGB: "rgb(48, 51, 58)", // 暗色降透明轨迹切换条实面计算色（#30333A）
  ASSISTANT_TRACE_THINKING_LIGHT_REDUCED_BG_RGB: "rgb(255, 255, 255)", // 亮色降透明思考浅底块实面计算色（#FFFFFF）
  ASSISTANT_TRACE_THINKING_DARK_REDUCED_BG_RGB: "rgb(27, 29, 34)", // 暗色降透明思考浅底块实面计算色（#1B1D22）
  ASSISTANT_SKIPPED_CHIP_SELECTOR: '[data-tool-status="skipped_locked"]', // 对话助手涉锁跳过警示胶囊选择器
  ASSISTANT_UNDO_BTN_SELECTOR: ".sd-assistant-undo-btn", // 对话助手底栏左侧撤销按钮选择器
  ASSISTANT_SCORE_BADGE_SELECTOR: ".sd-assistant-msg-score", // 对话助手底栏右侧视觉评分徽章选择器
  EDIT_BEAUTIFY_PILL_SELECTOR: ".sd-edit-beautify-pill", // 编辑态顶部左侧 AI 美化布局胶囊选择器
  EDIT_DONE_PRIMARY_SELECTOR: ".sd-edit-done-pill--primary", // 编辑态顶部中间主视觉完成胶囊选择器
  EDIT_DRAWER_PILL_SELECTOR: ".sd-edit-drawer-pill", // 编辑态顶部右侧轻量化抽屉胶囊选择器
  DEV_PORT_FIRST_COPY_ARIA: "复制 http://localhost:5173", // 本地端口雷达首行复制按钮无障碍标签
  DATA_COPIED_ATTR: "data-copied", // 复制微确认生效时按钮挂载的数据属性名
  COPIED_BTN_CLASS: "sd-quick-btn--copied", // 复制微确认生效时快捷按钮挂载的翡翠样式类名
  ESCAPE_KEY: "Escape", // 关闭抽屉或退出编辑态使用的按键名称
  PRESETS: {
    LIGHT_WARM: "/?visualPreset=light-warm", // 亮色外观配温暖米色波浪壁纸预设路由
    DARK_WAVE: "/?visualPreset=dark-wave", // 暗色外观配深邃夜色波浪壁纸预设路由
    LIGHT_REDUCED: "/?visualPreset=light-reduced", // 亮色外观开启降低透明度与减弱动效预设路由
    DARK_REDUCED: "/?visualPreset=dark-reduced", // 暗色外观开启降低透明度与减弱动效预设路由
  },
  BASELINES: {
    LIGHT_WARM: "desktop-light-warm.png", // 亮色温暖壁纸桌面常态视觉基线文件名
    DARK_WAVE: "desktop-dark-wave.png", // 暗色深邃壁纸桌面常态视觉基线文件名
    LIGHT_REDUCED: "desktop-light-reduced.png", // 亮色降低透明度无障碍降级态基线文件名
    DARK_REDUCED: "desktop-dark-reduced.png", // 暗色降低透明度无障碍降级态基线文件名
    CONTEXT_MENU: "desktop-context-menu.png", // 亮色壁纸右键上下文菜单展开态基线文件名
    EDIT_MODE: "desktop-edit-mode.png", // 亮色壁纸桌面编辑模式基线文件名
    WIDGET_HOVER: "desktop-widget-hover.png", // 亮色壁纸桌面卡片悬浮 1.02x 放大与微光态基线文件名
    HISTORY_DRAWER: "desktop-history-drawer.png", // 亮色温暖壁纸下右侧历史收纳抽屉展开态基线文件名
    MBP16_1728: "desktop-1728x1117.png", // MacBook Pro 16 英寸 1728×1117 分辨率视觉基线文件名
    DISPLAY_2K_2560: "desktop-2560x1440.png", // 外接 2K 显示器 2560×1440 分辨率视觉基线文件名
    HUD_PROMPT_BAR: "desktop-hud-prompt-bar.png", // HUD 浮现态与底部 Floating Pill Glass 智能输入条基线文件名
    SANDBOX_LIGHT: "desktop-sandbox-light.png", // 亮色暖壁纸下新生成沙箱微组件与原生组件同屏融合基线文件名
    SANDBOX_DARK: "desktop-sandbox-dark.png", // 暗色波浪壁纸下新生成沙箱微组件与原生组件暗色融合基线文件名
    ASSISTANT_THREAD_LIGHT: "desktop-assistant-thread-light.png", // 亮色暖壁纸下悬浮对话面板与涉锁确认卡基线文件名
    ASSISTANT_THREAD_DARK: "desktop-assistant-thread-dark.png", // 暗色波浪壁纸下悬浮对话面板与涉锁确认卡基线文件名
  },
} as const;

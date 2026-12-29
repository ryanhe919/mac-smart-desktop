// 定义 Playwright Apple Liquid Glass 视觉回归测试的多分辨率视口、容差与十张基线截图常量。

/** 可视化回归测试的视口尺寸、容差阈值、预设路由与基线文件名常量集合。 */
export const VISUAL_CONSTANTS = {
  VIEWPORT_WIDTH: 1440, // 视觉基线验收标准 macOS 基准视口宽度像素值
  VIEWPORT_HEIGHT: 900, // 视觉基线验收标准 macOS 基准视口高度像素值
  MBP16_VIEWPORT_WIDTH: 1728, // MacBook Pro 16 英寸标准分辨率视口宽度像素值
  MBP16_VIEWPORT_HEIGHT: 1117, // MacBook Pro 16 英寸标准分辨率视口高度像素值
  DISPLAY_2K_VIEWPORT_WIDTH: 2560, // 外接 2K 显示器标准分辨率视口宽度像素值
  DISPLAY_2K_VIEWPORT_HEIGHT: 1440, // 外接 2K 显示器标准分辨率视口高度像素值
  MAX_DIFF_PIXEL_RATIO: 0.005, // 允许字体亚像素抗锯齿波动的最大像素差异比例阈值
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
  EDIT_DONE_ARIA: "完成桌面编辑", // 编辑模式顶部完成胶囊无障碍标签
  PROMPT_BAR_ARIA: "Smart Prompt Bar 智能需求输入条", // Smart Prompt Bar 外层容器无障碍标签
  PROMPT_INPUT_ARIA: "输入你想新建或微调的小组件需求", // Smart Prompt Bar 输入框无障碍标签
  PROMPT_SUBMIT_ARIA: "提交小组件需求", // Smart Prompt Bar 提交按钮无障碍标签
  SANDBOX_COUNTDOWN_PROMPT: "做一个 V1.0 发布倒计时卡片", // 视觉基线生成倒计时沙箱微组件的需求文案
  SANDBOX_WIDGET_ID: "w-prompt-1", // 视觉用例首个生成沙箱微组件的确定性标识
  EXPECTED_SANDBOX_COUNTDOWN: "7d 00h", // 确定性时间下沙箱微组件倒计时预期展示文案
  EXPECTED_SANDBOX_DATE: "2026-12-29", // 确定性时间下沙箱微组件日期徽章预期展示文案
  EXPECTED_WITH_SANDBOX_COUNT: 6, // 生成沙箱微组件后桌面预期小组件总数
  PROMPT_BAR_MAX_WIDTH_PX: 682, // 底部悬浮输入条容器最大允许宽度像素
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
  },
} as const;

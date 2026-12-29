// 定义 SmartDesktop Web 画布全局共享的界面标识与展示文案常量。

/** 画布根节点、键盘交互与状态展示文案常量集合。 */
export const CANVAS_CONSTANTS = {
  ROOT_ELEMENT_ID: "root", // React 画布挂载的宿主根节点元素 ID
  APP_TITLE: "SmartDesktop", // 应用主标题标识
  HUD_DISMISS_KEY: "Escape", // 退出 HUD 浮现态回归桌面层的快捷键名称
  LOADING_TEXT: "正在连接原生桌面…", // 初始化等待原生状态快照时的提示文案
  EMPTY_WIDGETS_TEXT: "当前桌面暂无活跃小组件", // 活跃组件列表为空时的占位文案
  HUD_PROMPT_HINT: "SmartDesktop HUD · 按 Esc 或点击空白背板返回桌面层", // HUD 底部控制胶囊的引导文案
  HUD_DISMISS_LABEL: "返回桌面", // HUD 底部控制胶囊退出按钮文案
  REFRESH_SIGNALS_LABEL: "刷新信号", // 触发本地信号立即刷新的按钮文案
  REFRESHING_SIGNALS_LABEL: "刷新中…", // 信号刷新执行期间的按钮文案
  MOCK_PREVIEW_BADGE: "Mock 预览", // 浏览器独立预览控制条的模式徽标文案
  TOGGLE_LOCK_ARIA_LOCK: "锁定小组件位置", // 锁定按钮的无障碍操作标签
  TOGGLE_LOCK_ARIA_UNLOCK: "解锁小组件位置", // 解锁按钮的无障碍操作标签
  REDUCED_TRANSPARENCY_LABEL: "降透明", // 系统降低透明度状态的紧凑标签
  REDUCED_MOTION_LABEL: "减动效", // 系统减弱动效状态的紧凑标签
  SANDBOX_BADGE_LABEL: "沙箱微组件", // 沙箱渲染模式小组件的来源标签
  BLOCKS_BADGE_LABEL: "积木组件", // 通用声明式积木小组件的来源标签
  NO_DATA_FALLBACK: "暂无实时信号数据", // 对应信号列表为空时的默认占位文案
  BYTES_PER_KB: 1024, // 文件体积千字节换算基数
  BYTES_PER_MB: 1048576, // 文件体积兆字节换算基数
  LUMINANCE_DECIMALS: 2, // 壁纸亮度显示保留的小数位数
  MAX_PREVIEW_ITEMS: 3, // M0 验证卡片内嵌列表默认最多展示条目数
  PREVIEW_TOP_OFFSET_PX: 24, // 顶部状态条距离视口顶边的安全像素距离
  PREVIEW_BOTTOM_OFFSET_PX: 24, // 底部悬浮胶囊距离视口底边的安全像素距离
  PREVIEW_STACK_GAP_PX: 10, // 底部悬浮控制条之间的垂直间距像素值
} as const;

/** 窗口双态展示文案映射表。 */
export const WINDOW_MODE_LABELS = {
  desktop: "桌面态", // 静默桌面层模式文案
  hud: "HUD 浮现态", // 顶层浮现交互模式文案
} as const;

/** 系统明暗外观展示文案映射表。 */
export const APPEARANCE_LABELS = {
  dark: "暗色", // 暗色系统外观文案
  light: "亮色", // 亮色系统外观文案
} as const;

/** 壁纸色调分类展示文案映射表。 */
export const WALLPAPER_TONE_LABELS = {
  dark: "深壁纸", // 深色调壁纸分类文案
  light: "浅壁纸", // 浅色调壁纸分类文案
  vibrant: "高彩壁纸", // 高饱和渐变壁纸分类文案
} as const;

/** 桥接运行模式展示文案映射表。 */
export const BRIDGE_MODE_LABELS = {
  native: "macOS 原生", // 运行在真实 WKWebView 原生壳内的模式文案
  mock: "浏览器 Mock", // 运行在独立浏览器调试桩的模式文案
} as const;

/** 组件锁定状态展示文案映射表。 */
export const WIDGET_LOCK_LABELS = {
  locked: "已锁定", // 锚点锁定状态标签
  unlocked: "自动排布", // 未锁定可自动排布状态标签
} as const;

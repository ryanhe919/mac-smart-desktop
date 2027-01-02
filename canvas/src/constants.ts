// 定义 SmartDesktop Web 画布全局共享的界面标识、视觉验收预设与展示文案常量。
import type { ThemeState } from "@bridge/types";

/** 浏览器 Mock 视觉验收预设键名联合类型。 */
export type VisualPresetId = "light-warm" | "dark-wave" | "light-reduced" | "dark-reduced";

/** 单个视觉验收预设包含的主题参数与仿真壁纸背景配置。 */
export interface VisualPresetConfig {
  readonly id: VisualPresetId;
  readonly theme: ThemeState;
  readonly wallpaperBackground: string;
}

/** 画布根节点、键盘交互、热区标识与状态展示文案常量集合。 */
export const CANVAS_CONSTANTS = {
  ROOT_ELEMENT_ID: "root", // React 画布挂载的宿主根节点元素 ID
  APP_TITLE: "SmartDesktop", // 应用主标题标识
  HUD_DISMISS_KEY: "Escape", // 退出 HUD 浮现态或桌面编辑模式的快捷键名称
  IME_COMPOSING_KEY_CODE: 229, // 中文等输入法组合态按键码，用于 Level 0 防误关守卫
  LOADING_TEXT: "正在连接原生桌面…", // 初始化等待原生状态快照时的提示文案
  EMPTY_WIDGETS_TEXT: "当前桌面暂无活跃小组件", // 活跃组件列表为空时的占位文案
  HUD_PROMPT_HINT: "SmartDesktop HUD · 按 Esc 或点击空白背板返回桌面层", // HUD 底部控制胶囊的引导文案
  HUD_DISMISS_LABEL: "返回桌面", // HUD 底部控制胶囊退出按钮文案
  HUD_DRAWER_LABEL: "抽屉", // HUD 底部控制条打开历史收纳抽屉的紧凑按钮文案
  HUD_DRAWER_ARIA_LABEL: "打开历史收纳抽屉", // HUD 底部控制条抽屉按钮无障碍标签
  HUD_BACKDROP_ARIA_LABEL: "点击空白背板返回桌面", // HUD 全屏轻虚化背板按钮的无障碍标签
  HUD_BAR_HIT_ID: "sd-hud-bar", // HUD 底部胶囊同步至原生玻璃背板池的稳定标识
  MOCK_PREVIEW_BADGE: "Mock 预览", // 浏览器独立预览控制条的模式徽标文案
  MOCK_BAR_HIT_ID: "sd-mock-preview-bar", // Mock 预览控制条同步至热区层的稳定标识
  TOGGLE_LOCK_ARIA_LOCK: "锁定小组件位置", // 锁定按钮的无障碍操作标签
  TOGGLE_LOCK_ARIA_UNLOCK: "解锁小组件位置", // 解锁按钮的无障碍操作标签
  EDIT_DONE_LABEL: "完成", // 桌面编辑模式顶部居中极简完成胶囊文案
  EDIT_DONE_ARIA_LABEL: "完成桌面编辑", // 桌面编辑模式完成胶囊无障碍标签
  EDIT_DONE_HIT_ID: "sd-edit-done", // 桌面编辑模式完成胶囊同步至原生玻璃背板池的稳定标识
  EDIT_BEAUTIFY_LABEL: "AI 美化布局", // 桌面编辑模式顶部居中 AI 美化布局胶囊文案
  EDIT_BEAUTIFY_BUSY_LABEL: "美化中…", // 桌面编辑模式 AI 美化布局执行中的按钮文案
  EDIT_BEAUTIFY_ARIA_LABEL: "AI 美化布局", // 桌面编辑模式 AI 美化布局胶囊无障碍标签
  EDIT_BEAUTIFY_HIT_ID: "sd-edit-beautify", // 桌面编辑模式 AI 美化布局胶囊同步至原生玻璃背板池的稳定标识
  EDIT_BEAUTIFY_PROMPT: "帮我美化并整理桌面布局", // 点击编辑态 AI 美化布局胶囊提交的标准自然语言指令
  EDIT_DRAWER_LABEL: "抽屉", // 桌面编辑模式顶部历史收纳抽屉切换胶囊文案
  EDIT_DRAWER_ARIA_LABEL: "切换历史收纳抽屉", // 桌面编辑模式顶部历史抽屉胶囊无障碍标签
  EDIT_DRAWER_HIT_ID: "sd-edit-drawer", // 桌面编辑模式历史抽屉胶囊同步至原生玻璃背板池的稳定标识
  EDIT_SCRIM_HIT_ID: "sd-edit-scrim", // 桌面编辑模式透明空白退出层的热区稳定标识
  EDIT_EXIT_BACKDROP_ARIA: "点击空白桌面退出编辑模式", // 编辑态透明空白点击退出层无障碍标签
  EDIT_DONE_TOP_OFFSET_PX: 16, // 编辑模式完成胶囊距离视口顶边的安全像素距离
  DESKTOP_STATUS_TOP_OFFSET_PX: 16, // 桌面常态 AI 审校状态浮标距离视口顶边的安全像素距离
  DESKTOP_STATUS_HIT_ID: "sd-desktop-planner-status", // 桌面常态可点击状态与待确认提醒胶囊的热区稳定标识
  DESKTOP_STATUS_ACTION_HINT: "点击查看", // 桌面常态后台执行状态胶囊右侧的可点击提示文案
  DESKTOP_STATUS_VIEW_HINT: "查看对话", // 桌面常态完成态评分胶囊右侧的查看对话提示文案
  DESKTOP_LOCKED_CONFIRM_LABEL: "AI 请求确认锁定组件 · 点击查看", // 桌面常态存在待确认涉锁操作时的琥珀提醒胶囊文案
  DESKTOP_LOCKED_CONFIRM_DISMISS_ARIA: "关闭锁定组件待确认提醒", // 桌面常态涉锁待确认提醒胶囊关闭按钮无障碍标签
  DESKTOP_ERROR_DISMISS_ARIA: "关闭规划错误提示", // 桌面常态 AI 规划报错浮标关闭按钮的无障碍标签
  EMPTY_DESKTOP_PILL_HIT_ID: "sd-empty-desktop-pill", // 桌面零活跃组件空态恢复轻胶囊的稳定热区标识
  EMPTY_DESKTOP_OPEN_DRAWER_PREFIX: "桌面已清空 · 打开历史抽屉 (", // 存在归档组件时桌面零组件恢复胶囊前缀文案
  EMPTY_DESKTOP_OPEN_DRAWER_SUFFIX: ")", // 存在归档组件时桌面零组件恢复胶囊后缀文案
  EMPTY_DESKTOP_OPEN_ASSISTANT_LABEL: "桌面暂无小组件 · 打开 AI 助手新建", // 无归档组件时桌面零组件恢复胶囊文案
  PILL_CORNER_RADIUS_PX: 9999, // 全胶囊控件同步给原生玻璃背板池的圆角像素值
  ZERO_CORNER_RADIUS_PX: 0, // 无圆角透明点击拦截层上报给原生层的圆角像素值
  REDUCED_TRANSPARENCY_LABEL: "降透明", // 系统降低透明度状态的紧凑标签
  REDUCED_MOTION_LABEL: "减动效", // 系统减弱动效状态的紧凑标签
  PREVIEW_BOTTOM_OFFSET_PX: 24, // 底部悬浮胶囊距离视口底边的安全像素距离
  PREVIEW_STACK_GAP_PX: 10, // 底部悬浮控制条之间的垂直间距像素值
  VISUAL_PRESET_QUERY_PARAM: "visualPreset", // 仅在 Mock 模式生效的视觉验收壁纸预设 URL 参数名
  PRESET_EXPORT_OPENED_TOAST: "已打开导出面板", // Mock 预览态成功唤起单卡方案导出后的底部轻提示文案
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

const LIGHT_WARM_WALLPAPER =
  "radial-gradient(circle at 18% 22%, rgba(255, 198, 152, 0.85) 0%, rgba(255, 224, 194, 0) 48%), radial-gradient(circle at 82% 28%, rgba(164, 206, 255, 0.78) 0%, rgba(214, 232, 255, 0) 52%), radial-gradient(circle at 60% 82%, rgba(255, 174, 168, 0.72) 0%, rgba(255, 212, 204, 0) 50%), linear-gradient(135deg, #f8efe6 0%, #eaf0f8 52%, #f4e4dc 100%)"; // 仿真 macOS 暖浅色抽象渐变壁纸背景
const DARK_WAVE_WALLPAPER =
  "radial-gradient(circle at 20% 24%, rgba(44, 118, 224, 0.56) 0%, rgba(18, 36, 78, 0) 52%), radial-gradient(circle at 80% 30%, rgba(108, 66, 214, 0.48) 0%, rgba(30, 18, 64, 0) 50%), radial-gradient(circle at 52% 84%, rgba(20, 146, 156, 0.44) 0%, rgba(12, 34, 48, 0) 52%), linear-gradient(145deg, #0b1020 0%, #111a32 48%, #0d1626 100%)"; // 仿真 macOS 深海蓝紫波浪渐变壁纸背景

/** 浏览器 Playwright 视觉回归验收专用的仿真壁纸与主题预设映射表。 */
export const VISUAL_PRESETS: Readonly<Record<VisualPresetId, VisualPresetConfig>> = {
  "light-warm": {
    id: "light-warm",
    theme: {
      appearance: "light",
      accentColor: "#005BC6",
      wallpaperTone: "light",
      wallpaperLuminance: 0.82,
      reducedTransparency: false,
      reducedMotion: false,
    },
    wallpaperBackground: LIGHT_WARM_WALLPAPER,
  }, // 亮色暖壁纸清玻璃视觉验收预设
  "dark-wave": {
    id: "dark-wave",
    theme: {
      appearance: "dark",
      accentColor: "#80BEFF",
      wallpaperTone: "dark",
      wallpaperLuminance: 0.18,
      reducedTransparency: false,
      reducedMotion: false,
    },
    wallpaperBackground: DARK_WAVE_WALLPAPER,
  }, // 暗色波浪壁纸清玻璃视觉验收预设
  "light-reduced": {
    id: "light-reduced",
    theme: {
      appearance: "light",
      accentColor: "#005BC6",
      wallpaperTone: "light",
      wallpaperLuminance: 0.82,
      reducedTransparency: true,
      reducedMotion: true,
    },
    wallpaperBackground: LIGHT_WARM_WALLPAPER,
  }, // 亮色降透明与减动效无障碍视觉验收预设
  "dark-reduced": {
    id: "dark-reduced",
    theme: {
      appearance: "dark",
      accentColor: "#80BEFF",
      wallpaperTone: "dark",
      wallpaperLuminance: 0.18,
      reducedTransparency: true,
      reducedMotion: true,
    },
    wallpaperBackground: DARK_WAVE_WALLPAPER,
  }, // 暗色降透明与减动效无障碍视觉验收预设
};

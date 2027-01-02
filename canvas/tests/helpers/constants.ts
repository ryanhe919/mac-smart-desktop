// 定义沙箱小组件统一脚手架契约测试辅助模块使用的槽位、主题与通信常量。
import type { ThemeState } from "@bridge/types";

/** ADR-0014 固化的 15 项标准 Liquid Glass 小组件布局与状态槽位类名列表。 */
export const CANONICAL_WIDGET_SCAFFOLD_SLOTS: readonly string[] = [
  "sd-widget-root",
  "sd-w-header",
  "sd-w-title-group",
  "sd-w-title",
  "sd-w-subtitle",
  "sd-w-status",
  "sd-w-body",
  "sd-w-section",
  "sd-w-footer",
  "sd-w-actions",
  "sd-scroll",
  "sd-w-loading",
  "sd-w-error",
  "sd-w-banner",
  "sd-empty",
] as const; // 与 widget-scaffold.schema.json WidgetScaffoldSlotClass 严格对齐的 15 项标准槽位

/** 沙箱小组件契约测试辅助器使用的默认信道令牌、CSS 校验片段与槽位选择器常量。 */
export const SANDBOX_CONTRACT_HELPER_CONSTANTS = {
  DEFAULT_CHANNEL_TOKEN: "sd-sb-contract-token", // 沙箱契约测试挂载实例使用的默认信道令牌
  ZERO_BACKDROP_RULE: "backdrop-filter: none; -webkit-backdrop-filter: none;", // 15 项标准槽位强制零二次模糊规则片段
  BACKDROP_DECL_PATTERN: /(?:-webkit-)?backdrop-filter\s*:\s*([^;"'<>}]+)/gi, // 提取 HTML 中所有 backdrop-filter 声明的正则
  CSS_IMPORTANT_PATTERN: /\s*!important\s*$/i, // 规范化 CSS 属性值时移除 !important 后缀的正则
  ALLOWED_BACKDROP_VALUE: "none", // 沙箱内部唯一允许出现的 backdrop-filter 属性值
  LOADING_SLOT_SELECTOR: '[data-slot="loading"]', // 标准加载态槽位选择器
  CONTENT_SLOT_SELECTOR: '[data-slot="content"]', // 标准内容态槽位选择器
  ERROR_SLOT_SELECTOR: '[data-slot="error"]', // 标准错误态槽位选择器
  BANNER_SLOT_SELECTOR: '[data-slot="banner"]', // 标准提示横幅槽位选择器
  ROOT_SLOT_SELECTOR: ".sd-widget-root", // 标准全高布局根容器槽位选择器
  BUSY_ATTR: "data-sd-busy", // 声明式命令按钮防重入忙态属性名
  IFRAME_TAG: "iframe", // 沙箱隔离挂载使用的 HTML 元素标签名
  SCRIPT_TAG: "script", // 提取沙箱内联执行脚本的标签选择器
  MESSAGE_EVENT: "message", // 宿主与沙箱双向通信使用的窗口事件名
  ERROR_EVENT: "error", // 沙箱未捕获同步脚本异常监听事件名
  UNHANDLED_REJECTION_EVENT: "unhandledrejection", // 沙箱未捕获异步异常监听事件名
  MICROTASK_FLUSH_ROUNDS: 6, // 等待沙箱 Promise 回调与微任务稳定收敛的轮次数
  DEFAULT_DARK_THEME: {
    appearance: "dark",
    accentColor: "#409CFF",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.22,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 契约测试默认使用的暗色 Liquid Glass 主题样本
  LIGHT_THEME: {
    appearance: "light",
    accentColor: "#0062CC",
    wallpaperTone: "light",
    wallpaperLuminance: 0.84,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 契约测试验证浅色外观同步使用的亮色主题样本
  REDUCED_TRANSPARENCY_THEME: {
    appearance: "dark",
    accentColor: "#409CFF",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.22,
    reducedTransparency: true,
    reducedMotion: true,
  } satisfies ThemeState, // 契约测试验证无障碍降低透明度与减弱动态同步的主题样本
  SYNCED_THEME_TOKEN_KEYS: [
    "--sd-glass-bg",
    "--sd-text-primary",
    "--sd-text-secondary",
    "--sd-accent",
  ] as const, // 主题热同步后校验写入 documentElement 样式的核心 Token 列表
} as const;

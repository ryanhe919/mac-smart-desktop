// 定义 Web 画布单元测试模块使用的主题夹具、契约正则与热区几何常量。
import type { LiquidGlassTokenName, ThemeState } from "@bridge/types";

/** Liquid Glass 契约规定的全部 19 项 CSS 变量名列表。 */
export const ALL_LIQUID_GLASS_TOKEN_NAMES: readonly LiquidGlassTokenName[] = [
  "--sd-glass-bg",
  "--sd-glass-bg-subtle",
  "--sd-glass-bg-elevated",
  "--sd-glass-blur",
  "--sd-glass-saturate",
  "--sd-glass-specular-border",
  "--sd-glass-inner-glow",
  "--sd-glass-shadow",
  "--sd-text-primary",
  "--sd-text-secondary",
  "--sd-accent",
  "--sd-success",
  "--sd-warning",
  "--sd-danger",
  "--sd-radius-outer",
  "--sd-radius-inner",
  "--sd-radius-pill",
  "--sd-font-sans",
  "--sd-font-mono",
] as const; // 与 theme-tokens.schema.json 对齐的 19 项完整变量名集合

/** 与 theme-tokens.schema.json 对齐的 CSS Token 格式校验正则表达式集合。 */
export const TOKEN_SCHEMA_PATTERNS = {
  HEX_COLOR: /^#[0-9A-Fa-f]{6}$/, // 6 位 sRGB 十六进制色值正则
  CSS_COLOR: /^(#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?|rgba?\([0-9., %/]+\))$/, // 十六进制或 rgba CSS 色值正则
  CSS_PX: /^[0-9]+(\.[0-9]+)?px$/, // 非负像素长度正则
  CSS_PERCENTAGE: /^[0-9]+(\.[0-9]+)?%$/, // 非负百分比正则
  INNER_GLOW: /^inset [^;{}<>]+$/, // 强制以 inset 开头的内发光阴影正则
  SAFE_VALUE: /^[^;{}<>]+$/, // 禁止分号与括号注入的单条 CSS 属性值正则
} as const;

/** 覆盖暗亮外观、三档壁纸、连续亮度与无障碍降级态的主题测试样本集合。 */
export const THEME_TEST_CASES = {
  DARK_DARK: {
    appearance: "dark",
    accentColor: "#409CFF",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.22,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 暗色外观配深色壁纸基准主题样本
  DARK_VIBRANT: {
    appearance: "dark",
    accentColor: "#409CFF",
    wallpaperTone: "vibrant",
    wallpaperLuminance: 0.55,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 暗色外观配高彩壁纸连续亮度微调主题样本
  DARK_LIGHT: {
    appearance: "dark",
    accentColor: "#409CFF",
    wallpaperTone: "light",
    wallpaperLuminance: 0.85,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 暗色外观配极亮壁纸对比度加固主题样本
  DARK_EXTREME_VIBRANT: {
    appearance: "dark",
    accentColor: "#409CFF",
    wallpaperTone: "vibrant",
    wallpaperLuminance: 1.0,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 暗色外观触发连续亮度上限封顶的主题样本
  LIGHT_LIGHT: {
    appearance: "light",
    accentColor: "#0062CC",
    wallpaperTone: "light",
    wallpaperLuminance: 0.82,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 亮色外观配浅色壁纸基准主题样本
  LIGHT_VIBRANT: {
    appearance: "light",
    accentColor: "#0062CC",
    wallpaperTone: "vibrant",
    wallpaperLuminance: 0.35,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 亮色外观配高彩壁纸连续亮度微调主题样本
  LIGHT_DARK: {
    appearance: "light",
    accentColor: "#0062CC",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.15,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 亮色外观配深色壁纸高透明补偿主题样本
  DARK_REDUCED: {
    appearance: "dark",
    accentColor: "#409CFF",
    wallpaperTone: "light",
    wallpaperLuminance: 0.9,
    reducedTransparency: true,
    reducedMotion: true,
  } satisfies ThemeState, // 暗色外观开启降低透明度与减弱动效降级样本
  LIGHT_REDUCED: {
    appearance: "light",
    accentColor: "#0062CC",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.1,
    reducedTransparency: true,
    reducedMotion: false,
  } satisfies ThemeState, // 亮色外观开启降低透明度实面降级样本
} as const;

/** 主题 Token 单元测试使用的预期精确色值、滤镜与强调色常量集合。 */
export const EXPECTED_TOKEN_VALUES = {
  TOKEN_COUNT: 19, // LiquidGlassTokenMap 必须输出的准确变量个数
  DARK_SUBTLE_BG: "rgba(20, 22, 26, 0.42)", // 暗色深壁纸 Subtle 预期底色
  DARK_REGULAR_BG: "rgba(24, 26, 31, 0.56)", // 暗色深壁纸 Regular 预期底色
  DARK_PILL_BG: "rgba(28, 30, 36, 0.68)", // 暗色深壁纸 Floating Pill 预期底色
  DARK_VIBRANT_REGULAR_BG: "rgba(24, 26, 31, 0.70)", // 暗色高彩 L=0.55 时 Regular 预期底色
  DARK_LIGHT_REGULAR_BG: "rgba(24, 26, 31, 0.76)", // 暗色浅壁纸 Regular 预期底色
  DARK_LIGHT_BORDER: "rgba(255, 255, 255, 0.28)", // 暗色浅壁纸加强镜面描边预期色
  DARK_EXTREME_PILL_BG: "rgba(28, 30, 36, 0.86)", // 暗色高彩 L=1.0 时 Pill 预期底色（extra 封顶 0.06）
  LIGHT_SUBTLE_BG: "rgba(252, 253, 255, 0.46)", // 亮色浅壁纸 Subtle 预期底色
  LIGHT_REGULAR_BG: "rgba(252, 253, 255, 0.62)", // 亮色浅壁纸 Regular 预期底色
  LIGHT_PILL_BG: "rgba(254, 254, 255, 0.74)", // 亮色浅壁纸 Floating Pill 预期底色
  LIGHT_VIBRANT_REGULAR_BG: "rgba(252, 253, 255, 0.81)", // 亮色高彩 L=0.35 时 Regular 预期底色
  LIGHT_DARK_REGULAR_BG: "rgba(252, 253, 255, 0.88)", // 亮色深壁纸 Regular 预期底色
  REDUCED_BLUR: "0px", // 降低透明度模式下模糊半径预期值
  REDUCED_SATURATE: "100%", // 降低透明度模式下饱和度预期值
  NORMAL_BLUR: "24px", // 正常玻璃态基准模糊半径预期值
  NORMAL_SATURATE: "185%", // 正常深/浅匹配壁纸基准饱和度预期值
  DARK_VIBRANT_SATURATE: "155%", // 暗色高彩壁纸饱和度上限预期值
  DARK_LIGHT_SATURATE: "160%", // 暗色浅壁纸饱和度上限预期值
  LIGHT_VIBRANT_SATURATE: "150%", // 亮色高彩壁纸饱和度上限预期值
  LIGHT_DARK_SATURATE: "165%", // 亮色深壁纸饱和度上限预期值
  DARK_REDUCED_SUBTLE_BG: "#1C1C1F", // 暗色降透明 Subtle 预期不透明实面色
  DARK_REDUCED_REGULAR_BG: "#242428", // 暗色降透明 Regular 预期不透明实面色
  DARK_REDUCED_PILL_BG: "#2C2C32", // 暗色降透明 Floating Pill 预期不透明实面色
  LIGHT_REDUCED_SUBTLE_BG: "#F5F5F7", // 亮色降透明 Subtle 预期不透明实面色
  LIGHT_REDUCED_REGULAR_BG: "#FAFAFC", // 亮色降透明 Regular 预期不透明实面色
  LIGHT_REDUCED_PILL_BG: "#FFFFFF", // 亮色降透明 Floating Pill 预期不透明实面色
  CONTRAST_RING_SUBSTRING: "0 0 0 0.5px rgba(0, 0, 0, 0.24)", // 暗色配浅壁纸外轮廓对比微环片段
  DARK_ACCENT_SAMPLE: "#0062CC", // 应搭配浅色前景文字的深色强调色样本
  BRIGHT_ACCENT_SAMPLE: "#FFD60A", // 应搭配深色前景文字的高亮强调色样本
  ACCENT_INK_WHITE: "#FFFFFF", // 深强调色按钮前景白字预期值
  ACCENT_INK_DARK: "#0F172A", // 亮强调色按钮前景深字预期值
  BACKDROP_NONE: "none", // 降透明态运行时背景滤镜关闭预期值
  OUTER_RADIUS: "24px", // 外层同心圆角预期值
  INNER_RADIUS: "14px", // 内嵌同心圆角预期值
  PILL_RADIUS: "9999px", // 胶囊圆角预期值
} as const;

/** 点击穿透热区同步单元测试使用的几何矩形与防抖时序常量集合。 */
export const HIT_REGION_TEST_CONSTANTS = {
  DEBOUNCE_MS: 50, // 标准热区防抖等待毫秒数
  BEFORE_DEBOUNCE_MS: 49, // 防抖触发前 1 毫秒检查点
  STEP_ADVANCE_MS: 1, // 跨越防抖阈值的最小推进毫秒数
  RECT_A: { x: 24, y: 24, width: 320, height: 200 }, // 第一测试热区视口矩形
  RECT_B: { x: 900, y: 40, width: 260, height: 150 }, // 第二测试热区视口矩形
  RECT_MOVED: { x: 48, y: 24, width: 320, height: 200 }, // 发生水平位移后的热区矩形
  RECT_ZERO_WIDTH: { x: 10, y: 10, width: 0, height: 120 }, // 零宽度待过滤矩形
  RECT_ZERO_HEIGHT: { x: 10, y: 10, width: 120, height: 0 }, // 零高度待过滤矩形
  RECT_SUBPIXEL_TINY: { x: 10, y: 10, width: 0.5, height: 80 }, // 低于最小尺寸阈值的矩形
  HIT_ATTR_FALSE: "false", // 非活跃热区标记属性值
} as const;

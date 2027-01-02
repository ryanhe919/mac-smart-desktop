// 定义阶段一安全加固与表面透明度缩放单元测试使用的夹具常量与断言边界。
import type { ThemeState, WidgetStylePreset } from "@bridge/types";

/** 阶段一前端安全边界校验与表面透明度测试统一常量集合。 */
export const SECURITY_HARDENING_TEST_CONSTANTS = {
  SAMPLE_TS: 1_798_516_900_000, // 确定性毫秒时间戳样本
  VALID_SHA256: "b".repeat(64), // 合法 64 位小写十六进制沙箱摘要
  ALL_PRESETS: [
    "liquid_glass",
    "frosted_photo",
    "aurora_mesh",
    "tinted_frost",
    "editorial_mono",
    "warm_paper",
    "neon_telemetry",
  ] as readonly WidgetStylePreset[], // 需要逐一验证表面透明度缩放的全部 7 套预设
  RGBA_ALPHA_REGEX: /rgba\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*,\s*([0-9.]+)\s*\)/, // 提取 rgba 填充色中不透明度数值的正则
  TINT_PCT_REGEX: /color-mix\(in srgb, .+ (\d+)%, rgba\(/, // 提取 tinted_frost color-mix 主色混合百分比的正则
  OPACITY_LOW: 0.6, // 表面透明度最小允许乘数样本
  OPACITY_NEUTRAL: 1, // 表面透明度中性默认乘数样本
  OPACITY_HIGH: 1.4, // 表面透明度最大允许乘数样本
  OPACITY_BELOW_MIN: 0.2, // 低于契约下界应被裁剪至 0.6 的极端乘数样本
  OPACITY_ABOVE_MAX: 2.5, // 高于契约上界应被裁剪至 1.4 的极端乘数样本
  DARK_DARK_THEME: {
    appearance: "dark",
    accentColor: "#0A84FF",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.2,
    reducedTransparency: false,
    reducedMotion: false,
  } as ThemeState, // 暗色外观配深壁纸主题夹具
  DARK_LIGHT_THEME: {
    appearance: "dark",
    accentColor: "#0A84FF",
    wallpaperTone: "light",
    wallpaperLuminance: 0.85,
    reducedTransparency: false,
    reducedMotion: false,
  } as ThemeState, // 暗色外观配浅壁纸用于检验 WCAG 下限护栏的主题夹具
  LIGHT_DARK_THEME: {
    appearance: "light",
    accentColor: "#007AFF",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.15,
    reducedTransparency: false,
    reducedMotion: false,
  } as ThemeState, // 亮色外观配深壁纸用于检验 WCAG 下限护栏的主题夹具
  LIGHT_LIGHT_THEME: {
    appearance: "light",
    accentColor: "#007AFF",
    wallpaperTone: "light",
    wallpaperLuminance: 0.82,
    reducedTransparency: false,
    reducedMotion: false,
  } as ThemeState, // 亮色外观配浅壁纸主题夹具
  DARK_REDUCED_THEME: {
    appearance: "dark",
    accentColor: "#0A84FF",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.2,
    reducedTransparency: true,
    reducedMotion: false,
  } as ThemeState, // 开启降低透明度的无障碍降级暗色主题夹具
} as const;

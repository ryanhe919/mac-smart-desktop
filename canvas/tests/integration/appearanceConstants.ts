// 定义样式工坊与组件外观集成测试使用的预设夹具、亮色主题、沙箱文档与断言常量。
import type { ThemeState, WidgetStylePreset } from "@bridge/types";

/** 样式工坊 Popover 与组件外观集成测试常量集合。 */
export const STYLE_STUDIO_TEST_CONSTANTS = {
  ALL_PRESETS: [
    "liquid_glass",
    "frosted_photo",
    "aurora_mesh",
    "tinted_frost",
    "editorial_mono",
    "warm_paper",
    "neon_telemetry",
  ] as readonly WidgetStylePreset[], // 必须完整渲染验证的 7 套小组件风格预设枚举
  LIGHT_SYSTEM_THEME: {
    appearance: "light",
    accentColor: "#007AFF",
    wallpaperTone: "light",
    wallpaperLuminance: 0.78,
    reducedTransparency: false,
    reducedMotion: true,
    updatedAt: 1_798_516_900_000,
  } as ThemeState, // 亮色系统主题测试夹具（验证 frosted_photo 沙箱仍输出 light 墨水）
  DARK_SYSTEM_THEME: {
    appearance: "dark",
    accentColor: "#0A84FF",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.18,
    reducedTransparency: false,
    reducedMotion: true,
    updatedAt: 1_798_516_900_000,
  } as ThemeState, // 暗色系统主题测试夹具
  SANDBOX_SAMPLE_HTML: '<div class="sd-widget-root"><span>Focus Timer</span></div>', // 沙箱反色与 CSP 校验使用的微组件 HTML 样本
  SANDBOX_CHANNEL_TOKEN: "tok-style-appearance-01", // 沙箱文档组装测试信道令牌
  EXPECTED_STRICT_CSP:
    "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:; connect-src 'none'; form-action 'none'; base-uri 'none';", // 沙箱严禁放宽的零外联 STRICT_CSP 原文快照
  SCRIM_LOW_P90: 0.22, // 暗底图低高光九十分位亮度测试样本
  SCRIM_HIGH_P90: 0.85, // 极亮高光底图九十分位亮度测试样本
  SCRIM_HARD_FLOOR: 0.2, // WCAG 护盾不可突破的硬下限
  SCRIM_HIGH_P90_LIGHT_FLOOR: 0.45, // 高光底图选择轻档时护盾强制抬升下限
  CORNER_DEFAULT_PX: 22, // 默认圆角档位预期像素值
  CORNER_COMPACT_PX: 16, // 紧凑圆角档位预期像素值
  CORNER_SHARP_PX: 12, // 利落圆角档位预期像素值
  OPAQUE_BACKDROP_OPACITY: 0.92, // 触发原生底座切换为 glassStyle=none 的高不透明度样本
  BUILTIN_BACKDROP_ID: "kyoto_rain", // 样式工坊集成测试点选的内置氛围图标识
  SLIDER_PREVIEW_BLUR_PX: "34", // 模糊度滑块拖动预览目标像素值字符串
  SLIDER_PREVIEW_OPACITY_PCT: "82", // 通透度滑块拖动预览目标百分比字符串
  MOCK_CARD_LEFT_PX: 48, // 热区矩形桩默认左偏移像素
  MOCK_CARD_TOP_PX: 48, // 热区矩形桩默认顶偏移像素
  MOCK_CARD_WIDTH_PX: 320, // 热区矩形桩默认宽度像素
  MOCK_CARD_HEIGHT_PX: 220, // 热区矩形桩默认高度像素
  DEBOUNCE_WAIT_MS: 320, // 等待 250ms 滑块防抖落盘完成的安全等待毫秒数
} as const;

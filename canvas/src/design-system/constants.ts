// 定义 Apple Liquid Glass 三层材质、壁纸亮度微调、语义色、同心圆角与动效基准常量。

/** Apple Liquid Glass 几何圆角、字体栈与无障碍通用常量集合。 */
export const DESIGN_SYSTEM_CONSTANTS = {
  RADIUS_OUTER_PX: "24px", // 外层玻璃小组件与抽屉同心外圆角
  RADIUS_INNER_PX: "14px", // 内嵌 GlassInset 子容器同心圆角（24px - 10px）
  RADIUS_ITEM_PX: "8px", // 紧凑列表项与菜单行同心圆角（14px - 6px）
  RADIUS_PILL_PX: "9999px", // 悬浮控制条与状态标签全胶囊圆角
  FONT_SANS:
    '-apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "Helvetica Neue", sans-serif', // macOS 原生 SF Pro 正文字体栈
  FONT_MONO: '"SF Mono", ui-monospace, SFMono-Regular, Menlo, Monaco, monospace', // 等宽数字与代码元信息 SF Mono 字体栈
  BLUR_SUBTLE_PX: 20, // Subtle Glass 静默桌面层背景模糊半径像素值
  BLUR_REGULAR_PX: 24, // Regular Liquid Glass 交互层背景模糊半径像素值
  BLUR_PILL_PX: 32, // Floating Pill Glass 悬浮控制层背景模糊半径像素值
  BLUR_HUD_SCRIM_PX: 10, // HUD 全屏轻虚化背板背景模糊半径像素值
  BLUR_REDUCED_PX: 0, // 开启降低透明度时统一的背景模糊半径像素值
  SATURATE_SUBTLE_PCT: 175, // Subtle Glass 基准背景饱和度百分比
  SATURATE_REGULAR_PCT: 185, // Regular Liquid Glass 基准背景饱和度百分比
  SATURATE_PILL_PCT: 195, // Floating Pill Glass 基准背景饱和度百分比
  SATURATE_HUD_DARK_PCT: 130, // 暗色模式 HUD 背板饱和度百分比
  SATURATE_HUD_LIGHT_PCT: 125, // 亮色模式 HUD 背板饱和度百分比
  SATURATE_REDUCED_PCT: 100, // 开启降低透明度时统一的背景饱和度百分比
  DARK_LUMINANCE_PIVOT: 0.35, // 暗色模式下壁纸亮度连续微调起始阈值
  LIGHT_LUMINANCE_PIVOT: 0.65, // 亮色模式下壁纸亮度连续微调起始阈值
  LUMINANCE_ALPHA_SLOPE: 0.1, // 壁纸相对亮度映射到额外不透明度的斜率系数
  LUMINANCE_ALPHA_MAX_EXTRA: 0.06, // 壁纸相对亮度连续微调允许的最大不透明度增量
  DARK_MAX_ALPHA: 0.88, // 暗色模式玻璃底色最终不透明度上限
  LIGHT_MAX_ALPHA: 0.92, // 亮色模式玻璃底色最终不透明度上限
  ACCENT_INK_LUMINANCE_THRESHOLD: 0.42, // 实心强调色按钮切换白字与深字的前景亮度分界值
  ACCENT_INK_LIGHT: "#FFFFFF", // 深色强调色背景上的高对比度浅色文字
  ACCENT_INK_DARK: "#0F172A", // 浅色强调色背景上的高对比度深色文字
  DARK_LIGHT_WALLPAPER_SHADOW_RING: ", 0 0 0 0.5px rgba(0, 0, 0, 0.24)", // 暗色卡片叠加极亮壁纸时的外轮廓冷暗微环
  HUD_ENTER_MS: 150, // HUD 浮现态弹簧进入动效时长毫秒数
  HUD_EXIT_MS: 130, // HUD 退场快收动效时长毫秒数
  REDUCED_MOTION_FADE_MS: 120, // 减弱动效模式下统一线性淡入淡出时长毫秒数
  ALPHA_DECIMALS: 2, // CSS rgba 透明度序列化保留小数位数
  SRGB_LINEAR_THRESHOLD: 0.03928, // WCAG sRGB 线性化分段阈值
  SRGB_LINEAR_DIVISOR: 12.92, // WCAG sRGB 低亮度线性化除数
  SRGB_GAMMA_OFFSET: 0.055, // WCAG sRGB 伽马校正偏移常数
  SRGB_GAMMA_DIVISOR: 1.055, // WCAG sRGB 伽马校正除数
  SRGB_GAMMA_EXPONENT: 2.4, // WCAG sRGB 伽马校正指数
  LUMINANCE_RED_WEIGHT: 0.2126, // WCAG 相对亮度红色通道权重
  LUMINANCE_GREEN_WEIGHT: 0.7152, // WCAG 相对亮度绿色通道权重
  LUMINANCE_BLUE_WEIGHT: 0.0722, // WCAG 相对亮度蓝色通道权重
  RGB_CHANNEL_MAX: 255, // 8 位 RGB 颜色通道最大值
} as const;

/** 三层液态玻璃暗色与亮色基准填充 RGB 及基准透明度参数表。 */
export const GLASS_BASE_FILLS = {
  dark: {
    subtle: { rgb: [20, 22, 26] as const, alpha: 0.42 }, // 暗色 Subtle Glass 底色与透明度
    regular: { rgb: [24, 26, 31] as const, alpha: 0.56 }, // 暗色 Regular Liquid Glass 底色与透明度
    pill: { rgb: [28, 30, 36] as const, alpha: 0.68 }, // 暗色 Floating Pill Glass 底色与透明度
  },
  light: {
    subtle: { rgb: [252, 253, 255] as const, alpha: 0.46 }, // 亮色 Subtle Glass 底色与透明度
    regular: { rgb: [252, 253, 255] as const, alpha: 0.62 }, // 亮色 Regular Liquid Glass 底色与透明度
    pill: { rgb: [254, 254, 255] as const, alpha: 0.74 }, // 亮色 Floating Pill Glass 底色与透明度
  },
} as const;

/** 深/浅壁纸三档自适应透明度、亮度与饱和度微调参数表。 */
export const WALLPAPER_ADAPTATION_TABLE = {
  dark: {
    dark: {
      deltaAlpha: 0, // 暗色外观配深色壁纸的底色不透明度增量
      brightnessCard: 0.92, // Subtle 与 Regular 卡片背景滤镜亮度系数
      brightnessPill: 0.94, // Floating Pill 背景滤镜亮度系数
      saturateCap: 195, // 饱和度封顶百分比
      specularAlphaDelta: 0, // 镜面描边透明度微调量
      appendContrastRing: false, // 是否追加暗色外轮廓对比微环
    },
    vibrant: {
      deltaAlpha: 0.12, // 暗色外观配高彩壁纸的底色不透明度增量
      brightnessCard: 0.8, // 抑制霓虹渗色的卡片背景亮度系数
      brightnessPill: 0.82, // 抑制霓虹渗色的胶囊背景亮度系数
      saturateCap: 155, // 高彩壁纸饱和度封顶百分比
      specularAlphaDelta: 0, // 镜面描边透明度微调量
      appendContrastRing: false, // 是否追加暗色外轮廓对比微环
    },
    light: {
      deltaAlpha: 0.2, // 暗色外观配极亮壁纸的底色不透明度增量
      brightnessCard: 0.72, // 强压亮背景保证可读性的卡片亮度系数
      brightnessPill: 0.74, // 强压亮背景保证可读性的胶囊亮度系数
      saturateCap: 160, // 亮壁纸场景饱和度封顶百分比
      specularAlphaDelta: 0.04, // 亮壁纸下增强镜面高光边界透明度增量
      appendContrastRing: true, // 追加 0.5px 冷暗外环维持清晰轮廓
    },
  },
  light: {
    light: {
      deltaAlpha: 0, // 亮色外观配浅色壁纸的底色不透明度增量
      brightnessCard: 1.04, // 亮色 Subtle 与 Regular 卡片背景亮度系数
      brightnessPill: 1.05, // 亮色 Floating Pill 背景亮度系数
      saturateCap: 195, // 饱和度封顶百分比
      specularTopDelta: 0, // 亮色镜面高光顶部透明度微调量
    },
    vibrant: {
      deltaAlpha: 0.16, // 亮色外观配高彩壁纸的底色不透明度增量
      brightnessCard: 1.1, // 高彩壁纸下保持洁净透亮的卡片亮度系数
      brightnessPill: 1.1, // 高彩壁纸下保持洁净透亮的胶囊亮度系数
      saturateCap: 150, // 防止高饱和壁纸渗色的饱和度封顶百分比
      specularTopDelta: 0, // 亮色镜面高光顶部透明度微调量
    },
    dark: {
      deltaAlpha: 0.26, // 亮色外观配深色壁纸的底色不透明度增量
      brightnessCard: 1.16, // 深色壁纸下提升卡片通透度的亮度系数
      brightnessPill: 1.16, // 深色壁纸下提升胶囊通透度的亮度系数
      saturateCap: 165, // 深色壁纸下饱和度封顶百分比
      specularTopDelta: -0.1, // 深色壁纸下收敛顶部高光防眩光微调量
    },
  },
} as const;

/** 正常透明态下三层材质的基础描边透明度、镜面高光斜角渐变、内发光与投影参数表。 */
export const GLASS_SURFACE_EFFECTS = {
  dark: {
    borderAlpha: { subtle: 0.18, regular: 0.24, pill: 0.3 }, // 暗色三层基础描边白色透明度
    specularStops: {
      subtle: [0.34, 0.1, 0.16] as const, // 暗色 Subtle 镜面描边三段高光透明度
      regular: [0.44, 0.12, 0.2] as const, // 暗色 Regular 镜面描边三段高光透明度
      pill: [0.54, 0.16, 0.24] as const, // 暗色 Pill 镜面描边三段高光透明度
    },
    innerGlow: {
      subtle:
        "inset 0 1px 0 0 rgba(255, 255, 255, 0.22), inset 0 -0.5px 0 0 rgba(255, 255, 255, 0.05)", // 暗色 Subtle 内发光斜角
      regular:
        "inset 0 1px 0 0 rgba(255, 255, 255, 0.28), inset 0 -0.5px 0 0 rgba(255, 255, 255, 0.08)", // 暗色 Regular 内发光斜角
      pill: "inset 0 1px 0 0 rgba(255, 255, 255, 0.36), inset 0 -1px 0 0 rgba(0, 0, 0, 0.18)", // 暗色 Pill 内发光斜角
    },
    shadow: {
      subtle: "0 8px 24px -4px rgba(0, 0, 0, 0.26), 0 1px 3px 0 rgba(0, 0, 0, 0.18)", // 暗色 Subtle 多层环境投影
      regular: "0 16px 40px -6px rgba(0, 0, 0, 0.36), 0 2px 8px 0 rgba(0, 0, 0, 0.22)", // 暗色 Regular 多层环境投影
      pill: "0 20px 48px -8px rgba(0, 0, 0, 0.44), 0 4px 12px 0 rgba(0, 0, 0, 0.26)", // 暗色 Pill 多层环境投影
    },
  },
  light: {
    borderAlpha: { subtle: 0.62, regular: 0.72, pill: 0.82 }, // 亮色三层基础描边白色透明度
    specularStops: {
      subtle: [0.86, 0.36, 0.12] as const, // 亮色 Subtle 顶部白光、中段白光与底角冷灰透明度
      regular: [0.92, 0.44, 0.14] as const, // 亮色 Regular 顶部白光、中段白光与底角冷灰透明度
      pill: [0.96, 0.54, 0.16] as const, // 亮色 Pill 顶部白光、中段白光与底角冷灰透明度
    },
    innerGlow: {
      subtle:
        "inset 0 1px 0 0 rgba(255, 255, 255, 0.80), inset 0 -0.5px 0 0 rgba(15, 23, 42, 0.06)", // 亮色 Subtle 内发光斜角
      regular:
        "inset 0 1px 0 0 rgba(255, 255, 255, 0.88), inset 0 -0.5px 0 0 rgba(15, 23, 42, 0.08)", // 亮色 Regular 内发光斜角
      pill: "inset 0 1px 0 0 rgba(255, 255, 255, 0.94), inset 0 -1px 0 0 rgba(15, 23, 42, 0.08)", // 亮色 Pill 内发光斜角
    },
    shadow: {
      subtle:
        "0 8px 24px -4px rgba(15, 23, 42, 0.10), 0 1px 3px 0 rgba(15, 23, 42, 0.06), 0 0 0 0.5px rgba(15, 23, 42, 0.08)", // 亮色 Subtle 含冷灰微环的环境投影
      regular:
        "0 16px 36px -6px rgba(15, 23, 42, 0.14), 0 2px 8px 0 rgba(15, 23, 42, 0.08), 0 0 0 0.5px rgba(15, 23, 42, 0.10)", // 亮色 Regular 含冷灰微环的环境投影
      pill: "0 20px 44px -8px rgba(15, 23, 42, 0.18), 0 4px 12px 0 rgba(15, 23, 42, 0.10), 0 0 0 0.5px rgba(15, 23, 42, 0.12)", // 亮色 Pill 含冷灰微环的环境投影
    },
  },
} as const;

/** 开启系统降低透明度时三层高对比度不透明磨砂实面参数表。 */
export const REDUCED_TRANSPARENCY_SURFACES = {
  dark: {
    subtle: {
      bg: "#1C1C1F", // 暗色降透明 Subtle 实面底色
      border: "rgba(255, 255, 255, 0.16)", // 暗色降透明 Subtle 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.08)", // 暗色降透明 Subtle 内高光
      shadow: "0 8px 20px -4px rgba(0, 0, 0, 0.42), 0 1px 3px 0 rgba(0, 0, 0, 0.28)", // 暗色降透明 Subtle 投影
    },
    regular: {
      bg: "#242428", // 暗色降透明 Regular 实面底色
      border: "rgba(255, 255, 255, 0.20)", // 暗色降透明 Regular 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.10)", // 暗色降透明 Regular 内高光
      shadow: "0 14px 32px -6px rgba(0, 0, 0, 0.50), 0 2px 6px 0 rgba(0, 0, 0, 0.30)", // 暗色降透明 Regular 投影
    },
    pill: {
      bg: "#2C2C32", // 暗色降透明 Floating Pill 实面底色
      border: "rgba(255, 255, 255, 0.24)", // 暗色降透明 Floating Pill 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.12)", // 暗色降透明 Floating Pill 内高光
      shadow: "0 18px 40px -8px rgba(0, 0, 0, 0.56), 0 4px 10px 0 rgba(0, 0, 0, 0.34)", // 暗色降透明 Floating Pill 投影
    },
  },
  light: {
    subtle: {
      bg: "#F5F5F7", // 亮色降透明 Subtle 实面底色
      border: "rgba(15, 23, 42, 0.14)", // 亮色降透明 Subtle 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.70)", // 亮色降透明 Subtle 内高光
      shadow: "0 6px 18px -4px rgba(15, 23, 42, 0.12), 0 1px 3px 0 rgba(15, 23, 42, 0.08)", // 亮色降透明 Subtle 投影
    },
    regular: {
      bg: "#FAFAFC", // 亮色降透明 Regular 实面底色
      border: "rgba(15, 23, 42, 0.16)", // 亮色降透明 Regular 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.85)", // 亮色降透明 Regular 内高光
      shadow: "0 12px 28px -6px rgba(15, 23, 42, 0.16), 0 2px 6px 0 rgba(15, 23, 42, 0.10)", // 亮色降透明 Regular 投影
    },
    pill: {
      bg: "#FFFFFF", // 亮色降透明 Floating Pill 实面底色
      border: "rgba(15, 23, 42, 0.20)", // 亮色降透明 Floating Pill 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.95)", // 亮色降透明 Floating Pill 内高光
      shadow: "0 16px 36px -8px rgba(15, 23, 42, 0.20), 0 4px 10px 0 rgba(15, 23, 42, 0.12)", // 亮色降透明 Floating Pill 投影
    },
  },
} as const;

/** 前景文字与语义色在暗/亮外观下的对比度达标色值表。 */
export const FOREGROUND_SEMANTIC_TOKENS = {
  dark: {
    textPrimary: "rgba(255, 255, 255, 0.95)", // 暗色主文本前景色（对比度 >= 6.12:1）
    textSecondary: "rgba(255, 255, 255, 0.78)", // 暗色次要文本前景色（对比度 >= 4.76:1）
    defaultAccent: "#409CFF", // 暗色默认系统强调色
    success: "#32D74B", // 暗色成功/运行状态语义色
    warning: "#FFD60A", // 暗色警告/未提交状态语义色
    danger: "#FF6961", // 暗色异常/危险操作语义色
  },
  light: {
    textPrimary: "rgba(15, 23, 42, 0.92)", // 亮色主文本前景色（对比度 >= 8.32:1）
    textSecondary: "rgba(15, 23, 42, 0.68)", // 亮色次要文本前景色（对比度 >= 4.75:1）
    defaultAccent: "#0062CC", // 亮色默认系统强调色
    success: "#157A34", // 亮色成功/运行状态语义色
    warning: "#9A5200", // 亮色警告/未提交状态语义色
    danger: "#C90016", // 亮色异常/危险操作语义色
  },
} as const;

/** 内嵌非模糊子容器 GlassInset 与 HUD 全屏背板的材质参数表。 */
export const COMPANION_SURFACE_TOKENS = {
  inset: {
    dark: {
      bg: "rgba(255, 255, 255, 0.055)", // 暗色内嵌容器常规半透明底色
      bgHover: "rgba(255, 255, 255, 0.095)", // 暗色内嵌容器悬浮半透明底色
      bgReduced: "#28282D", // 暗色降透明内嵌容器实面底色
      bgReducedHover: "#313138", // 暗色降透明内嵌容器悬浮实面底色
      border: "rgba(255, 255, 255, 0.08)", // 暗色内嵌容器描边色
    },
    light: {
      bg: "rgba(15, 23, 42, 0.045)", // 亮色内嵌容器常规半透明底色
      bgHover: "rgba(15, 23, 42, 0.08)", // 亮色内嵌容器悬浮半透明底色
      bgReduced: "#EBECEF", // 亮色降透明内嵌容器实面底色
      bgReducedHover: "#E2E4E9", // 亮色降透明内嵌容器悬浮实面底色
      border: "rgba(15, 23, 42, 0.07)", // 亮色内嵌容器描边色
    },
  },
  hudScrim: {
    dark: {
      bg: "rgba(10, 12, 16, 0.24)", // 暗色 HUD 轻虚化遮罩底色
      bgReduced: "rgba(10, 12, 16, 0.62)", // 暗色降透明 HUD 遮罩底色
    },
    light: {
      bg: "rgba(242, 244, 248, 0.22)", // 亮色 HUD 轻虚化遮罩底色
      bgReduced: "rgba(242, 244, 248, 0.68)", // 亮色降透明 HUD 遮罩底色
    },
  },
} as const;

/** 注入根节点的内部运行时辅助 CSS 变量与数据属性名常量表。 */
export const RUNTIME_CSS_VARS = {
  SUBTLE_BACKDROP: "--sd-rt-subtle-backdrop", // Subtle Glass 实时背景滤镜变量
  REGULAR_BACKDROP: "--sd-rt-regular-backdrop", // Regular Liquid Glass 实时背景滤镜变量
  PILL_BACKDROP: "--sd-rt-pill-backdrop", // Floating Pill Glass 实时背景滤镜变量
  SUBTLE_SPECULAR: "--sd-rt-subtle-specular", // Subtle Glass 镜面高光描边渐变变量
  REGULAR_SPECULAR: "--sd-rt-regular-specular", // Regular Liquid Glass 镜面高光描边渐变变量
  PILL_SPECULAR: "--sd-rt-pill-specular", // Floating Pill Glass 镜面高光描边渐变变量
  SUBTLE_INNER_GLOW: "--sd-rt-subtle-inner-glow", // Subtle Glass 内发光斜角变量
  PILL_INNER_GLOW: "--sd-rt-pill-inner-glow", // Floating Pill Glass 内发光斜角变量
  SUBTLE_SHADOW: "--sd-rt-subtle-shadow", // Subtle Glass 环境投影变量
  PILL_SHADOW: "--sd-rt-pill-shadow", // Floating Pill Glass 环境投影变量
  INSET_BG: "--sd-rt-inset-bg", // GlassInset 常规底色变量
  INSET_BG_HOVER: "--sd-rt-inset-bg-hover", // GlassInset 悬浮底色变量
  INSET_BORDER: "--sd-rt-inset-border", // GlassInset 细描边颜色变量
  HUD_SCRIM_BG: "--sd-rt-hud-scrim-bg", // HUD 背板底色变量
  HUD_SCRIM_BACKDROP: "--sd-rt-hud-scrim-backdrop", // HUD 背板模糊滤镜变量
  ACCENT_INK: "--sd-rt-accent-ink", // 实心强调色前景自适应文字颜色变量
} as const;

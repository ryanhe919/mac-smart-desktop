// 定义 Apple Liquid Glass 双层融合材质、壁纸亮度微调、语义色、同心圆角与动效基准常量。

/** Apple Liquid Glass 几何圆角、字体栈与无障碍通用常量集合。 */
export const DESIGN_SYSTEM_CONSTANTS = {
  RADIUS_OUTER_PX: "22px", // 外层玻璃小组件与抽屉同心外圆角
  RADIUS_INNER_PX: "14px", // 右键菜单与局部内嵌子容器同心圆角（22px - 8px）
  RADIUS_ITEM_PX: "8px", // 无边框列表行与菜单项同心圆角（22px - 14px / 14px - 6px）
  RADIUS_PILL_PX: "9999px", // 悬浮控制条、完成胶囊与状态标签全胶囊圆角
  FONT_SANS:
    '-apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "Helvetica Neue", sans-serif', // macOS 原生 SF Pro 正文字体栈
  FONT_MONO: '"SF Mono", ui-monospace, SFMono-Regular, Menlo, Monaco, monospace', // 等宽数字与代码元信息 SF Mono 字体栈
  BLUR_SUBTLE_PX: 20, // Subtle Glass 静默桌面层背景模糊半径像素值
  BLUR_REGULAR_PX: 24, // Regular Liquid Glass 交互层背景模糊半径像素值
  BLUR_PILL_PX: 32, // Floating Pill Glass 悬浮控制层背景模糊半径像素值
  BLUR_OVERLAY_PX: 28, // 浮层遮蔽背景模糊半径像素值
  BLUR_HUD_SCRIM_PX: 10, // HUD 全屏轻虚化背板背景模糊半径像素值
  BLUR_REDUCED_PX: 0, // 开启降低透明度时统一的背景模糊半径像素值
  SATURATE_SUBTLE_PCT: 175, // Subtle Glass 基准背景饱和度百分比
  SATURATE_REGULAR_PCT: 185, // Regular Liquid Glass 基准背景饱和度百分比
  SATURATE_PILL_PCT: 195, // Floating Pill Glass 基准背景饱和度百分比
  SATURATE_OVERLAY_PCT: 185, // 浮层遮蔽背景饱和度百分比
  SATURATE_HUD_DARK_PCT: 130, // 暗色模式 HUD 背板饱和度百分比
  SATURATE_HUD_LIGHT_PCT: 125, // 亮色模式 HUD 背板饱和度百分比
  SATURATE_REDUCED_PCT: 100, // 开启降低透明度时统一的背景饱和度百分比
  DARK_LUMINANCE_PIVOT: 0.22, // 暗色模式下壁纸亮度连续微调起始阈值
  LIGHT_LUMINANCE_PIVOT: 0.75, // 亮色模式下壁纸亮度连续微调起始阈值
  LUMINANCE_ALPHA_SLOPE: 0.25, // 壁纸相对亮度映射到额外不透明度的斜率系数
  DARK_LUMINANCE_ALPHA_MAX_EXTRA: 0.08, // 暗色模式壁纸亮度连续微调最大不透明度增量
  LIGHT_LUMINANCE_ALPHA_MAX_EXTRA: 0.1, // 亮色模式壁纸亮度连续微调最大不透明度增量
  DARK_MAX_ALPHA: 0.88, // 暗色模式玻璃底色最终不透明度上限
  LIGHT_MAX_ALPHA: 0.92, // 亮色模式玻璃底色最终不透明度上限
  ACCENT_INK_LUMINANCE_THRESHOLD: 0.42, // 实心强调色按钮切换白字与深字的前景亮度分界值
  ACCENT_INK_LIGHT: "#FFFFFF", // 深色强调色背景上的高对比度浅色文字
  ACCENT_INK_DARK: "#171A21", // 浅色强调色背景上的高对比度深色文字（对齐 OhMyMacTheme ink）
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
  WHITE_RGB: [255, 255, 255] as const, // 镜面顶部纯白高光 RGB 基色
  EDGE_RGB_LIGHT: [34, 47, 78] as const, // 亮色外框冷调岩蓝描边 RGB 基色（#222F4E）
  EDGE_RGB_DARK: [242, 247, 255] as const, // 暗色外框冰白描边 RGB 基色（#F2F7FF）
} as const;

/** 三层清玻璃暗色与亮色基准填充 RGB 及基准透明度参数表。 */
export const GLASS_BASE_FILLS = {
  dark: {
    subtle: { rgb: [18, 20, 26] as const, alpha: 0.28 }, // 暗色 Subtle 清玻璃底色与透明度
    regular: { rgb: [22, 24, 30] as const, alpha: 0.46 }, // 暗色 Regular 清玻璃底色与透明度
    pill: { rgb: [26, 28, 36] as const, alpha: 0.58 }, // 暗色 Floating Pill 清玻璃底色与透明度
  },
  light: {
    subtle: { rgb: [255, 255, 255] as const, alpha: 0.16 }, // 亮色 Subtle 去乳白清玻璃底色与透明度
    regular: { rgb: [252, 253, 255] as const, alpha: 0.34 }, // 亮色 Regular 清玻璃底色与透明度
    pill: { rgb: [254, 254, 255] as const, alpha: 0.48 }, // 亮色 Floating Pill 清玻璃底色与透明度
  },
} as const;

/** 深/浅壁纸三档自适应透明度、亮度与饱和度微调参数表。 */
export const WALLPAPER_ADAPTATION_TABLE = {
  dark: {
    dark: {
      deltaAlpha: 0, // 暗色外观配深色壁纸的底色不透明度增量
      brightnessCard: 0.84, // Subtle 与 Regular 卡片背景滤镜亮度系数
      brightnessPill: 0.86, // Floating Pill 背景滤镜亮度系数
      saturateCap: 195, // 饱和度封顶百分比
      specularAlphaDelta: 0, // 镜面描边透明度微调量
      appendContrastRing: false, // 是否追加暗色外轮廓对比微环
    },
    vibrant: {
      deltaAlpha: 0.22, // 暗色外观配高彩壁纸的底色不透明度增量
      brightnessCard: 0.76, // 抑制霓虹渗色的卡片背景亮度系数
      brightnessPill: 0.78, // 抑制霓虹渗色的胶囊背景亮度系数
      saturateCap: 155, // 高彩壁纸饱和度封顶百分比
      specularAlphaDelta: 0, // 镜面描边透明度微调量
      appendContrastRing: false, // 是否追加暗色外轮廓对比微环
    },
    light: {
      deltaAlpha: 0.36, // 暗色外观配极亮壁纸的底色不透明度增量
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
      brightnessCard: 1.03, // 亮色 Subtle 与 Regular 卡片背景亮度系数
      brightnessPill: 1.04, // 亮色 Floating Pill 背景亮度系数
      saturateCap: 195, // 饱和度封顶百分比
      specularTopDelta: 0, // 亮色镜面高光顶部透明度微调量
    },
    vibrant: {
      deltaAlpha: 0.2, // 亮色外观配高彩壁纸的底色不透明度增量
      brightnessCard: 1.08, // 高彩壁纸下保持洁净透亮的卡片亮度系数
      brightnessPill: 1.08, // 高彩壁纸下保持洁净透亮的胶囊亮度系数
      saturateCap: 150, // 防止高饱和壁纸渗色的饱和度封顶百分比
      specularTopDelta: 0, // 亮色镜面高光顶部透明度微调量
    },
    dark: {
      deltaAlpha: 0.54, // 亮色外观配深色壁纸的底色不透明度增量
      brightnessCard: 1.16, // 深色壁纸下提升卡片通透度的亮度系数
      brightnessPill: 1.16, // 深色壁纸下提升胶囊通透度的亮度系数
      saturateCap: 165, // 深色壁纸下饱和度封顶百分比
      specularTopDelta: -0.12, // 深色壁纸下收敛顶部高光防眩光微调量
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
      subtle: "0 8px 24px -4px rgba(0, 0, 0, 0.22), 0 1px 3px 0 rgba(0, 0, 0, 0.14)", // 暗色 Subtle 多层环境投影
      regular: "0 16px 40px -6px rgba(0, 0, 0, 0.34), 0 2px 8px 0 rgba(0, 0, 0, 0.20)", // 暗色 Regular 多层环境投影
      pill: "0 20px 48px -8px rgba(0, 0, 0, 0.40), 0 4px 12px 0 rgba(0, 0, 0, 0.24)", // 暗色 Pill 多层环境投影
    },
  },
  light: {
    borderAlpha: { subtle: 0.58, regular: 0.68, pill: 0.78 }, // 亮色三层基础描边白色透明度
    specularStops: {
      subtle: [0.78, 0.26, 0.1] as const, // 亮色 Subtle 顶部白光、中段白光与底角冷灰透明度
      regular: [0.88, 0.36, 0.12] as const, // 亮色 Regular 顶部白光、中段白光与底角冷灰透明度
      pill: [0.94, 0.46, 0.14] as const, // 亮色 Pill 顶部白光、中段白光与底角冷灰透明度
    },
    innerGlow: {
      subtle:
        "inset 0 1px 0 0 rgba(255, 255, 255, 0.68), inset 0 -0.5px 0 0 rgba(34, 47, 78, 0.05)", // 亮色 Subtle 内发光斜角
      regular:
        "inset 0 1px 0 0 rgba(255, 255, 255, 0.80), inset 0 -0.5px 0 0 rgba(34, 47, 78, 0.07)", // 亮色 Regular 内发光斜角
      pill: "inset 0 1px 0 0 rgba(255, 255, 255, 0.90), inset 0 -1px 0 0 rgba(34, 47, 78, 0.08)", // 亮色 Pill 内发光斜角
    },
    shadow: {
      subtle:
        "0 8px 24px -4px rgba(23, 30, 42, 0.08), 0 1px 3px 0 rgba(23, 30, 42, 0.05), 0 0 0 0.5px rgba(34, 47, 78, 0.08)", // 亮色 Subtle 含冷灰微环的环境投影
      regular:
        "0 16px 36px -6px rgba(23, 30, 42, 0.13), 0 2px 8px 0 rgba(23, 30, 42, 0.07), 0 0 0 0.5px rgba(34, 47, 78, 0.10)", // 亮色 Regular 含冷灰微环的环境投影
      pill: "0 20px 44px -8px rgba(23, 30, 42, 0.16), 0 4px 12px 0 rgba(23, 30, 42, 0.09), 0 0 0 0.5px rgba(34, 47, 78, 0.12)", // 亮色 Pill 含冷灰微环的环境投影
    },
  },
} as const;

/** 真机 macOS 原生 NSGlassEffectView 融合模式下 Web 极轻高光描边与防淹没阴影参数表。 */
export const NATIVE_SURFACE_EFFECTS = {
  dark: {
    subtleSpecular:
      "linear-gradient(135deg, rgba(255, 255, 255, 0.24) 0%, rgba(242, 247, 255, 0.06) 45%, rgba(242, 247, 255, 0.10) 100%)", // 真机暗色小组件极轻双镜面高光描边
    regularSpecular:
      "linear-gradient(135deg, rgba(255, 255, 255, 0.30) 0%, rgba(242, 247, 255, 0.08) 45%, rgba(242, 247, 255, 0.14) 100%)", // 真机暗色菜单与胶囊极轻双镜面高光描边
    textShadow: "0 1px 2px rgba(0, 0, 0, 0.24)", // 真机暗色防复杂壁纸淹没的光学文字阴影
  },
  light: {
    subtleSpecular:
      "linear-gradient(135deg, rgba(255, 255, 255, 0.56) 0%, rgba(255, 255, 255, 0.18) 45%, rgba(34, 47, 78, 0.09) 100%)", // 真机亮色小组件极轻双镜面高光描边
    regularSpecular:
      "linear-gradient(135deg, rgba(255, 255, 255, 0.66) 0%, rgba(255, 255, 255, 0.24) 45%, rgba(34, 47, 78, 0.11) 100%)", // 真机亮色菜单与胶囊极轻双镜面高光描边
    textShadow: "0 0.5px 1px rgba(255, 255, 255, 0.36)", // 真机亮色防复杂壁纸淹没的光学文字阴影
  },
} as const;

/** 开启系统降低透明度时三层高对比度不透明磨砂实面参数表（对齐 OhMyMacTheme）。 */
export const REDUCED_TRANSPARENCY_SURFACES = {
  dark: {
    subtle: {
      bg: "#1B1D22", // 暗色降透明 Subtle 实面底色（panel）
      border: "rgba(242, 247, 255, 0.16)", // 暗色降透明 Subtle 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.08)", // 暗色降透明 Subtle 内高光
      shadow: "0 8px 20px -4px rgba(0, 0, 0, 0.42), 0 1px 3px 0 rgba(0, 0, 0, 0.28)", // 暗色降透明 Subtle 投影
    },
    regular: {
      bg: "#23262D", // 暗色降透明 Regular 实面底色（soft）
      border: "rgba(242, 247, 255, 0.20)", // 暗色降透明 Regular 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.10)", // 暗色降透明 Regular 内高光
      shadow: "0 14px 32px -6px rgba(0, 0, 0, 0.50), 0 2px 6px 0 rgba(0, 0, 0, 0.30)", // 暗色降透明 Regular 投影
    },
    pill: {
      bg: "#25282E", // 暗色降透明 Floating Pill 实面底色（paper）
      border: "rgba(242, 247, 255, 0.24)", // 暗色降透明 Floating Pill 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.12)", // 暗色降透明 Floating Pill 内高光
      shadow: "0 18px 40px -8px rgba(0, 0, 0, 0.56), 0 4px 10px 0 rgba(0, 0, 0, 0.34)", // 暗色降透明 Floating Pill 投影
    },
  },
  light: {
    subtle: {
      bg: "#F3F5F8", // 亮色降透明 Subtle 实面底色（soft）
      border: "rgba(34, 47, 78, 0.14)", // 亮色降透明 Subtle 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.78)", // 亮色降透明 Subtle 内高光
      shadow: "0 6px 18px -4px rgba(23, 30, 42, 0.11), 0 1px 3px 0 rgba(23, 30, 42, 0.07)", // 亮色降透明 Subtle 投影
    },
    regular: {
      bg: "#FCFCFD", // 亮色降透明 Regular 实面底色（panel）
      border: "rgba(34, 47, 78, 0.16)", // 亮色降透明 Regular 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.90)", // 亮色降透明 Regular 内高光
      shadow: "0 12px 28px -6px rgba(23, 30, 42, 0.15), 0 2px 6px 0 rgba(23, 30, 42, 0.09)", // 亮色降透明 Regular 投影
    },
    pill: {
      bg: "#FFFFFF", // 亮色降透明 Floating Pill 实面底色（paper）
      border: "rgba(34, 47, 78, 0.20)", // 亮色降透明 Floating Pill 描边色
      innerGlow: "inset 0 1px 0 0 rgba(255, 255, 255, 0.96)", // 亮色降透明 Floating Pill 内高光
      shadow: "0 16px 36px -8px rgba(23, 30, 42, 0.18), 0 4px 10px 0 rgba(23, 30, 42, 0.11)", // 亮色降透明 Floating Pill 投影
    },
  },
} as const;

/** 前景文字与语义色在暗/亮外观下的对比度达标色值表（对齐 OhMyMacTheme）。 */
export const FOREGROUND_SEMANTIC_TOKENS = {
  dark: {
    textPrimary: "rgba(241, 244, 250, 0.95)", // 暗色主文本前景色（对比度 >= 5.52:1）
    textPrimaryReduced: "#F1F4FA", // 暗色降透明主文本高对比实色（ink）
    textSecondary: "rgba(192, 200, 214, 0.86)", // 暗色次要文本前景色（对比度 >= 4.58:1）
    textSecondaryReduced: "#C0C8D6", // 暗色降透明次要文本高对比实色（detail）
    defaultAccent: "#80BEFF", // 暗色默认系统强调色（accentBlue）
    success: "#6DE6AC", // 暗色成功/运行状态语义色（safeEmerald）
    warning: "#FFC477", // 暗色警告/未提交状态语义色（brewAmber）
    danger: "#FF938B", // 暗色异常/危险操作语义色（dangerCoral）
  },
  light: {
    textPrimary: "rgba(23, 26, 33, 0.94)", // 亮色主文本前景色（对比度 >= 7.25:1）
    textPrimaryReduced: "#171A21", // 亮色降透明主文本高对比实色（ink）
    textSecondary: "rgba(76, 86, 103, 0.88)", // 亮色次要文本前景色（对比度 >= 4.68:1）
    textSecondaryReduced: "#4C5667", // 亮色降透明次要文本高对比实色（detail）
    defaultAccent: "#005BC6", // 亮色默认系统强调色（accentBlue）
    success: "#087344", // 亮色成功/运行状态语义色（safeEmerald）
    warning: "#935000", // 亮色警告/未提交状态语义色（brewAmber）
    danger: "#BD2829", // 亮色异常/危险操作语义色（dangerCoral）
  },
} as const;

/** 无边框交互行、局部内嵌容器、菜单分割线、编辑态控件与 HUD 背板的材质参数表。 */
export const COMPANION_SURFACE_TOKENS = {
  row: {
    dark: {
      hover: "rgba(228, 238, 255, 0.085)", // 暗色无边框列表行悬浮高亮底色
      active: "rgba(228, 238, 255, 0.135)", // 暗色无边框列表行按压高亮底色
      reducedHover: "#2B2F38", // 暗色降透明列表行悬浮实面底色
      reducedActive: "#343944", // 暗色降透明列表行按压实面底色
    },
    light: {
      hover: "rgba(36, 49, 75, 0.06)", // 亮色无边框列表行悬浮高亮底色
      active: "rgba(36, 49, 75, 0.105)", // 亮色无边框列表行按压高亮底色
      reducedHover: "#E9EDF3", // 亮色降透明列表行悬浮实面底色
      reducedActive: "#DFE5EE", // 亮色降透明列表行按压实面底色
    },
  },
  inset: {
    dark: {
      bg: "rgba(242, 247, 255, 0.045)", // 暗色局部内嵌容器常规半透明底色
      bgHover: "rgba(242, 247, 255, 0.085)", // 暗色局部内嵌容器悬浮半透明底色
      bgReduced: "#2B2E36", // 暗色降透明内嵌容器实面底色
      bgReducedHover: "#333741", // 暗色降透明内嵌容器悬浮实面底色
      border: "rgba(242, 247, 255, 0.10)", // 暗色局部内嵌容器描边色
    },
    light: {
      bg: "rgba(34, 47, 78, 0.035)", // 亮色局部内嵌容器常规半透明底色
      bgHover: "rgba(34, 47, 78, 0.065)", // 亮色局部内嵌容器悬浮半透明底色
      bgReduced: "#EDF0F4", // 亮色降透明内嵌容器实面底色（field）
      bgReducedHover: "#E4E8EF", // 亮色降透明内嵌容器悬浮实面底色
      border: "rgba(34, 47, 78, 0.09)", // 亮色局部内嵌容器描边色
    },
  },
  divider: {
    dark: {
      normal: "rgba(228, 238, 255, 0.11)", // 暗色右键菜单分组分割线颜色
      reduced: "rgba(242, 247, 255, 0.18)", // 暗色降透明菜单分组分割线颜色
    },
    light: {
      normal: "rgba(36, 49, 75, 0.105)", // 亮色右键菜单分组分割线颜色（line）
      reduced: "rgba(34, 47, 78, 0.16)", // 亮色降透明菜单分组分割线颜色
    },
  },
  editChrome: {
    dark: {
      lockUnlockedBg: "rgba(37, 40, 46, 0.86)", // 暗色编辑态未锁定圆标填充底色
      lockUnlockedBorder: "rgba(242, 247, 255, 0.22)", // 暗色编辑态未锁定圆标描边色
      resizeStroke: "rgba(242, 247, 255, 0.54)", // 暗色编辑态右下角圆弧缩放手柄默认描边色
    },
    light: {
      lockUnlockedBg: "rgba(252, 252, 253, 0.90)", // 亮色编辑态未锁定圆标填充底色
      lockUnlockedBorder: "rgba(34, 47, 78, 0.15)", // 亮色编辑态未锁定圆标描边色
      resizeStroke: "rgba(34, 47, 78, 0.38)", // 亮色编辑态右下角圆弧缩放手柄默认描边色
    },
  },
  hudScrim: {
    dark: {
      bg: "rgba(10, 12, 16, 0.24)", // 暗色 HUD 轻虚化遮罩底色
      bgReduced: "rgba(10, 12, 16, 0.62)", // 暗色降透明 HUD 遮罩底色
    },
    light: {
      bg: "rgba(242, 244, 248, 0.20)", // 亮色 HUD 轻虚化遮罩底色
      bgReduced: "rgba(242, 244, 248, 0.68)", // 亮色降透明 HUD 遮罩底色
    },
  },
  overlayShield: {
    dark: {
      menuBg: "rgba(35, 38, 45, 0.84)", // 暗色右键菜单高可读磨砂遮蔽底色（alpha = 0.84）
      menuBgReduced: "#23262D", // 暗色降透明右键菜单不透明实面底色（soft）
      surfaceBg: "rgba(27, 29, 34, 0.78)", // 暗色抽屉、对话面板与拖拽提升磨砂遮蔽底色（alpha = 0.78）
      surfaceBgReduced: "#23262D", // 暗色降透明抽屉与拖拽提升面板不透明实面底色（soft）
      pillBg: "rgba(37, 40, 46, 0.76)", // 暗色顶层悬浮胶囊高可读磨砂遮蔽底色（alpha = 0.76）
      pillBgReduced: "#25282E", // 暗色降透明顶层悬浮胶囊不透明实面底色（paper）
    },
    light: {
      menuBg: "rgba(252, 252, 253, 0.84)", // 亮色右键菜单高可读磨砂遮蔽底色（alpha = 0.84）
      menuBgReduced: "#FCFCFD", // 亮色降透明右键菜单不透明实面底色（panel）
      surfaceBg: "rgba(252, 252, 253, 0.78)", // 亮色抽屉、对话面板与拖拽提升磨砂遮蔽底色（alpha = 0.78）
      surfaceBgReduced: "#FCFCFD", // 亮色降透明抽屉与拖拽提升面板不透明实面底色（panel）
      pillBg: "rgba(255, 255, 255, 0.76)", // 亮色顶层悬浮胶囊高可读磨砂遮蔽底色（alpha = 0.76）
      pillBgReduced: "#FFFFFF", // 亮色降透明顶层悬浮胶囊不透明实面底色（paper）
    },
  },
} as const;

/** 注入根节点的内部运行时辅助 CSS 变量名常量表。 */
export const RUNTIME_CSS_VARS = {
  SUBTLE_BACKDROP: "--sd-rt-subtle-backdrop", // Subtle Glass 实时背景滤镜变量
  REGULAR_BACKDROP: "--sd-rt-regular-backdrop", // Regular Liquid Glass 实时背景滤镜变量
  PILL_BACKDROP: "--sd-rt-pill-backdrop", // Floating Pill Glass 实时背景滤镜变量
  SUBTLE_SPECULAR: "--sd-rt-subtle-specular", // Subtle Glass 镜面高光描边渐变变量
  REGULAR_SPECULAR: "--sd-rt-regular-specular", // Regular Liquid Glass 镜面高光描边渐变变量
  PILL_SPECULAR: "--sd-rt-pill-specular", // Floating Pill Glass 镜面高光描边渐变变量
  NATIVE_SUBTLE_SPECULAR: "--sd-rt-native-subtle-specular", // 真机原生玻璃小组件极轻描边渐变变量
  NATIVE_REGULAR_SPECULAR: "--sd-rt-native-regular-specular", // 真机原生玻璃菜单与胶囊极轻描边渐变变量
  NATIVE_TEXT_SHADOW: "--sd-rt-native-text-shadow", // 真机原生玻璃防淹没光学文字阴影变量
  SUBTLE_INNER_GLOW: "--sd-rt-subtle-inner-glow", // Subtle Glass 内发光斜角变量
  PILL_INNER_GLOW: "--sd-rt-pill-inner-glow", // Floating Pill Glass 内发光斜角变量
  SUBTLE_SHADOW: "--sd-rt-subtle-shadow", // Subtle Glass 环境投影变量
  PILL_SHADOW: "--sd-rt-pill-shadow", // Floating Pill Glass 环境投影变量
  ROW_HOVER_BG: "--sd-rt-row-hover-bg", // 无边框列表行悬浮高亮底色变量
  ROW_ACTIVE_BG: "--sd-rt-row-active-bg", // 无边框列表行按压高亮底色变量
  INSET_BG: "--sd-rt-inset-bg", // GlassInset 常规底色变量
  INSET_BG_HOVER: "--sd-rt-inset-bg-hover", // GlassInset 悬浮底色变量
  INSET_BORDER: "--sd-rt-inset-border", // GlassInset 细描边颜色变量
  DIVIDER_COLOR: "--sd-rt-divider-color", // 右键菜单分组分割线颜色变量
  LOCK_UNLOCKED_BG: "--sd-rt-lock-unlocked-bg", // 编辑态未锁定圆标背景色变量
  LOCK_UNLOCKED_BORDER: "--sd-rt-lock-unlocked-border", // 编辑态未锁定圆标描边色变量
  RESIZE_STROKE: "--sd-rt-resize-stroke", // 编辑态右下圆弧缩放手柄描边色变量
  HUD_SCRIM_BG: "--sd-rt-hud-scrim-bg", // HUD 背板底色变量
  HUD_SCRIM_BACKDROP: "--sd-rt-hud-scrim-backdrop", // HUD 背板模糊滤镜变量
  OVERLAY_BACKDROP: "--sd-rt-overlay-backdrop", // 浮层磨砂遮蔽层实时背景模糊滤镜变量
  OVERLAY_MENU_BG: "--sd-rt-overlay-menu-bg", // 右键上下文菜单磨砂遮蔽底色变量
  OVERLAY_SURFACE_BG: "--sd-rt-overlay-surface-bg", // 历史抽屉与拖拽提升面板磨砂遮蔽底色变量
  OVERLAY_PILL_BG: "--sd-rt-overlay-pill-bg", // 顶层悬浮胶囊磨砂遮蔽底色变量
  ACCENT_INK: "--sd-rt-accent-ink", // 实心强调色前景自适应文字颜色变量
  SPECULAR_ANGLE: "--sd-specular-angle", // 昼夜光学节律驱动的镜面斜角高光方位角变量
} as const;

/** 昼夜光学节律镜面高光方位角离散步进计算常量表。 */
export const CIRCADIAN_OPTICS_CONSTANTS = {
  MORNING_ANGLE_DEG: 118, // 清晨太阳升起时的起始镜面高光方位角
  NOON_ANGLE_DEG: 135, // 正午时分的标准 135 度镜面高光方位角
  EVENING_ANGLE_DEG: 165, // 黄昏与夜间收敛的温和镜面高光方位角
  MORNING_START_HOUR: 6, // 清晨光学节律起始小时（06:00）
  NOON_HOUR: 12, // 正午光学节律中点小时（12:00）
  EVENING_END_HOUR: 20, // 黄昏光学节律终点小时（20:00）
  BUCKET_MINUTES: 30, // 昼夜光学角度离散更新的时间分桶步长分钟数
  MINUTES_PER_HOUR: 60, // 小时与分钟换算进制常数
} as const;

/** 指针跟随镜面高光与 M2 微距倾斜运行时自定义属性与无障碍禁用检测常量表。 */
export const POINTER_SPECULAR_CONSTANTS = {
  PTR_X_VAR: "--sd-ptr-x", // 指针相对玻璃卡片左上角的水平坐标 CSS 变量名
  PTR_Y_VAR: "--sd-ptr-y", // 指针相对玻璃卡片左上角的垂直坐标 CSS 变量名
  PTR_LAST_X_VAR: "--sd-ptr-last-x", // 指针离焦淡出阶段驻留的末帧水平坐标变量名
  PTR_LAST_Y_VAR: "--sd-ptr-last-y", // 指针离焦淡出阶段驻留的末帧垂直坐标变量名
  PTR_OPACITY_VAR: "--sd-ptr-opacity", // 指针双层追光平滑淡入淡出不透明度变量名
  FADE_OUT_MS: 240, // M1 指针离焦后追光平滑淡出并延迟清理变量的毫秒时长
  MAX_TILT_DEG: 2.0, // M2 内部内容层微距 3D 倾斜允许的最大克制角度
  MAX_PARALLAX_PX: 2.0, // M2 内部内容层微距视差平移允许的最大像素偏移
  WILL_CHANGE_RELEASE_MS: 300, // 交互结束后延迟释放单卡合成层预算的毫秒时长
  POINTER_ACTIVE_ATTR: "data-pointer-active", // 标识玻璃卡片处于指针高光激活态的属性名
  POINTER_ACTIVE_VALUE: "true", // 指针高光激活态属性值
  DATASET_TRUE: "true", // 根节点无障碍降级状态启用时的字符串值
  REDUCED_MOTION_MEDIA_QUERY: "(prefers-reduced-motion: reduce)", // 系统减弱动效媒体查询字符串
  DRAGGING_CLASS_NAME: "sd-widget-dragging", // 拖拽或缩放交互期间跳过光标高光追踪的卡片样式类名
  EDITING_CLASS_NAME: "sd-widget-editing", // 编辑态未锁定卡片跳过光标高光追踪的样式类名
  EDITING_LOCKED_CLASS_NAME: "sd-widget-editing--locked", // 编辑态已锁定卡片跳过光标高光追踪的样式类名
  EDIT_MODE_ANCESTOR_SELECTOR: '[data-edit-mode="true"]', // 检测卡片处于桌面编辑模式的祖先容器属性选择器
} as const;

/** 小组件 7 套风格预设、五层光学合成与 WCAG 主色护盾计算常量表。 */
export const WIDGET_APPEARANCE_CONSTANTS = {
  SCRIM_TARGET_LUMINANCE: 0.108, // 暗护盾合成后目标有效背景相对亮度上限
  SCRIM_BASE_LUMINANCE: 0.015, // 暗主色护盾基底相对亮度常数
  SCRIM_AUTO_MIN_ALPHA: 0.28, // 暗护盾反解公式最小安全透明度下界
  SCRIM_AUTO_MAX_ALPHA: 0.72, // 暗护盾反解公式最大安全透明度上界
  SCRIM_HARD_FLOOR: 0.2, // 契约硬锁定的护盾透明度绝对下限
  SCRIM_LIGHT_DELTA: -0.08, // 轻护盾相对自动基准的透明度偏移量
  SCRIM_LIGHT_HIGH_P90_THRESHOLD: 0.75, // 高亮照片触发轻护盾锁底的高光亮度分界值
  SCRIM_LIGHT_HIGH_P90_FLOOR: 0.62, // 高亮照片在轻护盾档位下的最低安全透明度
  SCRIM_MEDIUM_DELTA: 0.08, // 中护盾相对自动基准的透明度增量
  SCRIM_MEDIUM_MAX_ALPHA: 0.8, // 中护盾透明度封顶上限
  SCRIM_STRONG_DELTA: 0.18, // 浓护盾相对自动基准的透明度增量
  SCRIM_STRONG_MAX_ALPHA: 0.86, // 浓护盾透明度封顶上限
  SCRIM_LIGHT_MODE_MIN_ALPHA: 0.58, // 亮雾护盾配深墨水时的最低可读不透明度
  SCRIM_WARN_P90_THRESHOLD: 0.55, // 触发低对比度安全护盾提示的高光亮度阈值
  OPAQUE_BACKDROP_THRESHOLD: 0.88, // 背景图不透明度达到该值时关闭原生玻璃底座以节省算力
  DEFAULT_BLUR_RADIUS_PX: 22, // 模糊背景图默认高斯模糊半径像素值
  DEFAULT_IMAGE_OPACITY: 0.68, // 模糊背景图默认推荐不透明度
  DEFAULT_VIGNETTE: 0.65, // 默认方向性暗角渐晕强度
  DEFAULT_P90_LUMINANCE: 0.45, // 未提供高光亮度元数据时保守兜底的 90 分位亮度
  DEFAULT_FOCAL_PCT: 50, // 背景图默认居中焦点百分比坐标
  DEFAULT_MESH_INTENSITY_DARK: 0.28, // 极光柔光网暗色模式默认色彩强度
  DEFAULT_MESH_INTENSITY_LIGHT: 0.22, // 极光柔光网亮色模式默认色彩强度
  DEFAULT_MESH_ANGLE_DEG: 135, // 极光柔光网默认径向方位角
  DEFAULT_MESH_COLORS: ["#4F6EF7", "#38BDF8", "#A855F7"] as const, // 极光柔光网默认三色邻近光谱
  DEFAULT_SOLID_DARK: "#1D2029", // 实色背景暗色兜底填充色
  DEFAULT_SOLID_LIGHT: "#F4F6FA", // 实色背景亮色兜底填充色
  WARM_PAPER_ACCENT_DARK: "#FFB340", // 暖纸手账风暗色默认顶部饰条暖金色
  WARM_PAPER_ACCENT_LIGHT: "#C97A00", // 暖纸手账风亮色默认顶部饰条琥珀金色
  CORNER_DEFAULT_PX: 22, // 默认圆角档位外圆角像素值
  CORNER_COMPACT_PX: 16, // 紧凑圆角档位外圆角像素值
  CORNER_SHARP_PX: 12, // 利落圆角档位外圆角像素值
  INNER_RADIUS_INSET_PX: 10, // 同心内圆角相对外圆角的内缩差值像素
  MIN_INNER_RADIUS_PX: 6, // 同心内圆角最小下限像素值
  PAD_COMPACT_PX: 10, // 紧凑内容密度内边距像素值
  PAD_COMFORTABLE_PX: 14, // 舒适内容密度内边距像素值
  PAD_SPACIOUS_PX: 18, // 舒展内容密度内边距像素值
  GAP_COMPACT_PX: 6, // 紧凑内容密度子栅格间距像素值
  GAP_COMFORTABLE_PX: 8, // 舒适内容密度子栅格间距像素值
  GAP_SPACIOUS_PX: 12, // 舒展内容密度子栅格间距像素值
  FONT_EDITORIAL_DISPLAY: '"SF Pro Display", "New York", Georgia, serif', // 极简杂志预设展示标题字体栈
  FONT_WARM_PAPER_DISPLAY: '"New York", "Songti SC", Georgia, serif', // 暖纸手账预设展示标题字体栈
  BLUR_PREVIEW_SCALE: 1.14, // 滑块拖动实时预览时为防止高斯模糊露边施加的单元素缩放倍率
} as const;

// 定义小组件 7 套外观预设、五层光学合成、WCAG 主色护盾与表面透明度缩放常量。

/** 小组件 7 套风格预设、五层光学合成与 WCAG 主色护盾计算常量表。 */
export const WIDGET_APPEARANCE_CONSTANTS = {
  SCRIM_TARGET_LUMINANCE: 0.108, // 暗护盾合成后目标有效背景相对亮度上限
  SCRIM_BASE_LUMINANCE: 0.015, // 暗主色护盾基底相对亮度常数
  SCRIM_AUTO_MIN_ALPHA: 0.28, // 暗护盾反解公式最小安全透明度下界
  SCRIM_AUTO_MAX_ALPHA: 0.72, // 暗护盾反解公式最大安全透明度上界
  SCRIM_HARD_FLOOR: 0.2, // 契约硬锁定的护盾透明度绝对下限
  SCRIM_HARD_CEILING: 0.85, // 契约硬锁定的护盾透明度绝对上限
  SCRIM_ALPHA_DECIMALS: 3, // 主色护盾最终不透明度序列化保留的小数位数
  ASSET_SCHEME_PREFIX: "smartdesktop://assets/", // 原生受控小组件背景资产协议前缀
  INLINE_URL_PREFIXES: ["data:", "blob:"] as const, // 允许瞬态预览直接渲染的本地内存图前缀
  MESH_MIN_COLORS: 2, // 极光柔光网自定义渐变所需的最小色标数量
  PERCENT_SCALE: 100, // 归一化浮点强度换算百分比的乘数
  MESH_SUB_MIN_PCT: 8, // 极光柔光网次级径向光斑最小不透明度百分比下界
  MESH_SUB_RATIO: 0.78, // 极光柔光网次级径向光斑相对主光斑的衰减系数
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

/** 小组件表面透明度乘数裁剪边界与局部 CSS 变量名常量集合。 */
export const SURFACE_OPACITY_CONSTANTS = {
  MIN_MULTIPLIER: 0.6, // 契约允许的卡片表面透明度最小乘数
  MAX_MULTIPLIER: 1.4, // 契约允许的卡片表面透明度最大乘数
  DEFAULT_MULTIPLIER: 1, // 默认中性表面透明度乘数（与历史基线零像素偏移）
  CSS_VAR_OPACITY: "--sd-card-surface-opacity", // 卡片表面透明度乘数局部 CSS 变量名
  CSS_VAR_FILL: "--sd-card-surface-fill", // 卡片缩放后表面底衬填充色局部 CSS 变量名
  TINTED_FROST_DOMINANT_EXPR: "var(--sd-card-dominant, var(--sd-accent))", // 重彩磨砂染混入的主色 CSS 表达式
} as const;

/** 清玻璃在深/浅外观与三档壁纸色调下的 WCAG AA 最低安全不透明度下界表。 */
export const SUBTLE_SAFE_MIN_ALPHA = {
  dark: {
    dark: 0.14, // 暗色外观配深壁纸允许的最低清玻璃不透明度
    vibrant: 0.36, // 暗色外观配高彩壁纸保障文本可读的最低不透明度
    light: 0.56, // 暗色外观配浅壁纸保障 WCAG AA 的最低不透明度
  },
  light: {
    light: 0.1, // 亮色外观配浅壁纸允许的最低清玻璃不透明度
    vibrant: 0.26, // 亮色外观配高彩壁纸保障文本可读的最低不透明度
    dark: 0.58, // 亮色外观配深壁纸保障 WCAG AA 的最低不透明度
  },
} as const;

/** 五类显式填充小组件预设在暗/亮外观下的基准填充色与安全缩放透明度边界表。 */
export const PRESET_SURFACE_FILLS = {
  aurora_mesh: {
    dark: { rgb: [16, 19, 28] as const, alpha: 0.34, minAlpha: 0.2, maxAlpha: 0.88 }, // 极光柔光网暗色底衬填充参数
    light: { rgb: [252, 253, 255] as const, alpha: 0.44, minAlpha: 0.26, maxAlpha: 0.92 }, // 极光柔光网亮色底衬填充参数
  },
  editorial_mono: {
    dark: { rgb: [18, 19, 22] as const, alpha: 0.4, minAlpha: 0.24, maxAlpha: 0.88 }, // 极简杂志暗色底衬填充参数
    light: { rgb: [252, 253, 254] as const, alpha: 0.54, minAlpha: 0.32, maxAlpha: 0.92 }, // 极简杂志亮色底衬填充参数
  },
  warm_paper: {
    dark: { rgb: [35, 32, 27] as const, alpha: 0.92, minAlpha: 0.6, maxAlpha: 1 }, // 暖纸手账暗色底衬填充参数
    light: { rgb: [250, 246, 238] as const, alpha: 0.94, minAlpha: 0.62, maxAlpha: 1 }, // 暖纸手账亮色底衬填充参数
  },
  neon_telemetry: {
    dark: { rgb: [12, 15, 22] as const, alpha: 0.58, minAlpha: 0.35, maxAlpha: 0.88 }, // 极客仪表盘暗色底衬填充参数
    light: { rgb: [244, 247, 252] as const, alpha: 0.72, minAlpha: 0.43, maxAlpha: 0.92 }, // 极客仪表盘亮色底衬填充参数
  },
  tinted_frost: {
    dark: {
      rgb: [18, 22, 30] as const, // 重彩磨砂染暗色底层 RGB
      alpha: 0.42, // 重彩磨砂染暗色基准底层透明度
      minAlpha: 0.25, // 重彩磨砂染暗色底层透明度下限
      maxAlpha: 0.88, // 重彩磨砂染暗色底层透明度上限
      tintPct: 24, // 重彩磨砂染暗色基准主色混合百分比
      minTintPct: 14, // 重彩磨砂染暗色主色混合百分比下限
      maxTintPct: 34, // 重彩磨砂染暗色主色混合百分比上限
    },
    light: {
      rgb: [252, 253, 255] as const, // 重彩磨砂染亮色底层 RGB
      alpha: 0.52, // 重彩磨砂染亮色基准底层透明度
      minAlpha: 0.31, // 重彩磨砂染亮色底层透明度下限
      maxAlpha: 0.92, // 重彩磨砂染亮色底层透明度上限
      tintPct: 16, // 重彩磨砂染亮色基准主色混合百分比
      minTintPct: 10, // 重彩磨砂染亮色主色混合百分比下限
      maxTintPct: 24, // 重彩磨砂染亮色主色混合百分比上限
    },
  },
} as const;

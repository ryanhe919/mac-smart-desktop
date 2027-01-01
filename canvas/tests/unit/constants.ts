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
  DARK_SUBTLE_BG: "rgba(18, 20, 26, 0.28)", // 暗色深壁纸 Subtle 清玻璃预期底色
  DARK_REGULAR_BG: "rgba(22, 24, 30, 0.46)", // 暗色深壁纸 Regular 清玻璃预期底色
  DARK_PILL_BG: "rgba(26, 28, 36, 0.58)", // 暗色深壁纸 Floating Pill 清玻璃预期底色
  DARK_TEXT_PRIMARY: "rgba(241, 244, 250, 0.95)", // 暗色主文本前景色预期值（OhMyMacTheme ink）
  DARK_TEXT_SECONDARY: "rgba(192, 200, 214, 0.86)", // 暗色次要文本前景色预期值（OhMyMacTheme detail）
  DARK_MID_LUMINANCE_SUBTLE_BG: "rgba(18, 20, 26, 0.32)", // 暗色深壁纸 L=0.38 连续微调后 Subtle 预期底色
  DARK_VIBRANT_REGULAR_BG: "rgba(22, 24, 30, 0.76)", // 暗色高彩 L=0.55 时 Regular 预期底色
  DARK_LIGHT_REGULAR_BG: "rgba(22, 24, 30, 0.82)", // 暗色浅壁纸 Regular 预期底色
  DARK_LIGHT_BORDER: "rgba(255, 255, 255, 0.28)", // 暗色浅壁纸加强镜面描边预期色
  DARK_EXTREME_PILL_BG: "rgba(26, 28, 36, 0.88)", // 暗色高彩 L=1.0 时 Pill 预期底色（上限封顶 0.88）
  LIGHT_SUBTLE_BG: "rgba(255, 255, 255, 0.16)", // 亮色浅壁纸去乳白 Subtle 清玻璃预期底色
  LIGHT_REGULAR_BG: "rgba(252, 253, 255, 0.34)", // 亮色浅壁纸 Regular 清玻璃预期底色
  LIGHT_PILL_BG: "rgba(254, 254, 255, 0.48)", // 亮色浅壁纸 Floating Pill 清玻璃预期底色
  LIGHT_TEXT_PRIMARY: "rgba(23, 26, 33, 0.94)", // 亮色主文本前景色预期值（OhMyMacTheme ink）
  LIGHT_TEXT_SECONDARY: "rgba(76, 86, 103, 0.88)", // 亮色次要文本前景色预期值（OhMyMacTheme detail）
  LIGHT_MID_LUMINANCE_SUBTLE_BG: "rgba(255, 255, 255, 0.21)", // 亮色浅壁纸 L=0.55 连续微调后 Subtle 预期底色
  LIGHT_VIBRANT_REGULAR_BG: "rgba(252, 253, 255, 0.64)", // 亮色高彩 L=0.35 时 Regular 预期底色
  LIGHT_DARK_REGULAR_BG: "rgba(252, 253, 255, 0.88)", // 亮色深壁纸 Regular 预期底色
  REDUCED_BLUR: "0px", // 降低透明度模式下模糊半径预期值
  REDUCED_SATURATE: "100%", // 降低透明度模式下饱和度预期值
  NORMAL_BLUR: "24px", // 正常玻璃态基准模糊半径预期值
  NORMAL_SATURATE: "185%", // 正常深/浅匹配壁纸基准饱和度预期值
  DARK_VIBRANT_SATURATE: "155%", // 暗色高彩壁纸饱和度上限预期值
  DARK_LIGHT_SATURATE: "160%", // 暗色浅壁纸饱和度上限预期值
  LIGHT_VIBRANT_SATURATE: "150%", // 亮色高彩壁纸饱和度上限预期值
  LIGHT_DARK_SATURATE: "165%", // 亮色深壁纸饱和度上限预期值
  DARK_REDUCED_SUBTLE_BG: "#1B1D22", // 暗色降透明 Subtle 预期不透明实面色（OhMyMacTheme panel）
  DARK_REDUCED_REGULAR_BG: "#23262D", // 暗色降透明 Regular 预期不透明实面色（OhMyMacTheme soft）
  DARK_REDUCED_PILL_BG: "#25282E", // 暗色降透明 Floating Pill 预期不透明实面色（OhMyMacTheme paper）
  LIGHT_REDUCED_SUBTLE_BG: "#F3F5F8", // 亮色降透明 Subtle 预期不透明实面色（OhMyMacTheme soft）
  LIGHT_REDUCED_REGULAR_BG: "#FCFCFD", // 亮色降透明 Regular 预期不透明实面色（OhMyMacTheme panel）
  LIGHT_REDUCED_PILL_BG: "#FFFFFF", // 亮色降透明 Floating Pill 预期不透明实面色（OhMyMacTheme paper）
  CONTRAST_RING_SUBSTRING: "0 0 0 0.5px rgba(0, 0, 0, 0.24)", // 暗色配浅壁纸外轮廓对比微环片段
  DARK_ACCENT_SAMPLE: "#0062CC", // 应搭配浅色前景文字的深色强调色样本
  BRIGHT_ACCENT_SAMPLE: "#FFD60A", // 应搭配深色前景文字的高亮强调色样本
  ACCENT_INK_WHITE: "#FFFFFF", // 深强调色按钮前景白字预期值
  ACCENT_INK_DARK: "#171A21", // 亮强调色按钮前景深字预期值（OhMyMacTheme ink）
  BACKDROP_NONE: "none", // 降透明态运行时背景滤镜关闭预期值
  OUTER_RADIUS: "22px", // 外层同心圆角预期值（对齐原生 NSGlassEffectView）
  INNER_RADIUS: "14px", // 右键菜单与局部子块同心圆角预期值
  PILL_RADIUS: "9999px", // 胶囊圆角预期值
  RENDER_SURFACE_NATIVE: "native", // 真机原生玻璃融合通道标记值
  RENDER_SURFACE_MOCK: "mock", // 浏览器或降级清玻璃通道标记值
  FORCE_MOCK_SURFACE_ATTR: "data-force-mock-surface", // 离屏审校阻断原生透明表面覆写的根节点数据属性名
  FORCE_MOCK_SURFACE_TRUE: "true", // 启用离屏清玻璃表面锁定的布尔字符串标记值
} as const;

/** 浮层磨砂遮蔽层四个运行时变量在暗亮与降透明态下的预期精确值常量集合。 */
export const EXPECTED_OVERLAY_SHIELD_VALUES = {
  DARK_NORMAL: {
    backdrop: "blur(28px) saturate(185%)", // 暗色正常透明态浮层磨砂遮蔽滤镜预期值
    menuBg: "rgba(35, 38, 45, 0.84)", // 暗色模式右键上下文菜单磨砂遮蔽预期底色
    surfaceBg: "rgba(27, 29, 34, 0.78)", // 暗色模式历史抽屉与拖拽面板磨砂遮蔽预期底色
    pillBg: "rgba(37, 40, 46, 0.76)", // 暗色模式顶层悬浮胶囊磨砂遮蔽预期底色
  },
  LIGHT_NORMAL: {
    backdrop: "blur(28px) saturate(185%)", // 亮色正常透明态浮层磨砂遮蔽滤镜预期值
    menuBg: "rgba(252, 252, 253, 0.84)", // 亮色模式右键上下文菜单磨砂遮蔽预期底色
    surfaceBg: "rgba(252, 252, 253, 0.78)", // 亮色模式历史抽屉与拖拽面板磨砂遮蔽预期底色
    pillBg: "rgba(255, 255, 255, 0.76)", // 亮色模式顶层悬浮胶囊磨砂遮蔽预期底色
  },
  DARK_REDUCED: {
    backdrop: "none", // 暗色降透明态浮层磨砂遮蔽关闭预期值
    menuBg: "#23262D", // 暗色降透明态右键上下文菜单不透明实面预期底色（OhMyMacTheme soft）
    surfaceBg: "#23262D", // 暗色降透明态抽屉与拖拽面板不透明实面预期底色（OhMyMacTheme soft）
    pillBg: "#25282E", // 暗色降透明态顶层悬浮胶囊不透明实面预期底色（OhMyMacTheme paper）
  },
  LIGHT_REDUCED: {
    backdrop: "none", // 亮色降透明态浮层磨砂遮蔽关闭预期值
    menuBg: "#FCFCFD", // 亮色降透明态右键上下文菜单不透明实面预期底色（OhMyMacTheme panel）
    surfaceBg: "#FCFCFD", // 亮色降透明态抽屉与拖拽面板不透明实面预期底色（OhMyMacTheme panel）
    pillBg: "#FFFFFF", // 亮色降透明态顶层悬浮胶囊不透明实面预期底色（OhMyMacTheme paper）
  },
} as const;

/** 覆盖暗亮、降透明及原生融合通道的浮层遮蔽矩阵测试场景表。 */
export const OVERLAY_SHIELD_SCENARIOS = [
  {
    theme: THEME_TEST_CASES.DARK_DARK,
    mode: "mock" as const,
    surface: EXPECTED_TOKEN_VALUES.RENDER_SURFACE_MOCK,
    overlay: EXPECTED_OVERLAY_SHIELD_VALUES.DARK_NORMAL,
  }, // 暗色 Mock 通道正常浮层磨砂遮蔽场景
  {
    theme: THEME_TEST_CASES.DARK_DARK,
    mode: "native" as const,
    surface: EXPECTED_TOKEN_VALUES.RENDER_SURFACE_NATIVE,
    overlay: EXPECTED_OVERLAY_SHIELD_VALUES.DARK_NORMAL,
  }, // 暗色 Native 通道正常浮层磨砂遮蔽场景
  {
    theme: THEME_TEST_CASES.LIGHT_LIGHT,
    mode: "mock" as const,
    surface: EXPECTED_TOKEN_VALUES.RENDER_SURFACE_MOCK,
    overlay: EXPECTED_OVERLAY_SHIELD_VALUES.LIGHT_NORMAL,
  }, // 亮色 Mock 通道正常浮层磨砂遮蔽场景
  {
    theme: THEME_TEST_CASES.LIGHT_LIGHT,
    mode: "native" as const,
    surface: EXPECTED_TOKEN_VALUES.RENDER_SURFACE_NATIVE,
    overlay: EXPECTED_OVERLAY_SHIELD_VALUES.LIGHT_NORMAL,
  }, // 亮色 Native 通道正常浮层磨砂遮蔽场景
  {
    theme: THEME_TEST_CASES.DARK_REDUCED,
    mode: "mock" as const,
    surface: EXPECTED_TOKEN_VALUES.RENDER_SURFACE_MOCK,
    overlay: EXPECTED_OVERLAY_SHIELD_VALUES.DARK_REDUCED,
  }, // 暗色降透明 Mock 通道实面降级场景
  {
    theme: THEME_TEST_CASES.DARK_REDUCED,
    mode: "native" as const,
    surface: EXPECTED_TOKEN_VALUES.RENDER_SURFACE_MOCK,
    overlay: EXPECTED_OVERLAY_SHIELD_VALUES.DARK_REDUCED,
  }, // 暗色降透明 Native 通道回退实面场景
  {
    theme: THEME_TEST_CASES.LIGHT_REDUCED,
    mode: "mock" as const,
    surface: EXPECTED_TOKEN_VALUES.RENDER_SURFACE_MOCK,
    overlay: EXPECTED_OVERLAY_SHIELD_VALUES.LIGHT_REDUCED,
  }, // 亮色降透明 Mock 通道实面降级场景
  {
    theme: THEME_TEST_CASES.LIGHT_REDUCED,
    mode: "native" as const,
    surface: EXPECTED_TOKEN_VALUES.RENDER_SURFACE_MOCK,
    overlay: EXPECTED_OVERLAY_SHIELD_VALUES.LIGHT_REDUCED,
  }, // 亮色降透明 Native 通道回退实面场景
] as const;

/** 验证连续亮度细调公式的暗/亮中间亮度主题测试样本集合。 */
export const CONTINUOUS_LUMINANCE_CASES = {
  DARK_MID: {
    appearance: "dark",
    accentColor: "#409CFF",
    wallpaperTone: "dark",
    wallpaperLuminance: 0.38,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 暗色外观 L=0.38 验证 +0.04 连续不透明度增量的主题样本
  LIGHT_MID: {
    appearance: "light",
    accentColor: "#0062CC",
    wallpaperTone: "light",
    wallpaperLuminance: 0.55,
    reducedTransparency: false,
    reducedMotion: false,
  } satisfies ThemeState, // 亮色外观 L=0.55 验证 +0.05 连续不透明度增量的主题样本
} as const;

/** 点击穿透热区同步单元测试使用的几何矩形、原生玻璃属性与防抖时序常量集合。 */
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
  SAMPLE_HIT_ID: "w-project-pods", // 测试热区稳定复用标识
  ALT_HIT_ID: "sd-context-menu", // 变更后热区稳定复用标识
  WIDGET_CORNER_RADIUS: 22, // 小组件热区同步圆角像素值
  MENU_CORNER_RADIUS: 14, // 右键菜单热区同步圆角像素值
  INVALID_RADIUS_NEGATIVE: "-4", // 应被忽略的负值圆角属性字符串
  INVALID_RADIUS_OVER_MAX: "12000", // 应被忽略的超上限圆角属性字符串
  INVALID_GLASS_STYLE: "acrylic", // 应被忽略的非法原生玻璃样式属性字符串
  OVERLONG_HIT_ID_LENGTH: 130, // 超出 128 字符上限的非法热区标识长度
  OVERLONG_HIT_ID_CHAR: "z", // 构造超长热区标识使用的填充字符
  VALID_TINT_UPPER: "#0A84FF", // 合法大写六位十六进制微染颜色正例
  VALID_TINT_LOWER: "#30d158", // 合法小写六位十六进制微染颜色正例
  INVALID_TINT_SHORT: "#FFF", // 应被忽略的三位简写非法微染颜色负例
  INVALID_TINT_NON_HEX: "#GGGGGG", // 应被忽略的非十六进制非法微染颜色负例
  HOVERED_TRUE: "true", // 声明热区当前处于桌面常态悬浮的属性值
  HOVERED_FALSE: "false", // 声明热区当前处于非悬浮态的属性值
  HOVERED_INVALID: "maybe", // 应被忽略的非法悬浮态属性值
} as const;

/** 通用小组件抽象基类与注册表单元测试使用的常量集合。 */
export const WIDGET_REGISTRY_TEST_CONSTANTS = {
  EXPECTED_BUILTIN_TEMPLATES: [
    "project_pods",
    "dev_ports",
    "context_brief",
    "inbox_dock",
    "quick_note",
    "blocks",
  ] as const, // 默认注册表必须包含的全部 6 个内置模板标识列表
  EXPECTED_GLASS_TINTS: {
    project_pods: "#0A84FF",
    quick_note: "#FF9F0A",
    dev_ports: "#30D158",
    context_brief: "#8944FF",
    inbox_dock: "#32ADE6",
    blocks: "#5E5CE6",
  } as const, // 六大内置 Apple Tinted Liquid Glass 模块预期六位十六进制微染色板
  CUSTOM_EYEBROW_LABEL: "自定义扩展卡", // 自定义子类覆写返回的语义微标文案
  CUSTOM_BODY_TEXT: "零侵入扩展内容", // 自定义子类渲染的业务正文内容
  CUSTOM_MENU_ID: "custom-copy-metric", // 自定义子类注入右键菜单的专属项标识
  CUSTOM_MENU_LABEL: "复制扩展指标", // 自定义子类注入右键菜单的专属项文案
  CUSTOM_COPY_PAYLOAD: "metric:99%", // 自定义子类触发剪贴板动作传递的测试文本
  FALLBACK_SIZE_GRID: { x: 0, y: 0, w: 5, h: 4 }, // 非标准宽高用于验证尺寸回退至 sizeHint 的网格矩形
} as const;

/** 隔离沙箱 srcdoc 文档拼装单元测试使用的载荷、CSP 片段与 SDK 标记常量集合。 */
export const SANDBOX_DOC_TEST_CONSTANTS = {
  CHANNEL_TOKEN: "sd-sb-unit-token-01", // 沙箱文档组装单元测试使用的信道令牌
  SAMPLE_HTML: '<div class="sd-glass-inset"><span class="sd-mono-tabular">7d 00h</span></div>', // 沙箱文档单元测试使用的合法微组件片段
  INJECTION_STATE_VALUE: '</script><img src=x onerror="alert(1)">&test', // 验证内联脚本转义防闭合注入的恶意状态载荷
  ESCAPED_SCRIPT_TAG_SUBSTRING: "\\u003c/script\\u003e", // 期望在序列化初始状态中出现的转义结束标签片段
  REQUIRED_CSP_DIRECTIVES: [
    "default-src 'none'",
    "connect-src 'none'",
    "script-src 'unsafe-inline'",
    "style-src 'unsafe-inline'",
  ] as const, // 沙箱 CSP meta 必须严格包含的核心零网络隔离指令列表
  REQUIRED_UTILITY_SELECTORS: [
    ".sd-glass-card",
    ".sd-glass-inset",
    ".sd-glass-pill",
    ".sd-mono-tabular",
    "background: transparent",
  ] as const, // 沙箱自动注入样式必须包含的 Liquid Glass 工具类与透明背景规则
  REQUIRED_SDK_MARKERS: [
    'Object.defineProperty(window,"SmartDesktop"',
    '"sd:theme"',
    '"sd:signal"',
    '"sd:storage:sync"',
    '"sd:subscribe"',
    '"sd:action"',
  ] as const, // 沙箱注入脚本必须包含的受控 SDK 定义与双向消息主题常量
  TITLE_SAMPLE_FULL: "V1.0 发布倒计时", // 沙箱单标题去重单测使用的标准组件标题
  TITLE_SAMPLE_WITH_SUFFIX: "V1.0 发布倒计时 · 里程碑", // 含分隔符前缀匹配验证使用的复合标题
  TITLE_SAMPLE_SHORT: "X", // 低于最小匹配字符数的单字符标题样本
  TITLE_HTML_H1: "<div><h1>发布倒计时</h1><span>7d</span></div>", // 含 h1 标题标签的正例 HTML
  TITLE_HTML_H2: "<div><h2>系统时钟</h2><span>12:00</span></div>", // 含 h2 标题标签的正例 HTML
  TITLE_HTML_H3: "<div><h3>番茄钟</h3><span>25:00</span></div>", // 含 h3 标题标签的正例 HTML
  TITLE_HTML_HEADER: "<div><header>实时指标</header><div>99%</div></div>", // 含语义 header 标签的正例 HTML
  TITLE_HTML_SANDBOX_CLASS:
    '<div class="sd-bento-tile"><span class="sd-sandbox-title">时钟</span></div>', // 含 sd-sandbox-title 语义类名的正例 HTML
  TITLE_HTML_WIDGET_CLASS: '<div class="sd-widget-title">自定义标题</div>', // 含 sd-widget-title 语义类名的正例 HTML
  TITLE_HTML_VISIBLE_TEXT:
    '<div class="sd-bento-tile"><span>V1.0 发布倒计时</span><strong>7d 00h</strong></div>', // 可见正文直接包含完整组件标题的正例 HTML
  TITLE_HTML_SCRIPT_STYLE_ONLY:
    '<style>/* V1.0 发布倒计时 */ .x{content:"<h1>fake</h1>";}</style><div class="sd-hero-value">7d 00h</div><script>var label="V1.0 发布倒计时";</script>', // 仅在 script 与 style 中出现标题或标签的负例 HTML
  TITLE_HTML_PURE_METRIC: '<div class="sd-bento-tile"><span class="sd-hero-value">42%</span></div>', // 纯指标无标题且不含标题文本的负例 HTML
  TITLE_HTML_COMMENT_HEADING: '<!-- <h1>Clock</h1> --><div class="sd-hero-value">12:00</div>', // 仅在 HTML 注释内含 h1 标题的负例 HTML
  TITLE_SAMPLE_SHORT_ASCII_PREFIX: "AI: 每日一句", // 含过短 ASCII 前缀不应误匹配正文的标题样本
  TITLE_HTML_BODY_DAILY: '<div class="sd-bento-tile"><span>daily quote</span></div>', // 含 daily 正文测试短 ASCII 前缀防误判的负例 HTML
  TITLE_HTML_BODY_MAIN: '<div class="sd-bento-tile"><span>main focus</span></div>', // 含 main 正文测试短 ASCII 前缀防误判的负例 HTML
  TITLE_SAMPLE_ASCII_BOUNDARY: "Main · Stats", // 验证纯 ASCII 前缀词边界匹配的标题样本
  TITLE_HTML_BODY_REMAINING: '<div class="sd-bento-tile"><span>remaining 42%</span></div>', // 含 remaining 子串验证词边界防误命中的负例 HTML
  TITLE_HTML_BODY_MAIN_WORD: '<div class="sd-bento-tile"><span>Main dashboard</span></div>', // 开头含完整词 Main 验证词边界正常命中的正例 HTML
  TITLE_HTML_TAIL_ONLY:
    '<div class="sd-bento-tile"><p>01234567890123456789012345678901234567890123456789012345678901234567890123456789</p><span>V1.0 发布倒计时</span></div>', // 标题词仅出现在 72 字符头部区域之后正文尾段的负例 HTML
} as const;

/** 对话助手入站事件与三项 RPC 响应校验器单元测试使用的合法与畸形边界常量集合。 */
export const ASSISTANT_VALIDATOR_TEST_CONSTANTS = {
  SESSION_ID: "sess-unit-01", // 合法测试会话标识
  TURN_ID: "turn-unit-01", // 合法测试轮次标识
  CALL_ID: "call-unit-01", // 合法测试工具调用标识
  PROGRESS_MSG: "正在整理桌面组件", // 合法实时进度提示文案
  REPLY_TEXT: "已按要求完成桌面整理。", // 合法对话回复正文
  UNDO_REPLY_TEXT: "已撤回上一轮调整。", // 合法整轮撤销提示文案
  TOOL_SUMMARY: "已收纳 3 个未锁定组件", // 合法工具调用摘要文本
  CONFIRM_PROMPT: "涉及 2 个已锁定组件，是否确认一并处理？", // 合法涉锁确认提示文本
  LOCKED_ID_A: "w-project-pods", // 合法涉锁组件标识甲
  LOCKED_ID_B: "w-quick-note", // 合法涉锁组件标识乙
  LOCKED_TITLE_A: "活跃项目", // 合法涉锁组件标题甲
  LOCKED_TITLE_B: "调试命令速记", // 合法涉锁组件标题乙
  VALID_TS_MS: 1_798_516_900_000, // 合法事件封包毫秒时间戳
  VALID_STEP_INDEX: 2, // 合法步骤索引正例
  MAX_STEP_INDEX: 20, // 协议允许的最大步骤索引上界
  OVER_MAX_STEP_INDEX: 21, // 超出上界的非法步骤索引负例
  NEGATIVE_STEP_INDEX: -1, // 负值非法步骤索引负例
  FLOAT_STEP_INDEX: 1.5, // 非整数非法步骤索引负例
  VALID_VISUAL_SCORE: 94, // 合法百分制视觉评分正例
  OVER_MAX_VISUAL_SCORE: 101, // 超出 100 分上界的非法视觉评分负例
  NEGATIVE_VISUAL_SCORE: -1, // 负值非法视觉评分负例
  FLOAT_VISUAL_SCORE: 88.5, // 非整数非法视觉评分负例
  FORBIDDEN_TOOL_NAME: "run_shell", // 不在十七工具白名单中的危险工具名负例
  EXPECTED_TOOL_COUNT: 17, // 对话助手契约闭合的正交原子工具枚举总数
  EXPECTED_PHASE_COUNT: 8, // 对话助手实时进度事件执行阶段枚举总数（含 thinking_delta）
  WALLPAPER_TOOL_NAME: "generate_and_apply_wallpaper", // 第十三原子工具生成并替换桌面壁纸名称标识
  RUST_PLUGIN_TOOL_NAME: "design_rust_plugin_widget", // 第十四原子工具自动编写编译 Rust 插件小组件名称标识
  RUST_PLUGIN_EDIT_TOOL_NAME: "edit_rust_plugin_widget", // 第十七原子工具基于既有源码原地增量重编 Rust 插件名称标识
  RUST_PLUGIN_EDIT_PROGRESS_MSG: "正在基于现有源码增量修改并重编 Rust 原生采集插件小组件…", // 增量重编 Rust 插件工具合法实时进度文案
  RUST_PLUGIN_EDIT_TOOL_SUMMARY: "已基于现有源码增量重编 Rust 插件并更新绑定组件", // 增量重编 Rust 插件工具合法完成摘要文案
  WALLPAPER_PROGRESS_MSG: "正在生成适配液态玻璃小组件的桌面壁纸并替换…", // 壁纸生图工具合法实时进度文案
  WALLPAPER_TOOL_SUMMARY: "已通过 Codex GPT Image 2 生成并替换桌面壁纸", // 壁纸生图工具合法摘要文案
  INVALID_PHASE: "streaming", // 不在七态进度阶段枚举中的非法阶段负例
  INVALID_STATUS: "pending", // 不在三态工具终态枚举中的非法状态负例
  INVALID_OPERATION: "format_disk", // 不在四类涉锁操作枚举中的非法操作负例
  INVALID_ERROR_CODE: "NOT_AN_ERROR_CODE", // 不在错误码白名单中的非法错误码负例
  OVERLONG_ID_LEN: 129, // 超过 128 字符上限的非法标识长度
  OVERLONG_CALL_ID_LEN: 65, // 超过 64 字符上限的非法调用标识长度
  OVERLONG_SUMMARY_LEN: 201, // 超过 200 字符上限的非法摘要长度
  OVERLONG_UNDO_REPLY_LEN: 241, // 超过 240 字符上限的非法撤销回复长度
  OVERLONG_REPLY_LEN: 2001, // 超过 2000 字符上限的非法对话回复长度
  OVERLONG_TITLE_LEN: 81, // 超过 80 字符上限的非法组件标题长度
} as const;

/** canvas.command 入站唯一边界校验单元测试使用的正负例常量集合。 */
export const CANVAS_COMMAND_VALIDATOR_TEST_CONSTANTS = {
  VALID_TS_MS: 1_798_516_900_000, // 合法事件封包测试毫秒时间戳
  NEGATIVE_TS_MS: -1, // 负值非法事件时间戳负例
  FLOAT_TS_MS: 12.5, // 非整数非法事件时间戳负例
  INVALID_COMMAND: "toggle_stealth", // 不在闭合白名单内的非法命令枚举负例
  NUMERIC_INVALID_COMMAND: 123, // 非字符串类型的非法命令数值负例
  EVENT_KIND: "event", // 合法事件封包类型字段值
  WRONG_KIND: "request", // 非 event 封包类型负例
  EXTRA_KEY_VALUE: true, // 注入 payload 与顶层对象以验证额外字段拒绝的占位值
  EXTRA_TARGET_VALUE: "drawer", // 注入载荷以验证禁止多余目标字段的占位值
} as const;

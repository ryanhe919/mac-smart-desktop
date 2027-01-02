// 定义样式工坊 Popover 的几何锚定、7 套预设缩略卡、色点、分段标签与中文交互文案常量。
import type {
  WidgetBackdropScrimStrength,
  WidgetBorderStyle,
  WidgetCornerStyle,
  WidgetDensity,
  WidgetInkMode,
  WidgetStylePreset,
} from "@bridge/types";

/** 样式工坊三段式页签标识联合类型。 */
export type StyleStudioTab = "style" | "backdrop" | "effects";

/** 单张风格预设缩略瓷砖的展示元数据定义。 */
export interface StylePresetCardMeta {
  readonly id: WidgetStylePreset;
  readonly label: string;
  readonly subtitle: string;
}

/** 通用分段选择项的数据结构定义。 */
export interface StudioSegmentOption<T extends string> {
  readonly value: T;
  readonly label: string;
}

/** 样式工坊强调色预设色点条目定义。 */
export interface StudioAccentSwatch {
  readonly hex: string;
  readonly label: string;
}

/** 样式工坊几何尺寸、防遮挡间距、热区标识、防抖时长与文案常量集合。 */
export const STYLE_STUDIO_CONSTANTS = {
  POPOVER_WIDTH_PX: 304, // 样式工坊 Popover 固定宽度像素值
  POPOVER_MAX_HEIGHT_PX: 440, // 样式工坊 Popover 最大高度像素值
  ANCHOR_GAP_PX: 12, // 相对目标小组件侧边防遮挡水平或垂直间距像素值
  VIEWPORT_MARGIN_PX: 16, // 相对桌面视口四边的安全留白像素值
  CORNER_RADIUS_PX: 18, // 样式工坊容器及原生玻璃背板圆角像素值
  HIT_REGION_ID: "sd-style-studio", // 样式工坊同步原生玻璃背板池的稳定热区标识
  SCRIM_HIT_REGION_ID: "sd-style-studio-scrim", // 样式工坊点击外部关闭透明捕获层的热区标识
  SCRIM_CORNER_RADIUS_PX: 0, // 样式工坊外部透明捕获层的零圆角值
  SCRIM_GLASS_STYLE: "none", // 样式工坊外部透明捕获层不挂载原生玻璃底座
  SCRIM_ARIA_LABEL: "点击空白关闭外观与风格面板", // 样式工坊外部透明捕获层的无障碍标签
  UNDO_TOAST_HIT_ID: "sd-style-undo-toast", // 全桌批量换装 3 秒撤销轻提示热区标识
  GLASS_STYLE: "regular", // 样式工坊挂载的原生液态玻璃样式
  EXIT_DURATION_MS: 120, // 样式工坊对称退场动效时长毫秒数
  SLIDER_DEBOUNCE_MS: 250, // 滑块拖动停止后触发 RPC 持久化落盘的防抖延迟毫秒数
  UNDO_TOAST_DURATION_MS: 3000, // 全桌批量换装撤销轻提示自动消失毫秒数
  BLUR_MIN_PX: 0, // 模糊度滑块最小值像素
  BLUR_MAX_PX: 40, // 模糊度滑块最大值像素
  OPACITY_MIN_PCT: 25, // 背景图通透度滑块最小百分比
  OPACITY_MAX_PCT: 100, // 背景图通透度滑块最大百分比
  VIGNETTE_MIN_PCT: 0, // 方向性暗角滑块最小百分比
  VIGNETTE_MAX_PCT: 100, // 方向性暗角滑块最大百分比
  PERCENT_DIVISOR: 100, // 百分比与归一化浮点系数换算基数
  MAX_AI_PROMPT_LENGTH: 400, // AI 生成氛围图提示词最大字符长度上限
  FOCAL_ACTIVE_TOLERANCE_PCT: 18, // 九宫格焦点坐标判定命中的百分比误差容差
  PANEL_ARIA_LABEL: "外观与风格工坊", // 样式工坊弹出面板无障碍区域标签
  HEADER_TITLE: "外观与风格", // 样式工坊顶栏主标题文案
  RESET_BUTTON_LABEL: "恢复默认", // 样式工坊顶栏恢复液态清玻璃默认按钮文案
  APPLY_ALL_LABEL: "应用到全部", // 样式工坊底栏批量应用至全桌组件按钮文案
  SET_DEFAULT_LABEL: "设为默认", // 样式工坊底栏保存为新组件默认风格按钮文案
  DONE_BUTTON_LABEL: "完成", // 样式工坊底栏蓝宝石确认关闭按钮文案
  CLOSE_ARIA_LABEL: "关闭外观与风格面板", // 关闭样式工坊按钮无障碍标签
  PRESET_SECTION_LABEL: "风格预设", // 风格页签预设瓷砖网格标题
  ACCENT_SECTION_LABEL: "强调色", // 风格页签强调色点阵标题
  ACCENT_SYSTEM_LABEL: "跟随系统", // 强调色点阵恢复系统默认色按钮文案
  CORNER_SECTION_LABEL: "圆角几何", // 风格页签圆角档位标题
  DENSITY_SECTION_LABEL: "内容密度", // 风格页签留白密度标题
  PICK_FILE_LABEL: "本地选图…", // 背景图页签唤起原生 NSOpenPanel 按钮文案
  PICK_FILE_BUSY_LABEL: "选图中…", // 本地选图进行中的加载态按钮文案
  AI_PROMPT_PLACEHOLDER: "一句话生成氛围图（如深夜雨后霓虹散景）…", // AI 氛围图输入框占位提示
  AI_GENERATE_LABEL: "AI 生成", // AI 氛围图生成触发按钮文案
  AI_GENERATING_LABEL: "生成中…", // AI 氛围图生成中的加载态按钮文案
  BUILTIN_SECTION_LABEL: "内置精选氛围图", // 12 张内置精选低频氛围图缩略条标题
  BLUR_SLIDER_LABEL: "模糊度", // 模糊度滑块标签文案
  OPACITY_SLIDER_LABEL: "通透度", // 背景图通透度滑块标签文案
  VIGNETTE_SLIDER_LABEL: "暗角强度", // 方向性渐晕强度滑块标签文案
  SCRIM_SECTION_LABEL: "可读暗角护盾", // WCAG 主色护盾强度分段标签文案
  SCRIM_GUARDRAIL_TEXT: "已自动保持 ≥ 4.5:1 可读护盾", // 触发低对比度安全下限时亮起的翡翠盾牌提示文案
  FOCAL_SECTION_LABEL: "画面焦点", // 九宫格焦点坐标微调区标题
  INK_SECTION_LABEL: "文字墨水", // 卡片前景墨水极性分段标题
  DECORATIONS_SECTION_LABEL: "细节微效", // 微效页签开关组标题
  BORDER_SECTION_LABEL: "边框风格", // 微效页签外边框风格分段标题
  TOGGLE_EYEBROW_LABEL: "显示顶栏标签", // showEyebrow 开关标签
  TOGGLE_TOP_BAR_LABEL: "顶部彩色饰条", // topAccentBar 开关标签
  TOGGLE_GRAIN_LABEL: "防色带胶片噪点", // grainOverlay 开关标签
  TOGGLE_SPECULAR_LABEL: "光标追光高光", // cursorSpecular 开关标签
  APPLIED_DEFAULT_TOAST: "已保存为新组件默认外观", // 点击设为默认后的轻提示文案
  UPDATE_FAILED_TOAST: "外观更新失败，已恢复原样式", // 外观落盘失败并回退预览态时的轻提示文案
  UNDO_BUTTON_LABEL: "撤销", // 全桌批量换装 3 秒轻提示内的撤销按钮文案
  UNDO_RESTORED_TOAST: "已还原全部组件原外观", // 点击撤销全桌批量换装后的轻提示文案
  BATCH_APPLIED_TOAST_PREFIX: "已将「", // 全桌批量应用外观轻提示前缀文案
  BATCH_APPLIED_TOAST_MIDDLE: "」应用至 ", // 全桌批量应用外观轻提示中间衔接文案
  BATCH_APPLIED_TOAST_SUFFIX: " 个组件", // 全桌批量应用外观轻提示结尾单位文案
} as const;

/** 三段式样式工坊切换页签顺序定义。 */
export const STYLE_STUDIO_TABS: readonly StudioSegmentOption<StyleStudioTab>[] = [
  { value: "style", label: "风格" },
  { value: "backdrop", label: "背景图" },
  { value: "effects", label: "微效" },
] as const;

/** 7 套小组件风格预设瓷砖元数据有序列表。 */
export const STYLE_PRESET_CARDS: readonly StylePresetCardMeta[] = [
  { id: "liquid_glass", label: "液态清玻璃", subtitle: "原生透感标杆" },
  { id: "frosted_photo", label: "朦胧氛围图", subtitle: "柔和低频摄影" },
  { id: "aurora_mesh", label: "极光柔光网", subtitle: "无图多色渐变" },
  { id: "tinted_frost", label: "重彩磨砂染", subtitle: "visionOS 微染" },
  { id: "editorial_mono", label: "极简杂志", subtitle: "黑白锐利发丝" },
  { id: "warm_paper", label: "暖纸手账", subtitle: "护眼米纸金条" },
  { id: "neon_telemetry", label: "极客仪表", subtitle: "暗夜精密点阵" },
] as const;

/** 样式工坊 6 枚高对比精选强调色点列表。 */
export const STYLE_ACCENT_SWATCHES: readonly StudioAccentSwatch[] = [
  { hex: "#0A84FF", label: "宝石蓝" },
  { hex: "#30D158", label: "翡翠绿" },
  { hex: "#FF9F0A", label: "琥珀金" },
  { hex: "#8944FF", label: "极光紫" },
  { hex: "#32ADE6", label: "天青蓝" },
  { hex: "#FF453A", label: "珊瑚红" },
] as const;

/** 圆角档位分段选项列表。 */
export const CORNER_STYLE_OPTIONS: readonly StudioSegmentOption<WidgetCornerStyle>[] = [
  { value: "default", label: "默认 22" },
  { value: "compact", label: "紧凑 16" },
  { value: "sharp", label: "利落 12" },
] as const;

/** 内容密度档位分段选项列表。 */
export const DENSITY_OPTIONS: readonly StudioSegmentOption<WidgetDensity>[] = [
  { value: "compact", label: "紧凑" },
  { value: "comfortable", label: "舒适" },
  { value: "spacious", label: "舒展" },
] as const;

/** 可读暗角护盾四档分段选项列表。 */
export const SCRIM_STRENGTH_OPTIONS: readonly StudioSegmentOption<WidgetBackdropScrimStrength>[] = [
  { value: "auto", label: "自动" },
  { value: "light", label: "轻" },
  { value: "medium", label: "中" },
  { value: "strong", label: "浓" },
] as const;

/** 单卡前景墨水极性三档分段选项列表。 */
export const INK_MODE_OPTIONS: readonly StudioSegmentOption<WidgetInkMode>[] = [
  { value: "auto", label: "自动" },
  { value: "force_light", label: "亮字" },
  { value: "force_dark", label: "深字" },
] as const;

/** 外层边框风格四档分段选项列表。 */
export const BORDER_STYLE_OPTIONS: readonly StudioSegmentOption<WidgetBorderStyle>[] = [
  { value: "specular", label: "镜面" },
  { value: "hairline", label: "发丝线" },
  { value: "glow", label: "微光" },
  { value: "none", label: "无边" },
] as const;

/** 画面焦点九宫格 9 个快捷锚点百分比坐标。 */
export const FOCAL_GRID_POINTS: readonly {
  readonly x: number;
  readonly y: number;
  readonly label: string;
}[] = [
  { x: 15, y: 15, label: "左上" },
  { x: 50, y: 15, label: "中上" },
  { x: 85, y: 15, label: "右上" },
  { x: 15, y: 50, label: "左中" },
  { x: 50, y: 50, label: "居中" },
  { x: 85, y: 50, label: "右中" },
  { x: 15, y: 85, label: "左下" },
  { x: 50, y: 85, label: "中下" },
  { x: 85, y: 85, label: "右下" },
] as const;

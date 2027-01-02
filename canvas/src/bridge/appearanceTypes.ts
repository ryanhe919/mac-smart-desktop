// 定义与 shared/widget-schema 及 shared/protocol 对齐的小组件外观预设与背景资产 RPC 类型。
import type { StateSnapshot, WidgetInstance } from "./widgetTypes";

/** 7 套内置小组件视觉风格预设枚举联合类型。 */
export type WidgetStylePreset =
  | "liquid_glass"
  | "frosted_photo"
  | "aurora_mesh"
  | "tinted_frost"
  | "editorial_mono"
  | "warm_paper"
  | "neon_telemetry";

/** 外层卡片背景表面渲染类型联合类型。 */
export type WidgetBackdropKind = "none" | "image" | "mesh" | "solid";

/** 小组件受控背景图片资产来源联合类型。 */
export type WidgetBackdropImageSource = "builtin" | "user_file" | "ai_generated" | "plugin_signal";

/** 主色护盾暗角强度档位联合类型。 */
export type WidgetBackdropScrimStrength = "auto" | "light" | "medium" | "strong";

/** 单卡前景墨水极性解析策略联合类型。 */
export type WidgetInkMode = "auto" | "system" | "force_light" | "force_dark";

/** 外层卡片描边视觉风格联合类型。 */
export type WidgetBorderStyle = "specular" | "hairline" | "glow" | "none";

/** 外层卡片同心圆角档位联合类型。 */
export type WidgetCornerStyle = "default" | "compact" | "sharp";

/** 卡片内容区留白密度档位联合类型。 */
export type WidgetDensity = "compact" | "comfortable" | "spacious";

/** 背景图焦点百分比坐标结构（区间 0 到 100）。 */
export interface WidgetBackdropFocalPoint {
  x: number;
  y: number;
}

/** 预模糊背景图资产引用与光学元数据配置。 */
export interface WidgetBackdropImageConfig {
  source: WidgetBackdropImageSource;
  assetRef: string;
  focalPoint?: WidgetBackdropFocalPoint;
  blurRadiusPx?: number;
  opacity?: number;
  scrimStrength?: WidgetBackdropScrimStrength;
  scrimOpacityFloor?: number;
  vignette?: number;
  dominantColor?: string;
  avgLuminance?: number;
  p90Luminance?: number;
  prompt?: string | null;
}

/** 零图片极光柔光网径向渐变配置。 */
export interface WidgetBackdropMeshConfig {
  colors?: string[];
  angleDeg?: number;
  intensity?: number;
}

/** 外层小组件背景表面配置对象。 */
export interface WidgetBackdropConfig {
  kind: WidgetBackdropKind;
  image?: WidgetBackdropImageConfig;
  mesh?: WidgetBackdropMeshConfig;
  solidColor?: string;
}

/** 小组件表面细粒度装饰元素开关配置。 */
export interface WidgetDecorationsConfig {
  showEyebrow?: boolean;
  topAccentBar?: boolean;
  grainOverlay?: boolean;
  cursorSpecular?: boolean;
}

/** 与 widget-spec.schema.json 对齐的单小组件正交视觉外观配置契约。 */
export interface WidgetAppearance {
  preset?: WidgetStylePreset;
  backdrop?: WidgetBackdropConfig;
  inkMode?: WidgetInkMode;
  accentOverride?: string | null;
  surfaceOpacity?: number;
  borderStyle?: WidgetBorderStyle;
  cornerStyle?: WidgetCornerStyle;
  density?: WidgetDensity;
  decorations?: WidgetDecorationsConfig;
}

/** 更新单个或全部小组件视觉外观的 RPC 请求参数。 */
export interface WidgetUpdateAppearanceParams {
  widgetId: string;
  appearance: WidgetAppearance | null;
  applyToAll?: boolean;
  setAsDefault?: boolean;
}

/** 更新小组件视觉外观后返回的更新实例与全量快照结果。 */
export interface WidgetUpdateAppearanceResult {
  widget: WidgetInstance;
  snapshot: StateSnapshot;
}

/** 原生受控获取小组件背景图资产的采集路径模式。 */
export type WidgetPickBackdropMode = "file_picker" | "ai_generate" | "inline_data";

/** 唤起本地选图、AI 生成或拖图直达背景图的 RPC 请求参数。 */
export interface WidgetPickBackdropAssetParams {
  widgetId: string;
  mode: WidgetPickBackdropMode;
  prompt?: string | null;
  blurRadiusPx?: number;
  imageDataBase64?: string | null;
  fileName?: string | null;
}

/** 原生采集或生成背景图资产后返回的光学元数据与可选更新快照。 */
export interface WidgetPickBackdropAssetResult {
  cancelled: boolean;
  assetRef?: string | null;
  dominantColor?: string | null;
  avgLuminance?: number | null;
  p90Luminance?: number | null;
  widget?: WidgetInstance | null;
  snapshot?: StateSnapshot | null;
}

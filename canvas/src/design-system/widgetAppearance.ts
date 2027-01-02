// 解析 7 套小组件风格预设、五层光学合成参数、WCAG AA 主色护盾透明度与沙箱同步载荷。
import type {
  HitRegionGlassStyle,
  ThemeState,
  WidgetAppearance,
  WidgetBackdropImageConfig,
  WidgetBackdropKind,
  WidgetBorderStyle,
  WidgetCornerStyle,
  WidgetDensity,
  WidgetStylePreset,
} from "@bridge/types";
import {
  buildAuroraMeshCss,
  clampAppearanceNumber,
  computeDeterministicScrimAlphaMin,
  findBuiltinBackdrop,
  resolveBackdropAssetUrl,
  resolveScrimAlpha,
} from "./builtinBackdrops";
import { WIDGET_APPEARANCE_CONSTANTS as C, SURFACE_OPACITY_CONSTANTS } from "./constants";
import { buildWidgetAppearanceCssTables, normalizeSurfaceOpacity } from "./surfaceOpacity";

export { computeDeterministicScrimAlphaMin, resolveScrimAlpha };

/** 经 inkMode 与背景类型解析后的单卡前景墨水极性。 */
export type ResolvedCardInk = "light" | "dark";

/** 同步镜像至隔离沙箱 iframe 根节点的属性与局部 CSS 变量载荷。 */
export interface SandboxAppearanceSyncPayload {
  readonly preset: WidgetStylePreset;
  readonly cardInk: ResolvedCardInk;
  readonly hasBackdrop: boolean;
  readonly density: WidgetDensity;
  readonly cssVars: Readonly<Record<string, string>>;
}

/** 单张小组件经外观预设、系统主题与拖拽态解析后的完整视觉渲染模型。 */
export interface ResolvedWidgetAppearance {
  readonly hasExplicitAppearance: boolean;
  readonly preset: WidgetStylePreset;
  readonly cardInk: ResolvedCardInk;
  readonly hasBackdrop: boolean;
  readonly density: WidgetDensity;
  readonly borderStyle: WidgetBorderStyle;
  readonly surfaceOpacity: number;
  readonly cornerRadiusPx: number;
  readonly innerRadiusPx: number;
  readonly dominantColor: string | null;
  readonly accentColor: string | null;
  readonly hitTintColor: string | null;
  readonly hitGlassStyle: HitRegionGlassStyle;
  readonly scrimAlpha: number;
  readonly scrimGuardrailActive: boolean;
  readonly vignette: number;
  readonly showEyebrow: boolean;
  readonly topAccentBar: boolean;
  readonly grainOverlay: boolean;
  readonly cursorSpecular: boolean;
  readonly backdropKind: WidgetBackdropKind;
  readonly imageUrl: string | null;
  readonly imageBlurRadiusPx: number;
  readonly imageOpacity: number;
  readonly imageObjectPosition: string;
  readonly meshBackground: string | null;
  readonly solidColor: string | null;
  readonly cardCssVars: Readonly<Record<string, string>>;
  readonly sandboxSync: SandboxAppearanceSyncPayload;
}

/** 解析小组件完整视觉渲染模型所需的输入上下文。 */
export interface ResolveWidgetAppearanceInput {
  readonly appearance: WidgetAppearance | null | undefined;
  readonly theme: ThemeState;
  readonly templateDefaultTint: string | null;
  readonly templateDefaultAccent: string | null;
  readonly isDragging: boolean;
}

/** 解析当前预设与显式配置共同决定的外层同心圆角像素值。 */
function resolveCornerRadiusPx(
  preset: WidgetStylePreset,
  cornerStyle: WidgetCornerStyle | undefined,
): number {
  const effective: WidgetCornerStyle =
    cornerStyle ??
    (preset === "editorial_mono" || preset === "warm_paper" || preset === "neon_telemetry"
      ? "compact"
      : "default");
  if (effective === "sharp") {
    return C.CORNER_SHARP_PX;
  }
  return effective === "compact" ? C.CORNER_COMPACT_PX : C.CORNER_DEFAULT_PX;
}

/** 按预设与背景类型解析单卡前景墨水极性，彻底避免亮色系统配深色背景图文字发黑。 */
function resolveCardInk(
  preset: WidgetStylePreset,
  backdropKind: WidgetBackdropKind,
  inkMode: WidgetAppearance["inkMode"],
  theme: ThemeState,
): ResolvedCardInk {
  if (inkMode === "force_light") {
    return "light";
  }
  if (inkMode === "force_dark") {
    return "dark";
  }
  const systemInk: ResolvedCardInk = theme.appearance === "dark" ? "light" : "dark";
  if (inkMode === "system") {
    return systemInk;
  }
  if (backdropKind === "image" || preset === "frosted_photo") {
    return "light";
  }
  return preset === "neon_telemetry" && theme.appearance === "dark" ? "light" : systemInk;
}

/** 解析卡片主色与原生底座染色，遵循 accentOverride -> dominantColor -> templateDefault。 */
function resolveDominantAndTint(
  preset: WidgetStylePreset,
  appearance: WidgetAppearance | null | undefined,
  imageCfg: WidgetBackdropImageConfig | undefined,
  templateDefaultTint: string | null,
): { dominantColor: string | null; hitTintColor: string | null } {
  const builtin = imageCfg !== undefined ? findBuiltinBackdrop(imageCfg.assetRef) : undefined;
  const imageDom = imageCfg?.dominantColor ?? builtin?.dominantColor ?? null;
  const meshDom = appearance?.backdrop?.mesh?.colors?.[0] ?? null;
  const accentOverride = appearance?.accentOverride ?? null;
  const dominantColor = imageDom ?? meshDom ?? accentOverride ?? templateDefaultTint;
  if (preset === "editorial_mono" && accentOverride === null && imageDom === null) {
    return { dominantColor, hitTintColor: null };
  }
  return {
    dominantColor,
    hitTintColor: accentOverride ?? imageDom ?? meshDom ?? templateDefaultTint,
  };
}

/** 根据拖拽态、降透明设置与不透明预设规则解析原生玻璃底座样式。 */
function resolveHitGlassStyle(
  preset: WidgetStylePreset,
  backdropKind: WidgetBackdropKind,
  imageOpacity: number,
  theme: ThemeState,
  isDragging: boolean,
): HitRegionGlassStyle {
  if (isDragging) {
    return "regular";
  }
  if (
    theme.reducedTransparency ||
    preset === "warm_paper" ||
    backdropKind === "solid" ||
    (backdropKind === "image" && imageOpacity >= C.OPAQUE_BACKDROP_THRESHOLD)
  ) {
    return "none";
  }
  return "clear";
}

/** 解析单张小组件的图片资产、护盾透明度与五层光学合成参数。 */
function resolveImageBackdropLayer(
  backdropKind: WidgetBackdropKind,
  imageCfg: WidgetBackdropImageConfig | undefined,
  cardInk: ResolvedCardInk,
) {
  if (backdropKind !== "image" || imageCfg === undefined) {
    return {
      imageUrl: null,
      imageBlurRadiusPx: C.DEFAULT_BLUR_RADIUS_PX,
      imageOpacity: C.DEFAULT_IMAGE_OPACITY,
      imageObjectPosition: `${C.DEFAULT_FOCAL_PCT}% ${C.DEFAULT_FOCAL_PCT}%`,
      scrimAlpha: C.SCRIM_AUTO_MIN_ALPHA,
      scrimGuardrailActive: false,
      vignette: C.DEFAULT_VIGNETTE,
    };
  }
  const builtin = findBuiltinBackdrop(imageCfg.assetRef);
  const p90 = imageCfg.p90Luminance ?? builtin?.p90Luminance ?? C.DEFAULT_P90_LUMINANCE;
  const scrim = resolveScrimAlpha(
    p90,
    imageCfg.scrimStrength ?? "auto",
    imageCfg.scrimOpacityFloor ?? C.SCRIM_HARD_FLOOR,
    cardInk,
  );
  const focalX = clampAppearanceNumber(imageCfg.focalPoint?.x ?? C.DEFAULT_FOCAL_PCT, 0, 100);
  const focalY = clampAppearanceNumber(imageCfg.focalPoint?.y ?? C.DEFAULT_FOCAL_PCT, 0, 100);
  return {
    imageUrl: resolveBackdropAssetUrl(imageCfg.source, imageCfg.assetRef),
    imageBlurRadiusPx: clampAppearanceNumber(
      imageCfg.blurRadiusPx ?? C.DEFAULT_BLUR_RADIUS_PX,
      0,
      40,
    ),
    imageOpacity: clampAppearanceNumber(imageCfg.opacity ?? C.DEFAULT_IMAGE_OPACITY, 0.25, 1),
    imageObjectPosition: `${focalX}% ${focalY}%`,
    scrimAlpha: scrim.alpha,
    scrimGuardrailActive: scrim.guardrailActive,
    vignette: clampAppearanceNumber(imageCfg.vignette ?? C.DEFAULT_VIGNETTE, 0, 1),
  };
}

/** 解析小组件外观的基础预设、几何圆角、密度、边框风格与背景标记。 */
function resolvePresetGeometry(appearance: WidgetAppearance | null | undefined, theme: ThemeState) {
  const preset: WidgetStylePreset = appearance?.preset ?? "liquid_glass";
  const backdropKind: WidgetBackdropKind =
    appearance?.backdrop?.kind ?? (preset === "aurora_mesh" ? "mesh" : "none");
  const cardInk = resolveCardInk(preset, backdropKind, appearance?.inkMode, theme);
  const cornerRadiusPx = resolveCornerRadiusPx(preset, appearance?.cornerStyle);
  const innerRadiusPx = Math.max(C.MIN_INNER_RADIUS_PX, cornerRadiusPx - C.INNER_RADIUS_INSET_PX);
  const density: WidgetDensity = appearance?.density ?? "comfortable";
  const borderStyle: WidgetBorderStyle =
    appearance?.borderStyle ??
    (preset === "editorial_mono" ? "hairline" : preset === "neon_telemetry" ? "glow" : "specular");
  const hasBackdrop =
    backdropKind !== "none" ||
    preset === "frosted_photo" ||
    preset === "aurora_mesh" ||
    preset === "tinted_frost" ||
    preset === "warm_paper" ||
    preset === "neon_telemetry";
  return {
    preset,
    backdropKind,
    cardInk,
    cornerRadiusPx,
    innerRadiusPx,
    density,
    borderStyle,
    hasBackdrop,
  };
}

/** 解析卡片表面细粒度装饰开关（顶标、顶部彩色饰条、胶片噪点与追光高光）。 */
function resolveAppearanceDecorations(
  appearance: WidgetAppearance | null | undefined,
  preset: WidgetStylePreset,
  backdropKind: WidgetBackdropKind,
) {
  const dec = appearance?.decorations;
  return {
    showEyebrow: dec?.showEyebrow ?? true,
    topAccentBar: dec?.topAccentBar ?? preset === "warm_paper",
    grainOverlay:
      dec?.grainOverlay ??
      (backdropKind === "image" || preset === "aurora_mesh" || preset === "warm_paper"),
    cursorSpecular: dec?.cursorSpecular ?? true,
  };
}

/** 解析极光柔光网与实色背景两种非图片背景表面表达结果。 */
function resolveNonImageBackdropSurfaces(
  backdropKind: WidgetBackdropKind,
  appearance: WidgetAppearance | null | undefined,
  theme: ThemeState,
  dominantColor: string | null,
) {
  const solidFallback = theme.appearance === "dark" ? C.DEFAULT_SOLID_DARK : C.DEFAULT_SOLID_LIGHT;
  return {
    meshBackground:
      backdropKind === "mesh" ? buildAuroraMeshCss(appearance, theme, dominantColor) : null,
    solidColor:
      backdropKind === "solid" ? (appearance?.backdrop?.solidColor ?? solidFallback) : null,
  };
}

/** 依据组件外观配置、系统主题与模板默认微染计算完整的视觉合成与沙箱同步模型。 */
export function resolveWidgetAppearance(
  input: ResolveWidgetAppearanceInput,
): ResolvedWidgetAppearance {
  const { appearance, theme, templateDefaultTint, templateDefaultAccent, isDragging } = input;
  const base = resolvePresetGeometry(appearance, theme);
  const imageCfg = appearance?.backdrop?.image;
  const { dominantColor, hitTintColor } = resolveDominantAndTint(
    base.preset,
    appearance,
    imageCfg,
    templateDefaultTint,
  );
  const imageLayer = resolveImageBackdropLayer(base.backdropKind, imageCfg, base.cardInk);
  const accentOverride = appearance?.accentOverride ?? null;
  const surfaceOpacity =
    normalizeSurfaceOpacity(appearance?.surfaceOpacity) ??
    SURFACE_OPACITY_CONSTANTS.DEFAULT_MULTIPLIER;
  const { sharedVars, cardCssVars } = buildWidgetAppearanceCssTables({
    ...base,
    dominantColor,
    accentOverride,
    scrimAlpha: imageLayer.scrimAlpha,
    vignette: imageLayer.vignette,
    surfaceOpacity: appearance?.surfaceOpacity,
    theme,
  });
  const hitGlassStyle = resolveHitGlassStyle(
    base.preset,
    base.backdropKind,
    imageLayer.imageOpacity,
    theme,
    isDragging,
  );
  return {
    hasExplicitAppearance: appearance !== null && appearance !== undefined,
    ...base,
    ...resolveAppearanceDecorations(appearance, base.preset, base.backdropKind),
    ...imageLayer,
    ...resolveNonImageBackdropSurfaces(base.backdropKind, appearance, theme, dominantColor),
    surfaceOpacity,
    dominantColor,
    accentColor: accentOverride ?? templateDefaultAccent,
    hitTintColor,
    hitGlassStyle,
    cardCssVars,
    sandboxSync: { ...base, cssVars: sharedVars },
  };
}

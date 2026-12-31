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
import { WIDGET_APPEARANCE_CONSTANTS as C, DESIGN_SYSTEM_CONSTANTS } from "./constants";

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

/** 为指定预设附加专属展示字体与内嵌瓷砖语义变量。 */
function applyPresetTypographyVars(
  vars: Record<string, string>,
  preset: WidgetStylePreset,
  cardInk: ResolvedCardInk,
  theme: ThemeState,
): void {
  if (preset === "editorial_mono") {
    vars["--sd-card-surface-font-display"] = C.FONT_EDITORIAL_DISPLAY;
    vars["--sd-card-tile-border"] =
      cardInk === "light" ? "rgba(235, 240, 248, 0.20)" : "rgba(23, 26, 33, 0.16)";
    return;
  }
  if (preset === "warm_paper") {
    vars["--sd-card-surface-font-display"] = C.FONT_WARM_PAPER_DISPLAY;
    vars["--sd-card-tile-bg"] =
      theme.appearance === "dark" ? "rgba(255, 244, 224, 0.06)" : "rgba(120, 88, 42, 0.06)";
    vars["--sd-card-tile-border"] =
      theme.appearance === "dark" ? "rgba(255, 235, 205, 0.14)" : "rgba(120, 90, 45, 0.14)";
    return;
  }
  vars["--sd-card-surface-font-display"] =
    preset === "neon_telemetry"
      ? DESIGN_SYSTEM_CONSTANTS.FONT_MONO
      : DESIGN_SYSTEM_CONSTANTS.FONT_SANS;
}

/** 计算卡片与沙箱共享的内边距、圆角、瓷砖与前景墨水局部 CSS 变量表。 */
function buildSharedCardVars(
  preset: WidgetStylePreset,
  cardInk: ResolvedCardInk,
  hasBackdrop: boolean,
  density: WidgetDensity,
  cornerRadiusPx: number,
  innerRadiusPx: number,
  dominantColor: string | null,
  accentOverride: string | null,
  theme: ThemeState,
): Record<string, string> {
  const pad =
    density === "compact"
      ? `${C.PAD_COMPACT_PX}px`
      : density === "spacious"
        ? `${C.PAD_SPACIOUS_PX}px`
        : `${C.PAD_COMFORTABLE_PX}px`;
  const gap =
    density === "compact"
      ? `${C.GAP_COMPACT_PX}px`
      : density === "spacious"
        ? `${C.GAP_SPACIOUS_PX}px`
        : `${C.GAP_COMFORTABLE_PX}px`;
  const vars: Record<string, string> = {
    "--sd-card-pad": pad,
    "--sd-card-gap": gap,
    "--sd-radius-outer": `${cornerRadiusPx}px`,
    "--sd-radius-inner": `${innerRadiusPx}px`,
  };
  if (dominantColor !== null) {
    vars["--sd-card-dominant"] = dominantColor;
  }
  if (accentOverride !== null) {
    vars["--sd-accent"] = accentOverride;
  }
  applyPresetTypographyVars(vars, preset, cardInk, theme);
  if (hasBackdrop && preset !== "warm_paper") {
    vars["--sd-card-tile-bg"] =
      cardInk === "light" ? "rgba(255, 255, 255, 0.11)" : "rgba(255, 255, 255, 0.62)";
    vars["--sd-card-tile-border"] =
      cardInk === "light" ? "rgba(255, 255, 255, 0.18)" : "rgba(23, 26, 33, 0.12)";
  }
  if (hasBackdrop) {
    vars["--sd-text-primary"] =
      cardInk === "light" ? "rgba(245, 248, 255, 0.96)" : "rgba(20, 23, 30, 0.95)";
    vars["--sd-text-secondary"] =
      cardInk === "light" ? "rgba(218, 226, 240, 0.86)" : "rgba(58, 68, 84, 0.88)";
  }
  return vars;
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

/** 构造卡片外层与底层护盾、饰条及表面透明度相关的完整 CSS 变量表。 */
function buildCardRuntimeCssVars(
  sharedVars: Record<string, string>,
  scrimAlpha: number,
  vignette: number,
  accentOverride: string | null,
  surfaceOpacity: number | undefined,
  theme: ThemeState,
): Record<string, string> {
  const vars: Record<string, string> = {
    ...sharedVars,
    "--sd-card-scrim-alpha": String(scrimAlpha),
    "--sd-card-vignette": String(vignette),
    "--sd-card-top-bar-accent":
      accentOverride ??
      (theme.appearance === "dark" ? C.WARM_PAPER_ACCENT_DARK : C.WARM_PAPER_ACCENT_LIGHT),
  };
  if (surfaceOpacity !== undefined) {
    vars["--sd-card-surface-opacity"] = String(surfaceOpacity);
  }
  return vars;
}

/** 依据组件外观配置、系统主题与模板默认微染计算完整的视觉合成与沙箱同步模型。 */
export function resolveWidgetAppearance(
  input: ResolveWidgetAppearanceInput,
): ResolvedWidgetAppearance {
  const { appearance, theme, templateDefaultTint, templateDefaultAccent, isDragging } = input;
  const preset: WidgetStylePreset = appearance?.preset ?? "liquid_glass";
  const backdropKind: WidgetBackdropKind =
    appearance?.backdrop?.kind ?? (preset === "aurora_mesh" ? "mesh" : "none");
  const imageCfg = appearance?.backdrop?.image;
  const cardInk = resolveCardInk(preset, backdropKind, appearance?.inkMode, theme);
  const cornerRadiusPx = resolveCornerRadiusPx(preset, appearance?.cornerStyle);
  const innerRadiusPx = Math.max(C.MIN_INNER_RADIUS_PX, cornerRadiusPx - C.INNER_RADIUS_INSET_PX);
  const density: WidgetDensity = appearance?.density ?? "comfortable";
  const borderStyle: WidgetBorderStyle =
    appearance?.borderStyle ??
    (preset === "editorial_mono" ? "hairline" : preset === "neon_telemetry" ? "glow" : "specular");
  const { dominantColor, hitTintColor } = resolveDominantAndTint(
    preset,
    appearance,
    imageCfg,
    templateDefaultTint,
  );
  const imageLayer = resolveImageBackdropLayer(backdropKind, imageCfg, cardInk);
  const hasBackdrop =
    backdropKind !== "none" ||
    preset === "frosted_photo" ||
    preset === "aurora_mesh" ||
    preset === "tinted_frost" ||
    preset === "warm_paper" ||
    preset === "neon_telemetry";
  const accentOverride = appearance?.accentOverride ?? null;
  const sharedVars = buildSharedCardVars(
    preset,
    cardInk,
    hasBackdrop,
    density,
    cornerRadiusPx,
    innerRadiusPx,
    dominantColor,
    accentOverride,
    theme,
  );
  const cardCssVars = buildCardRuntimeCssVars(
    sharedVars,
    imageLayer.scrimAlpha,
    imageLayer.vignette,
    accentOverride,
    appearance?.surfaceOpacity,
    theme,
  );
  const solidFallback = theme.appearance === "dark" ? C.DEFAULT_SOLID_DARK : C.DEFAULT_SOLID_LIGHT;
  return {
    hasExplicitAppearance: appearance !== null && appearance !== undefined,
    preset,
    cardInk,
    hasBackdrop,
    density,
    borderStyle,
    cornerRadiusPx,
    innerRadiusPx,
    dominantColor,
    accentColor: accentOverride ?? templateDefaultAccent,
    hitTintColor,
    hitGlassStyle: resolveHitGlassStyle(
      preset,
      backdropKind,
      imageLayer.imageOpacity,
      theme,
      isDragging,
    ),
    scrimAlpha: imageLayer.scrimAlpha,
    scrimGuardrailActive: imageLayer.scrimGuardrailActive,
    vignette: imageLayer.vignette,
    showEyebrow: appearance?.decorations?.showEyebrow ?? true,
    topAccentBar: appearance?.decorations?.topAccentBar ?? preset === "warm_paper",
    grainOverlay:
      appearance?.decorations?.grainOverlay ??
      (backdropKind === "image" || preset === "aurora_mesh" || preset === "warm_paper"),
    cursorSpecular: appearance?.decorations?.cursorSpecular ?? true,
    backdropKind,
    imageUrl: imageLayer.imageUrl,
    imageBlurRadiusPx: imageLayer.imageBlurRadiusPx,
    imageOpacity: imageLayer.imageOpacity,
    imageObjectPosition: imageLayer.imageObjectPosition,
    meshBackground:
      backdropKind === "mesh" ? buildAuroraMeshCss(appearance, theme, dominantColor) : null,
    solidColor:
      backdropKind === "solid" ? (appearance?.backdrop?.solidColor ?? solidFallback) : null,
    cardCssVars,
    sandboxSync: { preset, cardInk, hasBackdrop, density, cssVars: sharedVars },
  };
}

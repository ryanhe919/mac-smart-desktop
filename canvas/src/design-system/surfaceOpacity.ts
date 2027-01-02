// 按组件外观预设与 surfaceOpacity 乘数安全缩放底衬填充色并生成卡片及沙箱 CSS 变量表。
import type { ThemeState, WidgetDensity, WidgetStylePreset } from "@bridge/types";
import { clampAppearanceNumber } from "./builtinBackdrops";
import {
  WIDGET_APPEARANCE_CONSTANTS as C,
  DESIGN_SYSTEM_CONSTANTS,
  GLASS_BASE_FILLS,
  PRESET_SURFACE_FILLS,
  SUBTLE_SAFE_MIN_ALPHA,
  SURFACE_OPACITY_CONSTANTS,
} from "./constants";
import { computeAdaptiveSubtleAlpha } from "./themeTokens";

/** 构造共享与运行时外观 CSS 变量表所需的几何、墨水与光学输入参数。 */
export interface AppearanceCssVarsInput {
  readonly preset: WidgetStylePreset;
  readonly cardInk: "light" | "dark";
  readonly hasBackdrop: boolean;
  readonly density: WidgetDensity;
  readonly cornerRadiusPx: number;
  readonly innerRadiusPx: number;
  readonly dominantColor: string | null;
  readonly accentOverride: string | null;
  readonly scrimAlpha: number;
  readonly vignette: number;
  readonly surfaceOpacity: number | undefined;
  readonly theme: ThemeState;
}

/** 将 RGB 三元组与安全不透明度格式化为标准 CSS rgba 颜色字符串。 */
function formatSurfaceRgba(rgb: readonly [number, number, number], alpha: number): string {
  const safeAlpha = clampAppearanceNumber(alpha, 0, 1).toFixed(
    DESIGN_SYSTEM_CONSTANTS.ALPHA_DECIMALS,
  );
  return `rgba(${rgb[0]}, ${rgb[1]}, ${rgb[2]}, ${safeAlpha})`;
}

/** 将可选 surfaceOpacity 输入裁剪至合法闭区间，缺省时返回 undefined。 */
export function normalizeSurfaceOpacity(surfaceOpacity: number | undefined): number | undefined {
  if (surfaceOpacity === undefined || !Number.isFinite(surfaceOpacity)) {
    return undefined;
  }
  return clampAppearanceNumber(
    surfaceOpacity,
    SURFACE_OPACITY_CONSTANTS.MIN_MULTIPLIER,
    SURFACE_OPACITY_CONSTANTS.MAX_MULTIPLIER,
  );
}

/** 为 liquid_glass 与 frosted_photo 计算带壁纸可读性下限保护的缩放清玻璃填充色。 */
function resolveSubtleScaledFill(multiplier: number, theme: ThemeState): string {
  const baseAlpha = computeAdaptiveSubtleAlpha(theme);
  const minAlpha = SUBTLE_SAFE_MIN_ALPHA[theme.appearance][theme.wallpaperTone];
  const maxAlpha =
    theme.appearance === "dark"
      ? DESIGN_SYSTEM_CONSTANTS.DARK_MAX_ALPHA
      : DESIGN_SYSTEM_CONSTANTS.LIGHT_MAX_ALPHA;
  const scaledAlpha = clampAppearanceNumber(baseAlpha * multiplier, minAlpha, maxAlpha);
  return formatSurfaceRgba(GLASS_BASE_FILLS[theme.appearance].subtle.rgb, scaledAlpha);
}

/** 为 tinted_frost 计算按表面透明度乘数同步缩放主色权重与底层透明度的 color-mix 表达式。 */
function resolveTintedFrostScaledFill(multiplier: number, theme: ThemeState): string {
  const cfg = PRESET_SURFACE_FILLS.tinted_frost[theme.appearance];
  const scaledAlpha = clampAppearanceNumber(cfg.alpha * multiplier, cfg.minAlpha, cfg.maxAlpha);
  const scaledTintPct = Math.round(
    clampAppearanceNumber(cfg.tintPct * multiplier, cfg.minTintPct, cfg.maxTintPct),
  );
  const baseFill = formatSurfaceRgba(cfg.rgb, scaledAlpha);
  return `color-mix(in srgb, ${SURFACE_OPACITY_CONSTANTS.TINTED_FROST_DOMINANT_EXPR} ${scaledTintPct}%, ${baseFill})`;
}

/** 根据预设、表面透明度乘数与系统主题计算缩放后的表面填充色，默认或降透明态返回 null。 */
export function resolveScaledSurfaceFill(
  preset: WidgetStylePreset,
  surfaceOpacity: number | undefined,
  theme: ThemeState,
): string | null {
  const multiplier = normalizeSurfaceOpacity(surfaceOpacity);
  if (
    theme.reducedTransparency ||
    multiplier === undefined ||
    multiplier === SURFACE_OPACITY_CONSTANTS.DEFAULT_MULTIPLIER
  ) {
    return null;
  }
  if (preset === "liquid_glass" || preset === "frosted_photo") {
    return resolveSubtleScaledFill(multiplier, theme);
  }
  if (preset === "tinted_frost") {
    return resolveTintedFrostScaledFill(multiplier, theme);
  }
  const cfg = PRESET_SURFACE_FILLS[preset][theme.appearance];
  const scaledAlpha = clampAppearanceNumber(cfg.alpha * multiplier, cfg.minAlpha, cfg.maxAlpha);
  return formatSurfaceRgba(cfg.rgb, scaledAlpha);
}

/** 为指定预设附加专属展示字体与内嵌瓷砖语义变量。 */
function applyPresetTypographyVars(
  vars: Record<string, string>,
  preset: WidgetStylePreset,
  cardInk: "light" | "dark",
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
function buildSharedCardVars(input: AppearanceCssVarsInput): Record<string, string> {
  const { preset, cardInk, hasBackdrop, density, cornerRadiusPx, innerRadiusPx } = input;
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
  if (input.dominantColor !== null) {
    vars["--sd-card-dominant"] = input.dominantColor;
  }
  if (input.accentOverride !== null) {
    vars["--sd-accent"] = input.accentOverride;
  }
  applyPresetTypographyVars(vars, preset, cardInk, input.theme);
  if (hasBackdrop && preset !== "warm_paper") {
    vars["--sd-card-tile-bg"] =
      cardInk === "light" ? "rgba(12, 16, 24, 0.34)" : "rgba(255, 255, 255, 0.62)";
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

/** 组合生成单卡与沙箱共享外观 CSS 变量表及外层护盾饰条运行时 CSS 变量表。 */
export function buildWidgetAppearanceCssTables(input: AppearanceCssVarsInput): {
  sharedVars: Record<string, string>;
  cardCssVars: Record<string, string>;
} {
  const sharedVars = buildSharedCardVars(input);
  const cardCssVars: Record<string, string> = {
    ...sharedVars,
    "--sd-card-scrim-alpha": String(input.scrimAlpha),
    "--sd-card-vignette": String(input.vignette),
    "--sd-card-top-bar-accent":
      input.accentOverride ??
      (input.theme.appearance === "dark" ? C.WARM_PAPER_ACCENT_DARK : C.WARM_PAPER_ACCENT_LIGHT),
  };
  const normalizedOpacity = normalizeSurfaceOpacity(input.surfaceOpacity);
  if (normalizedOpacity !== undefined) {
    cardCssVars[SURFACE_OPACITY_CONSTANTS.CSS_VAR_OPACITY] = String(normalizedOpacity);
  }
  const scaledFill = resolveScaledSurfaceFill(input.preset, normalizedOpacity, input.theme);
  if (scaledFill !== null) {
    cardCssVars[SURFACE_OPACITY_CONSTANTS.CSS_VAR_FILL] = scaledFill;
  }
  return { sharedVars, cardCssVars };
}

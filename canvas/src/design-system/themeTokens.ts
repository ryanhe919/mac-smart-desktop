// 根据原生 ThemeState 精确计算 Apple Liquid Glass 19 项契约变量并同步至画布根节点。
import type { BridgeMode, LiquidGlassTokenMap, ThemeState } from "@bridge/types";
import {
  CIRCADIAN_OPTICS_CONSTANTS,
  COMPANION_SURFACE_TOKENS,
  DESIGN_SYSTEM_CONSTANTS,
  FOREGROUND_SEMANTIC_TOKENS,
  GLASS_BASE_FILLS,
  GLASS_SURFACE_EFFECTS,
  NATIVE_SURFACE_EFFECTS,
  REDUCED_TRANSPARENCY_SURFACES,
  RUNTIME_CSS_VARS,
  WALLPAPER_ADAPTATION_TABLE,
} from "./constants";

/** 将数值裁剪至指定闭区间范围内。 */
function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

/** 将 RGB 三元组与透明度格式化为规范 CSS rgba 颜色字符串。 */
function formatRgba(rgb: readonly [number, number, number], alpha: number): string {
  const safeAlpha = clamp(alpha, 0, 1).toFixed(DESIGN_SYSTEM_CONSTANTS.ALPHA_DECIMALS);
  return `rgba(${rgb[0]}, ${rgb[1]}, ${rgb[2]}, ${safeAlpha})`;
}

/** 根据系统外观与壁纸感知参数计算单层清玻璃的最终背景不透明度。 */
function computeAdaptiveAlpha(theme: ThemeState, baseAlpha: number): number {
  if (theme.appearance === "dark") {
    const rule = WALLPAPER_ADAPTATION_TABLE.dark[theme.wallpaperTone];
    const extra =
      theme.wallpaperTone === "light"
        ? 0
        : clamp(
            (theme.wallpaperLuminance - DESIGN_SYSTEM_CONSTANTS.DARK_LUMINANCE_PIVOT) *
              DESIGN_SYSTEM_CONSTANTS.LUMINANCE_ALPHA_SLOPE,
            0,
            DESIGN_SYSTEM_CONSTANTS.DARK_LUMINANCE_ALPHA_MAX_EXTRA,
          );
    return Math.min(DESIGN_SYSTEM_CONSTANTS.DARK_MAX_ALPHA, baseAlpha + rule.deltaAlpha + extra);
  }
  const rule = WALLPAPER_ADAPTATION_TABLE.light[theme.wallpaperTone];
  const extra =
    theme.wallpaperTone === "dark"
      ? 0
      : clamp(
          (DESIGN_SYSTEM_CONSTANTS.LIGHT_LUMINANCE_PIVOT - theme.wallpaperLuminance) *
            DESIGN_SYSTEM_CONSTANTS.LUMINANCE_ALPHA_SLOPE,
          0,
          DESIGN_SYSTEM_CONSTANTS.LIGHT_LUMINANCE_ALPHA_MAX_EXTRA,
        );
  return Math.min(DESIGN_SYSTEM_CONSTANTS.LIGHT_MAX_ALPHA, baseAlpha + rule.deltaAlpha + extra);
}

/** 计算桌面底层 Subtle 清玻璃在当前主题与壁纸下的自适应基准不透明度。 */
export function computeAdaptiveSubtleAlpha(theme: ThemeState): number {
  return computeAdaptiveAlpha(theme, GLASS_BASE_FILLS[theme.appearance].subtle.alpha);
}

/** 计算给定材质层级在当前主题下的饱和度百分比数值。 */
function computeAdaptiveSaturate(theme: ThemeState, baseSaturate: number): number {
  if (theme.reducedTransparency) {
    return DESIGN_SYSTEM_CONSTANTS.SATURATE_REDUCED_PCT;
  }
  const cap =
    theme.appearance === "dark"
      ? WALLPAPER_ADAPTATION_TABLE.dark[theme.wallpaperTone].saturateCap
      : WALLPAPER_ADAPTATION_TABLE.light[theme.wallpaperTone].saturateCap;
  return Math.min(baseSaturate, cap);
}

/** 根据外观解析强调色，优先消费原生传入值，缺省时回退 OhMyMac 蓝宝石默认色。 */
function resolveAccentColor(theme: ThemeState): string {
  const trimmed = theme.accentColor.trim();
  return trimmed.length > 0 ? trimmed : FOREGROUND_SEMANTIC_TOKENS[theme.appearance].defaultAccent;
}

/** 构造开启降低透明度时的 19 项高对比度不透明磨砂实面变量表。 */
function resolveReducedTransparencyTokens(theme: ThemeState): LiquidGlassTokenMap {
  const surfaces = REDUCED_TRANSPARENCY_SURFACES[theme.appearance];
  const semantic = FOREGROUND_SEMANTIC_TOKENS[theme.appearance];
  return {
    "--sd-glass-bg": surfaces.regular.bg,
    "--sd-glass-bg-subtle": surfaces.subtle.bg,
    "--sd-glass-bg-elevated": surfaces.pill.bg,
    "--sd-glass-blur": `${DESIGN_SYSTEM_CONSTANTS.BLUR_REDUCED_PX}px`,
    "--sd-glass-saturate": `${DESIGN_SYSTEM_CONSTANTS.SATURATE_REDUCED_PCT}%`,
    "--sd-glass-specular-border": surfaces.regular.border,
    "--sd-glass-inner-glow": surfaces.regular.innerGlow,
    "--sd-glass-shadow": surfaces.regular.shadow,
    "--sd-text-primary": semantic.textPrimaryReduced,
    "--sd-text-secondary": semantic.textSecondaryReduced,
    "--sd-accent": resolveAccentColor(theme),
    "--sd-success": semantic.success,
    "--sd-warning": semantic.warning,
    "--sd-danger": semantic.danger,
    "--sd-radius-outer": DESIGN_SYSTEM_CONSTANTS.RADIUS_OUTER_PX,
    "--sd-radius-inner": DESIGN_SYSTEM_CONSTANTS.RADIUS_INNER_PX,
    "--sd-radius-pill": DESIGN_SYSTEM_CONSTANTS.RADIUS_PILL_PX,
    "--sd-font-sans": DESIGN_SYSTEM_CONSTANTS.FONT_SANS,
    "--sd-font-mono": DESIGN_SYSTEM_CONSTANTS.FONT_MONO,
  };
}

/** 根据原生 ThemeState 纯函数计算严格对齐契约的 19 项 Liquid Glass CSS 变量。 */
export function resolveLiquidGlassTokens(theme: ThemeState): LiquidGlassTokenMap {
  if (theme.reducedTransparency) {
    return resolveReducedTransparencyTokens(theme);
  }
  const fills = GLASS_BASE_FILLS[theme.appearance];
  const effects = GLASS_SURFACE_EFFECTS[theme.appearance];
  const semantic = FOREGROUND_SEMANTIC_TOKENS[theme.appearance];
  const isDarkLightWallpaper = theme.appearance === "dark" && theme.wallpaperTone === "light";
  const borderAlpha =
    effects.borderAlpha.regular +
    (isDarkLightWallpaper ? WALLPAPER_ADAPTATION_TABLE.dark.light.specularAlphaDelta : 0);
  const regularShadow = isDarkLightWallpaper
    ? `${effects.shadow.regular}${DESIGN_SYSTEM_CONSTANTS.DARK_LIGHT_WALLPAPER_SHADOW_RING}`
    : effects.shadow.regular;
  const saturate = computeAdaptiveSaturate(theme, DESIGN_SYSTEM_CONSTANTS.SATURATE_REGULAR_PCT);

  return {
    "--sd-glass-bg": formatRgba(
      fills.regular.rgb,
      computeAdaptiveAlpha(theme, fills.regular.alpha),
    ),
    "--sd-glass-bg-subtle": formatRgba(
      fills.subtle.rgb,
      computeAdaptiveAlpha(theme, fills.subtle.alpha),
    ),
    "--sd-glass-bg-elevated": formatRgba(
      fills.pill.rgb,
      computeAdaptiveAlpha(theme, fills.pill.alpha),
    ),
    "--sd-glass-blur": `${DESIGN_SYSTEM_CONSTANTS.BLUR_REGULAR_PX}px`,
    "--sd-glass-saturate": `${saturate}%`,
    "--sd-glass-specular-border": formatRgba(DESIGN_SYSTEM_CONSTANTS.WHITE_RGB, borderAlpha),
    "--sd-glass-inner-glow": effects.innerGlow.regular,
    "--sd-glass-shadow": regularShadow,
    "--sd-text-primary": semantic.textPrimary,
    "--sd-text-secondary": semantic.textSecondary,
    "--sd-accent": resolveAccentColor(theme),
    "--sd-success": semantic.success,
    "--sd-warning": semantic.warning,
    "--sd-danger": semantic.danger,
    "--sd-radius-outer": DESIGN_SYSTEM_CONSTANTS.RADIUS_OUTER_PX,
    "--sd-radius-inner": DESIGN_SYSTEM_CONSTANTS.RADIUS_INNER_PX,
    "--sd-radius-pill": DESIGN_SYSTEM_CONSTANTS.RADIUS_PILL_PX,
    "--sd-font-sans": DESIGN_SYSTEM_CONSTANTS.FONT_SANS,
    "--sd-font-mono": DESIGN_SYSTEM_CONSTANTS.FONT_MONO,
  };
}

/** 计算单个 sRGB 通道值对应的 WCAG 线性亮度分量。 */
export function linearizeSrgbChannel(channelByte: number): number {
  const normalized = channelByte / DESIGN_SYSTEM_CONSTANTS.RGB_CHANNEL_MAX;
  if (normalized <= DESIGN_SYSTEM_CONSTANTS.SRGB_LINEAR_THRESHOLD) {
    return normalized / DESIGN_SYSTEM_CONSTANTS.SRGB_LINEAR_DIVISOR;
  }
  return (
    ((normalized + DESIGN_SYSTEM_CONSTANTS.SRGB_GAMMA_OFFSET) /
      DESIGN_SYSTEM_CONSTANTS.SRGB_GAMMA_DIVISOR) **
    DESIGN_SYSTEM_CONSTANTS.SRGB_GAMMA_EXPONENT
  );
}

/** 根据六位十六进制颜色字符串计算 WCAG 2.1 相对亮度值（0 到 1）。 */
export function computeHexRelativeLuminance(hexColor: string): number {
  const red = Number.parseInt(hexColor.slice(1, 3), 16);
  const green = Number.parseInt(hexColor.slice(3, 5), 16);
  const blue = Number.parseInt(hexColor.slice(5, 7), 16);
  return (
    DESIGN_SYSTEM_CONSTANTS.LUMINANCE_RED_WEIGHT * linearizeSrgbChannel(red) +
    DESIGN_SYSTEM_CONSTANTS.LUMINANCE_GREEN_WEIGHT * linearizeSrgbChannel(green) +
    DESIGN_SYSTEM_CONSTANTS.LUMINANCE_BLUE_WEIGHT * linearizeSrgbChannel(blue)
  );
}

/** 依据六位十六进制强调色的 WCAG 相对亮度选择高对比度前景文字色。 */
export function resolveAccentInkColor(hexColor: string): string {
  const luminance = computeHexRelativeLuminance(hexColor);
  return luminance > DESIGN_SYSTEM_CONSTANTS.ACCENT_INK_LUMINANCE_THRESHOLD
    ? DESIGN_SYSTEM_CONSTANTS.ACCENT_INK_DARK
    : DESIGN_SYSTEM_CONSTANTS.ACCENT_INK_LIGHT;
}

/** 根据本地 Unix 毫秒时间戳以 30 分钟离散步进计算昼夜光学镜面高光角度（118°→165°）。 */
export function computeCircadianSpecularAngle(nowMs: number): number {
  const date = new Date(nowMs);
  const totalMinutes =
    date.getHours() * CIRCADIAN_OPTICS_CONSTANTS.MINUTES_PER_HOUR + date.getMinutes();
  const bucketedMinutes =
    Math.floor(totalMinutes / CIRCADIAN_OPTICS_CONSTANTS.BUCKET_MINUTES) *
    CIRCADIAN_OPTICS_CONSTANTS.BUCKET_MINUTES;
  const hour = bucketedMinutes / CIRCADIAN_OPTICS_CONSTANTS.MINUTES_PER_HOUR;
  if (hour <= CIRCADIAN_OPTICS_CONSTANTS.MORNING_START_HOUR) {
    return CIRCADIAN_OPTICS_CONSTANTS.EVENING_ANGLE_DEG;
  }
  if (hour <= CIRCADIAN_OPTICS_CONSTANTS.NOON_HOUR) {
    const ratio =
      (hour - CIRCADIAN_OPTICS_CONSTANTS.MORNING_START_HOUR) /
      (CIRCADIAN_OPTICS_CONSTANTS.NOON_HOUR - CIRCADIAN_OPTICS_CONSTANTS.MORNING_START_HOUR);
    return Math.round(
      CIRCADIAN_OPTICS_CONSTANTS.MORNING_ANGLE_DEG +
        ratio *
          (CIRCADIAN_OPTICS_CONSTANTS.NOON_ANGLE_DEG -
            CIRCADIAN_OPTICS_CONSTANTS.MORNING_ANGLE_DEG),
    );
  }
  if (hour <= CIRCADIAN_OPTICS_CONSTANTS.EVENING_END_HOUR) {
    const ratio =
      (hour - CIRCADIAN_OPTICS_CONSTANTS.NOON_HOUR) /
      (CIRCADIAN_OPTICS_CONSTANTS.EVENING_END_HOUR - CIRCADIAN_OPTICS_CONSTANTS.NOON_HOUR);
    return Math.round(
      CIRCADIAN_OPTICS_CONSTANTS.NOON_ANGLE_DEG +
        ratio *
          (CIRCADIAN_OPTICS_CONSTANTS.EVENING_ANGLE_DEG -
            CIRCADIAN_OPTICS_CONSTANTS.NOON_ANGLE_DEG),
    );
  }
  return CIRCADIAN_OPTICS_CONSTANTS.EVENING_ANGLE_DEG;
}

/** 将计算出的昼夜光学镜面方位角写入根节点 --sd-specular-angle 变量（零动画帧开销）。 */
export function applyCircadianSpecularAngle(nowMs: number, root: HTMLElement): number {
  const angle = computeCircadianSpecularAngle(nowMs);
  root.style.setProperty(RUNTIME_CSS_VARS.SPECULAR_ANGLE, `${angle}deg`);
  return angle;
}

/** 生成单层玻璃在当前主题下的昼夜光学镜面高光描边渐变值。 */
function buildSpecularGradient(theme: ThemeState, tier: "subtle" | "regular" | "pill"): string {
  const angleVar = `var(${RUNTIME_CSS_VARS.SPECULAR_ANGLE}, ${CIRCADIAN_OPTICS_CONSTANTS.NOON_ANGLE_DEG}deg)`;
  if (theme.reducedTransparency) {
    const border = REDUCED_TRANSPARENCY_SURFACES[theme.appearance][tier].border;
    return `linear-gradient(${angleVar}, ${border} 0%, ${border} 100%)`;
  }
  if (theme.appearance === "dark") {
    const [top, mid, bottom] = GLASS_SURFACE_EFFECTS.dark.specularStops[tier];
    const delta = WALLPAPER_ADAPTATION_TABLE.dark[theme.wallpaperTone].specularAlphaDelta;
    const midStop = tier === "pill" ? "45%" : "42%";
    return `linear-gradient(${angleVar}, ${formatRgba(DESIGN_SYSTEM_CONSTANTS.WHITE_RGB, top + delta)} 0%, ${formatRgba(DESIGN_SYSTEM_CONSTANTS.EDGE_RGB_DARK, mid + delta)} ${midStop}, ${formatRgba(DESIGN_SYSTEM_CONSTANTS.EDGE_RGB_DARK, bottom + delta)} 100%)`;
  }
  const [top, mid, bottom] = GLASS_SURFACE_EFFECTS.light.specularStops[tier];
  const topDelta = WALLPAPER_ADAPTATION_TABLE.light[theme.wallpaperTone].specularTopDelta;
  return `linear-gradient(${angleVar}, ${formatRgba(DESIGN_SYSTEM_CONSTANTS.WHITE_RGB, top + topDelta)} 0%, ${formatRgba(DESIGN_SYSTEM_CONSTANTS.WHITE_RGB, mid)} 45%, ${formatRgba(DESIGN_SYSTEM_CONSTANTS.EDGE_RGB_LIGHT, bottom)} 100%)`;
}

/** 生成指定玻璃层级在当前主题下的实时 backdrop-filter 滤镜表达式。 */
function buildBackdropFilter(theme: ThemeState, tier: "subtle" | "regular" | "pill"): string {
  if (theme.reducedTransparency) {
    return "none";
  }
  const blurMap = {
    subtle: DESIGN_SYSTEM_CONSTANTS.BLUR_SUBTLE_PX,
    regular: DESIGN_SYSTEM_CONSTANTS.BLUR_REGULAR_PX,
    pill: DESIGN_SYSTEM_CONSTANTS.BLUR_PILL_PX,
  };
  const saturateBaseMap = {
    subtle: DESIGN_SYSTEM_CONSTANTS.SATURATE_SUBTLE_PCT,
    regular: DESIGN_SYSTEM_CONSTANTS.SATURATE_REGULAR_PCT,
    pill: DESIGN_SYSTEM_CONSTANTS.SATURATE_PILL_PCT,
  };
  const saturate = computeAdaptiveSaturate(theme, saturateBaseMap[tier]);
  const brightness =
    theme.appearance === "dark"
      ? tier === "pill"
        ? WALLPAPER_ADAPTATION_TABLE.dark[theme.wallpaperTone].brightnessPill
        : WALLPAPER_ADAPTATION_TABLE.dark[theme.wallpaperTone].brightnessCard
      : tier === "pill"
        ? WALLPAPER_ADAPTATION_TABLE.light[theme.wallpaperTone].brightnessPill
        : WALLPAPER_ADAPTATION_TABLE.light[theme.wallpaperTone].brightnessCard;
  return `blur(${blurMap[tier]}px) saturate(${saturate}%) brightness(${brightness})`;
}

/** 生成浮层右键菜单、抽屉与顶层悬浮胶囊所需的磨砂遮蔽层运行时变量。 */
function resolveOverlayShieldVars(theme: ThemeState): Record<string, string> {
  const shield = COMPANION_SURFACE_TOKENS.overlayShield[theme.appearance];
  return {
    [RUNTIME_CSS_VARS.OVERLAY_BACKDROP]: theme.reducedTransparency
      ? "none"
      : `blur(${DESIGN_SYSTEM_CONSTANTS.BLUR_OVERLAY_PX}px) saturate(${DESIGN_SYSTEM_CONSTANTS.SATURATE_OVERLAY_PCT}%)`,
    [RUNTIME_CSS_VARS.OVERLAY_MENU_BG]: theme.reducedTransparency
      ? shield.menuBgReduced
      : shield.menuBg,
    [RUNTIME_CSS_VARS.OVERLAY_SURFACE_BG]: theme.reducedTransparency
      ? shield.surfaceBgReduced
      : shield.surfaceBg,
    [RUNTIME_CSS_VARS.OVERLAY_PILL_BG]: theme.reducedTransparency
      ? shield.pillBgReduced
      : shield.pillBg,
  };
}

/** 生成交互行、菜单分割线、编辑控件与 HUD 背板所需的辅助运行时变量。 */
function resolveSurfaceDetailVars(theme: ThemeState): Record<string, string> {
  const row = COMPANION_SURFACE_TOKENS.row[theme.appearance];
  const inset = COMPANION_SURFACE_TOKENS.inset[theme.appearance];
  const divider = COMPANION_SURFACE_TOKENS.divider[theme.appearance];
  const editChrome = COMPANION_SURFACE_TOKENS.editChrome[theme.appearance];
  const scrim = COMPANION_SURFACE_TOKENS.hudScrim[theme.appearance];
  const nativeSurface = NATIVE_SURFACE_EFFECTS[theme.appearance];
  const hudSaturate =
    theme.appearance === "dark"
      ? DESIGN_SYSTEM_CONSTANTS.SATURATE_HUD_DARK_PCT
      : DESIGN_SYSTEM_CONSTANTS.SATURATE_HUD_LIGHT_PCT;

  return {
    [RUNTIME_CSS_VARS.NATIVE_SUBTLE_SPECULAR]: nativeSurface.subtleSpecular,
    [RUNTIME_CSS_VARS.NATIVE_REGULAR_SPECULAR]: nativeSurface.regularSpecular,
    [RUNTIME_CSS_VARS.NATIVE_TEXT_SHADOW]: nativeSurface.textShadow,
    [RUNTIME_CSS_VARS.ROW_HOVER_BG]: theme.reducedTransparency ? row.reducedHover : row.hover,
    [RUNTIME_CSS_VARS.ROW_ACTIVE_BG]: theme.reducedTransparency ? row.reducedActive : row.active,
    [RUNTIME_CSS_VARS.INSET_BG]: theme.reducedTransparency ? inset.bgReduced : inset.bg,
    [RUNTIME_CSS_VARS.INSET_BG_HOVER]: theme.reducedTransparency
      ? inset.bgReducedHover
      : inset.bgHover,
    [RUNTIME_CSS_VARS.INSET_BORDER]: inset.border,
    [RUNTIME_CSS_VARS.DIVIDER_COLOR]: theme.reducedTransparency ? divider.reduced : divider.normal,
    [RUNTIME_CSS_VARS.LOCK_UNLOCKED_BG]: editChrome.lockUnlockedBg,
    [RUNTIME_CSS_VARS.LOCK_UNLOCKED_BORDER]: editChrome.lockUnlockedBorder,
    [RUNTIME_CSS_VARS.RESIZE_STROKE]: editChrome.resizeStroke,
    [RUNTIME_CSS_VARS.HUD_SCRIM_BG]: theme.reducedTransparency ? scrim.bgReduced : scrim.bg,
    [RUNTIME_CSS_VARS.HUD_SCRIM_BACKDROP]: theme.reducedTransparency
      ? "none"
      : `blur(${DESIGN_SYSTEM_CONSTANTS.BLUR_HUD_SCRIM_PX}px) saturate(${hudSaturate}%)`,
    [RUNTIME_CSS_VARS.ACCENT_INK]: resolveAccentInkColor(resolveAccentColor(theme)),
    ...resolveOverlayShieldVars(theme),
  };
}

/** 生成三层辅助材质、内嵌容器与编辑控件的运行时样式变量表。 */
function resolveRuntimeCompanionVars(theme: ThemeState): Record<string, string> {
  const isDarkLightWallpaper =
    !theme.reducedTransparency && theme.appearance === "dark" && theme.wallpaperTone === "light";
  const ring = isDarkLightWallpaper ? DESIGN_SYSTEM_CONSTANTS.DARK_LIGHT_WALLPAPER_SHADOW_RING : "";
  const reduced = REDUCED_TRANSPARENCY_SURFACES[theme.appearance];
  const normal = GLASS_SURFACE_EFFECTS[theme.appearance];

  return {
    [RUNTIME_CSS_VARS.SUBTLE_BACKDROP]: buildBackdropFilter(theme, "subtle"),
    [RUNTIME_CSS_VARS.REGULAR_BACKDROP]: buildBackdropFilter(theme, "regular"),
    [RUNTIME_CSS_VARS.PILL_BACKDROP]: buildBackdropFilter(theme, "pill"),
    [RUNTIME_CSS_VARS.SUBTLE_SPECULAR]: buildSpecularGradient(theme, "subtle"),
    [RUNTIME_CSS_VARS.REGULAR_SPECULAR]: buildSpecularGradient(theme, "regular"),
    [RUNTIME_CSS_VARS.PILL_SPECULAR]: buildSpecularGradient(theme, "pill"),
    [RUNTIME_CSS_VARS.SUBTLE_INNER_GLOW]: theme.reducedTransparency
      ? reduced.subtle.innerGlow
      : normal.innerGlow.subtle,
    [RUNTIME_CSS_VARS.PILL_INNER_GLOW]: theme.reducedTransparency
      ? reduced.pill.innerGlow
      : normal.innerGlow.pill,
    [RUNTIME_CSS_VARS.SUBTLE_SHADOW]: theme.reducedTransparency
      ? reduced.subtle.shadow
      : `${normal.shadow.subtle}${ring}`,
    [RUNTIME_CSS_VARS.PILL_SHADOW]: theme.reducedTransparency
      ? reduced.pill.shadow
      : `${normal.shadow.pill}${ring}`,
    ...resolveSurfaceDetailVars(theme),
  };
}

/** 将计算完成的 19 项 Liquid Glass 契约变量及双层原生表面标记实时应用至根元素。 */
export function applyThemeTokensToRoot(
  theme: ThemeState,
  root: HTMLElement,
  bridgeMode: BridgeMode = "mock",
): LiquidGlassTokenMap {
  const tokens = resolveLiquidGlassTokens(theme);
  for (const [tokenName, tokenValue] of Object.entries(tokens)) {
    root.style.setProperty(tokenName, tokenValue);
  }
  const companionVars = resolveRuntimeCompanionVars(theme);
  for (const [varName, varValue] of Object.entries(companionVars)) {
    root.style.setProperty(varName, varValue);
  }
  root.dataset.appearance = theme.appearance;
  root.dataset.wallpaperTone = theme.wallpaperTone;
  root.dataset.reducedTransparency = String(theme.reducedTransparency);
  root.dataset.reducedMotion = String(theme.reducedMotion);
  const forceMockSurface = root.dataset.forceMockSurface === "true";
  root.dataset.renderSurface =
    !forceMockSurface && bridgeMode === "native" && !theme.reducedTransparency ? "native" : "mock";
  return tokens;
}

// 提供 12 张零外部网络请求的内置低频柔和氛围图 Data URI 及受控背景资产地址解析。
import type {
  ThemeState,
  WidgetAppearance,
  WidgetBackdropImageSource,
  WidgetBackdropScrimStrength,
} from "@bridge/types";
import { WIDGET_APPEARANCE_CONSTANTS as C } from "./constants";

/** 单张内置低频氛围图的静态光学元数据与预编码 Data URI 定义。 */
export interface BuiltinBackdropPreset {
  readonly id: string;
  readonly label: string;
  readonly dominantColor: string;
  readonly avgLuminance: number;
  readonly p90Luminance: number;
  readonly dataUri: string;
}

/** 构造单张内置低频柔和光影氛围图所需的四色光斑调色板参数。 */
interface BackdropPaletteSeed {
  readonly id: string;
  readonly label: string;
  readonly dominantColor: string;
  readonly avgLuminance: number;
  readonly p90Luminance: number;
  readonly base: string;
  readonly topLeft: string;
  readonly midRight: string;
  readonly bottomGlow: string;
}

const ASSET_SCHEME_PREFIX = "smartdesktop://assets/"; // 原生受控小组件背景资产协议前缀
const INLINE_URL_PREFIXES = ["data:", "blob:"] as const; // 允许瞬态预览直接渲染的本地内存图前缀

const BACKDROP_SEEDS: readonly BackdropPaletteSeed[] = [
  {
    id: "kyoto_rain",
    label: "京都雨夜",
    dominantColor: "#2E4769",
    avgLuminance: 0.16,
    p90Luminance: 0.34,
    base: "#101824",
    topLeft: "#35567D",
    midRight: "#263B59",
    bottomGlow: "#5F83A8",
  },
  {
    id: "nordic_mist",
    label: "北欧晨雾",
    dominantColor: "#4B677B",
    avgLuminance: 0.36,
    p90Luminance: 0.62,
    base: "#2B3D4C",
    topLeft: "#7EA0B5",
    midRight: "#5C7C92",
    bottomGlow: "#B6CDD9",
  },
  {
    id: "sunset_silk",
    label: "落日暮丝",
    dominantColor: "#8C4A3B",
    avgLuminance: 0.25,
    p90Luminance: 0.56,
    base: "#2A181A",
    topLeft: "#C46C52",
    midRight: "#7F3E48",
    bottomGlow: "#E89B6E",
  },
  {
    id: "midnight_pine",
    label: "午夜松林",
    dominantColor: "#1F4238",
    avgLuminance: 0.13,
    p90Luminance: 0.28,
    base: "#0E1C19",
    topLeft: "#275749",
    midRight: "#1C3B34",
    bottomGlow: "#4D8573",
  },
  {
    id: "alpine_dawn",
    label: "雪岭破晓",
    dominantColor: "#5A6E8C",
    avgLuminance: 0.42,
    p90Luminance: 0.78,
    base: "#3F4E66",
    topLeft: "#B8CCE3",
    midRight: "#8BA2C4",
    bottomGlow: "#E5C8BA",
  },
  {
    id: "studio_slate",
    label: "暗房板岩",
    dominantColor: "#36404D",
    avgLuminance: 0.15,
    p90Luminance: 0.3,
    base: "#16191F",
    topLeft: "#495566",
    midRight: "#303845",
    bottomGlow: "#6F7E94",
  },
  {
    id: "amber_dusk",
    label: "琥珀黄昏",
    dominantColor: "#995E2C",
    avgLuminance: 0.28,
    p90Luminance: 0.58,
    base: "#2B1B11",
    topLeft: "#CC823D",
    midRight: "#8A4D24",
    bottomGlow: "#F0B975",
  },
  {
    id: "aurora_fjord",
    label: "极光峡湾",
    dominantColor: "#225E66",
    avgLuminance: 0.18,
    p90Luminance: 0.42,
    base: "#0F1E26",
    topLeft: "#2B8A8E",
    midRight: "#2B4C7D",
    bottomGlow: "#57C2B4",
  },
  {
    id: "sakura_haze",
    label: "樱雾朦胧",
    dominantColor: "#8A5470",
    avgLuminance: 0.32,
    p90Luminance: 0.64,
    base: "#2E1C28",
    topLeft: "#C47D9E",
    midRight: "#7F4D73",
    bottomGlow: "#E8B7CC",
  },
  {
    id: "indigo_velvet",
    label: "靛蓝丝绒",
    dominantColor: "#313975",
    avgLuminance: 0.14,
    p90Luminance: 0.32,
    base: "#12152C",
    topLeft: "#4A52A6",
    midRight: "#2F356E",
    bottomGlow: "#7B7EE0",
  },
  {
    id: "desert_ochre",
    label: "沙丘暖赭",
    dominantColor: "#876042",
    avgLuminance: 0.3,
    p90Luminance: 0.54,
    base: "#2D2118",
    topLeft: "#B88860",
    midRight: "#7B553A",
    bottomGlow: "#DEC09E",
  },
  {
    id: "ocean_abyss",
    label: "深海微光",
    dominantColor: "#194869",
    avgLuminance: 0.15,
    p90Luminance: 0.36,
    base: "#0B1B29",
    topLeft: "#246B99",
    midRight: "#174363",
    bottomGlow: "#4DA5CC",
  },
] as const;

/** 将四色低频柔和光影调色板编码为无外链的 SVG Data URI 氛围图。 */
function buildAmbientSvgDataUri(seed: BackdropPaletteSeed): string {
  const svg = [
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 200" preserveAspectRatio="none">',
    "<defs>",
    '<radialGradient id="g1" cx="22%" cy="20%" r="72%">',
    `<stop offset="0%" stop-color="${seed.topLeft}" stop-opacity="0.95"/>`,
    `<stop offset="68%" stop-color="${seed.topLeft}" stop-opacity="0"/>`,
    "</radialGradient>",
    '<radialGradient id="g2" cx="82%" cy="38%" r="68%">',
    `<stop offset="0%" stop-color="${seed.midRight}" stop-opacity="0.9"/>`,
    `<stop offset="72%" stop-color="${seed.midRight}" stop-opacity="0"/>`,
    "</radialGradient>",
    '<radialGradient id="g3" cx="56%" cy="92%" r="70%">',
    `<stop offset="0%" stop-color="${seed.bottomGlow}" stop-opacity="0.72"/>`,
    `<stop offset="76%" stop-color="${seed.bottomGlow}" stop-opacity="0"/>`,
    "</radialGradient>",
    "</defs>",
    `<rect width="320" height="200" fill="${seed.base}"/>`,
    '<rect width="320" height="200" fill="url(#g1)"/>',
    '<rect width="320" height="200" fill="url(#g2)"/>',
    '<rect width="320" height="200" fill="url(#g3)"/>',
    "</svg>",
  ].join("");
  return `data:image/svg+xml,${encodeURIComponent(svg)}`;
}

/** 随前端资源内置打包的 12 张低频柔和氛围图预设列表。 */
export const BUILTIN_BACKDROPS: readonly BuiltinBackdropPreset[] = BACKDROP_SEEDS.map((seed) => ({
  id: seed.id,
  label: seed.label,
  dominantColor: seed.dominantColor,
  avgLuminance: seed.avgLuminance,
  p90Luminance: seed.p90Luminance,
  dataUri: buildAmbientSvgDataUri(seed),
}));

/** 按资产标识查找匹配的内置低频氛围图预设条目。 */
export function findBuiltinBackdrop(assetRef: string): BuiltinBackdropPreset | undefined {
  return BUILTIN_BACKDROPS.find((item) => item.id === assetRef);
}

/** 根据背景图来源与受控资产引用解析可供 img 渲染的安全地址（内置图直接零网络内联）。 */
export function resolveBackdropAssetUrl(
  source: WidgetBackdropImageSource,
  assetRef: string,
): string {
  const builtin = findBuiltinBackdrop(assetRef);
  if (source === "builtin" || builtin !== undefined) {
    return builtin?.dataUri ?? BUILTIN_BACKDROPS[0]?.dataUri ?? "";
  }
  if (INLINE_URL_PREFIXES.some((prefix) => assetRef.startsWith(prefix))) {
    return assetRef;
  }
  return `${ASSET_SCHEME_PREFIX}${encodeURIComponent(assetRef)}`;
}

/** 将数值裁剪至闭区间 [min, max]。 */
export function clampAppearanceNumber(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

/** 按 p90Luminance 反解 WCAG AA 暗护盾基准透明度。 */
export function computeDeterministicScrimAlphaMin(p90Luminance: number): number {
  const safePeak = clampAppearanceNumber(p90Luminance, 0, 1);
  if (safePeak <= C.SCRIM_BASE_LUMINANCE) {
    return C.SCRIM_AUTO_MIN_ALPHA;
  }
  const raw = (safePeak - C.SCRIM_TARGET_LUMINANCE) / (safePeak - C.SCRIM_BASE_LUMINANCE);
  return clampAppearanceNumber(raw, C.SCRIM_AUTO_MIN_ALPHA, C.SCRIM_AUTO_MAX_ALPHA);
}

/** 根据高光亮度、护盾强度档位、硬下限与墨水极性计算最终主色护盾不透明度。 */
export function resolveScrimAlpha(
  p90Luminance: number,
  strength: WidgetBackdropScrimStrength,
  scrimOpacityFloor: number,
  cardInk: "light" | "dark",
): { alpha: number; guardrailActive: boolean } {
  const floor = clampAppearanceNumber(scrimOpacityFloor, C.SCRIM_HARD_FLOOR, 0.85);
  const alphaMin = computeDeterministicScrimAlphaMin(p90Luminance);
  let alpha = Math.max(alphaMin, floor);
  let guardrailActive = p90Luminance >= C.SCRIM_LIGHT_HIGH_P90_THRESHOLD;
  if (strength === "light") {
    const rawLight = alphaMin + C.SCRIM_LIGHT_DELTA;
    const lockedHigh =
      p90Luminance >= C.SCRIM_LIGHT_HIGH_P90_THRESHOLD ? C.SCRIM_LIGHT_HIGH_P90_FLOOR : floor;
    alpha = Math.max(lockedHigh, floor, rawLight);
    guardrailActive = p90Luminance >= C.SCRIM_WARN_P90_THRESHOLD || alpha > rawLight;
  } else if (strength === "medium") {
    alpha = Math.min(C.SCRIM_MEDIUM_MAX_ALPHA, Math.max(floor, alphaMin + C.SCRIM_MEDIUM_DELTA));
  } else if (strength === "strong") {
    alpha = Math.min(C.SCRIM_STRONG_MAX_ALPHA, Math.max(floor, alphaMin + C.SCRIM_STRONG_DELTA));
  }
  if (cardInk === "dark") {
    return {
      alpha: Number(Math.max(C.SCRIM_LIGHT_MODE_MIN_ALPHA, floor, alpha).toFixed(3)),
      guardrailActive: true,
    };
  }
  return { alpha: Number(alpha.toFixed(3)), guardrailActive };
}

/** 构造 2 到 3 枚低频柔和径向渐变组成的极光柔光网背景 CSS 表达式。 */
export function buildAuroraMeshCss(
  appearance: WidgetAppearance | null | undefined,
  theme: ThemeState,
  fallbackDominant: string | null,
): string {
  const mesh = appearance?.backdrop?.mesh;
  const palette =
    mesh?.colors !== undefined && mesh.colors.length >= 2
      ? mesh.colors
      : fallbackDominant !== null
        ? [fallbackDominant, C.DEFAULT_MESH_COLORS[1], C.DEFAULT_MESH_COLORS[2]]
        : C.DEFAULT_MESH_COLORS;
  const c0 = palette[0] ?? C.DEFAULT_MESH_COLORS[0];
  const c1 = palette[1] ?? C.DEFAULT_MESH_COLORS[1];
  const c2 = palette[2] ?? c0;
  const defaultInt =
    theme.appearance === "dark" ? C.DEFAULT_MESH_INTENSITY_DARK : C.DEFAULT_MESH_INTENSITY_LIGHT;
  const pct = Math.round(clampAppearanceNumber(mesh?.intensity ?? defaultInt, 0, 1) * 100);
  const pctSub = Math.max(8, Math.round(pct * 0.78));
  const angle = mesh?.angleDeg ?? C.DEFAULT_MESH_ANGLE_DEG;
  return [
    `radial-gradient(88% 82% at 16% 18%, color-mix(in srgb, ${c0} ${pct}%, transparent) 0%, transparent 72%)`,
    `radial-gradient(84% 78% at 84% 26%, color-mix(in srgb, ${c1} ${pctSub}%, transparent) 0%, transparent 74%)`,
    `radial-gradient(92% 86% at 52% 94%, color-mix(in srgb, ${c2} ${pctSub}%, transparent) 0%, transparent 76%)`,
    `linear-gradient(${angle}deg, color-mix(in srgb, ${c0} 10%, transparent) 0%, transparent 100%)`,
  ].join(", ");
}

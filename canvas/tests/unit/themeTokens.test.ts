// 验证 Apple Liquid Glass 19 项主题 Token 解析算法、无障碍降级与根节点挂载逻辑。
import type { BridgeMode, LiquidGlassTokenMap, ThemeState } from "@bridge/types";
import { RUNTIME_CSS_VARS } from "@design-system/constants";
import {
  applyThemeTokensToRoot,
  resolveAccentInkColor,
  resolveLiquidGlassTokens,
} from "@design-system/themeTokens";
import { afterEach, describe, expect, it } from "vitest";
import {
  ALL_LIQUID_GLASS_TOKEN_NAMES,
  CONTINUOUS_LUMINANCE_CASES,
  EXPECTED_TOKEN_VALUES,
  OVERLAY_SHIELD_SCENARIOS,
  THEME_TEST_CASES,
  TOKEN_SCHEMA_PATTERNS,
} from "./constants";

/** 校验给定主题生成的 19 项 Token 键完整且全部满足 theme-tokens.schema.json 正则约束。 */
function assertTokenMapMatchesContract(tokens: LiquidGlassTokenMap): void {
  const keys = Object.keys(tokens);
  expect(keys).toHaveLength(EXPECTED_TOKEN_VALUES.TOKEN_COUNT);
  for (const tokenName of ALL_LIQUID_GLASS_TOKEN_NAMES) {
    expect(tokens[tokenName]).toBeTruthy();
  }
  expect(tokens["--sd-glass-bg"]).toMatch(TOKEN_SCHEMA_PATTERNS.CSS_COLOR);
  expect(tokens["--sd-glass-bg-subtle"]).toMatch(TOKEN_SCHEMA_PATTERNS.CSS_COLOR);
  expect(tokens["--sd-glass-bg-elevated"]).toMatch(TOKEN_SCHEMA_PATTERNS.CSS_COLOR);
  expect(tokens["--sd-glass-blur"]).toMatch(TOKEN_SCHEMA_PATTERNS.CSS_PX);
  expect(tokens["--sd-glass-saturate"]).toMatch(TOKEN_SCHEMA_PATTERNS.CSS_PERCENTAGE);
  expect(tokens["--sd-glass-specular-border"]).toMatch(TOKEN_SCHEMA_PATTERNS.CSS_COLOR);
  expect(tokens["--sd-glass-inner-glow"]).toMatch(TOKEN_SCHEMA_PATTERNS.INNER_GLOW);
  expect(tokens["--sd-glass-shadow"]).toMatch(TOKEN_SCHEMA_PATTERNS.SAFE_VALUE);
  expect(tokens["--sd-text-primary"]).toMatch(TOKEN_SCHEMA_PATTERNS.CSS_COLOR);
  expect(tokens["--sd-text-secondary"]).toMatch(TOKEN_SCHEMA_PATTERNS.CSS_COLOR);
  expect(tokens["--sd-accent"]).toMatch(TOKEN_SCHEMA_PATTERNS.HEX_COLOR);
  expect(tokens["--sd-success"]).toMatch(TOKEN_SCHEMA_PATTERNS.HEX_COLOR);
  expect(tokens["--sd-warning"]).toMatch(TOKEN_SCHEMA_PATTERNS.HEX_COLOR);
  expect(tokens["--sd-danger"]).toMatch(TOKEN_SCHEMA_PATTERNS.HEX_COLOR);
  expect(tokens["--sd-radius-outer"]).toBe(EXPECTED_TOKEN_VALUES.OUTER_RADIUS);
  expect(tokens["--sd-radius-inner"]).toBe(EXPECTED_TOKEN_VALUES.INNER_RADIUS);
  expect(tokens["--sd-radius-pill"]).toBe(EXPECTED_TOKEN_VALUES.PILL_RADIUS);
  expect(tokens["--sd-font-sans"]).toMatch(TOKEN_SCHEMA_PATTERNS.SAFE_VALUE);
  expect(tokens["--sd-font-mono"]).toMatch(TOKEN_SCHEMA_PATTERNS.SAFE_VALUE);
}

/** 清理测试在 document.documentElement 留下的内联样式与主题数据属性。 */
function resetRootElement(): void {
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-appearance");
  document.documentElement.removeAttribute("data-wallpaper-tone");
  document.documentElement.removeAttribute("data-reduced-transparency");
  document.documentElement.removeAttribute("data-reduced-motion");
  document.documentElement.removeAttribute("data-render-surface");
  document.documentElement.removeAttribute(EXPECTED_TOKEN_VALUES.FORCE_MOCK_SURFACE_ATTR);
}

/** 校验浮层磨砂遮蔽四项运行时变量与十九项契约变量同步写入根节点且契约零漂移。 */
function assertOverlayShieldAndContractTokens(
  theme: ThemeState,
  bridgeMode: BridgeMode,
  expectedRenderSurface: string,
  expectedOverlay: {
    backdrop: string;
    menuBg: string;
    surfaceBg: string;
    pillBg: string;
  },
): void {
  const root = document.documentElement;
  const baselineTokens = resolveLiquidGlassTokens(theme);
  const appliedTokens = applyThemeTokensToRoot(theme, root, bridgeMode);
  expect(Object.keys(appliedTokens)).toHaveLength(EXPECTED_TOKEN_VALUES.TOKEN_COUNT);
  expect(appliedTokens).toEqual(baselineTokens);
  for (const tokenName of ALL_LIQUID_GLASS_TOKEN_NAMES) {
    expect(root.style.getPropertyValue(tokenName)).toBe(baselineTokens[tokenName]);
  }
  expect(root.dataset.renderSurface).toBe(expectedRenderSurface);
  expect(root.style.getPropertyValue(RUNTIME_CSS_VARS.OVERLAY_BACKDROP)).toBe(
    expectedOverlay.backdrop,
  );
  expect(root.style.getPropertyValue(RUNTIME_CSS_VARS.OVERLAY_MENU_BG)).toBe(
    expectedOverlay.menuBg,
  );
  expect(root.style.getPropertyValue(RUNTIME_CSS_VARS.OVERLAY_SURFACE_BG)).toBe(
    expectedOverlay.surfaceBg,
  );
  expect(root.style.getPropertyValue(RUNTIME_CSS_VARS.OVERLAY_PILL_BG)).toBe(
    expectedOverlay.pillBg,
  );
}

describe("resolveLiquidGlassTokens", () => {
  afterEach(() => {
    resetRootElement();
  });

  it("validates all 19 tokens across dark/light appearances, 3 wallpaper tones, and reduced modes", () => {
    const matrix: readonly ThemeState[] = [
      THEME_TEST_CASES.DARK_DARK,
      THEME_TEST_CASES.DARK_VIBRANT,
      THEME_TEST_CASES.DARK_LIGHT,
      THEME_TEST_CASES.DARK_EXTREME_VIBRANT,
      CONTINUOUS_LUMINANCE_CASES.DARK_MID,
      THEME_TEST_CASES.LIGHT_LIGHT,
      THEME_TEST_CASES.LIGHT_VIBRANT,
      THEME_TEST_CASES.LIGHT_DARK,
      CONTINUOUS_LUMINANCE_CASES.LIGHT_MID,
      THEME_TEST_CASES.DARK_REDUCED,
      THEME_TEST_CASES.LIGHT_REDUCED,
    ];
    for (const theme of matrix) {
      assertTokenMapMatchesContract(resolveLiquidGlassTokens(theme));
    }
  });

  it("produces exact dark and light baseline fills, foreground contrast, blur, and saturate tokens", () => {
    const darkTokens = resolveLiquidGlassTokens(THEME_TEST_CASES.DARK_DARK);
    expect(darkTokens["--sd-glass-bg-subtle"]).toBe(EXPECTED_TOKEN_VALUES.DARK_SUBTLE_BG);
    expect(darkTokens["--sd-glass-bg"]).toBe(EXPECTED_TOKEN_VALUES.DARK_REGULAR_BG);
    expect(darkTokens["--sd-glass-bg-elevated"]).toBe(EXPECTED_TOKEN_VALUES.DARK_PILL_BG);
    expect(darkTokens["--sd-text-primary"]).toBe(EXPECTED_TOKEN_VALUES.DARK_TEXT_PRIMARY);
    expect(darkTokens["--sd-text-secondary"]).toBe(EXPECTED_TOKEN_VALUES.DARK_TEXT_SECONDARY);
    expect(darkTokens["--sd-glass-blur"]).toBe(EXPECTED_TOKEN_VALUES.NORMAL_BLUR);
    expect(darkTokens["--sd-glass-saturate"]).toBe(EXPECTED_TOKEN_VALUES.NORMAL_SATURATE);
    expect(darkTokens["--sd-accent"]).toBe(THEME_TEST_CASES.DARK_DARK.accentColor);

    const lightTokens = resolveLiquidGlassTokens(THEME_TEST_CASES.LIGHT_LIGHT);
    expect(lightTokens["--sd-glass-bg-subtle"]).toBe(EXPECTED_TOKEN_VALUES.LIGHT_SUBTLE_BG);
    expect(lightTokens["--sd-glass-bg"]).toBe(EXPECTED_TOKEN_VALUES.LIGHT_REGULAR_BG);
    expect(lightTokens["--sd-glass-bg-elevated"]).toBe(EXPECTED_TOKEN_VALUES.LIGHT_PILL_BG);
    expect(lightTokens["--sd-text-primary"]).toBe(EXPECTED_TOKEN_VALUES.LIGHT_TEXT_PRIMARY);
    expect(lightTokens["--sd-text-secondary"]).toBe(EXPECTED_TOKEN_VALUES.LIGHT_TEXT_SECONDARY);
    expect(lightTokens["--sd-glass-blur"]).toBe(EXPECTED_TOKEN_VALUES.NORMAL_BLUR);
    expect(lightTokens["--sd-glass-saturate"]).toBe(EXPECTED_TOKEN_VALUES.NORMAL_SATURATE);
    expect(lightTokens["--sd-accent"]).toBe(THEME_TEST_CASES.LIGHT_LIGHT.accentColor);
  });

  it("adapts alpha continuously by wallpaper luminance, saturation caps, and contrast ring", () => {
    const darkMid = resolveLiquidGlassTokens(CONTINUOUS_LUMINANCE_CASES.DARK_MID);
    expect(darkMid["--sd-glass-bg-subtle"]).toBe(
      EXPECTED_TOKEN_VALUES.DARK_MID_LUMINANCE_SUBTLE_BG,
    );

    const lightMid = resolveLiquidGlassTokens(CONTINUOUS_LUMINANCE_CASES.LIGHT_MID);
    expect(lightMid["--sd-glass-bg-subtle"]).toBe(
      EXPECTED_TOKEN_VALUES.LIGHT_MID_LUMINANCE_SUBTLE_BG,
    );

    const darkVibrant = resolveLiquidGlassTokens(THEME_TEST_CASES.DARK_VIBRANT);
    expect(darkVibrant["--sd-glass-bg"]).toBe(EXPECTED_TOKEN_VALUES.DARK_VIBRANT_REGULAR_BG);
    expect(darkVibrant["--sd-glass-saturate"]).toBe(EXPECTED_TOKEN_VALUES.DARK_VIBRANT_SATURATE);

    const darkLight = resolveLiquidGlassTokens(THEME_TEST_CASES.DARK_LIGHT);
    expect(darkLight["--sd-glass-bg"]).toBe(EXPECTED_TOKEN_VALUES.DARK_LIGHT_REGULAR_BG);
    expect(darkLight["--sd-glass-specular-border"]).toBe(EXPECTED_TOKEN_VALUES.DARK_LIGHT_BORDER);
    expect(darkLight["--sd-glass-saturate"]).toBe(EXPECTED_TOKEN_VALUES.DARK_LIGHT_SATURATE);
    expect(darkLight["--sd-glass-shadow"]).toContain(EXPECTED_TOKEN_VALUES.CONTRAST_RING_SUBSTRING);

    const darkExtreme = resolveLiquidGlassTokens(THEME_TEST_CASES.DARK_EXTREME_VIBRANT);
    expect(darkExtreme["--sd-glass-bg-elevated"]).toBe(EXPECTED_TOKEN_VALUES.DARK_EXTREME_PILL_BG);

    const lightVibrant = resolveLiquidGlassTokens(THEME_TEST_CASES.LIGHT_VIBRANT);
    expect(lightVibrant["--sd-glass-bg"]).toBe(EXPECTED_TOKEN_VALUES.LIGHT_VIBRANT_REGULAR_BG);
    expect(lightVibrant["--sd-glass-saturate"]).toBe(EXPECTED_TOKEN_VALUES.LIGHT_VIBRANT_SATURATE);

    const lightDark = resolveLiquidGlassTokens(THEME_TEST_CASES.LIGHT_DARK);
    expect(lightDark["--sd-glass-bg"]).toBe(EXPECTED_TOKEN_VALUES.LIGHT_DARK_REGULAR_BG);
    expect(lightDark["--sd-glass-saturate"]).toBe(EXPECTED_TOKEN_VALUES.LIGHT_DARK_SATURATE);
  });

  it("switches to solid high-contrast surfaces with 0px blur and 100% saturate when reducedTransparency is true", () => {
    const darkReduced = resolveLiquidGlassTokens(THEME_TEST_CASES.DARK_REDUCED);
    expect(darkReduced["--sd-glass-blur"]).toBe(EXPECTED_TOKEN_VALUES.REDUCED_BLUR);
    expect(darkReduced["--sd-glass-saturate"]).toBe(EXPECTED_TOKEN_VALUES.REDUCED_SATURATE);
    expect(darkReduced["--sd-glass-bg-subtle"]).toBe(EXPECTED_TOKEN_VALUES.DARK_REDUCED_SUBTLE_BG);
    expect(darkReduced["--sd-glass-bg"]).toBe(EXPECTED_TOKEN_VALUES.DARK_REDUCED_REGULAR_BG);
    expect(darkReduced["--sd-glass-bg-elevated"]).toBe(EXPECTED_TOKEN_VALUES.DARK_REDUCED_PILL_BG);

    const lightReduced = resolveLiquidGlassTokens(THEME_TEST_CASES.LIGHT_REDUCED);
    expect(lightReduced["--sd-glass-blur"]).toBe(EXPECTED_TOKEN_VALUES.REDUCED_BLUR);
    expect(lightReduced["--sd-glass-saturate"]).toBe(EXPECTED_TOKEN_VALUES.REDUCED_SATURATE);
    expect(lightReduced["--sd-glass-bg-subtle"]).toBe(
      EXPECTED_TOKEN_VALUES.LIGHT_REDUCED_SUBTLE_BG,
    );
    expect(lightReduced["--sd-glass-bg"]).toBe(EXPECTED_TOKEN_VALUES.LIGHT_REDUCED_REGULAR_BG);
    expect(lightReduced["--sd-glass-bg-elevated"]).toBe(
      EXPECTED_TOKEN_VALUES.LIGHT_REDUCED_PILL_BG,
    );
  });

  it("selects high-contrast foreground ink for dark and bright accent colors", () => {
    expect(resolveAccentInkColor(EXPECTED_TOKEN_VALUES.DARK_ACCENT_SAMPLE)).toBe(
      EXPECTED_TOKEN_VALUES.ACCENT_INK_WHITE,
    );
    expect(resolveAccentInkColor(EXPECTED_TOKEN_VALUES.BRIGHT_ACCENT_SAMPLE)).toBe(
      EXPECTED_TOKEN_VALUES.ACCENT_INK_DARK,
    );
  });

  it("writes all 19 CSS variables, companion runtime variables, and dataset flags to documentElement", () => {
    const root = document.documentElement;
    const normalTokens = applyThemeTokensToRoot(THEME_TEST_CASES.DARK_DARK, root);
    for (const tokenName of ALL_LIQUID_GLASS_TOKEN_NAMES) {
      expect(root.style.getPropertyValue(tokenName)).toBe(normalTokens[tokenName]);
    }
    expect(root.dataset.appearance).toBe("dark");
    expect(root.dataset.wallpaperTone).toBe("dark");
    expect(root.dataset.reducedTransparency).toBe("false");
    expect(root.dataset.reducedMotion).toBe("false");
    expect(root.style.getPropertyValue(RUNTIME_CSS_VARS.SUBTLE_BACKDROP)).not.toBe(
      EXPECTED_TOKEN_VALUES.BACKDROP_NONE,
    );

    const reducedTokens = applyThemeTokensToRoot(THEME_TEST_CASES.DARK_REDUCED, root);
    expect(root.style.getPropertyValue("--sd-glass-blur")).toBe(reducedTokens["--sd-glass-blur"]);
    expect(root.style.getPropertyValue(RUNTIME_CSS_VARS.SUBTLE_BACKDROP)).toBe(
      EXPECTED_TOKEN_VALUES.BACKDROP_NONE,
    );
    expect(root.style.getPropertyValue(RUNTIME_CSS_VARS.REGULAR_BACKDROP)).toBe(
      EXPECTED_TOKEN_VALUES.BACKDROP_NONE,
    );
    expect(root.style.getPropertyValue(RUNTIME_CSS_VARS.PILL_BACKDROP)).toBe(
      EXPECTED_TOKEN_VALUES.BACKDROP_NONE,
    );
    expect(root.style.getPropertyValue(RUNTIME_CSS_VARS.HUD_SCRIM_BACKDROP)).toBe(
      EXPECTED_TOKEN_VALUES.BACKDROP_NONE,
    );
    expect(root.dataset.reducedTransparency).toBe("true");
    expect(root.dataset.reducedMotion).toBe("true");
    expect(root.dataset.renderSurface).toBe(EXPECTED_TOKEN_VALUES.RENDER_SURFACE_MOCK);

    applyThemeTokensToRoot(THEME_TEST_CASES.DARK_DARK, root, "native");
    expect(root.dataset.renderSurface).toBe(EXPECTED_TOKEN_VALUES.RENDER_SURFACE_NATIVE);

    applyThemeTokensToRoot(THEME_TEST_CASES.DARK_REDUCED, root, "native");
    expect(root.dataset.renderSurface).toBe(EXPECTED_TOKEN_VALUES.RENDER_SURFACE_MOCK);
  });

  it("writes exact overlay shield runtime vars across dark, light, reduced, and native modes without mutating the 19 contract tokens", () => {
    for (const item of OVERLAY_SHIELD_SCENARIOS) {
      assertOverlayShieldAndContractTokens(item.theme, item.mode, item.surface, item.overlay);
    }
  });

  it("keeps renderSurface as mock when forceMockSurface is true in native mode and restores native after removal", () => {
    const root = document.documentElement;
    root.dataset.forceMockSurface = EXPECTED_TOKEN_VALUES.FORCE_MOCK_SURFACE_TRUE;

    applyThemeTokensToRoot(THEME_TEST_CASES.DARK_DARK, root, "native");
    expect(root.dataset.renderSurface).toBe(EXPECTED_TOKEN_VALUES.RENDER_SURFACE_MOCK);

    applyThemeTokensToRoot(THEME_TEST_CASES.LIGHT_LIGHT, root, "native");
    expect(root.dataset.renderSurface).toBe(EXPECTED_TOKEN_VALUES.RENDER_SURFACE_MOCK);

    delete root.dataset.forceMockSurface;
    applyThemeTokensToRoot(THEME_TEST_CASES.DARK_DARK, root, "native");
    expect(root.dataset.renderSurface).toBe(EXPECTED_TOKEN_VALUES.RENDER_SURFACE_NATIVE);
  });
});

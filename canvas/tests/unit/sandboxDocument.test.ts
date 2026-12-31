// 验证隔离沙箱 srcdoc 组装器输出的严苛 CSP、19 项 Liquid Glass 变量、工具类与受控 SDK 脚手架。
import { resolveLiquidGlassTokens } from "@design-system/themeTokens";
import { SANDBOX_CONSTANTS } from "@widgets/sandbox/constants";
import { assembleSandboxDocument, hasEmbeddedSandboxTitle } from "@widgets/sandbox/sandboxDocument";
import { resolveSandboxAccentInk } from "@widgets/sandbox/sandboxInteractiveStyles";
import { describe, expect, it } from "vitest";
import {
  ALL_LIQUID_GLASS_TOKEN_NAMES,
  SANDBOX_DOC_TEST_CONSTANTS,
  THEME_TEST_CASES,
} from "./constants";
import { CREATIVE_SANDBOX_DOC_TEST_CONSTANTS as SC } from "./creativeConstants";

describe("assembleSandboxDocument", () => {
  it("injects strict no-network CSP meta tag and theme data attributes", () => {
    const doc = assembleSandboxDocument({
      html: SANDBOX_DOC_TEST_CONSTANTS.SAMPLE_HTML,
      channelToken: SANDBOX_DOC_TEST_CONSTANTS.CHANNEL_TOKEN,
      theme: THEME_TEST_CASES.DARK_DARK,
    });

    expect(doc).toContain(
      `<meta http-equiv="Content-Security-Policy" content="${SANDBOX_CONSTANTS.STRICT_CSP}" />`,
    );
    for (const directive of SANDBOX_DOC_TEST_CONSTANTS.REQUIRED_CSP_DIRECTIVES) {
      expect(doc).toContain(directive);
    }
    expect(doc).toContain('data-appearance="dark"');
    expect(doc).toContain('data-wallpaper-tone="dark"');
    expect(doc).toContain('data-reduced-transparency="false"');
    expect(doc).toContain('data-reduced-motion="false"');
    expect(doc).toContain(`<body>${SANDBOX_DOC_TEST_CONSTANTS.SAMPLE_HTML}</body>`);
  });

  it("injects all 19 Liquid Glass CSS variables and required glass utility classes", () => {
    const theme = THEME_TEST_CASES.LIGHT_LIGHT;
    const expectedTokens = resolveLiquidGlassTokens(theme);
    const doc = assembleSandboxDocument({
      html: SANDBOX_DOC_TEST_CONSTANTS.SAMPLE_HTML,
      channelToken: SANDBOX_DOC_TEST_CONSTANTS.CHANNEL_TOKEN,
      theme,
    });

    for (const tokenName of ALL_LIQUID_GLASS_TOKEN_NAMES) {
      expect(doc).toContain(`${tokenName}: ${expectedTokens[tokenName]};`);
    }
    for (const selector of SANDBOX_DOC_TEST_CONSTANTS.REQUIRED_UTILITY_SELECTORS) {
      expect(doc).toContain(selector);
    }
    expect(doc).toContain('data-appearance="light"');
  });

  it("injects frozen SmartDesktop SDK with sd:theme listener and escapes script-closing state", () => {
    const doc = assembleSandboxDocument({
      html: SANDBOX_DOC_TEST_CONSTANTS.SAMPLE_HTML,
      channelToken: SANDBOX_DOC_TEST_CONSTANTS.CHANNEL_TOKEN,
      theme: THEME_TEST_CASES.DARK_REDUCED,
      initialState: { note: SANDBOX_DOC_TEST_CONSTANTS.INJECTION_STATE_VALUE },
    });

    for (const marker of SANDBOX_DOC_TEST_CONSTANTS.REQUIRED_SDK_MARKERS) {
      expect(doc).toContain(marker);
    }
    expect(doc).toContain(SANDBOX_DOC_TEST_CONSTANTS.CHANNEL_TOKEN);
    expect(doc).toContain(SANDBOX_DOC_TEST_CONSTANTS.ESCAPED_SCRIPT_TAG_SUBSTRING);
    expect(doc).not.toContain(SANDBOX_DOC_TEST_CONSTANTS.INJECTION_STATE_VALUE);
    expect(doc).toContain('data-reduced-transparency="true"');
    expect(doc).toContain('data-reduced-motion="true"');
  });

  it("injects all 11 Liquid Glass interactive primitives with backdrop-filter:none, accent ink switching, and health probe", () => {
    expect(resolveSandboxAccentInk(SC.DARK_ACCENT_HEX)).toBe(SC.EXPECTED_DARK_ACCENT_INK);
    expect(resolveSandboxAccentInk(SC.LIGHT_ACCENT_HEX)).toBe(SC.EXPECTED_LIGHT_ACCENT_INK);
    expect(resolveSandboxAccentInk(SC.INVALID_ACCENT_HEX)).toBe(SC.EXPECTED_LIGHT_ACCENT_INK);

    const darkDoc = assembleSandboxDocument({
      html: SANDBOX_DOC_TEST_CONSTANTS.SAMPLE_HTML,
      channelToken: SANDBOX_DOC_TEST_CONSTANTS.CHANNEL_TOKEN,
      theme: THEME_TEST_CASES.DARK_DARK,
    });
    const lightDoc = assembleSandboxDocument({
      html: SANDBOX_DOC_TEST_CONSTANTS.SAMPLE_HTML,
      channelToken: SANDBOX_DOC_TEST_CONSTANTS.CHANNEL_TOKEN,
      theme: THEME_TEST_CASES.LIGHT_LIGHT,
    });

    expect(darkDoc).toContain(
      `${SANDBOX_CONSTANTS.ACCENT_INK_CSS_VAR}: ${SC.EXPECTED_DARK_ACCENT_INK};`,
    );
    expect(lightDoc).toContain(
      `${SANDBOX_CONSTANTS.ACCENT_INK_CSS_VAR}: ${SC.EXPECTED_LIGHT_ACCENT_INK};`,
    );
    expect(darkDoc).toContain(SC.THEME_INK_HOT_UPDATE_MARKER);
    expect(darkDoc).toContain(SC.HEALTH_MESSAGE_MARKER);
    expect(darkDoc).toContain(SC.ERROR_LISTENER_MARKER);
    expect(darkDoc).toContain(SC.REJECTION_LISTENER_MARKER);

    const zeroBlurRulePrefix = `${SC.INTERACTIVE_PRIMITIVE_CLASSES.join(", ")} { ${SC.ZERO_BACKDROP_RULE_FRAGMENT} }`;
    expect(darkDoc).toContain(zeroBlurRulePrefix);
    for (const selector of SC.INTERACTIVE_PRIMITIVE_CLASSES) {
      expect(darkDoc).toContain(`${selector} {`);
    }
  });

  it("injects anti-overflow typography resets, zero-blur layout helpers, and widget-root plus body overflow probe", () => {
    const doc = assembleSandboxDocument({
      html: SANDBOX_DOC_TEST_CONSTANTS.SAMPLE_HTML,
      channelToken: SANDBOX_DOC_TEST_CONSTANTS.CHANNEL_TOKEN,
      theme: THEME_TEST_CASES.DARK_DARK,
    });

    expect(doc).toContain(SC.TYPOGRAPHY_MARGIN_RESET_RULE);
    expect(doc).toContain(SC.LIST_PADDING_RESET_RULE);

    const widgetRootMatch = SC.WIDGET_ROOT_RULE_PATTERN.exec(doc);
    const scrollMatch = SC.SCROLL_AREA_RULE_PATTERN.exec(doc);
    expect(widgetRootMatch?.[0]).toContain(SC.ZERO_BACKDROP_RULE_FRAGMENT);
    expect(scrollMatch?.[0]).toContain(SC.ZERO_BACKDROP_RULE_FRAGMENT);

    expect(doc).toContain(SC.HEALTH_PROBE_ROOT_CFG_MARKER);
    expect(doc).toContain(SC.HEALTH_PROBE_OVERFLOW_FN_MARKER);
    expect(doc).toContain(SC.HEALTH_PROBE_ROOT_QUERY_MARKER);
    expect(doc).toContain(SC.HEALTH_PROBE_OVERFLOW_EXPR_MARKER);
  });
});

describe("hasEmbeddedSandboxTitle", () => {
  it("detects h1-h3, header, semantic title classes, and visible title text", () => {
    const title = SANDBOX_DOC_TEST_CONSTANTS.TITLE_SAMPLE_FULL;
    expect(hasEmbeddedSandboxTitle(SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_H1, title)).toBe(true);
    expect(hasEmbeddedSandboxTitle(SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_H2, title)).toBe(true);
    expect(hasEmbeddedSandboxTitle(SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_H3, title)).toBe(true);
    expect(hasEmbeddedSandboxTitle(SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_HEADER, title)).toBe(true);
    expect(
      hasEmbeddedSandboxTitle(SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_SANDBOX_CLASS, title),
    ).toBe(true);
    expect(hasEmbeddedSandboxTitle(SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_WIDGET_CLASS, title)).toBe(
      true,
    );
    expect(hasEmbeddedSandboxTitle(SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_VISIBLE_TEXT, title)).toBe(
      true,
    );
    expect(
      hasEmbeddedSandboxTitle(
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_VISIBLE_TEXT,
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_SAMPLE_WITH_SUFFIX,
      ),
    ).toBe(true);
  });

  it("ignores matches inside script/style tags and returns false for pure metric cards", () => {
    const title = SANDBOX_DOC_TEST_CONSTANTS.TITLE_SAMPLE_FULL;
    expect(
      hasEmbeddedSandboxTitle(SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_SCRIPT_STYLE_ONLY, title),
    ).toBe(false);
    expect(hasEmbeddedSandboxTitle(SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_PURE_METRIC, title)).toBe(
      false,
    );
    expect(
      hasEmbeddedSandboxTitle(
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_PURE_METRIC,
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_SAMPLE_SHORT,
      ),
    ).toBe(false);
  });

  it("ignores HTML comments, short ASCII prefixes, substring word collisions, and tail-only mentions", () => {
    expect(
      hasEmbeddedSandboxTitle(
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_COMMENT_HEADING,
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_SAMPLE_FULL,
      ),
    ).toBe(false);
    expect(
      hasEmbeddedSandboxTitle(
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_BODY_DAILY,
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_SAMPLE_SHORT_ASCII_PREFIX,
      ),
    ).toBe(false);
    expect(
      hasEmbeddedSandboxTitle(
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_BODY_MAIN,
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_SAMPLE_SHORT_ASCII_PREFIX,
      ),
    ).toBe(false);
    expect(
      hasEmbeddedSandboxTitle(
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_BODY_REMAINING,
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_SAMPLE_ASCII_BOUNDARY,
      ),
    ).toBe(false);
    expect(
      hasEmbeddedSandboxTitle(
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_BODY_MAIN_WORD,
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_SAMPLE_ASCII_BOUNDARY,
      ),
    ).toBe(true);
    expect(
      hasEmbeddedSandboxTitle(
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_HTML_TAIL_ONLY,
        SANDBOX_DOC_TEST_CONSTANTS.TITLE_SAMPLE_FULL,
      ),
    ).toBe(false);
  });
});

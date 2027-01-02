// 验证 SEC-H6 边界校验加固（能力清单、组件实例与空结果对象）及 surfaceOpacity 预设透明缩放与 WCAG 下限。
import { BRIDGE_CONSTANTS, BRIDGE_METHODS, validateMethodResult } from "@bridge/index";
import { isWidgetCapabilities, isWidgetInstance } from "@bridge/snapshotValidators";
import {
  PRESET_SURFACE_FILLS,
  SUBTLE_SAFE_MIN_ALPHA,
  SURFACE_OPACITY_CONSTANTS,
} from "@design-system/constants";
import { resolveWidgetAppearance } from "@design-system/widgetAppearance";
import { describe, expect, it } from "vitest";
import { SECURITY_HARDENING_TEST_CONSTANTS as C } from "./securityHardeningConstants";

/** 构造用于校验边界拒绝分支的标准 Schema 小组件实例对象。 */
function makeSchemaWidget(overrides?: Record<string, unknown>): Record<string, unknown> {
  return {
    id: "w-sec-schema",
    title: "项目舱",
    renderMode: "schema",
    source: "auto",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid: { x: 0, y: 0, w: 4, h: 2 },
    priorityScore: 0.75,
    userPrompt: null,
    capabilities: {
      subscriptions: ["projects.recent"],
      actions: ["open_project_editor"],
      storage: false,
    },
    state: {},
    version: 1,
    createdAt: C.SAMPLE_TS,
    updatedAt: C.SAMPLE_TS,
    lastInteractedAt: C.SAMPLE_TS,
    spec: {
      schemaVersion: 1,
      template: "project_pods",
      config: { maxItems: 3 },
    },
    ...overrides,
  };
}

/** 构造用于校验边界拒绝分支的标准 Blocks Schema 小组件实例对象。 */
function makeBlocksSchemaWidget(overrides?: Record<string, unknown>): Record<string, unknown> {
  return makeSchemaWidget({
    id: "w-sec-blocks",
    spec: {
      schemaVersion: 1,
      template: "blocks",
      root: { type: "stack", direction: "vertical", children: [] },
    },
    ...overrides,
  });
}

/** 从 CSS rgba 填充值中解析不透明度数值。 */
function extractRgbaAlpha(fill: string | undefined): number {
  const match = fill?.match(C.RGBA_ALPHA_REGEX);
  return match?.[1] === undefined ? Number.NaN : Number(match[1]);
}

/** 从 tinted_frost 的 color-mix 填充值中解析主色混合百分比。 */
function extractTintedFrostPct(fill: string | undefined): number {
  const match = fill?.match(C.TINT_PCT_REGEX);
  return match?.[1] === undefined ? Number.NaN : Number(match[1]);
}

describe("SEC-H6 bridge validator hardening", () => {
  it("enforces strict keys, uniqueness and allowed enums in isWidgetCapabilities", () => {
    expect(
      isWidgetCapabilities({
        subscriptions: ["system.time", "projects.recent"],
        actions: ["copy_text"],
        storage: true,
        pluginSubscriptions: ["plugin.gpu-thermal.metrics"],
        pluginCommands: ["refresh"],
      }),
    ).toBe(true);
    expect(isWidgetCapabilities(null)).toBe(false);
    expect(
      isWidgetCapabilities({
        subscriptions: ["system.time"],
        actions: [],
        storage: false,
        extraKey: true,
      }),
    ).toBe(false);
    expect(isWidgetCapabilities({ actions: [], storage: false })).toBe(false);
    expect(
      isWidgetCapabilities({
        subscriptions: ["bad.topic"],
        actions: [],
        storage: false,
      }),
    ).toBe(false);
    expect(
      isWidgetCapabilities({
        subscriptions: ["system.time", "system.time"],
        actions: [],
        storage: false,
      }),
    ).toBe(false);
    expect(
      isWidgetCapabilities({
        subscriptions: [],
        actions: ["exec_shell"],
        storage: false,
      }),
    ).toBe(false);
    expect(
      isWidgetCapabilities({
        subscriptions: [],
        actions: ["copy_text", "copy_text"],
        storage: false,
      }),
    ).toBe(false);
    expect(isWidgetCapabilities({ subscriptions: [], actions: [], storage: "yes" })).toBe(false);
    expect(isWidgetCapabilities({ subscriptions: [], actions: [] })).toBe(false);
  });

  it("rejects malformed widget fields, userPrompt, timestamps and SchemaSpec shapes", () => {
    expect(isWidgetInstance(makeSchemaWidget())).toBe(true);
    expect(isWidgetInstance(makeBlocksSchemaWidget())).toBe(true);
    expect(isWidgetInstance(makeSchemaWidget({ userPrompt: "显示最近项目" }))).toBe(true);

    const overlongPrompt = "x".repeat(BRIDGE_CONSTANTS.MAX_PROMPT_LENGTH + 1);
    const invalidCases: Array<Record<string, unknown>> = [
      makeSchemaWidget({
        capabilities: {
          subscriptions: "system.time",
          actions: [],
          storage: false,
        },
      }),
      makeSchemaWidget({
        capabilities: { subscriptions: [], actions: ["bad"], storage: false },
      }),
      makeSchemaWidget({
        capabilities: { subscriptions: [], actions: [], storage: 1 },
      }),
      makeSchemaWidget({ source: "remote_plugin" }),
      makeSchemaWidget({ status: "deleted" }),
      makeSchemaWidget({ sizeHint: "XXL" }),
      makeSchemaWidget({ priorityScore: 1.5 }),
      makeSchemaWidget({ userPrompt: undefined }),
      makeSchemaWidget({ userPrompt: 42 }),
      makeSchemaWidget({ userPrompt: overlongPrompt }),
      makeSchemaWidget({ createdAt: -1 }),
      makeSchemaWidget({ updatedAt: 1.5 }),
      makeSchemaWidget({ lastInteractedAt: "now" }),
      makeSchemaWidget({ version: 0 }),
      makeSchemaWidget({
        spec: { schemaVersion: 2, template: "project_pods", config: {} },
      }),
      makeSchemaWidget({
        spec: { schemaVersion: 1, template: "unknown_tpl", config: {} },
      }),
      makeSchemaWidget({
        spec: { schemaVersion: 1, template: "project_pods", config: null },
      }),
      makeSchemaWidget({
        spec: { schemaVersion: 1, template: "blocks", config: {} },
      }),
      makeSchemaWidget({
        sandbox: {
          bundleVersion: 1,
          html: "<div/>",
          cspProfile: "strict_no_network",
          auditedAt: C.SAMPLE_TS,
          contentHash: C.VALID_SHA256,
        },
      }),
    ];

    for (const candidate of invalidCases) {
      expect(isWidgetInstance(candidate)).toBe(false);
    }
  });

  it("rejects non-empty objects for empty-object RPC results", () => {
    const emptyMethods = [
      BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS,
      BRIDGE_METHODS.CANVAS_ENTER_HUD,
      BRIDGE_METHODS.CANVAS_DISMISS_HUD,
      BRIDGE_METHODS.CANVAS_CLEAR_PLANNER_STATUS,
    ] as const;

    for (const method of emptyMethods) {
      expect(validateMethodResult(method, {})).toEqual({});
      expect(validateMethodResult(method, { extra: 1 })).toBeNull();
      expect(validateMethodResult(method, [])).toBeNull();
      expect(validateMethodResult(method, null)).toBeNull();
    }
  });
});

describe("surfaceOpacity scaling and WCAG floor guardrails", () => {
  it("omits --sd-card-surface-fill for undefined, neutral 1, and reducedTransparency", () => {
    const neutralCases = [
      { appearance: undefined, theme: C.DARK_DARK_THEME },
      {
        appearance: {
          preset: "liquid_glass" as const,
          surfaceOpacity: C.OPACITY_NEUTRAL,
        },
        theme: C.DARK_DARK_THEME,
      },
      {
        appearance: {
          preset: "aurora_mesh" as const,
          surfaceOpacity: C.OPACITY_LOW,
        },
        theme: C.DARK_REDUCED_THEME,
      },
      {
        appearance: {
          preset: "tinted_frost" as const,
          surfaceOpacity: C.OPACITY_HIGH,
        },
        theme: C.DARK_REDUCED_THEME,
      },
    ];

    for (const entry of neutralCases) {
      const resolved = resolveWidgetAppearance({
        appearance: entry.appearance,
        theme: entry.theme,
        templateDefaultTint: null,
        templateDefaultAccent: null,
        isDragging: false,
      });
      expect(resolved.cardCssVars[SURFACE_OPACITY_CONSTANTS.CSS_VAR_FILL]).toBeUndefined();
    }
  });

  it("scales surface fill alpha across all 7 presets at 0.6 and 1.4 with WCAG floors", () => {
    for (const preset of C.ALL_PRESETS) {
      const low = resolveWidgetAppearance({
        appearance: { preset, surfaceOpacity: C.OPACITY_LOW },
        theme: C.DARK_DARK_THEME,
        templateDefaultTint: null,
        templateDefaultAccent: null,
        isDragging: false,
      });
      const high = resolveWidgetAppearance({
        appearance: { preset, surfaceOpacity: C.OPACITY_HIGH },
        theme: C.DARK_DARK_THEME,
        templateDefaultTint: null,
        templateDefaultAccent: null,
        isDragging: false,
      });
      const lowFill = low.cardCssVars[SURFACE_OPACITY_CONSTANTS.CSS_VAR_FILL];
      const highFill = high.cardCssVars[SURFACE_OPACITY_CONSTANTS.CSS_VAR_FILL];
      expect(low.cardCssVars[SURFACE_OPACITY_CONSTANTS.CSS_VAR_OPACITY]).toBe(
        String(C.OPACITY_LOW),
      );
      expect(high.cardCssVars[SURFACE_OPACITY_CONSTANTS.CSS_VAR_OPACITY]).toBe(
        String(C.OPACITY_HIGH),
      );
      expect(extractRgbaAlpha(lowFill)).toBeLessThan(extractRgbaAlpha(highFill));
      if (preset === "tinted_frost") {
        expect(extractTintedFrostPct(lowFill)).toBe(
          PRESET_SURFACE_FILLS.tinted_frost.dark.minTintPct,
        );
        expect(extractTintedFrostPct(highFill)).toBe(
          PRESET_SURFACE_FILLS.tinted_frost.dark.maxTintPct,
        );
      }
    }

    const darkOnLightWall = resolveWidgetAppearance({
      appearance: {
        preset: "liquid_glass",
        surfaceOpacity: C.OPACITY_BELOW_MIN,
      },
      theme: C.DARK_LIGHT_THEME,
      templateDefaultTint: null,
      templateDefaultAccent: null,
      isDragging: false,
    });
    expect(darkOnLightWall.surfaceOpacity).toBe(SURFACE_OPACITY_CONSTANTS.MIN_MULTIPLIER);
    expect(
      extractRgbaAlpha(darkOnLightWall.cardCssVars[SURFACE_OPACITY_CONSTANTS.CSS_VAR_FILL]),
    ).toBeGreaterThanOrEqual(SUBTLE_SAFE_MIN_ALPHA.dark.light);

    const lightOnDarkWall = resolveWidgetAppearance({
      appearance: { preset: "frosted_photo", surfaceOpacity: C.OPACITY_LOW },
      theme: C.LIGHT_DARK_THEME,
      templateDefaultTint: null,
      templateDefaultAccent: null,
      isDragging: false,
    });
    expect(
      extractRgbaAlpha(lightOnDarkWall.cardCssVars[SURFACE_OPACITY_CONSTANTS.CSS_VAR_FILL]),
    ).toBeGreaterThanOrEqual(SUBTLE_SAFE_MIN_ALPHA.light.dark);

    const lightClampedHigh = resolveWidgetAppearance({
      appearance: { preset: "warm_paper", surfaceOpacity: C.OPACITY_ABOVE_MAX },
      theme: C.LIGHT_LIGHT_THEME,
      templateDefaultTint: null,
      templateDefaultAccent: null,
      isDragging: false,
    });
    expect(lightClampedHigh.surfaceOpacity).toBe(SURFACE_OPACITY_CONSTANTS.MAX_MULTIPLIER);
    expect(
      extractRgbaAlpha(lightClampedHigh.cardCssVars[SURFACE_OPACITY_CONSTANTS.CSS_VAR_FILL]),
    ).toBeLessThanOrEqual(PRESET_SURFACE_FILLS.warm_paper.light.maxAlpha);
  });
});

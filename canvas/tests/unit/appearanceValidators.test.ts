// 验证 WidgetAppearance 与外观背景图 RPC 在画布入站单一信任边界的正负例校验准确性。
import {
  isWidgetAppearance,
  isWidgetBackdropConfig,
  isWidgetBackdropImageConfig,
  isWidgetBackdropMeshConfig,
  isWidgetDecorationsConfig,
} from "@bridge/appearanceValidators";
import { WIDGET_STYLE_PRESETS } from "@bridge/constants";
import { BRIDGE_METHODS, validateMethodResult } from "@bridge/index";
import type { StateSnapshot } from "@bridge/types";
import { describe, expect, it } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import {
  APPEARANCE_VALIDATOR_TEST_CONSTANTS as C,
  makeValidFrostedAppearance,
} from "./appearanceConstants";

/** 克隆共享桌面权威快照夹具用于外观 RPC 响应校验。 */
function cloneFixtureSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

describe("appearanceValidators trust-boundary checks", () => {
  it("accepts all 7 valid presets, full frosted_photo backdrop, aurora_mesh, and solid configs", () => {
    expect(WIDGET_STYLE_PRESETS).toHaveLength(C.EXPECTED_PRESET_COUNT);
    for (const preset of WIDGET_STYLE_PRESETS) {
      expect(isWidgetAppearance({ preset })).toBe(true);
    }
    expect(isWidgetAppearance(makeValidFrostedAppearance())).toBe(true);
    expect(
      isWidgetAppearance({
        preset: "aurora_mesh",
        backdrop: {
          kind: "mesh",
          mesh: {
            colors: [...C.SAMPLE_MESH_COLORS],
            angleDeg: C.VALID_MESH_ANGLE_DEG,
            intensity: C.VALID_MESH_INTENSITY,
          },
        },
        accentOverride: null,
      }),
    ).toBe(true);
    expect(isWidgetBackdropConfig({ kind: "solid", solidColor: C.SAMPLE_SOLID_HEX })).toBe(true);
    expect(isWidgetDecorationsConfig({ showEyebrow: false, grainOverlay: true })).toBe(true);
  });

  it("rejects out-of-bounds scrimOpacityFloor, blurRadiusPx, opacity, focalPoint, and prompt", () => {
    const baseImage = makeValidFrostedAppearance().backdrop?.image;
    expect(baseImage).toBeDefined();
    if (baseImage === undefined) {
      return;
    }
    const invalidImages: unknown[] = [
      null,
      { ...baseImage, scrimOpacityFloor: C.INVALID_SCRIM_FLOOR_LOW },
      { ...baseImage, scrimOpacityFloor: C.INVALID_SCRIM_FLOOR_HIGH },
      { ...baseImage, blurRadiusPx: C.INVALID_BLUR_OVER_MAX },
      { ...baseImage, blurRadiusPx: C.INVALID_BLUR_NEGATIVE },
      { ...baseImage, opacity: C.INVALID_OPACITY_LOW },
      { ...baseImage, opacity: C.INVALID_OPACITY_HIGH },
      { ...baseImage, focalPoint: { x: C.INVALID_FOCAL_OVER, y: 50 } },
      { ...baseImage, dominantColor: C.INVALID_HEX },
      { ...baseImage, assetRef: "" },
      { ...baseImage, assetRef: "a".repeat(C.OVERLONG_ASSET_REF_LEN) },
      { ...baseImage, prompt: "p".repeat(C.OVERLONG_PROMPT_LEN) },
      { ...baseImage, unexpectedField: true },
    ];
    for (const candidate of invalidImages) {
      expect(isWidgetBackdropImageConfig(candidate)).toBe(false);
    }
  });

  it("rejects invalid mesh colors, presets, hex colors, surfaceOpacity, and extra fields", () => {
    expect(isWidgetBackdropMeshConfig({ colors: [...C.INVALID_MESH_TOO_FEW] })).toBe(false);
    expect(isWidgetBackdropMeshConfig({ colors: [...C.INVALID_MESH_TOO_MANY] })).toBe(false);
    expect(
      isWidgetBackdropMeshConfig({
        colors: [C.SAMPLE_ACCENT_HEX, C.INVALID_HEX],
      }),
    ).toBe(false);
    expect(isWidgetBackdropMeshConfig({ angleDeg: 361 })).toBe(false);
    expect(
      isWidgetBackdropMeshConfig({
        colors: [...C.SAMPLE_MESH_COLORS],
        extra: 1,
      }),
    ).toBe(false);

    const invalidAppearances: unknown[] = [
      null,
      [],
      { preset: C.INVALID_PRESET },
      { accentOverride: C.INVALID_HEX },
      { surfaceOpacity: C.INVALID_SURFACE_LOW },
      { surfaceOpacity: C.INVALID_SURFACE_HIGH },
      { decorations: { showEyebrow: "yes" } },
      { ...makeValidFrostedAppearance(), unexpectedField: true },
    ];
    for (const candidate of invalidAppearances) {
      expect(isWidgetAppearance(candidate)).toBe(false);
    }
  });

  it("validates widget.updateAppearance and widget.pickBackdropAsset RPC results", () => {
    const snapshot = cloneFixtureSnapshot();
    const firstWidget = snapshot.widgets[0];
    expect(firstWidget).toBeDefined();
    if (firstWidget === undefined) {
      return;
    }
    const styledWidget = {
      ...firstWidget,
      appearance: makeValidFrostedAppearance(),
    };
    const styledSnapshot: StateSnapshot = {
      ...snapshot,
      widgets: [styledWidget, ...snapshot.widgets.slice(1)],
    };
    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE, {
        widget: styledWidget,
        snapshot: styledSnapshot,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_UPDATE_APPEARANCE, {
        widget: styledWidget,
        snapshot: styledSnapshot,
        extra: true,
      }),
    ).toBeNull();

    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET, {
        cancelled: true,
      }),
    ).toEqual({ cancelled: true });
    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET, {
        cancelled: false,
        assetRef: C.SAMPLE_ASSET_REF,
        dominantColor: C.SAMPLE_DOMINANT_HEX,
        avgLuminance: C.VALID_AVG_LUMINANCE,
        p90Luminance: C.VALID_P90_LUMINANCE,
        widget: styledWidget,
        snapshot: styledSnapshot,
      }),
    ).not.toBeNull();
    expect(
      validateMethodResult(BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET, {
        cancelled: false,
        dominantColor: C.INVALID_HEX,
      }),
    ).toBeNull();
  });
});

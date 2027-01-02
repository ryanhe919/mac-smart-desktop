// 覆盖 GlassInset、GlassSurface、builtinBackdrops、MockPreviewBar、visualPreset 与 main 入口分支。
import { MOCK_THEME_DEFAULTS } from "@bridge/constants";
import type { MockBridgeControls, ThemeState } from "@bridge/types";
import { GlassInset } from "@design-system/GlassInset";
import { GlassSurface, type PointerTiltPayload } from "@design-system/GlassSurface";
import {
  BUILTIN_BACKDROPS,
  buildAuroraMeshCss,
  clampAppearanceNumber,
  computeDeterministicScrimAlphaMin,
  findBuiltinBackdrop,
  resolveBackdropAssetUrl,
  resolveScrimAlpha,
} from "@design-system/builtinBackdrops";
import { POINTER_SPECULAR_CONSTANTS } from "@design-system/constants";
import { act, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { MockPreviewBar } from "../../src/MockPreviewBar";
import {
  APPEARANCE_LABELS,
  CANVAS_CONSTANTS,
  WALLPAPER_TONE_LABELS,
  WINDOW_MODE_LABELS,
} from "../../src/constants";
import { resolveMockVisualPreset } from "../../src/visualPreset";

const DARK_THEME: ThemeState = {
  appearance: "dark",
  accentColor: "#80BEFF",
  wallpaperTone: "dark",
  wallpaperLuminance: 0.22,
  reducedTransparency: false,
  reducedMotion: false,
}; // 标准暗色主题测试夹具

const LIGHT_THEME: ThemeState = {
  appearance: "light",
  accentColor: "#005BC6",
  wallpaperTone: "light",
  wallpaperLuminance: 0.82,
  reducedTransparency: true,
  reducedMotion: true,
}; // 亮色且开启双无障碍降级主题夹具

/** 构造模拟的 MockBridgeControls 间谍控制对象。 */
function createSpyControls(): MockBridgeControls {
  return {
    setTheme: vi.fn((patch) => ({ ...DARK_THEME, ...patch })),
    setWindowMode: vi.fn((mode) => mode),
    emitCanvasCommand: vi.fn(),
    getLastHitRegions: vi.fn(() => ({ regions: [], isDragging: false })),
    getLastAction: vi.fn(() => null),
    getExecutedActions: vi.fn(() => []),
    pushEvent: vi.fn(),
  };
}

describe("design-system/GlassInset and GlassSurface complete rendering and pointer specular", () => {
  afterEach(() => {
    vi.useRealTimers();
    vi.restoreAllMocks();
    delete document.documentElement.dataset.reducedMotion;
    delete document.documentElement.dataset.reducedTransparency;
  });

  it("renders GlassInset with default, interactive and custom props", () => {
    const { container, rerender } = render(<GlassInset>inner-content</GlassInset>);
    const div = container.firstElementChild;
    expect(div?.className).toContain("sd-glass-inset");
    expect(div?.className).not.toContain("sd-glass-inset--interactive");

    rerender(
      <GlassInset interactive={true} className="custom-inset" style={{ opacity: 0.9 }}>
        updated-content
      </GlassInset>,
    );
    expect(container.firstElementChild?.className).toContain("sd-glass-inset--interactive");
    expect(container.firstElementChild?.className).toContain("custom-inset");
  });

  it("tracks pointer specular via rAF, fades out after 240ms and handles externalPointer relay", () => {
    vi.useFakeTimers();
    const rafCallbacks: FrameRequestCallback[] = [];
    vi.spyOn(window, "requestAnimationFrame").mockImplementation((cb) => {
      rafCallbacks.push(cb);
      return rafCallbacks.length;
    });
    vi.spyOn(window, "cancelAnimationFrame").mockImplementation(() => undefined);

    const tilts: PointerTiltPayload[] = [];
    const { container, rerender } = render(
      <GlassSurface
        tier="regular"
        tintColor="#112233"
        accentColor="#445566"
        hitRegion={true}
        hitId="card-1"
        cornerRadius={22}
        glassStyle="regular"
        widgetPreset="frosted_photo"
        cardInk="light"
        hasBackdrop={true}
        density="compact"
        borderStyle="glow"
        backdropNode={<div data-testid="backdrop-node" />}
        onPointerTilt={(payload) => tilts.push(payload)}
      >
        <span>surface-body</span>
      </GlassSurface>,
    );

    const section = container.querySelector("section") as HTMLElement;
    expect(section.dataset.glassTier).toBe("regular");
    expect(section.dataset.tinted).toBe("true");
    expect(section.dataset.hitId).toBe("card-1");
    expect(section.style.getPropertyValue("--sd-widget-tint")).toBe("#112233");
    expect(section.style.getPropertyValue("--sd-widget-accent")).toBe("#445566");

    vi.spyOn(section, "getBoundingClientRect").mockReturnValue({
      left: 10,
      top: 20,
      width: 200,
      height: 100,
      right: 210,
      bottom: 120,
      x: 10,
      y: 20,
      toJSON: () => ({}),
    });

    fireEvent.pointerMove(section, { clientX: 110, clientY: 70 });
    expect(rafCallbacks).toHaveLength(1);
    act(() => {
      rafCallbacks[0]?.(16);
    });
    expect(section.getAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR)).toBe("true");
    expect(tilts[tilts.length - 1]).toEqual({ active: true, ratioX: 0.5, ratioY: 0.5 });

    fireEvent.pointerLeave(section);
    expect(section.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_OPACITY_VAR)).toBe("0");
    act(() => {
      vi.advanceTimersByTime(POINTER_SPECULAR_CONSTANTS.FADE_OUT_MS + 10);
    });
    expect(section.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_LAST_X_VAR)).toBe("");

    rerender(
      <GlassSurface
        tier="subtle"
        hitRegion={false}
        externalPointer={{ active: true, rx: 40, ry: 50, ratioX: 0.25, ratioY: 0.75 }}
        onPointerTilt={(payload) => tilts.push(payload)}
      >
        <span>external-active</span>
      </GlassSurface>,
    );
    expect(section.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR)).toBe("40px");
    expect(tilts[tilts.length - 1]).toEqual({ active: true, ratioX: 0.25, ratioY: 0.75 });

    rerender(
      <GlassSurface
        tier="subtle"
        hitRegion={false}
        externalPointer={{ active: false }}
        onPointerTilt={(payload) => tilts.push(payload)}
      >
        <span>external-inactive</span>
      </GlassSurface>,
    );
    expect(tilts[tilts.length - 1]).toEqual({ active: false, ratioX: 0.5, ratioY: 0.5 });
  });

  it("suppresses pointer specular under reducedMotion, matchMedia, dragging rAF and disabled prop", () => {
    vi.useFakeTimers();
    const rafCallbacks: FrameRequestCallback[] = [];
    vi.spyOn(window, "requestAnimationFrame").mockImplementation((cb) => {
      rafCallbacks.push(cb);
      return rafCallbacks.length;
    });
    vi.spyOn(window, "cancelAnimationFrame").mockImplementation(() => undefined);

    const tilts: PointerTiltPayload[] = [];
    document.documentElement.dataset.reducedMotion = "true";
    const { container, rerender, unmount } = render(
      <GlassSurface onPointerTilt={(payload) => tilts.push(payload)}>
        <span>suppressed</span>
      </GlassSurface>,
    );
    const section = container.querySelector("section") as HTMLElement;
    fireEvent.pointerMove(section, { clientX: 50, clientY: 50 });
    expect(section.getAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR)).toBeNull();
    expect(tilts[tilts.length - 1]).toEqual({ active: false, ratioX: 0.5, ratioY: 0.5 });

    delete document.documentElement.dataset.reducedMotion;
    Object.defineProperty(window, "matchMedia", {
      configurable: true,
      writable: true,
      value: vi.fn(() => ({ matches: true })),
    });
    fireEvent.pointerMove(section, { clientX: 55, clientY: 55 });
    expect(section.getAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR)).toBeNull();

    Object.defineProperty(window, "matchMedia", {
      configurable: true,
      writable: true,
      value: vi.fn(() => ({ matches: false })),
    });
    fireEvent.pointerMove(section, { clientX: 55, clientY: 55 });
    section.classList.add(POINTER_SPECULAR_CONSTANTS.DRAGGING_CLASS_NAME);
    act(() => {
      rafCallbacks[rafCallbacks.length - 1]?.(16);
    });
    expect(section.getAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR)).toBeNull();
    section.classList.remove(POINTER_SPECULAR_CONSTANTS.DRAGGING_CLASS_NAME);

    rerender(
      <GlassSurface
        cursorSpecularDisabled={true}
        externalPointer={{ active: true, rx: 10, ry: 10 }}
        onPointerTilt={(payload) => tilts.push(payload)}
      >
        <span>disabled</span>
      </GlassSurface>,
    );
    fireEvent.pointerMove(section, { clientX: 60, clientY: 60 });
    expect(section.getAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR)).toBeNull();
    unmount();
  });
});

describe("design-system/builtinBackdrops URL resolution, scrim alpha and aurora mesh", () => {
  it("resolves builtin, inline data/blob and native scheme backdrop asset URLs", () => {
    expect(BUILTIN_BACKDROPS).toHaveLength(12);
    expect(findBuiltinBackdrop("kyoto_rain")?.label).toBe("京都雨夜");
    expect(findBuiltinBackdrop("unknown_id")).toBeUndefined();

    expect(resolveBackdropAssetUrl("builtin", "kyoto_rain")).toMatch(/^data:image\/svg\+xml,/);
    expect(resolveBackdropAssetUrl("builtin", "nonexistent")).toBe(BUILTIN_BACKDROPS[0]?.dataUri);
    expect(resolveBackdropAssetUrl("user_file", "sunset_silk")).toBe(
      findBuiltinBackdrop("sunset_silk")?.dataUri,
    );
    expect(resolveBackdropAssetUrl("user_file", "data:image/png;base64,abc")).toBe(
      "data:image/png;base64,abc",
    );
    expect(resolveBackdropAssetUrl("user_file", "blob:http://localhost/123")).toBe(
      "blob:http://localhost/123",
    );
    expect(resolveBackdropAssetUrl("user_file", "folder/my photo.jpg")).toBe(
      "smartdesktop://assets/folder%2Fmy%20photo.jpg",
    );
  });

  it("computes scrim alpha guardrails across strengths, luminance and ink modes", () => {
    expect(clampAppearanceNumber(-5, 0, 1)).toBe(0);
    expect(clampAppearanceNumber(5, 0, 1)).toBe(1);
    expect(computeDeterministicScrimAlphaMin(0.01)).toBeGreaterThan(0);
    expect(computeDeterministicScrimAlphaMin(0.95)).toBeGreaterThan(0.5);

    const autoLight = resolveScrimAlpha(0.3, "auto", 0.2, "light");
    expect(autoLight.guardrailActive).toBe(false);

    const lightLowP90 = resolveScrimAlpha(0.15, "light", 0.2, "light");
    expect(lightLowP90.alpha).toBeGreaterThanOrEqual(0.2);

    const lightHighP90 = resolveScrimAlpha(0.9, "light", 0.2, "light");
    expect(lightHighP90.guardrailActive).toBe(true);

    const medium = resolveScrimAlpha(0.5, "medium", 0.2, "light");
    const strong = resolveScrimAlpha(0.5, "strong", 0.2, "light");
    expect(strong.alpha).toBeGreaterThanOrEqual(medium.alpha);

    const darkInk = resolveScrimAlpha(0.4, "auto", 0.2, "dark");
    expect(darkInk.guardrailActive).toBe(true);
  });

  it("builds aurora mesh CSS for custom 3-color, 2-color, fallback dominant and default palettes", () => {
    const custom3 = buildAuroraMeshCss(
      {
        backdrop: {
          kind: "mesh",
          mesh: { colors: ["#112233", "#445566", "#778899"], intensity: 0.6, angleDeg: 45 },
        },
      },
      DARK_THEME,
      null,
    );
    expect(custom3).toContain("#778899");
    expect(custom3).toContain("45deg");

    const custom2 = buildAuroraMeshCss(
      { backdrop: { kind: "mesh", mesh: { colors: ["#112233", "#445566"] } } },
      LIGHT_THEME,
      null,
    );
    expect(custom2).toContain("#112233");

    const withFallback = buildAuroraMeshCss(null, DARK_THEME, "#AA1122");
    expect(withFallback).toContain("#AA1122");

    const defaultMesh = buildAuroraMeshCss(undefined, LIGHT_THEME, null);
    expect(defaultMesh).toContain("radial-gradient");
  });
});

describe("MockPreviewBar, visualPreset and main entry mount guards", () => {
  afterEach(() => {
    window.history.replaceState({}, "", "/");
    document.body.innerHTML = "";
    vi.restoreAllMocks();
    vi.resetModules();
  });

  it("triggers all MockPreviewBar toggle handlers across dark/light/vibrant and desktop/hud", () => {
    const controls = createSpyControls();
    const { rerender } = render(
      <MockPreviewBar theme={DARK_THEME} windowMode="desktop" controls={controls} />,
    );

    fireEvent.click(screen.getByText(APPEARANCE_LABELS.dark));
    expect(controls.setTheme).toHaveBeenCalledWith({
      appearance: "light",
      accentColor: MOCK_THEME_DEFAULTS.LIGHT_ACCENT_COLOR,
    });

    fireEvent.click(screen.getByText(WALLPAPER_TONE_LABELS.dark));
    expect(controls.setTheme).toHaveBeenCalledWith({
      wallpaperTone: "light",
      wallpaperLuminance: MOCK_THEME_DEFAULTS.LUMINANCE_LIGHT,
    });

    fireEvent.click(screen.getByText(CANVAS_CONSTANTS.REDUCED_TRANSPARENCY_LABEL));
    expect(controls.setTheme).toHaveBeenCalledWith({ reducedTransparency: true });

    fireEvent.click(screen.getByText(CANVAS_CONSTANTS.REDUCED_MOTION_LABEL));
    expect(controls.setTheme).toHaveBeenCalledWith({ reducedMotion: true });

    fireEvent.click(screen.getByText(WINDOW_MODE_LABELS.desktop));
    expect(controls.setWindowMode).toHaveBeenCalledWith("hud");

    rerender(<MockPreviewBar theme={LIGHT_THEME} windowMode="hud" controls={controls} />);
    fireEvent.click(screen.getByText(APPEARANCE_LABELS.light));
    expect(controls.setTheme).toHaveBeenCalledWith({
      appearance: "dark",
      accentColor: MOCK_THEME_DEFAULTS.DARK_ACCENT_COLOR,
    });
    fireEvent.click(screen.getByText(WALLPAPER_TONE_LABELS.light));
    expect(controls.setTheme).toHaveBeenCalledWith({
      wallpaperTone: "vibrant",
      wallpaperLuminance: MOCK_THEME_DEFAULTS.LUMINANCE_VIBRANT,
    });
    fireEvent.click(screen.getByText(WINDOW_MODE_LABELS.hud));
    expect(controls.setWindowMode).toHaveBeenCalledWith("desktop");

    rerender(
      <MockPreviewBar
        theme={{ ...DARK_THEME, wallpaperTone: "vibrant" }}
        windowMode="desktop"
        controls={controls}
      />,
    );
    fireEvent.click(screen.getByText(WALLPAPER_TONE_LABELS.vibrant));
    expect(controls.setTheme).toHaveBeenCalledWith({
      wallpaperTone: "dark",
      wallpaperLuminance: MOCK_THEME_DEFAULTS.LUMINANCE_DARK,
    });
  });

  it("resolves visualPreset only in mock mode with valid query parameter", () => {
    window.history.replaceState({}, "", "/?visualPreset=light-warm");
    expect(resolveMockVisualPreset("native")).toBeNull();
    expect(resolveMockVisualPreset("mock")?.id).toBe("light-warm");

    window.history.replaceState({}, "", "/?visualPreset=dark-reduced");
    expect(resolveMockVisualPreset("mock")?.id).toBe("dark-reduced");

    window.history.replaceState({}, "", "/?visualPreset=unknown-preset");
    expect(resolveMockVisualPreset("mock")).toBeNull();

    window.history.replaceState({}, "", "/");
    expect(resolveMockVisualPreset("mock")).toBeNull();
  });

  it("skips createRoot when #root is missing and mounts App when #root exists", async () => {
    const renderSpy = vi.fn();
    const createRootSpy = vi.fn(() => ({ render: renderSpy }));
    vi.doMock("react-dom/client", () => ({ createRoot: createRootSpy }));
    vi.doMock("../../src/App", () => ({ App: () => null }));

    document.body.innerHTML = "";
    await import("../../src/main");
    expect(createRootSpy).not.toHaveBeenCalled();

    vi.resetModules();
    vi.doMock("react-dom/client", () => ({ createRoot: createRootSpy }));
    vi.doMock("../../src/App", () => ({ App: () => null }));
    const rootDiv = document.createElement("div");
    rootDiv.id = CANVAS_CONSTANTS.ROOT_ELEMENT_ID;
    document.body.appendChild(rootDiv);

    await import("../../src/main");
    expect(createRootSpy).toHaveBeenCalledWith(rootDiv);
    expect(renderSpy).toHaveBeenCalledTimes(1);
  });
});

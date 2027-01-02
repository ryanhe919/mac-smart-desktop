// 覆盖 StyleStudioTabs 全部控件分支与 styleStudioPosition 防遮挡定位及尺寸变更响应测试。
import type { WidgetAppearance, WidgetStylePreset } from "@bridge/types";
import { BUILTIN_BACKDROPS } from "@design-system/builtinBackdrops";
import {
  StyleEffectsTab,
  StylePresetTab,
  applyPresetSelection,
} from "@features/style-studio/StyleStudioTabs";
import {
  BORDER_STYLE_OPTIONS,
  STYLE_STUDIO_CONSTANTS as C,
  CORNER_STYLE_OPTIONS,
  DENSITY_OPTIONS,
  STYLE_ACCENT_SWATCHES,
  STYLE_PRESET_CARDS,
} from "@features/style-studio/constants";
import {
  computeNonOccludingPosition,
  useStyleStudioPosition,
} from "@features/style-studio/styleStudioPosition";
import { act, cleanup, fireEvent, render, renderHook, screen } from "@testing-library/react";
import { useRef } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";

const DEFAULT_VIEWPORT_W = 1440; // 标准桌面测试视口宽度
const DEFAULT_VIEWPORT_H = 900; // 标准桌面测试视口高度
const NARROW_VIEWPORT_W = 360; // 极窄屏幕视口宽度
const NARROW_VIEWPORT_H = 380; // 极矮屏幕视口高度
const SAMPLE_POPOVER_H = 400; // 样式工坊弹窗测试高度
const TEST_WIDGET_ID = "widget-pos-target"; // 定位测试目标小组件标识
const CUSTOM_ACCENT_LOWER = "#0a84ff"; // 小写十六进制强调色以验证大小写无关匹配
const CUSTOM_MESH_COLOR_A = "#112233"; // 自定义极光网格测试主色
const CUSTOM_MESH_COLOR_B = "#445566"; // 自定义极光网格测试辅色
const NON_PHOTO_PRESETS: readonly WidgetStylePreset[] = [
  "liquid_glass",
  "tinted_frost",
  "editorial_mono",
  "warm_paper",
  "neon_telemetry",
]; // 切换后应清空背景图层的非图像非网格风格预设集合

/** 构造模拟的 DOMRect 几何矩形对象。 */
function makeRect(left: number, top: number, width: number, height: number): DOMRect {
  return {
    x: left,
    y: top,
    left,
    top,
    width,
    height,
    right: left + width,
    bottom: top + height,
    toJSON: () => ({}),
  };
}

/** 设置测试窗口视口宽高并返还原函数。 */
function setViewportSize(width: number, height: number): () => void {
  const prevW = window.innerWidth;
  const prevH = window.innerHeight;
  Object.defineProperty(window, "innerWidth", {
    configurable: true,
    value: width,
  });
  Object.defineProperty(window, "innerHeight", {
    configurable: true,
    value: height,
  });
  return () => {
    Object.defineProperty(window, "innerWidth", {
      configurable: true,
      value: prevW,
    });
    Object.defineProperty(window, "innerHeight", {
      configurable: true,
      value: prevH,
    });
  };
}

/** 构造带已有背景图像配置的测试外观对象。 */
function createExistingImageAppearance(): WidgetAppearance {
  return {
    preset: "frosted_photo",
    backdrop: {
      kind: "image",
      image: {
        source: "user_file",
        assetRef: "custom-ref",
        focalPoint: { x: 25, y: 75 },
        blurRadiusPx: 18,
        opacity: 0.72,
        scrimStrength: "medium",
        scrimOpacityFloor: 0.35,
        vignette: 0.4,
      },
    },
  };
}

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("StyleStudioTabs applyPresetSelection 与风格/微效页签全分支覆盖", () => {
  it("applyPresetSelection 对 frosted_photo 自动装配首张内置图并在已有图片时保留原图", () => {
    const fresh = applyPresetSelection({ preset: "liquid_glass" }, "frosted_photo");
    expect(fresh.preset).toBe("frosted_photo");
    expect(fresh.backdrop?.kind).toBe("image");
    expect(fresh.backdrop?.image?.source).toBe("builtin");
    expect(fresh.backdrop?.image?.assetRef).toBe(BUILTIN_BACKDROPS[0]?.id);

    const withExisting = applyPresetSelection(createExistingImageAppearance(), "frosted_photo");
    expect(withExisting.backdrop?.image?.assetRef).toBe("custom-ref");
    expect(withExisting.backdrop?.image?.blurRadiusPx).toBe(18);
  });

  it("applyPresetSelection 对 aurora_mesh 自动补齐默认网格并保留已有网格配置", () => {
    const fresh = applyPresetSelection({ preset: "liquid_glass" }, "aurora_mesh");
    expect(fresh.preset).toBe("aurora_mesh");
    expect(fresh.backdrop?.kind).toBe("mesh");
    expect((fresh.backdrop?.mesh?.colors ?? []).length).toBeGreaterThan(0);

    const customMesh: WidgetAppearance = {
      preset: "aurora_mesh",
      backdrop: {
        kind: "mesh",
        mesh: {
          colors: [CUSTOM_MESH_COLOR_A, CUSTOM_MESH_COLOR_B],
          angleDeg: 90,
          intensity: 0.8,
        },
      },
    };
    const preserved = applyPresetSelection(customMesh, "aurora_mesh");
    expect(preserved.backdrop?.mesh?.colors).toEqual([CUSTOM_MESH_COLOR_A, CUSTOM_MESH_COLOR_B]);
    expect(preserved.backdrop?.mesh?.angleDeg).toBe(90);
  });

  it("applyPresetSelection 切换至其余 5 套预设时清空背景为 none", () => {
    const starting = createExistingImageAppearance();
    for (const preset of NON_PHOTO_PRESETS) {
      const next = applyPresetSelection(starting, preset);
      expect(next.preset).toBe(preset);
      expect(next.backdrop).toEqual({ kind: "none" });
    }
  });

  it("StylePresetTab 覆盖默认缺省态、全部预设瓷砖、强调色大小写匹配、跟随系统、圆角与密度", () => {
    const onCommit = vi.fn<(next: WidgetAppearance) => void>();
    const { rerender } = render(<StylePresetTab appearance={{}} onCommitChange={onCommit} />);

    const systemBtn = screen.getByRole("button", {
      name: C.ACCENT_SYSTEM_LABEL,
    });
    expect(systemBtn.getAttribute("aria-pressed")).toBe("true");

    for (const card of STYLE_PRESET_CARDS) {
      const tile = document.querySelector<HTMLButtonElement>(`[data-preset-tile="${card.id}"]`);
      expect(tile).not.toBeNull();
      if (tile !== null) {
        fireEvent.click(tile);
      }
    }
    expect(onCommit).toHaveBeenCalledTimes(STYLE_PRESET_CARDS.length);

    rerender(
      <StylePresetTab
        appearance={{
          preset: "tinted_frost",
          accentOverride: CUSTOM_ACCENT_LOWER,
        }}
        onCommitChange={onCommit}
      />,
    );
    const firstSwatch = STYLE_ACCENT_SWATCHES[0];
    expect(firstSwatch).toBeDefined();
    if (firstSwatch !== undefined) {
      const swatchBtn = screen.getByRole("button", { name: firstSwatch.label });
      expect(swatchBtn.getAttribute("aria-pressed")).toBe("true");
      fireEvent.click(swatchBtn);
      expect(onCommit).toHaveBeenLastCalledWith(
        expect.objectContaining({ accentOverride: firstSwatch.hex }),
      );
    }

    fireEvent.click(screen.getByRole("button", { name: C.ACCENT_SYSTEM_LABEL }));
    expect(onCommit).toHaveBeenLastCalledWith(expect.objectContaining({ accentOverride: null }));

    for (const opt of CORNER_STYLE_OPTIONS) {
      fireEvent.click(screen.getByRole("button", { name: opt.label }));
      expect(onCommit).toHaveBeenLastCalledWith(
        expect.objectContaining({ cornerStyle: opt.value }),
      );
    }

    for (const opt of DENSITY_OPTIONS) {
      fireEvent.click(screen.getByRole("button", { name: opt.label }));
      expect(onCommit).toHaveBeenLastCalledWith(expect.objectContaining({ density: opt.value }));
    }
  });

  it("StyleEffectsTab 覆盖预设边框与顶部饰条默认推导、4 项微效开关及全部边框风格切换", () => {
    const onCommit = vi.fn<(next: WidgetAppearance) => void>();
    const { rerender } = render(
      <StyleEffectsTab appearance={{ preset: "editorial_mono" }} onCommitChange={onCommit} />,
    );
    expect(screen.getByRole("button", { name: "发丝线" }).getAttribute("aria-pressed")).toBe(
      "true",
    );
    expect(
      (
        screen.getByRole("switch", {
          name: C.TOGGLE_TOP_BAR_LABEL,
        }) as HTMLInputElement
      ).checked,
    ).toBe(false);

    rerender(
      <StyleEffectsTab appearance={{ preset: "neon_telemetry" }} onCommitChange={onCommit} />,
    );
    expect(screen.getByRole("button", { name: "微光" }).getAttribute("aria-pressed")).toBe("true");

    rerender(<StyleEffectsTab appearance={{ preset: "warm_paper" }} onCommitChange={onCommit} />);
    expect(screen.getByRole("button", { name: "镜面" }).getAttribute("aria-pressed")).toBe("true");
    expect(
      (
        screen.getByRole("switch", {
          name: C.TOGGLE_TOP_BAR_LABEL,
        }) as HTMLInputElement
      ).checked,
    ).toBe(true);

    fireEvent.click(screen.getByRole("switch", { name: C.TOGGLE_EYEBROW_LABEL }));
    expect(onCommit).toHaveBeenLastCalledWith(
      expect.objectContaining({
        decorations: expect.objectContaining({ showEyebrow: false }),
      }),
    );
    fireEvent.click(screen.getByRole("switch", { name: C.TOGGLE_TOP_BAR_LABEL }));
    expect(onCommit).toHaveBeenLastCalledWith(
      expect.objectContaining({
        decorations: expect.objectContaining({ topAccentBar: false }),
      }),
    );
    fireEvent.click(screen.getByRole("switch", { name: C.TOGGLE_GRAIN_LABEL }));
    expect(onCommit).toHaveBeenLastCalledWith(
      expect.objectContaining({
        decorations: expect.objectContaining({ grainOverlay: false }),
      }),
    );
    fireEvent.click(screen.getByRole("switch", { name: C.TOGGLE_SPECULAR_LABEL }));
    expect(onCommit).toHaveBeenLastCalledWith(
      expect.objectContaining({
        decorations: expect.objectContaining({ cursorSpecular: false }),
      }),
    );

    for (const opt of BORDER_STYLE_OPTIONS) {
      fireEvent.click(screen.getByRole("button", { name: opt.label }));
      expect(onCommit).toHaveBeenLastCalledWith(
        expect.objectContaining({ borderStyle: opt.value }),
      );
    }
  });
});

describe("styleStudioPosition 防遮挡定位四向翻转、视口钳制与 Hook 响应", () => {
  it("空目标矩形与零尺寸目标矩形居中定位", () => {
    const restore = setViewportSize(DEFAULT_VIEWPORT_W, DEFAULT_VIEWPORT_H);
    try {
      const nullPos = computeNonOccludingPosition(null, SAMPLE_POPOVER_H);
      expect(nullPos.transformOrigin).toBe("center center");
      expect(nullPos.left).toBe(Math.round((DEFAULT_VIEWPORT_W - C.POPOVER_WIDTH_PX) / 2));

      const zeroPos = computeNonOccludingPosition(makeRect(100, 100, 0, 0), SAMPLE_POPOVER_H);
      expect(zeroPos.transformOrigin).toBe("center center");
    } finally {
      restore();
    }
  });

  it("依次覆盖右侧放置、左侧翻转、下方放置、上方放置与四侧均不足时的左右降级分支", () => {
    const restore = setViewportSize(DEFAULT_VIEWPORT_W, DEFAULT_VIEWPORT_H);
    try {
      const rightPos = computeNonOccludingPosition(makeRect(100, 50, 300, 200), SAMPLE_POPOVER_H);
      expect(rightPos.transformOrigin).toBe("left top");
      expect(rightPos.left).toBe(400 + C.ANCHOR_GAP_PX);

      const leftPos = computeNonOccludingPosition(makeRect(1050, 820, 350, 200), SAMPLE_POPOVER_H);
      expect(leftPos.transformOrigin).toBe("right top");
      expect(leftPos.left).toBe(1050 - C.ANCHOR_GAP_PX - C.POPOVER_WIDTH_PX);
      expect(leftPos.top).toBe(DEFAULT_VIEWPORT_H - SAMPLE_POPOVER_H - C.VIEWPORT_MARGIN_PX);

      const belowPos = computeNonOccludingPosition(makeRect(180, 40, 1080, 200), SAMPLE_POPOVER_H);
      expect(belowPos.transformOrigin).toBe("center top");
      expect(belowPos.top).toBe(240 + C.ANCHOR_GAP_PX);

      const abovePos = computeNonOccludingPosition(makeRect(180, 560, 1080, 280), SAMPLE_POPOVER_H);
      expect(abovePos.transformOrigin).toBe("center bottom");
      expect(abovePos.top).toBe(560 - C.ANCHOR_GAP_PX - SAMPLE_POPOVER_H);

      const fallbackRight = computeNonOccludingPosition(
        makeRect(120, 300, 1060, 300),
        SAMPLE_POPOVER_H,
      );
      expect(fallbackRight.transformOrigin).toBe("left top");

      const fallbackLeft = computeNonOccludingPosition(
        makeRect(260, 300, 1060, 300),
        SAMPLE_POPOVER_H,
      );
      expect(fallbackLeft.transformOrigin).toBe("right top");
    } finally {
      restore();
    }
  });

  it("极窄视口与超出视口锚点下始终钳制至安全留白范围内", () => {
    const restore = setViewportSize(NARROW_VIEWPORT_W, NARROW_VIEWPORT_H);
    try {
      const clamped = computeNonOccludingPosition(
        makeRect(-200, -100, 300, 300),
        C.POPOVER_MAX_HEIGHT_PX + 100,
      );
      expect(clamped.left).toBeGreaterThanOrEqual(C.VIEWPORT_MARGIN_PX);
      expect(clamped.top).toBeGreaterThanOrEqual(C.VIEWPORT_MARGIN_PX);
    } finally {
      restore();
    }
  });

  it("useStyleStudioPosition 在挂载、resize 与 isExiting 切换时按需触发热区同步", () => {
    const restore = setViewportSize(DEFAULT_VIEWPORT_W, DEFAULT_VIEWPORT_H);
    const target = document.createElement("div");
    target.setAttribute("data-widget-id", TEST_WIDGET_ID);
    let rect = makeRect(100, 120, 260, 180);
    vi.spyOn(target, "getBoundingClientRect").mockImplementation(() => rect);
    document.body.appendChild(target);
    const onSync = vi.fn();

    try {
      const { result, rerender, unmount } = renderHook(
        ({ exiting }: { exiting: boolean }) => {
          const ref = useRef<HTMLDivElement | null>(null);
          return useStyleStudioPosition(TEST_WIDGET_ID, ref, exiting, onSync);
        },
        { initialProps: { exiting: false } },
      );

      expect(result.current.left).toBe(360 + C.ANCHOR_GAP_PX);
      expect(onSync).toHaveBeenCalledTimes(1);

      act(() => {
        window.dispatchEvent(new Event("resize"));
      });
      expect(onSync).toHaveBeenCalledTimes(1);

      rect = makeRect(1020, 140, 340, 180);
      act(() => {
        window.dispatchEvent(new Event("resize"));
      });
      expect(result.current.transformOrigin).toBe("right top");
      expect(onSync).toHaveBeenCalledTimes(2);

      rerender({ exiting: true });
      expect(onSync).toHaveBeenCalledTimes(2);
      unmount();
    } finally {
      target.remove();
      restore();
    }
  });
});

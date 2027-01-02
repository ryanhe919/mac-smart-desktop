// 覆盖 WidgetBackdropLayer、BaseWidgetTemplate 与 gesturePointerSession 全分支测试。
import type { GridConfig, GridRect, WidgetInstance } from "@bridge/types";
import {
  type ResolvedWidgetAppearance,
  resolveWidgetAppearance,
} from "@design-system/widgetAppearance";
import { act, cleanup, render } from "@testing-library/react";
import { BaseWidgetTemplate, resolveActiveSizeTier } from "@widgets/core/BaseWidgetTemplate";
import { WidgetBackdropLayer } from "@widgets/core/WidgetBackdropLayer";
import { SIZE_PRESET_GRID, WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import {
  attachWindowPointerSession,
  computeClampedResizePixels,
  createFrameSyncScheduler,
  resolveResizeBounds,
} from "@widgets/core/gesturePointerSession";
import { afterEach, describe, expect, it, vi } from "vitest";
import {
  makeTestGridConfig,
  makeTestRect,
  makeTestSchemaWidget,
  makeTestSignals,
  makeTestTheme,
} from "./covTestFixtures";

/** 用于验证 BaseWidgetTemplate 全部默认钩子行为的最小具体子类。 */
class MinimalWidgetTemplate extends BaseWidgetTemplate {
  readonly templateId = "quick_note" as const;

  /** 渲染最小主体文本。 */
  renderBody() {
    return <span>minimal</span>;
  }
}

/** 构造解析后的外观渲染结构夹具。 */
function makeResolvedAppearance(
  overrides?: Partial<ResolvedWidgetAppearance>,
): ResolvedWidgetAppearance {
  const base = resolveWidgetAppearance({
    appearance: undefined,
    theme: makeTestTheme(),
    templateDefaultTint: null,
    templateDefaultAccent: null,
    isDragging: false,
  });
  return {
    ...base,
    backdropKind: "none",
    imageUrl: null,
    meshBackground: null,
    solidColor: null,
    topAccentBar: false,
    grainOverlay: false,
    ...overrides,
  };
}

/** 构造带指定网格尺寸的小组件夹具以验证尺寸档位解析。 */
function makeGridWidget(
  w: number,
  h: number,
  sizeHint: WidgetInstance["sizeHint"],
): WidgetInstance {
  return makeTestSchemaWidget({
    id: "w-tier",
    title: "尺寸测试",
    sizeHint,
    grid: { x: 0, y: 0, w, h },
    spec: {
      schemaVersion: 1,
      template: "quick_note",
      config: { placeholder: "note", monospace: false, copyable: true },
    },
  });
}

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe("WidgetBackdropLayer 五层光学合成、双槽淡变与无障碍降级测试", () => {
  it("无背景且无噪点/顶条时返回 null，有图时支持模糊预览与双槽淡变及 reducedTransparency 降级", () => {
    vi.useFakeTimers();
    const { container, rerender } = render(
      <WidgetBackdropLayer
        resolved={makeResolvedAppearance()}
        isBlurPreviewing={false}
        reducedMotion={false}
        reducedTransparency={false}
      />,
    );
    expect(container.firstChild).toBeNull();

    const imgA = makeResolvedAppearance({
      backdropKind: "image",
      imageUrl: "data:image/png;base64,AAA",
      imageBlurRadiusPx: 24,
      grainOverlay: true,
      topAccentBar: true,
    });
    rerender(
      <WidgetBackdropLayer
        resolved={imgA}
        isBlurPreviewing={true}
        reducedMotion={false}
        reducedTransparency={false}
      />,
    );
    expect(document.querySelector('[data-blur-preview="true"]')).not.toBeNull();
    expect(document.querySelector(".sd-card-scrim")).not.toBeNull();
    expect(document.querySelector(".sd-card-grain")).not.toBeNull();
    expect(document.querySelector(".sd-card-top-bar")).not.toBeNull();

    rerender(
      <WidgetBackdropLayer
        resolved={{ ...imgA, imageUrl: "data:image/png;base64,BBB" }}
        isBlurPreviewing={false}
        reducedMotion={false}
        reducedTransparency={false}
      />,
    );
    expect(document.querySelector(".sd-card-backdrop-img--prev")).not.toBeNull();
    expect(document.querySelector(".sd-card-backdrop-img--entering")).not.toBeNull();

    act(() => {
      vi.advanceTimersByTime(WIDGET_CORE_CONSTANTS.BACKDROP_CROSSFADE_MS);
    });
    expect(document.querySelector(".sd-card-backdrop-img--prev")).toBeNull();

    rerender(
      <WidgetBackdropLayer
        resolved={makeResolvedAppearance({
          backdropKind: "mesh",
          meshBackground: "linear-gradient(red, blue)",
        })}
        isBlurPreviewing={false}
        reducedMotion={true}
        reducedTransparency={false}
      />,
    );
    expect(document.querySelector(".sd-card-backdrop-mesh")).not.toBeNull();

    rerender(
      <WidgetBackdropLayer
        resolved={makeResolvedAppearance({
          backdropKind: "solid",
          solidColor: "#F5F0E6",
          grainOverlay: true,
          topAccentBar: true,
        })}
        isBlurPreviewing={false}
        reducedMotion={true}
        reducedTransparency={true}
      />,
    );
    expect(document.querySelector(".sd-card-backdrop-solid")).not.toBeNull();
    expect(document.querySelector(".sd-card-grain")).toBeNull();
    expect(document.querySelector(".sd-card-top-bar")).not.toBeNull();
  });
});

describe("BaseWidgetTemplate 默认钩子与 gesturePointerSession 指针会话测试", () => {
  it("BaseWidgetTemplate 默认钩子返回值与 resolveActiveSizeTier 全部 5 条分支准确无误", () => {
    const tpl = new MinimalWidgetTemplate();
    const widgetM = makeGridWidget(SIZE_PRESET_GRID.M.w, SIZE_PRESET_GRID.M.h, "S");
    expect(tpl.getEyebrowLabel(widgetM)).toBe("尺寸测试");
    expect(tpl.isFullBleed()).toBe(false);
    expect(tpl.renderEyebrowIcon()).toBeNull();
    expect(tpl.getGlassTintHex()).toBeNull();
    expect(tpl.getAccentHex()).toBeNull();
    expect(
      tpl.getExtraMenuItems({
        widget: widgetM,
        signals: makeTestSignals(),
        invokeAction: vi.fn(),
        updateState: vi.fn(),
        refreshSignals: vi.fn(),
      }),
    ).toEqual([]);

    expect(
      resolveActiveSizeTier(makeGridWidget(SIZE_PRESET_GRID.S.w, SIZE_PRESET_GRID.S.h, "M")),
    ).toBe("S");
    expect(resolveActiveSizeTier(widgetM)).toBe("M");
    expect(
      resolveActiveSizeTier(makeGridWidget(SIZE_PRESET_GRID.L.w, SIZE_PRESET_GRID.L.h, "S")),
    ).toBe("L");
    expect(
      resolveActiveSizeTier(makeGridWidget(SIZE_PRESET_GRID.XL.w, SIZE_PRESET_GRID.XL.h, "S")),
    ).toBe("XL");
    expect(resolveActiveSizeTier(makeGridWidget(3, 5, "L"))).toBe("L");
  });

  it("gesturePointerSession 覆盖缩放边界钳制、帧合并调度取消及指针释放/取消/主动中止幂等性", () => {
    const grid: GridConfig = makeTestGridConfig({ cellGapPx: 10, safePaddingPx: 16 });
    expect(resolveResizeBounds(grid)).toEqual({
      minW: WIDGET_CORE_CONSTANTS.MIN_GRID_W,
      minH: WIDGET_CORE_CONSTANTS.MIN_GRID_H,
      maxW: 12,
      maxH: 8,
    });

    const origin: GridRect = { x: 10, y: 6, w: 2, h: 2 };
    const startRect = makeTestRect(0, 0, 210, 210);
    const metrics = { cellW: 100, cellH: 100, stepX: 110, stepY: 110, gapPx: 10 };
    expect(computeClampedResizePixels(startRect, -500, 500, origin, metrics, grid)).toEqual({
      width: 210,
      height: 210,
    });

    const queuedCallbacks: FrameRequestCallback[] = [];
    vi.spyOn(window, "requestAnimationFrame").mockImplementation((cb) => {
      queuedCallbacks.push(cb);
      return 7;
    });
    const cancelSpy = vi.spyOn(window, "cancelAnimationFrame").mockImplementation(() => undefined);
    const onSync = vi.fn();
    const scheduler = createFrameSyncScheduler(onSync);
    scheduler.cancel();
    expect(cancelSpy).not.toHaveBeenCalled();
    scheduler.schedule();
    scheduler.schedule();
    expect(onSync).not.toHaveBeenCalled();
    scheduler.cancel();
    expect(cancelSpy).toHaveBeenCalledWith(7);
    scheduler.schedule();
    queuedCallbacks[queuedCallbacks.length - 1]?.(16);
    expect(onSync).toHaveBeenCalledTimes(1);

    const onMoveA = vi.fn();
    const onEndA = vi.fn();
    const cleanupA = attachWindowPointerSession(onMoveA, onEndA);
    window.dispatchEvent(new Event("pointermove"));
    window.dispatchEvent(new Event("pointerup"));
    window.dispatchEvent(new Event("pointercancel"));
    cleanupA();
    expect(onMoveA).toHaveBeenCalledTimes(1);
    expect(onEndA).toHaveBeenCalledTimes(1);
    expect(onEndA).toHaveBeenCalledWith(false);

    const onEndB = vi.fn();
    const cleanupB = attachWindowPointerSession(vi.fn(), onEndB);
    cleanupB();
    window.dispatchEvent(new Event("pointerup"));
    expect(onEndB).toHaveBeenCalledTimes(1);
    expect(onEndB).toHaveBeenCalledWith(true);
  });
});

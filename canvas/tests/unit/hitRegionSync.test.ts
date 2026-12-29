// 验证桌面点击穿透热区采集、载荷等价比较与 50ms 防抖去重拖拽即时刷出调度器。
import type { CanvasUpdateHitRegionsParams, HitRegion } from "@bridge/types";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import {
  type DOMRectLike,
  areHitRegionPayloadsEqual,
  collectHitRegions,
  createHitRegionReporter,
  resolveUntransformedRect,
} from "@layout/hitRegionSync";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { HIT_REGION_TEST_CONSTANTS } from "./constants";
import { HIT_UNTRANSFORMED_CONSTANTS as UC } from "./motionConstants";

/** 构造模拟元素几何矩形返回值对象。 */
function makeDomRect(rect: HitRegion): DOMRect {
  return {
    x: rect.x,
    y: rect.y,
    left: rect.x,
    top: rect.y,
    width: rect.width,
    height: rect.height,
    right: rect.x + rect.width,
    bottom: rect.y + rect.height,
    toJSON: () => rect,
  };
}

/** 创建带指定热区属性与几何尺寸的 DOM 子节点并挂载至容器。 */
function appendRegionElement(
  container: HTMLElement,
  rect: HitRegion,
  attrValue: string | null,
): HTMLElement {
  const element = document.createElement("div");
  if (attrValue !== null) {
    element.setAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR, attrValue);
  }
  element.getBoundingClientRect = () => makeDomRect(rect);
  container.appendChild(element);
  return element;
}

/** 断言逆变换还原后的矩形四角坐标与预期目标矩形在浮点精度内完全一致。 */
function expectRectCloseTo(actual: DOMRectLike, expected: DOMRectLike): void {
  expect(actual.left).toBeCloseTo(expected.left, UC.PRECISION_DIGITS);
  expect(actual.top).toBeCloseTo(expected.top, UC.PRECISION_DIGITS);
  expect(actual.width).toBeCloseTo(expected.width, UC.PRECISION_DIGITS);
  expect(actual.height).toBeCloseTo(expected.height, UC.PRECISION_DIGITS);
}

/** 安装返回指定计算变换矩阵与变换原点的 window.getComputedStyle 测试桩。 */
function stubComputedTransform(transform: string, transformOrigin: string): void {
  vi.spyOn(window, "getComputedStyle").mockReturnValue({
    transform,
    transformOrigin,
  } as CSSStyleDeclaration);
}

describe("hitRegionSync", () => {
  beforeEach(() => {
    vi.useFakeTimers();
  });

  afterEach(() => {
    vi.useRealTimers();
    vi.restoreAllMocks();
    document.body.innerHTML = "";
  });

  it("collectHitRegions captures valid active regions and filters inactive or zero-sized elements", () => {
    const container = document.createElement("div");
    appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_A,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_B,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_A,
      HIT_REGION_TEST_CONSTANTS.HIT_ATTR_FALSE,
    );
    appendRegionElement(container, HIT_REGION_TEST_CONSTANTS.RECT_A, null);
    appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_ZERO_WIDTH,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_ZERO_HEIGHT,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_SUBPIXEL_TINY,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );

    const regions = collectHitRegions(container);
    expect(regions).toEqual([HIT_REGION_TEST_CONSTANTS.RECT_A, HIT_REGION_TEST_CONSTANTS.RECT_B]);
  });

  it("areHitRegionPayloadsEqual detects equality, dragging changes, length changes, and geometry shifts", () => {
    const base: CanvasUpdateHitRegionsParams = {
      regions: [HIT_REGION_TEST_CONSTANTS.RECT_A],
      isDragging: false,
    };
    const same: CanvasUpdateHitRegionsParams = {
      regions: [{ ...HIT_REGION_TEST_CONSTANTS.RECT_A }],
      isDragging: false,
    };
    const dragging: CanvasUpdateHitRegionsParams = {
      regions: [HIT_REGION_TEST_CONSTANTS.RECT_A],
      isDragging: true,
    };
    const moved: CanvasUpdateHitRegionsParams = {
      regions: [HIT_REGION_TEST_CONSTANTS.RECT_MOVED],
      isDragging: false,
    };
    const extra: CanvasUpdateHitRegionsParams = {
      regions: [HIT_REGION_TEST_CONSTANTS.RECT_A, HIT_REGION_TEST_CONSTANTS.RECT_B],
      isDragging: false,
    };

    expect(areHitRegionPayloadsEqual(null, base)).toBe(false);
    expect(areHitRegionPayloadsEqual(base, same)).toBe(true);
    expect(areHitRegionPayloadsEqual(base, dragging)).toBe(false);
    expect(areHitRegionPayloadsEqual(base, moved)).toBe(false);
    expect(areHitRegionPayloadsEqual(base, extra)).toBe(false);
  });

  it("debounces scheduled updates by 50ms and deduplicates unchanged payloads", () => {
    const container = document.createElement("div");
    const target = appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_A,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    const reports: CanvasUpdateHitRegionsParams[] = [];
    const reporter = createHitRegionReporter((payload) => {
      reports.push(payload);
    });

    reporter.schedule(container);
    vi.advanceTimersByTime(HIT_REGION_TEST_CONSTANTS.BEFORE_DEBOUNCE_MS);
    reporter.schedule(container);
    vi.advanceTimersByTime(HIT_REGION_TEST_CONSTANTS.BEFORE_DEBOUNCE_MS);
    expect(reports).toHaveLength(0);

    vi.advanceTimersByTime(HIT_REGION_TEST_CONSTANTS.STEP_ADVANCE_MS);
    expect(reports).toEqual([{ regions: [HIT_REGION_TEST_CONSTANTS.RECT_A], isDragging: false }]);

    reporter.schedule(container);
    vi.advanceTimersByTime(HIT_REGION_TEST_CONSTANTS.DEBOUNCE_MS);
    expect(reports).toHaveLength(1);

    target.getBoundingClientRect = () => makeDomRect(HIT_REGION_TEST_CONSTANTS.RECT_MOVED);
    reporter.schedule(container);
    vi.advanceTimersByTime(HIT_REGION_TEST_CONSTANTS.DEBOUNCE_MS);
    expect(reports).toEqual([
      { regions: [HIT_REGION_TEST_CONSTANTS.RECT_A], isDragging: false },
      { regions: [HIT_REGION_TEST_CONSTANTS.RECT_MOVED], isDragging: false },
    ]);
  });

  it("flushes immediately on setDragging(true) and cancels pending timers cleanly", () => {
    const container = document.createElement("div");
    appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_A,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    const reports: CanvasUpdateHitRegionsParams[] = [];
    const reporter = createHitRegionReporter((payload) => {
      reports.push(payload);
    });

    reporter.schedule(container);
    reporter.setDragging(true, container);
    expect(reports).toEqual([{ regions: [HIT_REGION_TEST_CONSTANTS.RECT_A], isDragging: true }]);

    vi.advanceTimersByTime(HIT_REGION_TEST_CONSTANTS.DEBOUNCE_MS);
    expect(reports).toHaveLength(1);

    reporter.setDragging(false, container);
    expect(reports).toHaveLength(2);
    expect(reports[1]?.isDragging).toBe(false);

    appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_B,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    reporter.schedule(container);
    reporter.cancel();
    vi.advanceTimersByTime(HIT_REGION_TEST_CONSTANTS.DEBOUNCE_MS);
    expect(reports).toHaveLength(2);
  });

  it("collects id, cornerRadius, and glassStyle metadata while ignoring out-of-bounds attributes", () => {
    const container = document.createElement("div");
    const valid = appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_A,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    valid.setAttribute(LAYOUT_CONSTANTS.HIT_ID_ATTR, HIT_REGION_TEST_CONSTANTS.SAMPLE_HIT_ID);
    valid.setAttribute(
      LAYOUT_CONSTANTS.CORNER_RADIUS_ATTR,
      String(HIT_REGION_TEST_CONSTANTS.WIDGET_CORNER_RADIUS),
    );
    valid.setAttribute(LAYOUT_CONSTANTS.GLASS_STYLE_ATTR, "clear");

    const invalidMeta = appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_B,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    invalidMeta.setAttribute(
      LAYOUT_CONSTANTS.HIT_ID_ATTR,
      HIT_REGION_TEST_CONSTANTS.OVERLONG_HIT_ID_CHAR.repeat(
        HIT_REGION_TEST_CONSTANTS.OVERLONG_HIT_ID_LENGTH,
      ),
    );
    invalidMeta.setAttribute(
      LAYOUT_CONSTANTS.CORNER_RADIUS_ATTR,
      HIT_REGION_TEST_CONSTANTS.INVALID_RADIUS_OVER_MAX,
    );
    invalidMeta.setAttribute(
      LAYOUT_CONSTANTS.GLASS_STYLE_ATTR,
      HIT_REGION_TEST_CONSTANTS.INVALID_GLASS_STYLE,
    );

    const regions = collectHitRegions(container);
    expect(regions).toEqual([
      {
        ...HIT_REGION_TEST_CONSTANTS.RECT_A,
        id: HIT_REGION_TEST_CONSTANTS.SAMPLE_HIT_ID,
        cornerRadius: HIT_REGION_TEST_CONSTANTS.WIDGET_CORNER_RADIUS,
        glassStyle: "clear",
      },
      HIT_REGION_TEST_CONSTANTS.RECT_B,
    ]);
  });

  it("deduplicates unchanged glass metadata and re-emits when id, cornerRadius, or glassStyle changes", () => {
    const container = document.createElement("div");
    const target = appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_A,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    target.setAttribute(LAYOUT_CONSTANTS.HIT_ID_ATTR, HIT_REGION_TEST_CONSTANTS.SAMPLE_HIT_ID);
    target.setAttribute(
      LAYOUT_CONSTANTS.CORNER_RADIUS_ATTR,
      String(HIT_REGION_TEST_CONSTANTS.WIDGET_CORNER_RADIUS),
    );
    target.setAttribute(LAYOUT_CONSTANTS.GLASS_STYLE_ATTR, "clear");

    const reports: CanvasUpdateHitRegionsParams[] = [];
    const reporter = createHitRegionReporter((payload) => {
      reports.push(payload);
    });

    reporter.flush(container);
    reporter.flush(container);
    expect(reports).toHaveLength(1);

    target.setAttribute(LAYOUT_CONSTANTS.GLASS_STYLE_ATTR, "regular");
    reporter.flush(container);
    expect(reports).toHaveLength(2);
    expect(reports[1]?.regions[0]?.glassStyle).toBe("regular");

    target.setAttribute(
      LAYOUT_CONSTANTS.CORNER_RADIUS_ATTR,
      String(HIT_REGION_TEST_CONSTANTS.MENU_CORNER_RADIUS),
    );
    reporter.flush(container);
    expect(reports).toHaveLength(3);
    expect(reports[2]?.regions[0]?.cornerRadius).toBe(HIT_REGION_TEST_CONSTANTS.MENU_CORNER_RADIUS);

    target.setAttribute(LAYOUT_CONSTANTS.HIT_ID_ATTR, HIT_REGION_TEST_CONSTANTS.ALT_HIT_ID);
    reporter.flush(container);
    expect(reports).toHaveLength(4);
    expect(reports[3]?.regions[0]?.id).toBe(HIT_REGION_TEST_CONSTANTS.ALT_HIT_ID);
  });

  it("collects valid data-tint-color and data-hovered attributes while ignoring invalid values", () => {
    const container = document.createElement("div");
    const validHovered = appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_A,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    validHovered.setAttribute(
      LAYOUT_CONSTANTS.TINT_COLOR_ATTR,
      HIT_REGION_TEST_CONSTANTS.VALID_TINT_UPPER,
    );
    validHovered.setAttribute(
      LAYOUT_CONSTANTS.HOVERED_ATTR,
      HIT_REGION_TEST_CONSTANTS.HOVERED_TRUE,
    );

    const invalidTintAndHover = appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_B,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    invalidTintAndHover.setAttribute(
      LAYOUT_CONSTANTS.TINT_COLOR_ATTR,
      HIT_REGION_TEST_CONSTANTS.INVALID_TINT_SHORT,
    );
    invalidTintAndHover.setAttribute(
      LAYOUT_CONSTANTS.HOVERED_ATTR,
      HIT_REGION_TEST_CONSTANTS.HOVERED_INVALID,
    );

    const lowerUnhovered = appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_MOVED,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    lowerUnhovered.setAttribute(
      LAYOUT_CONSTANTS.TINT_COLOR_ATTR,
      HIT_REGION_TEST_CONSTANTS.VALID_TINT_LOWER,
    );
    lowerUnhovered.setAttribute(
      LAYOUT_CONSTANTS.HOVERED_ATTR,
      HIT_REGION_TEST_CONSTANTS.HOVERED_FALSE,
    );

    expect(collectHitRegions(container)).toEqual([
      {
        ...HIT_REGION_TEST_CONSTANTS.RECT_A,
        tintColor: HIT_REGION_TEST_CONSTANTS.VALID_TINT_UPPER,
        isHovered: true,
      },
      HIT_REGION_TEST_CONSTANTS.RECT_B,
      {
        ...HIT_REGION_TEST_CONSTANTS.RECT_MOVED,
        tintColor: HIT_REGION_TEST_CONSTANTS.VALID_TINT_LOWER,
        isHovered: false,
      },
    ]);
  });

  it("deduplicates unchanged tintColor and isHovered and re-emits on any attribute change", () => {
    const container = document.createElement("div");
    const target = appendRegionElement(
      container,
      HIT_REGION_TEST_CONSTANTS.RECT_A,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    target.setAttribute(
      LAYOUT_CONSTANTS.TINT_COLOR_ATTR,
      HIT_REGION_TEST_CONSTANTS.VALID_TINT_UPPER,
    );
    target.setAttribute(LAYOUT_CONSTANTS.HOVERED_ATTR, HIT_REGION_TEST_CONSTANTS.HOVERED_FALSE);

    const reports: CanvasUpdateHitRegionsParams[] = [];
    const reporter = createHitRegionReporter((payload) => {
      reports.push(payload);
    });

    reporter.flush(container);
    reporter.flush(container);
    expect(reports).toHaveLength(1);

    target.setAttribute(LAYOUT_CONSTANTS.HOVERED_ATTR, HIT_REGION_TEST_CONSTANTS.HOVERED_TRUE);
    reporter.flush(container);
    expect(reports).toHaveLength(2);
    expect(reports[1]?.regions[0]?.isHovered).toBe(true);

    target.setAttribute(
      LAYOUT_CONSTANTS.TINT_COLOR_ATTR,
      HIT_REGION_TEST_CONSTANTS.VALID_TINT_LOWER,
    );
    reporter.flush(container);
    expect(reports).toHaveLength(3);
    expect(reports[2]?.regions[0]?.tintColor).toBe(HIT_REGION_TEST_CONSTANTS.VALID_TINT_LOWER);

    target.setAttribute(
      LAYOUT_CONSTANTS.TINT_COLOR_ATTR,
      HIT_REGION_TEST_CONSTANTS.INVALID_TINT_NON_HEX,
    );
    reporter.flush(container);
    expect(reports).toHaveLength(4);
    expect(reports[3]?.regions[0]?.tintColor).toBeUndefined();
  });

  it("resolveUntransformedRect restores 2D matrix and 3D matrix3d rects across transformOrigin modes", () => {
    const el = document.createElement("div");
    for (const item of UC.TRANSFORM_CASES) {
      stubComputedTransform(item.transform, item.origin);
      expectRectCloseTo(resolveUntransformedRect(el, item.visual), item.target);
    }
    const container = document.createElement("div");
    const { left: x, top: y, width, height } = UC.ASSISTANT_VISUAL_RECT;
    const node = appendRegionElement(
      container,
      { x, y, width, height },
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    node.setAttribute(
      LAYOUT_CONSTANTS.HIT_UNTRANSFORMED_ATTR,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    node.setAttribute(LAYOUT_CONSTANTS.HIT_ID_ATTR, UC.COLLECT_UNTRANSFORMED_HIT_ID);
    stubComputedTransform(UC.ASSISTANT_TRANSFORM_3D, UC.ASSISTANT_ORIGIN_BOTTOM_CENTER);
    const [hit] = collectHitRegions(container);
    expect(hit?.id).toBe(UC.COLLECT_UNTRANSFORMED_HIT_ID);
    expectRectCloseTo(
      {
        left: hit?.x ?? 0,
        top: hit?.y ?? 0,
        width: hit?.width ?? 0,
        height: hit?.height ?? 0,
      },
      UC.ASSISTANT_TARGET_RECT,
    );
  });

  it("resolveUntransformedRect returns original rect unchanged for none or degenerate matrices", () => {
    const el = document.createElement("div");
    for (const transform of UC.DEGENERATE_TRANSFORMS) {
      stubComputedTransform(transform, UC.DRAWER_ORIGIN_CENTER);
      expect(resolveUntransformedRect(el, UC.MENU_VISUAL_RECT)).toEqual(UC.MENU_VISUAL_RECT);
    }
  });
});

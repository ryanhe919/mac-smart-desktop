// 验证小组件 FLIP 贝塞尔求解、矩形插值、差量过滤、反缩放关键帧、减弱动效与浮层退场 Hook。
import { LAYOUT_CONSTANTS, MOTION_BEZIER_CURVES } from "@layout/constants";
import { useAnimatedPresence, useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import {
  type CubicBezierCurve,
  buildWidgetFlipKeyframes,
  classifyWidgetMotion,
  computeFlipDelta,
  evaluateCubicBezier,
  isReducedMotionActive,
  lerpMotionRect,
} from "@layout/widgetMotion";
import { act, renderHook } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { MOTION_UNIT_CONSTANTS } from "./motionConstants";

/** 用于末帧快照 Hook 单元测试的轻量结构体类型。 */
interface SnapshotEntry {
  readonly id: string;
  readonly label: string;
}

/** 按标准三次贝塞尔解析多项式计算指定参数 u 对应的曲线坐标点。 */
function computeExactBezierPoint(u: number, curve: CubicBezierCurve): { x: number; y: number } {
  const [x1, y1, x2, y2] = curve;
  const inv = 1 - u;
  const c1 = 3 * inv * inv * u;
  const c2 = 3 * inv * u * u;
  const c3 = u * u * u;
  return { x: c1 * x1 + c2 * x2 + c3, y: c1 * y1 + c2 * y2 + c3 };
}

/** 从关键帧 transform 文本中解析 X 与 Y 缩放系数对。 */
function parseScalePair(transform: unknown): { sx: number; sy: number } {
  expect(typeof transform).toBe("string");
  const match = MOTION_UNIT_CONSTANTS.SCALE_PAIR_REGEX.exec(String(transform));
  expect(match).not.toBeNull();
  return {
    sx: Number(match?.[1] ?? Number.NaN),
    sy: Number(match?.[2] ?? Number.NaN),
  };
}

/** 安装可控返回值的 window.matchMedia 测试桩并返回还原函数。 */
function stubMatchMedia(matches: boolean): () => void {
  const original = window.matchMedia;
  const mockFn = vi.fn((query: string) => ({
    matches: query === LAYOUT_CONSTANTS.REDUCED_MOTION_MEDIA_QUERY ? matches : false,
    media: query,
    onchange: null,
    addListener: vi.fn(),
    removeListener: vi.fn(),
    addEventListener: vi.fn(),
    removeEventListener: vi.fn(),
    dispatchEvent: vi.fn(),
  }));
  Object.defineProperty(window, "matchMedia", {
    configurable: true,
    writable: true,
    value: mockFn,
  });
  return () => {
    Object.defineProperty(window, "matchMedia", {
      configurable: true,
      writable: true,
      value: original,
    });
  };
}

describe("widgetMotion pure math and keyframe engine", () => {
  afterEach(() => {
    vi.useRealTimers();
    vi.restoreAllMocks();
  });

  it("evaluates cubic bezier endpoints and overshoot curve (0.22, 1.06, 0.36, 1) with high precision", () => {
    const [x1, y1, x2, y2] = MOTION_BEZIER_CURVES.RESIZE_SETTLE;
    expect(evaluateCubicBezier(0, x1, y1, x2, y2)).toBe(0);
    expect(evaluateCubicBezier(1, x1, y1, x2, y2)).toBe(1);
    expect(evaluateCubicBezier(MOTION_UNIT_CONSTANTS.NEGATIVE_TIME, x1, y1, x2, y2)).toBe(0);
    expect(evaluateCubicBezier(MOTION_UNIT_CONSTANTS.OVER_ONE_TIME, x1, y1, x2, y2)).toBe(1);

    for (const t of MOTION_UNIT_CONSTANTS.LINEAR_SAMPLE_T_POINTS) {
      const [lx1, ly1, lx2, ly2] = MOTION_BEZIER_CURVES.LINEAR;
      expect(Math.abs(evaluateCubicBezier(t, lx1, ly1, lx2, ly2) - t)).toBeLessThan(
        MOTION_UNIT_CONSTANTS.BEZIER_TOLERANCE,
      );
    }

    for (const u of MOTION_UNIT_CONSTANTS.SAMPLE_U_POINTS) {
      const expected = computeExactBezierPoint(u, MOTION_BEZIER_CURVES.RESIZE_SETTLE);
      const actual = evaluateCubicBezier(expected.x, x1, y1, x2, y2);
      expect(Math.abs(actual - expected.y)).toBeLessThan(MOTION_UNIT_CONSTANTS.BEZIER_TOLERANCE);
    }

    const peak = computeExactBezierPoint(
      MOTION_UNIT_CONSTANTS.OVERSHOOT_SAMPLE_U,
      MOTION_BEZIER_CURVES.RESIZE_SETTLE,
    );
    const overshootY = evaluateCubicBezier(peak.x, x1, y1, x2, y2);
    expect(overshootY).toBeGreaterThan(1);
    expect(Math.abs(overshootY - peak.y)).toBeLessThan(MOTION_UNIT_CONSTANTS.BEZIER_TOLERANCE);
  });

  it("interpolates motion rects linearly and clamps degenerate dimensions", () => {
    const { LERP_FROM_RECT, LERP_TO_RECT } = MOTION_UNIT_CONSTANTS;
    expect(lerpMotionRect(LERP_FROM_RECT, LERP_TO_RECT, 0)).toEqual(LERP_FROM_RECT);
    expect(lerpMotionRect(LERP_FROM_RECT, LERP_TO_RECT, 1)).toEqual(LERP_TO_RECT);
    expect(
      lerpMotionRect(LERP_FROM_RECT, LERP_TO_RECT, MOTION_UNIT_CONSTANTS.LERP_HALF_PROGRESS),
    ).toEqual(MOTION_UNIT_CONSTANTS.LERP_HALF_EXPECTED);
    expect(
      lerpMotionRect(LERP_FROM_RECT, LERP_TO_RECT, MOTION_UNIT_CONSTANTS.LERP_QUARTER_PROGRESS),
    ).toEqual(MOTION_UNIT_CONSTANTS.LERP_QUARTER_EXPECTED);

    const clamped = lerpMotionRect(LERP_FROM_RECT, MOTION_UNIT_CONSTANTS.COLLAPSED_TO_RECT, 1);
    expect(clamped.width).toBe(LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX);
    expect(clamped.height).toBe(LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX);
  });

  it("filters subpixel translation (<1px), micro scale (<0.015), and degenerate rects in computeFlipDelta", () => {
    const subpixel = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.SUBPIXEL_FIRST_RECT,
      MOTION_UNIT_CONSTANTS.SUBPIXEL_LAST_RECT,
    );
    expect(subpixel).toEqual({
      dx: 0,
      dy: 0,
      scaleX: 1,
      scaleY: 1,
      isMoved: false,
      isResized: false,
      isChanged: false,
    });

    const degenerate = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.ZERO_DIM_RECT,
      MOTION_UNIT_CONSTANTS.REFLOW_LAST_RECT,
    );
    expect(degenerate.isChanged).toBe(false);

    const moved = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.REFLOW_FIRST_RECT,
      MOTION_UNIT_CONSTANTS.REFLOW_LAST_RECT,
    );
    expect(moved.isMoved).toBe(true);
    expect(moved.isResized).toBe(false);
    expect(moved.dx).toBe(
      MOTION_UNIT_CONSTANTS.REFLOW_FIRST_RECT.left - MOTION_UNIT_CONSTANTS.REFLOW_LAST_RECT.left,
    );
    expect(moved.dy).toBe(
      MOTION_UNIT_CONSTANTS.REFLOW_FIRST_RECT.top - MOTION_UNIT_CONSTANTS.REFLOW_LAST_RECT.top,
    );

    const resized = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.RESIZE_FIRST_RECT,
      MOTION_UNIT_CONSTANTS.RESIZE_LAST_RECT,
    );
    expect(resized.isMoved).toBe(true);
    expect(resized.isResized).toBe(true);
    expect(resized.scaleX).toBe(2);
    expect(resized.scaleY).toBe(2);
  });

  it("classifies none, reflow, resize, and settle with matching durations and curves", () => {
    const unchanged = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.SUBPIXEL_FIRST_RECT,
      MOTION_UNIT_CONSTANTS.SUBPIXEL_LAST_RECT,
    );
    const moveOnly = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.REFLOW_FIRST_RECT,
      MOTION_UNIT_CONSTANTS.REFLOW_LAST_RECT,
    );
    const resized = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.RESIZE_FIRST_RECT,
      MOTION_UNIT_CONSTANTS.RESIZE_LAST_RECT,
    );

    expect(classifyWidgetMotion(unchanged, false)).toBe("none");
    expect(classifyWidgetMotion(unchanged, true)).toBe("none");
    expect(classifyWidgetMotion(moveOnly, false)).toBe("reflow");
    expect(classifyWidgetMotion(resized, false)).toBe("resize");
    expect(classifyWidgetMotion(moveOnly, true)).toBe("settle");
    expect(classifyWidgetMotion(resized, true)).toBe("settle");

    const nonePlan = buildWidgetFlipKeyframes(unchanged, "none");
    expect(nonePlan.shellKeyframes).toEqual([]);
    expect(nonePlan.contentKeyframes).toBeNull();
    expect(nonePlan.durationMs).toBe(0);

    const reflowPlan = buildWidgetFlipKeyframes(moveOnly, "reflow");
    expect(reflowPlan.durationMs).toBe(MOTION_UNIT_CONSTANTS.EXPECTED_REFLOW_MS);
    expect(reflowPlan.curve).toEqual(MOTION_BEZIER_CURVES.REFLOW);
    expect(reflowPlan.easing).toBe(MOTION_UNIT_CONSTANTS.EXPECTED_REFLOW_EASING);
    expect(reflowPlan.shellKeyframes).toHaveLength(
      MOTION_UNIT_CONSTANTS.EXPECTED_TRANSLATE_KEYFRAME_COUNT,
    );
    expect(reflowPlan.contentKeyframes).toBeNull();

    const settleMovePlan = buildWidgetFlipKeyframes(moveOnly, "settle");
    expect(settleMovePlan.durationMs).toBe(MOTION_UNIT_CONSTANTS.EXPECTED_SETTLE_MS);
    expect(settleMovePlan.curve).toEqual(MOTION_BEZIER_CURVES.RESIZE_SETTLE);
    expect(settleMovePlan.easing).toBe(MOTION_UNIT_CONSTANTS.EXPECTED_SETTLE_EASING);
    expect(settleMovePlan.shellKeyframes).toHaveLength(
      MOTION_UNIT_CONSTANTS.EXPECTED_TRANSLATE_KEYFRAME_COUNT,
    );
    expect(settleMovePlan.contentKeyframes).toBeNull();
  });

  it("builds 20-step sampled counter-scale keyframes maintaining sx * invSx ~ 1 and clamping >= 0.2", () => {
    const resizeDelta = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.RESIZE_FIRST_RECT,
      MOTION_UNIT_CONSTANTS.RESIZE_LAST_RECT,
    );
    const plan = buildWidgetFlipKeyframes(resizeDelta, "resize");
    expect(plan.durationMs).toBe(MOTION_UNIT_CONSTANTS.EXPECTED_RESIZE_MS);
    expect(plan.curve).toEqual(MOTION_BEZIER_CURVES.RESIZE_SETTLE);
    expect(plan.easing).toBe(LAYOUT_CONSTANTS.MOTION_SAMPLED_EASING);
    expect(plan.shellKeyframes).toHaveLength(MOTION_UNIT_CONSTANTS.EXPECTED_SAMPLED_KEYFRAME_COUNT);
    expect(plan.contentKeyframes).toHaveLength(
      MOTION_UNIT_CONSTANTS.EXPECTED_SAMPLED_KEYFRAME_COUNT,
    );

    const contentFrames = plan.contentKeyframes ?? [];
    for (let idx = 0; idx < plan.shellKeyframes.length; idx += 1) {
      const shellScale = parseScalePair(plan.shellKeyframes[idx]?.transform);
      const contentScale = parseScalePair(contentFrames[idx]?.transform);
      expect(Math.abs(shellScale.sx * contentScale.sx - 1)).toBeLessThan(
        MOTION_UNIT_CONSTANTS.COUNTER_SCALE_TOLERANCE,
      );
      expect(Math.abs(shellScale.sy * contentScale.sy - 1)).toBeLessThan(
        MOTION_UNIT_CONSTANTS.COUNTER_SCALE_TOLERANCE,
      );
    }

    const extremeDelta = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.EXTREME_SHRINK_FIRST_RECT,
      MOTION_UNIT_CONSTANTS.EXTREME_SHRINK_LAST_RECT,
    );
    const extremePlan = buildWidgetFlipKeyframes(extremeDelta, "resize");
    const firstContentScale = parseScalePair(extremePlan.contentKeyframes?.[0]?.transform);
    expect(firstContentScale.sx).toBeLessThanOrEqual(
      MOTION_UNIT_CONSTANTS.EXPECTED_MAX_COUNTER_SCALE,
    );
    expect(firstContentScale.sy).toBeLessThanOrEqual(
      MOTION_UNIT_CONSTANTS.EXPECTED_MAX_COUNTER_SCALE,
    );
    expect(firstContentScale.sx).toBe(MOTION_UNIT_CONSTANTS.EXPECTED_MAX_COUNTER_SCALE);
  });

  it("builds 2-frame shell-only keyframes without content counter-scale when isGridResized is false and clamps >= 0.2", () => {
    const dragDelta = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.DRAG_SETTLE_FIRST_RECT,
      MOTION_UNIT_CONSTANTS.DRAG_SETTLE_LAST_RECT,
    );
    expect(dragDelta.isResized).toBe(true);
    expect(classifyWidgetMotion(dragDelta, true, false)).toBe("settle");
    expect(classifyWidgetMotion(dragDelta, false, false)).toBe("reflow");

    const settlePlan = buildWidgetFlipKeyframes(dragDelta, "settle", false);
    expect(settlePlan.durationMs).toBe(MOTION_UNIT_CONSTANTS.EXPECTED_SETTLE_MS);
    expect(settlePlan.easing).toBe(MOTION_UNIT_CONSTANTS.EXPECTED_SETTLE_EASING);
    expect(settlePlan.shellKeyframes).toHaveLength(
      MOTION_UNIT_CONSTANTS.EXPECTED_TRANSLATE_KEYFRAME_COUNT,
    );
    expect(settlePlan.contentKeyframes).toBeNull();
    expect(parseScalePair(settlePlan.shellKeyframes[0]?.transform)).toEqual({
      sx: MOTION_UNIT_CONSTANTS.EXPECTED_DRAG_SETTLE_SCALE,
      sy: MOTION_UNIT_CONSTANTS.EXPECTED_DRAG_SETTLE_SCALE,
    });
    expect(parseScalePair(settlePlan.shellKeyframes[1]?.transform)).toEqual({
      sx: 1,
      sy: 1,
    });

    const extremeDelta = computeFlipDelta(
      MOTION_UNIT_CONSTANTS.EXTREME_SHRINK_FIRST_RECT,
      MOTION_UNIT_CONSTANTS.EXTREME_SHRINK_LAST_RECT,
    );
    const clampedPlan = buildWidgetFlipKeyframes(extremeDelta, "settle", false);
    expect(clampedPlan.shellKeyframes).toHaveLength(
      MOTION_UNIT_CONSTANTS.EXPECTED_TRANSLATE_KEYFRAME_COUNT,
    );
    expect(clampedPlan.contentKeyframes).toBeNull();
    const clampedScale = parseScalePair(clampedPlan.shellKeyframes[0]?.transform);
    expect(clampedScale.sx).toBe(MOTION_UNIT_CONSTANTS.EXPECTED_CLAMPED_SHELL_SCALE);
    expect(clampedScale.sy).toBe(MOTION_UNIT_CONSTANTS.EXPECTED_CLAMPED_SHELL_SCALE);
  });

  it("evaluates isReducedMotionActive from theme flag and prefers-reduced-motion media query", () => {
    const restoreFalse = stubMatchMedia(false);
    try {
      expect(isReducedMotionActive(true)).toBe(true);
      expect(isReducedMotionActive(false)).toBe(false);
    } finally {
      restoreFalse();
    }

    const restoreTrue = stubMatchMedia(true);
    try {
      expect(isReducedMotionActive(false)).toBe(true);
      expect(isReducedMotionActive(true)).toBe(true);
    } finally {
      restoreTrue();
    }
  });
});

describe("useAnimatedPresence and useAnimatedSnapshot exit retention hooks", () => {
  afterEach(() => {
    vi.useRealTimers();
    vi.restoreAllMocks();
  });

  it("retains exiting state until timer expires, cancels on mid-exit reopen, and calls onSyncHitRegions", () => {
    vi.useFakeTimers();
    const restoreMedia = stubMatchMedia(false);
    const onSync = vi.fn();
    try {
      const { result, rerender } = renderHook(
        ({ isOpen, reduced }: { isOpen: boolean; reduced: boolean }) =>
          useAnimatedPresence(isOpen, MOTION_UNIT_CONSTANTS.PRESENCE_EXIT_MS, reduced, onSync),
        { initialProps: { isOpen: false, reduced: false } },
      );
      expect(result.current).toEqual({ isMounted: false, isExiting: false });
      expect(onSync).toHaveBeenCalledTimes(0);

      rerender({ isOpen: true, reduced: false });
      expect(result.current).toEqual({ isMounted: true, isExiting: false });
      expect(onSync).toHaveBeenCalledTimes(1);

      rerender({ isOpen: false, reduced: false });
      expect(result.current).toEqual({ isMounted: true, isExiting: true });
      expect(onSync).toHaveBeenCalledTimes(2);

      act(() => {
        vi.advanceTimersByTime(MOTION_UNIT_CONSTANTS.PRESENCE_REOPEN_MID_MS);
      });
      expect(result.current).toEqual({ isMounted: true, isExiting: true });

      rerender({ isOpen: true, reduced: false });
      expect(result.current).toEqual({ isMounted: true, isExiting: false });
      expect(onSync).toHaveBeenCalledTimes(3);

      act(() => {
        vi.advanceTimersByTime(MOTION_UNIT_CONSTANTS.PRESENCE_EXIT_MS);
      });
      expect(result.current).toEqual({ isMounted: true, isExiting: false });

      rerender({ isOpen: false, reduced: false });
      act(() => {
        vi.advanceTimersByTime(MOTION_UNIT_CONSTANTS.PRESENCE_BEFORE_EXIT_MS);
      });
      expect(result.current).toEqual({ isMounted: true, isExiting: true });

      act(() => {
        vi.advanceTimersByTime(MOTION_UNIT_CONSTANTS.PRESENCE_STEP_MS);
      });
      expect(result.current).toEqual({ isMounted: false, isExiting: false });
    } finally {
      restoreMedia();
    }
  });

  it("unmounts useAnimatedPresence immediately under reducedMotion", () => {
    vi.useFakeTimers();
    const restoreMedia = stubMatchMedia(false);
    const onSync = vi.fn();
    try {
      const { result, rerender } = renderHook(
        ({ isOpen, reduced }: { isOpen: boolean; reduced: boolean }) =>
          useAnimatedPresence(isOpen, MOTION_UNIT_CONSTANTS.PRESENCE_EXIT_MS, reduced, onSync),
        { initialProps: { isOpen: true, reduced: true } },
      );
      rerender({ isOpen: false, reduced: true });
      expect(result.current).toEqual({ isMounted: false, isExiting: false });
      expect(onSync).toHaveBeenCalledTimes(1);
    } finally {
      restoreMedia();
    }
  });

  it("retains useAnimatedSnapshot on exit, cancels on reopen, expires on time, and skips delay on reducedMotion", () => {
    vi.useFakeTimers();
    const restoreMedia = stubMatchMedia(false);
    const onSync = vi.fn();
    try {
      const { result, rerender } = renderHook(
        ({ value, reduced }: { value: SnapshotEntry | null; reduced: boolean }) =>
          useAnimatedSnapshot(value, MOTION_UNIT_CONSTANTS.PRESENCE_EXIT_MS, reduced, onSync),
        {
          initialProps: {
            value: MOTION_UNIT_CONSTANTS.SNAPSHOT_FIRST_VALUE as SnapshotEntry | null,
            reduced: false,
          },
        },
      );
      rerender({ value: null, reduced: false });
      expect(result.current).toEqual({
        snapshot: MOTION_UNIT_CONSTANTS.SNAPSHOT_FIRST_VALUE,
        isExiting: true,
      });
      expect(onSync).toHaveBeenCalledTimes(1);

      act(() => {
        vi.advanceTimersByTime(MOTION_UNIT_CONSTANTS.PRESENCE_REOPEN_MID_MS);
      });
      rerender({
        value: MOTION_UNIT_CONSTANTS.SNAPSHOT_SECOND_VALUE,
        reduced: false,
      });
      expect(result.current).toEqual({
        snapshot: MOTION_UNIT_CONSTANTS.SNAPSHOT_SECOND_VALUE,
        isExiting: false,
      });
      act(() => {
        vi.advanceTimersByTime(MOTION_UNIT_CONSTANTS.PRESENCE_EXIT_MS);
      });
      expect(result.current.snapshot).toEqual(MOTION_UNIT_CONSTANTS.SNAPSHOT_SECOND_VALUE);

      rerender({ value: null, reduced: false });
      act(() => {
        vi.advanceTimersByTime(MOTION_UNIT_CONSTANTS.PRESENCE_BEFORE_EXIT_MS);
      });
      expect(result.current.isExiting).toBe(true);
      act(() => {
        vi.advanceTimersByTime(MOTION_UNIT_CONSTANTS.PRESENCE_STEP_MS);
      });
      expect(result.current).toEqual({ snapshot: null, isExiting: false });

      rerender({
        value: MOTION_UNIT_CONSTANTS.SNAPSHOT_FIRST_VALUE,
        reduced: true,
      });
      rerender({ value: null, reduced: true });
      expect(result.current).toEqual({ snapshot: null, isExiting: false });
    } finally {
      restoreMedia();
    }
  });
});

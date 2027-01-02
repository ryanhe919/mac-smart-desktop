// 覆盖 AssistantProposalChips、widgetMotion、useWidgetLayoutMotion 与 SnapPreviewGhost 全分支测试。
import type { AssistantSuggestedAction, GridRect } from "@bridge/types";
import { AssistantProposalChips } from "@features/prompt-bar/AssistantProposalChips";
import { ASSISTANT_THREAD_CONSTANTS } from "@features/prompt-bar/constants";
import { SnapPreviewGhost } from "@layout/SnapPreviewGhost";
import { LAYOUT_CONSTANTS, MOTION_BEZIER_CURVES } from "@layout/constants";
import {
  type UseWidgetLayoutMotionParams,
  useWidgetLayoutMotion,
} from "@layout/useWidgetLayoutMotion";
import {
  type MotionRect,
  buildWidgetFlipKeyframes,
  classifyWidgetMotion,
  computeFlipDelta,
  evaluateCubicBezier,
  formatCubicBezierCss,
  isReducedMotionActive,
  lerpMotionRect,
  readMotionRect,
} from "@layout/widgetMotion";
import { act, cleanup, fireEvent, render, renderHook, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

const SAMPLE_PROPOSALS: readonly AssistantSuggestedAction[] = [
  { label: "提案一", prompt: "prompt-1" },
  { label: "提案二", prompt: "prompt-2" },
  { label: "提案三", prompt: "prompt-3" },
  { label: "提案四超限", prompt: "prompt-4" },
]; // 包含超过上限条目的助手创意提案夹具

/** 构造模拟的 DOMRect 几何矩形。 */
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

/** 创建可控完成与取消钩子的 Web Animations API 模拟动画实例。 */
function createFakeAnimation(currentTime: number | null = 40) {
  const anim: {
    currentTime: number | null;
    cancel: ReturnType<typeof vi.fn>;
    onfinish: (() => void) | null;
    oncancel: (() => void) | null;
  } = {
    currentTime,
    cancel: vi.fn(),
    onfinish: null,
    oncancel: null,
  };
  return anim;
}

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("AssistantProposalChips 空态、上限截断、禁用态、点击与退场惰性态测试", () => {
  it("空数组返回 null，正常态截断至 3 枚胶囊并支持点击、禁用与退场惰性渲染", () => {
    const onSelect = vi.fn();
    const { container, rerender } = render(
      <AssistantProposalChips
        suggestions={[]}
        isBusy={false}
        isExiting={false}
        onSelectProposal={onSelect}
      />,
    );
    expect(container.firstChild).toBeNull();

    rerender(
      <AssistantProposalChips
        suggestions={SAMPLE_PROPOSALS}
        isBusy={false}
        isExiting={false}
        onSelectProposal={onSelect}
      />,
    );
    expect(
      screen.getByRole("group", {
        name: ASSISTANT_THREAD_CONSTANTS.PROPOSALS_ARIA_LABEL,
      }),
    ).toBeTruthy();
    expect(screen.getAllByRole("button")).toHaveLength(
      ASSISTANT_THREAD_CONSTANTS.MAX_PROPOSAL_CHIPS,
    );
    expect(screen.queryByText("提案四超限")).toBeNull();

    fireEvent.click(
      screen.getByRole("button", {
        name: `${ASSISTANT_THREAD_CONSTANTS.PROPOSAL_CHIP_ARIA_PREFIX}提案二`,
      }),
    );
    expect(onSelect).toHaveBeenCalledWith("prompt-2");

    rerender(
      <AssistantProposalChips
        suggestions={SAMPLE_PROPOSALS}
        isBusy={true}
        isExiting={false}
        onSelectProposal={onSelect}
      />,
    );
    for (const btn of screen.getAllByRole("button")) {
      expect((btn as HTMLButtonElement).disabled).toBe(true);
    }

    rerender(
      <AssistantProposalChips suggestions={SAMPLE_PROPOSALS} isBusy={false} isExiting={false} />,
    );
    for (const btn of screen.getAllByRole("button")) {
      expect((btn as HTMLButtonElement).disabled).toBe(true);
    }

    rerender(
      <AssistantProposalChips
        suggestions={SAMPLE_PROPOSALS}
        isBusy={false}
        isExiting={true}
        onSelectProposal={onSelect}
      />,
    );
    expect(screen.queryByRole("group")).toBeNull();
    expect(screen.queryAllByRole("button")).toHaveLength(0);
    expect(screen.getByText("提案一")).toBeTruthy();
  });
});

describe("widgetMotion 贝塞尔求值、FLIP 差量、关键帧与减弱动效纯函数全分支测试", () => {
  it("覆盖贝塞尔端点/牛顿迭代/零斜率二分兜底、矩形插值与极小尺寸过滤", () => {
    expect(evaluateCubicBezier(-0.2, 0.2, 0.8, 0.2, 1)).toBe(0);
    expect(evaluateCubicBezier(1.5, 0.2, 0.8, 0.2, 1)).toBe(1);
    const mid = evaluateCubicBezier(0.5, 0.22, 1, 0.36, 1);
    expect(mid).toBeGreaterThan(0.5);
    const bisectedLow = evaluateCubicBezier(0.0005, 0, 0, 0, 1);
    const bisectedHigh = evaluateCubicBezier(0.9995, 1, 1, 1, 0);
    expect(bisectedLow).toBeGreaterThan(0);
    expect(bisectedHigh).toBeLessThan(1);

    const lerped = lerpMotionRect(
      { left: 0, top: 10, width: 0, height: 0 },
      { left: 100, top: 50, width: 0, height: 0 },
      0.5,
    );
    expect(lerped.left).toBe(50);
    expect(lerped.width).toBe(LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX);
    expect(lerped.height).toBe(LAYOUT_CONSTANTS.MIN_REGION_DIMENSION_PX);

    const zeroDelta = computeFlipDelta(
      { left: 0, top: 0, width: 0, height: 100 },
      { left: 50, top: 50, width: 100, height: 100 },
    );
    expect(zeroDelta.isChanged).toBe(false);

    const jitterDelta = computeFlipDelta(
      { left: 10, top: 20, width: 200, height: 100 },
      { left: 10.1, top: 20.1, width: 200.01, height: 100.01 },
    );
    expect(jitterDelta.isChanged).toBe(false);
    expect(classifyWidgetMotion(jitterDelta, false)).toBe("none");
  });

  it("覆盖 reflow / settle / resize 关键帧生成、mediaQuery 减弱动效检测与 DOM 矩形读取", () => {
    const moveOnly = computeFlipDelta(
      { left: 0, top: 0, width: 200, height: 100 },
      { left: 80, top: 0, width: 200, height: 100 },
    );
    expect(classifyWidgetMotion(moveOnly, false, false)).toBe("reflow");
    expect(classifyWidgetMotion(moveOnly, true, false)).toBe("settle");
    const reflowPlan = buildWidgetFlipKeyframes(moveOnly, "reflow", false);
    expect(reflowPlan.contentKeyframes).toBeNull();
    expect(reflowPlan.shellKeyframes).toHaveLength(2);
    expect(reflowPlan.easing).toBe(formatCubicBezierCss(MOTION_BEZIER_CURVES.REFLOW));

    const nonePlan = buildWidgetFlipKeyframes(moveOnly, "none", false);
    expect(nonePlan.shellKeyframes).toEqual([]);
    expect(nonePlan.durationMs).toBe(0);

    const resizedDelta = computeFlipDelta(
      { left: 10, top: 20, width: 160, height: 80 },
      { left: 50, top: 60, width: 320, height: 160 },
    );
    expect(classifyWidgetMotion(resizedDelta, false, true)).toBe("resize");
    const sampledPlan = buildWidgetFlipKeyframes(resizedDelta, "resize", true);
    expect(sampledPlan.contentKeyframes).not.toBeNull();
    expect(sampledPlan.shellKeyframes.length).toBe(LAYOUT_CONSTANTS.MOTION_SAMPLE_STEPS + 1);

    const simpleScaledPlan = buildWidgetFlipKeyframes(resizedDelta, "settle", false);
    expect(simpleScaledPlan.contentKeyframes).toBeNull();
    expect(simpleScaledPlan.shellKeyframes[0]?.transform).toContain("scale(");

    expect(isReducedMotionActive(true)).toBe(true);
    const origMatchMedia = window.matchMedia;
    Object.defineProperty(window, "matchMedia", {
      configurable: true,
      value: vi.fn().mockReturnValue({ matches: true }),
    });
    expect(isReducedMotionActive(false)).toBe(true);
    Object.defineProperty(window, "matchMedia", {
      configurable: true,
      value: undefined,
    });
    expect(isReducedMotionActive(false)).toBe(false);
    Object.defineProperty(window, "matchMedia", {
      configurable: true,
      value: origMatchMedia,
    });

    const el = document.createElement("div");
    vi.spyOn(el, "getBoundingClientRect").mockReturnValue(makeRect(12, 34, 200, 120));
    expect(readMotionRect(el)).toEqual({
      left: 12,
      top: 34,
      width: 200,
      height: 120,
    });
  });
});

describe("useWidgetLayoutMotion 与 SnapPreviewGhost 动画生命周期、取消与降级测试", () => {
  it("useWidgetLayoutMotion 覆盖空壳、拖拽松手归位、网格重排、减弱动效取消与 ResizeObserver 静默同步", () => {
    const containerEl = document.createElement("div");
    const shellEl = document.createElement("div");
    const motionEl = document.createElement("div");
    const contentEl = document.createElement("div");

    let containerRect = makeRect(0, 0, 1200, 800);
    let shellRect = makeRect(20, 20, 300, 200);
    vi.spyOn(containerEl, "getBoundingClientRect").mockImplementation(() => containerRect);
    vi.spyOn(shellEl, "getBoundingClientRect").mockImplementation(() => shellRect);

    const animations: ReturnType<typeof createFakeAnimation>[] = [];
    const animateMock = vi.fn(() => {
      const anim = createFakeAnimation(50);
      animations.push(anim);
      return anim as unknown as Animation;
    });
    motionEl.animate = animateMock as unknown as HTMLDivElement["animate"];
    contentEl.animate = animateMock as unknown as HTMLDivElement["animate"];

    let resizeCb: ResizeObserverCallback | null = null;
    const origResizeObserver = globalThis.ResizeObserver;
    class MockResizeObserver {
      constructor(cb: ResizeObserverCallback) {
        resizeCb = cb;
      }
      observe() {}
      unobserve() {}
      disconnect() {}
    }
    globalThis.ResizeObserver = MockResizeObserver as unknown as typeof ResizeObserver;

    const onSync = vi.fn();
    const onSetDragging = vi.fn();
    const refs = {
      gridContainerRef: { current: containerEl },
      shellRef: { current: shellEl as HTMLDivElement | null },
      motionRef: { current: motionEl },
      contentRef: { current: contentEl },
    };

    try {
      const initialMotionProps: Partial<UseWidgetLayoutMotionParams> & {
        grid: GridRect;
      } = {
        grid: { x: 0, y: 0, w: 4, h: 2 },
      };
      const { result, rerender, unmount } = renderHook(
        (p: Partial<UseWidgetLayoutMotionParams> & { grid: GridRect }) =>
          useWidgetLayoutMotion({
            ...refs,
            isInteracting: false,
            dragOffset: null,
            resizeSize: null,
            reducedMotion: false,
            onSyncHitRegions: onSync,
            onSetDragging,
            ...p,
          }),
        { initialProps: initialMotionProps },
      );

      expect(result.current.motionKind).toBe("none");

      shellRect = makeRect(180, 20, 300, 200);
      rerender({ grid: { x: 2, y: 0, w: 4, h: 2 } });
      expect(result.current.motionKind).toBe("reflow");
      expect(result.current.isRelocating).toBe(true);
      expect(onSync).toHaveBeenCalledTimes(1);

      act(() => {
        animations[0]?.onfinish?.();
      });
      expect(result.current.motionKind).toBe("none");

      rerender({ grid: { x: 3, y: 0, w: 4, h: 2 } });
      expect(result.current.motionKind).toBe("none");

      shellRect = makeRect(220, 60, 300, 200);
      rerender({
        grid: { x: 3, y: 0, w: 4, h: 2 },
        isInteracting: true,
        dragOffset: { dx: 40, dy: 40 },
      });
      act(() => {
        resizeCb?.([], {} as ResizeObserver);
      });
      shellRect = makeRect(260, 80, 300, 200);
      rerender({
        grid: { x: 4, y: 1, w: 4, h: 2 },
        isInteracting: false,
        dragOffset: null,
      });
      expect(onSetDragging).toHaveBeenCalledWith(false);
      expect(result.current.motionKind).toBe("settle");

      const settleAnim = animations[animations.length - 1];
      rerender({ grid: { x: 4, y: 1, w: 4, h: 2 }, reducedMotion: true });
      act(() => {
        settleAnim?.onfinish?.();
      });
      expect(result.current.motionKind).toBe("none");

      containerRect = makeRect(0, 0, 1400, 900);
      act(() => {
        resizeCb?.([], {} as ResizeObserver);
      });

      shellRect = makeRect(260, 80, 420, 300);
      rerender({ grid: { x: 4, y: 1, w: 6, h: 3 }, reducedMotion: true });
      expect(result.current.motionKind).toBe("none");

      refs.shellRef.current = null;
      act(() => {
        resizeCb?.([], {} as ResizeObserver);
      });
      rerender({ grid: { x: 5, y: 1, w: 6, h: 3 }, reducedMotion: false });
      unmount();
    } finally {
      globalThis.ResizeObserver = origResizeObserver;
    }
  });

  it("SnapPreviewGhost 覆盖空态、双相位脉冲、跨格滑行中断与减弱动效降级", () => {
    let rect: MotionRect = { left: 10, top: 10, width: 200, height: 120 };
    vi.spyOn(HTMLElement.prototype, "getBoundingClientRect").mockImplementation(() =>
      makeRect(rect.left, rect.top, rect.width, rect.height),
    );
    const animations: ReturnType<typeof createFakeAnimation>[] = [];
    HTMLElement.prototype.animate = vi.fn(() => {
      const anim = createFakeAnimation(40);
      animations.push(anim);
      return anim as unknown as Animation;
    }) as unknown as HTMLElement["animate"];

    const { container, rerender, unmount } = render(
      <SnapPreviewGhost preview={null} reducedMotion={false} />,
    );
    expect(container.firstChild).toBeNull();

    rerender(<SnapPreviewGhost preview={{ x: 0, y: 0, w: 4, h: 2 }} reducedMotion={false} />);
    expect(document.querySelector('[data-snap-size="4×2"]')).not.toBeNull();

    rect = { left: 220, top: 10, width: 200, height: 120 };
    rerender(<SnapPreviewGhost preview={{ x: 4, y: 0, w: 4, h: 2 }} reducedMotion={false} />);
    expect(document.querySelector(".sd-snap-ghost--pulse")).not.toBeNull();
    expect(animations).toHaveLength(1);

    rect = { left: 220, top: 160, width: 320, height: 220 };
    rerender(<SnapPreviewGhost preview={{ x: 4, y: 2, w: 6, h: 3 }} reducedMotion={false} />);
    expect(document.querySelector(".sd-snap-ghost--pulse-alt")).not.toBeNull();
    expect(animations[0]?.cancel).toHaveBeenCalledTimes(1);
    expect(animations).toHaveLength(2);
    act(() => {
      animations[1]?.onfinish?.();
    });

    rect = { left: 10, top: 160, width: 320, height: 220 };
    rerender(<SnapPreviewGhost preview={{ x: 0, y: 2, w: 6, h: 3 }} reducedMotion={true} />);
    expect(animations).toHaveLength(2);

    rerender(<SnapPreviewGhost preview={{ x: 0, y: 2, w: 6, h: 3 }} reducedMotion={false} />);
    rerender(<SnapPreviewGhost preview={{ x: 1, y: 2, w: 6, h: 3 }} reducedMotion={false} />);
    expect(animations).toHaveLength(2);

    const savedAnimate = HTMLElement.prototype.animate;
    Object.defineProperty(HTMLElement.prototype, "animate", {
      configurable: true,
      value: undefined,
    });
    rect = { left: 90, top: 160, width: 320, height: 220 };
    rerender(<SnapPreviewGhost preview={{ x: 2, y: 2, w: 6, h: 3 }} reducedMotion={false} />);
    Object.defineProperty(HTMLElement.prototype, "animate", {
      configurable: true,
      value: savedAnimate,
    });

    rerender(<SnapPreviewGhost preview={null} reducedMotion={false} />);
    expect(container.firstChild).toBeNull();
    unmount();
  });
});

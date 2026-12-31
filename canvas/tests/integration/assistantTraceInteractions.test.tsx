// 验证 Live 态轨迹中的 Rust 插件锻造秒表、光标排他性与多步流式自动滚底近底守卫交互。
import { AssistantExecutionTrace } from "@features/prompt-bar/AssistantExecutionTrace";
import type { AssistantLiveExecutionStep } from "@store/assistantState";
import { act, cleanup, fireEvent, render } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { TRACE_INTEGRATION_CONSTANTS as TC } from "./traceConstants";

/** 构造单步实时轨迹样本对象以精简流式交互回归测试用例。 */
function makeLiveStep(
  stepIndex: number,
  title: string,
  thinking: string,
  status: AssistantLiveExecutionStep["status"],
): AssistantLiveExecutionStep {
  return {
    stepIndex,
    title,
    thinking,
    status,
    toolCalls: [],
    logs: [],
  };
}

/** 为测试滚动容器挂载可控 scrollHeight、clientHeight 与 scrollTo 监听桩。 */
function attachScrollMetrics(
  node: HTMLElement,
  initial: { scrollHeight: number; clientHeight: number; scrollTop: number },
) {
  let currentHeight = initial.scrollHeight;
  let currentTop = initial.scrollTop;
  Object.defineProperty(node, "scrollHeight", {
    configurable: true,
    get: () => currentHeight,
  });
  Object.defineProperty(node, "clientHeight", {
    configurable: true,
    get: () => initial.clientHeight,
  });
  Object.defineProperty(node, "scrollTop", {
    configurable: true,
    get: () => currentTop,
    set: (next: number) => {
      currentTop = next;
    },
  });
  const scrollToSpy = vi.fn((options?: ScrollToOptions | number) => {
    if (typeof options === "object" && options !== null && typeof options.top === "number") {
      currentTop = options.top;
    }
  });
  node.scrollTo = scrollToSpy as unknown as typeof node.scrollTo;
  return {
    scrollToSpy,
    setScrollHeight: (next: number) => {
      currentHeight = next;
    },
    setScrollTop: (next: number) => {
      currentTop = next;
    },
  };
}

describe("AssistantExecutionTrace Rust Forge stopwatch, cursor guard, and auto-scroll", () => {
  afterEach(() => {
    vi.useRealTimers();
    cleanup();
  });

  it("renders Rust Forge stage label and ticking stopwatch for running design_rust_plugin_widget", () => {
    vi.useFakeTimers();
    const liveSteps: AssistantLiveExecutionStep[] = [
      {
        ...makeLiveStep(0, TC.LIVE_STEP_TITLE_2, TC.LIVE_STEP_THINKING_2, "running"),
        toolCalls: [
          {
            callId: "c-rust-forge",
            tool: "design_rust_plugin_widget",
            status: "running",
            summary: TC.RUST_FORGE_RUNNING_SUMMARY,
            affectedWidgetIds: [],
          },
        ],
      },
    ];
    const { container } = render(
      <AssistantExecutionTrace
        isLive={true}
        liveSteps={liveSteps}
        liveThinkingMessage={TC.RUST_FORGE_RUNNING_SUMMARY}
        reducedMotion={false}
      />,
    );

    const rustRow = container.querySelector(TC.RUST_PLUGIN_TOOL_SELECTOR);
    expect(rustRow).not.toBeNull();
    const metaNode = rustRow?.querySelector(TC.TOOL_META_SELECTOR);
    expect(metaNode?.textContent).toContain(TC.RUST_FORGE_EXPECTED_STAGE);
    expect(metaNode?.textContent).toContain(TC.RUST_FORGE_INITIAL_TIMER);

    act(() => {
      vi.advanceTimersByTime(TC.RUST_FORGE_TICK_ADVANCE_MS);
    });
    expect(metaNode?.textContent).toContain(TC.RUST_FORGE_EXPECTED_STAGE);
    expect(metaNode?.textContent).toContain(TC.RUST_FORGE_TICKED_TIMER);
  });

  it("shows cursor only on active running last step and hides it on completed or settled steps", () => {
    const completedStep = makeLiveStep(
      0,
      TC.LIVE_STEP_TITLE_1,
      TC.LIVE_STEP_THINKING_1,
      "completed",
    );
    const runningStep = makeLiveStep(1, TC.LIVE_STEP_TITLE_2, TC.LIVE_STEP_THINKING_2, "running");
    const { container, rerender } = render(
      <AssistantExecutionTrace
        isLive={true}
        liveSteps={[completedStep]}
        liveThinkingMessage={null}
        reducedMotion={false}
      />,
    );
    expect(container.querySelectorAll(TC.CURSOR_SELECTOR)).toHaveLength(0);

    rerender(
      <AssistantExecutionTrace
        isLive={true}
        liveSteps={[completedStep, runningStep]}
        liveThinkingMessage={TC.LIVE_STEP_TITLE_2}
        reducedMotion={false}
      />,
    );
    expect(container.querySelectorAll(TC.CURSOR_SELECTOR)).toHaveLength(1);
    const thinkingBlocks = container.querySelectorAll(TC.THINKING_BOX_SELECTOR);
    expect(thinkingBlocks[0]?.querySelector(TC.CURSOR_SELECTOR)).toBeNull();
    expect(thinkingBlocks[1]?.querySelector(TC.CURSOR_SELECTOR)).not.toBeNull();

    rerender(
      <AssistantExecutionTrace
        isLive={false}
        steps={[
          {
            stepIndex: 0,
            title: TC.LATEST_STEP_TITLE,
            thinking: TC.LATEST_STEP_THINKING,
            status: "completed",
            durationMs: TC.STEP_DURATION_MS,
            toolCalls: [],
          },
        ]}
        defaultExpanded={true}
        reducedMotion={false}
      />,
    );
    expect(container.querySelectorAll(TC.CURSOR_SELECTOR)).toHaveLength(0);
  });

  it("auto-scrolls trace body during multi-step streaming and pauses after manual scroll-up", () => {
    const stepOne = makeLiveStep(0, TC.LIVE_STEP_TITLE_1, TC.LIVE_STEP_THINKING_1, "running");
    const stepTwo = makeLiveStep(1, TC.LIVE_STEP_TITLE_2, TC.LIVE_STEP_THINKING_2, "running");
    const stepThree = makeLiveStep(2, TC.LIVE_STEP_TITLE_3, TC.LIVE_STEP_THINKING_3, "running");
    const { container, rerender } = render(
      <AssistantExecutionTrace
        isLive={true}
        liveSteps={[stepOne]}
        liveThinkingMessage={TC.LIVE_STEP_TITLE_1}
        reducedMotion={false}
      />,
    );

    const traceBody = container.querySelector<HTMLDivElement>(TC.TRACE_BODY_SELECTOR);
    expect(traceBody).not.toBeNull();
    if (traceBody === null) {
      return;
    }
    const metrics = attachScrollMetrics(traceBody, {
      scrollHeight: TC.AUTOSCROLL_HEIGHT_STEP_1,
      clientHeight: TC.AUTOSCROLL_CLIENT_HEIGHT,
      scrollTop: TC.AUTOSCROLL_HEIGHT_STEP_1 - TC.AUTOSCROLL_CLIENT_HEIGHT,
    });

    metrics.setScrollHeight(TC.AUTOSCROLL_HEIGHT_STEP_2);
    rerender(
      <AssistantExecutionTrace
        isLive={true}
        liveSteps={[{ ...stepOne, status: "completed" }, stepTwo]}
        liveThinkingMessage={TC.LIVE_STEP_TITLE_2}
        reducedMotion={false}
      />,
    );
    expect(metrics.scrollToSpy).toHaveBeenLastCalledWith({
      top: TC.AUTOSCROLL_HEIGHT_STEP_2,
      behavior: "auto",
    });

    const callsBeforeScrollUp = metrics.scrollToSpy.mock.calls.length;
    metrics.setScrollTop(TC.AUTOSCROLL_USER_SCROLLED_UP_TOP);
    fireEvent.scroll(traceBody);
    metrics.setScrollHeight(TC.AUTOSCROLL_HEIGHT_STEP_3);
    rerender(
      <AssistantExecutionTrace
        isLive={true}
        liveSteps={[
          { ...stepOne, status: "completed" },
          { ...stepTwo, thinking: `${TC.LIVE_STEP_THINKING_2}追加流式思考` },
        ]}
        liveThinkingMessage={TC.LIVE_STEP_TITLE_2}
        reducedMotion={false}
      />,
    );
    expect(metrics.scrollToSpy).toHaveBeenCalledTimes(callsBeforeScrollUp);

    metrics.setScrollTop(TC.AUTOSCROLL_NEAR_BOTTOM_TOP);
    fireEvent.scroll(traceBody);
    metrics.setScrollHeight(TC.AUTOSCROLL_HEIGHT_STEP_4);
    rerender(
      <AssistantExecutionTrace
        isLive={true}
        liveSteps={[
          { ...stepOne, status: "completed" },
          { ...stepTwo, status: "completed" },
          stepThree,
        ]}
        liveThinkingMessage={TC.LIVE_STEP_TITLE_3}
        reducedMotion={false}
      />,
    );
    expect(metrics.scrollToSpy).toHaveBeenLastCalledWith({
      top: TC.AUTOSCROLL_HEIGHT_STEP_4,
      behavior: "auto",
    });
  });
});

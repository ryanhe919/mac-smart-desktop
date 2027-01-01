// 验证 Live 态轨迹中的 Rust 插件锻造秒表、光标排他性与多步流式自动滚底近底守卫交互。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeEventMap,
  type BridgeEventTopic,
  type BridgeMethodMap,
  type BridgeMethodName,
  type TimestampMs,
  createMockBridge,
} from "@bridge/index";
import { AssistantExecutionTrace } from "@features/prompt-bar/AssistantExecutionTrace";
import { AssistantToolChips } from "@features/prompt-bar/AssistantToolChips";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import type { AssistantLiveExecutionStep } from "@store/assistantState";
import { act, cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { App } from "../../src/App";
import { BRIDGE_INTEGRATION_CONSTANTS } from "./constants";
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

/** 构造 edit_rust_plugin_widget 的实时进度事件载荷样本。 */
function makeEditPluginProgressPayload(
  sessionId: string,
  phase: "tool_running" | "tool_done",
  message: string,
): BridgeEventMap["assistant.progress"] {
  return {
    sessionId,
    turnId: TC.EDIT_PLUGIN_PROGRESS_TURN_ID,
    phase,
    stepIndex: 1,
    tool: "edit_rust_plugin_widget",
    callId: TC.EDIT_PLUGIN_PROGRESS_CALL_ID,
    message,
    errorCode: null,
  };
}

/** 订阅单类 Bridge 事件回调的函数签名类型。 */
type TraceEventListener<T extends BridgeEventTopic> = (
  payload: BridgeEventMap[T],
  ts: TimestampMs,
) => void;

/** 构造捕获助手会话标识并允许在请求挂起期推送 edit_rust_plugin_widget 进度的测试 Bridge。 */
function createProgressEmittingBridge(): {
  client: BridgeClient;
  setHudMode: () => void;
  finishPendingSend: () => void;
} {
  const inner = createMockBridge();
  const listeners = new Set<TraceEventListener<"assistant.progress">>();
  let releaseSend: (() => void) | null = null;
  const emitProgress = (payload: BridgeEventMap["assistant.progress"]) => {
    for (const listener of listeners) {
      listener(payload, Date.now());
    }
  };
  const client: BridgeClient = {
    ...inner,
    request: async <M extends BridgeMethodName>(
      method: M,
      params: BridgeMethodMap[M]["params"],
    ) => {
      if (method === BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE) {
        const { sessionId } = params as BridgeMethodMap["assistant.sendMessage"]["params"];
        emitProgress(
          makeEditPluginProgressPayload(sessionId, "tool_running", TC.RUST_FORGE_RUNNING_SUMMARY),
        );
        await new Promise<void>((resolve) => {
          releaseSend = resolve;
        });
        emitProgress(
          makeEditPluginProgressPayload(sessionId, "tool_done", TC.RUST_PLUGIN_EDIT_LABEL),
        );
      }
      return inner.request(method, params);
    },
    subscribe: <T extends BridgeEventTopic>(topic: T, handler: TraceEventListener<T>) => {
      if (topic === BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS) {
        listeners.add(handler as TraceEventListener<"assistant.progress">);
      }
      const unsubscribe = inner.subscribe(topic, handler);
      return () => {
        if (topic === BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS) {
          listeners.delete(handler as TraceEventListener<"assistant.progress">);
        }
        unsubscribe();
      };
    },
  };
  return {
    client,
    setHudMode: () => inner.mockControls?.setWindowMode("hud"),
    finishPendingSend: () => releaseSend?.(),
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

  it("renders label, terminal icon, stage, and stopwatch for edit_rust_plugin_widget in AssistantToolChips", () => {
    vi.useFakeTimers();
    const { container } = render(
      <AssistantToolChips
        isLive={true}
        steps={[
          {
            callId: TC.EDIT_PLUGIN_PROGRESS_CALL_ID,
            tool: "edit_rust_plugin_widget",
            status: "running",
            summary: TC.RUST_FORGE_RUNNING_SUMMARY,
          },
        ]}
      />,
    );
    const chipRow = container.querySelector(TC.RUST_PLUGIN_EDIT_TOOL_SELECTOR);
    expect(chipRow).not.toBeNull();
    expect(chipRow?.querySelector(TC.TOOL_CHIP_LABEL_SELECTOR)?.textContent).toBe(
      TC.RUST_PLUGIN_EDIT_LABEL,
    );
    expect(chipRow?.querySelector(TC.SVG_ICON_SELECTOR)).not.toBeNull();
    const chipMeta = chipRow?.querySelector(TC.TOOL_META_SELECTOR);
    expect(chipMeta?.textContent).toContain(TC.RUST_FORGE_EXPECTED_STAGE);
    expect(chipMeta?.textContent).toContain(TC.RUST_FORGE_INITIAL_TIMER);
    act(() => {
      vi.advanceTimersByTime(TC.RUST_FORGE_TICK_ADVANCE_MS);
    });
    expect(chipMeta?.textContent).toContain(TC.RUST_FORGE_TICKED_TIMER);
  });

  it("renders label, terminal icon, stage, and stopwatch for edit_rust_plugin_widget in AssistantExecutionTrace", () => {
    vi.useFakeTimers();
    const traceSteps: AssistantLiveExecutionStep[] = [
      {
        ...makeLiveStep(0, TC.LIVE_STEP_TITLE_2, TC.LIVE_STEP_THINKING_2, "running"),
        toolCalls: [
          {
            callId: TC.EDIT_PLUGIN_PROGRESS_CALL_ID,
            tool: "edit_rust_plugin_widget",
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
        liveSteps={traceSteps}
        liveThinkingMessage={TC.RUST_FORGE_RUNNING_SUMMARY}
        reducedMotion={false}
      />,
    );
    const traceRow = container.querySelector(TC.RUST_PLUGIN_EDIT_TOOL_SELECTOR);
    expect(traceRow).not.toBeNull();
    expect(traceRow?.querySelector(TC.TOOL_CHIP_LABEL_SELECTOR)?.textContent).toBe(
      TC.RUST_PLUGIN_EDIT_LABEL,
    );
    expect(traceRow?.querySelector(TC.SVG_ICON_SELECTOR)).not.toBeNull();
    const traceMeta = traceRow?.querySelector(TC.TOOL_META_SELECTOR);
    expect(traceMeta?.textContent).toContain(TC.RUST_FORGE_EXPECTED_STAGE);
    expect(traceMeta?.textContent).toContain(TC.RUST_FORGE_INITIAL_TIMER);
    act(() => {
      vi.advanceTimersByTime(TC.RUST_FORGE_TICK_ADVANCE_MS);
    });
    expect(traceMeta?.textContent).toContain(TC.RUST_FORGE_TICKED_TIMER);
  });

  it("activates and clears GhostForgeCard in WidgetGridLayer during edit_rust_plugin_widget progress", async () => {
    const { client, setHudMode, finishPendingSend } = createProgressEmittingBridge();
    const { container } = render(<App bridgeClient={client} />);
    await screen.findByLabelText(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);
    expect(container.querySelector(TC.GHOST_FORGE_CARD_SELECTOR)).toBeNull();

    act(() => {
      setHudMode();
    });
    const input = await screen.findByLabelText(PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL);
    fireEvent.change(input, { target: { value: TC.RUST_PLUGIN_EDIT_LABEL } });
    fireEvent.click(screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL }));

    await waitFor(() => {
      const forgeCard = container.querySelector(TC.GHOST_FORGE_CARD_SELECTOR);
      expect(forgeCard).not.toBeNull();
      expect(forgeCard?.getAttribute(TC.GHOST_FORGE_STEP_ATTR)).toBe(
        TC.GHOST_FORGE_EXPECTED_STEP_4,
      );
    });

    act(() => {
      finishPendingSend();
    });
    await waitFor(() => {
      expect(container.querySelector(TC.GHOST_FORGE_CARD_SELECTOR)).toBeNull();
    });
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

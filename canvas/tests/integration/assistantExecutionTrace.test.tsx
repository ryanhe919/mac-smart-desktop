// 验证对话助手实时流式思考轨迹、持久化折叠展开、折叠态警示外显及无 steps 兼容回退行为。
import { AssistantThreadPanel } from "@features/prompt-bar/AssistantThreadPanel";
import type { AssistantLiveExecutionStep, AssistantThreadMessage } from "@store/assistantState";
import { cleanup, fireEvent, render } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { TRACE_INTEGRATION_CONSTANTS as TC } from "./traceConstants";

/** 构造空操作回调集合以挂载 AssistantThreadPanel 进行轨迹行为断言。 */
function makeThreadCallbacks() {
  return {
    onConfirmLocked: vi.fn(),
    onKeepLocked: vi.fn(),
    onUndoTurn: vi.fn(),
    onResetSession: vi.fn(),
    onCollapse: vi.fn(),
  };
}

/** 构造包含历史警示轮次与最新壁纸轮次的两轮持久化消息夹具。 */
function makeMultiTurnMessages(): AssistantThreadMessage[] {
  return [
    {
      id: "msg-old-assistant",
      role: "assistant",
      content: TC.OLDER_REPLY,
      ts: TC.MSG_TS_OLDER,
      turnId: TC.OLDER_TURN_ID,
      toolCalls: [
        {
          callId: "c-skip",
          tool: "archive_widgets",
          status: "skipped_locked",
          summary: TC.OLDER_SKIPPED_SUMMARY,
          affectedWidgetIds: ["w-project-pods"],
        },
        {
          callId: "c-fail",
          tool: "capture_desktop_snapshot",
          status: "failed",
          summary: TC.OLDER_FAILED_SUMMARY,
          affectedWidgetIds: [],
        },
      ],
      steps: [
        {
          stepIndex: 0,
          title: TC.OLDER_STEP_TITLE,
          thinking: TC.OLDER_STEP_THINKING,
          status: "failed",
          durationMs: TC.STEP_DURATION_MS,
          toolCalls: [
            {
              callId: "c-skip",
              tool: "archive_widgets",
              status: "skipped_locked",
              summary: TC.OLDER_SKIPPED_SUMMARY,
              affectedWidgetIds: ["w-project-pods"],
            },
            {
              callId: "c-fail",
              tool: "capture_desktop_snapshot",
              status: "failed",
              summary: TC.OLDER_FAILED_SUMMARY,
              affectedWidgetIds: [],
            },
          ],
        },
      ],
    },
    {
      id: "msg-latest-assistant",
      role: "assistant",
      content: TC.LATEST_REPLY,
      ts: TC.MSG_TS_LATEST,
      turnId: TC.LATEST_TURN_ID,
      toolCalls: [
        {
          callId: "c-wall",
          tool: "generate_and_apply_wallpaper",
          status: "completed",
          summary: TC.LATEST_TOOL_SUMMARY,
          affectedWidgetIds: [],
        },
      ],
      steps: [
        {
          stepIndex: 0,
          title: TC.LATEST_STEP_TITLE,
          thinking: TC.LATEST_STEP_THINKING,
          status: "completed",
          durationMs: TC.STEP_DURATION_MS,
          toolCalls: [
            {
              callId: "c-wall",
              tool: "generate_and_apply_wallpaper",
              status: "completed",
              summary: TC.LATEST_TOOL_SUMMARY,
              affectedWidgetIds: [],
            },
          ],
          logs: [TC.LATEST_LOG_TEXT],
        },
      ],
    },
  ];
}

describe("AssistantExecutionTrace live, settled, alert, and fallback integration", () => {
  afterEach(() => {
    cleanup();
  });

  it("renders live streaming thinking, cursor on active step, timeline badges, tools, and sub-step logs", () => {
    const liveSteps: AssistantLiveExecutionStep[] = [
      {
        stepIndex: 0,
        title: TC.LIVE_STEP_TITLE_1,
        thinking: TC.LIVE_STEP_THINKING_1,
        status: "completed",
        toolCalls: [
          {
            callId: "c-live-1",
            tool: "list_widgets",
            status: "completed",
            summary: TC.LEGACY_SUMMARY_1,
            affectedWidgetIds: [],
          },
        ],
        logs: [],
      },
      {
        stepIndex: 1,
        title: TC.LIVE_STEP_TITLE_2,
        thinking: TC.LIVE_STEP_THINKING_2,
        status: "running",
        toolCalls: [
          {
            callId: "c-live-2",
            tool: "design_widget",
            status: "running",
            summary: TC.LIVE_STEP_TITLE_2,
            affectedWidgetIds: [],
          },
        ],
        logs: [TC.LIVE_LOG_A, TC.LIVE_LOG_B],
      },
    ];
    const { container } = render(
      <AssistantThreadPanel
        messages={[]}
        liveToolProgress={[]}
        liveSteps={liveSteps}
        liveThinkingMessage={TC.LIVE_STEP_TITLE_2}
        isBusy={true}
        reducedMotion={false}
        focusedWidgetTitle={null}
        {...makeThreadCallbacks()}
      />,
    );

    const liveTrace = container.querySelector(TC.LIVE_TRACE_SELECTOR);
    expect(liveTrace).not.toBeNull();
    const badges = Array.from(container.querySelectorAll(TC.STEP_BADGE_SELECTOR)).map(
      (node) => node.textContent,
    );
    expect(badges).toEqual(["01", "02"]);
    const thinkingBlocks = container.querySelectorAll(TC.THINKING_BOX_SELECTOR);
    expect(thinkingBlocks).toHaveLength(2);
    expect(thinkingBlocks[0]?.textContent).toContain(TC.LIVE_STEP_THINKING_1);
    expect(thinkingBlocks[1]?.textContent).toContain(TC.LIVE_STEP_THINKING_2);
    expect(container.querySelectorAll(TC.CURSOR_SELECTOR)).toHaveLength(1);
    expect(thinkingBlocks[1]?.querySelector(TC.CURSOR_SELECTOR)).not.toBeNull();
    const logTexts = Array.from(container.querySelectorAll(TC.TRACE_LOG_SELECTOR)).map(
      (node) => node.textContent,
    );
    expect(logTexts).toEqual([TC.LIVE_LOG_A, TC.LIVE_LOG_B]);
  });

  it("auto-expands latest settled trace, collapses older turns while keeping alert tools visible, and toggles cleanly", () => {
    const { container } = render(
      <AssistantThreadPanel
        messages={makeMultiTurnMessages()}
        liveToolProgress={[]}
        liveSteps={[]}
        liveThinkingMessage={null}
        isBusy={false}
        reducedMotion={false}
        focusedWidgetTitle={null}
        {...makeThreadCallbacks()}
      />,
    );

    const traces = container.querySelectorAll(TC.SETTLED_TRACE_SELECTOR);
    expect(traces).toHaveLength(2);

    const olderTrace = traces[0];
    const latestTrace = traces[1];
    const olderToggle = olderTrace?.querySelector<HTMLButtonElement>(TC.TOGGLE_BTN_SELECTOR);
    const latestToggle = latestTrace?.querySelector<HTMLButtonElement>(TC.TOGGLE_BTN_SELECTOR);
    expect(olderToggle?.getAttribute("aria-expanded")).toBe("false");
    expect(latestToggle?.getAttribute("aria-expanded")).toBe("true");
    expect(olderTrace?.querySelector(TC.TRACE_BODY_SELECTOR)).toBeNull();
    expect(latestTrace?.querySelector(TC.TRACE_BODY_SELECTOR)).not.toBeNull();
    expect(latestTrace?.querySelector(TC.THINKING_BOX_SELECTOR)?.textContent).toContain(
      TC.LATEST_STEP_THINKING,
    );
    expect(latestTrace?.querySelector(TC.TRACE_LOG_SELECTOR)?.textContent).toBe(TC.LATEST_LOG_TEXT);

    const alerts = olderTrace?.querySelector(TC.TRACE_ALERTS_SELECTOR);
    expect(alerts).not.toBeNull();
    expect(alerts?.querySelector('[data-tool-status="skipped_locked"]')).not.toBeNull();
    expect(alerts?.querySelector('[data-tool-status="failed"]')).not.toBeNull();

    if (olderToggle !== null && olderToggle !== undefined) {
      fireEvent.click(olderToggle);
      expect(olderToggle.getAttribute("aria-expanded")).toBe("true");
      expect(olderTrace?.querySelector(TC.THINKING_BOX_SELECTOR)?.textContent).toContain(
        TC.OLDER_STEP_THINKING,
      );
    }
    if (latestToggle !== null && latestToggle !== undefined) {
      fireEvent.click(latestToggle);
      expect(latestToggle.getAttribute("aria-expanded")).toBe("false");
      expect(latestTrace?.querySelector(TC.TRACE_BODY_SELECTOR)).toBeNull();
    }
  });

  it("falls back smoothly to legacy AssistantToolChips when an assistant message has toolCalls without steps", () => {
    const legacyMessages: AssistantThreadMessage[] = [
      {
        id: "msg-legacy",
        role: "assistant",
        content: TC.LEGACY_REPLY,
        ts: TC.MSG_TS_LATEST,
        turnId: TC.LEGACY_TURN_ID,
        toolCalls: [
          {
            callId: "c-leg-1",
            tool: "list_widgets",
            status: "completed",
            summary: TC.LEGACY_SUMMARY_1,
            affectedWidgetIds: [],
          },
          {
            callId: "c-leg-2",
            tool: "arrange_desktop_layout",
            status: "completed",
            summary: TC.LEGACY_SUMMARY_2,
            affectedWidgetIds: ["w-dev-ports"],
          },
        ],
      },
    ];
    const { container } = render(
      <AssistantThreadPanel
        messages={legacyMessages}
        liveToolProgress={[]}
        liveSteps={[]}
        liveThinkingMessage={null}
        isBusy={false}
        reducedMotion={false}
        focusedWidgetTitle={null}
        {...makeThreadCallbacks()}
      />,
    );

    expect(container.querySelector(TC.TRACE_SELECTOR)).toBeNull();
    expect(container.querySelector(TC.LEGACY_CHIP_ROW_SELECTOR)).not.toBeNull();
    const summaryBtn = container.querySelector<HTMLButtonElement>(TC.LEGACY_SUMMARY_BTN_SELECTOR);
    expect(summaryBtn).not.toBeNull();
    expect(summaryBtn?.getAttribute("aria-expanded")).toBe("false");
    if (summaryBtn !== null) {
      fireEvent.click(summaryBtn);
      expect(summaryBtn.getAttribute("aria-expanded")).toBe("true");
    }
  });
});

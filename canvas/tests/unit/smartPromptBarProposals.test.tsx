// 验证 SmartPromptBar 点击提案芯片保留聚焦上下文、支持错误重试、不误清草稿及切换焦点失效重试。
import type { PlannerStatusPayload, SchemaWidgetInstance, WidgetInstance } from "@bridge/types";
import { SmartPromptBar, type SmartPromptBarProps } from "@features/prompt-bar/SmartPromptBar";
import { ASSISTANT_THREAD_CONSTANTS, PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import type { AssistantThreadMessage, SendAssistantMessageOptions } from "@store/assistantState";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { PROMPT_BAR_PROPOSAL_TEST_CONSTANTS as C } from "./promptMarkdownConstants";

afterEach(() => {
  cleanup();
});

/** 构造用于聚焦态与切换焦点验证的最小 Schema 小组件实例。 */
function makeFocusWidget(id: string, title: string): SchemaWidgetInstance {
  return {
    id,
    title,
    renderMode: "schema",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid: { x: 0, y: 0, w: 4, h: 2 },
    priorityScore: 0.9,
    userPrompt: null,
    capabilities: { subscriptions: [], actions: [], storage: false },
    state: {},
    version: 1,
    createdAt: C.SAMPLE_TS_MS,
    updatedAt: C.SAMPLE_TS_MS,
    lastInteractedAt: C.SAMPLE_TS_MS,
    spec: {
      schemaVersion: 1,
      template: "quick_note",
      config: { placeholder: "", monospace: false, copyable: false },
    },
  };
}

/** 构造包含单枚一键创意提案芯片的助手消息数组。 */
function makeProposalMessages(): readonly AssistantThreadMessage[] {
  return [
    {
      id: C.MESSAGE_ID,
      role: "assistant",
      turnId: C.TURN_ID,
      content: C.ASSISTANT_REPLY_TEXT,
      ts: C.SAMPLE_TS_MS,
      suggestions: [{ label: C.PROPOSAL_LABEL, prompt: C.PROPOSAL_PROMPT }],
    },
  ];
}

/** 组装 SmartPromptBar 隔离测试默认属性并允许覆盖关键字段。 */
function buildPromptBarProps(
  overrides: Partial<SmartPromptBarProps> & {
    onSendAssistantMessage: (
      message: string,
      options?: SendAssistantMessageOptions,
    ) => Promise<boolean>;
  },
): SmartPromptBarProps {
  const idleStatus: PlannerStatusPayload = {
    state: "idle",
    requestId: null,
    targetWidgetId: null,
    message: null,
    errorCode: null,
  };
  return {
    isHudMode: true,
    reducedMotion: true,
    targetWidget: makeFocusWidget(C.WIDGET_ALPHA_ID, C.WIDGET_ALPHA_TITLE),
    plannerStatus: idleStatus,
    isSubmitting: false,
    errorMessage: null,
    archivedCount: 0,
    isDrawerOpen: false,
    assistantMessages: makeProposalMessages(),
    liveToolProgress: [],
    liveThinkingMessage: null,
    isAssistantBusy: false,
    isAssistantExpanded: true,
    assistantErrorMessage: null,
    onConfirmLocked: vi.fn(() => Promise.resolve(true)),
    onKeepLocked: vi.fn(),
    onUndoTurn: vi.fn(() => Promise.resolve(true)),
    onResetSession: vi.fn(() => Promise.resolve()),
    onSetAssistantExpanded: vi.fn(),
    onClearTarget: vi.fn(),
    onToggleDrawer: vi.fn(),
    onDismissHUD: vi.fn(),
    ...overrides,
  };
}

describe("SmartPromptBar proposal chips unified submission and retry", () => {
  it("submits proposal with focusedWidgetId, supports retry on failure, and preserves existing input draft", async () => {
    const onSend = vi
      .fn<(message: string, options?: SendAssistantMessageOptions) => Promise<boolean>>()
      .mockResolvedValueOnce(false)
      .mockResolvedValueOnce(true);
    const baseProps = buildPromptBarProps({ onSendAssistantMessage: onSend });
    const view = render(<SmartPromptBar {...baseProps} />);

    const input = screen.getByLabelText(PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL) as HTMLInputElement;
    fireEvent.change(input, { target: { value: C.DRAFT_TEXT } });
    expect(input.value).toBe(C.DRAFT_TEXT);

    const proposalButton = screen.getByRole("button", {
      name: `${ASSISTANT_THREAD_CONSTANTS.PROPOSAL_CHIP_ARIA_PREFIX}${C.PROPOSAL_LABEL}`,
    });
    fireEvent.click(proposalButton);

    await waitFor(() => {
      expect(onSend).toHaveBeenCalledTimes(1);
    });
    expect(onSend.mock.calls[C.FIRST_CALL_INDEX]).toEqual([
      C.PROPOSAL_PROMPT,
      { focusedWidgetId: C.WIDGET_ALPHA_ID },
    ]);
    expect(input.value).toBe(C.DRAFT_TEXT);

    view.rerender(<SmartPromptBar {...baseProps} assistantErrorMessage={C.ASSISTANT_ERROR_TEXT} />);
    const retryButton = screen.getByRole("button", {
      name: PROMPT_BAR_CONSTANTS.RETRY_ARIA_LABEL,
    });
    expect(retryButton.textContent).toBe(PROMPT_BAR_CONSTANTS.RETRY_LABEL);

    fireEvent.click(retryButton);
    await waitFor(() => {
      expect(onSend).toHaveBeenCalledTimes(C.EXPECTED_TWO_CALLS);
    });
    expect(onSend.mock.calls[C.SECOND_CALL_INDEX]).toEqual([
      C.PROPOSAL_PROMPT,
      { focusedWidgetId: C.WIDGET_ALPHA_ID },
    ]);
    expect(input.value).toBe(C.DRAFT_TEXT);
  });

  it("keeps input draft when proposal succeeds immediately while clearing draft on manual input submit", async () => {
    const onSend = vi
      .fn<(message: string, options?: SendAssistantMessageOptions) => Promise<boolean>>()
      .mockResolvedValue(true);
    render(<SmartPromptBar {...buildPromptBarProps({ onSendAssistantMessage: onSend })} />);

    const input = screen.getByLabelText(PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL) as HTMLInputElement;
    fireEvent.change(input, { target: { value: C.DRAFT_TEXT } });

    const proposalButton = screen.getByRole("button", {
      name: `${ASSISTANT_THREAD_CONSTANTS.PROPOSAL_CHIP_ARIA_PREFIX}${C.PROPOSAL_LABEL}`,
    });
    fireEvent.click(proposalButton);
    await waitFor(() => {
      expect(onSend).toHaveBeenCalledTimes(1);
    });
    expect(input.value).toBe(C.DRAFT_TEXT);

    fireEvent.change(input, { target: { value: C.MANUAL_PROMPT_TEXT } });
    fireEvent.click(screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL }));
    await waitFor(() => {
      expect(onSend).toHaveBeenCalledTimes(C.EXPECTED_TWO_CALLS);
      expect(input.value).toBe("");
    });
  });

  it("hides retry button after switching focused widget so stale lastAttempt cannot leak across targets", async () => {
    const onSend = vi
      .fn<(message: string, options?: SendAssistantMessageOptions) => Promise<boolean>>()
      .mockResolvedValue(false);
    const alphaWidget: WidgetInstance = makeFocusWidget(C.WIDGET_ALPHA_ID, C.WIDGET_ALPHA_TITLE);
    const betaWidget: WidgetInstance = makeFocusWidget(C.WIDGET_BETA_ID, C.WIDGET_BETA_TITLE);
    const baseProps = buildPromptBarProps({
      targetWidget: alphaWidget,
      onSendAssistantMessage: onSend,
    });
    const view = render(<SmartPromptBar {...baseProps} />);

    fireEvent.click(
      screen.getByRole("button", {
        name: `${ASSISTANT_THREAD_CONSTANTS.PROPOSAL_CHIP_ARIA_PREFIX}${C.PROPOSAL_LABEL}`,
      }),
    );
    await waitFor(() => {
      expect(onSend).toHaveBeenCalledTimes(1);
    });

    view.rerender(<SmartPromptBar {...baseProps} assistantErrorMessage={C.ASSISTANT_ERROR_TEXT} />);
    expect(
      screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.RETRY_ARIA_LABEL }),
    ).toBeDefined();

    view.rerender(
      <SmartPromptBar
        {...baseProps}
        targetWidget={betaWidget}
        assistantErrorMessage={C.ASSISTANT_ERROR_TEXT}
      />,
    );
    expect(
      screen.queryByRole("button", { name: PROMPT_BAR_CONSTANTS.RETRY_ARIA_LABEL }),
    ).toBeNull();

    view.rerender(
      <SmartPromptBar
        {...baseProps}
        targetWidget={null}
        assistantErrorMessage={C.ASSISTANT_ERROR_TEXT}
      />,
    );
    expect(
      screen.queryByRole("button", { name: PROMPT_BAR_CONSTANTS.RETRY_ARIA_LABEL }),
    ).toBeNull();
  });
});

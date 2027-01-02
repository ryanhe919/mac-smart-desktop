// 验证 P1/P2 指针镜面高光、全出血便签、统一复制确认、简报元信息、沙箱去重标题、工具折叠与编辑态三胶囊。
import type { SandboxWidgetInstance, StateSnapshot } from "@bridge/types";
import { GlassSurface } from "@design-system/GlassSurface";
import { POINTER_SPECULAR_CONSTANTS } from "@design-system/constants";
import { AssistantThreadPanel } from "@features/prompt-bar/AssistantThreadPanel";
import {
  type AssistantToolChipStep,
  AssistantToolChips,
} from "@features/prompt-bar/AssistantToolChips";
import { ASSISTANT_THREAD_CONSTANTS } from "@features/prompt-bar/constants";
import type { AssistantThreadMessage } from "@store/assistantState";
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { EditModeOverlay } from "../../src/CanvasOverlays";
import { cloneFixtureSnapshot, renderSingleWidgetHost, resetDom } from "./bentoTestSupport";
import {
  BRIDGE_INTEGRATION_CONSTANTS,
  PROMPT_RELIABILITY_TEST_CONSTANTS,
  SANDBOX_PROMPT_TEST_CONSTANTS,
  VISUAL_POLISH_TEST_CONSTANTS,
} from "./constants";

/** 构造包含指定标识、标题与 HTML 片段的沙箱微组件实例夹具。 */
function makeSandboxFixture(id: string, title: string, html: string): SandboxWidgetInstance {
  return {
    id,
    title,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "S",
    grid: { x: 4, y: 0, w: 2, h: 2 },
    priorityScore: 0.85,
    userPrompt: title,
    capabilities: { subscriptions: ["system.time"], actions: [], storage: false },
    state: {},
    version: 1,
    createdAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    updatedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    lastInteractedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    sandbox: {
      bundleVersion: 1,
      html,
      cspProfile: "strict_no_network",
      auditedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
      contentHash: SANDBOX_PROMPT_TEST_CONSTANTS.CONTENT_HASH,
    },
  };
}

/** 构造覆盖已完成、涉锁跳过与失败混合状态的工具步骤列表夹具。 */
function makeMixedToolSteps(): AssistantToolChipStep[] {
  return [
    {
      callId: VISUAL_POLISH_TEST_CONSTANTS.TOOL_CALL_ID_1,
      tool: "list_widgets",
      status: "completed",
      summary: "扫描桌面 5 张组件",
    },
    {
      callId: VISUAL_POLISH_TEST_CONSTANTS.TOOL_CALL_ID_2,
      tool: "arrange_desktop_layout",
      status: "completed",
      summary: "已按 4-4-4 Bento 对齐",
    },
    {
      callId: VISUAL_POLISH_TEST_CONSTANTS.TOOL_CALL_ID_3,
      tool: "archive_widgets",
      status: "skipped_locked",
      summary: "跳过已锁定 2 项",
    },
    {
      callId: VISUAL_POLISH_TEST_CONSTANTS.TOOL_CALL_ID_4,
      tool: "move_resize_widgets",
      status: "failed",
      summary: "目标位置冲突",
    },
  ];
}

/** 断言指定复制按钮点击并在异步复制结算后进入 1000ms 翡翠对勾态并在到期后自动复原。 */
async function assertTransientCopyFeedback(
  button: HTMLElement,
  copiedClassName: string,
): Promise<void> {
  expect(button.getAttribute("data-copied")).toBeNull();
  fireEvent.click(button);
  await act(async () => Promise.resolve());
  expect(button.getAttribute("data-copied")).toBe("true");
  expect(button.classList.contains(copiedClassName)).toBe(true);
  act(() => {
    vi.advanceTimersByTime(VISUAL_POLISH_TEST_CONSTANTS.FEEDBACK_BEFORE_RESET_MS);
  });
  expect(button.getAttribute("data-copied")).toBe("true");
  act(() => {
    vi.advanceTimersByTime(VISUAL_POLISH_TEST_CONSTANTS.FEEDBACK_RESET_STEP_MS);
  });
  expect(button.getAttribute("data-copied")).toBeNull();
  expect(button.classList.contains(copiedClassName)).toBe(false);
}

/** 为玻璃卡片挂载确定性视口矩形用于校验指针高光相对坐标计算。 */
function mockCardBoundingRect(element: HTMLElement): void {
  vi.spyOn(element, "getBoundingClientRect").mockReturnValue({
    x: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_LEFT,
    y: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_TOP,
    left: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_LEFT,
    top: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_TOP,
    right:
      VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_LEFT + VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_WIDTH,
    bottom:
      VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_TOP + VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_HEIGHT,
    width: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_WIDTH,
    height: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_HEIGHT,
    toJSON: () => ({}),
  });
}

/** 断言指定无障碍降级开关开启时指针移动不会激活镜面高光坐标。 */
function assertPointerSpecularDisabledForFlag(
  surface: HTMLElement,
  flag: "reducedMotion" | "reducedTransparency",
): void {
  document.documentElement.dataset.reducedMotion = "false";
  document.documentElement.dataset.reducedTransparency = "false";
  document.documentElement.dataset[flag] = "true";
  fireEvent.pointerMove(surface, {
    clientX: VISUAL_POLISH_TEST_CONSTANTS.POINTER_CLIENT_X,
    clientY: VISUAL_POLISH_TEST_CONSTANTS.POINTER_CLIENT_Y,
  });
  act(() => {
    vi.advanceTimersByTime(VISUAL_POLISH_TEST_CONSTANTS.RAF_FLUSH_MS);
  });
  expect(surface.getAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR)).toBeNull();
}

/** 断言单个网格坐标与减弱动效配置下的卡片错峰入场延迟 CSS 变量值。 */
function assertWidgetEnterDelay(
  snapshot: StateSnapshot,
  grid: StateSnapshot["widgets"][number]["grid"],
  reducedMotion: boolean,
  expectedDelay: string,
): void {
  const baseWidget = snapshot.widgets[0];
  expect(baseWidget).toBeDefined();
  if (baseWidget === undefined) {
    return;
  }
  const nextSnapshot: StateSnapshot = {
    ...snapshot,
    theme: { ...snapshot.theme, reducedMotion },
  };
  const view = renderSingleWidgetHost({ ...baseWidget, grid }, nextSnapshot);
  expect(
    view.container
      .querySelector<HTMLElement>(".sd-glass-subtle")
      ?.style.getPropertyValue("--sd-enter-delay"),
  ).toBe(expectedDelay);
  view.unmount();
}

/** 清理定时器、DOM 根节点数据属性与组件挂载状态。 */
function cleanupPolishTestEnv(): void {
  vi.useRealTimers();
  vi.restoreAllMocks();
  cleanup();
  resetDom();
  delete document.documentElement.dataset.reducedMotion;
  delete document.documentElement.dataset.reducedTransparency;
}

describe("P1/P2 visual polish and live micro-feedback", () => {
  afterEach(() => {
    cleanupPolishTestEnv();
  });

  it("tracks cursor-reactive specular coordinates on pointerMove, clears on leave, and disables under a11y", () => {
    vi.useFakeTimers();
    document.documentElement.dataset.reducedMotion = "false";
    document.documentElement.dataset.reducedTransparency = "false";

    render(
      <GlassSurface ariaLabel={VISUAL_POLISH_TEST_CONSTANTS.SURFACE_ARIA_LABEL}>
        <span>content</span>
      </GlassSurface>,
    );
    const surface = screen.getByLabelText(VISUAL_POLISH_TEST_CONSTANTS.SURFACE_ARIA_LABEL);
    mockCardBoundingRect(surface);

    fireEvent.pointerMove(surface, {
      clientX: VISUAL_POLISH_TEST_CONSTANTS.POINTER_CLIENT_X,
      clientY: VISUAL_POLISH_TEST_CONSTANTS.POINTER_CLIENT_Y,
    });
    act(() => {
      vi.advanceTimersByTime(VISUAL_POLISH_TEST_CONSTANTS.RAF_FLUSH_MS);
    });
    expect(surface.getAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR)).toBe(
      POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_VALUE,
    );
    expect(surface.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR)).toBe(
      VISUAL_POLISH_TEST_CONSTANTS.EXPECTED_PTR_X,
    );
    expect(surface.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_Y_VAR)).toBe(
      VISUAL_POLISH_TEST_CONSTANTS.EXPECTED_PTR_Y,
    );

    fireEvent.pointerLeave(surface);
    expect(surface.getAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR)).toBeNull();
    expect(surface.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR)).toBe("");
    expect(surface.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_Y_VAR)).toBe("");

    assertPointerSpecularDisabledForFlag(surface, "reducedMotion");
    assertPointerSpecularDisabledForFlag(surface, "reducedTransparency");
  });

  it("renders QuickNoteWidget full-bleed with p-0 and resets copy checkmark after 1000ms", async () => {
    vi.useFakeTimers();
    const snapshot = cloneFixtureSnapshot();
    const noteWidget = snapshot.widgets.find((item) => item.id === "w-quick-note");
    expect(noteWidget).toBeDefined();
    if (noteWidget === undefined) {
      return;
    }

    const { container, onInvokeAction } = renderSingleWidgetHost(noteWidget, snapshot);
    const glassSurface = container.querySelector<HTMLElement>(".sd-glass-subtle");
    expect(glassSurface).not.toBeNull();
    expect(glassSurface?.classList.contains("p-0")).toBe(true);
    expect(glassSurface?.classList.contains("p-[14px]")).toBe(false);
    expect(container.querySelector(".sd-note-sheet")).not.toBeNull();
    expect(container.querySelector(".sd-note-header-band")).not.toBeNull();

    const copyBtn = screen.getByRole("button", { name: SCHEMA_WIDGET_CONSTANTS.MENU_COPY_NOTE });
    await assertTransientCopyFeedback(copyBtn, "sd-note-copy-btn--copied");
    expect(onInvokeAction).toHaveBeenCalledWith(
      noteWidget.id,
      expect.objectContaining({ type: "copy_text" }),
    );
  });

  it("shows 1000ms emerald checkmark feedback for DevPortsWidget and InboxDockWidget copy actions", async () => {
    vi.useFakeTimers();
    const snapshot = cloneFixtureSnapshot();
    const portsWidget = snapshot.widgets.find((item) => item.id === "w-dev-ports");
    const inboxWidget = snapshot.widgets.find((item) => item.id === "w-inbox-dock");
    expect(portsWidget).toBeDefined();
    expect(inboxWidget).toBeDefined();
    if (portsWidget === undefined || inboxWidget === undefined) {
      return;
    }

    const portsView = renderSingleWidgetHost(portsWidget, snapshot);
    const portCopyBtn = screen.getByRole("button", {
      name: VISUAL_POLISH_TEST_CONSTANTS.DEV_PORT_COPY_ARIA,
    });
    await assertTransientCopyFeedback(portCopyBtn, "sd-quick-btn--copied");
    portsView.unmount();

    renderSingleWidgetHost(inboxWidget, snapshot);
    const inboxCopyBtn = screen.getByRole("button", {
      name: VISUAL_POLISH_TEST_CONSTANTS.INBOX_COPY_ARIA,
    });
    await assertTransientCopyFeedback(inboxCopyBtn, "sd-quick-btn--copied");
  });

  it("renders ContextBriefWidget meta row and toggles sd-brief-bar--ai between AI and rule modes", () => {
    const aiSnapshot: StateSnapshot = cloneFixtureSnapshot();
    aiSnapshot.signals["context.brief"].sourceMode = "cloud_llm";
    const briefWidget = aiSnapshot.widgets.find((item) => item.id === "w-context-brief");
    expect(briefWidget).toBeDefined();
    if (briefWidget === undefined) {
      return;
    }

    const aiView = renderSingleWidgetHost(briefWidget, aiSnapshot);
    const metaEl = aiView.container.querySelector<HTMLElement>(".sd-brief-meta");
    expect(metaEl).not.toBeNull();
    expect(metaEl?.textContent ?? "").toMatch(VISUAL_POLISH_TEST_CONSTANTS.BRIEF_META_PATTERN);
    expect(metaEl?.textContent ?? "").toContain(
      VISUAL_POLISH_TEST_CONSTANTS.BRIEF_WORKSTREAM_COUNT_TEXT,
    );
    expect(aiView.container.querySelector(".sd-brief-bar--ai")).not.toBeNull();
    aiView.unmount();

    const ruleSnapshot: StateSnapshot = cloneFixtureSnapshot();
    ruleSnapshot.signals["context.brief"].sourceMode = "rule";
    const ruleView = renderSingleWidgetHost(briefWidget, ruleSnapshot);
    expect(ruleView.container.querySelector(".sd-brief-bar")).not.toBeNull();
    expect(ruleView.container.querySelector(".sd-brief-bar--ai")).toBeNull();
  });

  it("deduplicates outer sandbox eyebrow when embedded title exists and preserves it otherwise", () => {
    const snapshot = cloneFixtureSnapshot();
    const titledSandbox = makeSandboxFixture(
      VISUAL_POLISH_TEST_CONSTANTS.SANDBOX_WITH_TITLE_ID,
      VISUAL_POLISH_TEST_CONSTANTS.SANDBOX_WITH_TITLE_NAME,
      VISUAL_POLISH_TEST_CONSTANTS.SANDBOX_WITH_TITLE_HTML,
    );
    const titledView = renderSingleWidgetHost(titledSandbox, snapshot);
    expect(titledView.container.querySelector(".sd-eyebrow-icon-sandbox")).toBeNull();
    expect(
      titledView.container.querySelector(VISUAL_POLISH_TEST_CONSTANTS.WIDGET_EYEBROW_SELECTOR),
    ).toBeNull();
    titledView.unmount();

    const untitledSandbox = makeSandboxFixture(
      VISUAL_POLISH_TEST_CONSTANTS.SANDBOX_NO_TITLE_ID,
      VISUAL_POLISH_TEST_CONSTANTS.SANDBOX_NO_TITLE_NAME,
      VISUAL_POLISH_TEST_CONSTANTS.SANDBOX_NO_TITLE_HTML,
    );
    const untitledView = renderSingleWidgetHost(untitledSandbox, snapshot);
    expect(untitledView.container.querySelector(".sd-eyebrow-icon-sandbox")).not.toBeNull();
    expect(
      untitledView.container.querySelector(VISUAL_POLISH_TEST_CONSTANTS.WIDGET_EYEBROW_SELECTOR),
    ).not.toBeNull();
    expect(screen.getByText(VISUAL_POLISH_TEST_CONSTANTS.SANDBOX_NO_TITLE_NAME)).toBeTruthy();
  });

  it("expands running tool chips and collapses completed steps while keeping warnings exposed", () => {
    const mixedSteps = makeMixedToolSteps();
    const liveView = render(<AssistantToolChips steps={mixedSteps} isLive={true} />);
    expect(liveView.container.querySelector('[data-tool-summary="completed"]')).toBeNull();
    expect(liveView.container.querySelectorAll("li[data-tool-status]")).toHaveLength(
      mixedSteps.length,
    );
    liveView.unmount();

    const settledView = render(<AssistantToolChips steps={mixedSteps} isLive={false} />);
    const summaryBtn = settledView.container.querySelector<HTMLButtonElement>(
      'button[data-tool-summary="completed"]',
    );
    expect(summaryBtn).not.toBeNull();
    expect(summaryBtn?.getAttribute("aria-expanded")).toBe("false");
    expect(summaryBtn?.textContent ?? "").toContain(
      ASSISTANT_THREAD_CONSTANTS.TOOL_SUMMARY_CHECK_MARK,
    );
    expect(summaryBtn?.textContent ?? "").toContain(
      VISUAL_POLISH_TEST_CONSTANTS.TOOL_SUMMARY_EXPECTED_TEXT,
    );
    expect(settledView.container.querySelectorAll('[data-tool-status="completed"]')).toHaveLength(
      0,
    );
    expect(
      settledView.container.querySelectorAll('[data-tool-status="skipped_locked"]'),
    ).toHaveLength(1);
    expect(settledView.container.querySelectorAll('[data-tool-status="failed"]')).toHaveLength(1);

    if (summaryBtn !== null) {
      fireEvent.click(summaryBtn);
      expect(summaryBtn.getAttribute("aria-expanded")).toBe("true");
      expect(settledView.container.querySelectorAll('[data-tool-status="completed"]')).toHaveLength(
        2,
      );
      fireEvent.click(summaryBtn);
      expect(summaryBtn.getAttribute("aria-expanded")).toBe("false");
      expect(settledView.container.querySelectorAll('[data-tool-status="completed"]')).toHaveLength(
        0,
      );
    }
  });

  it("balances assistant message footer with undo button on the left and visual score on the right", () => {
    const messages: AssistantThreadMessage[] = [
      {
        id: VISUAL_POLISH_TEST_CONSTANTS.ASSISTANT_MSG_ID,
        role: "assistant",
        content: VISUAL_POLISH_TEST_CONSTANTS.ASSISTANT_REPLY_TEXT,
        ts: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
        turnId: VISUAL_POLISH_TEST_CONSTANTS.ASSISTANT_TURN_ID,
        canUndo: true,
        visualScore: VISUAL_POLISH_TEST_CONSTANTS.ASSISTANT_VISUAL_SCORE,
      },
    ];
    const panelView = render(
      <AssistantThreadPanel
        messages={messages}
        liveToolProgress={[]}
        liveThinkingMessage={null}
        isBusy={false}
        reducedMotion={false}
        focusedWidgetTitle={null}
        onConfirmLocked={vi.fn()}
        onKeepLocked={vi.fn()}
        onUndoTurn={vi.fn()}
        onResetSession={vi.fn()}
        onCollapse={vi.fn()}
      />,
    );
    const footer = panelView.container.querySelector<HTMLElement>(".sd-assistant-msg-footer");
    expect(footer).not.toBeNull();
    const children = Array.from(footer?.children ?? []);
    expect(children).toHaveLength(2);
    expect(children[0]?.classList.contains("sd-assistant-undo-btn")).toBe(true);
    expect(children[1]?.classList.contains("sd-assistant-msg-score")).toBe(true);
  });

  it("renders three-tier edit pills and computes coordinate-staggered --sd-enter-delay respecting reducedMotion", () => {
    const overlayView = render(
      <EditModeOverlay
        archivedCount={2}
        isDrawerOpen={false}
        plannerStatus={PROMPT_RELIABILITY_TEST_CONSTANTS.IDLE_PLANNER_STATUS}
        isSubmittingPrompt={false}
        onBeautifyLayout={vi.fn()}
        onToggleDrawer={vi.fn()}
        onExit={vi.fn()}
      />,
    );
    expect(overlayView.container.querySelector(".sd-edit-beautify-pill")).not.toBeNull();
    expect(overlayView.container.querySelector(".sd-edit-done-pill--primary")).not.toBeNull();
    expect(overlayView.container.querySelector(".sd-edit-drawer-pill")).not.toBeNull();
    overlayView.unmount();

    const snapshot = cloneFixtureSnapshot();
    const firstGrid = snapshot.widgets[0]?.grid;
    expect(firstGrid).toBeDefined();
    if (firstGrid === undefined) {
      return;
    }
    assertWidgetEnterDelay(
      snapshot,
      firstGrid,
      false,
      VISUAL_POLISH_TEST_CONSTANTS.EXPECTED_DELAY_ZERO,
    );
    assertWidgetEnterDelay(
      snapshot,
      VISUAL_POLISH_TEST_CONSTANTS.STAGGER_MID_GRID,
      false,
      VISUAL_POLISH_TEST_CONSTANTS.EXPECTED_DELAY_MID,
    );
    assertWidgetEnterDelay(
      snapshot,
      VISUAL_POLISH_TEST_CONSTANTS.STAGGER_CAPPED_GRID,
      false,
      VISUAL_POLISH_TEST_CONSTANTS.EXPECTED_DELAY_CAPPED,
    );
    assertWidgetEnterDelay(
      snapshot,
      VISUAL_POLISH_TEST_CONSTANTS.STAGGER_CAPPED_GRID,
      true,
      VISUAL_POLISH_TEST_CONSTANTS.EXPECTED_DELAY_ZERO,
    );
  });
});

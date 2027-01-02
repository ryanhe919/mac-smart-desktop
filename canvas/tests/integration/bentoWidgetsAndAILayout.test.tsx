// 验证六类 Apple WidgetKit Bento 组件富质感、沙箱文档壳清洗与编辑态/HUD/桌面常态 AI 审校闭环。
import { BRIDGE_METHODS, type WidgetInstance } from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { ASSISTANT_THREAD_CONSTANTS, PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { DEFAULT_SANDBOX_THEME } from "@widgets/sandbox/constants";
import { assembleSandboxDocument, normalizeSandboxHtml } from "@widgets/sandbox/sandboxDocument";
import { SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { afterEach, describe, expect, it } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import {
  assertLayoutPlanReviewFlow,
  cloneFixtureSnapshot,
  createDeferredPromptBridge,
  createObservableNativeBridge,
  makeBentoBlocksWidget,
  renderSingleWidgetHost,
  resetDom,
} from "./bentoTestSupport";
import { BENTO_AI_TEST_CONSTANTS, BRIDGE_INTEGRATION_CONSTANTS } from "./constants";

/** 在 HUD 中触发美化整理布局提交并立即退回桌面常态，便于验证顶部居中进度与报错浮标。 */
async function submitHudBeautifyAndReturnToDesktop(
  deferred: ReturnType<typeof createDeferredPromptBridge>,
): Promise<void> {
  act(() => deferred.controls.setWindowMode("hud"));
  fireEvent.click(
    await screen.findByRole("button", {
      name: BENTO_AI_TEST_CONSTANTS.HUD_BEAUTIFY_CHIP_ARIA,
    }),
  );
  fireEvent.click(
    screen.getByRole("button", {
      name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL,
    }),
  );
  await waitFor(() => {
    expect(deferred.getLastSessionId().length).toBeGreaterThan(0);
  });
  act(() => {
    deferred.emitAssistantProgress({
      sessionId: deferred.getLastSessionId(),
      turnId: BENTO_AI_TEST_CONSTANTS.DESKTOP_OVERLAY_TURN_ID,
      phase: "thinking",
      stepIndex: 0,
      tool: null,
      callId: null,
      message: BENTO_AI_TEST_CONSTANTS.DESKTOP_OVERLAY_THINKING_MSG,
      errorCode: null,
    });
    deferred.controls.setWindowMode("desktop");
  });
}

/** 断言桌面常态下未渲染任何 AI 进度或错误状态胶囊节点。 */
function expectCleanDesktopStatusLayer(container: HTMLElement): void {
  expect(screen.queryByRole("status")).toBeNull();
  expect(screen.queryByRole("alert")).toBeNull();
  expect(
    container.querySelector(`[data-hit-id="${PROMPT_BAR_CONSTANTS.STATUS_HIT_REGION_ID}"]`),
  ).toBeNull();
  expect(
    container.querySelector(`[data-hit-id="${PROMPT_BAR_CONSTANTS.ERROR_HIT_REGION_ID}"]`),
  ).toBeNull();
}

describe("Apple WidgetKit Bento rich widgets integration", () => {
  afterEach(() => {
    cleanup();
    resetDom();
  });

  it("renders ProjectPodsWidget spotlight hero card, trailing pill, and DevPortsWidget colored badges", () => {
    const snapshot = cloneFixtureSnapshot();
    const pods = snapshot.widgets.find((item) => item.id === "w-project-pods");
    const ports = snapshot.widgets.find((item) => item.id === "w-dev-ports");
    expect(pods).toBeDefined();
    expect(ports).toBeDefined();
    if (pods === undefined || ports === undefined) {
      return;
    }

    const podsView = renderSingleWidgetHost(pods, snapshot);
    expect(podsView.container.querySelector(".sd-eyebrow-pill--projects")?.textContent).toBe(
      BENTO_AI_TEST_CONSTANTS.EXPECTED_PROJECTS_TRAILING,
    );
    expect(podsView.container.querySelectorAll(".sd-hero-pod")).toHaveLength(1);
    expect(podsView.container.querySelector(".sd-folder-btn--hero")).not.toBeNull();
    expect(podsView.container.querySelector(".sd-heat-fill")).not.toBeNull();
    expect(podsView.container.querySelectorAll(".sd-pod-row")).toHaveLength(2);
    cleanup();

    const portsView = renderSingleWidgetHost(ports, snapshot);
    expect(portsView.container.querySelector(".sd-eyebrow-pill--ports")?.textContent).toContain(
      BENTO_AI_TEST_CONSTANTS.EXPECTED_PORTS_ONLINE_TRAILING,
    );
    expect(portsView.container.querySelector(".sd-eyebrow-dot")).not.toBeNull();
    for (const modifier of BENTO_AI_TEST_CONSTANTS.EXPECTED_FRAMEWORK_MODIFIERS) {
      expect(portsView.container.querySelector(`.${modifier}`)).not.toBeNull();
    }
  });

  it("renders ContextBriefWidget compact h=2 clickable 2-column chips and AI/rule source pills", () => {
    const snapshot = cloneFixtureSnapshot();
    const brief = snapshot.widgets.find((item) => item.id === "w-context-brief");
    expect(brief).toBeDefined();
    if (brief === undefined) {
      return;
    }
    expect(brief.grid.h).toBe(2);

    const { container, onInvokeAction } = renderSingleWidgetHost(brief, snapshot);
    expect(container.querySelector(".sd-eyebrow-pill--brief-ai")?.textContent).toBe(
      BENTO_AI_TEST_CONSTANTS.EXPECTED_BRIEF_AI_LABEL,
    );
    expect(container.querySelector(".sd-brief-bar")).not.toBeNull();
    expect(container.querySelectorAll(".sd-brief-chip")).toHaveLength(2);
    fireEvent.click(screen.getByText(BENTO_AI_TEST_CONSTANTS.FIRST_WORKSTREAM_TITLE));
    expect(onInvokeAction).toHaveBeenCalledWith(brief.id, {
      type: "open_project_editor",
      projectPath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
      editorId: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_PREFERRED_IDE,
    });
    cleanup();

    const ruleSnapshot = cloneFixtureSnapshot();
    ruleSnapshot.signals["context.brief"].sourceMode = "rule";
    const ruleView = renderSingleWidgetHost(brief, ruleSnapshot);
    expect(ruleView.container.querySelector(".sd-eyebrow-pill--brief-rule")?.textContent).toBe(
      BENTO_AI_TEST_CONSTANTS.EXPECTED_BRIEF_RULE_LABEL,
    );
  });

  it("renders InboxDockWidget dual narrow 2x2 and wide 3x2 layouts with Quick Look, Finder, and Copy", () => {
    const snapshot = cloneFixtureSnapshot();
    const inbox = snapshot.widgets.find((item) => item.id === "w-inbox-dock");
    expect(inbox).toBeDefined();
    if (inbox === undefined) {
      return;
    }

    const narrowView = renderSingleWidgetHost(inbox, snapshot);
    expect(narrowView.container.querySelector(".sd-eyebrow-pill--inbox")?.textContent).toBe(
      BENTO_AI_TEST_CONSTANTS.EXPECTED_INBOX_COUNT_LABEL,
    );
    expect(narrowView.container.querySelectorAll(".sd-inbox-card--narrow")).toHaveLength(2);
    expect(narrowView.container.querySelectorAll(".sd-inbox-hover-dock")).toHaveLength(2);
    expect(narrowView.container.querySelector(".sd-inbox-chip--screenshot")).not.toBeNull();
    expect(narrowView.container.querySelector(".sd-inbox-chip--pdf")).not.toBeNull();

    const firstName = BENTO_AI_TEST_CONSTANTS.FIRST_INBOX_NAME;
    const firstPath = BENTO_AI_TEST_CONSTANTS.FIRST_INBOX_PATH;
    fireEvent.click(
      screen.getByRole("button", {
        name: `${SCHEMA_WIDGET_CONSTANTS.ACTION_QUICK_LOOK_ARIA} ${firstName}`,
      }),
    );
    fireEvent.click(
      screen.getByRole("button", {
        name: `${SCHEMA_WIDGET_CONSTANTS.ACTION_FINDER_ARIA} ${firstName}`,
      }),
    );
    fireEvent.click(
      screen.getByRole("button", {
        name: `${SCHEMA_WIDGET_CONSTANTS.ACTION_COPY_ARIA} ${firstName}`,
      }),
    );
    expect(narrowView.onInvokeAction).toHaveBeenNthCalledWith(1, inbox.id, {
      type: "quick_look_file",
      filePath: firstPath,
    });
    expect(narrowView.onInvokeAction).toHaveBeenNthCalledWith(2, inbox.id, {
      type: "reveal_in_finder",
      filePath: firstPath,
    });
    expect(narrowView.onInvokeAction).toHaveBeenNthCalledWith(3, inbox.id, {
      type: "copy_text",
      text: firstPath,
    });
    cleanup();

    const wideInbox: WidgetInstance = {
      ...inbox,
      grid: BENTO_AI_TEST_CONSTANTS.WIDE_INBOX_GRID,
    };
    const wideView = renderSingleWidgetHost(wideInbox, snapshot);
    expect(wideView.container.querySelectorAll(".sd-inbox-card--narrow")).toHaveLength(0);
    expect(wideView.container.querySelectorAll(".sd-widget-row-actions")).toHaveLength(2);
  });

  it("renders QuickNoteWidget warm amber band with inline copy and BlocksWidget AI Indigo Bento grid", async () => {
    const snapshot = cloneFixtureSnapshot();
    const note = snapshot.widgets.find((item) => item.id === "w-quick-note");
    expect(note).toBeDefined();
    if (note === undefined) {
      return;
    }

    const noteView = renderSingleWidgetHost(note, snapshot);
    expect(noteView.container.querySelector(".sd-note-sheet")).not.toBeNull();
    expect(noteView.container.querySelector(".sd-note-header-band")).not.toBeNull();
    expect(noteView.container.querySelector(".sd-note-body-inset")).not.toBeNull();
    const copyBtn = screen.getByRole("button", {
      name: SCHEMA_WIDGET_CONSTANTS.MENU_COPY_NOTE,
    });
    fireEvent.click(copyBtn);
    expect(noteView.onInvokeAction).toHaveBeenCalledWith(note.id, {
      type: "copy_text",
      text: note.state.content,
    });
    await waitFor(() => {
      expect(copyBtn.className).toContain("sd-note-copy-btn--copied");
    });
    cleanup();

    const blocksView = renderSingleWidgetHost(makeBentoBlocksWidget(), snapshot);
    const tint = blocksView.container
      .querySelector("[data-tint-color]")
      ?.getAttribute("data-tint-color");
    expect(tint).toBe(BENTO_AI_TEST_CONSTANTS.EXPECTED_BLOCKS_TINT);
    expect(blocksView.container.querySelector(".sd-block-header-icon")).not.toBeNull();
    expect(blocksView.container.querySelector(".sd-block-bento-2")).not.toBeNull();
    expect(blocksView.container.querySelectorAll(".sd-block-metric-tile")).toHaveLength(2);
    expect(blocksView.container.querySelector(".sd-block-progress-track")).not.toBeNull();
    expect(blocksView.container.querySelector(".sd-block-progress-fill--success")).not.toBeNull();
  });
});

describe("Sandbox shell stripping, AI layout beautify, and desktop status overlay", () => {
  afterEach(() => {
    cleanup();
    resetDom();
  });

  it("strips redundant HTML document shells and injects all 8 Bento utility classes", () => {
    const normalized = normalizeSandboxHtml(BENTO_AI_TEST_CONSTANTS.SANDBOX_WRAPPED_HTML);
    expect(normalized.extractedCss).toContain(BENTO_AI_TEST_CONSTANTS.SANDBOX_EXPECTED_CUSTOM_CSS);
    expect(normalized.bodyHtml).not.toMatch(/<!doctype|<html\b|<head\b|<body\b/i);
    expect(normalized.bodyHtml).toContain(BENTO_AI_TEST_CONSTANTS.SANDBOX_EXPECTED_TAIL_SCRIPT);

    const doc = assembleSandboxDocument({
      html: BENTO_AI_TEST_CONSTANTS.SANDBOX_WRAPPED_HTML,
      channelToken: BENTO_AI_TEST_CONSTANTS.SANDBOX_SHELL_CHANNEL_TOKEN,
      theme: DEFAULT_SANDBOX_THEME,
    });
    expect(doc.match(/<html\b/gi)).toHaveLength(1);
    expect(doc.match(/<body\b/gi)).toHaveLength(1);
    expect(doc).toContain(BENTO_AI_TEST_CONSTANTS.SANDBOX_EXPECTED_CUSTOM_CSS);
    for (const selector of BENTO_AI_TEST_CONSTANTS.SANDBOX_REQUIRED_BENTO_CLASSES) {
      expect(doc).toContain(selector);
    }
  });

  it("reuses widget.submitPrompt for edit beautify button and routes HUD chip via assistant.sendMessage", async () => {
    const editBridge = createObservableNativeBridge();
    try {
      render(<App bridgeClient={editBridge.client} />);
      const projectCard = await screen.findByRole("region", {
        name: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      });
      fireEvent.contextMenu(projectCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      const menu = await screen.findByRole("menu", {
        name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL,
      });
      fireEvent.click(
        within(menu).getByRole("menuitem", {
          name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL,
        }),
      );
      fireEvent.click(
        await screen.findByRole("button", {
          name: CANVAS_CONSTANTS.EDIT_BEAUTIFY_ARIA_LABEL,
        }),
      );
      await assertLayoutPlanReviewFlow(
        editBridge.calls,
        editBridge.statuses,
        CANVAS_CONSTANTS.EDIT_BEAUTIFY_PROMPT,
      );
    } finally {
      editBridge.client.dispose();
      cleanup();
    }

    const hudBridge = createObservableNativeBridge();
    try {
      render(<App bridgeClient={hudBridge.client} />);
      await screen.findByRole("region", {
        name: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      });
      act(() => hudBridge.controls.setWindowMode("hud"));
      fireEvent.click(
        await screen.findByRole("button", {
          name: BENTO_AI_TEST_CONSTANTS.HUD_BEAUTIFY_CHIP_ARIA,
        }),
      );
      fireEvent.click(
        screen.getByRole("button", {
          name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL,
        }),
      );
      const threadPanel = await screen.findByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL);
      await waitFor(() => {
        expect(threadPanel.textContent).toContain(
          BENTO_AI_TEST_CONSTANTS.EXPECTED_LAYOUT_SCORE_BADGE,
        );
      });
      expect(hudBridge.calls).toContainEqual(
        expect.objectContaining({
          method: BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
          params: expect.objectContaining({
            sessionId: expect.any(String),
            message: BENTO_AI_TEST_CONSTANTS.HUD_BEAUTIFY_PROMPT_TEXT,
          }),
        }),
      );
    } finally {
      hudBridge.client.dispose();
    }
  });

  it("renders zero overlay nodes on idle desktop and keeps DesktopPlannerStatusOverlay with dismissible error after leaving HUD", async () => {
    const deferred = createDeferredPromptBridge();
    try {
      const { container } = render(<App bridgeClient={deferred.client} />);
      await screen.findByRole("region", {
        name: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      });
      expect(container.querySelector('[data-window-mode="desktop"]')).not.toBeNull();
      expectCleanDesktopStatusLayer(container);

      await submitHudBeautifyAndReturnToDesktop(deferred);
      const statusSelector = `[data-hit-id="${PROMPT_BAR_CONSTANTS.STATUS_HIT_REGION_ID}"]`;
      await waitFor(() => {
        expect(screen.queryByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL)).toBeNull();
        const statusEl = container.querySelector<HTMLElement>(statusSelector);
        expect(statusEl).not.toBeNull();
        expect(statusEl?.tagName).toBe("BUTTON");
        expect(statusEl?.textContent).toContain(
          BENTO_AI_TEST_CONSTANTS.DESKTOP_OVERLAY_THINKING_MSG,
        );
        expect(statusEl?.parentElement?.style.top).toBe(
          `${CANVAS_CONSTANTS.DESKTOP_STATUS_TOP_OFFSET_PX}px`,
        );
      });

      act(() =>
        deferred.emitAssistantProgress({
          sessionId: deferred.getLastSessionId(),
          turnId: BENTO_AI_TEST_CONSTANTS.DESKTOP_OVERLAY_TURN_ID,
          phase: "tool_running",
          stepIndex: 1,
          tool: "arrange_desktop_layout",
          callId: BENTO_AI_TEST_CONSTANTS.DESKTOP_OVERLAY_CALL_ID,
          message: BENTO_AI_TEST_CONSTANTS.DESKTOP_OVERLAY_TOOL_SUMMARY,
          errorCode: null,
        }),
      );
      await waitFor(() => {
        const statusEl = container.querySelector<HTMLElement>(statusSelector);
        expect(statusEl?.getAttribute("data-review-stage")).toBe(
          BENTO_AI_TEST_CONSTANTS.DESKTOP_OVERLAY_VERIFYING_STAGE,
        );
        expect(statusEl?.textContent).toContain(
          BENTO_AI_TEST_CONSTANTS.DESKTOP_OVERLAY_TOOL_SUMMARY,
        );
      });

      act(() => {
        deferred.rejectAssistant(new Error(BENTO_AI_TEST_CONSTANTS.DESKTOP_OVERLAY_ERROR_MSG));
      });
      const alertEl = await screen.findByRole("alert");
      expect(alertEl.textContent).toContain(BENTO_AI_TEST_CONSTANTS.DESKTOP_OVERLAY_ERROR_MSG);
      expect(alertEl.getAttribute("data-hit-id")).toBe(PROMPT_BAR_CONSTANTS.ERROR_HIT_REGION_ID);
      expect(container.querySelector(statusSelector)).toBeNull();

      fireEvent.click(
        screen.getByRole("button", { name: CANVAS_CONSTANTS.DESKTOP_ERROR_DISMISS_ARIA }),
      );
      await waitFor(() => expectCleanDesktopStatusLayer(container));
    } finally {
      deferred.client.dispose();
    }
  });
});

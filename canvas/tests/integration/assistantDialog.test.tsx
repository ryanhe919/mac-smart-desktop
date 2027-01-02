// 验证悬浮对话助手多轮交互、涉锁确认/保持锁定、只读检查、撤销、重置、收起重展、六级 Esc 与热区同步。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  type CanvasUpdateHitRegionsParams,
  type MockBridgeControls,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { DRAWER_CONSTANTS } from "@features/drawer/constants";
import {
  ASSISTANT_THREAD_CONSTANTS,
  ASSISTANT_TOOL_LABELS,
  PROMPT_BAR_CONSTANTS,
} from "@features/prompt-bar/constants";
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { BRIDGE_INTEGRATION_CONSTANTS, ASSISTANT_DIALOG_TEST_CONSTANTS as C } from "./constants";
import { TRACE_INTEGRATION_CONSTANTS as TC } from "./traceConstants";

/** 记录测试期间发往原生 Bridge 的单次 RPC 调用。 */
interface RecordedCall {
  method: BridgeMethodName;
  params: unknown;
}

/** 构造记录全部 RPC 调用并透传至 MockBridge 的原生模式测试客户端。 */
function createRecordingBridge(): {
  client: BridgeClient;
  controls: MockBridgeControls;
  calls: RecordedCall[];
} {
  const inner = createMockBridge();
  const controls = inner.mockControls;
  if (controls === undefined) {
    throw new Error("Expected mockControls on createMockBridge()");
  }
  const calls: RecordedCall[] = [];
  const client: BridgeClient = {
    mode: "native",
    request: <M extends BridgeMethodName>(method: M, params: BridgeMethodMap[M]["params"]) => {
      calls.push({ method, params });
      return inner.request(method, params);
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return { client, controls, calls };
}

/** 在 SmartPromptBar 输入消息并提交。 */
async function sendChatMessage(message: string): Promise<void> {
  const input = await screen.findByLabelText(PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL);
  fireEvent.change(input, { target: { value: message } });
  fireEvent.click(screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL }));
}

/** 为匹配选择器的元素桩定非零客户端边界框以便验证热区上报。 */
function stubRectForSelector(container: HTMLElement, selector: string): void {
  const target = container.querySelector<HTMLElement>(selector);
  if (target === null) {
    return;
  }
  Object.defineProperty(target, "getBoundingClientRect", {
    configurable: true,
    value: () => ({
      left: C.THREAD_RECT_LEFT_PX,
      top: C.THREAD_RECT_TOP_PX,
      width: C.THREAD_RECT_WIDTH_PX,
      height: C.THREAD_RECT_HEIGHT_PX,
      right: C.THREAD_RECT_LEFT_PX + C.THREAD_RECT_WIDTH_PX,
      bottom: C.THREAD_RECT_TOP_PX + C.THREAD_RECT_HEIGHT_PX,
      x: C.THREAD_RECT_LEFT_PX,
      y: C.THREAD_RECT_TOP_PX,
      toJSON: () => ({}),
    }),
  });
}

/** 清理测试遗留全局属性与文档根节点样式。 */
function resetDom(): void {
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-render-surface");
  document.documentElement.removeAttribute("data-wallpaper-tone");
}

describe("Conversational AssistantThreadPanel integration", () => {
  afterEach(() => {
    cleanup();
    resetDom();
  });

  it("handles design clock, keep-only-clock cleanup with locked confirmation, confirm, undo, and reset", async () => {
    const { client, controls, calls } = createRecordingBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      await screen.findByLabelText(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);
      act(() => controls.setWindowMode("hud"));

      await sendChatMessage(C.DESIGN_CLOCK_PROMPT);
      await waitFor(() => {
        expect(container.querySelectorAll("[data-widget-id]")).toHaveLength(
          C.EXPECTED_COUNT_AFTER_CLOCK,
        );
      });

      await sendChatMessage(C.KEEP_ONLY_CLOCK_PROMPT);
      const thread = await screen.findByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL);
      await waitFor(() => {
        expect(container.querySelectorAll("[data-widget-id]")).toHaveLength(
          C.EXPECTED_COUNT_AFTER_UNLOCKED_CLEANUP,
        );
      });
      const confirmCard = thread.querySelector(".sd-locked-confirm-card");
      expect(confirmCard).not.toBeNull();
      expect(confirmCard?.textContent).toContain(C.LOCKED_PROJECT_TITLE);
      expect(confirmCard?.textContent).toContain(C.LOCKED_NOTE_TITLE);
      const cleanupTraces = thread.querySelectorAll(TC.SETTLED_TRACE_SELECTOR);
      expect(cleanupTraces.length).toBeGreaterThanOrEqual(2);
      const latestCleanupToggle = cleanupTraces[
        cleanupTraces.length - 1
      ]?.querySelector<HTMLButtonElement>(TC.TOGGLE_BTN_SELECTOR);
      expect(latestCleanupToggle?.getAttribute("aria-expanded")).toBe("true");

      fireEvent.click(
        within(thread).getByRole("button", {
          name: ASSISTANT_THREAD_CONSTANTS.CONFIRM_LOCKED_LABEL,
        }),
      );
      await waitFor(() => {
        expect(container.querySelectorAll("[data-widget-id]")).toHaveLength(
          C.EXPECTED_COUNT_ONLY_CLOCK,
        );
      });
      expect(calls).toContainEqual({
        method: BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
        params: expect.objectContaining({
          confirmLockedIds: [...C.EXPECTED_LOCKED_IDS],
        }),
      });
      expect(thread.textContent).toContain(ASSISTANT_THREAD_CONSTANTS.LOCKED_CONFIRMED_STATUS);

      const undoButtons = within(thread).getAllByRole("button", {
        name: ASSISTANT_THREAD_CONSTANTS.UNDO_ARIA_LABEL,
      });
      const latestUndo = undoButtons[undoButtons.length - 1];
      expect(latestUndo).toBeDefined();
      if (latestUndo !== undefined) {
        fireEvent.click(latestUndo);
      }
      await waitFor(() => {
        expect(container.querySelectorAll("[data-widget-id]")).toHaveLength(
          C.EXPECTED_COUNT_AFTER_UNLOCKED_CLEANUP,
        );
      });
      expect(calls.some((item) => item.method === BRIDGE_METHODS.ASSISTANT_UNDO_TURN)).toBe(true);
      expect(thread.textContent).toContain(ASSISTANT_THREAD_CONSTANTS.UNDONE_LABEL);

      fireEvent.click(
        within(thread).getByRole("button", {
          name: ASSISTANT_THREAD_CONSTANTS.NEW_CHAT_ARIA_LABEL,
        }),
      );
      await waitFor(() => {
        expect(screen.queryByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL)).toBeNull();
      });
      expect(calls.some((item) => item.method === BRIDGE_METHODS.ASSISTANT_RESET_SESSION)).toBe(
        true,
      );
      expect(container.querySelectorAll(".sd-prompt-suggestion-chip")).toHaveLength(
        C.EXPECTED_SUGGESTION_CHIP_COUNT,
      );
    } finally {
      client.dispose();
    }
  });

  it("supports keep-locked decision, read-only layout inspection, collapse/re-expand, and HitRegion sync", async () => {
    const { client, controls, calls } = createRecordingBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      await screen.findByLabelText(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);
      act(() => controls.setWindowMode("hud"));

      await sendChatMessage(C.INSPECT_LAYOUT_PROMPT);
      const thread = await screen.findByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL);
      await waitFor(() => {
        expect(thread.textContent).toContain(C.EXPECTED_INSPECT_SCORE_TEXT);
      });
      expect(
        within(thread).queryByRole("button", { name: ASSISTANT_THREAD_CONSTANTS.UNDO_ARIA_LABEL }),
      ).toBeNull();
      expect(container.querySelectorAll("[data-widget-id]")).toHaveLength(
        BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_FIXTURE_WIDGET_IDS.length,
      );

      stubRectForSelector(container, `[data-hit-id="${ASSISTANT_THREAD_CONSTANTS.HIT_REGION_ID}"]`);
      fireEvent(window, new Event("resize"));
      await waitFor(() => {
        const hitCalls = calls.filter(
          (item) => item.method === BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS,
        );
        const latest = hitCalls[hitCalls.length - 1]?.params as
          | CanvasUpdateHitRegionsParams
          | undefined;
        expect(latest?.regions).toContainEqual(
          expect.objectContaining({
            id: ASSISTANT_THREAD_CONSTANTS.HIT_REGION_ID,
            cornerRadius: ASSISTANT_THREAD_CONSTANTS.CORNER_RADIUS_PX,
            glassStyle: ASSISTANT_THREAD_CONSTANTS.GLASS_STYLE,
          }),
        );
      });

      fireEvent.click(
        within(thread).getByRole("button", {
          name: ASSISTANT_THREAD_CONSTANTS.COLLAPSE_ARIA_LABEL,
        }),
      );
      await waitFor(() => {
        expect(screen.queryByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL)).toBeNull();
      });
      const expandBtn = await screen.findByRole("button", {
        name: ASSISTANT_THREAD_CONSTANTS.EXPAND_ARIA_LABEL,
      });
      expect(expandBtn.textContent).toContain(C.EXPECTED_EXPANDED_MSG_COUNT_TEXT);
      fireEvent.click(expandBtn);
      const reopened = await screen.findByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL);

      await sendChatMessage(C.KEEP_ONLY_CLOCK_PROMPT);
      const keepBtn = await within(reopened).findByRole("button", {
        name: ASSISTANT_THREAD_CONSTANTS.KEEP_LOCKED_LABEL,
      });
      const callsBeforeKeep = calls.length;
      fireEvent.click(keepBtn);
      await waitFor(() => {
        expect(reopened.textContent).toContain(ASSISTANT_THREAD_CONSTANTS.LOCKED_KEPT_STATUS);
      });
      expect(calls.length).toBe(callsBeforeKeep);
    } finally {
      client.dispose();
    }
  });

  it("closes overlays in strict Escape order: menu, drawer, assistant thread, tweak bar, edit mode, then HUD", async () => {
    const { client, controls, calls } = createRecordingBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      const projectCard = await screen.findByRole("region", {
        name: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      });
      const noteCard = await screen.findByRole("region", {
        name: BRIDGE_INTEGRATION_CONSTANTS.QUICK_NOTE_ARIA_LABEL,
      });
      fireEvent.contextMenu(noteCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      fireEvent.click(
        within(await screen.findByRole("menu")).getByRole("menuitem", {
          name: CONTEXT_MENU_CONSTANTS.TWEAK_PROMPT_LABEL,
        }),
      );
      await sendChatMessage(C.INSPECT_LAYOUT_PROMPT);
      await screen.findByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL);
      fireEvent.contextMenu(projectCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      fireEvent.click(
        within(await screen.findByRole("menu")).getByRole("menuitem", {
          name: new RegExp(CONTEXT_MENU_CONSTANTS.VIEW_DRAWER_LABEL_PREFIX),
        }),
      );
      fireEvent.contextMenu(projectCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      await screen.findByRole("menu");

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => expect(screen.queryByRole("menu")).toBeNull());
      expect(
        screen.queryByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL }),
      ).not.toBeNull();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
      expect(screen.queryByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL)).not.toBeNull();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() =>
        expect(screen.queryByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL)).toBeNull(),
      );
      expect(screen.queryByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL)).not.toBeNull();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() =>
        expect(screen.queryByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL)).toBeNull(),
      );

      fireEvent.contextMenu(projectCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      fireEvent.click(
        within(await screen.findByRole("menu")).getByRole("menuitem", {
          name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL,
        }),
      );
      expect(container.querySelector('[data-edit-mode="true"]')).not.toBeNull();
      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() =>
        expect(container.querySelector('[data-edit-mode="false"]')).not.toBeNull(),
      );

      act(() => controls.setWindowMode("hud"));
      await screen.findByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL);
      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => {
        expect(calls.some((item) => item.method === BRIDGE_METHODS.CANVAS_DISMISS_HUD)).toBe(true);
      });
    } finally {
      client.dispose();
    }
  });

  it("renders generate_and_apply_wallpaper chip, updates data-wallpaper-tone, and restores tone on undo", async () => {
    const { client, controls, calls } = createRecordingBridge();
    try {
      render(<App bridgeClient={client} />);
      await screen.findByLabelText(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);
      expect(document.documentElement.dataset.wallpaperTone).toBe(C.WALLPAPER_TONE_INITIAL);
      act(() => controls.setWindowMode("hud"));

      await sendChatMessage(C.WALLPAPER_REPLACE_PROMPT);
      const thread = await screen.findByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL);
      await waitFor(() => {
        expect(document.documentElement.dataset.wallpaperTone).toBe(C.WALLPAPER_TONE_REPLACED);
      });
      const settledTrace = thread.querySelector(TC.SETTLED_TRACE_SELECTOR);
      expect(settledTrace).not.toBeNull();
      const traceToggle = settledTrace?.querySelector<HTMLButtonElement>(TC.TOGGLE_BTN_SELECTOR);
      expect(traceToggle).not.toBeNull();
      expect(traceToggle?.getAttribute("aria-expanded")).toBe("true");
      const wallpaperChip = thread.querySelector(C.WALLPAPER_TOOL_SELECTOR);
      expect(wallpaperChip).not.toBeNull();
      expect(wallpaperChip?.textContent).toContain(
        ASSISTANT_TOOL_LABELS.generate_and_apply_wallpaper,
      );
      expect(thread.querySelector(C.WALLPAPER_GLYPH_SVG_SELECTOR)).not.toBeNull();
      if (traceToggle !== null && traceToggle !== undefined) {
        fireEvent.click(traceToggle);
        expect(traceToggle.getAttribute("aria-expanded")).toBe("false");
        expect(thread.querySelector(C.WALLPAPER_TOOL_SELECTOR)).toBeNull();
        fireEvent.click(traceToggle);
        expect(traceToggle.getAttribute("aria-expanded")).toBe("true");
        expect(thread.querySelector(C.WALLPAPER_TOOL_SELECTOR)).not.toBeNull();
      }

      const undoBtn = within(thread).getByRole("button", {
        name: ASSISTANT_THREAD_CONSTANTS.UNDO_ARIA_LABEL,
      });
      fireEvent.click(undoBtn);
      await waitFor(() => {
        expect(document.documentElement.dataset.wallpaperTone).toBe(C.WALLPAPER_TONE_INITIAL);
      });
      expect(calls.some((item) => item.method === BRIDGE_METHODS.ASSISTANT_UNDO_TURN)).toBe(true);
      expect(thread.textContent).toContain(ASSISTANT_THREAD_CONSTANTS.UNDONE_LABEL);
    } finally {
      client.dispose();
    }
  });
});

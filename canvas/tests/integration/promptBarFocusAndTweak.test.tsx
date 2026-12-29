// 验证桌面态微调输入条失焦恢复聚焦、表单空白区与微调芯片点击聚焦及关闭按钮零误提交行为。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { App } from "../../src/App";
import { BRIDGE_INTEGRATION_CONSTANTS, SANDBOX_PROMPT_TEST_CONSTANTS } from "./constants";

/** 记录测试期间发往原生桥接客户端的 RPC 请求明细。 */
interface RecordedRpcCall {
  method: BridgeMethodName;
  params: unknown;
}

/** 构造记录全部 RPC 请求并透传至共享夹具 Mock 的原生模式客户端。 */
function createRecordingNativeBridge(): { client: BridgeClient; calls: RecordedRpcCall[] } {
  const inner = createMockBridge();
  const calls: RecordedRpcCall[] = [];
  const client: BridgeClient = {
    mode: "native",
    request: <M extends BridgeMethodName>(method: M, params: BridgeMethodMap[M]["params"]) => {
      calls.push({ method, params });
      return inner.request(method, params);
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return { client, calls };
}

/** 清理测试结束后的全局调试句柄与文档根属性。 */
function resetDomState(): void {
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-render-surface");
}

/** 在桌面态通过右键上下文菜单打开速记便签的原位微调输入条并返回输入框元素。 */
async function openQuickNoteTweakBar(): Promise<HTMLInputElement> {
  const noteCard = await screen.findByRole("region", {
    name: BRIDGE_INTEGRATION_CONSTANTS.QUICK_NOTE_ARIA_LABEL,
  });
  fireEvent.contextMenu(noteCard, {
    clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
    clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
  });
  const menu = await screen.findByRole("menu", {
    name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL,
  });
  fireEvent.click(
    within(menu).getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.TWEAK_PROMPT_LABEL }),
  );
  return screen.findByLabelText<HTMLInputElement>(PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL);
}

describe("SmartPromptBar desktop tweak auto-focus and clear button isolation", () => {
  afterEach(() => {
    cleanup();
    resetDomState();
  });

  it("refocuses prompt input automatically on window focus event after blurring", async () => {
    const { client } = createRecordingNativeBridge();
    try {
      render(<App bridgeClient={client} />);
      const input = await openQuickNoteTweakBar();
      await waitFor(() => {
        expect(document.activeElement).toBe(input);
      });

      input.blur();
      expect(document.activeElement).not.toBe(input);

      act(() => {
        window.dispatchEvent(new Event(SANDBOX_PROMPT_TEST_CONSTANTS.WINDOW_FOCUS_EVENT_NAME));
      });
      expect(document.activeElement).toBe(input);
    } finally {
      client.dispose();
    }
  });

  it("focuses input when clicking form blank area or tweak chip text, and clears without submitting on close button", async () => {
    const { client, calls } = createRecordingNativeBridge();
    try {
      render(<App bridgeClient={client} />);
      const input = await openQuickNoteTweakBar();
      const form = input.closest(SANDBOX_PROMPT_TEST_CONSTANTS.PROMPT_FORM_SELECTOR);
      expect(form).not.toBeNull();
      if (form === null) {
        return;
      }

      input.blur();
      expect(document.activeElement).not.toBe(input);
      fireEvent.click(form);
      expect(document.activeElement).toBe(input);

      input.blur();
      expect(document.activeElement).not.toBe(input);
      const chipLabel = `${PROMPT_BAR_CONSTANTS.TWEAK_CHIP_PREFIX}${BRIDGE_INTEGRATION_CONSTANTS.QUICK_NOTE_ARIA_LABEL}`;
      const chipText = screen.getByText(chipLabel);
      fireEvent.click(chipText);
      expect(document.activeElement).toBe(input);

      fireEvent.change(input, {
        target: { value: SANDBOX_PROMPT_TEST_CONSTANTS.TWEAK_DRAFT_BEFORE_CANCEL },
      });
      const clearButton = screen.getByRole("button", {
        name: PROMPT_BAR_CONSTANTS.TWEAK_CLEAR_ARIA_LABEL,
      });
      fireEvent.click(clearButton);

      await waitFor(() => {
        expect(screen.queryByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL)).toBeNull();
      });
      expect(
        calls.some(
          (item) =>
            item.method === BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT ||
            item.method === BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
        ),
      ).toBe(false);
    } finally {
      client.dispose();
    }
  });
});

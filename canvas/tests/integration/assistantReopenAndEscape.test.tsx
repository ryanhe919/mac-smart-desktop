// 回归验证核心对话收起可重展、错误条可关闭不吞入口、桌面状态胶囊直达 HUD 与 9 级 Escape 含 IME 守卫。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { ASSISTANT_THREAD_CONSTANTS, PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { act, cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { type ReactNode, useState } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { type CanvasEscapeConfig, useCanvasEscapeKey } from "../../src/useCanvasLifecycle";
import { resetDom } from "./bentoTestSupport";
import { BRIDGE_INTEGRATION_CONSTANTS } from "./constants";
import { INTERACTION_CLOSURE_CONSTANTS as IC } from "./interactionClosureConstants";

/** 记录 RPC 调用并支持按轮次控制挂起、涉锁确认或失败的对话桥接桩返回结构。 */
interface ScriptedAssistantBridge {
  client: BridgeClient;
  calls: { method: BridgeMethodName; params: unknown }[];
  setWindowMode: (mode: "desktop" | "hud") => void;
  queueMode: (mode: "deferred" | "success" | "locked_confirm" | "fail") => void;
  resolveDeferred: (replyText?: string) => void;
}

/** 构造挂起态 Promise 及其外部结算函数。 */
function createDeferredPromise<T>() {
  let resolveFn: (value: T) => void = () => undefined;
  let rejectFn: (reason: unknown) => void = () => undefined;
  const promise = new Promise<T>((resolve, reject) => {
    resolveFn = resolve;
    rejectFn = reject;
  });
  return { promise, resolve: resolveFn, reject: rejectFn };
}

/** 构造指定轮次脚本化结果的 AssistantSendMessageResult 载荷。 */
function makeAssistantResult(
  snapshot: StateSnapshot,
  sessionId: string,
  kind: "success" | "locked_confirm",
  replyOverride?: string,
) {
  const isLocked = kind === "locked_confirm";
  return {
    sessionId,
    turnId: isLocked ? IC.MOCK_TURN_ID_LOCKED : IC.MOCK_TURN_ID_FIRST,
    reply: replyOverride ?? (isLocked ? IC.MOCK_LOCKED_REPLY : IC.MOCK_FIRST_REPLY),
    toolCalls: [],
    canUndo: false,
    visualScore: null,
    pendingConfirmation: isLocked
      ? {
          operation: "archive" as const,
          widgetIds: [IC.MOCK_LOCKED_WIDGET_ID],
          widgetTitles: [IC.MOCK_LOCKED_WIDGET_TITLE],
          promptText: IC.MOCK_LOCKED_PROMPT_TEXT,
        }
      : null,
    snapshot,
  };
}

/** 构造可记录全部 RPC 调用并精确控制对话请求挂起、报错、涉锁确认与模式切换的桥接桩。 */
function createScriptedAssistantBridge(): ScriptedAssistantBridge {
  const mock = createMockBridge();
  const calls: { method: BridgeMethodName; params: unknown }[] = [];
  const modeQueue: ("deferred" | "success" | "locked_confirm" | "fail")[] = [];
  let cachedSnapshot: StateSnapshot | null = null;
  let activeDeferred: ReturnType<typeof createDeferredPromise<unknown>> | null = null;
  let lastSessionId = "sess-scripted";

  const handleAssistantCall = async (params: unknown): Promise<unknown> => {
    const record = params as { sessionId?: string };
    lastSessionId = record.sessionId ?? lastSessionId;
    const mode = modeQueue.shift() ?? "success";
    const snapshot = cachedSnapshot ?? (await mock.request(BRIDGE_METHODS.CANVAS_READY, {}));
    if (mode === "fail") {
      throw new Error(IC.MOCK_ERROR_MESSAGE);
    }
    if (mode === "deferred") {
      activeDeferred = createDeferredPromise<unknown>();
      return activeDeferred.promise;
    }
    return makeAssistantResult(snapshot, lastSessionId, mode);
  };

  const setMode = (mode: "desktop" | "hud"): void => {
    if (cachedSnapshot !== null) {
      cachedSnapshot = { ...cachedSnapshot, windowMode: mode };
    }
    mock.mockControls?.setWindowMode(mode);
  };

  const client: BridgeClient = {
    mode: "native",
    request: async <M extends BridgeMethodName>(
      method: M,
      params: BridgeMethodMap[M]["params"],
    ): Promise<BridgeMethodMap[M]["result"]> => {
      calls.push({ method, params });
      if (method === BRIDGE_METHODS.CANVAS_ENTER_HUD) {
        setMode("hud");
        return {} as BridgeMethodMap[M]["result"];
      }
      if (method === BRIDGE_METHODS.CANVAS_CLEAR_PLANNER_STATUS) {
        return {} as BridgeMethodMap[M]["result"];
      }
      if (method === BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE) {
        return (await handleAssistantCall(params)) as BridgeMethodMap[M]["result"];
      }
      const result = await mock.request(method, params);
      if (method === BRIDGE_METHODS.CANVAS_READY) {
        cachedSnapshot = result as StateSnapshot;
      }
      return result;
    },
    subscribe: (topic, handler) => mock.subscribe(topic, handler),
    dispose: () => {
      mock.dispose();
    },
  };

  return {
    client,
    calls,
    setWindowMode: setMode,
    queueMode: (mode) => modeQueue.push(mode),
    resolveDeferred: (replyText) => {
      if (activeDeferred !== null && cachedSnapshot !== null) {
        activeDeferred.resolve(
          makeAssistantResult(cachedSnapshot, lastSessionId, "success", replyText),
        );
        activeDeferred = null;
        mock.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.PLANNER_STATUS, {
          state: "idle",
          requestId: null,
          targetWidgetId: null,
          message: null,
          errorCode: null,
        });
      }
    },
  };
}

/** 在当前可见的 Smart Prompt Bar 中填充文本并点击提交按钮。 */
function submitInPromptBar(text: string): void {
  const input = screen.getByLabelText(PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL);
  fireEvent.change(input, { target: { value: text } });
  fireEvent.click(screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL }));
}

/** 测试用 Harness 组件，挂载真实 useCanvasEscapeKey 以便完整验证 9 级优先级与 IME 守卫。 */
function EscapePriorityHarness({ orderLog }: { orderLog: string[] }): ReactNode {
  const [flags, setFlags] = useState({
    hasOpenMenu: true,
    isStyleStudioOpen: true,
    isPluginOverlayOpen: true,
    isDrawerOpen: true,
    isAssistantThreadOpen: true,
    isPromptTweakOpen: true,
    isEditMode: true,
    isHudMode: true,
  });
  const closeLayer = (key: keyof typeof flags, label: string): void => {
    setFlags((prev) => ({ ...prev, [key]: false }));
    orderLog.push(label);
  };
  const config: CanvasEscapeConfig = {
    ...flags,
    closeMenu: () => closeLayer("hasOpenMenu", "L1:menu"),
    closeStyleStudio: () => closeLayer("isStyleStudioOpen", "L2:style"),
    closePluginOverlays: () => closeLayer("isPluginOverlayOpen", "L3:plugin"),
    closeDrawer: () => closeLayer("isDrawerOpen", "L4:drawer"),
    collapseAssistant: () => closeLayer("isAssistantThreadOpen", "L5:assistant"),
    closePromptTweak: () => closeLayer("isPromptTweakOpen", "L6:tweak"),
    exitEditMode: () => closeLayer("isEditMode", "L7:edit"),
    dismissHUD: async () => closeLayer("isHudMode", "L8:hud"),
  };
  useCanvasEscapeKey(config);
  return (
    <select aria-label="test-native-select">
      <option value="a">A</option>
    </select>
  );
}

describe("Assistant collapse/reopen closure, error dismissal, desktop HUD entry, and 9-level Escape", () => {
  afterEach(() => {
    cleanup();
    resetDom();
    vi.restoreAllMocks();
  });

  it("allows collapsing busy assistant thread and immediately reopening via clickable PromptStatusPill", async () => {
    const bridge = createScriptedAssistantBridge();
    bridge.queueMode("deferred");
    try {
      const { container } = render(<App bridgeClient={bridge.client} />);
      await screen.findByRole("region", {
        name: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      });
      act(() => bridge.setWindowMode("hud"));
      await screen.findByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL);

      submitInPromptBar(IC.BUSY_PROMPT);
      await screen.findByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL);

      fireEvent.click(
        screen.getByRole("button", { name: ASSISTANT_THREAD_CONSTANTS.COLLAPSE_ARIA_LABEL }),
      );
      await waitFor(() =>
        expect(screen.queryByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL)).toBeNull(),
      );

      const statusSelector = `[data-hit-id="${PROMPT_BAR_CONSTANTS.STATUS_HIT_REGION_ID}"]`;
      const statusPill = await waitFor(() => {
        const el = container.querySelector<HTMLElement>(statusSelector);
        expect(el).not.toBeNull();
        return el as HTMLElement;
      });
      expect(statusPill.tagName).toBe("BUTTON");
      expect(statusPill.textContent).toContain(ASSISTANT_THREAD_CONSTANTS.EXPAND_STATUS_HINT);

      fireEvent.click(statusPill);
      await screen.findByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL);
      act(() => bridge.resolveDeferred());
    } finally {
      bridge.client.dispose();
    }
  });

  it("dismisses PromptErrorBanner via canvas.clearPlannerStatus without swallowing ExpandAssistantPill", async () => {
    const bridge = createScriptedAssistantBridge();
    bridge.queueMode("success");
    bridge.queueMode("fail");
    try {
      render(<App bridgeClient={bridge.client} />);
      await screen.findByRole("region", {
        name: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      });
      act(() => bridge.setWindowMode("hud"));
      await screen.findByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL);

      submitInPromptBar(IC.BUSY_PROMPT);
      await waitFor(() => {
        expect(
          screen.getByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL).textContent,
        ).toContain(IC.MOCK_FIRST_REPLY);
      });

      submitInPromptBar(IC.SECOND_PROMPT);
      await screen.findByRole("alert");

      fireEvent.click(
        screen.getByRole("button", { name: ASSISTANT_THREAD_CONSTANTS.COLLAPSE_ARIA_LABEL }),
      );
      await waitFor(() =>
        expect(screen.queryByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL)).toBeNull(),
      );

      expect(screen.getByRole("alert").textContent).toContain(IC.MOCK_ERROR_MESSAGE);
      const expandPill = screen.getByRole("button", {
        name: ASSISTANT_THREAD_CONSTANTS.EXPAND_ARIA_LABEL,
      });
      expect(expandPill.textContent).toContain(ASSISTANT_THREAD_CONSTANTS.EXPAND_LABEL_PREFIX);

      fireEvent.click(
        screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.DISMISS_ERROR_ARIA_LABEL }),
      );
      await waitFor(() => expect(screen.queryByRole("alert")).toBeNull());
      expect(
        bridge.calls.some((item) => item.method === BRIDGE_METHODS.CANVAS_CLEAR_PLANNER_STATUS),
      ).toBe(true);

      fireEvent.click(
        screen.getByRole("button", { name: ASSISTANT_THREAD_CONSTANTS.EXPAND_ARIA_LABEL }),
      );
      await screen.findByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL);
    } finally {
      bridge.client.dispose();
    }
  });

  it("shows amber pending-locked reminder and enters HUD + expands thread from desktop top pills", async () => {
    const bridge = createScriptedAssistantBridge();
    bridge.queueMode("locked_confirm");
    bridge.queueMode("deferred");
    try {
      const { container } = render(<App bridgeClient={bridge.client} />);
      await screen.findByRole("region", {
        name: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      });
      act(() => bridge.setWindowMode("hud"));
      await screen.findByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL);

      submitInPromptBar(IC.LOCKED_CONFIRM_PROMPT);
      await waitFor(() => {
        expect(container.querySelector(".sd-locked-confirm-card")).not.toBeNull();
      });

      fireEvent.click(
        screen.getByRole("button", { name: ASSISTANT_THREAD_CONSTANTS.COLLAPSE_ARIA_LABEL }),
      );
      const pendingExpand = await screen.findByRole("button", {
        name: ASSISTANT_THREAD_CONSTANTS.EXPAND_PENDING_ARIA_LABEL,
      });
      expect(pendingExpand.className).toContain("sd-assistant-expand-pill--pending");

      act(() => bridge.setWindowMode("desktop"));
      const desktopConfirmPill = await waitFor(() => {
        const el = container.querySelector<HTMLElement>('[data-pending-locked-reminder="true"]');
        expect(el).not.toBeNull();
        return el as HTMLElement;
      });
      const confirmTrigger = desktopConfirmPill.querySelector<HTMLButtonElement>(
        ".sd-desktop-confirm-trigger",
      );
      expect(confirmTrigger).not.toBeNull();
      if (confirmTrigger !== null) {
        fireEvent.click(confirmTrigger);
      }

      await waitFor(() => {
        expect(bridge.calls.some((item) => item.method === BRIDGE_METHODS.CANVAS_ENTER_HUD)).toBe(
          true,
        );
        expect(screen.queryByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL)).not.toBeNull();
      });

      submitInPromptBar(IC.BUSY_PROMPT);
      act(() => bridge.setWindowMode("desktop"));
      const desktopStatusBtn = await waitFor(() => {
        const el = container.querySelector<HTMLElement>(
          `[data-hit-id="${PROMPT_BAR_CONSTANTS.STATUS_HIT_REGION_ID}"]`,
        );
        expect(el?.tagName).toBe("BUTTON");
        return el as HTMLElement;
      });
      const enterCallsBefore = bridge.calls.filter(
        (item) => item.method === BRIDGE_METHODS.CANVAS_ENTER_HUD,
      ).length;
      fireEvent.click(desktopStatusBtn);
      await waitFor(() => {
        const enterCallsAfter = bridge.calls.filter(
          (item) => item.method === BRIDGE_METHODS.CANVAS_ENTER_HUD,
        ).length;
        expect(enterCallsAfter).toBe(enterCallsBefore + 1);
        expect(screen.queryByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL)).not.toBeNull();
      });
      act(() => bridge.resolveDeferred());
    } finally {
      bridge.client.dispose();
    }
  });

  it("enforces Level 0 IME and select guards and strict 9-level Escape convergence without skipping", () => {
    const orderLog: string[] = [];
    render(<EscapePriorityHarness orderLog={orderLog} />);

    fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY, isComposing: true });
    fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY, keyCode: IC.IME_KEY_CODE });
    const prevented = new KeyboardEvent("keydown", {
      key: CANVAS_CONSTANTS.HUD_DISMISS_KEY,
      cancelable: true,
    });
    prevented.preventDefault();
    window.dispatchEvent(prevented);
    fireEvent.keyDown(screen.getByLabelText("test-native-select"), {
      key: CANVAS_CONSTANTS.HUD_DISMISS_KEY,
    });
    expect(orderLog).toEqual([]);

    for (let idx = 0; idx < IC.ESCAPE_LAYER_COUNT; idx += 1) {
      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
    }
    expect(orderLog).toEqual([
      "L1:menu",
      "L2:style",
      "L3:plugin",
      "L4:drawer",
      "L5:assistant",
      "L6:tweak",
      "L7:edit",
      "L8:hud",
    ]);
  });
});

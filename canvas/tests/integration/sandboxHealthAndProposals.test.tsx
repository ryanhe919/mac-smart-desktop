// 验证沙箱 sd:sandbox:health 认证边界、创造导向 HUD 占位与动态建议、气泡提案胶囊及偏好记忆工具渲染。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  type MockBridgeControls,
  type SafeAction,
  type SandboxWidgetInstance,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { AssistantThreadPanel } from "@features/prompt-bar/AssistantThreadPanel";
import {
  ASSISTANT_THREAD_CONSTANTS,
  ASSISTANT_TOOL_LABELS,
  PROMPT_BAR_CONSTANTS,
} from "@features/prompt-bar/constants";
import type { AssistantThreadMessage } from "@store/assistantState";
import { act, cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { type SandboxHealthReport, SandboxWidgetHost } from "@widgets/sandbox/SandboxWidgetHost";
import {
  DEFAULT_SANDBOX_THEME,
  SANDBOX_CONSTANTS,
  SANDBOX_MESSAGE_TYPES,
} from "@widgets/sandbox/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { App } from "../../src/App";
import { BRIDGE_INTEGRATION_CONSTANTS, SANDBOX_PROMPT_TEST_CONSTANTS } from "./constants";
import { CREATIVE_INTEGRATION_CONSTANTS as C } from "./creativeConstants";

/** 记录测试期间发往 Bridge 的 RPC 方法与参数。 */
interface RecordedRpc {
  method: BridgeMethodName;
  params: unknown;
}

/** 构造用于健康遥测边界验证的隔离沙箱小组件夹具。 */
function makeHealthSandboxWidget(): SandboxWidgetInstance {
  return {
    id: SANDBOX_PROMPT_TEST_CONSTANTS.WIDGET_ID,
    title: SANDBOX_PROMPT_TEST_CONSTANTS.WIDGET_TITLE,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "S",
    grid: { x: 4, y: 0, w: 2, h: 2 },
    priorityScore: 0.9,
    userPrompt: SANDBOX_PROMPT_TEST_CONSTANTS.CREATE_SANDBOX_PROMPT,
    capabilities: { subscriptions: ["system.time"], actions: ["copy_text"], storage: false },
    state: {},
    version: 1,
    createdAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    updatedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    lastInteractedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    sandbox: {
      bundleVersion: 1,
      html: SANDBOX_PROMPT_TEST_CONSTANTS.SANDBOX_HTML,
      cspProfile: "strict_no_network",
      auditedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
      contentHash: SANDBOX_PROMPT_TEST_CONSTANTS.CONTENT_HASH,
    },
  };
}

/** 挂载 SandboxWidgetHost 并提取随机 channelToken 与伪 contentWindow。 */
function mountHealthSandboxHarness() {
  const onReportHealth = vi.fn<(report: SandboxHealthReport) => void>();
  const onInvokeAction = vi.fn<(id: string, action: SafeAction) => Promise<void>>(() =>
    Promise.resolve(),
  );
  const onUpdateState = vi.fn<(id: string, patch: Record<string, unknown>) => Promise<void>>(() =>
    Promise.resolve(),
  );
  const signals = structuredClone((desktopSnapshotFixture as StateSnapshot).signals);
  const view = render(
    <SandboxWidgetHost
      widget={makeHealthSandboxWidget()}
      signals={signals}
      theme={DEFAULT_SANDBOX_THEME}
      isEditing={false}
      isInteracting={false}
      onInvokeAction={onInvokeAction}
      onUpdateState={onUpdateState}
      onReportHealth={onReportHealth}
    />,
  );
  const iframe = view.container.querySelector("iframe");
  if (iframe === null) {
    throw new Error("Expected sandbox iframe");
  }
  const match = SANDBOX_PROMPT_TEST_CONSTANTS.TOKEN_EXTRACT_REGEX.exec(
    iframe.getAttribute("srcdoc") ?? "",
  );
  const channelToken = match?.[1] ?? "";
  const frameWindow = { postMessage: vi.fn() };
  Object.defineProperty(iframe, "contentWindow", { value: frameWindow, configurable: true });
  return { view, iframe, channelToken, frameWindow, onReportHealth };
}

/** 构造记录 RPC 调用并透传至 MockBridge 的原生模式测试客户端。 */
function createRecordingCreativeBridge(): {
  client: BridgeClient;
  controls: MockBridgeControls;
  calls: RecordedRpc[];
} {
  const inner = createMockBridge();
  const controls = inner.mockControls;
  if (controls === undefined) {
    throw new Error("Expected mockControls");
  }
  const calls: RecordedRpc[] = [];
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

/** 清理全局模拟控制句柄与根样式属性。 */
function resetCreativeDom(): void {
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-render-surface");
}

describe("SandboxWidgetHost sd:sandbox:health trust boundary", () => {
  afterEach(() => {
    cleanup();
    resetCreativeDom();
  });

  it("updates host diagnostic data attributes on authentic health frame and blocks forged token or source", () => {
    const { view, channelToken, frameWindow, onReportHealth } = mountHealthSandboxHarness();
    const hostEl = view.container.querySelector<HTMLElement>(C.HOST_WRAPPER_SELECTOR);
    expect(hostEl).not.toBeNull();
    expect(hostEl?.getAttribute("data-sandbox-error")).toBeNull();
    expect(hostEl?.getAttribute("data-sandbox-blank")).toBeNull();
    expect(hostEl?.getAttribute("data-sandbox-overflow")).toBeNull();

    act(() => {
      window.dispatchEvent(
        new MessageEvent("message", {
          source: frameWindow as unknown as MessageEventSource,
          data: {
            channelToken: SANDBOX_PROMPT_TEST_CONSTANTS.WRONG_CHANNEL_TOKEN,
            type: SANDBOX_MESSAGE_TYPES.HEALTH,
            runtimeError: C.HEALTH_FORGED_ERROR_TEXT,
            isBlank: true,
            isOverflowing: true,
          },
        }),
      );
      window.dispatchEvent(
        new MessageEvent("message", {
          source: window,
          data: {
            channelToken,
            type: SANDBOX_MESSAGE_TYPES.HEALTH,
            runtimeError: C.HEALTH_FORGED_ERROR_TEXT,
            isBlank: true,
            isOverflowing: true,
          },
        }),
      );
    });
    expect(onReportHealth).not.toHaveBeenCalled();
    expect(hostEl?.getAttribute("data-sandbox-error")).toBeNull();
    expect(hostEl?.getAttribute("data-sandbox-blank")).toBeNull();
    expect(hostEl?.getAttribute("data-sandbox-overflow")).toBeNull();

    act(() => {
      window.dispatchEvent(
        new MessageEvent("message", {
          source: frameWindow as unknown as MessageEventSource,
          data: {
            channelToken,
            type: SANDBOX_MESSAGE_TYPES.HEALTH,
            runtimeError: C.HEALTH_ERROR_TEXT,
            isBlank: true,
            isOverflowing: true,
          },
        }),
      );
    });
    expect(onReportHealth).toHaveBeenLastCalledWith({
      runtimeError: C.HEALTH_ERROR_TEXT,
      isBlank: true,
      isOverflowing: true,
    });
    expect(hostEl?.getAttribute("data-sandbox-error")).toBe(C.HEALTH_ERROR_TEXT);
    expect(hostEl?.getAttribute("data-sandbox-blank")).toBe("true");
    expect(hostEl?.getAttribute("data-sandbox-overflow")).toBe("true");

    const overlongError = C.HEALTH_OVERLONG_PAD_CHAR.repeat(C.HEALTH_OVERLONG_LENGTH);
    act(() => {
      window.dispatchEvent(
        new MessageEvent("message", {
          source: frameWindow as unknown as MessageEventSource,
          data: {
            channelToken,
            type: SANDBOX_MESSAGE_TYPES.HEALTH,
            runtimeError: overlongError,
            isBlank: false,
            isOverflowing: false,
          },
        }),
      );
    });
    expect(hostEl?.getAttribute("data-sandbox-error")?.length).toBe(
      SANDBOX_CONSTANTS.HEALTH_MAX_ERROR_LENGTH,
    );
    expect(hostEl?.getAttribute("data-sandbox-blank")).toBeNull();
    expect(hostEl?.getAttribute("data-sandbox-overflow")).toBeNull();
  });
});

describe("Creative HUD suggestions, proposal chips, and preference memory tool integration", () => {
  afterEach(() => {
    cleanup();
    resetCreativeDom();
  });

  it("renders bounded proposal chips from bridge boundary, disables them while busy, and invokes onSelectProposal on click", () => {
    const onSelectProposal = vi.fn();
    const boundedProposals = C.FOUR_PROPOSALS.slice(0, C.MAX_RENDERED_PROPOSALS);
    const message: AssistantThreadMessage = {
      id: C.PROPOSAL_MSG_ID,
      role: "assistant",
      turnId: C.PROPOSAL_TURN_ID,
      content: C.PROPOSAL_REPLY_TEXT,
      ts: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
      suggestions: boundedProposals,
    };
    const { container, rerender } = render(
      <AssistantThreadPanel
        messages={[message]}
        liveToolProgress={[]}
        liveThinkingMessage={null}
        isBusy={false}
        reducedMotion={true}
        focusedWidgetTitle={null}
        onConfirmLocked={vi.fn()}
        onKeepLocked={vi.fn()}
        onUndoTurn={vi.fn()}
        onResetSession={vi.fn()}
        onCollapse={vi.fn()}
        onSelectProposal={onSelectProposal}
      />,
    );
    const chips = container.querySelectorAll<HTMLButtonElement>(C.PROPOSAL_CHIP_SELECTOR);
    expect(chips).toHaveLength(C.MAX_RENDERED_PROPOSALS);
    expect(Array.from(chips).map((el) => el.textContent?.trim())).toEqual(
      C.FOUR_PROPOSALS.slice(0, C.MAX_RENDERED_PROPOSALS).map((item) => item.label),
    );
    const firstChip = chips[0];
    expect(firstChip?.disabled).toBe(false);
    if (firstChip !== undefined) {
      fireEvent.click(firstChip);
    }
    expect(onSelectProposal).toHaveBeenCalledWith(C.FOUR_PROPOSALS[0]?.prompt);

    rerender(
      <AssistantThreadPanel
        messages={[message]}
        liveToolProgress={[]}
        liveThinkingMessage={null}
        isBusy={true}
        reducedMotion={true}
        focusedWidgetTitle={null}
        onConfirmLocked={vi.fn()}
        onKeepLocked={vi.fn()}
        onUndoTurn={vi.fn()}
        onResetSession={vi.fn()}
        onCollapse={vi.fn()}
        onSelectProposal={onSelectProposal}
      />,
    );
    const busyChips = container.querySelectorAll<HTMLButtonElement>(C.PROPOSAL_CHIP_SELECTOR);
    expect(busyChips).toHaveLength(C.MAX_RENDERED_PROPOSALS);
    for (const chip of Array.from(busyChips)) {
      expect(chip.disabled).toBe(true);
    }
  });

  it("renders creative HUD placeholder, 4 dynamic chips, save_user_preference tool chip, and clickable proposals", async () => {
    const { client, controls, calls } = createRecordingCreativeBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      await screen.findByLabelText(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);
      act(() => controls.setWindowMode("hud"));

      const input = await screen.findByLabelText<HTMLInputElement>(
        PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL,
      );
      expect(input.placeholder).toBe(PROMPT_BAR_CONSTANTS.DEFAULT_PLACEHOLDER);
      const hudChips = Array.from(
        container.querySelectorAll<HTMLButtonElement>(".sd-prompt-suggestion-chip"),
      ).map((el) => el.textContent?.trim());
      expect(hudChips).toEqual([...C.EXPECTED_DYNAMIC_CHIP_LABELS]);

      fireEvent.change(input, { target: { value: C.PREFERENCE_PROMPT } });
      fireEvent.click(screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL }));
      const thread = await screen.findByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL);
      await waitFor(() => {
        const memChip = thread.querySelector(C.MEMORY_TOOL_SELECTOR);
        expect(memChip).not.toBeNull();
        expect(memChip?.textContent).toContain(ASSISTANT_TOOL_LABELS.save_user_preference);
      });
      expect(
        thread.querySelector(`button[aria-label="${ASSISTANT_THREAD_CONSTANTS.UNDO_ARIA_LABEL}"]`),
      ).toBeNull();

      fireEvent.change(input, { target: { value: C.WORKBENCH_CONSULT_PROMPT } });
      fireEvent.click(screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL }));
      await waitFor(() => {
        expect(thread.querySelectorAll(C.PROPOSAL_CHIP_SELECTOR)).toHaveLength(
          C.MAX_RENDERED_PROPOSALS,
        );
      });
      const firstProposal = thread.querySelector<HTMLButtonElement>(C.PROPOSAL_CHIP_SELECTOR);
      const proposalPrompt = firstProposal?.getAttribute("title") ?? "";
      expect(proposalPrompt.length).toBeGreaterThan(0);
      if (firstProposal !== null) {
        fireEvent.click(firstProposal);
      }
      await waitFor(() => {
        expect(calls).toContainEqual({
          method: BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE,
          params: expect.objectContaining({ message: proposalPrompt }),
        });
      });
    } finally {
      client.dispose();
    }
  });
});

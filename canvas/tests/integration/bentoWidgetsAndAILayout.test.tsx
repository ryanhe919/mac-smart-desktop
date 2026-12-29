// 验证六类 Apple WidgetKit Bento 组件富质感、沙箱文档壳清洗与编辑态/HUD AI 美化布局闭环。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  type MockBridgeControls,
  type PlannerStatusPayload,
  type SafeAction,
  type SchemaWidgetInstance,
  type StateSnapshot,
  type WidgetInstance,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { WidgetHost } from "@widgets/core/WidgetHost";
import { DEFAULT_SANDBOX_THEME } from "@widgets/sandbox/constants";
import { assembleSandboxDocument, normalizeSandboxHtml } from "@widgets/sandbox/sandboxDocument";
import { SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { defaultWidgetRegistry } from "@widgets/schema/index";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { BENTO_AI_TEST_CONSTANTS, BRIDGE_INTEGRATION_CONSTANTS } from "./constants";

/** 记录测试期间通过原生 Bridge 发出的单次 RPC 调用参数与结果。 */
interface RecordedPromptCall {
  method: BridgeMethodName;
  params: unknown;
  result?: unknown;
}

/** 构造独立加载的共享夹具桌面状态快照深拷贝。 */
function cloneFixtureSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

/** 渲染单个指定小组件宿主并返回容器与记录的安全动作模拟函数。 */
function renderSingleWidgetHost(widget: WidgetInstance, snapshot: StateSnapshot) {
  const onInvokeAction = vi.fn<(id: string, action: SafeAction) => Promise<void>>(() =>
    Promise.resolve(),
  );
  const noopAsync = vi.fn(async () => undefined);
  const view = render(
    <WidgetHost
      widget={widget}
      allWidgets={snapshot.widgets}
      grid={snapshot.grid}
      gridContainerRef={{ current: null }}
      signals={snapshot.signals}
      theme={snapshot.theme}
      registry={defaultWidgetRegistry}
      isEditing={false}
      isPending={false}
      onToggleLock={vi.fn()}
      onOpenContextMenu={vi.fn()}
      onInvokeAction={onInvokeAction}
      onUpdateState={noopAsync}
      onRefreshSignals={noopAsync}
      onCommitPlacement={vi.fn()}
      onSnapPreviewChange={vi.fn()}
      onSyncHitRegions={vi.fn()}
      onSetDragging={vi.fn()}
      onNotifyToast={vi.fn()}
    />,
  );
  return { ...view, onInvokeAction };
}

/** 构造包含图标标题、2 列 Bento 大数字瓷砖与流光进度条的声明式 Blocks 测试组件。 */
function makeBentoBlocksWidget(): SchemaWidgetInstance {
  return {
    id: BENTO_AI_TEST_CONSTANTS.BLOCKS_WIDGET_ID,
    title: BENTO_AI_TEST_CONSTANTS.BLOCKS_WIDGET_TITLE,
    renderMode: "schema",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "M",
    grid: { x: 4, y: 0, w: 4, h: 2 },
    priorityScore: 0.9,
    userPrompt: "Bento metrics",
    capabilities: { subscriptions: [], actions: [], storage: false },
    state: {},
    version: 1,
    createdAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    updatedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    lastInteractedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    spec: {
      schemaVersion: 1,
      template: "blocks",
      root: {
        type: "stack",
        direction: "vertical",
        gap: "sm",
        children: [
          {
            type: "header",
            title: BENTO_AI_TEST_CONSTANTS.BLOCKS_WIDGET_TITLE,
            icon: "chart",
          },
          {
            type: "stack",
            direction: "horizontal",
            gap: "sm",
            children: [
              {
                type: "metric",
                label: "综合评分",
                value: BENTO_AI_TEST_CONSTANTS.BLOCKS_METRIC_A_VALUE,
                unit: "分",
                tone: "accent",
              },
              {
                type: "metric",
                label: "审校耗时",
                value: BENTO_AI_TEST_CONSTANTS.BLOCKS_METRIC_B_VALUE,
                tone: "success",
              },
            ],
          },
          {
            type: "progress",
            label: BENTO_AI_TEST_CONSTANTS.BLOCKS_PROGRESS_LABEL,
            value: 94,
            max: 100,
            tone: "success",
          },
        ],
      },
    },
  };
}

/** 创建可观测所有 RPC 调用与 planner.status 四阶段事件的原生模式测试桥接客户端。 */
function createObservableNativeBridge(): {
  client: BridgeClient;
  controls: MockBridgeControls;
  calls: RecordedPromptCall[];
  statuses: PlannerStatusPayload[];
} {
  const inner = createMockBridge();
  const controls = inner.mockControls;
  if (controls === undefined) {
    throw new Error("Expected mockControls on createMockBridge()");
  }
  const calls: RecordedPromptCall[] = [];
  const statuses: PlannerStatusPayload[] = [];
  inner.subscribe(BRIDGE_EVENT_TOPICS.PLANNER_STATUS, (payload) => {
    statuses.push(payload);
  });
  const client: BridgeClient = {
    mode: "native",
    request: async <M extends BridgeMethodName>(
      method: M,
      params: BridgeMethodMap[M]["params"],
    ) => {
      const record: RecordedPromptCall = { method, params };
      calls.push(record);
      const result = await inner.request(method, params);
      record.result = result;
      return result;
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return { client, controls, calls, statuses };
}

/** 断言整桌布局美化复用 widget.submitPrompt 返回 layout-plan 并完整推送四阶段审校与评分胶囊。 */
async function assertLayoutPlanReviewFlow(
  calls: readonly RecordedPromptCall[],
  statuses: readonly PlannerStatusPayload[],
  expectedPrompt?: string,
): Promise<void> {
  await waitFor(() => {
    const statusEl = screen.getByRole("status");
    expect(statusEl.getAttribute("data-review-stage")).toBe(
      BENTO_AI_TEST_CONSTANTS.EXPECTED_LAYOUT_READY_STAGE,
    );
    expect(statusEl.textContent).toContain(BENTO_AI_TEST_CONSTANTS.EXPECTED_LAYOUT_SCORE_BADGE);
  });
  const promptCall = calls.find((item) => item.method === BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT);
  if (expectedPrompt !== undefined) {
    expect(promptCall?.params).toEqual({ prompt: expectedPrompt });
  }
  expect((promptCall?.result as { widgetId: string } | undefined)?.widgetId).toBe(
    PROMPT_BAR_CONSTANTS.LAYOUT_PLAN_WIDGET_ID,
  );
  expect(statuses.map((item) => item.state)).toEqual([
    "thinking",
    "generating",
    "generating",
    "ready",
  ]);
}

/** 清理测试遗留全局属性与文档根节点样式。 */
function resetDom(): void {
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-render-surface");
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
      type: "reveal_in_finder",
      filePath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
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

  it("renders QuickNoteWidget warm amber band with inline copy and BlocksWidget AI Indigo Bento grid", () => {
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
    expect(copyBtn.className).toContain("sd-note-copy-btn--copied");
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

describe("Sandbox shell stripping and edit/HUD AI layout beautify flow", () => {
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

  it("reuses widget.submitPrompt for edit beautify button and HUD chip with 4-stage score feedback", async () => {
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
      await assertLayoutPlanReviewFlow(hudBridge.calls, hudBridge.statuses);
    } finally {
      hudBridge.client.dispose();
    }
  });
});

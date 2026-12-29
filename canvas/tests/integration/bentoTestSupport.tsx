// 提供 Bento 组件、AI 美化布局与桌面常态状态浮标集成测试共用的桥接与夹具辅助函数。
import {
  type AssistantProgressPayload,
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
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { render, screen, waitFor } from "@testing-library/react";
import { WidgetHost } from "@widgets/core/WidgetHost";
import { defaultWidgetRegistry } from "@widgets/schema/index";
import { expect, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { BENTO_AI_TEST_CONSTANTS, BRIDGE_INTEGRATION_CONSTANTS } from "./constants";

/** 记录测试期间通过原生 Bridge 发出的单次 RPC 调用参数与结果。 */
export interface RecordedPromptCall {
  method: BridgeMethodName;
  params: unknown;
  result?: unknown;
}

/** 发送对话助手消息 RPC 的权威返回载荷类型。 */
type AssistantSendResult = BridgeMethodMap[typeof BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE]["result"];

/** 封装可挂起 assistant.sendMessage 并手动推送助手实时进度事件的测试桥接句柄。 */
export interface DeferredPromptBridgeHandle {
  client: BridgeClient;
  controls: MockBridgeControls;
  getLastSessionId: () => string;
  emitAssistantProgress: (payload: AssistantProgressPayload) => void;
  resolveAssistant: (result: AssistantSendResult) => void;
  rejectAssistant: (error: Error) => void;
}

/** 构造独立加载的共享夹具桌面状态快照深拷贝。 */
export function cloneFixtureSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

/** 渲染单个指定小组件宿主并返回容器与记录的安全动作模拟函数。 */
export function renderSingleWidgetHost(widget: WidgetInstance, snapshot: StateSnapshot) {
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
export function makeBentoBlocksWidget(): SchemaWidgetInstance {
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
export function createObservableNativeBridge(): {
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

/** 创建可挂起 assistant.sendMessage 并主动向画布推送 assistant.progress 的可控桥接客户端。 */
export function createDeferredPromptBridge(): DeferredPromptBridgeHandle {
  const inner = createMockBridge();
  const controls = inner.mockControls;
  if (controls === undefined) {
    throw new Error("Expected mockControls on createMockBridge()");
  }
  const progressListeners = new Set<(payload: AssistantProgressPayload) => void>();
  let lastSessionId = "";
  let pendingResolve: ((result: AssistantSendResult) => void) | null = null;
  let pendingReject: ((error: Error) => void) | null = null;
  const subscribe: BridgeClient["subscribe"] = (topic, listener) => {
    const unsubInner = inner.subscribe(topic, listener);
    if (topic !== BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS) {
      return unsubInner;
    }
    const typed = listener as (payload: AssistantProgressPayload) => void;
    progressListeners.add(typed);
    return () => {
      progressListeners.delete(typed);
      unsubInner();
    };
  };
  const client: BridgeClient = {
    mode: "native",
    request: async <M extends BridgeMethodName>(
      method: M,
      params: BridgeMethodMap[M]["params"],
    ): Promise<BridgeMethodMap[M]["result"]> => {
      if (method === BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE) {
        lastSessionId = (params as { sessionId: string }).sessionId;
        return (await new Promise<AssistantSendResult>((resolve, reject) => {
          pendingResolve = resolve;
          pendingReject = reject;
        })) as BridgeMethodMap[M]["result"];
      }
      return await inner.request(method, params);
    },
    subscribe,
    dispose: () => {
      progressListeners.clear();
      inner.dispose();
    },
  };
  return {
    client,
    controls,
    getLastSessionId: () => lastSessionId,
    emitAssistantProgress: (payload) => {
      for (const listener of progressListeners) {
        listener(payload);
      }
    },
    resolveAssistant: (result) => pendingResolve?.(result),
    rejectAssistant: (error) => pendingReject?.(error),
  };
}

/** 断言整桌布局美化复用 widget.submitPrompt 返回 layout-plan 并完整推送四阶段审校与评分胶囊。 */
export async function assertLayoutPlanReviewFlow(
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
export function resetDom(): void {
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-render-surface");
}

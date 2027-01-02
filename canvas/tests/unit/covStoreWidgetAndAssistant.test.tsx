// 覆盖 widgetMutations 与 assistantState 的乐观回滚、并发乱序、进度过滤与错误边界。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  BridgeRpcError,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { useAssistantSession } from "@store/assistantState";
import { STORE_CONSTANTS } from "@store/constants";
import {
  resolveErrorMessage,
  usePresetExportAction,
  usePromptSubmissionAction,
  useWidgetInteractionActions,
  useWidgetLayoutMutations,
} from "@store/widgetMutations";
import { act, renderHook } from "@testing-library/react";
import { useState } from "react";
import { describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const ACTIVE_WIDGET_ID = "w-project-pods"; // 夹具内首个活跃小组件编号

/** 克隆标准桌面状态快照夹具对象。 */
function cloneFixture(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture) as StateSnapshot;
}

/** 创建可手动控制兑现与拒绝时机的延迟 Promise 对象。 */
function createDeferred<T>() {
  let resolve: (value: T) => void = () => undefined;
  let reject: (reason?: unknown) => void = () => undefined;
  const promise = new Promise<T>((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { promise, resolve, reject };
}

describe("store/widgetMutations optimistic rollback, concurrency and error resolution", () => {
  it("resolves rust toolchain missing guide, standard errors and fallback text", () => {
    expect(
      resolveErrorMessage(
        new BridgeRpcError("RUST_TOOLCHAIN_MISSING", "missing rustc"),
        "fallback",
      ),
    ).toBe(STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE);
    expect(
      resolveErrorMessage(
        new BridgeRpcError("RUST_TOOLCHAIN_MISSING", "install via rustup now"),
        "fallback",
      ),
    ).toBe("install via rustup now");
    expect(resolveErrorMessage(new Error("boom"), "fallback")).toBe("boom");
    expect(resolveErrorMessage(new Error(""), "fallback")).toBe("fallback");
    expect(resolveErrorMessage("unknown", "fallback")).toBe("fallback");
  });

  it("handles optimistic placement rollback, out-of-order request guard and widget actions", async () => {
    const firstDeferred = createDeferred<{ widget: StateSnapshot["widgets"][number] }>();
    const secondDeferred = createDeferred<{ widget: StateSnapshot["widgets"][number] }>();
    let placementCalls = 0;
    let stateCalls = 0;

    const base = createMockBridge(cloneFixture());
    const client: BridgeClient = {
      ...base,
      request: ((method: string, params: unknown) => {
        if (method === BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT) {
          placementCalls += 1;
          if (placementCalls === 1) {
            return firstDeferred.promise;
          }
          if (placementCalls === 2) {
            return secondDeferred.promise;
          }
          return Promise.reject(new Error("placement rejected"));
        }
        if (method === BRIDGE_METHODS.WIDGET_UPDATE_STATE) {
          stateCalls += 1;
          if (stateCalls === 1) {
            return Promise.resolve({ widgetId: ACTIVE_WIDGET_ID, updatedAt: 1_760_000_000_000 });
          }
          return Promise.reject(new Error("state error"));
        }
        if (method === BRIDGE_METHODS.ACTION_INVOKE) {
          return Promise.reject(new Error("action error"));
        }
        return base.request(method as never, params as never);
      }) as BridgeClient["request"],
    };

    const { result } = renderHook(() => {
      const [snapshot, setSnapshot] = useState<StateSnapshot | null>(cloneFixture());
      const [pending, setPending] = useState<ReadonlySet<string>>(new Set());
      const [errorMessage, setErrorMessage] = useState<string | null>(null);
      const layout = useWidgetLayoutMutations({
        client,
        snapshot,
        setSnapshot,
        setPendingWidgetIds: setPending,
        setErrorMessage,
      });
      const interactions = useWidgetInteractionActions(client, setSnapshot);
      const exportPreset = usePresetExportAction(client, setErrorMessage, setErrorMessage);
      return { snapshot, pending, errorMessage, ...layout, ...interactions, exportPreset };
    });

    const p1 = result.current.updateWidgetPlacement(
      ACTIVE_WIDGET_ID,
      { x: 1, y: 1, w: 4, h: 3 },
      false,
    );
    const p2 = result.current.updateWidgetPlacement(
      ACTIVE_WIDGET_ID,
      { x: 2, y: 2, w: 4, h: 3 },
      true,
    );

    const firstWidget = cloneFixture().widgets[0];
    await act(async () => {
      if (firstWidget !== undefined) {
        const updatedWidget = {
          ...structuredClone(firstWidget),
          grid: { x: 2, y: 2, w: 4, h: 3 },
          locked: true,
        };
        secondDeferred.resolve({ widget: updatedWidget });
      }
      firstDeferred.reject(new Error("stale failure"));
      await Promise.all([p1, p2]);
    });
    expect(result.current.snapshot?.widgets[0]?.grid).toEqual({ x: 2, y: 2, w: 4, h: 3 });

    await act(async () => {
      await result.current.updateWidgetPlacement(
        ACTIVE_WIDGET_ID,
        { x: 5, y: 5, w: 4, h: 3 },
        false,
      );
    });
    expect(result.current.snapshot?.widgets[0]?.grid).toEqual({ x: 2, y: 2, w: 4, h: 3 });
    expect(result.current.errorMessage).toBe("placement rejected");

    await act(async () => {
      await result.current.toggleWidgetLock("nonexistent-widget");
      await result.current.toggleWidgetLock(ACTIVE_WIDGET_ID);
      await result.current.updateWidgetPlacement("unknown-w", { x: 0, y: 0, w: 2, h: 2 }, false);
      await result.current.updateWidgetState(ACTIVE_WIDGET_ID, { note: "ok" });
      await result.current.updateWidgetState(ACTIVE_WIDGET_ID, { note: "x" });
      await result.current.invokeAction(ACTIVE_WIDGET_ID, { type: "copy_text", text: "hi" });
      const onOpened = vi.fn();
      await result.current.exportPreset(ACTIVE_WIDGET_ID, onOpened);
      expect(onOpened).toHaveBeenCalledTimes(1);
      await result.current.exportPreset("missing-widget");
    });
    expect(result.current.snapshot?.widgets[0]?.state).toMatchObject({ note: "ok" });
    expect(result.current.errorMessage).not.toBeNull();
    base.dispose();
  });

  it("handles prompt submission empty guard, layout-plan message preservation and failure", async () => {
    const snap = cloneFixture();
    snap.plannerStatus = {
      state: "ready",
      requestId: "r-1",
      targetWidgetId: STORE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID,
      message: "保留评分 94/100",
      errorCode: null,
    };
    const emptyMsgSnap = cloneFixture();
    emptyMsgSnap.plannerStatus = {
      state: "ready",
      requestId: "r-1",
      targetWidgetId: STORE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID,
      message: null,
      errorCode: null,
    };

    const base = createMockBridge(cloneFixture());
    let promptMode: "empty-layout" | "normal-widget" | "fail" = "empty-layout";
    const client: BridgeClient = {
      ...base,
      request: ((method: string) => {
        if (method === BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT) {
          if (promptMode === "fail") {
            return Promise.reject(new Error("prompt boom"));
          }
          if (promptMode === "normal-widget") {
            return Promise.resolve({ widgetId: ACTIVE_WIDGET_ID, snapshot: emptyMsgSnap });
          }
          return Promise.resolve({
            widgetId: STORE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID,
            snapshot: emptyMsgSnap,
          });
        }
        return Promise.resolve({});
      }) as BridgeClient["request"],
    };

    const { result } = renderHook(() => {
      const [snapshot, setSnapshot] = useState<StateSnapshot | null>(snap);
      const [tweakId, setTweakId] = useState<string | null>(ACTIVE_WIDGET_ID);
      const [submitting, setSubmitting] = useState(false);
      const [promptErr, setPromptErr] = useState<string | null>(null);
      const submit = usePromptSubmissionAction(
        client,
        setSnapshot,
        setTweakId,
        setSubmitting,
        setPromptErr,
      );
      return { snapshot, tweakId, submitting, promptErr, submit };
    });

    await act(async () => {
      expect(await result.current.submit("   ")).toBe(false);
      expect(await result.current.submit("美化布局")).toBe(true);
    });
    expect(result.current.snapshot?.plannerStatus.message).toBe("保留评分 94/100");
    expect(result.current.tweakId).toBeNull();

    promptMode = "normal-widget";
    await act(async () => {
      expect(await result.current.submit("微调项目")).toBe(true);
    });
    expect(result.current.snapshot?.plannerStatus.message).toBeNull();

    promptMode = "fail";
    await act(async () => {
      expect(await result.current.submit("微调", ACTIVE_WIDGET_ID)).toBe(false);
    });
    expect(result.current.promptErr).toBe("prompt boom");
    base.dispose();
  });
});

describe("store/assistantState progress events, confirmations, undo, reset and error paths", () => {
  it("handles progress filtering, rustup error hint, confirm/keep locked, undo and reset", async () => {
    const client = createMockBridge(cloneFixture());
    const { result } = renderHook(() => {
      const [snapshot, setSnapshot] = useState<StateSnapshot | null>(cloneFixture());
      const handle = useAssistantSession(client, setSnapshot);
      return { snapshot, ...handle };
    });

    const sid = result.current.assistantSessionId;
    act(() => {
      client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS, {
        sessionId: "foreign-session",
        turnId: "t-0",
        phase: "thinking",
        tool: null,
        callId: null,
        message: "ignored",
        stepIndex: 0,
        errorCode: null,
      });
      client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS, {
        sessionId: sid,
        turnId: "t-1",
        phase: "thinking_delta",
        tool: null,
        callId: null,
        message: "分析中",
        stepIndex: 0,
        thinking: "思考片段",
        errorCode: null,
      });
      client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS, {
        sessionId: sid,
        turnId: "t-1",
        phase: "tool_running",
        tool: "list_widgets",
        callId: "c-1",
        message: "读取组件",
        stepIndex: 1,
        errorCode: null,
      });
      client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS, {
        sessionId: sid,
        turnId: "t-1",
        phase: "error",
        tool: null,
        callId: null,
        message: "rustc missing",
        stepIndex: 2,
        errorCode: STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE,
      });
    });
    expect(result.current.liveThinkingMessage).toBeNull();
    expect(result.current.assistantErrorMessage).toBe(STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE);

    act(() => {
      client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.ASSISTANT_PROGRESS, {
        sessionId: sid,
        turnId: "t-2",
        phase: "error",
        tool: null,
        callId: null,
        message: "please install rustup first",
        stepIndex: 0,
        errorCode: STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE,
      });
    });
    expect(result.current.assistantErrorMessage).toBe("please install rustup first");

    await act(async () => {
      expect(await result.current.sendAssistantMessage("   ")).toBe(false);
      expect(await result.current.confirmPendingLocked("missing-turn")).toBe(false);
      expect(await result.current.sendAssistantMessage("清理多余组件只保留模拟时钟")).toBe(true);
    });
    const pendingTurn = result.current.assistantMessages.find(
      (msg) => msg.pendingConfirmation !== null && msg.pendingConfirmation !== undefined,
    );
    expect(pendingTurn?.turnId).toBeDefined();

    act(() => {
      result.current.keepPendingLocked(pendingTurn?.turnId ?? "");
    });
    expect(
      result.current.assistantMessages.find((m) => m.turnId === pendingTurn?.turnId)
        ?.confirmationResolution,
    ).toBe("kept_locked");

    await act(async () => {
      await result.current.sendAssistantMessage("帮我整理桌面布局含锁定组件");
    });
    const layoutPending = result.current.assistantMessages.find(
      (m) => m.confirmationResolution === "pending",
    );
    await act(async () => {
      expect(await result.current.confirmPendingLocked(layoutPending?.turnId ?? "")).toBe(true);
    });

    await act(async () => {
      expect(await result.current.undoAssistantTurn()).toBe(true);
      await result.current.resetAssistantSession();
    });
    expect(result.current.assistantMessages).toHaveLength(0);
    expect(result.current.isAssistantExpanded).toBe(false);

    await act(async () => {
      expect(await result.current.undoAssistantTurn("nonexistent")).toBe(false);
    });
    expect(result.current.assistantErrorMessage).not.toBeNull();
    act(() => {
      result.current.clearAssistantError();
    });
    expect(result.current.assistantErrorMessage).toBeNull();
    client.dispose();
  });

  it("handles sendMessage and resetSession RPC failures and busy guards", async () => {
    const base = createMockBridge(cloneFixture());
    const pendingSend = createDeferred<unknown>();
    const client: BridgeClient = {
      ...base,
      request: ((method: string) => {
        if (method === BRIDGE_METHODS.ASSISTANT_SEND_MESSAGE) {
          return pendingSend.promise;
        }
        if (method === BRIDGE_METHODS.ASSISTANT_RESET_SESSION) {
          return Promise.reject(new Error("reset failed"));
        }
        return Promise.resolve({});
      }) as BridgeClient["request"],
    };

    const { result } = renderHook(() => {
      const [, setSnapshot] = useState<StateSnapshot | null>(cloneFixture());
      return useAssistantSession(client, setSnapshot);
    });

    let sendPromise: Promise<boolean> = Promise.resolve(false);
    act(() => {
      sendPromise = result.current.sendAssistantMessage("正在发送");
    });
    await act(async () => {
      expect(await result.current.sendAssistantMessage("并发拦截")).toBe(false);
      expect(await result.current.undoAssistantTurn()).toBe(false);
      await result.current.resetAssistantSession();
    });
    await act(async () => {
      pendingSend.reject(new Error("send failed"));
      expect(await sendPromise).toBe(false);
    });
    expect(result.current.assistantErrorMessage).toBe("send failed");

    await act(async () => {
      await result.current.resetAssistantSession();
    });
    expect(result.current.assistantErrorMessage).toBe("reset failed");
    base.dispose();
  });
});

// 覆盖 useDesktopState 的初始化同步、窗口模式切换、命令响应与 RPC 失败降级分支。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  CANVAS_COMMANDS,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { useDesktopState } from "@store/useDesktopState";
import { act, renderHook, waitFor } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const ACTIVE_WIDGET_ID = "w-project-pods"; // 夹具内首个活跃小组件编号
const SECOND_WIDGET_ID = "w-dev-ports"; // 夹具内第二个活跃小组件编号

/** 克隆标准桌面状态快照夹具对象。 */
function cloneFixture(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture) as StateSnapshot;
}

describe("store/useDesktopState lifecycle, window transitions, commands and RPC failures", () => {
  it("loads snapshot, responds to canvas commands, HUD transitions and RPC action failures", async () => {
    const base = createMockBridge(cloneFixture());
    let failActions = false;
    const client: BridgeClient = {
      ...base,
      request: ((method: string, params: unknown) => {
        if (
          failActions &&
          (method === BRIDGE_METHODS.CANVAS_DISMISS_HUD ||
            method === BRIDGE_METHODS.SIGNAL_REFRESH ||
            method === BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS)
        ) {
          return Promise.reject(new Error(`${method} failed`));
        }
        return base.request(method as never, params as never);
      }) as BridgeClient["request"],
    };

    const { result } = renderHook(() => useDesktopState(client));
    await waitFor(() => {
      expect(result.current.isLoading).toBe(false);
    });
    expect(result.current.snapshot).not.toBeNull();
    expect(result.current.mockControls).toBeDefined();

    act(() => {
      client.mockControls?.emitCanvasCommand(CANVAS_COMMANDS.OPEN_DRAWER);
    });
    expect(result.current.isDrawerOpen).toBe(true);
    expect(result.current.canvasCommandSeq).toBe(1);

    act(() => {
      client.mockControls?.emitCanvasCommand(CANVAS_COMMANDS.ENTER_EDIT_MODE);
    });
    expect(result.current.isEditMode).toBe(true);
    expect(result.current.isDrawerOpen).toBe(false);

    act(() => {
      result.current.setDrawerOpen(true);
      result.current.setEditMode(false);
    });
    expect(result.current.isDrawerOpen).toBe(false);

    act(() => {
      result.current.setEditMode(true);
      client.mockControls?.setWindowMode("hud");
    });
    expect(result.current.isEditMode).toBe(false);

    act(() => {
      result.current.setAssistantExpanded(true);
      result.current.openPromptForWidget(ACTIVE_WIDGET_ID);
      result.current.closePromptTweak();
    });
    expect(result.current.isAssistantExpanded).toBe(true);

    act(() => {
      result.current.clearPromptError();
      client.mockControls?.setWindowMode("desktop");
    });
    expect(result.current.tweakTargetWidgetId).toBeNull();
    act(() => {
      result.current.setAssistantExpanded(true);
      result.current.closePromptTweak();
    });
    expect(result.current.isAssistantExpanded).toBe(false);

    act(() => {
      client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.PLANNER_STATUS, {
        state: "error",
        requestId: "err-1",
        targetWidgetId: null,
        message: "planner failed",
        errorCode: "INTERNAL_ERROR",
      });
    });
    expect(result.current.snapshot?.plannerStatus.state).toBe("error");

    await act(async () => {
      await result.current.dismissHUD();
    });
    expect(result.current.snapshot?.plannerStatus.state).toBe("idle");

    await act(async () => {
      await result.current.refreshSignals(["system.time"]);
      result.current.reportHitRegions({ regions: [], isDragging: false });
      await result.current.archiveWidget(SECOND_WIDGET_ID);
      await result.current.restoreWidget(SECOND_WIDGET_ID, false);
      await result.current.deleteWidget(SECOND_WIDGET_ID);
    });
    expect(result.current.snapshot?.widgets.some((w) => w.id === SECOND_WIDGET_ID)).toBe(false);

    failActions = true;
    await act(async () => {
      await result.current.dismissHUD();
      await result.current.refreshSignals();
      result.current.reportHitRegions({ regions: [], isDragging: true });
    });
    expect(result.current.isRefreshingSignals).toBe(false);
    base.dispose();
  });

  it("handles initial canvas.ready failure cleanly and hides mockControls in native mode", async () => {
    const base = createMockBridge(cloneFixture());
    const { mockControls: _omitted, ...nativeBase } = base;
    void _omitted;
    const failingNativeClient: BridgeClient = {
      ...nativeBase,
      mode: "native",
      request: (() => Promise.reject(new Error("init failed"))) as BridgeClient["request"],
    };

    const { result } = renderHook(() => useDesktopState(failingNativeClient));
    await waitFor(() => {
      expect(result.current.isLoading).toBe(false);
    });
    expect(result.current.errorMessage).toBe("init failed");
    expect(result.current.mockControls).toBeUndefined();
    expect(result.current.plugins).toEqual([]);
    base.dispose();
  });

  it("ignores late canvas.ready resolve and reject after hook unmount", async () => {
    const base1 = createMockBridge(cloneFixture());
    let resolveReady: (snap: StateSnapshot) => void = () => undefined;
    const slowResolveClient: BridgeClient = {
      ...base1,
      request: (() =>
        new Promise<StateSnapshot>((res) => {
          resolveReady = res;
        })) as BridgeClient["request"],
    };
    const first = renderHook(() => useDesktopState(slowResolveClient));
    first.unmount();
    resolveReady(cloneFixture());
    await Promise.resolve();
    base1.dispose();

    const base2 = createMockBridge(cloneFixture());
    let rejectReady: (err: Error) => void = () => undefined;
    const slowRejectClient: BridgeClient = {
      ...base2,
      request: (() =>
        new Promise<StateSnapshot>((_res, rej) => {
          rejectReady = rej;
        })) as BridgeClient["request"],
    };
    const second = renderHook(() => useDesktopState(slowRejectClient));
    second.unmount();
    rejectReady(new Error("late failure"));
    await Promise.resolve();
    base2.dispose();
  });
});

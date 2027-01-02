// 回归验证 DF-09 热区易变样式过滤、GlassSurface 矩形缓存、WidgetHost 零重渲染与同步键防时钟抖动。
import {
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { GlassSurface } from "@design-system/GlassSurface";
import { POINTER_SPECULAR_CONSTANTS } from "@design-system/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { classifyHitRegionMutations } from "@layout/hitRegionMutationFilter";
import { useHitRegionSync } from "@layout/hitRegionSync";
import { useDesktopState } from "@store/useDesktopState";
import { act, cleanup, fireEvent, render, renderHook, waitFor } from "@testing-library/react";
import { WidgetHost, type WidgetHostProps } from "@widgets/core/WidgetHost";
import { WidgetRegistry } from "@widgets/core/WidgetRegistry";
import { SANDBOX_MESSAGE_TYPES } from "@widgets/sandbox/constants";
import { Profiler, createRef } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { useCanvasSyncKey } from "../../src/useCanvasLifecycle";
import {
  PHASE2_DATAFLOW_CONSTANTS as C,
  PHASE2_THEME_FIXTURES,
  makePhase2SandboxWidget,
} from "./phase2DataflowConstants";

/** 构造固定尺寸测试用 DOMRect 对象。 */
function makeRect(left: number, top: number, width: number, height: number): DOMRect {
  return {
    x: left,
    y: top,
    left,
    top,
    width,
    height,
    right: left + width,
    bottom: top + height,
    toJSON: () => ({ left, top, width, height }),
  };
}

/** 构造满足 classifyHitRegionMutations 签名的最小 MutationRecord 测试样本。 */
function makeMutationRecord(
  type: MutationRecordType,
  target: Node,
  attributeName: string | null = null,
  oldValue: string | null = null,
): MutationRecord {
  return {
    type,
    target,
    addedNodes: document.createDocumentFragment().childNodes,
    removedNodes: document.createDocumentFragment().childNodes,
    previousSibling: null,
    nextSibling: null,
    attributeName,
    attributeNamespace: null,
    oldValue,
  };
}

/** 安装可控 MutationObserver 与 ResizeObserver 桩并暴露触发句柄与解绑计数器。 */
function installObserverSpies() {
  let mutationCallback: MutationCallback | null = null;
  let resizeDisconnectCount = 0;
  let resizeObserveCount = 0;

  class MockResizeObserver {
    observe = vi.fn(() => {
      resizeObserveCount += 1;
    });
    unobserve = vi.fn();
    disconnect = vi.fn(() => {
      resizeDisconnectCount += 1;
    });
  }

  class MockMutationObserver {
    constructor(callback: MutationCallback) {
      mutationCallback = callback;
    }
    observe = vi.fn();
    disconnect = vi.fn();
    takeRecords = vi.fn(() => [] as MutationRecord[]);
  }

  vi.stubGlobal("ResizeObserver", MockResizeObserver);
  vi.stubGlobal("MutationObserver", MockMutationObserver);

  return {
    triggerMutations: (records: MutationRecord[]) => {
      mutationCallback?.(records, {} as MutationObserver);
    },
    getResizeDisconnectCount: () => resizeDisconnectCount,
    getResizeObserveCount: () => resizeObserveCount,
  };
}

/** 克隆标准桌面快照夹具并保证每个测试用例独立隔离。 */
function cloneFixtureSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture) as StateSnapshot;
}

/** 构造用于验证沙箱指针零重渲染的 WidgetHost 属性对象。 */
function makeSandboxWidgetHostProps(snapshot: StateSnapshot): WidgetHostProps {
  const widget = makePhase2SandboxWidget();
  return {
    widget,
    allWidgets: [widget],
    grid: snapshot.grid,
    gridContainerRef: createRef<HTMLElement>(),
    signals: snapshot.signals,
    theme: PHASE2_THEME_FIXTURES.DARK,
    registry: new WidgetRegistry(),
    isEditing: false,
    isPending: false,
    onToggleLock: vi.fn(),
    onOpenContextMenu: vi.fn(),
    onInvokeAction: vi.fn().mockResolvedValue(undefined),
    onUpdateState: vi.fn().mockResolvedValue(undefined),
    onRefreshSignals: vi.fn().mockResolvedValue(undefined),
    onCommitPlacement: vi.fn(),
    onSnapPreviewChange: vi.fn(),
    onSyncHitRegions: vi.fn(),
    onSetDragging: vi.fn(),
    onNotifyToast: vi.fn(),
  };
}

describe("DF-09 hitRegionMutationFilter, GlassSurface rect cache, WidgetHost pointer perf, and syncKey", () => {
  afterEach(() => {
    cleanup();
    vi.useRealTimers();
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
    document.body.innerHTML = "";
  });

  it("classifies volatile style vars as no-op, class/stable style as schedule-only, and childList/hit-region as rebind", () => {
    vi.useFakeTimers();
    const spies = installObserverSpies();
    const container = document.createElement("div");
    const regionEl = document.createElement("div");
    regionEl.setAttribute(
      LAYOUT_CONSTANTS.HIT_REGION_ATTR,
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
    );
    regionEl.setAttribute(C.STYLE_ATTR_NAME, C.STYLE_VOLATILE_NEW);
    regionEl.getBoundingClientRect = () =>
      makeRect(
        C.HIT_REGION_RECT.x,
        C.HIT_REGION_RECT.y,
        C.HIT_REGION_RECT.width,
        C.HIT_REGION_RECT.height,
      );
    container.appendChild(regionEl);
    document.body.appendChild(container);

    const volatileAction = classifyHitRegionMutations([
      makeMutationRecord("attributes", regionEl, C.STYLE_ATTR_NAME, C.STYLE_VOLATILE_OLD),
    ]);
    expect(volatileAction).toEqual({ shouldReobserve: false, shouldSchedule: false });

    const classAction = classifyHitRegionMutations([
      makeMutationRecord("attributes", regionEl, C.CLASS_ATTR_NAME, "old"),
    ]);
    expect(classAction).toEqual({ shouldReobserve: false, shouldSchedule: true });

    regionEl.setAttribute(C.STYLE_ATTR_NAME, C.STYLE_NON_VOLATILE_NEW);
    const stableStyleAction = classifyHitRegionMutations([
      makeMutationRecord("attributes", regionEl, C.STYLE_ATTR_NAME, C.STYLE_VOLATILE_OLD),
    ]);
    expect(stableStyleAction).toEqual({ shouldReobserve: false, shouldSchedule: true });

    const childAction = classifyHitRegionMutations([makeMutationRecord("childList", container)]);
    expect(childAction).toEqual({ shouldReobserve: true, shouldSchedule: true });

    const hitAttrAction = classifyHitRegionMutations([
      makeMutationRecord("attributes", regionEl, LAYOUT_CONSTANTS.HIT_REGION_ATTR, null),
    ]);
    expect(hitAttrAction).toEqual({ shouldReobserve: true, shouldSchedule: true });

    const containerRef = { current: container };
    const onReport = vi.fn();
    renderHook(() => useHitRegionSync(containerRef, onReport, "sync-1"));
    const baselineDisconnects = spies.getResizeDisconnectCount();
    const baselineObserves = spies.getResizeObserveCount();
    onReport.mockClear();

    regionEl.setAttribute(C.STYLE_ATTR_NAME, C.STYLE_VOLATILE_NEW);
    spies.triggerMutations([
      makeMutationRecord("attributes", regionEl, C.STYLE_ATTR_NAME, C.STYLE_VOLATILE_OLD),
    ]);
    vi.advanceTimersByTime(LAYOUT_CONSTANTS.HIT_REGION_DEBOUNCE_MS * 2);
    expect(spies.getResizeDisconnectCount()).toBe(baselineDisconnects);
    expect(spies.getResizeObserveCount()).toBe(baselineObserves);
    expect(onReport).toHaveBeenCalledTimes(0);

    regionEl.getBoundingClientRect = () =>
      makeRect(
        C.HIT_REGION_RECT.x + 10,
        C.HIT_REGION_RECT.y,
        C.HIT_REGION_RECT.width,
        C.HIT_REGION_RECT.height,
      );
    spies.triggerMutations([makeMutationRecord("attributes", regionEl, C.CLASS_ATTR_NAME, "old")]);
    vi.advanceTimersByTime(LAYOUT_CONSTANTS.HIT_REGION_DEBOUNCE_MS * 2);
    expect(spies.getResizeDisconnectCount()).toBe(baselineDisconnects);
    expect(onReport).toHaveBeenCalledTimes(1);

    spies.triggerMutations([makeMutationRecord("childList", container)]);
    expect(spies.getResizeDisconnectCount()).toBe(baselineDisconnects + 1);
    expect(spies.getResizeObserveCount()).toBeGreaterThan(baselineObserves);
  });

  it("caches GlassSurface DOMRect across consecutive pointermove frames and invalidates on resize", () => {
    const rafQueue: FrameRequestCallback[] = [];
    vi.spyOn(window, "requestAnimationFrame").mockImplementation((cb) => {
      rafQueue.push(cb);
      return rafQueue.length;
    });
    vi.spyOn(window, "cancelAnimationFrame").mockImplementation(() => {});

    const view = render(
      <GlassSurface>
        <div>Surface Body</div>
      </GlassSurface>,
    );
    const section = view.container.querySelector("section");
    if (section === null) {
      throw new Error("Expected GlassSurface section element");
    }
    const rectSpy = vi
      .spyOn(section, "getBoundingClientRect")
      .mockReturnValue(
        makeRect(C.CARD_RECT_LEFT, C.CARD_RECT_TOP, C.CARD_RECT_WIDTH, C.CARD_RECT_HEIGHT),
      );

    fireEvent.pointerEnter(section, {
      clientX: C.POINTER_FRAMES[0]?.x ?? 0,
      clientY: C.POINTER_FRAMES[0]?.y ?? 0,
    });
    expect(rectSpy).toHaveBeenCalledTimes(1);

    for (const frame of C.POINTER_FRAMES) {
      fireEvent.pointerMove(section, { clientX: frame.x, clientY: frame.y });
      const callback = rafQueue.shift();
      callback?.(0);
    }
    expect(rectSpy).toHaveBeenCalledTimes(1);
    const lastFrame = C.POINTER_FRAMES[C.POINTER_FRAMES.length - 1];
    expect(section.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR)).toBe(
      `${(lastFrame?.x ?? 0) - C.CARD_RECT_LEFT}px`,
    );

    window.dispatchEvent(new Event("resize"));
    fireEvent.pointerMove(section, {
      clientX: C.POINTER_POST_RESIZE.x,
      clientY: C.POINTER_POST_RESIZE.y,
    });
    const postResizeCallback = rafQueue.shift();
    postResizeCallback?.(0);
    expect(rectSpy).toHaveBeenCalledTimes(2);
  });

  it("triggers zero React re-renders on WidgetHost during sandbox sd:pointer updates", () => {
    const snapshot = cloneFixtureSnapshot();
    const onRender = vi.fn();
    const hostProps = makeSandboxWidgetHostProps(snapshot);
    const view = render(
      <Profiler id="widget-host-perf" onRender={onRender}>
        <WidgetHost {...hostProps} />
      </Profiler>,
    );
    const iframe = view.container.querySelector("iframe");
    const cardSection = view.container.querySelector("section.sd-glass-card");
    if (iframe === null || !(cardSection instanceof HTMLElement)) {
      throw new Error("Expected sandbox iframe and outer glass card");
    }
    const token = C.TOKEN_EXTRACT_REGEX.exec(iframe.getAttribute("srcdoc") ?? "")?.[1] ?? "";
    expect(token.length).toBeGreaterThan(0);

    const fakeWindow = { postMessage: vi.fn() } as unknown as Window;
    Object.defineProperty(iframe, "contentWindow", { value: fakeWindow, configurable: true });
    vi.spyOn(iframe, "getBoundingClientRect").mockReturnValue(
      makeRect(C.CARD_RECT_LEFT, C.CARD_RECT_TOP, C.CARD_RECT_WIDTH, C.CARD_RECT_HEIGHT),
    );
    vi.spyOn(cardSection, "getBoundingClientRect").mockReturnValue(
      makeRect(C.CARD_RECT_LEFT, C.CARD_RECT_TOP, C.CARD_RECT_WIDTH, C.CARD_RECT_HEIGHT),
    );

    const dispatchSandboxPointer = (frameIndex: number): void => {
      const rx = frameIndex * C.SANDBOX_POINTER_STEP_PX;
      const ry = frameIndex * C.SANDBOX_POINTER_STEP_PX;
      act(() => {
        window.dispatchEvent(
          new MessageEvent("message", {
            source: fakeWindow,
            data: {
              type: SANDBOX_MESSAGE_TYPES.POINTER,
              channelToken: token,
              active: true,
              rx,
              ry,
              ratioX: rx / C.CARD_RECT_WIDTH,
              ratioY: ry / C.CARD_RECT_HEIGHT,
            },
          }),
        );
      });
    };

    for (let idx = 1; idx <= C.SANDBOX_POINTER_WARMUP_FRAMES; idx += 1) {
      dispatchSandboxPointer(idx);
    }
    const renderCountAfterWarmup = onRender.mock.calls.length;
    const totalFrames = C.SANDBOX_POINTER_WARMUP_FRAMES + C.SANDBOX_POINTER_FRAME_COUNT;
    for (let idx = C.SANDBOX_POINTER_WARMUP_FRAMES + 1; idx <= totalFrames; idx += 1) {
      dispatchSandboxPointer(idx);
    }

    expect(onRender.mock.calls.length).toBe(renderCountAfterWarmup);
    const expectedCoord = `${totalFrames * C.SANDBOX_POINTER_STEP_PX}px`;
    expect(cardSection.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR)).toBe(
      expectedCoord,
    );
  });

  it("keeps useCanvasSyncKey unchanged across system.time ticks and updates on geometry changes", async () => {
    const client = createMockBridge(cloneFixtureSnapshot());
    const stage4 = {
      flippedWidgetId: null,
      pluginInspectorState: null,
      pluginReviewState: null,
      collapsedWidgetIds: new Set<string>(),
    };

    const { result } = renderHook(() => {
      const state = useDesktopState(client);
      const syncKey = useCanvasSyncKey(state, false, null, false, stage4);
      return { state, syncKey };
    });

    await waitFor(() => {
      expect(result.current.state.snapshot).not.toBeNull();
    });
    const keyBeforeTick = result.current.syncKey;
    expect(keyBeforeTick).not.toBe("empty");

    act(() => {
      client.mockControls?.pushEvent(BRIDGE_EVENT_TOPICS.SIGNAL_UPDATED, {
        signal: "system.time",
        data: {
          now: C.SYSTEM_TIME_NEXT_MS,
          timezone: C.SYSTEM_TIME_ZONE,
          isoDate: C.SYSTEM_TIME_NEXT_ISO,
        },
      });
    });
    expect(result.current.state.snapshot?.signals["system.time"].now).toBe(C.SYSTEM_TIME_NEXT_MS);
    expect(result.current.syncKey).toBe(keyBeforeTick);

    await act(async () => {
      const firstWidget = result.current.state.snapshot?.widgets[0];
      if (firstWidget !== undefined) {
        await client.request(BRIDGE_METHODS.WIDGET_SET_LOCKED, {
          widgetId: firstWidget.id,
          locked: !firstWidget.locked,
        });
        await result.current.state.toggleWidgetLock(firstWidget.id);
      }
    });
    expect(result.current.syncKey).not.toBe(keyBeforeTick);
  });
});

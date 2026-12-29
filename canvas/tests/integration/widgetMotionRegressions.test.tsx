// 回归验证 B2/B5/B6/B7/B8/B9 与 Moderate 动效修复（无变换热区、手势防泄漏、并发落位、拖拽去闪与编辑退场）。
import { BRIDGE_METHODS, type BridgeMethodMap, type WidgetInstance } from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS, CONTEXT_MENU_SIZE_LABELS } from "@features/context-menu/constants";
import { DRAWER_CONSTANTS } from "@features/drawer/constants";
import { ASSISTANT_THREAD_CONSTANTS, PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import { act, cleanup, fireEvent, renderHook, screen, within } from "@testing-library/react";
import { SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { cloneFixtureSnapshot } from "./bentoTestSupport";
import { MOTION_INTEGRATION_CONSTANTS as MC } from "./motionConstants";
import {
  type MotionTestBridge,
  enterEditModeFromContextMenu,
  findWidgetAnimations,
  flushMicrotasks,
  pushSnapshotUpdate,
  resetMotionDom,
  withMotionApp,
} from "./motionTestSupport";

/** 捕获单次被拦截的 widget.updatePlacement 异步请求及手动决议句柄。 */
interface DeferredPlacementCall {
  params: BridgeMethodMap[typeof BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]["params"];
  resolve: (widget: WidgetInstance) => void;
  reject: (error: Error) => void;
}

/** 安装可按顺序手动 resolve 或 reject 的落位 RPC 队列拦截器。 */
function installQueuedPlacementInterceptor(bridge: MotionTestBridge): DeferredPlacementCall[] {
  const queue: DeferredPlacementCall[] = [];
  bridge.setPlacementInterceptor(
    (params) =>
      new Promise((resolve, reject) => {
        queue.push({ params, resolve: (widget) => resolve({ widget }), reject });
      }),
  );
  return queue;
}

/** 根据夹具模板与落位参数构造模拟服务端返回的小组件快照对象。 */
function buildWidgetForPlacement(
  params: BridgeMethodMap[typeof BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]["params"],
): WidgetInstance {
  const base = cloneFixtureSnapshot().widgets.find((item) => item.id === params.widgetId);
  if (base === undefined) {
    throw new Error(`Missing fixture widget: ${params.widgetId}`);
  }
  return { ...base, grid: params.grid, locked: params.locked };
}

/** 右键指定标识的小组件卡片并点击目标尺寸预设菜单项。 */
function selectSizePresetFromContextMenu(
  container: HTMLElement,
  widgetId: string,
  sizeLabel: string,
): void {
  const card = container.querySelector<HTMLElement>(
    `[data-widget-id="${widgetId}"] .sd-glass-card`,
  );
  expect(card).not.toBeNull();
  if (card === null) {
    return;
  }
  fireEvent.contextMenu(card, {
    clientX: MC.CONTEXT_MENU_X,
    clientY: MC.CONTEXT_MENU_Y,
  });
  const menu = screen.getByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });
  fireEvent.click(within(menu).getByRole("menuitemradio", { name: sizeLabel }));
}

/** 断言内层动画节点无热区且由外层无变换定位壳体承载指定热区标识。 */
function expectWrappedInHitShell(inner: HTMLElement, hitId: string): void {
  expect(inner.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR)).toBeNull();
  const shell = inner.parentElement;
  expect(shell?.classList.contains(MC.OVERLAY_HIT_SHELL_CLASS)).toBe(true);
  expect(shell?.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR)).toBe(
    LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
  );
  expect(shell?.getAttribute(LAYOUT_CONSTANTS.HIT_ID_ATTR)).toBe(hitId);
}

/** 断言浮层元素同时挂载活跃热区标记与逆变换热区采集标记。 */
function expectUntransformedHitElement(element: HTMLElement): void {
  expect(element.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR)).toBe(
    LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
  );
  expect(element.getAttribute(LAYOUT_CONSTANTS.HIT_UNTRANSFORMED_ATTR)).toBe(
    LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE,
  );
}

/** 在编辑态对目标卡片发起超过拖拽阈值的指针按压与移动，返回外壳和当前坐标。 */
function startWidgetDragWithoutDrop(
  container: HTMLElement,
  widgetId: string,
): { shell: HTMLElement; endX: number; endY: number } {
  const shell = container.querySelector<HTMLElement>(`[data-widget-id="${widgetId}"]`);
  const card = shell?.querySelector<HTMLElement>(".sd-glass-card") ?? null;
  if (shell === null || card === null) {
    throw new Error(`Missing draggable widget: ${widgetId}`);
  }
  const rect = shell.getBoundingClientRect();
  const startX = rect.left + MC.DRAG_START_OFFSET_PX;
  const startY = rect.top + MC.DRAG_START_OFFSET_PX;
  const endX = startX + MC.DRAG_MOVE_DELTA_X_PX;
  const endY = startY + MC.DRAG_MOVE_DELTA_Y_PX;
  fireEvent.pointerDown(card, { button: 0, clientX: startX, clientY: startY });
  fireEvent.pointerMove(window, { clientX: endX, clientY: endY });
  return { shell, endX, endY };
}

/** 验证右键菜单、三枚编辑胶囊与历史抽屉遵循无变换定位壳或逆变换热区契约。 */
function assertMenuEditAndDrawerHitShells(container: HTMLElement): void {
  fireEvent.contextMenu(screen.getByLabelText(MC.PROJECT_WIDGET_ARIA), {
    clientX: MC.CONTEXT_MENU_X,
    clientY: MC.CONTEXT_MENU_Y,
  });
  const menu = screen.getByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });
  expectUntransformedHitElement(menu);
  fireEvent.click(
    within(menu).getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL }),
  );
  for (const hitId of MC.EDIT_PILL_HIT_IDS) {
    const shell = container.querySelector<HTMLElement>(`[data-hit-id="${hitId}"]`);
    const pill = shell?.querySelector<HTMLElement>(".sd-glass-pill") ?? null;
    expect(pill).not.toBeNull();
    if (pill !== null) {
      expectWrappedInHitShell(pill, hitId);
    }
  }
  fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.EDIT_DRAWER_ARIA_LABEL }));
  const drawer = screen.getByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL });
  expectWrappedInHitShell(drawer, DRAWER_CONSTANTS.HIT_REGION_ID);
  fireEvent.click(within(drawer).getByRole("button", { name: DRAWER_CONSTANTS.CLOSE_ARIA_LABEL }));
  fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL }));
}

/** 在 HUD 态输入指令并展开悬浮对话助手面板。 */
async function openAssistantThreadInHud(bridge: MotionTestBridge): Promise<void> {
  act(() => {
    bridge.controls.setWindowMode("hud");
  });
  fireEvent.change(screen.getByLabelText(PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL), {
    target: { value: MC.ASSISTANT_TEST_PROMPT },
  });
  fireEvent.click(screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL }));
  await flushMicrotasks();
}

/** 验证编辑态中拖拽或缩放中途按 Escape 或被上锁时立即清虚框并释放 isDragging。 */
async function assertMidGestureAbortsReleaseDragging(
  container: HTMLElement,
  bridge: MotionTestBridge,
): Promise<void> {
  startWidgetDragWithoutDrop(container, MC.DEV_PORTS_WIDGET_ID);
  expect(bridge.controls.getLastHitRegions().isDragging).toBe(true);
  expect(container.querySelector(MC.SNAP_GHOST_SELECTOR)).not.toBeNull();
  fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
  expect(container.querySelector('[data-edit-mode="false"]')).not.toBeNull();
  expect(container.querySelector(MC.SNAP_GHOST_SELECTOR)).toBeNull();
  expect(bridge.controls.getLastHitRegions().isDragging).toBe(false);

  enterEditModeFromContextMenu();
  startWidgetDragWithoutDrop(container, MC.DEV_PORTS_WIDGET_ID);
  const lockedSnapshot = cloneFixtureSnapshot();
  lockedSnapshot.widgets = lockedSnapshot.widgets.map((item) =>
    item.id === MC.DEV_PORTS_WIDGET_ID ? { ...item, locked: true } : item,
  );
  await pushSnapshotUpdate(bridge.controls, lockedSnapshot);
  expect(container.querySelector(MC.SNAP_GHOST_SELECTOR)).toBeNull();
  expect(bridge.controls.getLastHitRegions().isDragging).toBe(false);

  const briefHandle = screen.getByRole("button", { name: MC.EXPECTED_RESIZE_HANDLE_ARIA });
  fireEvent.pointerDown(briefHandle, {
    button: 0,
    clientX: MC.CONTEXT_MENU_X,
    clientY: MC.CONTEXT_MENU_Y,
  });
  fireEvent.pointerMove(window, {
    clientX: MC.CONTEXT_MENU_X + MC.RESIZE_DELTA_X_PX,
    clientY: MC.CONTEXT_MENU_Y + MC.RESIZE_DELTA_Y_PX,
  });
  expect(bridge.controls.getLastHitRegions().isDragging).toBe(true);
  fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
  expect(container.querySelector(MC.SNAP_GHOST_SELECTOR)).toBeNull();
  expect(bridge.controls.getLastHitRegions().isDragging).toBe(false);
}

describe("Motion and overlay regression guards (B2, B5, B6, B7, B8, B9, Moderate)", () => {
  afterEach(() => {
    cleanup();
    vi.useRealTimers();
    vi.restoreAllMocks();
    resetMotionDom();
  });

  it("mounts data-hit-region on untransformed OverlayHitShell and marks menu/assistant untransformed", async () => {
    await withMotionApp({}, async ({ container, bridge }) => {
      assertMenuEditAndDrawerHitShells(container);
      await openAssistantThreadInHud(bridge);
      expectWrappedInHitShell(
        screen.getByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL),
        PROMPT_BAR_CONSTANTS.HIT_REGION_ID,
      );
      expectUntransformedHitElement(
        screen.getByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL),
      );
    });
  });

  it("never leaks isDragging on quick resize click and aborts gestures cleanly on Escape or mid-drag lock", async () => {
    await withMotionApp({}, async ({ container, bridge }) => {
      enterEditModeFromContextMenu();
      const handle = screen.getByRole("button", { name: MC.EXPECTED_RESIZE_HANDLE_ARIA });
      fireEvent.pointerDown(handle, {
        button: 0,
        clientX: MC.CONTEXT_MENU_X,
        clientY: MC.CONTEXT_MENU_Y,
      });
      fireEvent.pointerUp(window, { clientX: MC.CONTEXT_MENU_X, clientY: MC.CONTEXT_MENU_Y });
      expect(bridge.controls.getLastHitRegions().isDragging).toBe(false);
      expect(container.querySelector(MC.SNAP_GHOST_SELECTOR)).toBeNull();
      expect(
        bridge.calls.filter((entry) => entry.method === BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT),
      ).toHaveLength(0);
      await assertMidGestureAbortsReleaseDragging(container, bridge);
    });
  });

  it("ignores stale placement responses and stale errors during rapid L -> M -> S size switches", async () => {
    await withMotionApp({}, async ({ container, bridge }) => {
      const queue = installQueuedPlacementInterceptor(bridge);
      const shell = container.querySelector<HTMLElement>(
        `[data-widget-id="${MC.PROJECT_WIDGET_ID}"]`,
      );
      selectSizePresetFromContextMenu(container, MC.PROJECT_WIDGET_ID, CONTEXT_MENU_SIZE_LABELS.M);
      selectSizePresetFromContextMenu(container, MC.PROJECT_WIDGET_ID, CONTEXT_MENU_SIZE_LABELS.S);
      expect(queue).toHaveLength(2);
      expect(shell?.style.gridColumn).toBe(MC.EXPECTED_SMALL_GRID_COL);

      queue[1]?.resolve(buildWidgetForPlacement(queue[1].params));
      await flushMicrotasks();
      queue[0]?.resolve(buildWidgetForPlacement(queue[0].params));
      await flushMicrotasks();
      expect(shell?.style.gridColumn).toBe(MC.EXPECTED_SMALL_GRID_COL);

      selectSizePresetFromContextMenu(container, MC.PROJECT_WIDGET_ID, CONTEXT_MENU_SIZE_LABELS.M);
      selectSizePresetFromContextMenu(container, MC.PROJECT_WIDGET_ID, CONTEXT_MENU_SIZE_LABELS.S);
      queue[3]?.resolve(buildWidgetForPlacement(queue[3].params));
      await flushMicrotasks();
      queue[2]?.reject(new Error(MC.STALE_PLACEMENT_FAIL_MESSAGE));
      await flushMicrotasks();
      expect(shell?.style.gridColumn).toBe(MC.EXPECTED_SMALL_GRID_COL);
    });
  });

  it("rolls back only grid and locked on placement failure while preserving concurrent updateWidgetState edits", async () => {
    const seeded = cloneFixtureSnapshot();
    seeded.widgets = seeded.widgets.map((item) =>
      item.id === MC.QUICK_NOTE_WIDGET_ID ? { ...item, locked: false } : item,
    );
    await withMotionApp({ snapshot: seeded }, async ({ container, bridge }) => {
      const queue = installQueuedPlacementInterceptor(bridge);
      const noteShell = container.querySelector<HTMLElement>(
        `[data-widget-id="${MC.QUICK_NOTE_WIDGET_ID}"]`,
      );
      const origCol = noteShell?.style.gridColumn;
      const origRow = noteShell?.style.gridRow;

      selectSizePresetFromContextMenu(
        container,
        MC.QUICK_NOTE_WIDGET_ID,
        CONTEXT_MENU_SIZE_LABELS.M,
      );
      expect(noteShell?.style.gridColumn).not.toBe(origCol);
      expect(noteShell?.getAttribute("data-locked")).toBe("true");

      const textarea = screen.getByRole<HTMLTextAreaElement>("textbox", {
        name: MC.QUICK_NOTE_ARIA,
      });
      fireEvent.focus(textarea);
      fireEvent.change(textarea, { target: { value: MC.QUICK_NOTE_CONCURRENT_TEXT } });
      fireEvent.blur(textarea);
      await flushMicrotasks();
      expect(
        bridge.calls.some((entry) => entry.method === BRIDGE_METHODS.WIDGET_UPDATE_STATE),
      ).toBe(true);

      queue[0]?.reject(new Error(MC.PLACEMENT_FAIL_MESSAGE));
      await flushMicrotasks();
      expect(noteShell?.style.gridColumn).toBe(origCol);
      expect(noteShell?.style.gridRow).toBe(origRow);
      expect(noteShell?.getAttribute("data-locked")).toBe("false");
      expect(textarea.value).toBe(MC.QUICK_NOTE_CONCURRENT_TEXT);
    });
  });

  it("plays 2-frame settle without counter-scale or opacity flicker when pure drag drops from 1.02x scale", async () => {
    await withMotionApp({}, async ({ container, recorder }) => {
      enterEditModeFromContextMenu();
      const portsShell = container.querySelector<HTMLElement>(
        `[data-widget-id="${MC.DEV_PORTS_WIDGET_ID}"]`,
      );
      const idleRect = portsShell?.getBoundingClientRect();
      const { shell, endX, endY } = startWidgetDragWithoutDrop(container, MC.DEV_PORTS_WIDGET_ID);
      const dragRect = shell.getBoundingClientRect();
      expect(
        Math.abs(dragRect.width / (idleRect?.width ?? 1) - MC.EXPECTED_DRAG_SCALE),
      ).toBeLessThan(MC.DRAG_SCALE_TOLERANCE);

      recorder.clear();
      fireEvent.pointerUp(window, { clientX: endX, clientY: endY });
      const shellAnims = findWidgetAnimations(
        recorder.records,
        MC.DEV_PORTS_WIDGET_ID,
        MC.WIDGET_MOTION_SELECTOR,
      );
      const contentAnims = findWidgetAnimations(
        recorder.records,
        MC.DEV_PORTS_WIDGET_ID,
        MC.WIDGET_CONTENT_SELECTOR,
      );
      expect(shellAnims).toHaveLength(1);
      expect(shellAnims[0]?.keyframes).toHaveLength(MC.EXPECTED_TRANSLATE_FRAMES);
      expect(shellAnims[0]?.options.duration).toBe(LAYOUT_CONSTANTS.MOTION_SETTLE_MS);
      expect(String(shellAnims[0]?.keyframes[0]?.transform ?? "")).toContain(
        String(MC.EXPECTED_DRAG_SCALE),
      );
      expect(contentAnims).toHaveLength(0);
    });
  });

  it("plays 130ms EditModeOverlay pill exit while stripping hit regions and flushing updateHitRegions at 0ms", async () => {
    await withMotionApp({ fakeTimers: true }, async ({ container, bridge }) => {
      enterEditModeFromContextMenu();
      act(() => vi.advanceTimersByTime(LAYOUT_CONSTANTS.OVERLAY_EXIT_CONTEXT_MENU_MS));
      const hitCallsBefore = bridge.calls.filter(
        (entry) => entry.method === BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS,
      ).length;

      fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL }));
      const exitingBar = container.querySelector(
        `[data-overlay-exiting="${LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_EDIT_BAR}"]`,
      );
      expect(exitingBar?.getAttribute("aria-hidden")).toBe("true");
      expect(exitingBar?.querySelectorAll(MC.EDIT_PILL_EXITING_SELECTOR)).toHaveLength(
        MC.EXPECTED_EDIT_PILL_COUNT,
      );
      expect(exitingBar?.querySelector(LAYOUT_CONSTANTS.HIT_REGION_SELECTOR)).toBeNull();
      expect(exitingBar?.querySelector("[aria-label]")).toBeNull();
      expect(
        bridge.calls.filter((entry) => entry.method === BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS)
          .length,
      ).toBeGreaterThan(hitCallsBefore);

      const activeIds = new Set(bridge.controls.getLastHitRegions().regions.map((item) => item.id));
      for (const id of [...MC.EDIT_PILL_HIT_IDS, CANVAS_CONSTANTS.EDIT_SCRIM_HIT_ID]) {
        expect(activeIds.has(id)).toBe(false);
      }
      act(() => vi.advanceTimersByTime(MC.EDIT_EXIT_BEFORE_EXPIRE_MS));
      expect(container.querySelector(MC.OVERLAY_EXITING_SELECTOR)).not.toBeNull();
      act(() => vi.advanceTimersByTime(MC.STEP_ONE_MS));
      expect(container.querySelector(MC.OVERLAY_EXITING_SELECTOR)).toBeNull();
    });
  });

  it("handles row-level context menu 90ms exit cleanly without errors", async () => {
    await withMotionApp({ fakeTimers: true }, async ({ container }) => {
      const row = container.querySelector(MC.PRIMARY_PROJECT_ROW_SELECTOR);
      expect(row).not.toBeNull();
      if (row !== null) {
        fireEvent.contextMenu(row, { clientX: MC.CONTEXT_MENU_X, clientY: MC.CONTEXT_MENU_Y });
      }
      const menu = screen.getByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });
      expect(
        within(menu).getByRole("menuitem", { name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR }),
      ).toBeTruthy();
      fireEvent.click(screen.getByLabelText(CONTEXT_MENU_CONSTANTS.DISMISS_BACKDROP_ARIA));
      expect(
        container.querySelector(
          `[data-overlay-exiting="${LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_CONTEXT_MENU}"]`,
        ),
      ).not.toBeNull();
      act(() => vi.advanceTimersByTime(LAYOUT_CONSTANTS.OVERLAY_EXIT_CONTEXT_MENU_MS));
      expect(container.querySelector(MC.OVERLAY_EXITING_SELECTOR)).toBeNull();
    });
  });

  it("keeps fixed AssistantThreadPanel div root on collapse exit without remounting", async () => {
    await withMotionApp({ fakeTimers: true }, async ({ container, bridge }) => {
      await openAssistantThreadInHud(bridge);
      const mountedDiv = container.querySelector(MC.ASSISTANT_THREAD_SELECTOR);
      expect(mountedDiv?.tagName).toBe("DIV");
      fireEvent.click(
        screen.getByRole("button", { name: ASSISTANT_THREAD_CONSTANTS.COLLAPSE_ARIA_LABEL }),
      );
      const exitingDiv = container.querySelector(
        `[data-overlay-exiting="${LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_ASSISTANT_THREAD}"]`,
      );
      expect(exitingDiv).toBe(mountedDiv);
      act(() => vi.advanceTimersByTime(LAYOUT_CONSTANTS.OVERLAY_EXIT_ASSISTANT_THREAD_MS));
      expect(container.querySelector(MC.ASSISTANT_THREAD_SELECTOR)).toBeNull();
    });
  });

  it("avoids redundant synchronous rerenders in useAnimatedSnapshot during streaming updates", () => {
    let renderCount = 0;
    const onSync = vi.fn();
    const { result, rerender } = renderHook(
      ({ val }: { val: { id: string; text: string } | null }) => {
        renderCount += 1;
        return useAnimatedSnapshot(
          val,
          LAYOUT_CONSTANTS.OVERLAY_EXIT_ASSISTANT_THREAD_MS,
          false,
          onSync,
        );
      },
      { initialProps: { val: MC.STREAMING_SNAPSHOT_A as { id: string; text: string } | null } },
    );
    rerender({ val: MC.STREAMING_SNAPSHOT_B });
    const baselineRenders = renderCount;
    rerender({ val: MC.STREAMING_SNAPSHOT_C });
    rerender({ val: MC.STREAMING_SNAPSHOT_D });
    rerender({ val: MC.STREAMING_SNAPSHOT_E });
    expect(renderCount - baselineRenders).toBe(MC.EXPECTED_STREAMING_DELTA_RENDERS);
    expect(result.current).toEqual({ snapshot: MC.STREAMING_SNAPSHOT_E, isExiting: false });
    expect(onSync).toHaveBeenCalledTimes(0);
  });
});

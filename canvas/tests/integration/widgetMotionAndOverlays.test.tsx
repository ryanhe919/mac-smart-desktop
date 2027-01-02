// 集成验证小组件 FLIP 缩放形变、重排中断衔接、乐观落位回滚、退出幽灵、五类浮层退场与减动效降级。
import { BRIDGE_METHODS, type StateSnapshot } from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS, CONTEXT_MENU_SIZE_LABELS } from "@features/context-menu/constants";
import { DRAWER_CONSTANTS } from "@features/drawer/constants";
import { ASSISTANT_THREAD_CONSTANTS, PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { LAYOUT_CONSTANTS, MOTION_BEZIER_CURVES } from "@layout/constants";
import { formatCubicBezierCss } from "@layout/widgetMotion";
import { act, cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { cloneFixtureSnapshot } from "./bentoTestSupport";
import { MOTION_INTEGRATION_CONSTANTS as MC } from "./motionConstants";
import {
  type MotionTestBridge,
  type RecordedAnimationCall,
  createMotionTestBridge,
  dragBriefResizeHandle,
  dragWidgetInEditMode,
  enterEditModeFromContextMenu,
  flushMicrotasks,
  installAnimateRecorder,
  installDeferredPlacement,
  installGridGeometrySpy,
  makeMotionSandboxWidget,
  pushSnapshotUpdate,
  resetMotionDom,
} from "./motionTestSupport";

/** 从动画录制列表中筛选目标小组件指定子容器产生的全部动画记录。 */
function findWidgetAnimations(
  records: readonly RecordedAnimationCall[],
  widgetId: string,
  selector: string,
): RecordedAnimationCall[] {
  return records.filter((entry) => {
    const shell = entry.element.closest(`[data-widget-id="${widgetId}"]`);
    return shell !== null && entry.element.matches(selector);
  });
}

/** 从首帧 translate3d 字符串提取水平像素位移值。 */
function parseFirstTranslateX(keyframes: readonly Keyframe[]): number {
  const match = MC.TRANSLATE3D_REGEX.exec(String(keyframes[0]?.transform ?? ""));
  return match === null ? 0 : Number(match[1]);
}

/** 断言单个退场态浮层节点严格满足无障碍收敛、零热区与退出标识契约。 */
function expectExitingOverlayContract(container: HTMLElement, expectedKind: string): void {
  const element = container.querySelector(`[data-overlay-exiting="${expectedKind}"]`);
  expect(element).not.toBeNull();
  expect(element?.getAttribute("aria-hidden")).toBe("true");
  expect(element?.getAttribute("role")).toBeNull();
  expect(element?.getAttribute("aria-label")).toBeNull();
  expect(element?.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR)).toBeNull();
  expect(element?.querySelector(LAYOUT_CONSTANTS.HIT_REGION_SELECTOR)).toBeNull();
}

/** 推进假时钟指定毫秒数并断言退场态浮层节点已完全卸载。 */
function advanceAndExpectNoExitingOverlay(container: HTMLElement, durationMs: number): void {
  act(() => {
    vi.advanceTimersByTime(durationMs);
  });
  expect(container.querySelector(MC.OVERLAY_EXITING_SELECTOR)).toBeNull();
}

/** 在假时钟与几何动画桩环境中挂载 App 并提供完整清理包装。 */
async function withMotionApp(
  options: { snapshot?: StateSnapshot; fakeTimers?: boolean },
  run: (ctx: {
    container: HTMLElement;
    bridge: MotionTestBridge;
    recorder: ReturnType<typeof installAnimateRecorder>;
  }) => Promise<void>,
): Promise<void> {
  if (options.fakeTimers === true) {
    vi.useFakeTimers();
  }
  const restoreRects = installGridGeometrySpy();
  const recorder = installAnimateRecorder();
  const bridge = createMotionTestBridge(options.snapshot);
  try {
    const { container } = render(<App bridgeClient={bridge.client} />);
    await flushMicrotasks();
    await run({ container, bridge, recorder });
  } finally {
    recorder.restore();
    restoreRects();
    bridge.client.dispose();
  }
}

/** 验证右键上下文菜单关闭瞬间的对称退场契约及 90ms 定时卸载。 */
function assertContextMenuSymmetricExit(container: HTMLElement): void {
  const projectCard = screen.getByLabelText(MC.PROJECT_WIDGET_ARIA);
  fireEvent.contextMenu(projectCard, { clientX: MC.CONTEXT_MENU_X, clientY: MC.CONTEXT_MENU_Y });
  fireEvent.click(screen.getByLabelText(CONTEXT_MENU_CONSTANTS.DISMISS_BACKDROP_ARIA));
  expect(screen.queryByLabelText(CONTEXT_MENU_CONSTANTS.DISMISS_BACKDROP_ARIA)).toBeNull();
  expectExitingOverlayContract(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_CONTEXT_MENU);
  advanceAndExpectNoExitingOverlay(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_CONTEXT_MENU_MS);
}

/** 点击历史抽屉内部关闭按钮关闭抽屉并返回先前对话框节点引用。 */
function closeOpenHistoryDrawer(container: HTMLElement): void {
  const dialog = container.querySelector("dialog[open]");
  expect(dialog).not.toBeNull();
  if (dialog !== null) {
    fireEvent.click(
      within(dialog as HTMLElement).getByRole("button", {
        name: DRAWER_CONSTANTS.CLOSE_ARIA_LABEL,
      }),
    );
  }
}

/** 验证历史收纳抽屉关闭瞬间保留同标签容器维持滚动位置、剥离无障碍标签与热区并在 140ms 后卸载。 */
function assertDrawerSymmetricExit(container: HTMLElement): void {
  enterEditModeFromContextMenu();
  advanceAndExpectNoExitingOverlay(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_CONTEXT_MENU_MS);
  fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.EDIT_DRAWER_ARIA_LABEL }));
  expect(container.querySelector(MC.DRAWER_SCRIM_SELECTOR)).not.toBeNull();
  closeOpenHistoryDrawer(container);
  expect(screen.queryByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL })).toBeNull();
  expect(container.querySelector(MC.DRAWER_SCRIM_SELECTOR)).toBeNull();
  expectExitingOverlayContract(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_DRAWER);
  advanceAndExpectNoExitingOverlay(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_DRAWER_MS);
  expect(container.querySelector("dialog")).toBeNull();
}

/** 验证底部轻提示与悬浮对话助手面板关闭时的对称退场契约及定时卸载。 */
async function assertToastAndAssistantSymmetricExit(
  container: HTMLElement,
  bridge: MotionTestBridge,
): Promise<void> {
  dragWidgetInEditMode(container, MC.DEV_PORTS_WIDGET_ID);
  await flushMicrotasks();
  act(() => {
    vi.advanceTimersByTime(LAYOUT_CONSTANTS.DRAG_AUTO_LOCK_TOAST_MS);
  });
  expectExitingOverlayContract(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_TOAST);
  advanceAndExpectNoExitingOverlay(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_TOAST_MS);
  expect(container.querySelector(MC.FLOATING_TOAST_SELECTOR)).toBeNull();

  act(() => {
    bridge.controls.setWindowMode("hud");
  });
  fireEvent.change(screen.getByLabelText(PROMPT_BAR_CONSTANTS.INPUT_ARIA_LABEL), {
    target: { value: MC.ASSISTANT_TEST_PROMPT },
  });
  fireEvent.click(screen.getByRole("button", { name: PROMPT_BAR_CONSTANTS.SUBMIT_ARIA_LABEL }));
  await flushMicrotasks();
  fireEvent.click(
    screen.getByRole("button", { name: ASSISTANT_THREAD_CONSTANTS.COLLAPSE_ARIA_LABEL }),
  );
  expect(screen.queryByLabelText(ASSISTANT_THREAD_CONSTANTS.PANEL_ARIA_LABEL)).toBeNull();
  expectExitingOverlayContract(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_ASSISTANT_THREAD);
  advanceAndExpectNoExitingOverlay(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_ASSISTANT_THREAD_MS);
}

/** 验证退出 HUD 态时背板与输入条同步剥离热区与无障碍标签并在 130ms 后卸载。 */
function assertHudSymmetricExit(container: HTMLElement, bridge: MotionTestBridge): void {
  act(() => {
    bridge.controls.setWindowMode("desktop");
  });
  expectExitingOverlayContract(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_HUD_BACKDROP);
  expectExitingOverlayContract(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_PROMPT_BAR);
  advanceAndExpectNoExitingOverlay(container, LAYOUT_CONSTANTS.OVERLAY_EXIT_HUD_MS);
}

describe("Widget FLIP motion, optimistic settle, exit ghosts, and symmetric overlay exits", () => {
  afterEach(() => {
    cleanup();
    vi.useRealTimers();
    vi.restoreAllMocks();
    resetMotionDom();
  });

  it("plays 20-step FLIP scale with counter-scale on S/M/L switch and flushes updateHitRegions immediately", async () => {
    await withMotionApp({ fakeTimers: true }, async ({ bridge, recorder }) => {
      const projectCard = screen.getByLabelText(MC.PROJECT_WIDGET_ARIA);
      fireEvent.contextMenu(projectCard, {
        clientX: MC.CONTEXT_MENU_X,
        clientY: MC.CONTEXT_MENU_Y,
      });
      const menu = screen.getByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });
      const hitCallsBefore = bridge.calls.filter(
        (entry) => entry.method === BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS,
      ).length;
      recorder.clear();

      fireEvent.click(
        within(menu).getByRole("menuitemradio", { name: CONTEXT_MENU_SIZE_LABELS.M }),
      );

      const shellAnims = findWidgetAnimations(
        recorder.records,
        MC.PROJECT_WIDGET_ID,
        MC.WIDGET_MOTION_SELECTOR,
      );
      const contentAnims = findWidgetAnimations(
        recorder.records,
        MC.PROJECT_WIDGET_ID,
        MC.WIDGET_CONTENT_SELECTOR,
      );
      expect(shellAnims).toHaveLength(1);
      expect(shellAnims[0]?.keyframes).toHaveLength(MC.EXPECTED_SAMPLED_FRAMES);
      expect(shellAnims[0]?.options.duration).toBe(LAYOUT_CONSTANTS.MOTION_RESIZE_MS);
      expect(shellAnims[0]?.options.easing).toBe(LAYOUT_CONSTANTS.MOTION_SAMPLED_EASING);
      expect(contentAnims.length).toBeGreaterThanOrEqual(2);
      expect(contentAnims[0]?.keyframes).toHaveLength(MC.EXPECTED_SAMPLED_FRAMES);
      expect(contentAnims[1]?.options.duration).toBe(LAYOUT_CONSTANTS.MOTION_CONTENT_OPACITY_MS);

      const hitCallsAfter = bridge.calls.filter(
        (entry) => entry.method === BRIDGE_METHODS.CANVAS_UPDATE_HIT_REGIONS,
      ).length;
      expect(hitCallsAfter).toBeGreaterThan(hitCallsBefore);
      await flushMicrotasks();
    });
  });

  it("plays 380ms reflow translation on AI layout change and continues smoothly on mid-flight interrupt", async () => {
    await withMotionApp({}, async ({ container, bridge, recorder }) => {
      const initial = cloneFixtureSnapshot();
      const movedSnapshot = cloneFixtureSnapshot();
      movedSnapshot.widgets = movedSnapshot.widgets.map((item) =>
        item.id === MC.DEV_PORTS_WIDGET_ID ? { ...item, grid: MC.REFLOW_TARGET_GRID } : item,
      );
      recorder.clear();

      await pushSnapshotUpdate(bridge.controls, movedSnapshot);
      const firstAnim = findWidgetAnimations(
        recorder.records,
        MC.DEV_PORTS_WIDGET_ID,
        MC.WIDGET_MOTION_SELECTOR,
      )[0];
      expect(firstAnim?.keyframes).toHaveLength(MC.EXPECTED_TRANSLATE_FRAMES);
      expect(firstAnim?.options.duration).toBe(LAYOUT_CONSTANTS.MOTION_REFLOW_MS);
      expect(firstAnim?.options.easing).toBe(formatCubicBezierCss(MOTION_BEZIER_CURVES.REFLOW));
      const fullDeltaX = Math.abs(parseFirstTranslateX(firstAnim?.keyframes ?? []));
      expect(fullDeltaX).toBeGreaterThan(MC.REFLOW_MIN_DELTA_X_PX);
      expect(
        container.querySelector(
          `[data-widget-id="${MC.DEV_PORTS_WIDGET_ID}"] .sd-widget-relocating`,
        ),
      ).not.toBeNull();

      if (firstAnim !== undefined) {
        firstAnim.animation.currentTime = MC.REFLOW_MIDPOINT_TIME_MS;
      }
      await pushSnapshotUpdate(bridge.controls, initial);
      expect(firstAnim?.animation.cancel).toHaveBeenCalledTimes(1);

      const allAnims = findWidgetAnimations(
        recorder.records,
        MC.DEV_PORTS_WIDGET_ID,
        MC.WIDGET_MOTION_SELECTOR,
      );
      expect(allAnims).toHaveLength(2);
      const resumedDeltaX = Math.abs(parseFirstTranslateX(allAnims[1]?.keyframes ?? []));
      expect(resumedDeltaX).toBeGreaterThan(0);
      expect(resumedDeltaX).toBeLessThan(fullDeltaX);
    });
  });

  it("commits drag drop optimistically in one step with settle motion and rolls back grid/locked on RPC failure", async () => {
    await withMotionApp({}, async ({ container, bridge, recorder }) => {
      enterEditModeFromContextMenu();
      const finishDeferred = installDeferredPlacement(bridge);
      const portsShell = container.querySelector<HTMLElement>(
        `[data-widget-id="${MC.DEV_PORTS_WIDGET_ID}"]`,
      );
      const beforeCol = portsShell?.style.gridColumn;
      recorder.clear();
      dragWidgetInEditMode(container, MC.DEV_PORTS_WIDGET_ID);

      expect(portsShell?.style.gridColumn).not.toBe(beforeCol);
      expect(portsShell?.getAttribute("data-locked")).toBe("true");
      expect(bridge.controls.getLastHitRegions().isDragging).toBe(false);
      expect(container.querySelector(MC.FLOATING_TOAST_SELECTOR)).not.toBeNull();
      const settleAnims = findWidgetAnimations(
        recorder.records,
        MC.DEV_PORTS_WIDGET_ID,
        MC.WIDGET_MOTION_SELECTOR,
      );
      expect(settleAnims[0]?.options.duration).toBe(LAYOUT_CONSTANTS.MOTION_SETTLE_MS);
      await finishDeferred();

      bridge.setPlacementInterceptor(() => Promise.reject(new Error(MC.PLACEMENT_FAIL_MESSAGE)));
      const briefBefore = container.querySelector<HTMLElement>(
        `[data-widget-id="${MC.CONTEXT_BRIEF_WIDGET_ID}"]`,
      );
      const origCol = briefBefore?.style.gridColumn;
      const origRow = briefBefore?.style.gridRow;
      const briefAfter = dragBriefResizeHandle(container);
      await flushMicrotasks();
      expect(briefAfter?.style.gridColumn).toBe(origCol);
      expect(briefAfter?.style.gridRow).toBe(origRow);
      expect(briefAfter?.getAttribute("data-locked")).toBe("false");
    });
  });

  it("renders inert 200ms exit ghost without hit region or iframe on archive and clears immediately on fast restore", async () => {
    const seeded = cloneFixtureSnapshot();
    seeded.widgets.push(makeMotionSandboxWidget());
    await withMotionApp({ snapshot: seeded, fakeTimers: true }, async ({ container, bridge }) => {
      const withoutPorts = structuredClone(seeded);
      withoutPorts.widgets = withoutPorts.widgets.filter(
        (item) => item.id !== MC.DEV_PORTS_WIDGET_ID,
      );
      await pushSnapshotUpdate(bridge.controls, withoutPorts);

      const ghost = container.querySelector(MC.EXIT_GHOST_SELECTOR);
      expect(ghost).not.toBeNull();
      expect(ghost?.getAttribute("aria-hidden")).toBe("true");
      expect(ghost?.getAttribute("data-widget-id")).toBeNull();
      expect(ghost?.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR)).toBeNull();
      expect(ghost?.classList.contains("sd-glass-subtle")).toBe(false);
      expect(ghost?.querySelector("iframe")).toBeNull();

      act(() => {
        vi.advanceTimersByTime(MC.EXIT_BEFORE_EXPIRE_MS);
      });
      expect(container.querySelectorAll(MC.EXIT_GHOST_SELECTOR)).toHaveLength(1);
      act(() => {
        vi.advanceTimersByTime(MC.STEP_ONE_MS);
      });
      expect(container.querySelectorAll(MC.EXIT_GHOST_SELECTOR)).toHaveLength(0);

      const withoutSandbox = structuredClone(withoutPorts);
      withoutSandbox.widgets = withoutSandbox.widgets.filter(
        (item) => item.id !== MC.SANDBOX_EXIT_WIDGET_ID,
      );
      await pushSnapshotUpdate(bridge.controls, withoutSandbox);
      expect(container.querySelector(MC.EXIT_GHOST_SELECTOR)?.querySelector("iframe")).toBeNull();

      act(() => {
        vi.advanceTimersByTime(MC.EXIT_FAST_RESTORE_MS);
      });
      await pushSnapshotUpdate(bridge.controls, withoutPorts);
      expect(container.querySelectorAll(MC.EXIT_GHOST_SELECTOR)).toHaveLength(0);
    });
  });

  it("enforces symmetric exit accessibility, zero hit-region, and timed unmount across all five overlay types", async () => {
    await withMotionApp({ fakeTimers: true }, async ({ container, bridge }) => {
      assertContextMenuSymmetricExit(container);
      assertDrawerSymmetricExit(container);
      await assertToastAndAssistantSymmetricExit(container, bridge);
      assertHudSymmetricExit(container, bridge);
    });
  });

  it("disables FLIP animations, exit ghosts, and overlay exit delays when reducedMotion is true", async () => {
    const reduced = cloneFixtureSnapshot();
    reduced.theme.reducedMotion = true;
    await withMotionApp(
      { snapshot: reduced, fakeTimers: true },
      async ({ container, bridge, recorder }) => {
        const projectCard = screen.getByLabelText(MC.PROJECT_WIDGET_ARIA);
        fireEvent.contextMenu(projectCard, {
          clientX: MC.CONTEXT_MENU_X,
          clientY: MC.CONTEXT_MENU_Y,
        });
        recorder.clear();
        fireEvent.click(screen.getByRole("menuitemradio", { name: CONTEXT_MENU_SIZE_LABELS.M }));
        expect(recorder.records).toHaveLength(0);
        expect(container.querySelector(MC.OVERLAY_EXITING_SELECTOR)).toBeNull();

        const archived = structuredClone(reduced);
        archived.widgets = archived.widgets.filter((item) => item.id !== MC.DEV_PORTS_WIDGET_ID);
        await pushSnapshotUpdate(bridge.controls, archived);
        expect(container.querySelector(MC.EXIT_GHOST_SELECTOR)).toBeNull();

        act(() => {
          bridge.controls.setWindowMode("hud");
        });
        fireEvent.click(
          screen.getByRole("button", { name: CANVAS_CONSTANTS.HUD_DRAWER_ARIA_LABEL }),
        );
        closeOpenHistoryDrawer(container);
        expect(container.querySelector(MC.OVERLAY_EXITING_SELECTOR)).toBeNull();

        act(() => {
          bridge.controls.setWindowMode("desktop");
        });
        expect(container.querySelector(MC.OVERLAY_EXITING_SELECTOR)).toBeNull();
        expect(recorder.records).toHaveLength(0);
      },
    );
  });
});

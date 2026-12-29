// 验证纯净原生桌面交互、Finder 双击、便签持久化、右键菜单与编辑模式完整闭环。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  type MockBridgeControls,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS, CONTEXT_MENU_SIZE_LABELS } from "@features/context-menu/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { BRIDGE_INTEGRATION_CONSTANTS } from "./constants";

/** 记录集成测试通过 Bridge 发起的 RPC 方法名与参数对象。 */
interface RecordedInteractionRpc {
  method: BridgeMethodName;
  params: unknown;
}

/** 在带热区尺寸桩与原生 Bridge 记录器的独立上下文中执行集成断言并自动清理。 */
async function withNativeCanvas(
  run: (ctx: {
    container: HTMLElement;
    controls: MockBridgeControls;
    calls: RecordedInteractionRpc[];
  }) => Promise<void>,
): Promise<void> {
  const restoreRects = installHitRectSpy();
  const { client, controls, calls } = createInteractionBridge("native");
  try {
    const { container } = render(<App bridgeClient={client} />);
    await run({ container, controls, calls });
  } finally {
    restoreRects();
    client.dispose();
  }
}

/** 构造集成测试热区元素专用的非零或全零 DOMRect 对象。 */
function makeDomRect(x: number, y: number, width: number, height: number): DOMRect {
  return {
    x,
    y,
    left: x,
    top: y,
    width,
    height,
    right: x + width,
    bottom: y + height,
    toJSON: () => ({}),
  };
}

/** 安装热区元素边界尺寸模拟桩以在 jsdom 中验证完整 HitRegion 上报。 */
function installHitRectSpy(): () => void {
  const { MOCK_CARD_LEFT_PX, MOCK_CARD_TOP_PX, MOCK_CARD_WIDTH_PX, MOCK_CARD_HEIGHT_PX } =
    BRIDGE_INTEGRATION_CONSTANTS;
  const spy = vi.spyOn(HTMLElement.prototype, "getBoundingClientRect").mockImplementation(function (
    this: HTMLElement,
  ) {
    return this.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR) ===
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE
      ? makeDomRect(MOCK_CARD_LEFT_PX, MOCK_CARD_TOP_PX, MOCK_CARD_WIDTH_PX, MOCK_CARD_HEIGHT_PX)
      : makeDomRect(0, 0, 0, 0);
  });
  return () => spy.mockRestore();
}

/** 创建支持选择 native 或 mock 模式并记录全部 RPC 调用的测试 Bridge 客户端。 */
function createInteractionBridge(mode: "mock" | "native"): {
  client: BridgeClient;
  controls: MockBridgeControls;
  calls: RecordedInteractionRpc[];
} {
  const inner = createMockBridge();
  const controls = inner.mockControls;
  if (controls === undefined) {
    throw new Error("Expected mockControls on createMockBridge()");
  }
  const calls: RecordedInteractionRpc[] = [];
  const baseClient: BridgeClient = {
    mode,
    request: <M extends BridgeMethodName>(method: M, params: BridgeMethodMap[M]["params"]) => {
      calls.push({ method, params });
      return inner.request(method, params);
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  const client: BridgeClient =
    mode === "mock" ? { ...baseClient, mockControls: controls } : baseClient;
  return { client, controls, calls };
}

/** 断言已记录指定安全动作 RPC 负载。 */
function expectActionDispatched(
  calls: readonly RecordedInteractionRpc[],
  action: Record<string, unknown>,
): void {
  expect(calls).toContainEqual({
    method: BRIDGE_METHODS.ACTION_INVOKE,
    params: { widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID, action },
  });
}

/** 断言项目舱上报的未缩放基础热区、悬浮态与蓝宝石微染色。 */
function expectProjectHitState(controls: MockBridgeControls, isHovered: boolean): void {
  const region = controls
    .getLastHitRegions()
    .regions.find((item) => item.id === BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID);
  expect(region).toMatchObject({
    width: BRIDGE_INTEGRATION_CONSTANTS.MOCK_CARD_WIDTH_PX,
    height: BRIDGE_INTEGRATION_CONSTANTS.MOCK_CARD_HEIGHT_PX,
    isHovered,
    tintColor: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_PODS_TINT_HEX,
  });
}

/** 清理测试在 document.documentElement 写入的样式与原生渲染标记。 */
function resetInteractionDom(): void {
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-appearance");
  document.documentElement.removeAttribute("data-wallpaper-tone");
  document.documentElement.removeAttribute("data-reduced-transparency");
  document.documentElement.removeAttribute("data-reduced-motion");
  document.documentElement.removeAttribute("data-render-surface");
}

describe("Pure native desktop interactions", () => {
  afterEach(() => {
    cleanup();
    resetInteractionDom();
  });

  it("renders pure native desktop without debug chrome and reports clear glass HitRegions", async () => {
    const restoreRects = installHitRectSpy();
    const { client, controls } = createInteractionBridge("native");
    try {
      const { container } = render(<App bridgeClient={client} />);
      for (const eyebrow of BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_FIXTURE_EYEBROWS) {
        expect(await screen.findByText(eyebrow)).toBeTruthy();
      }
      expect(document.documentElement.dataset.renderSurface).toBe("native");

      const fullText = container.textContent ?? "";
      for (const forbidden of BRIDGE_INTEGRATION_CONSTANTS.FORBIDDEN_TELEMETRY_SNIPPETS) {
        expect(fullText).not.toContain(forbidden);
      }
      expect(
        screen.queryByRole("button", { name: CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_LOCK }),
      ).toBeNull();
      expect(
        screen.queryByRole("button", { name: CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_UNLOCK }),
      ).toBeNull();

      await waitFor(() => {
        const reported = controls.getLastHitRegions();
        expect(reported.regions).toHaveLength(
          BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_FIXTURE_WIDGET_IDS.length,
        );
        for (const widgetId of BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_FIXTURE_WIDGET_IDS) {
          const match = reported.regions.find((region) => region.id === widgetId);
          expect(match?.cornerRadius).toBe(BRIDGE_INTEGRATION_CONSTANTS.WIDGET_CORNER_RADIUS);
          expect(match?.glassStyle).toBe("clear");
        }
      });
    } finally {
      restoreRects();
      client.dispose();
    }
  });

  it("triggers open_project_editor on project double-click and widget.updateState on note blur", async () => {
    const restoreRects = installHitRectSpy();
    const { client, calls } = createInteractionBridge("native");
    try {
      render(<App bridgeClient={client} />);
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      const projectRowText = within(projectCard).getByText(
        BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_NAME,
      );
      fireEvent.doubleClick(projectRowText);

      await waitFor(() => {
        const invokeCall = calls.find((entry) => entry.method === BRIDGE_METHODS.ACTION_INVOKE);
        expect(invokeCall?.params).toEqual({
          widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
          action: {
            type: "open_project_editor",
            projectPath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
            editorId: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_PREFERRED_IDE,
          },
        });
      });

      const noteArea = screen.getByRole("textbox", {
        name: BRIDGE_INTEGRATION_CONSTANTS.QUICK_NOTE_ARIA_LABEL,
      });
      fireEvent.focus(noteArea);
      fireEvent.change(noteArea, {
        target: { value: BRIDGE_INTEGRATION_CONSTANTS.UPDATED_NOTE_TEXT },
      });
      fireEvent.blur(noteArea);

      await waitFor(() => {
        const stateCall = calls.find(
          (entry) => entry.method === BRIDGE_METHODS.WIDGET_UPDATE_STATE,
        );
        expect(stateCall?.params).toEqual({
          widgetId: BRIDGE_INTEGRATION_CONSTANTS.QUICK_NOTE_WIDGET_ID,
          state: { content: BRIDGE_INTEGRATION_CONSTANTS.UPDATED_NOTE_TEXT },
        });
      });
    } finally {
      restoreRects();
      client.dispose();
    }
  });

  it("opens 188px native context menu with regular glass HitRegion and switches sizes via placement RPC", async () => {
    const restoreRects = installHitRectSpy();
    const { client, controls, calls } = createInteractionBridge("native");
    try {
      render(<App bridgeClient={client} />);
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );

      fireEvent.contextMenu(projectCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });

      const menu = await screen.findByRole("menu", {
        name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL,
      });
      expect(menu.classList.contains("sd-context-menu")).toBe(true);
      expect(menu.getAttribute(LAYOUT_CONSTANTS.CORNER_RADIUS_ATTR)).toBe(
        String(BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_CORNER_RADIUS),
      );
      expect(menu.getAttribute(LAYOUT_CONSTANTS.GLASS_STYLE_ATTR)).toBe("regular");
      expect(within(menu).getByText(CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL)).toBeTruthy();
      expect(within(menu).getByText(CONTEXT_MENU_CONSTANTS.UNLOCK_POSITION_LABEL)).toBeTruthy();
      expect(within(menu).getByText(CONTEXT_MENU_SIZE_LABELS.S)).toBeTruthy();
      expect(within(menu).getByText(CONTEXT_MENU_SIZE_LABELS.M)).toBeTruthy();
      expect(within(menu).getByText(CONTEXT_MENU_SIZE_LABELS.L)).toBeTruthy();
      expect(within(menu).getByText(SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_FINDER)).toBeTruthy();
      expect(within(menu).getByText(CONTEXT_MENU_CONSTANTS.ARCHIVE_LABEL)).toBeTruthy();

      await waitFor(() => {
        const menuHit = controls
          .getLastHitRegions()
          .regions.find((region) => region.id === BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_HIT_ID);
        expect(menuHit?.cornerRadius).toBe(BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_CORNER_RADIUS);
        expect(menuHit?.glassStyle).toBe("regular");
      });

      fireEvent.click(
        within(menu).getByRole("menuitemradio", { name: CONTEXT_MENU_SIZE_LABELS.M }),
      );
      await waitFor(() => {
        const placement = calls.find(
          (entry) => entry.method === BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT,
        );
        expect(placement?.params).toMatchObject({
          widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
          locked: true,
          grid: {
            w: BRIDGE_INTEGRATION_CONSTANTS.MEDIUM_SIZE_GRID_W,
            h: BRIDGE_INTEGRATION_CONSTANTS.MEDIUM_SIZE_GRID_H,
          },
        });
      });

      fireEvent.contextMenu(projectCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      const smallOption = await screen.findByRole("menuitemradio", {
        name: CONTEXT_MENU_SIZE_LABELS.S,
      });
      fireEvent.click(smallOption);
      await waitFor(() => {
        const placements = calls.filter(
          (entry) => entry.method === BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT,
        );
        expect(placements[placements.length - 1]?.params).toMatchObject({
          widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
          locked: true,
          grid: {
            w: BRIDGE_INTEGRATION_CONSTANTS.SMALL_SIZE_GRID_W,
            h: BRIDGE_INTEGRATION_CONSTANTS.SMALL_SIZE_GRID_H,
          },
        });
      });
    } finally {
      restoreRects();
      client.dispose();
    }
  });

  it("enters edit mode with done pill, lock badges, resize handles, unlock toggle, and exits via done or Escape", async () => {
    const restoreRects = installHitRectSpy();
    const { client, calls } = createInteractionBridge("native");
    try {
      const { container } = render(<App bridgeClient={client} />);
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );

      fireEvent.contextMenu(projectCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      fireEvent.click(
        screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL }),
      );

      const donePill = await screen.findByRole("button", {
        name: CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL,
      });
      expect(donePill.textContent).toContain(CANVAS_CONSTANTS.EDIT_DONE_LABEL);
      expect(container.querySelector('[data-edit-mode="true"]')).not.toBeNull();
      expect(container.querySelectorAll(".sd-edit-resize-handle")).toHaveLength(
        BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_INITIAL_UNLOCKED_COUNT,
      );

      const projectShell = container.querySelector<HTMLElement>(
        `[data-widget-id="${BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID}"]`,
      );
      expect(projectShell).not.toBeNull();
      if (projectShell !== null) {
        const unlockBadge = within(projectShell).getByRole("button", {
          name: CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_UNLOCK,
        });
        fireEvent.click(unlockBadge);
      }

      await waitFor(() => {
        expect(container.querySelectorAll(".sd-edit-resize-handle")).toHaveLength(
          BRIDGE_INTEGRATION_CONSTANTS.EXPECTED_UNLOCKED_AFTER_TOGGLE_COUNT,
        );
      });
      expect(
        calls.some(
          (entry) =>
            entry.method === BRIDGE_METHODS.WIDGET_SET_LOCKED &&
            JSON.stringify(entry.params) ===
              JSON.stringify({
                widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
                locked: false,
              }),
        ),
      ).toBe(true);

      fireEvent.click(donePill);
      await waitFor(() => {
        expect(container.querySelector('[data-edit-mode="false"]')).not.toBeNull();
      });
      expect(
        screen.queryByRole("button", { name: CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL }),
      ).toBeNull();

      fireEvent.contextMenu(projectCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      fireEvent.click(
        screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL }),
      );
      await screen.findByRole("button", { name: CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL });
      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => {
        expect(container.querySelector('[data-edit-mode="false"]')).not.toBeNull();
      });
    } finally {
      restoreRects();
      client.dispose();
    }
  });

  it("triggers reveal_in_finder on folder button click and open_in_iterm2 on iTerm2 button click", async () => {
    await withNativeCanvas(async ({ calls }) => {
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      fireEvent.click(
        within(projectCard).getByRole("button", {
          name: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_FOLDER_BTN_ARIA,
        }),
      );
      await waitFor(() =>
        expectActionDispatched(calls, {
          type: "reveal_in_finder",
          filePath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
        }),
      );

      fireEvent.click(
        within(projectCard).getByRole("button", {
          name: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_ITERM_BTN_ARIA,
        }),
      );
      await waitFor(() =>
        expectActionDispatched(calls, {
          type: "open_in_iterm2",
          directoryPath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
        }),
      );
    });
  });

  it("toggles sd-widget-hovered on mouseEnter/mouseLeave and reports unscaled base rect with isHovered and tintColor", async () => {
    await withNativeCanvas(async ({ container, controls }) => {
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      const projectShell = container.querySelector<HTMLElement>(
        `[data-widget-id="${BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID}"]`,
      );
      expect(projectShell).not.toBeNull();
      if (projectShell === null) {
        return;
      }

      const hoverClass = BRIDGE_INTEGRATION_CONSTANTS.HOVERED_CARD_CLASS;
      expect(projectCard.classList.contains(hoverClass)).toBe(false);
      fireEvent.mouseEnter(projectShell);
      expect(projectCard.classList.contains(hoverClass)).toBe(true);
      expect(projectShell.getAttribute(LAYOUT_CONSTANTS.HOVERED_ATTR)).toBe("true");
      await waitFor(() => expectProjectHitState(controls, true));

      fireEvent.mouseLeave(projectShell);
      expect(projectCard.classList.contains(hoverClass)).toBe(false);
      expect(projectShell.getAttribute(LAYOUT_CONSTANTS.HOVERED_ATTR)).toBe("false");
      await waitFor(() => expectProjectHitState(controls, false));
    });
  });
});

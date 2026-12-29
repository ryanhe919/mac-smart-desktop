// 验证历史收纳抽屉三入口、热区元数据、恢复删除错态、Escape 分层关闭与项目端口/空态展示。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  BridgeRpcError,
  type MockBridgeControls,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { DRAWER_CONSTANTS } from "@features/drawer/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { BRIDGE_INTEGRATION_CONSTANTS } from "./constants";

/** 记录测试期间通过 Bridge 客户端发出的 RPC 调用。 */
interface RecordedRpc {
  method: BridgeMethodName;
  params: unknown;
}

/** 测试 Bridge 包装选项配置。 */
interface DrawerBridgeOptions {
  initialSnapshot?: StateSnapshot;
  failRestoreWithNoSpace?: boolean;
}

/** 构造热区 DOM 尺寸桩返回的固定非零矩形。 */
function makeHitRect(width: number, height: number): DOMRect {
  return {
    x: BRIDGE_INTEGRATION_CONSTANTS.MOCK_CARD_LEFT_PX,
    y: BRIDGE_INTEGRATION_CONSTANTS.MOCK_CARD_TOP_PX,
    left: BRIDGE_INTEGRATION_CONSTANTS.MOCK_CARD_LEFT_PX,
    top: BRIDGE_INTEGRATION_CONSTANTS.MOCK_CARD_TOP_PX,
    width,
    height,
    right: BRIDGE_INTEGRATION_CONSTANTS.MOCK_CARD_LEFT_PX + width,
    bottom: BRIDGE_INTEGRATION_CONSTANTS.MOCK_CARD_TOP_PX + height,
    toJSON: () => ({}),
  };
}

/** 安装热区元素的边界尺寸桩以在 jsdom 中采集完整 HitRegion 列表。 */
function installHitRectStub(): () => void {
  const spy = vi.spyOn(HTMLElement.prototype, "getBoundingClientRect").mockImplementation(function (
    this: HTMLElement,
  ) {
    return this.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR) ===
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE
      ? makeHitRect(
          BRIDGE_INTEGRATION_CONSTANTS.MOCK_CARD_WIDTH_PX,
          BRIDGE_INTEGRATION_CONSTANTS.MOCK_CARD_HEIGHT_PX,
        )
      : makeHitRect(0, 0);
  });
  return () => spy.mockRestore();
}

/** 创建支持自定义初始快照、拦截恢复返回无空位错误并记录 RPC 的原生模式测试 Bridge。 */
function createDrawerTestBridge(options: DrawerBridgeOptions = {}): {
  client: BridgeClient;
  controls: MockBridgeControls;
  calls: RecordedRpc[];
} {
  const inner = createMockBridge(options.initialSnapshot);
  const controls = inner.mockControls;
  if (controls === undefined) {
    throw new Error("Expected mockControls on createMockBridge()");
  }
  const calls: RecordedRpc[] = [];
  const client: BridgeClient = {
    mode: "native",
    request: <M extends BridgeMethodName>(method: M, params: BridgeMethodMap[M]["params"]) => {
      calls.push({ method, params });
      if (options.failRestoreWithNoSpace && method === BRIDGE_METHODS.WIDGET_RESTORE) {
        return Promise.reject(
          new BridgeRpcError(
            "LAYOUT_NO_SPACE",
            BRIDGE_INTEGRATION_CONSTANTS.LAYOUT_NO_SPACE_ERROR_MSG,
          ),
        );
      }
      return inner.request(method, params);
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return { client, controls, calls };
}

/** 构造清空全部项目、端口、简报与收件信号的初始快照以验证四大组件优雅空态。 */
function makeEmptySignalsSnapshot(): StateSnapshot {
  const snapshot = structuredClone(desktopSnapshotFixture) as StateSnapshot;
  snapshot.signals["projects.recent"].items = [];
  snapshot.signals["ports.listening"].items = [];
  snapshot.signals["context.brief"] = {
    summary: "",
    workstreams: [],
    sourceMode: "rule",
    generatedAt: snapshot.generatedAt,
  };
  snapshot.signals["inbox.recent"].items = [];
  return snapshot;
}

/** 重置文档根属性与窗口测试控制对象防止用例串味。 */
function resetTestDom(): void {
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-render-surface");
}

/** 在挂载热区尺寸桩的原生模式测试上下文中运行断言并自动清理。 */
async function withDrawerCanvas(
  options: DrawerBridgeOptions,
  run: (ctx: {
    container: HTMLElement;
    controls: MockBridgeControls;
    calls: RecordedRpc[];
  }) => Promise<void>,
): Promise<void> {
  const restoreRects = installHitRectStub();
  const { client, controls, calls } = createDrawerTestBridge(options);
  try {
    const { container } = render(<App bridgeClient={client} />);
    await run({ container, controls, calls });
  } finally {
    restoreRects();
    client.dispose();
  }
}

/** 通过右键点击项目舱卡片打开上下文菜单。 */
async function openProjectContextMenu(): Promise<HTMLElement> {
  const card = await screen.findByLabelText(BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL);
  fireEvent.contextMenu(card, {
    clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
    clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
  });
  return screen.findByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });
}

/** 通过右键菜单的查看历史收纳入口打开历史抽屉并返回对话框节点。 */
async function openDrawerViaContextMenu(
  entryText = BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_VIEW_DRAWER_TEXT,
): Promise<HTMLElement> {
  const menu = await openProjectContextMenu();
  fireEvent.click(within(menu).getByRole("menuitem", { name: entryText }));
  return screen.findByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL });
}

/** 校验历史抽屉外层无变换定位壳体 DOM 属性及上报至原生层的 regular 22px 热区元数据。 */
async function expectDrawerHitRegion(
  drawer: HTMLElement,
  controls: MockBridgeControls,
): Promise<void> {
  const hitShell = drawer.closest(LAYOUT_CONSTANTS.HIT_REGION_SELECTOR);
  expect(hitShell).not.toBeNull();
  expect(hitShell?.classList.contains(BRIDGE_INTEGRATION_CONSTANTS.OVERLAY_HIT_SHELL_CLASS)).toBe(
    true,
  );
  expect(drawer.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR)).toBeNull();
  expect(hitShell?.getAttribute(LAYOUT_CONSTANTS.HIT_ID_ATTR)).toBe(
    BRIDGE_INTEGRATION_CONSTANTS.DRAWER_HIT_ID,
  );
  expect(hitShell?.getAttribute(LAYOUT_CONSTANTS.CORNER_RADIUS_ATTR)).toBe(
    String(BRIDGE_INTEGRATION_CONSTANTS.DRAWER_CORNER_RADIUS),
  );
  expect(hitShell?.getAttribute(LAYOUT_CONSTANTS.GLASS_STYLE_ATTR)).toBe("regular");
  await waitFor(() => {
    const hit = controls
      .getLastHitRegions()
      .regions.find((region) => region.id === BRIDGE_INTEGRATION_CONSTANTS.DRAWER_HIT_ID);
    expect(hit).toMatchObject({
      id: BRIDGE_INTEGRATION_CONSTANTS.DRAWER_HIT_ID,
      cornerRadius: BRIDGE_INTEGRATION_CONSTANTS.DRAWER_CORNER_RADIUS,
      glassStyle: "regular",
    });
  });
}

/** 断言画布中指定小组件外壳上的 data-locked 属性值。 */
function expectWidgetLockedAttr(
  container: HTMLElement,
  widgetId: string,
  expected: "true" | "false",
): void {
  const shell = container.querySelector(`[data-widget-id="${widgetId}"]`);
  expect(shell?.getAttribute("data-locked")).toBe(expected);
}

describe("HistoryDrawer lifecycle, Escape layering, and Schema widget actions", () => {
  afterEach(() => {
    cleanup();
    resetTestDom();
  });

  it("opens HistoryDrawer from edit pill, HUD bar, and context menu with regular 22px HitRegion", async () => {
    await withDrawerCanvas({}, async ({ controls }) => {
      const editMenu = await openProjectContextMenu();
      fireEvent.click(
        within(editMenu).getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL }),
      );
      fireEvent.click(
        await screen.findByRole("button", { name: CANVAS_CONSTANTS.EDIT_DRAWER_ARIA_LABEL }),
      );
      const editDrawer = await screen.findByRole("dialog", {
        name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL,
      });
      await expectDrawerHitRegion(editDrawer, controls);
      fireEvent.click(
        within(editDrawer).getByRole("button", { name: DRAWER_CONSTANTS.CLOSE_ARIA_LABEL }),
      );
      fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL }));

      act(() => controls.setWindowMode("hud"));
      fireEvent.click(
        await screen.findByRole("button", { name: CANVAS_CONSTANTS.HUD_DRAWER_ARIA_LABEL }),
      );
      const hudDrawer = await screen.findByRole("dialog", {
        name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL,
      });
      fireEvent.click(
        within(hudDrawer).getByRole("button", { name: DRAWER_CONSTANTS.CLOSE_ARIA_LABEL }),
      );

      act(() => controls.setWindowMode("desktop"));
      expect(await openDrawerViaContextMenu()).toBeTruthy();
    });
  });

  it("restores unlocked, restores locked, and deletes archived widgets down to empty state", async () => {
    await withDrawerCanvas({}, async ({ container, calls }) => {
      const drawer = await openDrawerViaContextMenu();
      fireEvent.click(
        within(drawer).getByRole("button", {
          name: `${DRAWER_CONSTANTS.RESTORE_ARIA_PREFIX}${BRIDGE_INTEGRATION_CONSTANTS.ARCHIVED_BLOCKS_WIDGET_TITLE}`,
        }),
      );
      await waitFor(() => {
        expect(calls).toContainEqual({
          method: BRIDGE_METHODS.WIDGET_RESTORE,
          params: {
            widgetId: BRIDGE_INTEGRATION_CONSTANTS.ARCHIVED_BLOCKS_WIDGET_ID,
            locked: false,
          },
        });
      });
      expectWidgetLockedAttr(
        container,
        BRIDGE_INTEGRATION_CONSTANTS.ARCHIVED_BLOCKS_WIDGET_ID,
        "false",
      );

      fireEvent.click(
        within(drawer).getByRole("button", {
          name: `${DRAWER_CONSTANTS.RESTORE_LOCKED_ARIA_PREFIX}${BRIDGE_INTEGRATION_CONSTANTS.ARCHIVED_SANDBOX_WIDGET_TITLE}`,
        }),
      );
      await waitFor(() => {
        expect(calls).toContainEqual({
          method: BRIDGE_METHODS.WIDGET_RESTORE,
          params: {
            widgetId: BRIDGE_INTEGRATION_CONSTANTS.ARCHIVED_SANDBOX_WIDGET_ID,
            locked: true,
          },
        });
      });
      expectWidgetLockedAttr(
        container,
        BRIDGE_INTEGRATION_CONSTANTS.ARCHIVED_SANDBOX_WIDGET_ID,
        "true",
      );
      expect(within(drawer).getByText(DRAWER_CONSTANTS.EMPTY_TITLE)).toBeTruthy();

      fireEvent.click(
        within(drawer).getByRole("button", { name: DRAWER_CONSTANTS.CLOSE_ARIA_LABEL }),
      );
      const archiveMenu = await openProjectContextMenu();
      fireEvent.click(
        within(archiveMenu).getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.ARCHIVE_LABEL }),
      );
      await waitFor(() => {
        expect(
          container.querySelector(
            `[data-widget-id="${BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID}"]`,
          ),
        ).toBeNull();
      });

      const portsCard = screen.getByLabelText(BRIDGE_INTEGRATION_CONSTANTS.TEST_WIDGET_ARIA_LABEL);
      fireEvent.contextMenu(portsCard, { clientX: 200, clientY: 200 });
      fireEvent.click(
        within(await screen.findByRole("menu")).getByRole("menuitem", {
          name: `${CONTEXT_MENU_CONSTANTS.VIEW_DRAWER_LABEL_PREFIX} (1)`,
        }),
      );
      const reopened = await screen.findByRole("dialog", {
        name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL,
      });
      fireEvent.click(
        within(reopened).getByRole("button", {
          name: `${DRAWER_CONSTANTS.DELETE_ARIA_PREFIX}${BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL}`,
        }),
      );
      await waitFor(() => {
        expect(calls).toContainEqual({
          method: BRIDGE_METHODS.WIDGET_DELETE,
          params: { widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID },
        });
      });
      expect(within(reopened).getByText(DRAWER_CONSTANTS.EMPTY_TITLE)).toBeTruthy();
    });
  });

  it("displays alert message inside HistoryDrawer when restore fails with LAYOUT_NO_SPACE", async () => {
    await withDrawerCanvas({ failRestoreWithNoSpace: true }, async () => {
      const drawer = await openDrawerViaContextMenu();
      fireEvent.click(
        within(drawer).getByRole("button", {
          name: `${DRAWER_CONSTANTS.RESTORE_LOCKED_ARIA_PREFIX}${BRIDGE_INTEGRATION_CONSTANTS.ARCHIVED_BLOCKS_WIDGET_TITLE}`,
        }),
      );
      const alert = await within(drawer).findByRole("alert");
      expect(alert.textContent).toBe(BRIDGE_INTEGRATION_CONSTANTS.LAYOUT_NO_SPACE_ERROR_MSG);
    });
  });

  it("closes overlays strictly in Escape priority order: context menu, drawer, edit mode, then HUD", async () => {
    await withDrawerCanvas({}, async ({ container, controls, calls }) => {
      const editMenu = await openProjectContextMenu();
      fireEvent.click(
        within(editMenu).getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL }),
      );
      fireEvent.click(
        await screen.findByRole("button", { name: CANVAS_CONSTANTS.EDIT_DRAWER_ARIA_LABEL }),
      );
      await openProjectContextMenu();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => expect(screen.queryByRole("menu")).toBeNull());
      expect(screen.queryByRole("dialog")).not.toBeNull();
      expect(container.querySelector('[data-edit-mode="true"]')).not.toBeNull();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
      expect(container.querySelector('[data-edit-mode="true"]')).not.toBeNull();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => {
        expect(container.querySelector('[data-edit-mode="false"]')).not.toBeNull();
      });

      act(() => controls.setWindowMode("hud"));
      fireEvent.click(
        await screen.findByRole("button", { name: CANVAS_CONSTANTS.HUD_DRAWER_ARIA_LABEL }),
      );
      expect(await screen.findByRole("dialog")).toBeTruthy();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
      expect(container.querySelector('[data-window-mode="hud"]')).not.toBeNull();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      await waitFor(() => {
        expect(calls.some((item) => item.method === BRIDGE_METHODS.CANVAS_DISMISS_HUD)).toBe(true);
      });
    });
  });

  it("dispatches open_in_chrome from project port badge and open_project_editor from context menu", async () => {
    await withDrawerCanvas({}, async ({ calls }) => {
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      fireEvent.click(
        within(projectCard).getByRole("button", {
          name: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_PORT_ARIA,
        }),
      );
      await waitFor(() => {
        expect(calls).toContainEqual({
          method: BRIDGE_METHODS.ACTION_INVOKE,
          params: {
            widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
            action: {
              type: "open_in_chrome",
              url: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_PORT_URL,
            },
          },
        });
      });

      const menu = await openProjectContextMenu();
      fireEvent.click(
        within(menu).getByRole("menuitem", { name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR }),
      );
      await waitFor(() => {
        expect(calls).toContainEqual({
          method: BRIDGE_METHODS.ACTION_INVOKE,
          params: {
            widgetId: BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
            action: {
              type: "open_project_editor",
              projectPath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
              editorId: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_PREFERRED_IDE,
            },
          },
        });
      });
    });
  });

  it("renders graceful empty states across all four built-in schema widgets when signals are empty", async () => {
    await withDrawerCanvas({ initialSnapshot: makeEmptySignalsSnapshot() }, async () => {
      for (const expectedText of BRIDGE_INTEGRATION_CONSTANTS.EMPTY_STATE_TEXT_EXPECTATIONS) {
        expect(await screen.findByText(expectedText)).toBeTruthy();
      }
    });
  });
});

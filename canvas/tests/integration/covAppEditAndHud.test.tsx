// 覆盖 App 根组件的 HUD 交互、右键菜单全动作转发、编辑模式美化与历史收纳抽屉全流程测试。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS, CONTEXT_MENU_SIZE_LABELS } from "@features/context-menu/constants";
import { DRAWER_CONSTANTS } from "@features/drawer/constants";
import { STYLE_STUDIO_CONSTANTS } from "@features/style-studio/constants";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import { SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";

/** 构造以 HUD 态初始化并记录全部 RPC 调用的原生桥接测试客户端。 */
function createHudRecordingBridge() {
  const inner = createMockBridge();
  const calls: Array<{ method: BridgeMethodName; params: unknown }> = [];
  const client: BridgeClient = {
    mode: "native",
    request: async <M extends BridgeMethodName>(
      method: M,
      params: BridgeMethodMap[M]["params"],
    ) => {
      calls.push({ method, params });
      const result = await inner.request(method, params);
      if (method === BRIDGE_METHODS.CANVAS_READY) {
        const snap = result as BridgeMethodMap[typeof BRIDGE_METHODS.CANVAS_READY]["result"];
        return { ...snap, windowMode: "hud" } as BridgeMethodMap[M]["result"];
      }
      return result;
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return { client, calls };
}

/** 打开目标小组件表面的右键菜单并等待菜单挂载。 */
async function openCardMenu(surface: HTMLElement | null): Promise<void> {
  expect(surface).not.toBeNull();
  if (surface !== null) {
    fireEvent.contextMenu(surface, { clientX: 140, clientY: 140 });
  }
  await waitFor(() => {
    expect(screen.getByRole("menu")).toBeTruthy();
  });
}

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("App HUD 控条、右键菜单动作、编辑态美化与历史收纳抽屉全链路测试", () => {
  it("覆盖 HUD 抽屉与返回、右键微调/导出/锁定/改尺寸/样式/收纳/刷新及编辑态完整闭环", async () => {
    const { client, calls } = createHudRecordingBridge();

    render(<App bridgeClient={client} />);
    await waitFor(() => {
      expect(
        screen.getByRole("button", { name: CANVAS_CONSTANTS.HUD_BACKDROP_ARIA_LABEL }),
      ).toBeTruthy();
    });

    fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.HUD_DRAWER_ARIA_LABEL }));
    await waitFor(() => {
      expect(screen.getByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL })).toBeTruthy();
    });
    const hudDrawerClose = screen.getAllByRole("button", {
      name: DRAWER_CONSTANTS.CLOSE_ARIA_LABEL,
    })[0];
    if (hudDrawerClose !== undefined) {
      fireEvent.click(hudDrawerClose);
    }

    fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.HUD_DISMISS_LABEL }));
    fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.HUD_BACKDROP_ARIA_LABEL }));
    await waitFor(() => {
      expect(
        calls.filter((c) => c.method === BRIDGE_METHODS.CANVAS_DISMISS_HUD).length,
      ).toBeGreaterThanOrEqual(2);
    });

    const firstSurface = document.querySelector<HTMLElement>("[data-widget-id] .sd-glass-card");
    await openCardMenu(firstSurface);
    fireEvent.click(
      screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.TWEAK_PROMPT_LABEL }),
    );

    await openCardMenu(firstSurface);
    fireEvent.click(
      screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EXPORT_WIDGET_LABEL }),
    );

    await openCardMenu(firstSurface);
    const lockItem =
      screen.queryByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.UNLOCK_POSITION_LABEL }) ??
      screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.LOCK_POSITION_LABEL });
    fireEvent.click(lockItem);
    await waitFor(() => {
      expect(calls.some((c) => c.method === BRIDGE_METHODS.WIDGET_SET_LOCKED)).toBe(true);
    });

    await openCardMenu(firstSurface);
    fireEvent.click(screen.getByRole("menuitemradio", { name: CONTEXT_MENU_SIZE_LABELS.S }));
    await waitFor(() => {
      expect(calls.some((c) => c.method === BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT)).toBe(true);
    });

    await openCardMenu(firstSurface);
    fireEvent.click(
      screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.APPEARANCE_STUDIO_LABEL }),
    );
    await waitFor(() => {
      expect(
        screen.getByRole("dialog", { name: STYLE_STUDIO_CONSTANTS.PANEL_ARIA_LABEL }),
      ).toBeTruthy();
    });
    fireEvent.click(screen.getByRole("button", { name: STYLE_STUDIO_CONSTANTS.DONE_BUTTON_LABEL }));

    await openCardMenu(firstSurface);
    fireEvent.click(screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.ARCHIVE_LABEL }));
    await waitFor(() => {
      expect(calls.some((c) => c.method === BRIDGE_METHODS.WIDGET_ARCHIVE)).toBe(true);
    });

    const briefCard = document.querySelector<HTMLElement>(
      '[data-widget-id="w-context-brief"] .sd-glass-card',
    );
    if (briefCard !== null) {
      await openCardMenu(briefCard);
      const refreshItem = screen.queryByRole("menuitem", {
        name: SCHEMA_WIDGET_CONSTANTS.MENU_REFRESH_BRIEF,
      });
      if (refreshItem !== null) {
        fireEvent.click(refreshItem);
        await waitFor(() => {
          expect(calls.some((c) => c.method === BRIDGE_METHODS.SIGNAL_REFRESH)).toBe(true);
        });
      }
    }

    const secondSurface = document.querySelector<HTMLElement>("[data-widget-id] .sd-glass-card");
    await openCardMenu(secondSurface);
    fireEvent.click(screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.ARCHIVE_LABEL }));
    await waitFor(() => {
      expect(
        calls.filter((c) => c.method === BRIDGE_METHODS.WIDGET_ARCHIVE).length,
      ).toBeGreaterThanOrEqual(2);
    });

    const thirdSurface = document.querySelector<HTMLElement>("[data-widget-id] .sd-glass-card");
    await openCardMenu(thirdSurface);
    const viewDrawerItem = screen.queryByRole("menuitem", {
      name: new RegExp(CONTEXT_MENU_CONSTANTS.VIEW_DRAWER_LABEL_PREFIX),
    });
    if (viewDrawerItem !== null) {
      fireEvent.click(viewDrawerItem);
      await waitFor(() => {
        expect(
          screen.getByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL }),
        ).toBeTruthy();
      });
      const closeBtn = screen.getAllByRole("button", {
        name: DRAWER_CONSTANTS.CLOSE_ARIA_LABEL,
      })[0];
      if (closeBtn !== undefined) {
        fireEvent.click(closeBtn);
      }
    }

    await openCardMenu(thirdSurface);
    fireEvent.click(
      screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL }),
    );
    await waitFor(() => {
      expect(document.querySelector('[data-edit-mode="true"]')).not.toBeNull();
    });

    const editStyleBtn = screen.queryAllByRole("button", {
      name: new RegExp(WIDGET_CORE_CONSTANTS.STYLE_BUTTON_ARIA_PREFIX),
    })[0];
    if (editStyleBtn !== undefined) {
      fireEvent.click(editStyleBtn);
      await waitFor(() => {
        expect(
          screen.getByRole("dialog", { name: STYLE_STUDIO_CONSTANTS.PANEL_ARIA_LABEL }),
        ).toBeTruthy();
      });
      fireEvent.click(
        screen.getByRole("button", { name: STYLE_STUDIO_CONSTANTS.DONE_BUTTON_LABEL }),
      );
    }

    fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.EDIT_DRAWER_ARIA_LABEL }));
    await waitFor(() => {
      expect(screen.getByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL })).toBeTruthy();
    });

    const restoreBtn = screen.queryAllByRole("button", {
      name: new RegExp(DRAWER_CONSTANTS.RESTORE_ARIA_PREFIX),
    })[0];
    if (restoreBtn !== undefined) {
      fireEvent.click(restoreBtn);
      await waitFor(() => {
        expect(calls.some((c) => c.method === BRIDGE_METHODS.WIDGET_RESTORE)).toBe(true);
      });
    }

    const deleteBtn = screen.queryAllByRole("button", {
      name: new RegExp(DRAWER_CONSTANTS.DELETE_ARIA_PREFIX),
    })[0];
    if (deleteBtn !== undefined) {
      fireEvent.click(deleteBtn);
      await waitFor(() => {
        expect(calls.some((c) => c.method === BRIDGE_METHODS.WIDGET_DELETE)).toBe(true);
      });
    }

    const closeDrawerBtn = screen.getAllByRole("button", {
      name: DRAWER_CONSTANTS.CLOSE_ARIA_LABEL,
    })[0];
    if (closeDrawerBtn !== undefined) {
      fireEvent.click(closeDrawerBtn);
    }

    fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.EDIT_BEAUTIFY_LABEL }));
    await waitFor(() => {
      expect(calls.some((c) => c.method === BRIDGE_METHODS.WIDGET_SUBMIT_PROMPT)).toBe(true);
    });

    fireEvent.click(screen.getByRole("button", { name: CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL }));
    await waitFor(() => {
      expect(document.querySelector('[data-edit-mode="false"]')).not.toBeNull();
    });
  });
});

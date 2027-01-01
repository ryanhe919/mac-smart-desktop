// 验证右键菜单展示小/中/大/超大四档、context_brief 展示中/大/超大、XL 6×4 切换与激活回显。
import type { GridRect } from "@bridge/types";
import { CONTEXT_MENU_SIZE_LABELS } from "@features/context-menu/constants";
import { cleanup, fireEvent, screen, within } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { cloneFixtureSnapshot } from "./bentoTestSupport";
import { LARGE_MENU_INTEGRATION_CONSTANTS as LMC } from "./largeWidgetContextMenuConstants";
import { flushMicrotasks, resetMotionDom, withMotionApp } from "./motionTestSupport";

afterEach(() => {
  cleanup();
  resetMotionDom();
});

/** 右键打开指定小组件的上下文菜单并返回菜单容器元素。 */
function openWidgetContextMenu(container: HTMLElement, widgetId: string): HTMLElement {
  const card = container.querySelector<HTMLElement>(
    `[data-widget-id="${widgetId}"] .sd-glass-card`,
  );
  if (card === null) {
    throw new Error(`Widget card ${widgetId} not found`);
  }
  fireEvent.contextMenu(card, {
    clientX: LMC.MENU_ANCHOR_X,
    clientY: LMC.MENU_ANCHOR_Y,
  });
  return screen.getByRole("menu");
}

/** 从组件宿主 DOM 内联网格样式解析出零基坐标与跨度。 */
function readWidgetDomGrid(container: HTMLElement, widgetId: string): GridRect {
  const el = container.querySelector<HTMLElement>(`[data-widget-id="${widgetId}"]`);
  if (el === null) {
    throw new Error(`Widget host ${widgetId} not found`);
  }
  const col = LMC.GRID_TRACK_PATTERN.exec(el.style.gridColumn.trim());
  const row = LMC.GRID_TRACK_PATTERN.exec(el.style.gridRow.trim());
  if (col === null || row === null) {
    throw new Error(`Invalid grid track styles for ${widgetId}`);
  }
  return {
    x: Number(col[1]) - 1,
    y: Number(row[1]) - 1,
    w: Number(col[2]),
    h: Number(row[2]),
  };
}

describe("Context menu XL size tier display, switching, and active echo", () => {
  it("shows 小/中/大/超大 for standard widgets, switches to 6x4 XL, and echoes XL active state on reopen", async () => {
    const seeded = cloneFixtureSnapshot();
    seeded.widgets = seeded.widgets.map((item) => ({ ...item, locked: false }));
    await withMotionApp({ snapshot: seeded }, async ({ container }) => {
      const menu = openWidgetContextMenu(container, LMC.PROJECT_WIDGET_ID);
      const sizeLabels = within(menu)
        .getAllByRole("menuitemradio")
        .map((item) => item.textContent?.trim());
      expect(sizeLabels).toEqual([
        CONTEXT_MENU_SIZE_LABELS.S,
        CONTEXT_MENU_SIZE_LABELS.M,
        CONTEXT_MENU_SIZE_LABELS.L,
        CONTEXT_MENU_SIZE_LABELS.XL,
      ]);

      fireEvent.click(
        within(menu).getByRole("menuitemradio", { name: CONTEXT_MENU_SIZE_LABELS.XL }),
      );
      await flushMicrotasks();

      const updatedGrid = readWidgetDomGrid(container, LMC.PROJECT_WIDGET_ID);
      expect(updatedGrid.w).toBe(LMC.XL_GRID_W);
      expect(updatedGrid.h).toBe(LMC.XL_GRID_H);

      const reopened = openWidgetContextMenu(container, LMC.PROJECT_WIDGET_ID);
      expect(
        within(reopened)
          .getByRole("menuitemradio", { name: CONTEXT_MENU_SIZE_LABELS.XL })
          .getAttribute(LMC.ARIA_CHECKED_ATTR),
      ).toBe(LMC.ARIA_CHECKED_TRUE);
      expect(
        within(reopened)
          .getByRole("menuitemradio", { name: CONTEXT_MENU_SIZE_LABELS.L })
          .getAttribute(LMC.ARIA_CHECKED_ATTR),
      ).toBe(LMC.ARIA_CHECKED_FALSE);
    });
  });

  it("shows only 中/大/超大 for context_brief widget, switches to 6x4 XL, and echoes XL checked state", async () => {
    const seeded = cloneFixtureSnapshot();
    seeded.widgets = seeded.widgets.map((item) => ({ ...item, locked: false }));
    await withMotionApp({ snapshot: seeded }, async ({ container }) => {
      const menu = openWidgetContextMenu(container, LMC.CONTEXT_BRIEF_WIDGET_ID);
      const sizeLabels = within(menu)
        .getAllByRole("menuitemradio")
        .map((item) => item.textContent?.trim());
      expect(sizeLabels).toEqual([
        CONTEXT_MENU_SIZE_LABELS.M,
        CONTEXT_MENU_SIZE_LABELS.L,
        CONTEXT_MENU_SIZE_LABELS.XL,
      ]);
      expect(
        within(menu).queryByRole("menuitemradio", { name: CONTEXT_MENU_SIZE_LABELS.S }),
      ).toBeNull();

      fireEvent.click(
        within(menu).getByRole("menuitemradio", { name: CONTEXT_MENU_SIZE_LABELS.XL }),
      );
      await flushMicrotasks();

      const updatedGrid = readWidgetDomGrid(container, LMC.CONTEXT_BRIEF_WIDGET_ID);
      expect(updatedGrid.w).toBe(LMC.XL_GRID_W);
      expect(updatedGrid.h).toBe(LMC.XL_GRID_H);

      const reopened = openWidgetContextMenu(container, LMC.CONTEXT_BRIEF_WIDGET_ID);
      expect(
        within(reopened)
          .getByRole("menuitemradio", { name: CONTEXT_MENU_SIZE_LABELS.XL })
          .getAttribute(LMC.ARIA_CHECKED_ATTR),
      ).toBe(LMC.ARIA_CHECKED_TRUE);
    });
  });
});

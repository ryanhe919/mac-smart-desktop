// 验证画布右键切尺寸保留锁定态、碰撞未锁定邻居局部轻推、他轨组件不动与整桌零重叠。
import type { GridRect } from "@bridge/types";
import { CONTEXT_MENU_SIZE_LABELS } from "@features/context-menu/constants";
import { doGridRectsOverlap } from "@layout/gridGeometry";
import { cleanup, fireEvent, screen, within } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { cloneFixtureSnapshot } from "./bentoTestSupport";
import { flushMicrotasks, resetMotionDom, withMotionApp } from "./motionTestSupport";
import { REFLOW_INTEGRATION_CONSTANTS as RC } from "./reflowConstants";

afterEach(() => {
  cleanup();
  resetMotionDom();
});

/** 右键打开指定小组件上下文菜单并点击目标尺寸档位选项。 */
function selectSizePreset(container: HTMLElement, widgetId: string, sizeLabel: string): void {
  const card = container.querySelector<HTMLElement>(
    `[data-widget-id="${widgetId}"] .sd-glass-card`,
  );
  if (card === null) {
    throw new Error(`Widget card ${widgetId} not found`);
  }
  fireEvent.contextMenu(card, {
    clientX: RC.CONTEXT_MENU_CLIENT_X,
    clientY: RC.CONTEXT_MENU_CLIENT_Y,
  });
  const menu = screen.getByRole("menu");
  fireEvent.click(within(menu).getByRole("menuitemradio", { name: sizeLabel }));
}

/** 从小组件宿主 DOM 内联网格样式解析出零基网格矩形坐标。 */
function readDomGridRect(container: HTMLElement, widgetId: string): GridRect {
  const el = container.querySelector<HTMLElement>(`[data-widget-id="${widgetId}"]`);
  if (el === null) {
    throw new Error(`Widget ${widgetId} not found in DOM`);
  }
  const colMatch = RC.GRID_TRACK_PATTERN.exec(el.style.gridColumn.trim());
  const rowMatch = RC.GRID_TRACK_PATTERN.exec(el.style.gridRow.trim());
  if (colMatch === null || rowMatch === null) {
    throw new Error(`Invalid grid styles for ${widgetId}`);
  }
  return {
    x: Number(colMatch[1]) - 1,
    y: Number(rowMatch[1]) - 1,
    w: Number(colMatch[2]),
    h: Number(rowMatch[2]),
  };
}

/** 断言画布上全部活跃小组件对应的网格矩形两两零重叠。 */
function expectZeroGridOverlap(container: HTMLElement): void {
  const nodes = Array.from(container.querySelectorAll<HTMLElement>("[data-widget-id]"));
  const rects = nodes.map((node) => readDomGridRect(container, node.dataset.widgetId ?? ""));
  for (let i = 0; i < rects.length; i += 1) {
    for (let j = i + 1; j < rects.length; j += 1) {
      const a = rects[i];
      const b = rects[j];
      if (a !== undefined && b !== undefined) {
        expect(doGridRectsOverlap(a, b)).toBe(false);
      }
    }
  }
}

describe("Canvas local reflow and lock-state preservation on size preset change", () => {
  it("preserves unlocked state, nudges colliding unlocked neighbors on right rail, keeps left rail stationary, and prevents overlaps", async () => {
    const seeded = cloneFixtureSnapshot();
    seeded.widgets = seeded.widgets.map((item) =>
      item.id === RC.QUICK_NOTE_ID ? { ...item, locked: false } : item,
    );
    await withMotionApp({ snapshot: seeded }, async ({ container }) => {
      const leftPodsBefore = readDomGridRect(container, RC.PROJECT_PODS_ID);
      const leftBriefBefore = readDomGridRect(container, RC.CONTEXT_BRIEF_ID);
      const inboxBefore = readDomGridRect(container, RC.INBOX_DOCK_ID);
      const noteBefore = readDomGridRect(container, RC.QUICK_NOTE_ID);

      selectSizePreset(container, RC.DEV_PORTS_ID, CONTEXT_MENU_SIZE_LABELS.L);
      await flushMicrotasks();

      const portsEl = container.querySelector<HTMLElement>(`[data-widget-id="${RC.DEV_PORTS_ID}"]`);
      const portsAfter = readDomGridRect(container, RC.DEV_PORTS_ID);
      const inboxAfter = readDomGridRect(container, RC.INBOX_DOCK_ID);
      const noteAfter = readDomGridRect(container, RC.QUICK_NOTE_ID);
      const leftPodsAfter = readDomGridRect(container, RC.PROJECT_PODS_ID);
      const leftBriefAfter = readDomGridRect(container, RC.CONTEXT_BRIEF_ID);

      expect(portsEl?.getAttribute("data-locked")).toBe(RC.EXPECTED_UNLOCKED_ATTR);
      expect(portsAfter.x).toBe(RC.RIGHT_RAIL_START_COL);
      expect(portsAfter.h).toBe(RC.LARGE_GRID_ROW_SPAN);
      expect(inboxAfter.y).toBeGreaterThan(inboxBefore.y);
      expect(noteAfter.y).toBeGreaterThan(noteBefore.y);
      expect(leftPodsAfter).toEqual(leftPodsBefore);
      expect(leftBriefAfter).toEqual(leftBriefBefore);
      expectZeroGridOverlap(container);
    });
  });

  it("keeps locked neighbor anchored and places resized widget on same right rail without center teleport", async () => {
    const seeded = cloneFixtureSnapshot();
    await withMotionApp({ snapshot: seeded }, async ({ container }) => {
      const lockedNoteBefore = readDomGridRect(container, RC.QUICK_NOTE_ID);
      const leftPodsBefore = readDomGridRect(container, RC.PROJECT_PODS_ID);

      selectSizePreset(container, RC.DEV_PORTS_ID, CONTEXT_MENU_SIZE_LABELS.L);
      await flushMicrotasks();

      const portsEl = container.querySelector<HTMLElement>(`[data-widget-id="${RC.DEV_PORTS_ID}"]`);
      const noteEl = container.querySelector<HTMLElement>(`[data-widget-id="${RC.QUICK_NOTE_ID}"]`);
      const portsAfter = readDomGridRect(container, RC.DEV_PORTS_ID);
      const lockedNoteAfter = readDomGridRect(container, RC.QUICK_NOTE_ID);
      const leftPodsAfter = readDomGridRect(container, RC.PROJECT_PODS_ID);

      expect(portsEl?.getAttribute("data-locked")).toBe(RC.EXPECTED_UNLOCKED_ATTR);
      expect(noteEl?.getAttribute("data-locked")).toBe(RC.EXPECTED_LOCKED_ATTR);
      expect(lockedNoteAfter).toEqual(lockedNoteBefore);
      expect(leftPodsAfter).toEqual(leftPodsBefore);
      expect(portsAfter.x).toBe(RC.RIGHT_RAIL_START_COL);
      expect(portsAfter.x).not.toBe(RC.CENTER_RAIL_START_COL);
      expectZeroGridOverlap(container);
    });
  });
});

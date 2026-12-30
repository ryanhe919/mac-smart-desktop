// 验证画布右键切换未锁定组件尺寸档位时保留锁定态、自动局部轻推碰撞邻居且整桌零重叠。
import { type Page, expect, test } from "@playwright/test";
import { E2E_CONSTANTS } from "./constants";
import { type BoxRect, boxesOverlap, openLightWarmDesktop, requireBoundingBox } from "./helpers";

/** 捕获五张默认活跃小组件的视口边界框映射表用于局部重排前后几何对比。 */
async function captureFixtureBoxes(page: Page): Promise<Record<string, BoxRect>> {
  const result: Record<string, BoxRect> = {};
  for (const id of E2E_CONSTANTS.ALL_FIXTURE_WIDGET_IDS) {
    result[id] = await requireBoundingBox(page.locator(`[data-widget-id="${id}"]`));
  }
  return result;
}

/** 断言所有活跃小组件视口边界框在局部重排落定后彼此两两零重叠。 */
function expectNoBoxOverlap(boxesById: Record<string, BoxRect>): void {
  const boxes = Object.values(boxesById);
  for (let i = 0; i < boxes.length; i += 1) {
    for (let j = i + 1; j < boxes.length; j += 1) {
      const a = boxes[i];
      const b = boxes[j];
      if (a !== undefined && b !== undefined) {
        expect(boxesOverlap(a, b)).toBe(false);
      }
    }
  }
}

/** 断言指定组件在局部重排前后横纵坐标均纹丝不动。 */
function expectStationaryBox(before: BoxRect | undefined, after: BoxRect | undefined): void {
  expect(before).toBeDefined();
  expect(after).toBeDefined();
  if (before === undefined || after === undefined) {
    return;
  }
  expect(Math.abs(after.x - before.x)).toBeLessThanOrEqual(E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX);
  expect(Math.abs(after.y - before.y)).toBeLessThanOrEqual(E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX);
}

/** 通过右键上下文菜单点击指定组件的目标菜单项或尺寸单选项文案。 */
async function triggerWidgetMenuItem(
  page: Page,
  widgetId: string,
  itemLabel: string,
  role: "menuitem" | "menuitemradio" = "menuitem",
): Promise<void> {
  const widget = page.locator(`[data-widget-id="${widgetId}"]`);
  await widget.click({ button: "right" });
  const menu = page.getByRole("menu");
  await expect(menu).toBeVisible();
  await menu.getByRole(role, { name: itemLabel, exact: true }).click();
}

test.describe("Local reflow and lock retention on context menu resize", () => {
  test.use({
    viewport: {
      width: E2E_CONSTANTS.VIEWPORT_WIDTH,
      height: E2E_CONSTANTS.VIEWPORT_HEIGHT,
    },
  });

  test("preserves unlocked state, nudges colliding unlocked neighbors, keeps opposite rail static, and settles with zero overlaps", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await triggerWidgetMenuItem(
      page,
      E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID,
      E2E_CONSTANTS.UNLOCK_MENU_LABEL,
    );
    await expect(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID}"]`),
    ).toHaveAttribute("data-locked", E2E_CONSTANTS.REFLOW_EXPECTED_UNLOCKED_ATTR);

    const before = await captureFixtureBoxes(page);
    await triggerWidgetMenuItem(
      page,
      E2E_CONSTANTS.DEV_PORTS_WIDGET_ID,
      E2E_CONSTANTS.SIZE_LARGE_LABEL,
      "menuitemradio",
    );
    await page.waitForTimeout(E2E_CONSTANTS.REFLOW_SETTLE_WAIT_MS);

    await expect(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`),
    ).toHaveAttribute("data-locked", E2E_CONSTANTS.REFLOW_EXPECTED_UNLOCKED_ATTR);

    const after = await captureFixtureBoxes(page);
    const portsBefore = before[E2E_CONSTANTS.DEV_PORTS_WIDGET_ID];
    const portsAfter = after[E2E_CONSTANTS.DEV_PORTS_WIDGET_ID];
    const inboxBefore = before[E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID];
    const inboxAfter = after[E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID];
    const noteBefore = before[E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID];
    const noteAfter = after[E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID];

    expect((portsAfter?.height ?? 0) - (portsBefore?.height ?? 0)).toBeGreaterThan(
      E2E_CONSTANTS.REFLOW_MIN_HEIGHT_GROWTH_PX,
    );
    expect(Math.abs((portsAfter?.x ?? 0) - (portsBefore?.x ?? 0))).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );
    expect((inboxAfter?.y ?? 0) - (inboxBefore?.y ?? 0)).toBeGreaterThan(
      E2E_CONSTANTS.REFLOW_MIN_NUDGE_Y_PX,
    );
    expect((noteAfter?.y ?? 0) - (noteBefore?.y ?? 0)).toBeGreaterThan(
      E2E_CONSTANTS.REFLOW_MIN_NUDGE_Y_PX,
    );
    expectStationaryBox(
      before[E2E_CONSTANTS.PROJECT_WIDGET_ID],
      after[E2E_CONSTANTS.PROJECT_WIDGET_ID],
    );
    expectStationaryBox(
      before[E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID],
      after[E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID],
    );
    expectNoBoxOverlap(after);
  });
});

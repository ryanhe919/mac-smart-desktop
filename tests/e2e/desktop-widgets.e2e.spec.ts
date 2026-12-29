// 验证纯净原生桌面布局、端口微标与动作直达、便签保存、右键切尺寸、编辑态拖拽及历史抽屉闭环。
import { expect, test } from "@playwright/test";
import { E2E_CONSTANTS } from "./constants";
import {
  type BoxRect,
  type BrowserMockBridge,
  boxesOverlap,
  openLightWarmDesktop,
  parseMatrixScale,
  performMouseDrag,
  readLastHitRegions,
  readLastMockAction,
  requireBoundingBox,
  waitForProjectHitRegion,
} from "./helpers";

test.describe("SmartDesktop real desktop widgets E2E", () => {
  test("renders pure native desktop without debug chrome, overlaps, or nested backdrop blur", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const bodyText = await page.locator("body").innerText();
    for (const forbidden of E2E_CONSTANTS.FORBIDDEN_IDLE_TEXTS) {
      expect(bodyText).not.toContain(forbidden);
    }
    await expect(page.getByRole("button", { name: E2E_CONSTANTS.LOCK_BADGE_ARIA })).toHaveCount(0);
    await expect(page.getByRole("button", { name: E2E_CONSTANTS.UNLOCK_BADGE_ARIA })).toHaveCount(
      0,
    );
    await expect(page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DONE_ARIA })).toHaveCount(0);

    const shells = page.locator("[data-widget-id]");
    const count = await shells.count();
    const boxes: BoxRect[] = [];
    for (let idx = 0; idx < count; idx += 1) {
      const box = await requireBoundingBox(shells.nth(idx));
      expect(box.x).toBeGreaterThanOrEqual(0);
      expect(box.y).toBeGreaterThanOrEqual(0);
      expect(box.x + box.width).toBeLessThanOrEqual(E2E_CONSTANTS.VIEWPORT_WIDTH);
      expect(box.y + box.height).toBeLessThanOrEqual(E2E_CONSTANTS.VIEWPORT_HEIGHT);
      boxes.push(box);
    }
    for (let i = 0; i < boxes.length; i += 1) {
      for (let j = i + 1; j < boxes.length; j += 1) {
        const first = boxes[i];
        const second = boxes[j];
        if (first !== undefined && second !== undefined) {
          expect(boxesOverlap(first, second)).toBe(false);
        }
      }
    }

    const nestedBlurCount = await page.evaluate(() => {
      const cards = Array.from(document.querySelectorAll(".sd-glass-card"));
      let violations = 0;
      for (const card of cards) {
        for (const child of Array.from(card.querySelectorAll("*"))) {
          const filter = window.getComputedStyle(child).backdropFilter;
          if (filter && filter !== "none") {
            violations += 1;
          }
        }
      }
      return violations;
    });
    expect(nestedBlurCount).toBe(0);
  });

  test("triggers open_project_editor on project double-click and persists quick note edits", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const firstProjectRow = page.locator(
      `[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"] [data-project-id="${E2E_CONSTANTS.PRIMARY_PROJECT_ID}"]`,
    );
    await firstProjectRow.dblclick();

    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.PROJECT_WIDGET_ID,
        action: {
          type: "open_project_editor",
          projectPath: E2E_CONSTANTS.PRIMARY_PROJECT_PATH,
          editorId: E2E_CONSTANTS.PRIMARY_PROJECT_EDITOR_ID,
        },
      });

    const noteInput = page.getByRole("textbox", { name: E2E_CONSTANTS.QUICK_NOTE_ARIA });
    await noteInput.click();
    await noteInput.fill(E2E_CONSTANTS.UPDATED_NOTE_TEXT);
    await noteInput.blur();

    await page.evaluate(() => {
      const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
        .__SD_MOCK_BRIDGE__;
      controls?.setTheme({});
    });
    await expect(noteInput).toHaveValue(E2E_CONSTANTS.UPDATED_NOTE_TEXT);
  });

  test("opens 188px context menu, switches project widget size to medium, and syncs HitRegion", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const projectCard = page.getByLabel(E2E_CONSTANTS.PROJECT_WIDGET_ARIA);
    const beforeBox = await requireBoundingBox(projectShell);

    await projectCard.click({ button: "right" });
    const menu = page.getByRole("menu");
    await expect(menu).toBeVisible();
    const menuBox = await requireBoundingBox(menu);
    expect(Math.abs(menuBox.width - E2E_CONSTANTS.CONTEXT_MENU_WIDTH_PX)).toBeLessThanOrEqual(
      E2E_CONSTANTS.CONTEXT_MENU_WIDTH_TOLERANCE_PX,
    );
    const menuStyle = await menu.evaluate((el) => {
      const computed = window.getComputedStyle(el);
      return { borderRadius: computed.borderRadius, position: computed.position };
    });
    expect(menuStyle.borderRadius).toBe(E2E_CONSTANTS.CONTEXT_MENU_RADIUS_CSS);
    expect(menuStyle.position).toBe(E2E_CONSTANTS.CONTEXT_MENU_POSITION_CSS);
    expect(menuBox.x).toBeGreaterThanOrEqual(E2E_CONSTANTS.CONTEXT_MENU_SAFE_MARGIN_PX);
    expect(menuBox.y).toBeGreaterThanOrEqual(E2E_CONSTANTS.CONTEXT_MENU_SAFE_MARGIN_PX);
    expect(menuBox.x + menuBox.width).toBeLessThanOrEqual(
      E2E_CONSTANTS.VIEWPORT_WIDTH - E2E_CONSTANTS.CONTEXT_MENU_SAFE_MARGIN_PX,
    );
    expect(menuBox.y + menuBox.height).toBeLessThanOrEqual(
      E2E_CONSTANTS.VIEWPORT_HEIGHT - E2E_CONSTANTS.CONTEXT_MENU_SAFE_MARGIN_PX,
    );

    await expect(menu.getByText(E2E_CONSTANTS.EDIT_DESKTOP_MENU_LABEL)).toBeVisible();
    await expect(menu.getByText(E2E_CONSTANTS.UNLOCK_MENU_LABEL)).toBeVisible();
    await expect(menu.getByText(E2E_CONSTANTS.SIZE_SMALL_LABEL, { exact: true })).toBeVisible();
    await expect(menu.getByText(E2E_CONSTANTS.SIZE_MEDIUM_LABEL, { exact: true })).toBeVisible();
    await expect(menu.getByText(E2E_CONSTANTS.SIZE_LARGE_LABEL, { exact: true })).toBeVisible();
    await expect(menu.getByText(E2E_CONSTANTS.OPEN_FINDER_MENU_LABEL)).toBeVisible();
    await expect(menu.getByText(E2E_CONSTANTS.ARCHIVE_MENU_LABEL)).toBeVisible();

    await menu.getByRole("menuitemradio", { name: E2E_CONSTANTS.SIZE_MEDIUM_LABEL }).click();
    await expect(menu).toHaveCount(0);

    await expect
      .poll(async () => (await requireBoundingBox(projectShell)).height)
      .toBeLessThan(beforeBox.height - E2E_CONSTANTS.MIN_RESIZE_HEIGHT_SHRINK_PX);

    const afterBox = await requireBoundingBox(projectShell);
    await expect
      .poll(async () => {
        const regions = await readLastHitRegions(page);
        const match = regions.find((item) => item.id === E2E_CONSTANTS.PROJECT_WIDGET_ID);
        return match === undefined
          ? Number.POSITIVE_INFINITY
          : Math.abs(match.height - afterBox.height);
      })
      .toBeLessThanOrEqual(E2E_CONSTANTS.HIT_REGION_HEIGHT_TOLERANCE_PX);
  });

  test("drags widget to new position and resizes via corner handle in edit mode then exits cleanly", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const projectCard = page.getByLabel(E2E_CONSTANTS.PROJECT_WIDGET_ARIA);

    await projectCard.click({ button: "right" });
    await page.getByRole("menuitem", { name: E2E_CONSTANTS.EDIT_DESKTOP_MENU_LABEL }).click();
    await expect(page.locator('[data-edit-mode="true"]')).toBeVisible();

    const unlockBadge = projectShell.getByRole("button", { name: E2E_CONSTANTS.UNLOCK_BADGE_ARIA });
    await unlockBadge.click();
    await expect(projectShell).toHaveAttribute("data-locked", "false");

    const beforeMove = await requireBoundingBox(projectShell);
    const dragStartX = beforeMove.x + beforeMove.width / 2;
    const dragStartY = beforeMove.y + beforeMove.height / 2;
    await performMouseDrag(
      page,
      dragStartX,
      dragStartY,
      dragStartX + E2E_CONSTANTS.DRAG_MOVE_DELTA_X_PX,
      dragStartY + E2E_CONSTANTS.DRAG_MOVE_DELTA_Y_PX,
    );

    await expect(projectShell).toHaveAttribute("data-locked", "true");
    const afterMove = await requireBoundingBox(projectShell);
    expect(afterMove.x - beforeMove.x).toBeGreaterThan(E2E_CONSTANTS.DRAG_MOVE_MIN_SHIFT_X_PX);
    expect(afterMove.y - beforeMove.y).toBeGreaterThan(E2E_CONSTANTS.DRAG_MOVE_MIN_SHIFT_Y_PX);

    await projectShell.getByRole("button", { name: E2E_CONSTANTS.UNLOCK_BADGE_ARIA }).click();
    await expect(projectShell).toHaveAttribute("data-locked", "false");

    const resizeHandle = page.getByRole("button", {
      name: E2E_CONSTANTS.PROJECT_RESIZE_HANDLE_ARIA,
    });
    await expect(resizeHandle).toBeVisible();
    const handleBox = await requireBoundingBox(resizeHandle);
    const beforeResize = await requireBoundingBox(projectShell);
    const handleCenterX = handleBox.x + handleBox.width / 2;
    const handleCenterY = handleBox.y + handleBox.height / 2;
    await performMouseDrag(
      page,
      handleCenterX,
      handleCenterY,
      handleCenterX + E2E_CONSTANTS.RESIZE_HANDLE_DELTA_X_PX,
      handleCenterY + E2E_CONSTANTS.RESIZE_HANDLE_DELTA_Y_PX,
    );

    await expect(projectShell).toHaveAttribute("data-locked", "true");
    const afterResize = await requireBoundingBox(projectShell);
    expect(afterResize.width - beforeResize.width).toBeGreaterThan(
      E2E_CONSTANTS.RESIZE_MIN_GROWTH_PX,
    );
    expect(afterResize.height - beforeResize.height).toBeGreaterThan(
      E2E_CONSTANTS.RESIZE_MIN_GROWTH_PX,
    );

    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DONE_ARIA }).click();
    await expect(page.locator('[data-edit-mode="false"]')).toBeVisible();
    await expect(page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DONE_ARIA })).toHaveCount(0);
    await expect(page.locator(".sd-edit-lock-hit")).toHaveCount(0);
    await expect(page.locator(".sd-edit-resize-handle")).toHaveCount(0);
  });

  test("triggers reveal_in_finder and open_in_iterm2 via single click without prior hover", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await page.mouse.move(E2E_CONSTANTS.IDLE_CORNER_X, E2E_CONSTANTS.IDLE_CORNER_Y);

    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const folderBtn = projectShell.getByRole("button", {
      name: E2E_CONSTANTS.PRIMARY_FOLDER_BTN_ARIA,
    });
    const itermBtn = projectShell.getByRole("button", {
      name: E2E_CONSTANTS.PRIMARY_ITERM_BTN_ARIA,
    });

    const initialPointerEvents = await Promise.all([
      folderBtn.evaluate((el) => window.getComputedStyle(el).pointerEvents),
      itermBtn.evaluate((el) => window.getComputedStyle(el).pointerEvents),
    ]);
    expect(initialPointerEvents[0]).toBe(E2E_CONSTANTS.EXPECTED_POINTER_EVENTS_AUTO);
    expect(initialPointerEvents[1]).toBe(E2E_CONSTANTS.EXPECTED_POINTER_EVENTS_AUTO);

    await folderBtn.click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.PROJECT_WIDGET_ID,
        action: {
          type: "reveal_in_finder",
          filePath: E2E_CONSTANTS.PRIMARY_PROJECT_PATH,
        },
      });

    await page.mouse.move(E2E_CONSTANTS.IDLE_CORNER_X, E2E_CONSTANTS.IDLE_CORNER_Y);
    const itermIdlePointerEvents = await itermBtn.evaluate(
      (el) => window.getComputedStyle(el).pointerEvents,
    );
    expect(itermIdlePointerEvents).toBe(E2E_CONSTANTS.EXPECTED_POINTER_EVENTS_AUTO);

    await itermBtn.click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.PROJECT_WIDGET_ID,
        action: {
          type: "open_in_iterm2",
          directoryPath: E2E_CONSTANTS.PRIMARY_PROJECT_PATH,
        },
      });
  });

  test("scales hovered desktop widget 1.02x while reporting unscaled HitRegion with isHovered and tintColor", async ({
    page,
  }) => {
    await page.emulateMedia({ reducedMotion: "no-preference" });
    await openLightWarmDesktop(page);
    await page.mouse.move(E2E_CONSTANTS.IDLE_CORNER_X, E2E_CONSTANTS.IDLE_CORNER_Y);

    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const projectCard = page.getByLabel(E2E_CONSTANTS.PROJECT_WIDGET_ARIA);
    const baselineRegion = await waitForProjectHitRegion(page, false);

    const shellBox = await requireBoundingBox(projectShell);
    await page.mouse.move(shellBox.x + shellBox.width / 2, shellBox.y + shellBox.height / 2);

    await expect(projectCard).toHaveClass(new RegExp(E2E_CONSTANTS.HOVERED_CARD_CLASS));
    await expect
      .poll(async () => {
        const transform = await projectCard.evaluate((el) => window.getComputedStyle(el).transform);
        const scale = parseMatrixScale(transform);
        return scale === null
          ? Number.POSITIVE_INFINITY
          : Math.abs(scale.scaleX - E2E_CONSTANTS.EXPECTED_HOVER_SCALE);
      })
      .toBeLessThanOrEqual(E2E_CONSTANTS.HOVER_SCALE_TOLERANCE);

    const hoveredRegion = await waitForProjectHitRegion(page, true);
    expect(Math.abs(hoveredRegion.width - baselineRegion.width)).toBeLessThanOrEqual(
      E2E_CONSTANTS.UNSCALED_HIT_RECT_TOLERANCE_PX,
    );
    expect(Math.abs(hoveredRegion.height - baselineRegion.height)).toBeLessThanOrEqual(
      E2E_CONSTANTS.UNSCALED_HIT_RECT_TOLERANCE_PX,
    );

    await page.mouse.move(E2E_CONSTANTS.IDLE_CORNER_X, E2E_CONSTANTS.IDLE_CORNER_Y);
    await expect(projectCard).not.toHaveClass(new RegExp(E2E_CONSTANTS.HOVERED_CARD_CLASS));
    await waitForProjectHitRegion(page, false);
  });

  test("clicks active :5173 port badge and github.com link badge inside project pod to trigger open_in_chrome", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const portBadge = projectShell.getByRole("button", {
      name: E2E_CONSTANTS.PRIMARY_PORT_BADGE_ARIA,
    });
    await expect(portBadge).toBeVisible();
    await portBadge.click();

    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.PROJECT_WIDGET_ID,
        action: {
          type: "open_in_chrome",
          url: E2E_CONSTANTS.PRIMARY_PORT_URL,
        },
      });

    const linkBadge = projectShell.getByRole("button", {
      name: E2E_CONSTANTS.PRIMARY_LINK_BADGE_ARIA,
    });
    await expect(linkBadge).toBeVisible();
    await expect(linkBadge).toContainText(E2E_CONSTANTS.PRIMARY_LINK_BADGE_TEXT);
    const telemetryRow = projectShell.locator(
      `[data-project-id="${E2E_CONSTANTS.LOCALHOST_ONLY_PROJECT_ID}"]`,
    );
    await expect(telemetryRow.locator(E2E_CONSTANTS.PROJECT_LINK_BADGE_SELECTOR)).toHaveCount(0);

    await linkBadge.click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.PROJECT_WIDGET_ID,
        action: {
          type: "open_in_chrome",
          url: E2E_CONSTANTS.PRIMARY_LINK_URL,
        },
      });
  });

  test("opens history drawer in edit mode, restores locked card, deletes to empty state, and closes via Escape", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const projectCard = page.getByLabel(E2E_CONSTANTS.PROJECT_WIDGET_ARIA);
    await projectCard.click({ button: "right" });
    await page.getByRole("menuitem", { name: E2E_CONSTANTS.EDIT_DESKTOP_MENU_LABEL }).click();
    await expect(page.locator('[data-edit-mode="true"]')).toBeVisible();

    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DRAWER_ARIA }).click();
    const drawer = page.getByRole("dialog", { name: E2E_CONSTANTS.HISTORY_DRAWER_ARIA });
    await expect(drawer).toBeVisible();
    await expect(drawer.locator("[data-archived-widget-id]")).toHaveCount(
      E2E_CONSTANTS.INITIAL_ARCHIVED_CARD_COUNT,
    );
    await expect
      .poll(async () =>
        (await readLastHitRegions(page)).find(
          (item) => item.id === E2E_CONSTANTS.HISTORY_DRAWER_HIT_ID,
        ),
      )
      .toMatchObject({
        id: E2E_CONSTANTS.HISTORY_DRAWER_HIT_ID,
        cornerRadius: E2E_CONSTANTS.HISTORY_DRAWER_CORNER_RADIUS,
        glassStyle: E2E_CONSTANTS.HISTORY_DRAWER_GLASS_STYLE,
      });

    await drawer
      .getByRole("button", { name: E2E_CONSTANTS.ARCHIVED_BLOCKS_RESTORE_LOCKED_ARIA })
      .click();
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.EXPECTED_WIDGET_COUNT_AFTER_RESTORE,
    );
    await expect(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.ARCHIVED_BLOCKS_ID}"]`),
    ).toHaveAttribute("data-locked", "true");

    await drawer.getByRole("button", { name: E2E_CONSTANTS.ARCHIVED_SANDBOX_DELETE_ARIA }).click();
    await expect(drawer.getByText(E2E_CONSTANTS.DRAWER_EMPTY_TITLE)).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(drawer).toHaveCount(0);
    await expect(page.locator('[data-edit-mode="true"]')).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(page.locator('[data-edit-mode="false"]')).toBeVisible();
  });
});

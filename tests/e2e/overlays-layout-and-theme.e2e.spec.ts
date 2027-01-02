// 验证单卡导出、迷你胶囊折叠、多层 Esc 优先级链、XL 布局边界、满位恢复告警与主题无障碍动态同步 E2E 闭环。
import { type Locator, type Page, expect, test } from "@playwright/test";
import {
  OVERLAYS_LAYOUT_THEME_E2E as O,
  STYLE_STUDIO_E2E as S,
  SANDBOX_SECURITY_E2E as SEC,
  SCHEMA_WIDGETS_E2E as W,
} from "./businessE2eConstants";
import { E2E_CONSTANTS } from "./constants";
import {
  assertWidgetsWithinViewportAndNoOverlap,
  emitMockCanvasCommand,
  openLightWarmDesktop,
  openWidgetContextMenu,
  performMouseDrag,
  readLastHitRegions,
  requireBoundingBox,
  setMockTheme,
} from "./helpers";

/** 从小组件宿主容器的 grid-column 与 grid-row 内联样式解析当前网格列宽与行高跨度。 */
async function readWidgetGridSpan(shell: Locator): Promise<{ w: number; h: number }> {
  return shell.evaluate((el) => {
    const htmlEl = el as HTMLElement;
    const colMatch = /span\s+(\d+)/.exec(htmlEl.style.gridColumn);
    const rowMatch = /span\s+(\d+)/.exec(htmlEl.style.gridRow);
    return {
      w: colMatch !== null && colMatch[1] !== undefined ? Number(colMatch[1]) : 0,
      h: rowMatch !== null && rowMatch[1] !== undefined ? Number(rowMatch[1]) : 0,
    };
  });
}

/** 读取宿主或沙箱文档根节点的主题数据属性与强调色 CSS 变量快照。 */
async function readRootThemeSnapshot(page: Page, sandboxSelector: string) {
  const host = await page.evaluate(() => {
    const root = document.documentElement;
    const firstCard = document.querySelector("[data-widget-id] section");
    const cardStyle = firstCard !== null ? window.getComputedStyle(firstCard) : null;
    return {
      appearance: root.dataset.appearance ?? "",
      wallpaperTone: root.dataset.wallpaperTone ?? "",
      reducedTransparency: root.dataset.reducedTransparency ?? "",
      reducedMotion: root.dataset.reducedMotion ?? "",
      accent: root.style.getPropertyValue("--sd-accent").trim(),
      backdropFilter: cardStyle?.backdropFilter ?? "",
    };
  });
  const sandbox = await page
    .locator(sandboxSelector)
    .frameLocator("iframe")
    .locator("body")
    .evaluate(() => {
      const root = document.documentElement;
      return {
        appearance: root.dataset.appearance ?? "",
        wallpaperTone: root.dataset.wallpaperTone ?? "",
        reducedTransparency: root.dataset.reducedTransparency ?? "",
        reducedMotion: root.dataset.reducedMotion ?? "",
        accent: root.style.getPropertyValue("--sd-accent").trim(),
      };
    });
  return { host, sandbox };
}

/** 在样式工坊打开态下向端口雷达卡片派发上下文菜单事件以验证菜单叠层。 */
async function dispatchStackedContextMenu(page: Page): Promise<void> {
  await page
    .locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"] section`)
    .dispatchEvent("contextmenu", {
      bubbles: true,
      cancelable: true,
      clientX: O.STACKED_MENU_CLIENT_X,
      clientY: O.STACKED_MENU_CLIENT_Y,
    });
}

/** 验证菜单栏 canvas.command 在样式工坊、历史抽屉与编辑模式之间的互斥切换。 */
async function verifyCanvasCommandExclusion(
  page: Page,
  drawer: Locator,
  studio: Locator,
): Promise<void> {
  const styleMenu = await openWidgetContextMenu(page, E2E_CONSTANTS.PROJECT_WIDGET_ID);
  await styleMenu.getByRole("menuitem", { name: S.MENU_LABEL }).click();
  await expect(studio).toBeVisible();

  await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_OPEN_DRAWER);
  await expect(studio).toHaveCount(0);
  await expect(drawer).toBeVisible();

  await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_ENTER_EDIT_MODE);
  await expect(drawer).toHaveCount(0);
  await expect(page.locator('[data-edit-mode="true"]')).toBeVisible();
}

test.describe("Preset Export, Zen Pill, Esc Stack, Layout Bounds & Theme Sync E2E", () => {
  test("exports widget preset with toast and collapses/expands widget as 42px Zen Pill with r=21 HitRegion", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const expandedBox = await requireBoundingBox(projectShell);

    const exportMenu = await openWidgetContextMenu(page, E2E_CONSTANTS.PROJECT_WIDGET_ID);
    await exportMenu.getByRole("menuitem", { name: O.EXPORT_MENU_LABEL }).click();
    await expect(page.locator(".sd-floating-toast")).toContainText(O.EXPORT_TOAST_TEXT);

    const collapseMenu = await openWidgetContextMenu(page, E2E_CONSTANTS.PROJECT_WIDGET_ID);
    await collapseMenu.getByRole("menuitem", { name: O.COLLAPSE_MENU_LABEL }).click();

    await expect(projectShell).toHaveAttribute("data-collapsed", "true");
    await expect(projectShell).toHaveAttribute(
      "data-corner-radius",
      String(O.ZEN_PILL_CORNER_RADIUS),
    );
    const pillBox = await requireBoundingBox(projectShell.locator(".sd-zen-pill-card"));
    expect(Math.abs(pillBox.height - O.ZEN_PILL_EXPECTED_HEIGHT_PX)).toBeLessThanOrEqual(
      O.ZEN_PILL_HEIGHT_TOLERANCE_PX,
    );
    await expect
      .poll(async () =>
        (await readLastHitRegions(page)).find(
          (item) => item.id === E2E_CONSTANTS.PROJECT_WIDGET_ID,
        ),
      )
      .toMatchObject({
        id: E2E_CONSTANTS.PROJECT_WIDGET_ID,
        cornerRadius: O.ZEN_PILL_CORNER_RADIUS,
      });

    await projectShell
      .locator(`[data-zen-pill-expand="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`)
      .click();
    await expect(projectShell).not.toHaveAttribute("data-collapsed", "true");
    const restoredBox = await requireBoundingBox(projectShell);
    expect(Math.abs(restoredBox.height - expandedBox.height)).toBeLessThanOrEqual(
      O.ZEN_PILL_HEIGHT_TOLERANCE_PX,
    );
  });

  test("unwinds stacked overlays via Escape priority chain and enforces canvas.command mutual exclusion", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const drawer = page.getByRole("dialog", { name: E2E_CONSTANTS.HISTORY_DRAWER_ARIA });
    const studio = page.getByRole("dialog", { name: S.DIALOG_ARIA });
    const menu = page.getByRole("menu");
    const editActive = page.locator('[data-edit-mode="true"]');

    await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_ENTER_EDIT_MODE);
    await expect(editActive).toBeVisible();

    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DRAWER_ARIA }).click();
    await expect(drawer).toBeVisible();

    await page.getByRole("button", { name: S.EDIT_PALETTE_PROJECT_ARIA }).dispatchEvent("click");
    await expect(studio).toBeVisible();
    await expect(drawer).toHaveCount(0);
    await expect(editActive).toBeVisible();

    await dispatchStackedContextMenu(page);
    await expect(menu).toBeVisible();
    await expect(studio).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(menu).toHaveCount(0);
    await expect(studio).toBeVisible();
    await expect(editActive).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(studio).toHaveCount(0);
    await expect(editActive).toBeVisible();

    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DRAWER_ARIA }).click();
    await expect(drawer).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(drawer).toHaveCount(0);
    await expect(editActive).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(page.locator('[data-edit-mode="false"]')).toBeVisible();

    await verifyCanvasCommandExclusion(page, drawer, studio);
  });

  test("enforces XL 6x4 bounds, locked drag protection, edge clamping, and 2x2 min resize", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const portsShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`);
    const xlMenu = await openWidgetContextMenu(page, E2E_CONSTANTS.DEV_PORTS_WIDGET_ID);
    await xlMenu.getByRole("menuitemradio", { name: O.SIZE_XL_LABEL }).click();
    await expect.poll(() => readWidgetGridSpan(portsShell)).toEqual({ w: 6, h: 4 });
    await assertWidgetsWithinViewportAndNoOverlap(page);

    await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_ENTER_EDIT_MODE);
    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const lockedBoxBefore = await requireBoundingBox(projectShell);
    await performMouseDrag(
      page,
      lockedBoxBefore.x + lockedBoxBefore.width / 2,
      lockedBoxBefore.y + lockedBoxBefore.height / 2,
      lockedBoxBefore.x + 260,
      lockedBoxBefore.y + 180,
    );
    await expect(page.locator(".sd-floating-toast")).toContainText(O.LOCKED_DRAG_HINT_TEXT);
    const lockedBoxAfter = await requireBoundingBox(projectShell);
    expect(Math.abs(lockedBoxAfter.x - lockedBoxBefore.x)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );
    expect(Math.abs(lockedBoxAfter.y - lockedBoxBefore.y)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );

    const briefShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID}"]`);
    const briefBox = await requireBoundingBox(briefShell);
    await performMouseDrag(
      page,
      briefBox.x + briefBox.width / 2,
      briefBox.y + briefBox.height / 2,
      E2E_CONSTANTS.VIEWPORT_WIDTH + 300,
      E2E_CONSTANTS.VIEWPORT_HEIGHT + 300,
    );
    await assertWidgetsWithinViewportAndNoOverlap(page);

    await briefShell.getByRole("button", { name: E2E_CONSTANTS.UNLOCK_BADGE_ARIA }).click();
    await expect(briefShell).toHaveAttribute("data-locked", "false");
    const resizeHandle = briefShell.getByRole("button", { name: O.CONTEXT_RESIZE_HANDLE_ARIA });
    const handleBox = await requireBoundingBox(resizeHandle);
    await performMouseDrag(
      page,
      handleBox.x + handleBox.width / 2,
      handleBox.y + handleBox.height / 2,
      handleBox.x - 500,
      handleBox.y - 400,
    );
    const minSpan = await readWidgetGridSpan(briefShell);
    expect(minSpan.w).toBeGreaterThanOrEqual(O.MIN_GRID_SPAN);
    expect(minSpan.h).toBeGreaterThanOrEqual(O.MIN_GRID_SPAN);
    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DONE_ARIA }).click();
  });

  test("triggers LAYOUT_NO_SPACE role=alert when restoring from history drawer onto a 100% full grid", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const archiveInboxMenu = await openWidgetContextMenu(page, E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID);
    await archiveInboxMenu
      .getByRole("menuitem", { name: E2E_CONSTANTS.ARCHIVE_MENU_LABEL })
      .click();
    await expect(page.locator("[data-widget-id]")).toHaveCount(4);

    for (const lockedId of [E2E_CONSTANTS.PROJECT_WIDGET_ID, E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID]) {
      const unlockMenu = await openWidgetContextMenu(page, lockedId);
      await unlockMenu.getByRole("menuitem", { name: E2E_CONSTANTS.UNLOCK_MENU_LABEL }).click();
      await expect(page.locator(`[data-widget-id="${lockedId}"]`)).toHaveAttribute(
        "data-locked",
        "false",
      );
    }

    for (const id of [
      E2E_CONSTANTS.PROJECT_WIDGET_ID,
      E2E_CONSTANTS.DEV_PORTS_WIDGET_ID,
      E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID,
      E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID,
    ]) {
      const sizeMenu = await openWidgetContextMenu(page, id);
      await sizeMenu.getByRole("menuitemradio", { name: O.SIZE_XL_LABEL }).click();
      await expect
        .poll(() => readWidgetGridSpan(page.locator(`[data-widget-id="${id}"]`)))
        .toEqual({ w: 6, h: 4 });
    }

    await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_OPEN_DRAWER);
    const drawer = page.getByRole("dialog", { name: E2E_CONSTANTS.HISTORY_DRAWER_ARIA });
    await expect(drawer).toBeVisible();
    await drawer.getByRole("button", { name: W.ARCHIVED_BLOCKS_RESTORE_ARIA }).click();
    await expect(drawer.getByRole("alert")).toBeVisible();
  });

  test("dynamically syncs appearance, accent, wallpaperTone, reducedTransparency, and reducedMotion to host and mounted sandbox iframe", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_OPEN_DRAWER);
    await page.getByRole("button", { name: SEC.ARCHIVED_SANDBOX_RESTORE_ARIA }).click();
    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);

    const sandboxSelector = `[data-widget-id="${SEC.ARCHIVED_SANDBOX_ID}"]`;
    await expect(page.locator(sandboxSelector)).toBeVisible();
    await expect(page.locator(sandboxSelector).frameLocator("iframe").locator("#cd")).toHaveText(
      SEC.ARCHIVED_SANDBOX_COUNTDOWN_TEXT,
    );

    const initial = await readRootThemeSnapshot(page, sandboxSelector);
    expect(initial.host.appearance).toBe("light");
    expect(initial.sandbox.appearance).toBe("light");
    expect(initial.host.backdropFilter).not.toBe("none");

    await setMockTheme(page, {
      appearance: "dark",
      accentColor: O.DARK_ACCENT_HEX,
      wallpaperTone: "vibrant",
      wallpaperLuminance: 0.48,
      reducedTransparency: true,
      reducedMotion: true,
    });

    await expect
      .poll(() => readRootThemeSnapshot(page, sandboxSelector))
      .toEqual({
        host: {
          appearance: "dark",
          wallpaperTone: "vibrant",
          reducedTransparency: "true",
          reducedMotion: "true",
          accent: O.DARK_ACCENT_HEX,
          backdropFilter: "none",
        },
        sandbox: {
          appearance: "dark",
          wallpaperTone: "vibrant",
          reducedTransparency: "true",
          reducedMotion: "true",
          accent: O.DARK_ACCENT_HEX,
        },
      });

    await setMockTheme(page, {
      appearance: "light",
      accentColor: O.LIGHT_ACCENT_HEX,
      wallpaperTone: "light",
      wallpaperLuminance: 0.82,
      reducedTransparency: false,
      reducedMotion: false,
    });

    await expect
      .poll(async () => {
        const snap = await readRootThemeSnapshot(page, sandboxSelector);
        return {
          hostAppearance: snap.host.appearance,
          sandboxAppearance: snap.sandbox.appearance,
          hostReducedTransparency: snap.host.reducedTransparency,
          sandboxReducedTransparency: snap.sandbox.reducedTransparency,
          hostReducedMotion: snap.host.reducedMotion,
          sandboxReducedMotion: snap.sandbox.reducedMotion,
          hostHasBlur: snap.host.backdropFilter.includes("blur("),
          sandboxAccent: snap.sandbox.accent,
        };
      })
      .toEqual({
        hostAppearance: "light",
        sandboxAppearance: "light",
        hostReducedTransparency: "false",
        sandboxReducedTransparency: "false",
        hostReducedMotion: "false",
        sandboxReducedMotion: "false",
        hostHasBlur: true,
        sandboxAccent: O.LIGHT_ACCENT_HEX,
      });
  });
});

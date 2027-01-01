// 执行 Apple Liquid Glass 亮暗壁纸、无障碍、菜单编辑、抽屉、悬浮、浮层磨砂遮蔽与三分辨率视觉回归测试。
import { type Page, expect, test } from "@playwright/test";
import { VISUAL_CONSTANTS } from "../constants";
import {
  assertGlassGeometryAndSingleBlur,
  assertNativePointerSpecularIsolation,
  assertNativeSubtleCardsTransparent,
  assertNestedPillsHaveNoBackdropFilter,
  assertOverlayShieldComputedStyle,
  assertQuickNoteFullBleedAndBriefMeta,
  assertReducedContextMenuSolid,
  assertReducedTransparencyOpaque,
  extractCssAlpha,
  openProjectContextMenu,
  parseTransformScale,
  prepareVisualScene,
  setRenderSurfaceMode,
  switchVisualWindowMode,
} from "../visualHelpers";

/** 在 native 模式下核验历史抽屉、编辑完成胶囊与 HUD 智能输入条的磨砂遮蔽及嵌套零模糊。 */
async function assertNativeSecondaryOverlays(page: Page): Promise<void> {
  await page.getByRole("menuitem", { name: VISUAL_CONSTANTS.VIEW_DRAWER_MENU_LABEL }).click();
  const drawer = page.getByRole("dialog", { name: VISUAL_CONSTANTS.DRAWER_ARIA });
  await expect(drawer).toBeVisible();
  await assertOverlayShieldComputedStyle(drawer, {
    minAlpha: VISUAL_CONSTANTS.DRAWER_OVERLAY_MIN_ALPHA,
    exactAlpha: VISUAL_CONSTANTS.DRAWER_OVERLAY_EXACT_ALPHA,
  });
  await drawer.getByRole("button", { name: VISUAL_CONSTANTS.DRAWER_CLOSE_ARIA }).click();
  await expect(drawer).toBeHidden();

  await openProjectContextMenu(page);
  await page.getByRole("menuitem", { name: VISUAL_CONSTANTS.EDIT_DESKTOP_MENU_LABEL }).click();
  const donePill = page.locator(VISUAL_CONSTANTS.EDIT_DONE_PILL_SELECTOR).first();
  await expect(donePill).toBeVisible();
  await assertOverlayShieldComputedStyle(donePill, {
    minAlpha: VISUAL_CONSTANTS.PILL_OVERLAY_MIN_ALPHA,
    exactAlpha: VISUAL_CONSTANTS.PILL_OVERLAY_EXACT_ALPHA,
  });
  await page.keyboard.press(VISUAL_CONSTANTS.ESCAPE_KEY);

  await switchVisualWindowMode(page, "hud");
  await setRenderSurfaceMode(
    page,
    VISUAL_CONSTANTS.RENDER_SURFACE_NATIVE,
    VISUAL_CONSTANTS.REDUCED_TRANSPARENCY_FALSE,
  );
  await assertOverlayShieldComputedStyle(page.locator(VISUAL_CONSTANTS.PROMPT_BAR_SELECTOR), {
    minAlpha: VISUAL_CONSTANTS.PILL_OVERLAY_MIN_ALPHA,
    exactAlpha: VISUAL_CONSTANTS.PILL_OVERLAY_EXACT_ALPHA,
  });
  await assertNestedPillsHaveNoBackdropFilter(page, VISUAL_CONSTANTS.NESTED_PILL_IN_PILL_SELECTOR);
}

/** 核验指定主题预设在 mock 与模拟 native 渲染通道下的浮层磨砂遮蔽、底层透明隔离与零嵌套模糊红线。 */
async function assertOverlayShieldAcrossModes(page: Page, presetUrl: string): Promise<void> {
  await prepareVisualScene(page, presetUrl);
  const menu = await openProjectContextMenu(page);
  await assertOverlayShieldComputedStyle(menu, {
    minAlpha: VISUAL_CONSTANTS.MENU_OVERLAY_MIN_ALPHA,
    exactAlpha: VISUAL_CONSTANTS.MENU_OVERLAY_EXACT_ALPHA,
  });

  await setRenderSurfaceMode(
    page,
    VISUAL_CONSTANTS.RENDER_SURFACE_NATIVE,
    VISUAL_CONSTANTS.REDUCED_TRANSPARENCY_FALSE,
  );
  await assertNativeSubtleCardsTransparent(page);
  await assertOverlayShieldComputedStyle(menu, {
    minAlpha: VISUAL_CONSTANTS.MENU_OVERLAY_MIN_ALPHA,
    exactAlpha: VISUAL_CONSTANTS.MENU_OVERLAY_EXACT_ALPHA,
  });
  await assertNestedPillsHaveNoBackdropFilter(page, VISUAL_CONSTANTS.NESTED_CARD_PILL_SELECTOR);
  await assertNativeSecondaryOverlays(page);
}

test.describe("Apple Liquid Glass visual regression baselines", () => {
  test("captures light-warm desktop baseline with high-transparency clear glass", async ({
    page,
  }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);
    await assertGlassGeometryAndSingleBlur(page);
    await assertQuickNoteFullBleedAndBriefMeta(page);

    const firstCardBg = await page
      .locator(VISUAL_CONSTANTS.SUBTLE_CARD_SELECTOR)
      .first()
      .evaluate((el) => window.getComputedStyle(el).backgroundColor);
    expect(extractCssAlpha(firstCardBg)).toBeLessThanOrEqual(
      VISUAL_CONSTANTS.LIGHT_SUBTLE_MAX_ALPHA,
    );

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.LIGHT_WARM, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("captures dark-wave desktop baseline with dark clear glass", async ({ page }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.DARK_WAVE);
    await assertGlassGeometryAndSingleBlur(page);
    await assertQuickNoteFullBleedAndBriefMeta(page);
    await expect(page.locator("html")).toHaveAttribute("data-appearance", "dark");

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.DARK_WAVE, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("captures light reduced-transparency accessibility baseline", async ({ page }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_REDUCED);
    await assertGlassGeometryAndSingleBlur(page);
    await assertReducedTransparencyOpaque(page);

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.LIGHT_REDUCED, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("captures dark reduced-transparency accessibility baseline", async ({ page }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.DARK_REDUCED);
    await assertGlassGeometryAndSingleBlur(page);
    await assertReducedTransparencyOpaque(page);

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.DARK_REDUCED, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("captures light-warm native 188px context menu expanded baseline", async ({ page }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);
    const menu = await openProjectContextMenu(page);
    const menuBox = await menu.boundingBox();
    expect(menuBox).not.toBeNull();
    if (menuBox !== null) {
      expect(Math.abs(menuBox.width - VISUAL_CONSTANTS.MENU_WIDTH_PX)).toBeLessThanOrEqual(
        VISUAL_CONSTANTS.GEOMETRY_TOLERANCE_PX,
      );
      expect(menuBox.x).toBeGreaterThanOrEqual(VISUAL_CONSTANTS.MENU_SAFE_MARGIN_PX);
      expect(menuBox.y).toBeGreaterThanOrEqual(VISUAL_CONSTANTS.MENU_SAFE_MARGIN_PX);
      expect(menuBox.x + menuBox.width).toBeLessThanOrEqual(
        VISUAL_CONSTANTS.VIEWPORT_WIDTH - VISUAL_CONSTANTS.MENU_SAFE_MARGIN_PX,
      );
      expect(menuBox.y + menuBox.height).toBeLessThanOrEqual(
        VISUAL_CONSTANTS.VIEWPORT_HEIGHT - VISUAL_CONSTANTS.MENU_SAFE_MARGIN_PX,
      );
    }
    const menuStyle = await menu.evaluate((el) => {
      const computed = window.getComputedStyle(el);
      return { borderRadius: computed.borderRadius, position: computed.position };
    });
    expect(menuStyle.borderRadius).toBe(VISUAL_CONSTANTS.MENU_CORNER_RADIUS_CSS);
    expect(menuStyle.position).toBe(VISUAL_CONSTANTS.MENU_POSITION_CSS);
    await assertOverlayShieldComputedStyle(menu, {
      minAlpha: VISUAL_CONSTANTS.MENU_OVERLAY_MIN_ALPHA,
      exactAlpha: VISUAL_CONSTANTS.MENU_OVERLAY_EXACT_ALPHA,
    });
    await expect(
      menu.getByRole("menuitemradio", { name: VISUAL_CONSTANTS.MENU_XL_SIZE_LABEL }),
    ).toBeVisible();
    await expect(
      menu.getByRole("menuitem", { name: VISUAL_CONSTANTS.MENU_EXPORT_WIDGET_LABEL }),
    ).toBeVisible();

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.CONTEXT_MENU, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("verifies Web Frosted Occlusion Shield and native surface isolation across light and dark themes", async ({
    page,
  }) => {
    await assertOverlayShieldAcrossModes(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);
    await assertOverlayShieldAcrossModes(page, VISUAL_CONSTANTS.PRESETS.DARK_WAVE);
  });

  test("verifies reducedTransparency context menu falls back to opaque solid surface without blur", async ({
    page,
  }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_REDUCED);
    const lightMenu = await openProjectContextMenu(page);
    await assertReducedContextMenuSolid(lightMenu, VISUAL_CONSTANTS.LIGHT_REDUCED_MENU_RGB);

    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.DARK_REDUCED);
    const darkMenu = await openProjectContextMenu(page);
    await assertReducedContextMenuSolid(darkMenu, VISUAL_CONSTANTS.DARK_REDUCED_MENU_RGB);
  });

  test("captures light-warm desktop edit mode baseline with done pill, lock badges, and arc handles", async ({
    page,
  }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);
    await openProjectContextMenu(page);
    await page.getByRole("menuitem", { name: VISUAL_CONSTANTS.EDIT_DESKTOP_MENU_LABEL }).click();

    const donePill = page.getByRole("button", { name: VISUAL_CONSTANTS.EDIT_DONE_ARIA });
    await expect(donePill).toBeVisible();
    await expect(page.locator(VISUAL_CONSTANTS.EDIT_BEAUTIFY_PILL_SELECTOR)).toBeVisible();
    await expect(page.locator(VISUAL_CONSTANTS.EDIT_DONE_PRIMARY_SELECTOR)).toBeVisible();
    await expect(page.locator(VISUAL_CONSTANTS.EDIT_DRAWER_PILL_SELECTOR)).toBeVisible();
    const doneBox = await donePill.boundingBox();
    expect(doneBox).not.toBeNull();
    if (doneBox !== null) {
      expect(Math.abs(doneBox.y - VISUAL_CONSTANTS.EDIT_DONE_TOP_PX)).toBeLessThanOrEqual(
        VISUAL_CONSTANTS.GEOMETRY_TOLERANCE_PX,
      );
      expect(Math.abs(doneBox.height - VISUAL_CONSTANTS.EDIT_DONE_HEIGHT_PX)).toBeLessThanOrEqual(
        VISUAL_CONSTANTS.GEOMETRY_TOLERANCE_PX,
      );
    }

    const badgeBox = await page.locator(".sd-edit-lock-badge").first().boundingBox();
    const handleBox = await page.locator(".sd-edit-resize-handle").first().boundingBox();
    expect(badgeBox?.width).toBeCloseTo(VISUAL_CONSTANTS.EDIT_LOCK_BADGE_SIZE_PX, 0);
    expect(handleBox?.width).toBeCloseTo(VISUAL_CONSTANTS.EDIT_RESIZE_HANDLE_SIZE_PX, 0);

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.EDIT_MODE, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("captures light-warm widget hover 1.02x scale and specular glow baseline", async ({
    page,
  }) => {
    await page.emulateMedia({ reducedMotion: "no-preference" });
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);

    const projectShell = page.locator(`[data-widget-id="${VISUAL_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const projectCard = page.getByLabel(VISUAL_CONSTANTS.PROJECT_WIDGET_ARIA);
    const shellBox = await projectShell.boundingBox();
    expect(shellBox).not.toBeNull();
    if (shellBox === null) {
      return;
    }

    await page.mouse.move(
      shellBox.x + VISUAL_CONSTANTS.HOVER_OFFSET_X,
      shellBox.y + VISUAL_CONSTANTS.HOVER_OFFSET_Y,
    );
    await expect(projectCard).toHaveClass(new RegExp(VISUAL_CONSTANTS.HOVERED_CARD_CLASS));
    await page.waitForTimeout(VISUAL_CONSTANTS.HOVER_SETTLE_WAIT_MS);

    await expect
      .poll(async () => {
        const transform = await projectCard.evaluate((el) => window.getComputedStyle(el).transform);
        const scale = parseTransformScale(transform);
        if (scale === null) {
          return false;
        }
        return (
          transform.includes(VISUAL_CONSTANTS.EXPECTED_HOVER_SCALE_TOKEN) &&
          Math.abs(scale.scaleX - VISUAL_CONSTANTS.EXPECTED_HOVER_SCALE) <=
            VISUAL_CONSTANTS.HOVER_SCALE_TOLERANCE &&
          Math.abs(scale.scaleY - VISUAL_CONSTANTS.EXPECTED_HOVER_SCALE) <=
            VISUAL_CONSTANTS.HOVER_SCALE_TOLERANCE
        );
      })
      .toBe(true);

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.WIDGET_HOVER, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("captures light-warm history drawer expanded baseline", async ({ page }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);
    await openProjectContextMenu(page);
    await page.getByRole("menuitem", { name: VISUAL_CONSTANTS.VIEW_DRAWER_MENU_LABEL }).click();

    const drawer = page.getByRole("dialog", { name: VISUAL_CONSTANTS.DRAWER_ARIA });
    await expect(drawer).toBeVisible();
    const drawerBox = await drawer.boundingBox();
    expect(drawerBox).not.toBeNull();
    if (drawerBox !== null) {
      expect(Math.abs(drawerBox.width - VISUAL_CONSTANTS.DRAWER_WIDTH_PX)).toBeLessThanOrEqual(
        VISUAL_CONSTANTS.GEOMETRY_TOLERANCE_PX,
      );
      expect(drawerBox.y).toBeGreaterThanOrEqual(VISUAL_CONSTANTS.DRAWER_EDGE_OFFSET_PX - 1);
      expect(drawerBox.x + drawerBox.width).toBeLessThanOrEqual(
        VISUAL_CONSTANTS.VIEWPORT_WIDTH - VISUAL_CONSTANTS.DRAWER_EDGE_OFFSET_PX + 1,
      );
    }
    const radius = await drawer.evaluate((el) => window.getComputedStyle(el).borderRadius);
    expect(radius).toBe(VISUAL_CONSTANTS.OUTER_CORNER_RADIUS_CSS);

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.HISTORY_DRAWER, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("captures MacBook Pro 16-inch 1728x1117 desktop baseline", async ({ page }) => {
    await prepareVisualScene(
      page,
      VISUAL_CONSTANTS.PRESETS.LIGHT_WARM,
      VISUAL_CONSTANTS.MBP16_VIEWPORT_WIDTH,
      VISUAL_CONSTANTS.MBP16_VIEWPORT_HEIGHT,
    );
    await assertGlassGeometryAndSingleBlur(
      page,
      VISUAL_CONSTANTS.MBP16_VIEWPORT_WIDTH,
      VISUAL_CONSTANTS.MBP16_VIEWPORT_HEIGHT,
    );

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.MBP16_1728, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("captures 2K external display 2560x1440 desktop baseline", async ({ page }) => {
    await prepareVisualScene(
      page,
      VISUAL_CONSTANTS.PRESETS.DARK_WAVE,
      VISUAL_CONSTANTS.DISPLAY_2K_VIEWPORT_WIDTH,
      VISUAL_CONSTANTS.DISPLAY_2K_VIEWPORT_HEIGHT,
    );
    await assertGlassGeometryAndSingleBlur(
      page,
      VISUAL_CONSTANTS.DISPLAY_2K_VIEWPORT_WIDTH,
      VISUAL_CONSTANTS.DISPLAY_2K_VIEWPORT_HEIGHT,
    );
    await expect(page.locator("html")).toHaveAttribute("data-appearance", "dark");

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.DISPLAY_2K_2560, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("verifies redlines #21-#23 native cursor specular isolation and live copy confirmation", async ({
    page,
  }) => {
    await page.emulateMedia({ reducedMotion: "no-preference" });
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);
    await assertNativePointerSpecularIsolation(page);

    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.DARK_WAVE);
    await assertNativePointerSpecularIsolation(page);
    await assertQuickNoteFullBleedAndBriefMeta(page);

    const portCopyBtn = page.getByRole("button", {
      name: VISUAL_CONSTANTS.DEV_PORT_FIRST_COPY_ARIA,
    });
    await portCopyBtn.click();
    await expect(portCopyBtn).toHaveAttribute(VISUAL_CONSTANTS.DATA_COPIED_ATTR, "true");
    await expect(portCopyBtn).toHaveClass(new RegExp(VISUAL_CONSTANTS.COPIED_BTN_CLASS));
  });
});

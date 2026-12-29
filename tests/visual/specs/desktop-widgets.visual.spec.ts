// 执行 10 组 Apple Liquid Glass 亮暗壁纸、无障碍、菜单编辑、抽屉、悬浮与三分辨率视觉回归测试。
import { type Page, expect, test } from "@playwright/test";
import { VISUAL_CONSTANTS } from "../constants";

/** 打开指定视觉验收预设与分辨率视口并等待字体、布局与 5 张小组件稳定渲染。 */
async function prepareVisualScene(
  page: Page,
  presetUrl: string,
  width: number = VISUAL_CONSTANTS.VIEWPORT_WIDTH,
  height: number = VISUAL_CONSTANTS.VIEWPORT_HEIGHT,
): Promise<void> {
  await page.setViewportSize({ width, height });
  await page.goto(presetUrl);
  await expect(page.locator("[data-widget-id]")).toHaveCount(
    VISUAL_CONSTANTS.EXPECTED_WIDGET_COUNT,
  );
  await page.evaluate(async () => {
    await document.fonts.ready;
    await new Promise<void>((resolve) => {
      window.requestAnimationFrame(() => window.requestAnimationFrame(() => resolve()));
    });
  });
}

/** 核验当前画面全部外层玻璃卡片均满足 22px 圆角、无越界无重叠且内部零嵌套 backdrop-filter。 */
async function assertGlassGeometryAndSingleBlur(
  page: Page,
  viewportWidth: number = VISUAL_CONSTANTS.VIEWPORT_WIDTH,
  viewportHeight: number = VISUAL_CONSTANTS.VIEWPORT_HEIGHT,
): Promise<void> {
  const result = await page.evaluate(() => {
    const cards = Array.from(document.querySelectorAll<HTMLElement>(".sd-glass-subtle"));
    const radii = cards.map((card) => window.getComputedStyle(card).borderRadius);
    const rects = Array.from(document.querySelectorAll<HTMLElement>("[data-widget-id]")).map(
      (el) => {
        const box = el.getBoundingClientRect();
        return { x: box.x, y: box.y, width: box.width, height: box.height };
      },
    );
    let nestedBlur = 0;
    for (const card of cards) {
      for (const child of Array.from(card.querySelectorAll("*"))) {
        const filter = window.getComputedStyle(child).backdropFilter;
        if (filter && filter !== "none") {
          nestedBlur += 1;
        }
      }
    }
    return { count: cards.length, radii, rects, nestedBlur };
  });
  expect(result.count).toBe(VISUAL_CONSTANTS.EXPECTED_WIDGET_COUNT);
  for (const radius of result.radii) {
    expect(radius).toBe(VISUAL_CONSTANTS.OUTER_CORNER_RADIUS_CSS);
  }
  expect(result.nestedBlur).toBe(0);
  assertNonOverlappingInBounds(result.rects, viewportWidth, viewportHeight);
}

/** 核验全部小组件矩形均位于当前视口边界内且两两互不重叠。 */
function assertNonOverlappingInBounds(
  rects: readonly { x: number; y: number; width: number; height: number }[],
  viewportWidth: number,
  viewportHeight: number,
): void {
  for (const rect of rects) {
    expect(rect.x).toBeGreaterThanOrEqual(0);
    expect(rect.y).toBeGreaterThanOrEqual(0);
    expect(rect.x + rect.width).toBeLessThanOrEqual(viewportWidth);
    expect(rect.y + rect.height).toBeLessThanOrEqual(viewportHeight);
  }
  for (let i = 0; i < rects.length; i += 1) {
    for (let j = i + 1; j < rects.length; j += 1) {
      const a = rects[i];
      const b = rects[j];
      if (a !== undefined && b !== undefined) {
        const overlaps =
          a.x < b.x + b.width &&
          a.x + a.width > b.x &&
          a.y < b.y + b.height &&
          a.y + a.height > b.y;
        expect(overlaps).toBe(false);
      }
    }
  }
}

/** 核验开启降低透明度时全部玻璃表面关闭实时模糊并切为不透明实面。 */
async function assertReducedTransparencyOpaque(page: Page): Promise<void> {
  const surfaces = await page.evaluate(() => {
    const cards = Array.from(document.querySelectorAll<HTMLElement>(".sd-glass-subtle"));
    return cards.map((card) => {
      const style = window.getComputedStyle(card);
      return { bg: style.backgroundColor, blur: style.backdropFilter };
    });
  });
  expect(surfaces).toHaveLength(VISUAL_CONSTANTS.EXPECTED_WIDGET_COUNT);
  for (const surface of surfaces) {
    expect(surface.blur).toBe("none");
    expect(extractCssAlpha(surface.bg)).toBe(1);
  }
}

/** 解析 CSS rgba、rgb 或 color(srgb ...) 背景字符串中的不透明度数值。 */
function extractCssAlpha(cssColor: string): number {
  const rgbaMatch = /^rgba\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*,\s*([0-9.]+)\s*\)$/.exec(cssColor);
  if (rgbaMatch !== null && rgbaMatch[1] !== undefined) {
    return Number(rgbaMatch[1]);
  }
  const slashAlphaMatch = /\/\s*([0-9.]+)\s*\)$/.exec(cssColor);
  if (slashAlphaMatch !== null && slashAlphaMatch[1] !== undefined) {
    return Number(slashAlphaMatch[1]);
  }
  return 1;
}

/** 从计算样式 matrix 字符串解析水平与垂直缩放系数。 */
function parseTransformScale(transform: string): { scaleX: number; scaleY: number } | null {
  const match = /^matrix\(([^,]+),\s*([^,]+),\s*([^,]+),\s*([^,]+),/.exec(transform);
  if (match === null || match[1] === undefined || match[4] === undefined) {
    return null;
  }
  const scaleX = Number(match[1]);
  const scaleY = Number(match[4]);
  return Number.isFinite(scaleX) && Number.isFinite(scaleY) ? { scaleX, scaleY } : null;
}

test.describe("Apple Liquid Glass visual regression baselines", () => {
  test("captures light-warm desktop baseline with high-transparency clear glass", async ({
    page,
  }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);
    await assertGlassGeometryAndSingleBlur(page);

    const firstCardBg = await page
      .locator(".sd-glass-subtle")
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
    const projectCard = page.getByLabel(VISUAL_CONSTANTS.PROJECT_WIDGET_ARIA);
    await projectCard.click({
      button: "right",
      position: {
        x: VISUAL_CONSTANTS.MENU_ANCHOR_OFFSET_X,
        y: VISUAL_CONSTANTS.MENU_ANCHOR_OFFSET_Y,
      },
    });

    const menu = page.getByRole("menu");
    await expect(menu).toBeVisible();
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

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.CONTEXT_MENU, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("captures light-warm desktop edit mode baseline with done pill, lock badges, and arc handles", async ({
    page,
  }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);
    const projectCard = page.getByLabel(VISUAL_CONSTANTS.PROJECT_WIDGET_ARIA);
    await projectCard.click({
      button: "right",
      position: {
        x: VISUAL_CONSTANTS.MENU_ANCHOR_OFFSET_X,
        y: VISUAL_CONSTANTS.MENU_ANCHOR_OFFSET_Y,
      },
    });
    await page.getByRole("menuitem", { name: VISUAL_CONSTANTS.EDIT_DESKTOP_MENU_LABEL }).click();

    const donePill = page.getByRole("button", { name: VISUAL_CONSTANTS.EDIT_DONE_ARIA });
    await expect(donePill).toBeVisible();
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
    const projectCard = page.getByLabel(VISUAL_CONSTANTS.PROJECT_WIDGET_ARIA);
    await projectCard.click({
      button: "right",
      position: {
        x: VISUAL_CONSTANTS.MENU_ANCHOR_OFFSET_X,
        y: VISUAL_CONSTANTS.MENU_ANCHOR_OFFSET_Y,
      },
    });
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
});

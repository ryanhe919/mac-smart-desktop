// 在真实浏览器中端到端验证小组件缩放形变、AI 重排滑行、退出幽灵、浮层对称退场与减动效零延迟降级。
import { type Page, expect, test } from "@playwright/test";
import { E2E_CONSTANTS } from "./constants";
import {
  type BoxRect,
  type BrowserMockBridge,
  boxesOverlap,
  openLightWarmDesktop,
  performMouseDrag,
  requireBoundingBox,
  setMockWindowMode,
} from "./helpers";
import { E2E_MOTION_CONSTANTS } from "./motionConstants";
import { installMotionTelemetry, readMotionTelemetry } from "./motionTelemetry";

/** 断言当前桌面全部活跃小组件均位于视口内且两两互不重叠。 */
async function assertNoWidgetOverlaps(page: Page, expectedCount: number): Promise<void> {
  const shells = page.locator("[data-widget-id]");
  await expect(shells).toHaveCount(expectedCount);
  const boxes: BoxRect[] = [];
  for (let idx = 0; idx < expectedCount; idx += 1) {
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
}

/** 通过右键上下文菜单切换活跃项目舱的目标尺寸预设并等待落稳。 */
async function switchProjectSizePreset(page: Page, sizeLabel: string): Promise<BoxRect> {
  const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
  const projectCard = page.getByLabel(E2E_CONSTANTS.PROJECT_WIDGET_ARIA);
  await projectCard.click({ button: "right" });
  const menu = page.getByRole("menu");
  await expect(menu).toBeVisible();
  await menu.getByRole("menuitemradio", { name: sizeLabel, exact: true }).click();
  await expect(projectShell.locator(E2E_MOTION_CONSTANTS.MOTION_SELECTOR)).toHaveAttribute(
    "data-widget-motion",
    E2E_MOTION_CONSTANTS.NONE_MOTION_KIND,
  );
  return requireBoundingBox(projectShell);
}

/** 进入编辑态将端口雷达拖离右轨并解锁以准备 AI 美化重排。 */
async function scrambleAndUnlockPorts(page: Page): Promise<BoxRect> {
  await page.getByLabel(E2E_CONSTANTS.PROJECT_WIDGET_ARIA).click({ button: "right" });
  await page.getByRole("menuitem", { name: E2E_CONSTANTS.EDIT_DESKTOP_MENU_LABEL }).click();
  const portsShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`);
  const originalBox = await requireBoundingBox(portsShell);
  await performMouseDrag(
    page,
    originalBox.x + originalBox.width / 2,
    originalBox.y + originalBox.height / 2,
    originalBox.x - E2E_CONSTANTS.SCRAMBLE_DRAG_OFFSET_PX,
    originalBox.y + E2E_CONSTANTS.SCRAMBLE_DRAG_OFFSET_PX,
  );
  await portsShell.getByRole("button", { name: E2E_CONSTANTS.UNLOCK_BADGE_ARIA }).click();
  await expect(portsShell).toHaveAttribute("data-locked", "false");
  await expect(portsShell.locator(E2E_MOTION_CONSTANTS.MOTION_SELECTOR)).toHaveAttribute(
    "data-widget-motion",
    E2E_MOTION_CONSTANTS.NONE_MOTION_KIND,
  );
  return originalBox;
}

test.describe("Widget fluid motion and symmetric overlay transitions E2E", () => {
  test.use({ reducedMotion: "no-preference" });

  test("triggers resize FLIP motion on S/M/L preset switches and settles without overlaps", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await installMotionTelemetry(page);
    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const largeBox = await requireBoundingBox(projectShell);

    const mediumBox = await switchProjectSizePreset(page, E2E_CONSTANTS.SIZE_MEDIUM_LABEL);
    expect(largeBox.height - mediumBox.height).toBeGreaterThanOrEqual(
      E2E_CONSTANTS.MIN_RESIZE_HEIGHT_SHRINK_PX,
    );

    const telemetry = await readMotionTelemetry(page);
    expect(telemetry.motionAttrs).toContainEqual({
      widgetId: E2E_CONSTANTS.PROJECT_WIDGET_ID,
      kind: E2E_MOTION_CONSTANTS.RESIZE_MOTION_KIND,
    });
    expect(
      telemetry.animations.some(
        (entry) =>
          entry.widgetId === E2E_CONSTANTS.PROJECT_WIDGET_ID &&
          entry.isMotionContainer &&
          entry.keyframeCount === E2E_MOTION_CONSTANTS.EXPECTED_SAMPLED_KEYFRAMES &&
          entry.duration === E2E_MOTION_CONSTANTS.EXPECTED_RESIZE_DURATION_MS,
      ),
    ).toBe(true);
    expect(
      telemetry.animations.some(
        (entry) =>
          entry.widgetId === E2E_CONSTANTS.PROJECT_WIDGET_ID &&
          entry.isContentFrame &&
          entry.keyframeCount === E2E_MOTION_CONSTANTS.EXPECTED_SAMPLED_KEYFRAMES &&
          entry.duration === E2E_MOTION_CONSTANTS.EXPECTED_RESIZE_DURATION_MS,
      ),
    ).toBe(true);

    const smallBox = await switchProjectSizePreset(page, E2E_CONSTANTS.SIZE_SMALL_LABEL);
    expect(mediumBox.width - smallBox.width).toBeGreaterThanOrEqual(
      E2E_MOTION_CONSTANTS.MIN_WIDTH_SHRINK_PX,
    );
    await assertNoWidgetOverlaps(page, E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);

    const restoredLargeBox = await switchProjectSizePreset(page, E2E_CONSTANTS.SIZE_LARGE_LABEL);
    expect(Math.abs(restoredLargeBox.height - largeBox.height)).toBeLessThanOrEqual(
      E2E_CONSTANTS.RAIL_ALIGN_TOLERANCE_PX,
    );
    await assertNoWidgetOverlaps(page, E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);
  });

  test("triggers 380ms reflow translation when AI beautify realigns scrambled widgets", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    const originalBox = await scrambleAndUnlockPorts(page);
    await installMotionTelemetry(page);

    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_BEAUTIFY_ARIA }).click();
    await expect(page.getByRole("status")).toContainText(E2E_CONSTANTS.EXPECTED_REVIEW_SCORE_TEXT);
    const portsShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`);
    await expect(portsShell.locator(E2E_MOTION_CONSTANTS.MOTION_SELECTOR)).toHaveAttribute(
      "data-widget-motion",
      E2E_MOTION_CONSTANTS.NONE_MOTION_KIND,
    );

    const telemetry = await readMotionTelemetry(page);
    expect(telemetry.motionAttrs).toContainEqual({
      widgetId: E2E_CONSTANTS.DEV_PORTS_WIDGET_ID,
      kind: E2E_MOTION_CONSTANTS.REFLOW_MOTION_KIND,
    });
    expect(
      telemetry.animations.some(
        (entry) =>
          entry.widgetId === E2E_CONSTANTS.DEV_PORTS_WIDGET_ID &&
          entry.isMotionContainer &&
          entry.keyframeCount === E2E_MOTION_CONSTANTS.EXPECTED_TRANSLATE_KEYFRAMES &&
          entry.duration === E2E_MOTION_CONSTANTS.EXPECTED_REFLOW_DURATION_MS,
      ),
    ).toBe(true);

    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DONE_ARIA }).click();
    const settledBox = await requireBoundingBox(portsShell);
    expect(Math.abs(settledBox.x - originalBox.x)).toBeLessThanOrEqual(
      E2E_CONSTANTS.RAIL_ALIGN_TOLERANCE_PX,
    );
    await assertNoWidgetOverlaps(page, E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);
  });

  test("shows brief inert exiting ghost on archive while dropping active widget count immediately", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await installMotionTelemetry(page);

    await page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`).click({
      button: "right",
    });
    await page.getByRole("menuitem", { name: E2E_CONSTANTS.ARCHIVE_MENU_LABEL }).click();

    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_MOTION_CONSTANTS.EXPECTED_ACTIVE_AFTER_ARCHIVE,
    );
    await expect(page.locator(E2E_MOTION_CONSTANTS.EXIT_GHOST_SELECTOR)).toHaveCount(0);

    const telemetry = await readMotionTelemetry(page);
    expect(telemetry.exitGhosts.length).toBeGreaterThanOrEqual(1);
    expect(telemetry.exitGhosts[0]).toEqual({
      ariaHidden: "true",
      hasWidgetId: false,
      hasHitRegion: false,
      hasSubtleGlass: false,
      hasIframe: false,
      activeWidgetCount: E2E_MOTION_CONSTANTS.EXPECTED_ACTIVE_AFTER_ARCHIVE,
    });
  });

  test("plays symmetric exits and unmounts cleanly for context menu, history drawer, and HUD", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await installMotionTelemetry(page);

    await page.getByLabel(E2E_CONSTANTS.PROJECT_WIDGET_ARIA).click({ button: "right" });
    await expect(page.getByRole("menu")).toBeVisible();
    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(page.getByRole("menu")).toHaveCount(0);
    await expect(page.locator(E2E_MOTION_CONSTANTS.OVERLAY_EXIT_SELECTOR)).toHaveCount(0);

    await page.getByLabel(E2E_CONSTANTS.PROJECT_WIDGET_ARIA).click({ button: "right" });
    await page.getByRole("menuitem", { name: E2E_CONSTANTS.EDIT_DESKTOP_MENU_LABEL }).click();
    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DRAWER_ARIA }).click();
    const drawer = page.getByRole("dialog", { name: E2E_CONSTANTS.HISTORY_DRAWER_ARIA });
    await expect(drawer).toBeVisible();
    await drawer.getByRole("button", { name: E2E_MOTION_CONSTANTS.DRAWER_CLOSE_ARIA }).click();
    await expect(drawer).toHaveCount(0);
    await expect(page.locator(E2E_MOTION_CONSTANTS.OVERLAY_EXIT_SELECTOR)).toHaveCount(0);
    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DONE_ARIA }).click();

    await setMockWindowMode(page, "hud");
    await expect(page.getByLabel(E2E_CONSTANTS.PROMPT_BAR_ARIA)).toBeVisible();
    await setMockWindowMode(page, "desktop");
    await expect(page.getByLabel(E2E_CONSTANTS.PROMPT_BAR_ARIA)).toHaveCount(0);
    await expect(page.locator(E2E_MOTION_CONSTANTS.OVERLAY_EXIT_SELECTOR)).toHaveCount(0);

    const telemetry = await readMotionTelemetry(page);
    for (const kind of [
      E2E_MOTION_CONSTANTS.OVERLAY_KIND_CONTEXT_MENU,
      E2E_MOTION_CONSTANTS.OVERLAY_KIND_DRAWER,
      E2E_MOTION_CONSTANTS.OVERLAY_KIND_HUD_BACKDROP,
      E2E_MOTION_CONSTANTS.OVERLAY_KIND_PROMPT_BAR,
    ]) {
      expect(telemetry.overlayExits).toContainEqual({
        kind,
        ariaHidden: "true",
        role: null,
        ariaLabel: null,
        hitRegion: null,
        isOpenDialog: false,
      });
    }
  });
});

test.describe("Widget motion reducedMotion zero-delay degradation E2E", () => {
  test.use({ reducedMotion: "reduce" });

  test("skips all FLIP animations, exit ghosts, and overlay exit delays when reducedMotion is active", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await page.evaluate(() => {
      const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
        .__SD_MOCK_BRIDGE__;
      controls?.setTheme({ reducedMotion: true });
    });
    await installMotionTelemetry(page);

    const beforeBox = await requireBoundingBox(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`),
    );
    const afterBox = await switchProjectSizePreset(page, E2E_CONSTANTS.SIZE_MEDIUM_LABEL);
    expect(beforeBox.height - afterBox.height).toBeGreaterThanOrEqual(
      E2E_CONSTANTS.MIN_RESIZE_HEIGHT_SHRINK_PX,
    );

    await scrambleAndUnlockPorts(page);
    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_BEAUTIFY_ARIA }).click();
    await expect(page.getByRole("status")).toContainText(E2E_CONSTANTS.EXPECTED_REVIEW_SCORE_TEXT);
    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DRAWER_ARIA }).click();
    const drawer = page.getByRole("dialog", { name: E2E_CONSTANTS.HISTORY_DRAWER_ARIA });
    await drawer.getByRole("button", { name: E2E_MOTION_CONSTANTS.DRAWER_CLOSE_ARIA }).click();
    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DONE_ARIA }).click();

    await setMockWindowMode(page, "hud");
    await setMockWindowMode(page, "desktop");
    await page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`).click({
      button: "right",
    });
    await page.getByRole("menuitem", { name: E2E_CONSTANTS.ARCHIVE_MENU_LABEL }).click();
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_MOTION_CONSTANTS.EXPECTED_ACTIVE_AFTER_ARCHIVE,
    );

    const telemetry = await readMotionTelemetry(page);
    expect(telemetry.animations).toHaveLength(0);
    expect(telemetry.exitGhosts).toHaveLength(0);
    expect(telemetry.overlayExits).toHaveLength(0);
  });
});

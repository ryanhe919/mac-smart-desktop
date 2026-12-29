// 验证纯净原生桌面布局、双击打开 Finder、便签保存、右键菜单切尺寸与编辑态拖拽缩放。
import { type Locator, type Page, expect, test } from "@playwright/test";
import { E2E_CONSTANTS } from "./constants";

/** 浏览器 Mock Bridge 上报的单个热区几何结构。 */
interface MockHitRegion {
  x: number;
  y: number;
  width: number;
  height: number;
  id?: string;
  cornerRadius?: number;
  glassStyle?: string;
  tintColor?: string;
  isHovered?: boolean;
}

/** 浏览器 Mock Bridge 最近一次记录的安全动作条目结构。 */
interface MockActionRecord {
  widgetId: string;
  action: {
    type: string;
    filePath?: string;
    directoryPath?: string;
  };
}

/** 浏览器窗口暴露的 Mock Bridge 观测接口子集。 */
interface BrowserMockBridge {
  getLastAction: () => MockActionRecord | null;
  getLastHitRegions: () => { regions: MockHitRegion[]; isDragging: boolean };
  setTheme: (patch: Record<string, unknown>) => void;
}

/** 边界框平面矩形结构。 */
interface BoxRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** 打开亮色温暖壁纸预设并等待 5 张桌面小组件完整渲染就绪。 */
async function openLightWarmDesktop(page: Page): Promise<void> {
  await page.goto(E2E_CONSTANTS.LIGHT_WARM_URL);
  await expect(page.locator("[data-widget-id]")).toHaveCount(E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);
  await expect(page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`)).toBeVisible();
}

/** 获取定位器当前非空边界框并在不可见时抛出断言错误。 */
async function requireBoundingBox(locator: Locator): Promise<BoxRect> {
  const box = await locator.boundingBox();
  expect(box).not.toBeNull();
  if (box === null) {
    throw new Error("Expected element to have a visible bounding box");
  }
  return box;
}

/** 判断两个视口矩形是否存在非零面积重叠。 */
function boxesOverlap(a: BoxRect, b: BoxRect): boolean {
  return a.x < b.x + b.width && a.x + a.width > b.x && a.y < b.y + b.height && a.y + a.height > b.y;
}

/** 从浏览器窗口 Mock Bridge 读取最新一次记录的安全动作。 */
async function readLastMockAction(page: Page): Promise<MockActionRecord | null> {
  return page.evaluate(() => {
    const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
      .__SD_MOCK_BRIDGE__;
    return controls === undefined ? null : controls.getLastAction();
  });
}

/** 从浏览器窗口 Mock Bridge 读取最新一次上报的热区集合。 */
async function readLastHitRegions(page: Page): Promise<MockHitRegion[]> {
  return page.evaluate(() => {
    const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
      .__SD_MOCK_BRIDGE__;
    return controls === undefined ? [] : controls.getLastHitRegions().regions;
  });
}

/** 等待项目舱热区同步至目标悬浮态并返回匹配的完整热区对象。 */
async function waitForProjectHitRegion(page: Page, expectedHovered: boolean): Promise<MockHitRegion> {
  await expect
    .poll(async () =>
      (await readLastHitRegions(page)).find((item) => item.id === E2E_CONSTANTS.PROJECT_WIDGET_ID),
    )
    .toMatchObject({
      id: E2E_CONSTANTS.PROJECT_WIDGET_ID,
      tintColor: E2E_CONSTANTS.PROJECT_PODS_TINT_HEX,
      isHovered: expectedHovered,
    });
  const matched = (await readLastHitRegions(page)).find(
    (item) => item.id === E2E_CONSTANTS.PROJECT_WIDGET_ID,
  );
  if (matched === undefined) {
    throw new Error("Expected project widget HitRegion to be present");
  }
  return matched;
}

/** 从浏览器计算样式 matrix 字符串解析 X 与 Y 缩放系数。 */
function parseMatrixScale(transform: string): { scaleX: number; scaleY: number } | null {
  const match = /^matrix\(([^,]+),\s*([^,]+),\s*([^,]+),\s*([^,]+),/.exec(transform);
  if (match === null || match[1] === undefined || match[4] === undefined) {
    return null;
  }
  const scaleX = Number(match[1]);
  const scaleY = Number(match[4]);
  return Number.isFinite(scaleX) && Number.isFinite(scaleY) ? { scaleX, scaleY } : null;
}

/** 使用真实鼠标指针事件将指定起点平滑拖拽至终点。 */
async function performMouseDrag(
  page: Page,
  startX: number,
  startY: number,
  endX: number,
  endY: number,
): Promise<void> {
  await page.mouse.move(startX, startY);
  await page.mouse.down();
  await page.mouse.move(endX, endY, { steps: E2E_CONSTANTS.MOUSE_DRAG_STEPS });
  await page.mouse.up();
}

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

  test("triggers reveal_in_finder on project double-click and persists quick note edits", async ({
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
          type: "reveal_in_finder",
          filePath: E2E_CONSTANTS.PRIMARY_PROJECT_PATH,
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
});

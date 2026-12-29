// 验证一句话生成 Schema 与隔离沙箱微组件、严苛沙箱隔离、锁定不可变契约、右键微调与纯净桌面红线。
import { type Page, expect, test } from "@playwright/test";
import { E2E_CONSTANTS } from "./constants";
import {
  type BoxRect,
  boxesOverlap,
  openLightWarmDesktop,
  performMouseDrag,
  readLastMockAction,
  requireBoundingBox,
  setMockWindowMode,
  submitPromptInBar,
} from "./helpers";

/** 捕获单个已锁定小组件的网格坐标、像素边界框与内容快照以便回归比对。 */
interface LockedWidgetSnapshot {
  id: string;
  gridColumn: string;
  gridRow: string;
  box: BoxRect;
  content: string;
}

/** 采集当前桌面全部已锁定小组件的坐标、尺寸与正文快照列表。 */
async function captureLockedSnapshots(page: Page): Promise<LockedWidgetSnapshot[]> {
  const lockedShells = page.locator('[data-widget-id][data-locked="true"]');
  const count = await lockedShells.count();
  const snapshots: LockedWidgetSnapshot[] = [];
  for (let idx = 0; idx < count; idx += 1) {
    const shell = lockedShells.nth(idx);
    const id = (await shell.getAttribute("data-widget-id")) ?? "";
    const box = await requireBoundingBox(shell);
    const metrics = await shell.evaluate((el) => {
      const htmlEl = el as HTMLElement;
      const textarea = htmlEl.querySelector("textarea");
      return {
        gridColumn: htmlEl.style.gridColumn,
        gridRow: htmlEl.style.gridRow,
        content: textarea !== null ? textarea.value : htmlEl.innerText,
      };
    });
    snapshots.push({ id, box, ...metrics });
  }
  return snapshots;
}

/** 断言所有先前捕获的已锁定小组件在多轮新增排布后坐标、尺寸、锁态与内容完全不变。 */
async function assertLockedSnapshotsUnchanged(
  page: Page,
  expectedList: readonly LockedWidgetSnapshot[],
): Promise<void> {
  for (const expected of expectedList) {
    const shell = page.locator(`[data-widget-id="${expected.id}"]`);
    await expect(shell).toBeVisible();
    await expect(shell).toHaveAttribute("data-locked", "true");
    const afterBox = await requireBoundingBox(shell);
    expect(Math.abs(afterBox.x - expected.box.x)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );
    expect(Math.abs(afterBox.y - expected.box.y)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );
    expect(Math.abs(afterBox.width - expected.box.width)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );
    expect(Math.abs(afterBox.height - expected.box.height)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );
    const afterMetrics = await shell.evaluate((el) => {
      const htmlEl = el as HTMLElement;
      const textarea = htmlEl.querySelector("textarea");
      return {
        gridColumn: htmlEl.style.gridColumn,
        gridRow: htmlEl.style.gridRow,
        content: textarea !== null ? textarea.value : htmlEl.innerText,
      };
    });
    expect(afterMetrics.gridColumn).toBe(expected.gridColumn);
    expect(afterMetrics.gridRow).toBe(expected.gridRow);
    expect(afterMetrics.content).toBe(expected.content);
  }
}

test.describe("SmartDesktop Smart Prompt Bar and Sandbox Micro-Widgets E2E", () => {
  test("generates schema and sandbox widgets in HUD, verifies Liquid Glass inheritance and strict CSP/DOM isolation", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await setMockWindowMode(page, "hud");

    await submitPromptInBar(page, E2E_CONSTANTS.PROMPT_NOTE_TEXT);
    await submitPromptInBar(page, E2E_CONSTANTS.PROMPT_BLOCKS_TEXT);
    await submitPromptInBar(page, E2E_CONSTANTS.PROMPT_SANDBOX_TEXT);
    await setMockWindowMode(page, "desktop");

    const sandboxShell = page.locator(
      `[data-widget-id="${E2E_CONSTANTS.PROMPT_SANDBOX_WIDGET_ID}"]`,
    );
    await expect(sandboxShell).toBeVisible();
    const iframe = sandboxShell.locator("iframe");
    await expect(iframe).toHaveAttribute("sandbox", E2E_CONSTANTS.EXPECTED_SANDBOX_ATTR);

    const frame = sandboxShell.frameLocator("iframe");
    await expect(frame.locator("#sd-metric")).toHaveText(E2E_CONSTANTS.EXPECTED_COUNTDOWN_TEXT);
    await expect(frame.locator("#sd-date")).toHaveText(E2E_CONSTANTS.EXPECTED_SANDBOX_DATE);

    const visualAndSecurity = await frame
      .locator("body")
      .evaluate(async (bodyEl, blockedUrl: string) => {
        const root = document.documentElement;
        const bodyBg = window.getComputedStyle(bodyEl).backgroundColor;
        const accent = window.getComputedStyle(root).getPropertyValue("--sd-accent").trim();
        let hostDomBlocked = false;
        try {
          const hostTitle = window.parent.document.title;
          hostDomBlocked = hostTitle === "__unreachable__";
        } catch {
          hostDomBlocked = true;
        }
        let fetchBlocked = false;
        try {
          await window.fetch(blockedUrl);
        } catch {
          fetchBlocked = true;
        }
        return {
          appearance: root.dataset.appearance,
          bodyBg,
          accent,
          hostDomBlocked,
          fetchBlocked,
        };
      }, E2E_CONSTANTS.SANDBOX_BLOCKED_FETCH_URL);

    expect(visualAndSecurity.appearance).toBe("light");
    expect(visualAndSecurity.bodyBg).toBe("rgba(0, 0, 0, 0)");
    expect(visualAndSecurity.accent.length).toBeGreaterThan(0);
    expect(visualAndSecurity.hostDomBlocked).toBe(true);
    expect(visualAndSecurity.fetchBlocked).toBe(true);

    await frame.locator("#sd-copy").click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.PROMPT_SANDBOX_WIDGET_ID,
        action: { type: "copy_text" },
      });
  });

  test("preserves all locked widgets 100% immutable across multi-round prompt creations and evictions", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const devPortsCard = page.locator(
      `[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"] section`,
    );
    await devPortsCard.click({ button: "right" });
    await page.getByRole("menuitem", { name: E2E_CONSTANTS.LOCK_POSITION_MENU_LABEL }).click();
    await expect(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`),
    ).toHaveAttribute("data-locked", "true");

    const lockedBefore = await captureLockedSnapshots(page);
    expect(lockedBefore.length).toBe(3);

    await setMockWindowMode(page, "hud");
    for (const promptText of E2E_CONSTANTS.LOCK_STRESS_PROMPTS) {
      await submitPromptInBar(page, promptText);
    }
    await setMockWindowMode(page, "desktop");

    await assertLockedSnapshotsUnchanged(page, lockedBefore);
  });

  test("tweaks a locked widget in place via context menu without moving coordinates or unlocking", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const noteShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID}"]`);
    await expect(noteShell).toHaveAttribute("data-locked", "true");
    const beforeBox = await requireBoundingBox(noteShell);
    const beforeGrid = await noteShell.evaluate((el) => {
      const htmlEl = el as HTMLElement;
      return { col: htmlEl.style.gridColumn, row: htmlEl.style.gridRow };
    });

    await noteShell.locator("section").click({ button: "right" });
    await page.getByRole("menuitem", { name: E2E_CONSTANTS.TWEAK_PROMPT_MENU_LABEL }).click();
    await submitPromptInBar(page, E2E_CONSTANTS.TWEAK_NOTE_NEW_CONTENT);

    await expect(noteShell.locator("textarea")).toHaveValue(E2E_CONSTANTS.TWEAK_NOTE_NEW_CONTENT);
    await expect(noteShell).toHaveAttribute("data-locked", "true");
    const afterBox = await requireBoundingBox(noteShell);
    const afterGrid = await noteShell.evaluate((el) => {
      const htmlEl = el as HTMLElement;
      return { col: htmlEl.style.gridColumn, row: htmlEl.style.gridRow };
    });
    expect(afterGrid).toEqual(beforeGrid);
    expect(Math.abs(afterBox.x - beforeBox.x)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );
    expect(Math.abs(afterBox.y - beforeBox.y)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );
    expect(Math.abs(afterBox.width - beforeBox.width)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );
    expect(Math.abs(afterBox.height - beforeBox.height)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );
  });

  test("enforces pure desktop redline with zero Smart Prompt Bar remnants after exiting HUD", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    const promptBar = page.getByLabel(E2E_CONSTANTS.PROMPT_BAR_ARIA);
    await expect(promptBar).toHaveCount(0);

    await setMockWindowMode(page, "hud");
    await expect(promptBar).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(page.locator('[data-window-mode="desktop"]')).toBeVisible();
    await expect(promptBar).toHaveCount(0);
    await expect(page.locator(".sd-prompt-suggestion-chip")).toHaveCount(0);
  });

  test("rearranges desktop via HUD assistant and edit partial beautify while enforcing lock retention and AI-unlocked invariant", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    const expectedLocks = buildExpectedLockMap([
      E2E_CONSTANTS.PROJECT_WIDGET_ID,
      E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID,
    ]);

    await setMockWindowMode(page, "hud");
    await submitPromptInBar(page, E2E_CONSTANTS.AI_REARRANGE_PROMPT);

    const threadPanel = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA);
    await expect(threadPanel).toBeVisible();
    await expect(threadPanel).toContainText(E2E_CONSTANTS.EXPECTED_REVIEW_SCORE_TEXT);
    await setMockWindowMode(page, "desktop");
    await assertCleanBentoLayout(page, expectedLocks);

    await page.getByLabel(E2E_CONSTANTS.PROJECT_WIDGET_ARIA).click({ button: "right" });
    await page.getByRole("menuitem", { name: E2E_CONSTANTS.EDIT_DESKTOP_MENU_LABEL }).click();
    const lockedAnchorsBefore = await captureLockedSnapshots(page);
    expect(lockedAnchorsBefore.map((item) => item.id).sort()).toEqual([
      E2E_CONSTANTS.PROJECT_WIDGET_ID,
      E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID,
    ]);

    const portsBeforeBox = await scrambleAndUnlockDevPorts(page);
    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_BEAUTIFY_ARIA }).click();
    const editStatus = page.getByRole("status");
    await expect(editStatus).toBeVisible();
    await expect(editStatus).toContainText(E2E_CONSTANTS.EXPECTED_REVIEW_SCORE_TEXT);
    await page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DONE_ARIA }).click();

    await assertLockedSnapshotsUnchanged(page, lockedAnchorsBefore);
    const portsShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`);
    await expect(portsShell).toHaveAttribute("data-locked", "false");
    const restoredPortsBox = await requireBoundingBox(portsShell);
    expect(Math.abs(restoredPortsBox.x - portsBeforeBox.x)).toBeLessThanOrEqual(
      E2E_CONSTANTS.RAIL_ALIGN_TOLERANCE_PX,
    );
    expect(Math.abs(restoredPortsBox.y - portsBeforeBox.y)).toBeLessThanOrEqual(
      E2E_CONSTANTS.RAIL_ALIGN_TOLERANCE_PX,
    );
    await assertCleanBentoLayout(page, expectedLocks);
  });

  test("supports smooth Quick Look, Finder, and Copy clicks on 2x2 narrow InboxDockWidget", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    const inboxShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID}"]`);
    const firstCard = inboxShell.locator(`[data-inbox-id="${E2E_CONSTANTS.INBOX_FIRST_FILE_ID}"]`);
    await expect(firstCard).toBeVisible();

    await firstCard.getByRole("button", { name: E2E_CONSTANTS.INBOX_QUICK_LOOK_BTN_ARIA }).click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID,
        action: { type: "quick_look_file", filePath: E2E_CONSTANTS.INBOX_FIRST_FILE_PATH },
      });

    await firstCard.hover();
    const finderBtn = firstCard.getByRole("button", { name: E2E_CONSTANTS.INBOX_FINDER_BTN_ARIA });
    const copyBtn = firstCard.getByRole("button", { name: E2E_CONSTANTS.INBOX_COPY_BTN_ARIA });
    await expect(finderBtn).toBeVisible();
    await finderBtn.click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID,
        action: { type: "reveal_in_finder", filePath: E2E_CONSTANTS.INBOX_FIRST_FILE_PATH },
      });

    await firstCard.hover();
    await copyBtn.click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID,
        action: { type: "copy_text" },
      });
  });
});

/** 在编辑模式下将端口雷达拖离原位并解锁以便验证局部美化回位与未锁契约。 */
async function scrambleAndUnlockDevPorts(page: Page): Promise<BoxRect> {
  const portsShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`);
  const portsBeforeBox = await requireBoundingBox(portsShell);
  await performMouseDrag(
    page,
    portsBeforeBox.x + portsBeforeBox.width / 2,
    portsBeforeBox.y + portsBeforeBox.height / 2,
    portsBeforeBox.x - E2E_CONSTANTS.SCRAMBLE_DRAG_OFFSET_PX,
    portsBeforeBox.y + E2E_CONSTANTS.SCRAMBLE_DRAG_OFFSET_PX,
  );
  await portsShell.getByRole("button", { name: E2E_CONSTANTS.UNLOCK_BADGE_ARIA }).click();
  await expect(portsShell).toHaveAttribute("data-locked", "false");
  const scrambledBox = await requireBoundingBox(portsShell);
  expect(Math.abs(scrambledBox.x - portsBeforeBox.x)).toBeGreaterThan(
    E2E_CONSTANTS.DRAG_MOVE_MIN_SHIFT_X_PX,
  );
  return portsBeforeBox;
}

/** 根据预期已锁定组件标识列表构造五组件桌面锁定状态字典。 */
function buildExpectedLockMap(lockedIds: readonly string[]): Record<string, string> {
  const lockedSet = new Set(lockedIds);
  const map: Record<string, string> = {};
  for (const id of E2E_CONSTANTS.ALL_FIXTURE_WIDGET_IDS) {
    map[id] = lockedSet.has(id) ? "true" : "false";
  }
  return map;
}

/** 读取当前桌面全部活跃小组件的锁定状态字典供重排前后比对。 */
async function readWidgetLockMap(page: Page): Promise<Record<string, string>> {
  return page.evaluate(() => {
    const map: Record<string, string> = {};
    for (const el of Array.from(document.querySelectorAll("[data-widget-id]"))) {
      const id = el.getAttribute("data-widget-id");
      if (id !== null) {
        map[id] = el.getAttribute("data-locked") ?? "false";
      }
    }
    return map;
  });
}

/** 断言桌面保持 5 张无重复组件、全部锁态不变、零像素重叠且双轨符合 4-4-4 齐平基准。 */
async function assertCleanBentoLayout(
  page: Page,
  expectedLockMap: Record<string, string>,
): Promise<void> {
  const shells = page.locator("[data-widget-id]");
  await expect(shells).toHaveCount(E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);
  expect(await page.locator("body").innerText()).not.toContain(
    E2E_CONSTANTS.FORBIDDEN_DUPLICATE_OVERVIEW_TEXT,
  );
  expect(await readWidgetLockMap(page)).toEqual(expectedLockMap);

  const boxes: BoxRect[] = [];
  for (let idx = 0; idx < E2E_CONSTANTS.EXPECTED_WIDGET_COUNT; idx += 1) {
    boxes.push(await requireBoundingBox(shells.nth(idx)));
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

  const podsBox = await requireBoundingBox(
    page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`),
  );
  const briefBox = await requireBoundingBox(
    page.locator(`[data-widget-id="${E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID}"]`),
  );
  const portsBox = await requireBoundingBox(
    page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`),
  );
  const inboxBox = await requireBoundingBox(
    page.locator(`[data-widget-id="${E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID}"]`),
  );
  const noteBox = await requireBoundingBox(
    page.locator(`[data-widget-id="${E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID}"]`),
  );
  expect(Math.abs(podsBox.x - briefBox.x)).toBeLessThanOrEqual(
    E2E_CONSTANTS.RAIL_ALIGN_TOLERANCE_PX,
  );
  expect(Math.abs(podsBox.width - briefBox.width)).toBeLessThanOrEqual(
    E2E_CONSTANTS.RAIL_ALIGN_TOLERANCE_PX,
  );
  expect(Math.abs(portsBox.x - inboxBox.x)).toBeLessThanOrEqual(
    E2E_CONSTANTS.RAIL_ALIGN_TOLERANCE_PX,
  );
  expect(Math.abs(portsBox.x + portsBox.width - (noteBox.x + noteBox.width))).toBeLessThanOrEqual(
    E2E_CONSTANTS.RAIL_ALIGN_TOLERANCE_PX,
  );
}

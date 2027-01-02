// 验证对话收起琥珀提醒、桌面胶囊点击直达 HUD、逐级 Escape、编辑态隔离、沙箱右键与空桌面恢复全链路。
import { type Page, expect, test } from "@playwright/test";
import { E2E_CONSTANTS } from "./constants";
import {
  openLightWarmDesktop,
  readLastHitRegions,
  readLastMockAction,
  setMockWindowMode,
  submitPromptInBar,
} from "./helpers";
import { E2E_INTERACTION_CONSTANTS as IC } from "./interactionClosureConstants";

/** 在 HUD 中创建时钟并触发涉锁待确认清理以便复用对话与空桌面回归链路。 */
async function triggerLockedConfirmationInHud(page: Page): Promise<void> {
  await setMockWindowMode(page, "hud");
  await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_DESIGN_CLOCK_PROMPT);
  await expect(page.locator(E2E_CONSTANTS.ASSISTANT_CLOCK_SELECTOR)).toHaveCount(1);
  await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_KEEP_CLOCK_PROMPT);
  const thread = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA, { exact: true });
  await expect(thread.locator(".sd-locked-confirm-card")).toBeVisible();
}

/** 通过右键菜单打开目标组件的样式工坊并验证点击外部捕获层关闭。 */
async function verifyStyleStudioClickOutside(page: Page): Promise<void> {
  const projectCard = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
  await projectCard.click({ button: "right" });
  await page
    .getByRole("menuitem", { name: IC.APPEARANCE_STUDIO_MENU_LABEL })
    .click();
  const studio = page.locator(IC.STYLE_STUDIO_SELECTOR);
  await expect(studio).toBeVisible();
  await page
    .getByLabel(IC.STYLE_STUDIO_SCRIM_ARIA)
    .click({ position: { x: IC.STYLE_STUDIO_OUTSIDE_X, y: IC.STYLE_STUDIO_OUTSIDE_Y } });
  await expect(studio).toBeHidden();
}

/** 进入编辑模式验证业务内容区挂载 inert 且点击内部按钮不触发原生安全动作。 */
async function verifyEditModeInertIsolation(page: Page): Promise<void> {
  const projectCard = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
  await projectCard.click({ button: "right" });
  await page.getByRole("menuitem", { name: E2E_CONSTANTS.EDIT_DESKTOP_MENU_LABEL }).click();
  await expect(page.locator('[data-edit-mode="true"]')).toBeVisible();
  const body = projectCard.locator(IC.EDIT_BODY_SELECTOR);
  await expect(body).toHaveAttribute("inert", "");
  const folderBtn = projectCard.getByRole("button", { name: E2E_CONSTANTS.PRIMARY_FOLDER_BTN_ARIA });
  await folderBtn.click({ force: true });
  expect(await readLastMockAction(page)).toBeNull();
  await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
  await expect(page.locator('[data-edit-mode="false"]')).toBeVisible();
}

/** 在新建沙箱 iframe 内部触发右键透传并验证宿主正确弹出上下文菜单。 */
async function verifySandboxIframeContextMenu(page: Page): Promise<void> {
  const iframe = page.locator(IC.SANDBOX_IFRAME_SELECTOR);
  await expect(iframe).toBeVisible();
  const box = await iframe.boundingBox();
  expect(box).not.toBeNull();
  if (box === null) {
    return;
  }
  expect(box.width).toBeGreaterThan(IC.MIN_SANDBOX_FRAME_WIDTH);
  await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2, { button: "right" });
  await expect(page.locator(IC.CONTEXT_MENU_SELECTOR)).toBeVisible();
  await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
  await expect(page.locator(IC.CONTEXT_MENU_SELECTOR)).toBeHidden();
}

test.describe("UI/UX Interaction Display Closure E2E", () => {
  test("reopens collapsed pending-confirm thread from desktop top pill via canvas.enterHUD and converges Escape step by step", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await triggerLockedConfirmationInHud(page);

    const thread = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA, { exact: true });
    await page.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_COLLAPSE_ARIA }).click();
    await expect(thread).toBeHidden();
    await expect(page.getByRole("button", { name: IC.EXPAND_PENDING_ARIA })).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(page.locator('[data-window-mode="desktop"]')).toBeVisible();

    const desktopReminder = page.locator(IC.DESKTOP_PENDING_SELECTOR);
    await expect(desktopReminder).toBeVisible();
    await desktopReminder.locator(IC.DESKTOP_PENDING_TRIGGER_SELECTOR).click();

    await expect(page.locator('[data-window-mode="hud"]')).toBeVisible();
    await expect(thread).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(thread).toBeHidden();
    await expect(page.locator('[data-window-mode="hud"]')).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(page.locator('[data-window-mode="desktop"]')).toBeVisible();
  });

  test("enforces style studio click-outside, edit mode inert isolation, sandbox contextmenu passthrough, and empty-desktop recovery pill", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await verifyStyleStudioClickOutside(page);
    await verifyEditModeInertIsolation(page);
    await triggerLockedConfirmationInHud(page);

    const thread = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA, { exact: true });
    await thread.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_CONFIRM_LOCKED_LABEL }).click();
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_ONLY_CLOCK_COUNT,
    );
    await setMockWindowMode(page, "desktop");
    await verifySandboxIframeContextMenu(page);

    const clockCard = page.locator(E2E_CONSTANTS.ASSISTANT_CLOCK_SELECTOR);
    await clockCard.click({ button: "right" });
    await page.getByRole("menuitem", { name: E2E_CONSTANTS.ARCHIVE_MENU_LABEL }).click();
    await expect(page.locator("[data-widget-id]")).toHaveCount(IC.ZERO_WIDGET_COUNT);

    const recoveryPill = page.locator(IC.EMPTY_DESKTOP_PILL_SELECTOR);
    await expect(recoveryPill).toBeVisible();
    await expect
      .poll(async () =>
        (await readLastHitRegions(page)).some(
          (item) => item.id === IC.EMPTY_DESKTOP_PILL_HIT_ID,
        ),
      )
      .toBe(true);
    await recoveryPill.click();
    await expect(page.getByRole("dialog", { name: E2E_CONSTANTS.HISTORY_DRAWER_ARIA })).toBeVisible();
  });
});

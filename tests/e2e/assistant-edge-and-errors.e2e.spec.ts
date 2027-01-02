// 验证对话助手与 SmartPromptBar 的空输入拦截、保持锁定、多意图顺序撤销、微调取消与错误态闭环。
import { expect, test } from "@playwright/test";
import { ASSISTANT_EDGE_E2E as A } from "./businessE2eConstants";
import { E2E_CONSTANTS } from "./constants";
import {
  openLightWarmDesktop,
  openWidgetContextMenu,
  pushMockEvent,
  requireBoundingBox,
  setMockWindowMode,
  submitPromptInBar,
} from "./helpers";

test.describe("Assistant & SmartPromptBar Edge Cases and Errors E2E", () => {
  test("blocks empty and whitespace submissions and populates input without auto-sending on suggestion chip click", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await setMockWindowMode(page, "hud");

    const input = page.getByLabel(E2E_CONSTANTS.PROMPT_INPUT_ARIA);
    const submitBtn = page.getByRole("button", { name: E2E_CONSTANTS.PROMPT_SUBMIT_ARIA });
    const thread = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA, { exact: true });

    await expect(submitBtn).toBeDisabled();
    await input.fill(A.WHITESPACE_ONLY_INPUT);
    await expect(submitBtn).toBeDisabled();
    await input.press("Enter");
    await expect(thread).toHaveCount(0);

    await page.getByRole("button", { name: A.FIRST_SUGGESTION_ARIA }).click();
    await expect(input).toBeFocused();
    await expect(input).toHaveValue(new RegExp(A.FIRST_SUGGESTION_SNIPPET));
    await expect(submitBtn).toBeEnabled();
    await expect(thread).toHaveCount(0);
  });

  test("preserves locked widgets intact when clicking keep-locked on confirmation card", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await setMockWindowMode(page, "hud");

    await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_DESIGN_CLOCK_PROMPT);
    await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_KEEP_CLOCK_PROMPT);

    const thread = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA, { exact: true });
    const confirmCard = thread.locator(".sd-locked-confirm-card");
    await expect(confirmCard).toHaveAttribute("data-confirmation-state", "pending");

    await confirmCard
      .getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_KEEP_LOCKED_LABEL })
      .click();

    await expect(confirmCard).toHaveAttribute("data-confirmation-state", "kept_locked");
    await expect(confirmCard).toContainText(A.KEPT_LOCKED_STATUS_TEXT);
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_AFTER_UNLOCKED_CLEANUP_COUNT,
    );
    await expect(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`),
    ).toHaveAttribute("data-locked", "true");
    await expect(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID}"]`),
    ).toHaveAttribute("data-locked", "true");
  });

  test("supports read-only inspect without undo, history restore, locked resize confirm, and sequential 2-turn undo", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await setMockWindowMode(page, "hud");

    const thread = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA, { exact: true });

    await submitPromptInBar(page, A.INSPECT_PROMPT);
    await expect(thread).toContainText(A.INSPECT_REPLY_SNIPPET);
    await expect(thread.locator('li[data-tool-name="list_widgets"]')).toHaveCount(1);
    await expect(
      thread.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_UNDO_ARIA }),
    ).toHaveCount(0);
    await expect(page.locator("[data-widget-id]")).toHaveCount(E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);

    await submitPromptInBar(page, A.RESTORE_PROMPT);
    await expect(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.ARCHIVED_BLOCKS_ID}"]`),
    ).toBeVisible();
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.EXPECTED_WIDGET_COUNT_AFTER_RESTORE,
    );
    await thread.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_UNDO_ARIA }).last().click();
    await expect(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.ARCHIVED_BLOCKS_ID}"]`),
    ).toHaveCount(0);
    await expect(page.locator("[data-widget-id]")).toHaveCount(E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);

    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const beforeProjectBox = await requireBoundingBox(projectShell);

    await submitPromptInBar(page, A.LOCKED_RESIZE_PROMPT);
    const resizeConfirm = thread.locator(
      '.sd-locked-confirm-card[data-locked-operation="move_resize"]',
    );
    await expect(resizeConfirm).toBeVisible();
    await resizeConfirm
      .getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_CONFIRM_LOCKED_LABEL })
      .click();
    await expect(resizeConfirm).toHaveAttribute("data-confirmation-state", "confirmed");
    const resizedBox = await requireBoundingBox(projectShell);
    expect(resizedBox.width).toBeGreaterThan(beforeProjectBox.width);

    await thread.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_UNDO_ARIA }).last().click();
    const restoredProjectBox = await requireBoundingBox(projectShell);
    expect(Math.abs(restoredProjectBox.width - beforeProjectBox.width)).toBeLessThanOrEqual(
      E2E_CONSTANTS.LOCK_GEOMETRY_TOLERANCE_PX,
    );

    await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_DESIGN_CLOCK_PROMPT);
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_AFTER_CLOCK_COUNT,
    );
    await submitPromptInBar(page, A.SECOND_CREATE_PROMPT);
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_AFTER_WORKBENCH_COUNT,
    );

    const enabledUndoBtn = thread.locator(
      `button[aria-label="${E2E_CONSTANTS.ASSISTANT_UNDO_ARIA}"]:not([disabled])`,
    );
    await enabledUndoBtn.last().click();
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_AFTER_CLOCK_COUNT,
    );
    await expect(page.locator(E2E_CONSTANTS.ASSISTANT_CLOCK_SELECTOR)).toHaveCount(1);

    await enabledUndoBtn.last().click();
    await expect(page.locator("[data-widget-id]")).toHaveCount(E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);
    await expect(page.locator(E2E_CONSTANTS.ASSISTANT_CLOCK_SELECTOR)).toHaveCount(0);
  });

  test("cancels tweak mode via chip close button, cancel pill, and desktop mode transition", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    const promptBar = page.getByLabel(E2E_CONSTANTS.PROMPT_BAR_ARIA);

    const firstMenu = await openWidgetContextMenu(page, E2E_CONSTANTS.DEV_PORTS_WIDGET_ID);
    await firstMenu.getByRole("menuitem", { name: E2E_CONSTANTS.TWEAK_PROMPT_MENU_LABEL }).click();
    await expect(promptBar).toBeVisible();
    await page.getByRole("button", { name: A.TWEAK_CLEAR_ARIA }).click();
    await expect(promptBar).toHaveCount(0);

    const secondMenu = await openWidgetContextMenu(page, E2E_CONSTANTS.DEV_PORTS_WIDGET_ID);
    await secondMenu.getByRole("menuitem", { name: E2E_CONSTANTS.TWEAK_PROMPT_MENU_LABEL }).click();
    await expect(promptBar).toBeVisible();
    await page.getByRole("button", { name: A.TWEAK_CANCEL_ARIA }).click();
    await expect(promptBar).toHaveCount(0);

    await setMockWindowMode(page, "hud");
    await expect(promptBar).toBeVisible();
    await setMockWindowMode(page, "desktop");
    await expect(promptBar).toHaveCount(0);
  });

  test("displays dismissible desktop planner error alert with rustup guidance on RUST_TOOLCHAIN_MISSING", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    await pushMockEvent(page, "planner.status", {
      state: "error",
      requestId: "req-rust-missing",
      targetWidgetId: null,
      message: "rustc not found",
      errorCode: A.RUST_TOOLCHAIN_MISSING_CODE,
    });

    const alertPill = page.getByRole("alert");
    await expect(alertPill).toBeVisible();
    await expect(alertPill).toContainText(A.RUSTUP_GUIDE_SNIPPET);
    await alertPill.getByRole("button", { name: A.DESKTOP_ERROR_DISMISS_ARIA }).click();
    await expect(alertPill).toHaveCount(0);

    await pushMockEvent(page, "planner.status", {
      state: "error",
      requestId: "req-timeout",
      targetWidgetId: null,
      message: A.GENERIC_PLANNER_ERROR,
      errorCode: "LLM_TIMEOUT",
    });

    await expect(alertPill).toBeVisible();
    await expect(alertPill).toContainText(A.GENERIC_PLANNER_ERROR);
    await alertPill.getByRole("button", { name: A.DESKTOP_ERROR_DISMISS_ARIA }).click();
    await expect(alertPill).toHaveCount(0);
  });
});

// 验证对话式桌面助手完整浏览器闭环：设计模拟时钟、去重清理与涉锁确认、撤销恢复及新对话重置。
import { expect, test } from "@playwright/test";
import { E2E_CONSTANTS } from "./constants";
import {
  openLightWarmDesktop,
  readLastHitRegions,
  setMockWindowMode,
  submitPromptInBar,
} from "./helpers";

test.describe("Conversational Desktop Assistant E2E", () => {
  test("completes design clock, keep-only-clock cleanup with locked confirm, undo restore, collapse, and reset", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await setMockWindowMode(page, "hud");

    const input = page.getByLabel(E2E_CONSTANTS.PROMPT_INPUT_ARIA);
    await expect(input).toHaveAttribute("placeholder", E2E_CONSTANTS.ASSISTANT_DEFAULT_PLACEHOLDER);
    const chips = page.locator(".sd-prompt-suggestion-chip");
    await expect(chips).toHaveCount(E2E_CONSTANTS.ASSISTANT_CHIP_LABELS.length);
    for (const label of E2E_CONSTANTS.ASSISTANT_CHIP_LABELS) {
      await expect(page.getByRole("button", { name: `填充示例需求：${label}` })).toBeVisible();
    }

    await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_DESIGN_CLOCK_PROMPT);
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_AFTER_CLOCK_COUNT,
    );
    await expect(page.locator(E2E_CONSTANTS.ASSISTANT_CLOCK_SELECTOR)).toHaveCount(1);

    const thread = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA, { exact: true });
    await expect(thread).toBeVisible();
    await expect
      .poll(async () =>
        (await readLastHitRegions(page)).some(
          (item) => item.id === E2E_CONSTANTS.ASSISTANT_THREAD_HIT_ID,
        ),
      )
      .toBe(true);

    await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_KEEP_CLOCK_PROMPT);
    await expect(page.locator(E2E_CONSTANTS.ASSISTANT_CLOCK_SELECTOR)).toHaveCount(1);
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_AFTER_UNLOCKED_CLEANUP_COUNT,
    );

    const confirmCard = thread.locator(".sd-locked-confirm-card");
    await expect(confirmCard).toBeVisible();
    await expect(confirmCard).toContainText(E2E_CONSTANTS.ASSISTANT_LOCKED_PROJECT_TITLE);
    await expect(confirmCard).toContainText(E2E_CONSTANTS.ASSISTANT_LOCKED_NOTE_TITLE);
    await expect(thread.locator('[data-tool-status="skipped_locked"]')).toHaveCount(1);
    const traces = thread.locator(E2E_CONSTANTS.ASSISTANT_TRACE_SETTLED_SELECTOR);
    await expect(traces).toHaveCount(2);
    await expect(
      traces.first().locator(E2E_CONSTANTS.ASSISTANT_TRACE_TOGGLE_SELECTOR),
    ).toHaveAttribute("aria-expanded", "false");
    const latestToggle = traces.last().locator(E2E_CONSTANTS.ASSISTANT_TRACE_TOGGLE_SELECTOR);
    await expect(latestToggle).toHaveAttribute("aria-expanded", "true");
    await expect(
      traces.last().locator(E2E_CONSTANTS.ASSISTANT_TRACE_THINKING_SELECTOR).first(),
    ).toBeVisible();
    await latestToggle.click();
    await expect(latestToggle).toHaveAttribute("aria-expanded", "false");
    await expect(thread.locator('[data-tool-status="skipped_locked"]')).toHaveCount(1);
    await latestToggle.click();
    await expect(latestToggle).toHaveAttribute("aria-expanded", "true");

    await confirmCard
      .getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_CONFIRM_LOCKED_LABEL })
      .click();
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_ONLY_CLOCK_COUNT,
    );
    await expect(page.locator(E2E_CONSTANTS.ASSISTANT_CLOCK_SELECTOR)).toHaveCount(1);

    const undoBtn = thread.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_UNDO_ARIA }).last();
    await expect(undoBtn).toBeEnabled();
    await undoBtn.click();
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_AFTER_UNLOCKED_CLEANUP_COUNT,
    );
    await expect(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`),
    ).toHaveAttribute("data-locked", "true");
    await expect(
      page.locator(`[data-widget-id="${E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID}"]`),
    ).toHaveAttribute("data-locked", "true");
    await expect(thread).toContainText(E2E_CONSTANTS.ASSISTANT_UNDONE_LABEL);

    await thread.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_COLLAPSE_ARIA }).click();
    await expect(thread).toHaveCount(0);
    const expandPill = page.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_EXPAND_ARIA });
    await expect(expandPill).toBeVisible();
    await expandPill.click();
    await expect(thread).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(thread).toHaveCount(0);
    await expect(page.locator('[data-window-mode="hud"]')).toBeVisible();
    await expandPill.click();
    await expect(thread).toBeVisible();

    await thread.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_NEW_CHAT_ARIA }).click();
    await expect(thread).toHaveCount(0);
    await expect(chips).toHaveCount(E2E_CONSTANTS.ASSISTANT_CHIP_LABELS.length);
  });

  test("generates and applies matching wallpaper via assistant and restores previous tone on undo", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    const root = page.locator("html");
    await expect(root).toHaveAttribute(
      "data-wallpaper-tone",
      E2E_CONSTANTS.ASSISTANT_WALLPAPER_INITIAL_TONE,
    );

    await setMockWindowMode(page, "hud");
    await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_WALLPAPER_PROMPT);

    const thread = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA, { exact: true });
    await expect(thread).toBeVisible();
    const settledTrace = thread.locator(E2E_CONSTANTS.ASSISTANT_TRACE_SETTLED_SELECTOR);
    await expect(settledTrace).toHaveCount(1);
    const traceToggle = settledTrace.locator(E2E_CONSTANTS.ASSISTANT_TRACE_TOGGLE_SELECTOR);
    await expect(traceToggle).toBeVisible();
    await expect(traceToggle).toHaveAttribute("aria-expanded", "true");
    await expect(
      settledTrace.locator(E2E_CONSTANTS.ASSISTANT_TRACE_THINKING_SELECTOR).first(),
    ).toBeVisible();
    await expect(
      settledTrace.locator(E2E_CONSTANTS.ASSISTANT_TRACE_STEP_SELECTOR).first(),
    ).toBeVisible();
    await expect(thread.locator(E2E_CONSTANTS.ASSISTANT_CAPTURE_DESKTOP_CHIP_SELECTOR)).toHaveCount(
      1,
    );
    const wallpaperChip = thread.locator(E2E_CONSTANTS.ASSISTANT_WALLPAPER_CHIP_SELECTOR);
    await expect(wallpaperChip).toHaveCount(1);
    await expect(wallpaperChip).toContainText(E2E_CONSTANTS.ASSISTANT_WALLPAPER_CHIP_LABEL);
    await expect(thread.locator(E2E_CONSTANTS.ASSISTANT_WALLPAPER_GLYPH_SELECTOR)).toHaveCount(1);
    await traceToggle.click();
    await expect(traceToggle).toHaveAttribute("aria-expanded", "false");
    await expect(thread.locator(E2E_CONSTANTS.ASSISTANT_WALLPAPER_CHIP_SELECTOR)).toHaveCount(0);
    await traceToggle.click();
    await expect(traceToggle).toHaveAttribute("aria-expanded", "true");
    await expect(thread.locator(E2E_CONSTANTS.ASSISTANT_WALLPAPER_CHIP_SELECTOR)).toHaveCount(1);
    await expect(root).toHaveAttribute(
      "data-wallpaper-tone",
      E2E_CONSTANTS.ASSISTANT_WALLPAPER_REPLACED_TONE,
    );

    const undoBtn = thread.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_UNDO_ARIA }).last();
    await expect(undoBtn).toBeEnabled();
    await undoBtn.click();
    await expect(root).toHaveAttribute(
      "data-wallpaper-tone",
      E2E_CONSTANTS.ASSISTANT_WALLPAPER_INITIAL_TONE,
    );
    await expect(thread).toContainText(E2E_CONSTANTS.ASSISTANT_UNDONE_LABEL);
  });

  test("handles preference memory without undo, one-tap proposal chips, and interactive sandbox primitives without privilege downgrade", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await setMockWindowMode(page, "hud");

    await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_PREFERENCE_PROMPT);
    const thread = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA, { exact: true });
    await expect(thread).toBeVisible();
    const memoryChip = thread.locator(E2E_CONSTANTS.ASSISTANT_MEMORY_CHIP_SELECTOR);
    await expect(memoryChip).toHaveCount(1);
    await expect(memoryChip).toContainText(E2E_CONSTANTS.ASSISTANT_MEMORY_CHIP_LABEL);
    await expect(
      thread.getByRole("button", { name: E2E_CONSTANTS.ASSISTANT_UNDO_ARIA }),
    ).toHaveCount(0);

    await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_CONSULT_PROMPT);
    const proposals = thread.locator(E2E_CONSTANTS.ASSISTANT_PROPOSAL_CHIP_SELECTOR);
    await expect(proposals).toHaveCount(E2E_CONSTANTS.ASSISTANT_EXPECTED_PROPOSAL_COUNT);
    await expect(page.locator("[data-widget-id]")).toHaveCount(E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);
    await proposals.first().click();

    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_AFTER_CLOCK_COUNT,
    );

    await submitPromptInBar(page, E2E_CONSTANTS.ASSISTANT_WORKBENCH_CREATE_PROMPT);
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      E2E_CONSTANTS.ASSISTANT_AFTER_WORKBENCH_COUNT,
    );

    await setMockWindowMode(page, "desktop");
    const sandboxHost = page.locator(E2E_CONSTANTS.ASSISTANT_WORKBENCH_TITLE_SELECTOR).last();
    await expect(sandboxHost).toBeVisible();
    const iframe = sandboxHost.locator("iframe");
    await expect(iframe).toHaveAttribute("sandbox", E2E_CONSTANTS.EXPECTED_SANDBOX_ATTR);

    const frame = sandboxHost.frameLocator("iframe");
    const clockEl = frame.locator(E2E_CONSTANTS.ASSISTANT_WORKBENCH_CLOCK_ID);
    const toggleBtn = frame.locator(E2E_CONSTANTS.ASSISTANT_WORKBENCH_TOGGLE_ID);
    const resetBtn = frame.locator(E2E_CONSTANTS.ASSISTANT_WORKBENCH_RESET_ID);
    const reviewTab = frame.locator(E2E_CONSTANTS.ASSISTANT_WORKBENCH_REVIEW_TAB);

    await expect(clockEl).toHaveText(E2E_CONSTANTS.ASSISTANT_WORKBENCH_INITIAL_TIME);
    await expect(toggleBtn).toHaveText(E2E_CONSTANTS.ASSISTANT_WORKBENCH_START_LABEL);
    await reviewTab.click();
    await expect(clockEl).toHaveText(E2E_CONSTANTS.ASSISTANT_WORKBENCH_REVIEW_TIME);
    await expect(reviewTab).toHaveClass(/sd-segmented-btn--active/);
    await toggleBtn.click();
    await expect(toggleBtn).toHaveText(E2E_CONSTANTS.ASSISTANT_WORKBENCH_PAUSE_LABEL);
    await resetBtn.click();
    await expect(clockEl).toHaveText(E2E_CONSTANTS.ASSISTANT_WORKBENCH_INITIAL_TIME);
    await expect(toggleBtn).toHaveText(E2E_CONSTANTS.ASSISTANT_WORKBENCH_START_LABEL);
  });
});

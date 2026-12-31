// 验证 Rust 插件小组件在浏览器 Mock 模式下从需求生成、待授权源码审阅、批准实时推送到移除清理的完整 E2E 闭环。
import { expect, test } from "@playwright/test";
import { E2E_CONSTANTS } from "./constants";
import { openLightWarmDesktop, setMockWindowMode, submitPromptInBar } from "./helpers";

test.describe("Rust Plugin Extension System E2E", () => {
  test("creates pending_approval Liquid Glass gate card, previews Rust source, approves, and streams live plugin metrics into sandbox", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);
    await setMockWindowMode(page, "hud");

    await submitPromptInBar(page, E2E_CONSTANTS.RUST_PLUGIN_PROMPT);
    const thread = page.getByLabel(E2E_CONSTANTS.ASSISTANT_THREAD_ARIA, { exact: true });
    await expect(thread).toBeVisible();
    await expect(thread.locator(E2E_CONSTANTS.RUST_PLUGIN_TOOL_CHIP_SELECTOR)).toHaveCount(1);

    await setMockWindowMode(page, "desktop");
    const pluginWidget = page.locator(E2E_CONSTANTS.RUST_PLUGIN_WIDGET_SELECTOR);
    await expect(pluginWidget).toHaveCount(1);

    const gateCard = pluginWidget.locator(E2E_CONSTANTS.RUST_PLUGIN_GATE_PENDING_SELECTOR);
    await expect(gateCard).toBeVisible();

    const reviewBtn = gateCard.locator(E2E_CONSTANTS.RUST_PLUGIN_REVIEW_BTN_SELECTOR);
    const reviewContainer =
      (await reviewBtn.count()) > 0
        ? page.locator(E2E_CONSTANTS.RUST_PLUGIN_REVIEW_POPOVER_SELECTOR)
        : gateCard;
    if ((await reviewBtn.count()) > 0) {
      await reviewBtn.click();
      await expect(reviewContainer).toBeVisible();
    }
    await expect(
      reviewContainer.locator(E2E_CONSTANTS.RUST_PLUGIN_SOURCE_CODE_SELECTOR),
    ).toHaveCount(0);

    await reviewContainer.locator(E2E_CONSTANTS.RUST_PLUGIN_SOURCE_TOGGLE_SELECTOR).click();
    const sourceCode = reviewContainer.locator(E2E_CONSTANTS.RUST_PLUGIN_SOURCE_CODE_SELECTOR);
    await expect(sourceCode).toBeVisible();
    await expect(sourceCode).toContainText(E2E_CONSTANTS.RUST_PLUGIN_SOURCE_SNIPPET);

    await reviewContainer.locator(E2E_CONSTANTS.RUST_PLUGIN_APPROVE_BTN_SELECTOR).click();
    await expect(gateCard).toHaveCount(0);

    const sandboxIframe = pluginWidget.locator("iframe");
    await expect(sandboxIframe).toHaveCount(1);
    await expect(sandboxIframe).toHaveAttribute("sandbox", E2E_CONSTANTS.EXPECTED_SANDBOX_ATTR);

    const frame = pluginWidget.frameLocator("iframe");
    await expect(frame.locator("#sd-cpu")).toHaveText(E2E_CONSTANTS.RUST_PLUGIN_LIVE_CPU_TEXT);
    await expect(frame.locator("#sd-mem")).toHaveText(E2E_CONSTANTS.RUST_PLUGIN_LIVE_MEM_TEXT);
    await expect(frame.locator("#sd-temp")).toHaveText(E2E_CONSTANTS.RUST_PLUGIN_LIVE_TEMP_TEXT);
    await expect(frame.locator("#sd-battery")).toHaveText(
      E2E_CONSTANTS.RUST_PLUGIN_LIVE_BATTERY_TEXT,
    );
    await expect(frame.locator("#sd-disk")).toHaveText(E2E_CONSTANTS.RUST_PLUGIN_LIVE_DISK_TEXT);
  });

  test("removes pending Rust plugin and cleans up its bound desktop widget", async ({ page }) => {
    await openLightWarmDesktop(page);
    await setMockWindowMode(page, "hud");

    await submitPromptInBar(page, E2E_CONSTANTS.RUST_PLUGIN_PROMPT);
    await setMockWindowMode(page, "desktop");

    const pluginWidget = page.locator(E2E_CONSTANTS.RUST_PLUGIN_WIDGET_SELECTOR);
    await expect(pluginWidget).toHaveCount(1);
    const gateCard = pluginWidget.locator(E2E_CONSTANTS.RUST_PLUGIN_GATE_PENDING_SELECTOR);
    await expect(gateCard).toBeVisible();

    await gateCard.locator(E2E_CONSTANTS.RUST_PLUGIN_REMOVE_BTN_SELECTOR).click();
    await expect(pluginWidget).toHaveCount(0);
    await expect(page.locator(E2E_CONSTANTS.RUST_PLUGIN_GATE_PENDING_SELECTOR)).toHaveCount(0);
    await expect(page.locator("[data-widget-id]")).toHaveCount(E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);
  });
});

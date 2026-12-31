// 执行 M2 HUD 智能输入条与亮/暗双主题隔离沙箱微组件同屏融合三组 Apple Liquid Glass 视觉基线回归测试。
import { type Page, expect, test } from "@playwright/test";
import { VISUAL_CONSTANTS } from "../constants";
import { assertSandboxNoDuplicateEyebrow } from "../visualHelpers";

/** 浏览器 Mock 控制对象最小窗口模式切换契约。 */
interface VisualMockControls {
  setWindowMode: (mode: "desktop" | "hud") => "desktop" | "hud";
}

/** 打开指定视觉验收预设并等待字体与 5 张基础小组件稳定绘制。 */
async function openVisualPreset(page: Page, presetUrl: string): Promise<void> {
  await page.setViewportSize({
    width: VISUAL_CONSTANTS.VIEWPORT_WIDTH,
    height: VISUAL_CONSTANTS.VIEWPORT_HEIGHT,
  });
  await page.goto(presetUrl);
  await expect(page.locator("[data-widget-id]")).toHaveCount(
    VISUAL_CONSTANTS.EXPECTED_WIDGET_COUNT,
  );
  await settleFrames(page);
}

/** 切换浏览器 Mock 窗口模式并等待两帧重绘稳定。 */
async function switchWindowMode(page: Page, mode: "desktop" | "hud"): Promise<void> {
  await page.evaluate((nextMode) => {
    const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: VisualMockControls })
      .__SD_MOCK_BRIDGE__;
    controls?.setWindowMode(nextMode);
  }, mode);
  await expect(page.locator(`[data-window-mode="${mode}"]`)).toBeVisible();
  await settleFrames(page);
}

/** 等待字体加载与连续两帧绘制以保证截图零抖动。 */
async function settleFrames(page: Page): Promise<void> {
  await page.evaluate(async () => {
    await document.fonts.ready;
    await new Promise<void>((resolve) => {
      window.requestAnimationFrame(() => window.requestAnimationFrame(() => resolve()));
    });
  });
}

/** 在 HUD 态生成倒计时沙箱微组件、退回桌面态并等待 iframe 内部透明背景与倒计时落稳。 */
async function generateSandboxWidgetOnPreset(
  page: Page,
  presetUrl: string,
  expectedAppearance: "light" | "dark",
): Promise<void> {
  await openVisualPreset(page, presetUrl);
  await switchWindowMode(page, "hud");

  const input = page.getByLabel(VISUAL_CONSTANTS.PROMPT_INPUT_ARIA);
  await input.fill(VISUAL_CONSTANTS.SANDBOX_COUNTDOWN_PROMPT);
  await page.getByRole("button", { name: VISUAL_CONSTANTS.PROMPT_SUBMIT_ARIA }).click();
  await expect(page.locator("[data-widget-id]")).toHaveCount(
    VISUAL_CONSTANTS.EXPECTED_WITH_SANDBOX_COUNT,
  );

  await switchWindowMode(page, "desktop");
  const sandboxShell = page.locator(`[data-widget-id="${VISUAL_CONSTANTS.SANDBOX_WIDGET_ID}"]`);
  await expect(sandboxShell).toBeVisible();
  await assertSandboxNoDuplicateEyebrow(sandboxShell);
  const frame = sandboxShell.frameLocator("iframe");
  await expect(frame.locator("#sd-metric")).toHaveText(VISUAL_CONSTANTS.EXPECTED_SANDBOX_COUNTDOWN);
  await expect(frame.locator("#sd-date")).toHaveText(VISUAL_CONSTANTS.EXPECTED_SANDBOX_DATE);

  const iframeState = await frame.locator("body").evaluate((bodyEl, primitiveClasses) => {
    const probeRoot = document.createElement("div");
    probeRoot.style.position = "fixed";
    probeRoot.style.opacity = "0";
    probeRoot.style.pointerEvents = "none";
    const primitiveBlurs: Record<string, string> = {};
    for (const className of primitiveClasses) {
      const node = document.createElement("div");
      node.className = className;
      probeRoot.appendChild(node);
      primitiveBlurs[className] = window.getComputedStyle(node).backdropFilter;
    }
    bodyEl.appendChild(probeRoot);
    for (const child of Array.from(probeRoot.children)) {
      primitiveBlurs[child.className] = window.getComputedStyle(child).backdropFilter;
    }
    probeRoot.remove();
    return {
      appearance: document.documentElement.dataset.appearance,
      bodyBg: window.getComputedStyle(bodyEl).backgroundColor,
      primitiveBlurs,
    };
  }, VISUAL_CONSTANTS.SANDBOX_INTERACTIVE_PRIMITIVES);
  expect(iframeState.appearance).toBe(expectedAppearance);
  expect(iframeState.bodyBg).toBe("rgba(0, 0, 0, 0)");
  for (const className of VISUAL_CONSTANTS.SANDBOX_INTERACTIVE_PRIMITIVES) {
    expect(iframeState.primitiveBlurs[className]).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  }
  await settleFrames(page);
}

/** 读取智能输入框当前的背景色、背景模糊、边框色与阴影计算样式用于聚焦与单层模糊核验。 */
async function readPromptInputVisualStyle(page: Page): Promise<{
  backgroundColor: string;
  backdropFilter: string;
  borderColor: string;
  boxShadow: string;
}> {
  return page.getByLabel(VISUAL_CONSTANTS.PROMPT_INPUT_ARIA).evaluate((el) => {
    const style = window.getComputedStyle(el);
    return {
      backgroundColor: style.backgroundColor,
      backdropFilter: style.backdropFilter,
      borderColor: style.borderColor,
      boxShadow: style.boxShadow,
    };
  });
}

/** 核验 HUD 多意图占位文案、四枚建议芯片及自动聚焦输入框无嵌套模糊且聚焦失焦样式可辨识。 */
async function assertHudPromptAssistantAndFocusStyles(page: Page): Promise<void> {
  const promptInput = page.getByLabel(VISUAL_CONSTANTS.PROMPT_INPUT_ARIA);
  await expect(promptInput).toBeFocused();
  await expect(promptInput).toHaveAttribute("placeholder", VISUAL_CONSTANTS.ASSISTANT_PLACEHOLDER);
  await expect(page.locator(".sd-prompt-suggestion-chip")).toHaveCount(
    VISUAL_CONSTANTS.ASSISTANT_SUGGESTION_LABELS.length,
  );
  for (const label of VISUAL_CONSTANTS.ASSISTANT_SUGGESTION_LABELS) {
    await expect(page.getByRole("button", { name: `填充示例需求：${label}` })).toBeVisible();
  }
}

/** 核验红线 #22：Spotlight 输入框失焦透明无框、零嵌套模糊且聚焦失焦差异清晰可辨。 */
async function assertPromptInputFocusStyleDistinction(page: Page): Promise<void> {
  const promptInput = page.getByLabel(VISUAL_CONSTANTS.PROMPT_INPUT_ARIA);
  await page.waitForTimeout(VISUAL_CONSTANTS.PROMPT_FOCUS_SETTLE_MS);
  const focusedStyle = await readPromptInputVisualStyle(page);
  expect(focusedStyle.backdropFilter).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  await promptInput.blur();
  await page.waitForTimeout(VISUAL_CONSTANTS.PROMPT_FOCUS_SETTLE_MS);
  const blurredStyle = await readPromptInputVisualStyle(page);
  expect(blurredStyle.backdropFilter).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(blurredStyle.backgroundColor).toBe(VISUAL_CONSTANTS.TRANSPARENT_BG_CSS);
  expect(blurredStyle.borderColor).toBe(VISUAL_CONSTANTS.TRANSPARENT_BG_CSS);
  expect(blurredStyle.boxShadow).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(focusedStyle.borderColor).not.toBe(blurredStyle.borderColor);
  expect(focusedStyle.boxShadow).not.toBe(blurredStyle.boxShadow);
  expect(focusedStyle.backgroundColor).not.toBe(blurredStyle.backgroundColor);
}

test.describe("M2 Smart Prompt Bar and Sandbox Micro-Widget visual baselines", () => {
  test("captures HUD mode baseline with centered Floating Pill Glass Smart Prompt Bar", async ({
    page,
  }) => {
    await openVisualPreset(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);
    await switchWindowMode(page, "hud");

    const promptBar = page.getByLabel(VISUAL_CONSTANTS.PROMPT_BAR_ARIA);
    await expect(promptBar).toBeVisible();
    await assertHudPromptAssistantAndFocusStyles(page);
    const box = await promptBar.boundingBox();
    expect(box).not.toBeNull();
    if (box !== null) {
      expect(box.width).toBeLessThanOrEqual(VISUAL_CONSTANTS.PROMPT_BAR_MAX_WIDTH_PX);
      const centerX = box.x + box.width / 2;
      expect(Math.abs(centerX - VISUAL_CONSTANTS.VIEWPORT_WIDTH / 2)).toBeLessThanOrEqual(
        VISUAL_CONSTANTS.GEOMETRY_TOLERANCE_PX,
      );
    }

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.HUD_PROMPT_BAR, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
    await assertPromptInputFocusStyleDistinction(page);
  });

  test("captures light-warm desktop baseline with generated sandbox micro-widget", async ({
    page,
  }) => {
    await generateSandboxWidgetOnPreset(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM, "light");

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.SANDBOX_LIGHT, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });

  test("captures dark-wave desktop baseline with generated sandbox micro-widget", async ({
    page,
  }) => {
    await generateSandboxWidgetOnPreset(page, VISUAL_CONSTANTS.PRESETS.DARK_WAVE, "dark");

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.SANDBOX_DARK, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });
  });
});

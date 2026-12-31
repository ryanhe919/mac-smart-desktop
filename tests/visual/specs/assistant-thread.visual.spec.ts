// 执行 docs/06 §8 红线 #18-#20 悬浮对话助手面板磨砂遮蔽、单层模糊、实时思考轨迹、无障碍降级与亮/暗视觉基线回归测试。
import { type Locator, type Page, expect, test } from "@playwright/test";
import { VISUAL_CONSTANTS } from "../constants";
import {
  assertNativeSubtleCardsTransparent,
  assertOverlayShieldComputedStyle,
  assertSandboxNoDuplicateEyebrow,
  extractCssAlpha,
  prepareVisualScene,
  setRenderSurfaceMode,
  settleFrames,
  switchVisualWindowMode,
} from "../visualHelpers";

/** 在 HUD 中提交清理指令展开悬浮对话助手面板并呈现思考轨迹、工具明细与锁定二次确认卡。 */
async function openAssistantThreadWithConfirmCard(page: Page, presetUrl: string): Promise<Locator> {
  await prepareVisualScene(page, presetUrl);
  await switchVisualWindowMode(page, "hud");
  const input = page.getByLabel(VISUAL_CONSTANTS.PROMPT_INPUT_ARIA);
  await input.fill(VISUAL_CONSTANTS.ASSISTANT_CLEANUP_PROMPT);
  await page.getByRole("button", { name: VISUAL_CONSTANTS.PROMPT_SUBMIT_ARIA }).click();
  const thread = page.getByLabel(VISUAL_CONSTANTS.ASSISTANT_THREAD_ARIA);
  await expect(thread).toBeVisible();
  await expect(thread.locator(VISUAL_CONSTANTS.ASSISTANT_CONFIRM_CARD_SELECTOR)).toBeVisible();
  await settleFrames(page);
  return thread;
}

/** 核验红线 #18：原生热区属性、面板与输入条间距及桌面净空视野比例。 */
async function assertThreadHitRegionAndGeometry(page: Page, thread: Locator): Promise<void> {
  await expect(thread).toHaveAttribute("data-hit-region", "true");
  await expect(thread).toHaveAttribute("data-hit-id", VISUAL_CONSTANTS.ASSISTANT_THREAD_HIT_ID);
  await expect(thread).toHaveAttribute("data-corner-radius", "22");
  await expect(thread).toHaveAttribute("data-glass-style", "regular");

  const threadBox = await thread.boundingBox();
  const barBox = await page.getByLabel(VISUAL_CONSTANTS.PROMPT_BAR_ARIA).boundingBox();
  expect(threadBox).not.toBeNull();
  expect(barBox).not.toBeNull();
  if (threadBox !== null && barBox !== null) {
    expect(threadBox.width).toBeLessThanOrEqual(VISUAL_CONSTANTS.ASSISTANT_THREAD_MAX_WIDTH_PX);
    expect(threadBox.height).toBeLessThanOrEqual(VISUAL_CONSTANTS.ASSISTANT_THREAD_MAX_HEIGHT_PX);
    const openRatio =
      (VISUAL_CONSTANTS.VIEWPORT_HEIGHT - threadBox.height) / VISUAL_CONSTANTS.VIEWPORT_HEIGHT;
    expect(openRatio).toBeGreaterThanOrEqual(
      VISUAL_CONSTANTS.ASSISTANT_THREAD_MIN_VIEWPORT_OPEN_RATIO,
    );
    expect(threadBox.y / VISUAL_CONSTANTS.VIEWPORT_HEIGHT).toBeGreaterThanOrEqual(
      VISUAL_CONSTANTS.ASSISTANT_THREAD_MIN_TOP_CLEARANCE_RATIO,
    );
    const gap = barBox.y - (threadBox.y + threadBox.height);
    expect(Math.abs(gap - VISUAL_CONSTANTS.ASSISTANT_BAR_GAP_PX)).toBeLessThanOrEqual(
      VISUAL_CONSTANTS.GEOMETRY_TOLERANCE_PX,
    );
  }
}

/** 核验红线 #18-#19 面板与轨迹全部内层元素严格零嵌套模糊、零投影且满足同心圆角与固定高度。 */
async function assertThreadInnerZeroBlurAndRadii(thread: Locator): Promise<void> {
  const metrics = await thread.evaluate((panelEl) => {
    const styleOf = (selector: string) => {
      const node = panelEl.querySelector<HTMLElement>(selector);
      return node === null ? null : window.getComputedStyle(node);
    };
    const panelStyle = window.getComputedStyle(panelEl);
    let nestedBlurCount = 0;
    let nestedShadowCount = 0;
    for (const child of Array.from(
      panelEl.querySelectorAll<HTMLElement>(
        ".sd-glass-pill, .sd-assistant-msg, .sd-assistant-trace, .sd-trace-toggle, .sd-trace-thinking, .sd-trace-tool, .sd-trace-log, .sd-tool-chip, .sd-locked-confirm-card, button",
      ),
    )) {
      const st = window.getComputedStyle(child);
      if (st.backdropFilter && st.backdropFilter !== "none") {
        nestedBlurCount += 1;
      }
      if (st.boxShadow && st.boxShadow !== "none") {
        nestedShadowCount += 1;
      }
    }
    return {
      panelRadius: panelStyle.borderRadius,
      userRadius: styleOf(".sd-assistant-msg--user")?.borderRadius ?? "",
      botRadius: styleOf(".sd-assistant-msg--assistant")?.borderRadius ?? "",
      traceRadius: styleOf(".sd-assistant-trace")?.borderRadius ?? "",
      confirmRadius: styleOf(".sd-locked-confirm-card")?.borderRadius ?? "",
      headerHeight:
        panelEl.querySelector(".sd-assistant-header")?.getBoundingClientRect().height ?? 0,
      toggleHeight: panelEl.querySelector(".sd-trace-toggle")?.getBoundingClientRect().height ?? 0,
      confirmBtnHeight:
        panelEl.querySelector(".sd-locked-confirm-primary")?.getBoundingClientRect().height ?? 0,
      nestedBlurCount,
      nestedShadowCount,
    };
  });

  expect(metrics.panelRadius).toBe(VISUAL_CONSTANTS.OUTER_CORNER_RADIUS_CSS);
  expect(metrics.userRadius).toBe(VISUAL_CONSTANTS.ASSISTANT_MSG_RADIUS_CSS);
  expect(metrics.botRadius).toBe(VISUAL_CONSTANTS.ASSISTANT_MSG_RADIUS_CSS);
  expect(metrics.traceRadius).toBe(VISUAL_CONSTANTS.ASSISTANT_TRACE_RADIUS_CSS);
  expect(metrics.confirmRadius).toBe(VISUAL_CONSTANTS.ASSISTANT_CONFIRM_RADIUS_CSS);
  expect(
    Math.abs(metrics.headerHeight - VISUAL_CONSTANTS.ASSISTANT_HEADER_HEIGHT_PX),
  ).toBeLessThanOrEqual(VISUAL_CONSTANTS.GEOMETRY_TOLERANCE_PX);
  expect(
    Math.abs(metrics.toggleHeight - VISUAL_CONSTANTS.ASSISTANT_TRACE_TOGGLE_HEIGHT_PX),
  ).toBeLessThanOrEqual(VISUAL_CONSTANTS.GEOMETRY_TOLERANCE_PX);
  expect(
    Math.abs(metrics.confirmBtnHeight - VISUAL_CONSTANTS.ASSISTANT_CONFIRM_BTN_HEIGHT_PX),
  ).toBeLessThanOrEqual(VISUAL_CONSTANTS.GEOMETRY_TOLERANCE_PX);
  expect(metrics.nestedBlurCount).toBe(0);
  expect(metrics.nestedShadowCount).toBe(0);
}

/** 核验红线 #12 与 #19：持久化轨迹思考过程与步进明细、折叠切换交互、警示外显、底栏秩序与沙箱去重。 */
async function assertTracePersistenceFooterAndClockDedup(
  page: Page,
  thread: Locator,
): Promise<void> {
  const trace = thread.locator(VISUAL_CONSTANTS.ASSISTANT_TRACE_SELECTOR);
  await expect(trace).toBeVisible();
  const toggleBtn = trace.locator(VISUAL_CONSTANTS.ASSISTANT_TRACE_TOGGLE_SELECTOR);
  await expect(toggleBtn).toBeVisible();
  await expect(toggleBtn).toHaveAttribute("aria-expanded", "true");
  await expect(
    trace.locator(VISUAL_CONSTANTS.ASSISTANT_TRACE_THINKING_SELECTOR).first(),
  ).toBeVisible();
  await expect(trace.locator(VISUAL_CONSTANTS.ASSISTANT_TRACE_TOOL_SELECTOR).first()).toBeVisible();
  await expect(trace.locator(VISUAL_CONSTANTS.ASSISTANT_TRACE_LOG_SELECTOR).first()).toBeVisible();
  await expect(thread.locator(VISUAL_CONSTANTS.ASSISTANT_SKIPPED_CHIP_SELECTOR)).toBeVisible();

  await toggleBtn.click();
  await expect(toggleBtn).toHaveAttribute("aria-expanded", "false");
  await expect(thread.locator(VISUAL_CONSTANTS.ASSISTANT_SKIPPED_CHIP_SELECTOR)).toBeVisible();
  await toggleBtn.click();
  await expect(toggleBtn).toHaveAttribute("aria-expanded", "true");

  const undoBox = await thread.locator(VISUAL_CONSTANTS.ASSISTANT_UNDO_BTN_SELECTOR).boundingBox();
  const scoreBox = await thread
    .locator(VISUAL_CONSTANTS.ASSISTANT_SCORE_BADGE_SELECTOR)
    .boundingBox();
  expect(undoBox).not.toBeNull();
  expect(scoreBox).not.toBeNull();
  if (undoBox !== null && scoreBox !== null) {
    expect(undoBox.x).toBeLessThan(scoreBox.x);
  }

  const clockSandbox = page.locator("[data-widget-id]:has(iframe)").first();
  await expect(clockSandbox).toBeVisible();
  await assertSandboxNoDuplicateEyebrow(clockSandbox);
}

/** 核验红线 #18 与 #19 全部几何、光学单层模糊与持久化思考轨迹交互。 */
async function assertThreadRedlines18And19(page: Page, thread: Locator): Promise<void> {
  await assertThreadHitRegionAndGeometry(page, thread);
  await assertThreadInnerZeroBlurAndRadii(thread);
  await assertTracePersistenceFooterAndClockDedup(page, thread);
}

/** 核验红线 #20：降透明实面背景色与零模糊，及减弱动效下的静态零动画与无闪烁光标。 */
async function assertReducedAccessibilityRedline20(
  thread: Locator,
  expected: {
    panelBg: string;
    traceBg: string;
    toggleBg: string;
    thinkingBg: string;
  },
): Promise<void> {
  const styles = await thread.evaluate((panelEl) => {
    const read = (selector: string) => {
      const node = panelEl.querySelector<HTMLElement>(selector);
      return node === null ? null : window.getComputedStyle(node);
    };
    const panelStyle = window.getComputedStyle(panelEl);
    const msgStyle = read(".sd-assistant-msg--assistant");
    const confirmStyle = read(".sd-locked-confirm-card");
    const traceStyle = read(".sd-assistant-trace");
    const toggleStyle = read(".sd-trace-toggle");
    const thinkingStyle = read(".sd-trace-thinking");
    return {
      panelBg: panelStyle.backgroundColor,
      panelBlur: panelStyle.backdropFilter,
      panelAnimation: panelStyle.animationName,
      panelTransform: panelStyle.transform,
      msgBg: msgStyle?.backgroundColor ?? "",
      msgAnimation: msgStyle?.animationName ?? "",
      confirmBg: confirmStyle?.backgroundColor ?? "",
      traceBg: traceStyle?.backgroundColor ?? "",
      traceBlur: traceStyle?.backdropFilter ?? "",
      toggleBg: toggleStyle?.backgroundColor ?? "",
      toggleAnimation: toggleStyle?.animationName ?? "",
      toggleTransform: toggleStyle?.transform ?? "",
      thinkingBg: thinkingStyle?.backgroundColor ?? "",
      thinkingBlur: thinkingStyle?.backdropFilter ?? "",
      cursorCount: panelEl.querySelectorAll(".sd-trace-cursor").length,
    };
  });
  expect(styles.panelBg).toBe(expected.panelBg);
  expect(extractCssAlpha(styles.panelBg)).toBe(VISUAL_CONSTANTS.OPAQUE_ALPHA);
  expect(styles.panelBlur).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(styles.panelAnimation).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(styles.panelTransform).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(extractCssAlpha(styles.msgBg)).toBe(VISUAL_CONSTANTS.OPAQUE_ALPHA);
  expect(styles.msgAnimation).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(extractCssAlpha(styles.confirmBg)).toBe(VISUAL_CONSTANTS.OPAQUE_ALPHA);
  expect(styles.traceBg).toBe(expected.traceBg);
  expect(extractCssAlpha(styles.traceBg)).toBe(VISUAL_CONSTANTS.OPAQUE_ALPHA);
  expect(styles.traceBlur).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(styles.toggleBg).toBe(expected.toggleBg);
  expect(styles.toggleAnimation).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(styles.toggleTransform).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(styles.thinkingBg).toBe(expected.thinkingBg);
  expect(extractCssAlpha(styles.thinkingBg)).toBe(VISUAL_CONSTANTS.OPAQUE_ALPHA);
  expect(styles.thinkingBlur).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(styles.cursorCount).toBe(0);
}

test.describe("Conversational Assistant Thread Liquid Glass Redlines #18-#20", () => {
  test("verifies light-warm assistant thread occlusion shield, redlines #18-#19, and captures baseline", async ({
    page,
  }) => {
    const thread = await openAssistantThreadWithConfirmCard(
      page,
      VISUAL_CONSTANTS.PRESETS.LIGHT_WARM,
    );
    const shieldSpec = {
      minAlpha: VISUAL_CONSTANTS.DRAWER_OVERLAY_MIN_ALPHA,
      exactAlpha: VISUAL_CONSTANTS.DRAWER_OVERLAY_EXACT_ALPHA,
    };

    await assertOverlayShieldComputedStyle(thread, shieldSpec);
    await assertThreadRedlines18And19(page, thread);

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.ASSISTANT_THREAD_LIGHT, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });

    await setRenderSurfaceMode(
      page,
      VISUAL_CONSTANTS.RENDER_SURFACE_NATIVE,
      VISUAL_CONSTANTS.REDUCED_TRANSPARENCY_FALSE,
    );
    await assertOverlayShieldComputedStyle(thread, shieldSpec);
    await assertThreadInnerZeroBlurAndRadii(thread);
    await expect(page.locator(VISUAL_CONSTANTS.SUBTLE_CARD_SELECTOR)).toHaveCount(3);
  });

  test("verifies dark-wave assistant thread occlusion shield, native isolation, and captures baseline", async ({
    page,
  }) => {
    const thread = await openAssistantThreadWithConfirmCard(
      page,
      VISUAL_CONSTANTS.PRESETS.DARK_WAVE,
    );
    const shieldSpec = {
      minAlpha: VISUAL_CONSTANTS.DRAWER_OVERLAY_MIN_ALPHA,
      exactAlpha: VISUAL_CONSTANTS.DRAWER_OVERLAY_EXACT_ALPHA,
    };

    await assertOverlayShieldComputedStyle(thread, shieldSpec);
    await assertThreadRedlines18And19(page, thread);

    await expect(page).toHaveScreenshot(VISUAL_CONSTANTS.BASELINES.ASSISTANT_THREAD_DARK, {
      maxDiffPixelRatio: VISUAL_CONSTANTS.MAX_DIFF_PIXEL_RATIO,
      animations: "disabled",
    });

    await setRenderSurfaceMode(
      page,
      VISUAL_CONSTANTS.RENDER_SURFACE_NATIVE,
      VISUAL_CONSTANTS.REDUCED_TRANSPARENCY_FALSE,
    );
    await assertOverlayShieldComputedStyle(thread, shieldSpec);
    await assertThreadInnerZeroBlurAndRadii(thread);
    const subtleSurfaces = await page.evaluate((selector) => {
      return Array.from(document.querySelectorAll<HTMLElement>(selector)).map((el) => {
        const st = window.getComputedStyle(el);
        return { bg: st.backgroundColor, blur: st.backdropFilter };
      });
    }, VISUAL_CONSTANTS.SUBTLE_CARD_SELECTOR);
    expect(subtleSurfaces.length).toBeGreaterThan(0);
    for (const item of subtleSurfaces) {
      expect(item.bg).toBe(VISUAL_CONSTANTS.TRANSPARENT_BG_CSS);
      expect(item.blur).toBe(VISUAL_CONSTANTS.STYLE_NONE);
    }
  });

  test("verifies reducedTransparency opaque surfaces and reducedMotion static degradation for light and dark", async ({
    page,
  }) => {
    const scenarios = [
      {
        preset: VISUAL_CONSTANTS.PRESETS.LIGHT_REDUCED,
        expected: {
          panelBg: VISUAL_CONSTANTS.ASSISTANT_LIGHT_REDUCED_BG_RGB,
          traceBg: VISUAL_CONSTANTS.ASSISTANT_TRACE_LIGHT_REDUCED_BG_RGB,
          toggleBg: VISUAL_CONSTANTS.ASSISTANT_TRACE_TOGGLE_LIGHT_REDUCED_BG_RGB,
          thinkingBg: VISUAL_CONSTANTS.ASSISTANT_TRACE_THINKING_LIGHT_REDUCED_BG_RGB,
        },
      },
      {
        preset: VISUAL_CONSTANTS.PRESETS.DARK_REDUCED,
        expected: {
          panelBg: VISUAL_CONSTANTS.ASSISTANT_DARK_REDUCED_BG_RGB,
          traceBg: VISUAL_CONSTANTS.ASSISTANT_TRACE_DARK_REDUCED_BG_RGB,
          toggleBg: VISUAL_CONSTANTS.ASSISTANT_TRACE_TOGGLE_DARK_REDUCED_BG_RGB,
          thinkingBg: VISUAL_CONSTANTS.ASSISTANT_TRACE_THINKING_DARK_REDUCED_BG_RGB,
        },
      },
    ];
    for (const scenario of scenarios) {
      const thread = await openAssistantThreadWithConfirmCard(page, scenario.preset);
      await assertReducedAccessibilityRedline20(thread, scenario.expected);
    }
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.LIGHT_WARM);
    await setRenderSurfaceMode(
      page,
      VISUAL_CONSTANTS.RENDER_SURFACE_NATIVE,
      VISUAL_CONSTANTS.REDUCED_TRANSPARENCY_FALSE,
    );
    await assertNativeSubtleCardsTransparent(page);
  });

  test("verifies bubble proposal chips redline #19 (zero blur, zero shadow, 24px height, 9999px pill radius)", async ({
    page,
  }) => {
    await prepareVisualScene(page, VISUAL_CONSTANTS.PRESETS.DARK_WAVE);
    await switchVisualWindowMode(page, "hud");
    const input = page.getByLabel(VISUAL_CONSTANTS.PROMPT_INPUT_ARIA);
    await input.fill(VISUAL_CONSTANTS.ASSISTANT_CONSULT_PROMPT);
    await page.getByRole("button", { name: VISUAL_CONSTANTS.PROMPT_SUBMIT_ARIA }).click();

    const thread = page.getByLabel(VISUAL_CONSTANTS.ASSISTANT_THREAD_ARIA);
    await expect(thread).toBeVisible();
    const proposals = thread.locator(VISUAL_CONSTANTS.ASSISTANT_PROPOSAL_CHIP_SELECTOR);
    await expect(proposals).toHaveCount(VISUAL_CONSTANTS.ASSISTANT_PROPOSAL_EXPECTED_COUNT);

    const chipStyles = await proposals.evaluateAll((elements) =>
      elements.map((el) => {
        const st = window.getComputedStyle(el);
        const rect = el.getBoundingClientRect();
        return {
          backdropFilter: st.backdropFilter,
          boxShadow: st.boxShadow,
          borderRadius: st.borderRadius,
          height: rect.height,
        };
      }),
    );
    for (const chip of chipStyles) {
      expect(chip.backdropFilter).toBe(VISUAL_CONSTANTS.STYLE_NONE);
      expect(chip.boxShadow).toBe(VISUAL_CONSTANTS.STYLE_NONE);
      expect(chip.borderRadius).toBe(VISUAL_CONSTANTS.ASSISTANT_PROPOSAL_RADIUS_CSS);
      expect(
        Math.abs(chip.height - VISUAL_CONSTANTS.ASSISTANT_PROPOSAL_HEIGHT_PX),
      ).toBeLessThanOrEqual(VISUAL_CONSTANTS.GEOMETRY_TOLERANCE_PX);
    }
  });
});

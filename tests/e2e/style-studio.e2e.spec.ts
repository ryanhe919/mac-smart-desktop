// 验证 Style Studio 外观与风格工坊全页签、防遮挡热区、批量换装撤销、持久回显与拖拽设图 E2E 闭环。
import { type Locator, type Page, expect, test } from "@playwright/test";
import { STYLE_STUDIO_E2E as S } from "./businessE2eConstants";
import { E2E_CONSTANTS } from "./constants";
import {
  boxesOverlap,
  dispatchFileDropOnWidget,
  emitMockCanvasCommand,
  openLightWarmDesktop,
  openWidgetContextMenu,
  readLastHitRegions,
  requireBoundingBox,
  setMockTheme,
} from "./helpers";

/** 断言样式工坊浮层与目标小组件零遮挡且严格位于基准桌面视口边界内。 */
async function assertStudioAnchoredWithoutOverlap(
  studio: Locator,
  targetShell: Locator,
): Promise<void> {
  const studioBox = await requireBoundingBox(studio);
  const targetBox = await requireBoundingBox(targetShell);
  expect(boxesOverlap(studioBox, targetBox)).toBe(false);
  expect(studioBox.x).toBeGreaterThanOrEqual(0);
  expect(studioBox.y).toBeGreaterThanOrEqual(0);
  expect(studioBox.x + studioBox.width).toBeLessThanOrEqual(E2E_CONSTANTS.VIEWPORT_WIDTH + 1);
  expect(studioBox.y + studioBox.height).toBeLessThanOrEqual(E2E_CONSTANTS.VIEWPORT_HEIGHT + 1);
}

/** 通过 range 输入框填入目标数值并派发 React 可感知的输入变更事件。 */
async function setRangeValue(slider: Locator, nextValue: string): Promise<void> {
  await slider.fill(nextValue);
}

/** 校验风格页签中四种材质预设、强调色点阵、圆角与内容密度的实时切换效果。 */
async function verifyStyleTabControls(
  studio: Locator,
  targetShell: Locator,
  targetSurface: Locator,
): Promise<void> {
  await studio.locator('[data-preset-tile="frosted_photo"]').click();
  await expect(targetSurface).toHaveAttribute("data-widget-preset", "frosted_photo");
  await expect(targetSurface).toHaveAttribute("data-has-backdrop", "true");
  await expect(targetSurface).toHaveAttribute("data-card-ink", "light");
  await expect(targetShell.locator('[data-backdrop-kind="image"] img')).toHaveCount(1);

  await studio.locator('[data-preset-tile="aurora_mesh"]').click();
  await expect(targetSurface).toHaveAttribute("data-widget-preset", "aurora_mesh");
  await expect(
    targetShell.locator('[data-backdrop-kind="mesh"] .sd-card-backdrop-mesh'),
  ).toHaveCount(1);

  await studio.locator('[data-preset-tile="warm_paper"]').click();
  await expect(targetSurface).toHaveAttribute("data-widget-preset", "warm_paper");
  await expect(targetShell).toHaveAttribute("data-glass-style", "none");
  await expect(targetShell.locator(".sd-card-top-bar")).toHaveCount(1);

  await studio.locator('[data-preset-tile="neon_telemetry"]').click();
  await expect(targetSurface).toHaveAttribute("data-widget-preset", "neon_telemetry");
  await expect(targetSurface).toHaveAttribute("data-border-style", "glow");

  const emeraldBtn = studio.getByRole("button", { name: S.ACCENT_EMERALD_LABEL });
  await emeraldBtn.click();
  await expect(emeraldBtn).toHaveAttribute("aria-pressed", "true");
  await expect(targetShell).toHaveAttribute("data-tint-color", S.ACCENT_EMERALD_HEX);

  const systemAccentBtn = studio.getByRole("button", { name: S.ACCENT_SYSTEM_LABEL });
  await systemAccentBtn.click();
  await expect(systemAccentBtn).toHaveAttribute("aria-pressed", "true");

  await studio.getByRole("button", { name: S.CORNER_SHARP_LABEL }).click();
  await expect(targetShell).toHaveAttribute("data-corner-radius", "12");
  await studio.getByRole("button", { name: S.CORNER_COMPACT_LABEL }).click();
  await expect(targetShell).toHaveAttribute("data-corner-radius", "16");

  await studio.getByRole("button", { name: S.DENSITY_COMPACT_LABEL, exact: true }).click();
  await expect(targetSurface).toHaveAttribute("data-density", "compact");
  await studio.getByRole("button", { name: S.DENSITY_SPACIOUS_LABEL, exact: true }).click();
  await expect(targetSurface).toHaveAttribute("data-density", "spacious");
}

/** 校验背景图页签内置图、本地选图、AI 生图、光学滑块、WCAG 护盾、九宫格焦点与墨水极性。 */
async function verifyBackdropTabControls(
  page: Page,
  studio: Locator,
  targetShell: Locator,
  targetSurface: Locator,
): Promise<void> {
  await studio.getByRole("tab", { name: S.TAB_BACKDROP }).click();

  const alpineThumb = studio.locator(`[data-builtin-backdrop="${S.BUILTIN_ALPINE_ID}"]`);
  await alpineThumb.click();
  await expect(alpineThumb).toHaveAttribute("aria-pressed", "true");
  await expect(targetSurface).toHaveAttribute("data-widget-preset", "frosted_photo");
  await expect(studio.locator(".sd-studio-guardrail-badge")).toContainText(S.GUARDRAIL_TEXT);

  const kyotoThumb = studio.locator(`[data-builtin-backdrop="${S.BUILTIN_KYOTO_ID}"]`);
  await kyotoThumb.click();
  await expect(kyotoThumb).toHaveAttribute("aria-pressed", "true");
  await expect(studio.locator(".sd-studio-guardrail-badge")).toHaveCount(0);

  await studio.getByRole("button", { name: S.PICK_FILE_LABEL }).click();
  await expect(targetShell.locator('[data-backdrop-kind="image"]')).toBeVisible();

  await studio.getByLabel(S.AI_PROMPT_ARIA).fill(S.AI_PROMPT_WARM);
  await studio.getByRole("button", { name: S.AI_GENERATE_LABEL }).click();
  await expect(studio.locator(`[data-builtin-backdrop="${S.BUILTIN_SUNSET_ID}"]`)).toHaveAttribute(
    "aria-pressed",
    "true",
  );

  await setRangeValue(studio.getByLabel(S.BLUR_SLIDER_ARIA), "32");
  await expect(studio).toContainText("32px");
  await expect(targetShell.locator('[data-blur-preview="true"]')).toHaveCount(1);
  await setRangeValue(studio.getByLabel(S.OPACITY_SLIDER_ARIA), "80");
  await expect(studio).toContainText("80%");
  await setRangeValue(studio.getByLabel(S.VIGNETTE_SLIDER_ARIA), "45");
  await expect(studio).toContainText("45%");
  await page.waitForTimeout(S.DEBOUNCE_SETTLE_MS);

  await studio.getByRole("button", { name: S.SCRIM_LIGHT_LABEL, exact: true }).click();
  await expect(studio.locator(".sd-studio-guardrail-badge")).toContainText(S.GUARDRAIL_TEXT);

  const topLeftFocal = studio.getByRole("button", { name: S.FOCAL_TOP_LEFT_ARIA });
  await topLeftFocal.click();
  await expect(topLeftFocal).toHaveAttribute("aria-pressed", "true");
  await expect(targetShell.locator(".sd-card-backdrop-img").last()).toHaveCSS(
    "object-position",
    "15% 15%",
  );

  await studio.getByRole("button", { name: S.INK_DARK_LABEL, exact: true }).click();
  await expect(targetSurface).toHaveAttribute("data-card-ink", "dark");
  await studio.getByRole("button", { name: S.INK_LIGHT_LABEL, exact: true }).click();
  await expect(targetSurface).toHaveAttribute("data-card-ink", "light");
}

/** 校验微效页签四枚开关与外边框风格分段控制器的实时切换行为。 */
async function verifyEffectsTabControls(
  studio: Locator,
  targetShell: Locator,
  targetSurface: Locator,
): Promise<void> {
  await studio.getByRole("tab", { name: S.TAB_EFFECTS }).click();

  const eyebrowSwitch = studio.getByRole("switch", { name: S.TOGGLE_EYEBROW_LABEL });
  await expect(eyebrowSwitch).toBeChecked();
  await eyebrowSwitch.click();
  await expect(eyebrowSwitch).not.toBeChecked();
  await expect(targetShell.locator('[data-widget-eyebrow="true"]')).toHaveCount(0);
  await eyebrowSwitch.click();
  await expect(targetShell.locator('[data-widget-eyebrow="true"]')).toHaveCount(1);

  const topBarSwitch = studio.getByRole("switch", { name: S.TOGGLE_TOP_BAR_LABEL });
  await topBarSwitch.click();
  await expect(topBarSwitch).toBeChecked();
  await expect(targetShell.locator(".sd-card-top-bar")).toHaveCount(1);

  const grainSwitch = studio.getByRole("switch", { name: S.TOGGLE_GRAIN_LABEL });
  await grainSwitch.click();
  await expect(grainSwitch).not.toBeChecked();
  await expect(targetShell.locator(".sd-card-grain")).toHaveCount(0);
  await grainSwitch.click();
  await expect(targetShell.locator(".sd-card-grain")).toHaveCount(1);

  const specularSwitch = studio.getByRole("switch", { name: S.TOGGLE_SPECULAR_LABEL });
  await expect(specularSwitch).toBeChecked();
  await specularSwitch.click();
  await expect(specularSwitch).not.toBeChecked();

  await studio.getByRole("button", { name: S.BORDER_NONE_LABEL, exact: true }).click();
  await expect(targetSurface).toHaveAttribute("data-border-style", "none");
  await studio.getByRole("button", { name: S.BORDER_HAIRLINE_LABEL, exact: true }).click();
  await expect(targetSurface).toHaveAttribute("data-border-style", "hairline");
  await studio.getByRole("button", { name: S.BORDER_GLOW_LABEL, exact: true }).click();
  await expect(targetSurface).toHaveAttribute("data-border-style", "glow");
}

test.describe("Style Studio Appearance & Backdrop Drop E2E", () => {
  test("opens Style Studio via context menu and edit palette button with non-overlapping HitRegion", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const menu = await openWidgetContextMenu(page, E2E_CONSTANTS.PROJECT_WIDGET_ID);
    await menu.getByRole("menuitem", { name: S.MENU_LABEL }).click();

    const studio = page.getByRole("dialog", { name: S.DIALOG_ARIA });
    await expect(studio).toBeVisible();
    await assertStudioAnchoredWithoutOverlap(studio, projectShell);
    await expect
      .poll(async () => (await readLastHitRegions(page)).find((item) => item.id === S.HIT_ID))
      .toMatchObject({
        id: S.HIT_ID,
        cornerRadius: S.CORNER_RADIUS_PX,
        glassStyle: S.GLASS_STYLE,
      });

    await studio.getByRole("button", { name: S.DONE_LABEL, exact: true }).click();
    await expect(studio).toHaveCount(0);

    await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_ENTER_EDIT_MODE);
    await expect(page.locator('[data-edit-mode="true"]')).toBeVisible();
    await page.getByRole("button", { name: S.EDIT_PALETTE_PORTS_ARIA }).click();
    await expect(studio).toBeVisible();
    await assertStudioAnchoredWithoutOverlap(
      studio,
      page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`),
    );
  });

  test("exercises Style, Backdrop, and Effects tabs completely on DevPortsWidget", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const portsShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`);
    const portsSurface = portsShell.locator("section").first();
    const menu = await openWidgetContextMenu(page, E2E_CONSTANTS.DEV_PORTS_WIDGET_ID);
    await menu.getByRole("menuitem", { name: S.MENU_LABEL }).click();

    const studio = page.getByRole("dialog", { name: S.DIALOG_ARIA });
    await expect(studio).toBeVisible();

    await verifyStyleTabControls(studio, portsShell, portsSurface);
    await verifyBackdropTabControls(page, studio, portsShell, portsSurface);
    await verifyEffectsTabControls(studio, portsShell, portsSurface);
  });

  test("supports setAsDefault, applyToAll with 3s undo toast, persistence across theme refresh, and reset", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const portsShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`);
    const portsSurface = portsShell.locator("section").first();
    const projectSurface = page.locator(
      `[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"] section`,
    );

    const menu = await openWidgetContextMenu(page, E2E_CONSTANTS.DEV_PORTS_WIDGET_ID);
    await menu.getByRole("menuitem", { name: S.MENU_LABEL }).click();
    const studio = page.getByRole("dialog", { name: S.DIALOG_ARIA });
    await expect(studio).toBeVisible();

    await studio.locator('[data-preset-tile="warm_paper"]').click();
    await expect(portsSurface).toHaveAttribute("data-widget-preset", "warm_paper");

    await studio.getByRole("button", { name: S.SET_DEFAULT_LABEL }).click();
    await expect(page.locator(".sd-floating-toast")).toContainText(S.DEFAULT_TOAST);

    await studio.getByRole("button", { name: S.APPLY_ALL_LABEL }).click();
    await expect(page.locator('section[data-widget-preset="warm_paper"]')).toHaveCount(
      E2E_CONSTANTS.EXPECTED_WIDGET_COUNT,
    );
    const toast = page.locator(".sd-floating-toast");
    await expect(toast).toContainText(S.BATCH_WARM_PAPER_TOAST);
    await expect
      .poll(async () =>
        (await readLastHitRegions(page)).some((item) => item.id === S.UNDO_TOAST_HIT_ID),
      )
      .toBe(true);

    await toast.getByRole("button", { name: S.UNDO_LABEL }).click();
    await expect(page.locator(".sd-floating-toast")).toContainText(S.UNDO_RESTORED_TOAST);
    await expect(projectSurface).not.toHaveAttribute("data-widget-preset", "warm_paper");
    await expect(portsSurface).toHaveAttribute("data-widget-preset", "warm_paper");

    await studio.getByRole("button", { name: S.DONE_LABEL, exact: true }).click();
    await expect(studio).toHaveCount(0);

    await setMockTheme(page, {});
    await expect(portsSurface).toHaveAttribute("data-widget-preset", "warm_paper");

    const reopenMenu = await openWidgetContextMenu(page, E2E_CONSTANTS.DEV_PORTS_WIDGET_ID);
    await reopenMenu.getByRole("menuitem", { name: S.MENU_LABEL }).click();
    await expect(studio).toBeVisible();
    await studio.getByRole("button", { name: S.RESET_LABEL }).click();
    await expect(portsSurface).not.toHaveAttribute("data-widget-preset", "warm_paper");
  });

  test("rejects non-image file drop with toast and applies png drop opening Backdrop tab", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const briefShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID}"]`);
    const briefSurface = briefShell.locator("section").first();

    await dispatchFileDropOnWidget(
      page,
      E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID,
      "readme.txt",
      "text/plain",
      "plain text payload",
    );
    await expect(page.locator(".sd-floating-toast")).toContainText(S.INVALID_DROP_TOAST);
    await expect(page.getByRole("dialog", { name: S.DIALOG_ARIA })).toHaveCount(0);
    await expect(briefShell.locator('[data-backdrop-kind="image"]')).toHaveCount(0);

    await dispatchFileDropOnWidget(
      page,
      E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID,
      "backdrop.png",
      "image/png",
      "fake-png-bytes",
    );
    await expect(page.locator(".sd-floating-toast")).toContainText(S.APPLIED_DROP_TOAST);

    const studio = page.getByRole("dialog", { name: S.DIALOG_ARIA });
    await expect(studio).toBeVisible();
    await expect(studio.getByRole("tab", { name: S.TAB_BACKDROP })).toHaveAttribute(
      "aria-selected",
      "true",
    );
    await expect(briefSurface).toHaveAttribute("data-widget-preset", "frosted_photo");
    await expect(briefShell.locator('[data-backdrop-kind="image"]')).toHaveCount(1);
  });
});

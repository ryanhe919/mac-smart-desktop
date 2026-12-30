// 提供 Apple Liquid Glass 视觉回归与浮层磨砂遮蔽层真实计算样式校验辅助函数。
import { type Locator, type Page, expect } from "@playwright/test";
import { VISUAL_CONSTANTS } from "./constants";

/** 浏览器 Mock 控制对象最小窗口模式切换契约。 */
interface VisualMockControls {
  setWindowMode: (mode: "desktop" | "hud") => "desktop" | "hud";
}

/** 浮层计算样式不透明度区间预期参数。 */
export interface OverlayAlphaSpec {
  minAlpha: number;
  exactAlpha: number;
}

/** 打开指定视觉验收预设与分辨率视口并等待字体、布局与 5 张小组件稳定渲染。 */
export async function prepareVisualScene(
  page: Page,
  presetUrl: string,
  width: number = VISUAL_CONSTANTS.VIEWPORT_WIDTH,
  height: number = VISUAL_CONSTANTS.VIEWPORT_HEIGHT,
): Promise<void> {
  await page.setViewportSize({ width, height });
  await page.goto(presetUrl);
  await expect(page.locator("[data-widget-id]")).toHaveCount(
    VISUAL_CONSTANTS.EXPECTED_WIDGET_COUNT,
  );
  await settleFrames(page);
}

/** 等待字体加载与连续两帧绘制以确保计算样式与截图稳定。 */
export async function settleFrames(page: Page): Promise<void> {
  await page.evaluate(async () => {
    await document.fonts.ready;
    await new Promise<void>((resolve) => {
      window.requestAnimationFrame(() => window.requestAnimationFrame(() => resolve()));
    });
  });
}

/** 切换根节点渲染表面通道属性并确认其与降低透明度状态同步生效。 */
export async function setRenderSurfaceMode(
  page: Page,
  surface: "native" | "mock",
  expectedReducedTransparency: string,
): Promise<void> {
  await page.evaluate((nextSurface) => {
    document.documentElement.dataset.renderSurface = nextSurface;
  }, surface);
  await expect(page.locator("html")).toHaveAttribute("data-render-surface", surface);
  await expect(page.locator("html")).toHaveAttribute(
    "data-reduced-transparency",
    expectedReducedTransparency,
  );
}

/** 切换浏览器 Mock 窗口模式并等待目标模式容器渲染稳定。 */
export async function switchVisualWindowMode(page: Page, mode: "desktop" | "hud"): Promise<void> {
  await page.evaluate((nextMode) => {
    const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: VisualMockControls })
      .__SD_MOCK_BRIDGE__;
    controls?.setWindowMode(nextMode);
  }, mode);
  await expect(page.locator(`[data-window-mode="${mode}"]`)).toBeVisible();
  await settleFrames(page);
}

/** 在常用项目小组件锚点右键打开上下文菜单并返回菜单定位器。 */
export async function openProjectContextMenu(page: Page): Promise<Locator> {
  const projectCard = page.getByLabel(VISUAL_CONSTANTS.PROJECT_WIDGET_ARIA);
  await projectCard.click({
    button: "right",
    position: {
      x: VISUAL_CONSTANTS.MENU_ANCHOR_OFFSET_X,
      y: VISUAL_CONSTANTS.MENU_ANCHOR_OFFSET_Y,
    },
  });
  const menu = page.getByRole("menu");
  await expect(menu).toBeVisible();
  return menu;
}

/** 解析 CSS rgba、rgb 或 color(srgb ...) 背景字符串中的不透明度数值。 */
export function extractCssAlpha(cssColor: string): number {
  const rgbaMatch = /^rgba\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*,\s*([0-9.]+)\s*\)$/.exec(cssColor);
  if (rgbaMatch !== null && rgbaMatch[1] !== undefined) {
    return Number(rgbaMatch[1]);
  }
  const slashAlphaMatch = /\/\s*([0-9.]+)\s*\)$/.exec(cssColor);
  if (slashAlphaMatch !== null && slashAlphaMatch[1] !== undefined) {
    return Number(slashAlphaMatch[1]);
  }
  return VISUAL_CONSTANTS.OPAQUE_ALPHA;
}

/** 从计算样式 matrix 字符串解析水平与垂直缩放系数。 */
export function parseTransformScale(transform: string): { scaleX: number; scaleY: number } | null {
  const match = /^matrix\(([^,]+),\s*([^,]+),\s*([^,]+),\s*([^,]+),/.exec(transform);
  if (match === null || match[1] === undefined || match[4] === undefined) {
    return null;
  }
  const scaleX = Number(match[1]);
  const scaleY = Number(match[4]);
  return Number.isFinite(scaleX) && Number.isFinite(scaleY) ? { scaleX, scaleY } : null;
}

/** 核验全部小组件矩形均位于当前视口边界内且两两互不重叠。 */
export function assertNonOverlappingInBounds(
  rects: readonly { x: number; y: number; width: number; height: number }[],
  viewportWidth: number,
  viewportHeight: number,
): void {
  for (const rect of rects) {
    expect(rect.x).toBeGreaterThanOrEqual(0);
    expect(rect.y).toBeGreaterThanOrEqual(0);
    expect(rect.x + rect.width).toBeLessThanOrEqual(viewportWidth);
    expect(rect.y + rect.height).toBeLessThanOrEqual(viewportHeight);
  }
  for (let i = 0; i < rects.length; i += 1) {
    for (let j = i + 1; j < rects.length; j += 1) {
      const a = rects[i];
      const b = rects[j];
      if (a !== undefined && b !== undefined) {
        const overlaps =
          a.x < b.x + b.width &&
          a.x + a.width > b.x &&
          a.y < b.y + b.height &&
          a.y + a.height > b.y;
        expect(overlaps).toBe(false);
      }
    }
  }
}

/** 核验当前画面全部外层玻璃卡片均满足 22px 圆角、无越界无重叠且内部零嵌套 backdrop-filter。 */
export async function assertGlassGeometryAndSingleBlur(
  page: Page,
  viewportWidth: number = VISUAL_CONSTANTS.VIEWPORT_WIDTH,
  viewportHeight: number = VISUAL_CONSTANTS.VIEWPORT_HEIGHT,
): Promise<void> {
  const result = await page.evaluate(() => {
    const cards = Array.from(document.querySelectorAll<HTMLElement>(".sd-glass-subtle"));
    const radii = cards.map((card) => window.getComputedStyle(card).borderRadius);
    const rects = Array.from(document.querySelectorAll<HTMLElement>("[data-widget-id]")).map(
      (el) => {
        const box = el.getBoundingClientRect();
        return { x: box.x, y: box.y, width: box.width, height: box.height };
      },
    );
    let nestedBlur = 0;
    for (const card of cards) {
      for (const child of Array.from(card.querySelectorAll("*"))) {
        const filter = window.getComputedStyle(child).backdropFilter;
        if (filter && filter !== "none") {
          nestedBlur += 1;
        }
      }
    }
    return { count: cards.length, radii, rects, nestedBlur };
  });
  expect(result.count).toBe(VISUAL_CONSTANTS.EXPECTED_WIDGET_COUNT);
  for (const radius of result.radii) {
    expect(radius).toBe(VISUAL_CONSTANTS.OUTER_CORNER_RADIUS_CSS);
  }
  expect(result.nestedBlur).toBe(0);
  assertNonOverlappingInBounds(result.rects, viewportWidth, viewportHeight);
}

/** 核验开启降低透明度时全部桌面底层玻璃卡片关闭实时模糊并切为不透明实面。 */
export async function assertReducedTransparencyOpaque(page: Page): Promise<void> {
  const surfaces = await page.evaluate((selector) => {
    const cards = Array.from(document.querySelectorAll<HTMLElement>(selector));
    return cards.map((card) => {
      const style = window.getComputedStyle(card);
      return { bg: style.backgroundColor, blur: style.backdropFilter };
    });
  }, VISUAL_CONSTANTS.SUBTLE_CARD_SELECTOR);
  expect(surfaces).toHaveLength(VISUAL_CONSTANTS.EXPECTED_WIDGET_COUNT);
  for (const surface of surfaces) {
    expect(surface.blur).toBe(VISUAL_CONSTANTS.STYLE_NONE);
    expect(extractCssAlpha(surface.bg)).toBe(VISUAL_CONSTANTS.OPAQUE_ALPHA);
  }
}

/** 核验目标浮层满足磨砂遮蔽层的最低与精确不透明度、blur(28px) 滤镜与零文字阴影。 */
export async function assertOverlayShieldComputedStyle(
  locator: Locator,
  alphaSpec: OverlayAlphaSpec,
): Promise<void> {
  const computed = await locator.evaluate((el) => {
    const style = window.getComputedStyle(el);
    return {
      backgroundColor: style.backgroundColor,
      backdropFilter: style.backdropFilter,
      textShadow: style.textShadow,
    };
  });
  const alpha = extractCssAlpha(computed.backgroundColor);
  expect(alpha).toBeGreaterThanOrEqual(alphaSpec.minAlpha);
  expect(alpha).toBeCloseTo(alphaSpec.exactAlpha, VISUAL_CONSTANTS.OVERLAY_ALPHA_PRECISION_DIGITS);
  expect(computed.backdropFilter).toContain(VISUAL_CONSTANTS.OVERLAY_BLUR_TOKEN);
  expect(computed.textShadow).toBe(VISUAL_CONSTANTS.STYLE_NONE);
}

/** 核验真机 native 模式下全部桌面底层小组件保持零填充背景与零模糊以避免双重发闷。 */
export async function assertNativeSubtleCardsTransparent(page: Page): Promise<void> {
  const surfaces = await page.evaluate((selector) => {
    return Array.from(document.querySelectorAll<HTMLElement>(selector)).map((el) => {
      const style = window.getComputedStyle(el);
      return {
        backgroundColor: style.backgroundColor,
        backdropFilter: style.backdropFilter,
      };
    });
  }, VISUAL_CONSTANTS.SUBTLE_CARD_SELECTOR);
  expect(surfaces).toHaveLength(VISUAL_CONSTANTS.EXPECTED_WIDGET_COUNT);
  for (const surface of surfaces) {
    expect(surface.backgroundColor).toBe(VISUAL_CONSTANTS.TRANSPARENT_BG_CSS);
    expect(surface.backdropFilter).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  }
}

/** 核验匹配给定选择器的嵌套胶囊存在且全部严格满足零 backdrop-filter 单层模糊红线。 */
export async function assertNestedPillsHaveNoBackdropFilter(
  page: Page,
  selector: string,
): Promise<void> {
  const filters = await page.evaluate((query) => {
    return Array.from(document.querySelectorAll<HTMLElement>(query)).map(
      (el) => window.getComputedStyle(el).backdropFilter,
    );
  }, selector);
  expect(filters.length).toBeGreaterThan(0);
  for (const filter of filters) {
    expect(filter).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  }
}

/** 核验降透明模式下右键菜单切为完全不透明实面且关闭实时模糊与文字阴影。 */
export async function assertReducedContextMenuSolid(
  menu: Locator,
  expectedBackgroundColor: string,
): Promise<void> {
  const computed = await menu.evaluate((el) => {
    const style = window.getComputedStyle(el);
    return {
      backgroundColor: style.backgroundColor,
      backdropFilter: style.backdropFilter,
      textShadow: style.textShadow,
    };
  });
  expect(extractCssAlpha(computed.backgroundColor)).toBe(VISUAL_CONSTANTS.OPAQUE_ALPHA);
  expect(computed.backgroundColor).toBe(expectedBackgroundColor);
  expect(computed.backdropFilter).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(computed.textShadow).toBe(VISUAL_CONSTANTS.STYLE_NONE);
}

/** 核验红线 #15：快捷便签全出血零 14px 外框内距且上下文简报渲染更新时刻元信息行。 */
export async function assertQuickNoteFullBleedAndBriefMeta(page: Page): Promise<void> {
  const paddings = await page
    .locator(
      `[data-widget-id="${VISUAL_CONSTANTS.QUICK_NOTE_WIDGET_ID}"] ${VISUAL_CONSTANTS.SUBTLE_CARD_SELECTOR}`,
    )
    .evaluate((el) => {
      const style = window.getComputedStyle(el);
      return [style.paddingTop, style.paddingRight, style.paddingBottom, style.paddingLeft];
    });
  for (const pad of paddings) {
    expect(pad).toBe(VISUAL_CONSTANTS.ZERO_PX_CSS);
  }
  const briefMeta = page.locator(VISUAL_CONSTANTS.CONTEXT_BRIEF_META_SELECTOR);
  await expect(briefMeta).toBeVisible();
  await expect(briefMeta).toContainText(VISUAL_CONSTANTS.BRIEF_META_REGEX);
}

/** 核验红线 #21：native 态悬停触发指针高光后底层卡片仍维持零底色、零背景图、零模糊与零阴影。 */
export async function assertNativePointerSpecularIsolation(page: Page): Promise<void> {
  await setRenderSurfaceMode(
    page,
    VISUAL_CONSTANTS.RENDER_SURFACE_NATIVE,
    VISUAL_CONSTANTS.REDUCED_TRANSPARENCY_FALSE,
  );
  const projectShell = page.locator(`[data-widget-id="${VISUAL_CONSTANTS.PROJECT_WIDGET_ID}"]`);
  const projectCard = projectShell.locator(VISUAL_CONSTANTS.SUBTLE_CARD_SELECTOR);
  const box = await projectShell.boundingBox();
  expect(box).not.toBeNull();
  if (box === null) {
    return;
  }
  await page.mouse.move(
    box.x + VISUAL_CONSTANTS.HOVER_OFFSET_X,
    box.y + VISUAL_CONSTANTS.HOVER_OFFSET_Y,
  );
  await expect(projectCard).toHaveAttribute(
    VISUAL_CONSTANTS.POINTER_ACTIVE_ATTR,
    VISUAL_CONSTANTS.POINTER_ACTIVE_TRUE,
  );
  const surface = await projectCard.evaluate(
    (el, vars) => {
      const style = window.getComputedStyle(el);
      return {
        ptrX: el.style.getPropertyValue(vars.ptrX),
        ptrY: el.style.getPropertyValue(vars.ptrY),
        backgroundColor: style.backgroundColor,
        backgroundImage: style.backgroundImage,
        backdropFilter: style.backdropFilter,
        boxShadow: style.boxShadow,
      };
    },
    { ptrX: VISUAL_CONSTANTS.PTR_X_CSS_VAR, ptrY: VISUAL_CONSTANTS.PTR_Y_CSS_VAR },
  );
  expect(surface.ptrX).toMatch(/^\d+px$/);
  expect(surface.ptrY).toMatch(/^\d+px$/);
  expect(surface.backgroundColor).toBe(VISUAL_CONSTANTS.TRANSPARENT_BG_CSS);
  expect(surface.backgroundImage).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(surface.backdropFilter).toBe(VISUAL_CONSTANTS.STYLE_NONE);
  expect(surface.boxShadow).toBe(VISUAL_CONSTANTS.STYLE_NONE);
}

/** 核验红线 #12：自带标题的沙箱微组件容器不渲染重复外层顶标。 */
export async function assertSandboxNoDuplicateEyebrow(sandboxShell: Locator): Promise<void> {
  await expect(sandboxShell.locator(VISUAL_CONSTANTS.SANDBOX_EYEBROW_ICON_SELECTOR)).toHaveCount(0);
  await expect(sandboxShell.locator(VISUAL_CONSTANTS.WIDGET_EYEBROW_SELECTOR)).toHaveCount(0);
  await expect(sandboxShell.locator(VISUAL_CONSTANTS.WIDGET_BODY_SELECTOR)).toBeVisible();
}

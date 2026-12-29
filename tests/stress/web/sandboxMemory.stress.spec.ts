// 执行 M3-06 隔离 Web 压测：200 次沙箱微组件创建/刷新/归档删除与 100 次 HUD 切换内存稳定性验证。
import { type Page, expect, test } from "@playwright/test";
import { WEB_STRESS_CONSTANTS } from "./constants";

/** 浏览器窗口暴露的 Mock 控制对象与 V8 GC/内存接口最小契约。 */
interface StressWindow extends Window {
  gc?: () => void;
  __SD_MOCK_BRIDGE__?: {
    setWindowMode: (mode: "desktop" | "hud") => "desktop" | "hud";
    setTheme: (patch: Record<string, unknown>) => void;
    pushEvent: (topic: string, payload: unknown) => void;
  };
}

/** 带 Chromium 非标准 memory 扩展字段的 Performance 接口定义。 */
interface PerformanceWithMemory extends Performance {
  memory?: {
    usedJSHeapSize: number;
    totalJSHeapSize: number;
    jsHeapSizeLimit: number;
  };
}

/** 连续触发多次 V8 垃圾回收并返回当前已使用 JS 堆内存字节数。 */
async function collectHeapUsageBytes(page: Page): Promise<number> {
  const heapBytes = await page.evaluate(
    async ({ passes, delayMs }) => {
      const win = window as unknown as StressWindow;
      const perf = performance as PerformanceWithMemory;
      if (typeof win.gc !== "function") {
        throw new Error("window.gc is unavailable; launch Chromium with --js-flags=--expose-gc");
      }
      if (perf.memory === undefined) {
        throw new Error("performance.memory is unavailable in current Chromium runtime");
      }
      for (let i = 0; i < passes; i += 1) {
        win.gc();
        await new Promise<void>((resolve) => {
          window.requestAnimationFrame(() => {
            window.setTimeout(resolve, delayMs);
          });
        });
      }
      win.gc();
      return perf.memory.usedJSHeapSize;
    },
    {
      passes: WEB_STRESS_CONSTANTS.GC_PASS_COUNT,
      delayMs: WEB_STRESS_CONSTANTS.GC_SETTLE_DELAY_MS,
    },
  );
  return heapBytes;
}

/** 切换浏览器 Mock 窗口模式并等待根节点双态属性生效。 */
async function setWindowMode(page: Page, mode: "desktop" | "hud"): Promise<void> {
  await page.evaluate((nextMode) => {
    const win = window as unknown as StressWindow;
    win.__SD_MOCK_BRIDGE__?.setWindowMode(nextMode);
  }, mode);
  await expect(page.locator(`[data-window-mode="${mode}"]`)).toBeVisible();
}

/** 向沙箱微组件推送一次系统时间信号更新并按周期切换明暗外观以验证免重载刷新。 */
async function refreshSandboxRuntime(page: Page, cycleIndex: number): Promise<void> {
  const nextNow =
    WEB_STRESS_CONSTANTS.BASE_SYSTEM_TIME_MS + cycleIndex * WEB_STRESS_CONSTANTS.SIGNAL_STEP_MS;
  const toggleTheme = cycleIndex % WEB_STRESS_CONSTANTS.THEME_TOGGLE_INTERVAL === 0;
  const appearance =
    (cycleIndex / WEB_STRESS_CONSTANTS.THEME_TOGGLE_INTERVAL) % 2 === 0 ? "light" : "dark";
  await page.evaluate(
    ({ now, timezone, isoDate, shouldToggleTheme, nextAppearance }) => {
      const win = window as unknown as StressWindow;
      win.__SD_MOCK_BRIDGE__?.pushEvent("signal.updated", {
        signal: "system.time",
        data: { now, timezone, isoDate },
      });
      if (shouldToggleTheme) {
        win.__SD_MOCK_BRIDGE__?.setTheme({
          appearance: nextAppearance,
          wallpaperTone: nextAppearance,
        });
      }
    },
    {
      now: nextNow,
      timezone: WEB_STRESS_CONSTANTS.SYSTEM_TIMEZONE,
      isoDate: WEB_STRESS_CONSTANTS.SYSTEM_ISO_DATE,
      shouldToggleTheme: toggleTheme,
      nextAppearance: appearance,
    },
  );
}

/** 执行单轮沙箱微组件创建、信号刷新、右键收纳归档与抽屉永久删除完整闭环。 */
async function runSingleSandboxLifecycle(page: Page, cycleIndex: number): Promise<void> {
  const widgetId = `${WEB_STRESS_CONSTANTS.PROMPT_WIDGET_ID_PREFIX}${cycleIndex}`;
  const input = page.getByLabel(WEB_STRESS_CONSTANTS.PROMPT_INPUT_ARIA);
  await input.fill(`${WEB_STRESS_CONSTANTS.PROMPT_PREFIX}${cycleIndex}`);
  await page.getByRole("button", { name: WEB_STRESS_CONSTANTS.PROMPT_SUBMIT_ARIA }).click();

  const shell = page.locator(`[data-widget-id="${widgetId}"]`);
  await expect(shell).toBeVisible();
  const metric = shell.frameLocator("iframe").locator(WEB_STRESS_CONSTANTS.SANDBOX_METRIC_SELECTOR);
  await expect(metric).toHaveText(WEB_STRESS_CONSTANTS.COUNTDOWN_VALUE_PATTERN);

  await refreshSandboxRuntime(page, cycleIndex);

  await shell.locator("section").click({
    button: "right",
    position: {
      x: WEB_STRESS_CONSTANTS.SANDBOX_EYEBROW_CLICK_X,
      y: WEB_STRESS_CONSTANTS.SANDBOX_EYEBROW_CLICK_Y,
    },
  });
  await page.getByRole("menuitem", { name: WEB_STRESS_CONSTANTS.ARCHIVE_MENU_LABEL }).click();
  await expect(shell).toHaveCount(0);

  await page.getByRole("button", { name: WEB_STRESS_CONSTANTS.HUD_DRAWER_ARIA }).click();
  const drawer = page.getByRole("dialog", { name: WEB_STRESS_CONSTANTS.DRAWER_DIALOG_ARIA });
  await expect(drawer).toBeVisible();
  const archivedCard = drawer.locator(`[data-archived-widget-id="${widgetId}"]`);
  await archivedCard.locator(WEB_STRESS_CONSTANTS.DELETE_BTN_SELECTOR).click();
  await expect(archivedCard).toHaveCount(0);
  await drawer.getByRole("button", { name: WEB_STRESS_CONSTANTS.DRAWER_CLOSE_ARIA }).click();
  await expect(drawer).toHaveCount(0);
}

test.describe("M3-06 Isolated Web Sandbox & HUD Memory Stress Suite", () => {
  test("survives 200 sandbox create/refresh/archive-delete cycles and 100 HUD toggles under 30MB JS heap growth", async ({
    page,
  }) => {
    await page.goto(WEB_STRESS_CONSTANTS.PRESET_URL);
    await expect(page.locator("[data-widget-id]")).toHaveCount(
      WEB_STRESS_CONSTANTS.BASELINE_WIDGET_COUNT,
    );

    const baselineBytes = await collectHeapUsageBytes(page);

    await setWindowMode(page, "hud");
    for (let cycle = 1; cycle <= WEB_STRESS_CONSTANTS.SANDBOX_CYCLES; cycle += 1) {
      await runSingleSandboxLifecycle(page, cycle);
    }
    await setWindowMode(page, "desktop");

    for (let toggle = 1; toggle <= WEB_STRESS_CONSTANTS.HUD_TOGGLE_CYCLES; toggle += 1) {
      await setWindowMode(page, "hud");
      await setWindowMode(page, "desktop");
    }

    await expect(page.locator("[data-widget-id]")).toHaveCount(
      WEB_STRESS_CONSTANTS.BASELINE_WIDGET_COUNT,
    );
    await expect(page.locator("iframe")).toHaveCount(0);

    const finalBytes = await collectHeapUsageBytes(page);
    const baselineMB = baselineBytes / WEB_STRESS_CONSTANTS.BYTES_PER_MEGABYTE;
    const finalMB = finalBytes / WEB_STRESS_CONSTANTS.BYTES_PER_MEGABYTE;
    const deltaMB = (finalBytes - baselineBytes) / WEB_STRESS_CONSTANTS.BYTES_PER_MEGABYTE;

    process.stdout.write(
      `[STRESS][WebSandbox] sandboxCycles=${WEB_STRESS_CONSTANTS.SANDBOX_CYCLES} ` +
        `hudToggles=${WEB_STRESS_CONSTANTS.HUD_TOGGLE_CYCLES} ` +
        `baselineHeap=${baselineMB.toFixed(2)}MB finalHeap=${finalMB.toFixed(2)}MB ` +
        `netDelta=${deltaMB.toFixed(2)}MB limit=${WEB_STRESS_CONSTANTS.MAX_HEAP_GROWTH_MB.toFixed(2)}MB\n`,
    );

    expect(deltaMB).toBeLessThan(WEB_STRESS_CONSTANTS.MAX_HEAP_GROWTH_MB);
  });
});

// 提供 Playwright 业务全链路 E2E 用例共用的预设加载、几何判定、鼠标拖拽与 Mock Bridge 读取辅助函数。
import { type Locator, type Page, expect } from "@playwright/test";
import { E2E_CONSTANTS } from "./constants";

/** 浏览器 Mock Bridge 上报的单个热区几何结构。 */
export interface MockHitRegion {
  x: number;
  y: number;
  width: number;
  height: number;
  id?: string;
  cornerRadius?: number;
  glassStyle?: string;
  tintColor?: string;
  isHovered?: boolean;
}

/** 浏览器 Mock Bridge 最近一次记录的安全动作条目结构。 */
export interface MockActionRecord {
  widgetId: string;
  action: {
    type: string;
    projectPath?: string;
    editorId?: string;
    filePath?: string;
    directoryPath?: string;
    url?: string;
    text?: string;
  };
}

/** 浏览器窗口暴露的 Mock Bridge 观测接口子集。 */
export interface BrowserMockBridge {
  getLastAction: () => MockActionRecord | null;
  getLastHitRegions: () => { regions: MockHitRegion[]; isDragging: boolean };
  setTheme: (patch: Record<string, unknown>) => void;
  setWindowMode: (mode: "desktop" | "hud") => "desktop" | "hud";
  emitCanvasCommand: (command: "open_drawer" | "enter_edit_mode") => void;
}

/** 边界框平面矩形结构。 */
export interface BoxRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** 打开亮色温暖壁纸预设并等待 5 张桌面小组件完整渲染就绪。 */
export async function openLightWarmDesktop(page: Page): Promise<void> {
  await page.goto(E2E_CONSTANTS.LIGHT_WARM_URL);
  await expect(page.locator("[data-widget-id]")).toHaveCount(E2E_CONSTANTS.EXPECTED_WIDGET_COUNT);
  await expect(page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`)).toBeVisible();
}

/** 获取定位器当前非空边界框并在不可见时抛出断言错误。 */
export async function requireBoundingBox(locator: Locator): Promise<BoxRect> {
  const box = await locator.boundingBox();
  expect(box).not.toBeNull();
  if (box === null) {
    throw new Error("Expected element to have a visible bounding box");
  }
  return box;
}

/** 判断两个视口矩形是否存在非零面积重叠。 */
export function boxesOverlap(a: BoxRect, b: BoxRect): boolean {
  return a.x < b.x + b.width && a.x + a.width > b.x && a.y < b.y + b.height && a.y + a.height > b.y;
}

/** 从浏览器窗口 Mock Bridge 读取最新一次记录的安全动作。 */
export async function readLastMockAction(page: Page): Promise<MockActionRecord | null> {
  return page.evaluate(() => {
    const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
      .__SD_MOCK_BRIDGE__;
    return controls === undefined ? null : controls.getLastAction();
  });
}

/** 从浏览器窗口 Mock Bridge 读取最新一次上报的热区集合。 */
export async function readLastHitRegions(page: Page): Promise<MockHitRegion[]> {
  return page.evaluate(() => {
    const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
      .__SD_MOCK_BRIDGE__;
    return controls === undefined ? [] : controls.getLastHitRegions().regions;
  });
}

/** 等待项目舱热区同步至目标悬浮态并返回匹配的完整热区对象。 */
export async function waitForProjectHitRegion(
  page: Page,
  expectedHovered: boolean,
): Promise<MockHitRegion> {
  await expect
    .poll(async () =>
      (await readLastHitRegions(page)).find((item) => item.id === E2E_CONSTANTS.PROJECT_WIDGET_ID),
    )
    .toMatchObject({
      id: E2E_CONSTANTS.PROJECT_WIDGET_ID,
      tintColor: E2E_CONSTANTS.PROJECT_PODS_TINT_HEX,
      isHovered: expectedHovered,
    });
  const matched = (await readLastHitRegions(page)).find(
    (item) => item.id === E2E_CONSTANTS.PROJECT_WIDGET_ID,
  );
  if (matched === undefined) {
    throw new Error("Expected project widget HitRegion to be present");
  }
  return matched;
}

/** 从浏览器计算样式 matrix 字符串解析 X 与 Y 缩放系数。 */
export function parseMatrixScale(transform: string): { scaleX: number; scaleY: number } | null {
  const match = /^matrix\(([^,]+),\s*([^,]+),\s*([^,]+),\s*([^,]+),/.exec(transform);
  if (match === null || match[1] === undefined || match[4] === undefined) {
    return null;
  }
  const scaleX = Number(match[1]);
  const scaleY = Number(match[4]);
  return Number.isFinite(scaleX) && Number.isFinite(scaleY) ? { scaleX, scaleY } : null;
}

/** 使用真实鼠标指针事件将指定起点平滑拖拽至终点。 */
export async function performMouseDrag(
  page: Page,
  startX: number,
  startY: number,
  endX: number,
  endY: number,
): Promise<void> {
  await page.mouse.move(startX, startY);
  await page.mouse.down();
  await page.mouse.move(endX, endY, { steps: E2E_CONSTANTS.MOUSE_DRAG_STEPS });
  await page.mouse.up();
}

/** 切换浏览器 Mock Bridge 窗口双态模式并等待根节点属性同步。 */
export async function setMockWindowMode(page: Page, mode: "desktop" | "hud"): Promise<void> {
  await page.evaluate((nextMode) => {
    const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
      .__SD_MOCK_BRIDGE__;
    controls?.setWindowMode(nextMode);
  }, mode);
  await expect(page.locator(`[data-window-mode="${mode}"]`)).toBeVisible();
}

/** 向浏览器 Mock Bridge 推送原生菜单栏触发的 canvas.command 控制指令。 */
export async function emitMockCanvasCommand(
  page: Page,
  command: "open_drawer" | "enter_edit_mode",
): Promise<void> {
  await page.evaluate((nextCommand) => {
    const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
      .__SD_MOCK_BRIDGE__;
    controls?.emitCanvasCommand(nextCommand);
  }, command);
}

/** 在当前可见的 Smart Prompt Bar 中输入自然语言需求并点击提交。 */
export async function submitPromptInBar(page: Page, promptText: string): Promise<void> {
  const input = page.getByLabel(E2E_CONSTANTS.PROMPT_INPUT_ARIA);
  await expect(input).toBeVisible();
  await input.fill(promptText);
  await page.getByRole("button", { name: E2E_CONSTANTS.PROMPT_SUBMIT_ARIA }).click();
}

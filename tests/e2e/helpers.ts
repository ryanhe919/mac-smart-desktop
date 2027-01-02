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
  getExecutedActions: () => readonly MockActionRecord[];
  getLastHitRegions: () => { regions: MockHitRegion[]; isDragging: boolean };
  setTheme: (patch: Record<string, unknown>) => void;
  setWindowMode: (mode: "desktop" | "hud") => "desktop" | "hud";
  emitCanvasCommand: (command: "open_drawer" | "enter_edit_mode") => void;
  pushEvent: (topic: string, payload: unknown) => void;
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

/** 向浏览器 Mock Bridge 主动推送指定主题的增量事件载荷。 */
export async function pushMockEvent(page: Page, topic: string, payload: unknown): Promise<void> {
  await page.evaluate(
    ({ nextTopic, nextPayload }) => {
      const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
        .__SD_MOCK_BRIDGE__;
      controls?.pushEvent(nextTopic, nextPayload);
    },
    { nextTopic: topic, nextPayload: payload },
  );
}

/** 通过浏览器 Mock Bridge 实时推送主题补丁并触发画布与沙箱同步。 */
export async function setMockTheme(page: Page, patch: Record<string, unknown>): Promise<void> {
  await page.evaluate((nextPatch) => {
    const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
      .__SD_MOCK_BRIDGE__;
    controls?.setTheme(nextPatch);
  }, patch);
}

/** 从浏览器窗口 Mock Bridge 读取完整已执行安全动作历史记录列表。 */
export async function readExecutedMockActions(page: Page): Promise<readonly MockActionRecord[]> {
  return page.evaluate(() => {
    const controls = (window as unknown as { __SD_MOCK_BRIDGE__?: BrowserMockBridge })
      .__SD_MOCK_BRIDGE__;
    return controls === undefined ? [] : controls.getExecutedActions();
  });
}

/** 右键点击指定桌面小组件玻璃表面边缘或中心并等待上下文菜单展开可见。 */
export async function openWidgetContextMenu(
  page: Page,
  widgetId: string,
  useCornerEdge = false,
): Promise<Locator> {
  const surface = page.locator(`[data-widget-id="${widgetId}"] section`).first();
  if (useCornerEdge) {
    await surface.click({ button: "right", position: { x: 28, y: 6 } });
  } else {
    await surface.click({ button: "right" });
  }
  const menu = page.getByRole("menu");
  await expect(menu).toBeVisible();
  return menu;
}

/** 向指定桌面小组件玻璃表面派发携带单个模拟文件的拖放事件序列。 */
export async function dispatchFileDropOnWidget(
  page: Page,
  widgetId: string,
  fileName: string,
  mimeType: string,
  content: string,
): Promise<void> {
  const surface = page.locator(`[data-widget-id="${widgetId}"] section`).first();
  await surface.evaluate(
    (el, payload) => {
      const dt = new DataTransfer();
      dt.items.add(new File([payload.content], payload.fileName, { type: payload.mimeType }));
      const eventInit = { bubbles: true, cancelable: true, dataTransfer: dt };
      el.dispatchEvent(new DragEvent("dragenter", eventInit));
      el.dispatchEvent(new DragEvent("dragover", eventInit));
      el.dispatchEvent(new DragEvent("drop", eventInit));
    },
    { fileName, mimeType, content },
  );
}

/** 断言当前桌面全部活跃小组件严格位于视口边界内且两两零重叠。 */
export async function assertWidgetsWithinViewportAndNoOverlap(page: Page): Promise<void> {
  const shells = page.locator("[data-widget-id]");
  const count = await shells.count();
  const boxes: BoxRect[] = [];
  for (let idx = 0; idx < count; idx += 1) {
    const box = await requireBoundingBox(shells.nth(idx));
    expect(box.x).toBeGreaterThanOrEqual(0);
    expect(box.y).toBeGreaterThanOrEqual(0);
    expect(box.x + box.width).toBeLessThanOrEqual(E2E_CONSTANTS.VIEWPORT_WIDTH + 1);
    expect(box.y + box.height).toBeLessThanOrEqual(E2E_CONSTANTS.VIEWPORT_HEIGHT + 1);
    boxes.push(box);
  }
  for (let i = 0; i < boxes.length; i += 1) {
    for (let j = i + 1; j < boxes.length; j += 1) {
      const first = boxes[i];
      const second = boxes[j];
      if (first !== undefined && second !== undefined) {
        expect(boxesOverlap(first, second)).toBe(false);
      }
    }
  }
}

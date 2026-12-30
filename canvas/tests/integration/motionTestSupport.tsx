// 提供小组件 FLIP 动效与五类浮层对称退场集成测试共用的几何桩、动画录制器与可控桥接工具。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  type MockBridgeControls,
  type SandboxWidgetInstance,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { act, fireEvent, render, screen } from "@testing-library/react";
import { expect, vi } from "vitest";
import { App } from "../../src/App";
import { cloneFixtureSnapshot } from "./bentoTestSupport";
import { BRIDGE_INTEGRATION_CONSTANTS } from "./constants";
import { MOTION_INTEGRATION_CONSTANTS } from "./motionConstants";

/** 记录测试期间捕获的单次 Element.prototype.animate 调用与控制句柄。 */
export interface RecordedAnimationCall {
  element: HTMLElement;
  keyframes: Keyframe[];
  options: KeyframeAnimationOptions;
  animation: FakeAnimationHandle;
}

/** 模拟 Web Animation 句柄以支持中断时间注入与取消观测。 */
export interface FakeAnimationHandle {
  currentTime: number;
  onfinish: (() => void) | null;
  oncancel: (() => void) | null;
  cancel: ReturnType<typeof vi.fn>;
  finish: () => void;
}

/** 可拦截落位 RPC 与观测全部 Bridge 请求的测试桥接返回结构。 */
export interface MotionTestBridge {
  client: BridgeClient;
  controls: MockBridgeControls;
  calls: { method: BridgeMethodName; params: unknown }[];
  setPlacementInterceptor: (
    interceptor:
      | ((
          params: BridgeMethodMap[typeof BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]["params"],
        ) => Promise<BridgeMethodMap[typeof BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]["result"]>)
      | null,
  ) => void;
}

/** 构造完整 DOMRect 结构对象供 jsdom 几何桩返回。 */
function makeDomRect(x: number, y: number, width: number, height: number): DOMRect {
  return {
    x,
    y,
    left: x,
    top: y,
    width,
    height,
    right: x + width,
    bottom: y + height,
    toJSON: () => ({}),
  };
}

/** 解析单个网格坐标样式片段返回零基起始索引与跨度。 */
function parseGridTrack(raw: string): { start: number; span: number } | null {
  const match = MOTION_INTEGRATION_CONSTANTS.GRID_TRACK_REGEX.exec(raw.trim());
  if (match === null) {
    return null;
  }
  return { start: Number(match[1]) - 1, span: Number(match[2]) };
}

/** 将内联 translate3d 位移与中心 scale 缩放变换应用至网格基准矩形。 */
function applyInlineTransformToRect(
  left: number,
  top: number,
  width: number,
  height: number,
  transform: string,
): DOMRect {
  let nextLeft = left;
  let nextTop = top;
  let nextWidth = width;
  let nextHeight = height;
  const translateMatch = MOTION_INTEGRATION_CONSTANTS.TRANSLATE3D_REGEX.exec(transform);
  if (translateMatch !== null) {
    nextLeft += Number(translateMatch[1]);
    nextTop += Number(translateMatch[2]);
  }
  const scaleMatch = MOTION_INTEGRATION_CONSTANTS.SCALE_REGEX.exec(transform);
  if (scaleMatch !== null) {
    const sx = Number(scaleMatch[1]);
    const sy = scaleMatch[2] !== undefined ? Number(scaleMatch[2]) : sx;
    const scaledW = nextWidth * sx;
    const scaledH = nextHeight * sy;
    nextLeft -= (scaledW - nextWidth) / 2;
    nextTop -= (scaledH - nextHeight) / 2;
    nextWidth = scaledW;
    nextHeight = scaledH;
  }
  return makeDomRect(nextLeft, nextTop, nextWidth, nextHeight);
}

/** 根据 12x8 网格样式与实时拖拽缩放内联样式计算近似真实视口边界矩形。 */
function computeGridElementRect(element: HTMLElement): DOMRect | null {
  const col = parseGridTrack(element.style.gridColumn);
  const row = parseGridTrack(element.style.gridRow);
  if (col === null || row === null) {
    return null;
  }
  const pad = LAYOUT_CONSTANTS.SAFE_EDGE_PADDING_PX;
  const gap = LAYOUT_CONSTANTS.GRID_GAP_PX;
  const cols = MOTION_INTEGRATION_CONSTANTS.GRID_COLUMNS;
  const rows = MOTION_INTEGRATION_CONSTANTS.GRID_ROWS;
  const cellW = (MOTION_INTEGRATION_CONSTANTS.CANVAS_WIDTH_PX - pad * 2 - gap * (cols - 1)) / cols;
  const cellH = (MOTION_INTEGRATION_CONSTANTS.CANVAS_HEIGHT_PX - pad * 2 - gap * (rows - 1)) / rows;
  const left = pad + col.start * (cellW + gap);
  const top = pad + row.start * (cellH + gap);
  let width = col.span * cellW + (col.span - 1) * gap;
  let height = row.span * cellH + (row.span - 1) * gap;

  const widthMatch = MOTION_INTEGRATION_CONSTANTS.PX_VALUE_REGEX.exec(element.style.width);
  const heightMatch = MOTION_INTEGRATION_CONSTANTS.PX_VALUE_REGEX.exec(element.style.height);
  if (widthMatch !== null && heightMatch !== null) {
    width = Number(widthMatch[1]);
    height = Number(heightMatch[1]);
  }
  return applyInlineTransformToRect(left, top, width, height, element.style.transform);
}

/** 安装基于网格轨道与手势内联样式的 getBoundingClientRect 几何桩并返回恢复函数。 */
export function installGridGeometrySpy(): () => void {
  const { CANVAS_WIDTH_PX, CANVAS_HEIGHT_PX, DEFAULT_HIT_RECT } = MOTION_INTEGRATION_CONSTANTS;
  const spy = vi.spyOn(HTMLElement.prototype, "getBoundingClientRect").mockImplementation(function (
    this: HTMLElement,
  ) {
    if (this.tagName === "MAIN") {
      return makeDomRect(0, 0, CANVAS_WIDTH_PX, CANVAS_HEIGHT_PX);
    }
    const gridRect = computeGridElementRect(this);
    if (gridRect !== null) {
      return gridRect;
    }
    if (
      this.getAttribute(LAYOUT_CONSTANTS.HIT_REGION_ATTR) ===
      LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE
    ) {
      return makeDomRect(
        DEFAULT_HIT_RECT.x,
        DEFAULT_HIT_RECT.y,
        DEFAULT_HIT_RECT.width,
        DEFAULT_HIT_RECT.height,
      );
    }
    return makeDomRect(0, 0, 0, 0);
  });
  return () => spy.mockRestore();
}

/** 构造可控的模拟 Web Animation 句柄以观测取消与完成回调。 */
function createFakeAnimationHandle(): FakeAnimationHandle {
  const handle: FakeAnimationHandle = {
    currentTime: 0,
    onfinish: null,
    oncancel: null,
    cancel: vi.fn(() => {
      handle.oncancel?.();
    }),
    finish: () => {
      handle.onfinish?.();
    },
  };
  return handle;
}

/** 安装 Element.prototype.animate 录制桩以便断言 FLIP 关键帧、时长与中断衔接。 */
export function installAnimateRecorder(): {
  records: RecordedAnimationCall[];
  clear: () => void;
  restore: () => void;
} {
  const records: RecordedAnimationCall[] = [];
  const original = HTMLElement.prototype.animate;
  const stub = function (
    this: HTMLElement,
    keyframes: Keyframe[] | PropertyIndexedKeyframes | null,
    options?: number | KeyframeAnimationOptions,
  ): Animation {
    const normalizedFrames = Array.isArray(keyframes) ? keyframes : [];
    const normalizedOptions: KeyframeAnimationOptions =
      typeof options === "number" ? { duration: options } : (options ?? {});
    const handle = createFakeAnimationHandle();
    records.push({
      element: this,
      keyframes: normalizedFrames,
      options: normalizedOptions,
      animation: handle,
    });
    return handle as unknown as Animation;
  };
  Object.defineProperty(HTMLElement.prototype, "animate", {
    configurable: true,
    writable: true,
    value: stub,
  });
  return {
    records,
    clear: () => {
      records.length = 0;
    },
    restore: () => {
      Object.defineProperty(HTMLElement.prototype, "animate", {
        configurable: true,
        writable: true,
        value: original,
      });
    },
  };
}

/** 创建支持记录全部 RPC 与按需拦截落位请求的原生模式测试 Bridge。 */
export function createMotionTestBridge(initialSnapshot?: StateSnapshot): MotionTestBridge {
  const inner = createMockBridge(initialSnapshot);
  const controls = inner.mockControls;
  if (controls === undefined) {
    throw new Error("Expected mockControls on createMockBridge()");
  }
  const calls: { method: BridgeMethodName; params: unknown }[] = [];
  let placementInterceptor:
    | ((
        params: BridgeMethodMap[typeof BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]["params"],
      ) => Promise<BridgeMethodMap[typeof BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]["result"]>)
    | null = null;
  const client: BridgeClient = {
    mode: "native",
    request: <M extends BridgeMethodName>(method: M, params: BridgeMethodMap[M]["params"]) => {
      calls.push({ method, params });
      if (method === BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT && placementInterceptor !== null) {
        return placementInterceptor(
          params as BridgeMethodMap[typeof BRIDGE_METHODS.WIDGET_UPDATE_PLACEMENT]["params"],
        ) as Promise<BridgeMethodMap[M]["result"]>;
      }
      return inner.request(method, params);
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return {
    client,
    controls,
    calls,
    setPlacementInterceptor: (interceptor) => {
      placementInterceptor = interceptor;
    },
  };
}

/** 构造用于验证归档退出幽灵零 iframe 约束的隔离沙箱测试小组件实例。 */
export function makeMotionSandboxWidget(): SandboxWidgetInstance {
  return {
    id: MOTION_INTEGRATION_CONSTANTS.SANDBOX_EXIT_WIDGET_ID,
    title: MOTION_INTEGRATION_CONSTANTS.SANDBOX_EXIT_WIDGET_TITLE,
    renderMode: "sandbox",
    source: "user_prompt",
    status: "active",
    locked: false,
    sizeHint: "S",
    grid: MOTION_INTEGRATION_CONSTANTS.SANDBOX_EXIT_GRID,
    priorityScore: 0.7,
    userPrompt: "sandbox exit motion test",
    capabilities: { subscriptions: [], actions: [], storage: false },
    state: {},
    version: 1,
    createdAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    updatedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    lastInteractedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
    sandbox: {
      bundleVersion: 1,
      html: MOTION_INTEGRATION_CONSTANTS.SANDBOX_EXIT_HTML,
      cspProfile: "strict_no_network",
      auditedAt: BRIDGE_INTEGRATION_CONSTANTS.VALID_TS_MS,
      contentHash: MOTION_INTEGRATION_CONSTANTS.SANDBOX_EXIT_HASH,
    },
  };
}

/** 刷新挂起的微任务队列以在假时钟模式下稳定推进 React 状态更新。 */
export async function flushMicrotasks(): Promise<void> {
  await act(async () => {
    await Promise.resolve();
    await Promise.resolve();
  });
}

/** 向画布推送全新快照并刷新渲染周期。 */
export async function pushSnapshotUpdate(
  controls: MockBridgeControls,
  snapshot: StateSnapshot,
): Promise<void> {
  await act(async () => {
    controls.pushEvent(BRIDGE_EVENT_TOPICS.STATE_SNAPSHOT, snapshot);
    await Promise.resolve();
  });
}

/** 清理测试在 document.documentElement 写入的主题与渲染表面属性。 */
export function resetMotionDom(): void {
  Reflect.deleteProperty(window, BRIDGE_CONSTANTS.GLOBAL_MOCK_CONTROLS_KEY);
  document.documentElement.removeAttribute("style");
  document.documentElement.removeAttribute("data-appearance");
  document.documentElement.removeAttribute("data-wallpaper-tone");
  document.documentElement.removeAttribute("data-reduced-transparency");
  document.documentElement.removeAttribute("data-reduced-motion");
  document.documentElement.removeAttribute("data-render-surface");
}

/** 通过右键活跃项目舱进入桌面编辑模式。 */
export function enterEditModeFromContextMenu(): void {
  const projectCard = screen.getByLabelText(MOTION_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA);
  fireEvent.contextMenu(projectCard, {
    clientX: MOTION_INTEGRATION_CONSTANTS.CONTEXT_MENU_X,
    clientY: MOTION_INTEGRATION_CONSTANTS.CONTEXT_MENU_Y,
  });
  fireEvent.click(
    screen.getByRole("menuitem", {
      name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL,
    }),
  );
}

/** 在编辑模式下对指定未锁定卡片执行一次跨格指针拖拽手势并断言吸附虚框出现。 */
export function dragWidgetInEditMode(container: HTMLElement, widgetId: string): void {
  const shell = container.querySelector<HTMLElement>(`[data-widget-id="${widgetId}"]`);
  const card = shell?.querySelector<HTMLElement>(".sd-glass-card") ?? null;
  expect(shell).not.toBeNull();
  expect(card).not.toBeNull();
  if (shell === null || card === null) {
    return;
  }
  const rect = shell.getBoundingClientRect();
  const startX = rect.left + MOTION_INTEGRATION_CONSTANTS.DRAG_START_OFFSET_PX;
  const startY = rect.top + MOTION_INTEGRATION_CONSTANTS.DRAG_START_OFFSET_PX;
  fireEvent.pointerDown(card, { button: 0, clientX: startX, clientY: startY });
  fireEvent.pointerMove(window, {
    clientX: startX + MOTION_INTEGRATION_CONSTANTS.DRAG_MOVE_DELTA_X_PX,
    clientY: startY + MOTION_INTEGRATION_CONSTANTS.DRAG_MOVE_DELTA_Y_PX,
  });
  expect(container.querySelector(MOTION_INTEGRATION_CONSTANTS.SNAP_GHOST_SELECTOR)).not.toBeNull();
  fireEvent.pointerUp(window, {
    clientX: startX + MOTION_INTEGRATION_CONSTANTS.DRAG_MOVE_DELTA_X_PX,
    clientY: startY + MOTION_INTEGRATION_CONSTANTS.DRAG_MOVE_DELTA_Y_PX,
  });
}

/** 在编辑模式下拖拽上下文简报右下角缩放手柄触发尺寸扩展提交。 */
export function dragBriefResizeHandle(container: HTMLElement): HTMLElement | null {
  const briefShell = container.querySelector<HTMLElement>(
    `[data-widget-id="${MOTION_INTEGRATION_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID}"]`,
  );
  const handle = screen.getByRole("button", {
    name: MOTION_INTEGRATION_CONSTANTS.EXPECTED_RESIZE_HANDLE_ARIA,
  });
  const rect = briefShell?.getBoundingClientRect();
  const endX = (rect?.right ?? 0) + MOTION_INTEGRATION_CONSTANTS.RESIZE_DELTA_X_PX;
  const endY = (rect?.bottom ?? 0) + MOTION_INTEGRATION_CONSTANTS.RESIZE_DELTA_Y_PX;
  fireEvent.pointerDown(handle, {
    button: 0,
    clientX: rect?.right ?? 0,
    clientY: rect?.bottom ?? 0,
  });
  fireEvent.pointerMove(window, { clientX: endX, clientY: endY });
  fireEvent.pointerUp(window, { clientX: endX, clientY: endY });
  return briefShell;
}

/** 构造挂起直至手动释放的落位 RPC 拦截器以便验证单步乐观提交。 */
export function installDeferredPlacement(bridge: MotionTestBridge): () => Promise<void> {
  let release: (() => void) | null = null;
  bridge.setPlacementInterceptor(async (params) => {
    await new Promise<void>((resolve) => {
      release = resolve;
    });
    const base = cloneFixtureSnapshot().widgets.find((item) => item.id === params.widgetId);
    if (base === undefined) {
      throw new Error("missing widget");
    }
    return { widget: { ...base, grid: params.grid, locked: params.locked } };
  });
  return async () => {
    await act(async () => {
      release?.();
      await Promise.resolve();
    });
  };
}

/** 筛选目标小组件指定子容器上触发的全部 Web Animation 录制记录。 */
export function findWidgetAnimations(
  records: readonly RecordedAnimationCall[],
  widgetId: string,
  selector: string,
): RecordedAnimationCall[] {
  return records.filter(
    (entry) =>
      entry.element.closest(`[data-widget-id="${widgetId}"]`) !== null &&
      entry.element.matches(selector),
  );
}

/** 在几何与动画测试桩环境中挂载 App 并在回调完成后自动释放全部资源。 */
export async function withMotionApp(
  options: { snapshot?: StateSnapshot; fakeTimers?: boolean },
  run: (ctx: {
    container: HTMLElement;
    bridge: MotionTestBridge;
    recorder: ReturnType<typeof installAnimateRecorder>;
  }) => Promise<void>,
): Promise<void> {
  if (options.fakeTimers === true) {
    vi.useFakeTimers();
  }
  const restoreRects = installGridGeometrySpy();
  const recorder = installAnimateRecorder();
  const bridge = createMotionTestBridge(options.snapshot);
  try {
    const { container } = render(<App bridgeClient={bridge.client} />);
    await flushMicrotasks();
    await run({ container, bridge, recorder });
  } finally {
    recorder.restore();
    restoreRects();
    bridge.client.dispose();
  }
}

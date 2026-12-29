// 验证 GlassSurface 指针取消与编辑拖拽抑制、显式顶标属性及 native 渲染面错峰延迟归零规则。
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { GlassSurface } from "@design-system/GlassSurface";
import { POINTER_SPECULAR_CONSTANTS } from "@design-system/constants";
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { cloneFixtureSnapshot, renderSingleWidgetHost, resetDom } from "./bentoTestSupport";
import { VISUAL_POLISH_TEST_CONSTANTS } from "./constants";

/** 为指定元素挂载确定性视口矩形用于校验指针高光相对坐标计算。 */
function stubCardRect(element: HTMLElement): void {
  vi.spyOn(element, "getBoundingClientRect").mockReturnValue({
    x: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_LEFT,
    y: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_TOP,
    left: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_LEFT,
    top: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_TOP,
    right:
      VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_LEFT + VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_WIDTH,
    bottom:
      VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_TOP + VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_HEIGHT,
    width: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_WIDTH,
    height: VISUAL_POLISH_TEST_CONSTANTS.CARD_RECT_HEIGHT,
    toJSON: () => ({}),
  });
}

/** 触发一次指针移动并推进单帧动画时钟使镜面高光坐标刷新落地。 */
function movePointerAndFlush(target: HTMLElement): void {
  fireEvent.pointerMove(target, {
    clientX: VISUAL_POLISH_TEST_CONSTANTS.POINTER_CLIENT_X,
    clientY: VISUAL_POLISH_TEST_CONSTANTS.POINTER_CLIENT_Y,
  });
  act(() => {
    vi.advanceTimersByTime(VISUAL_POLISH_TEST_CONSTANTS.RAF_FLUSH_MS);
  });
}

/** 断言目标玻璃卡片当前未激活指针高光且坐标运行时变量已清空。 */
function expectSpecularCleared(surface: HTMLElement): void {
  expect(surface.getAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR)).toBeNull();
  expect(surface.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR)).toBe("");
  expect(surface.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_Y_VAR)).toBe("");
}

/** 清理假时钟、全局模拟函数、注入样式与文档根节点状态。 */
function cleanupOpticsTestEnv(): void {
  vi.useRealTimers();
  vi.restoreAllMocks();
  cleanup();
  resetDom();
  delete document.documentElement.dataset.reducedMotion;
  delete document.documentElement.dataset.reducedTransparency;
  document.head.innerHTML = "";
}

describe("GlassSurface pointer guards, explicit eyebrow attribute, and native stagger zeroing", () => {
  afterEach(() => {
    cleanupOpticsTestEnv();
  });

  it("clears specular highlight on pointerCancel after pointerMove activation", () => {
    vi.useFakeTimers();
    document.documentElement.dataset.reducedMotion = "false";
    document.documentElement.dataset.reducedTransparency = "false";

    render(
      <GlassSurface ariaLabel={VISUAL_POLISH_TEST_CONSTANTS.SURFACE_ARIA_LABEL}>
        <span>body</span>
      </GlassSurface>,
    );
    const surface = screen.getByLabelText(VISUAL_POLISH_TEST_CONSTANTS.SURFACE_ARIA_LABEL);
    stubCardRect(surface);

    movePointerAndFlush(surface);
    expect(surface.getAttribute(POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_ATTR)).toBe(
      POINTER_SPECULAR_CONSTANTS.POINTER_ACTIVE_VALUE,
    );
    expect(surface.style.getPropertyValue(POINTER_SPECULAR_CONSTANTS.PTR_X_VAR)).toBe(
      VISUAL_POLISH_TEST_CONSTANTS.EXPECTED_PTR_X,
    );

    fireEvent.pointerCancel(surface);
    expectSpecularCleared(surface);
  });

  it("suppresses cursor specular tracking during drag state, editing classes, and edit-mode ancestor", () => {
    vi.useFakeTimers();
    document.documentElement.dataset.reducedMotion = "false";
    document.documentElement.dataset.reducedTransparency = "false";

    const suppressedClasses = [
      POINTER_SPECULAR_CONSTANTS.DRAGGING_CLASS_NAME,
      POINTER_SPECULAR_CONSTANTS.EDITING_CLASS_NAME,
      POINTER_SPECULAR_CONSTANTS.EDITING_LOCKED_CLASS_NAME,
    ];
    for (const className of suppressedClasses) {
      const view = render(
        <GlassSurface
          ariaLabel={VISUAL_POLISH_TEST_CONSTANTS.SURFACE_ARIA_LABEL}
          className={className}
        >
          <span>body</span>
        </GlassSurface>,
      );
      const surface = screen.getByLabelText(VISUAL_POLISH_TEST_CONSTANTS.SURFACE_ARIA_LABEL);
      stubCardRect(surface);
      movePointerAndFlush(surface);
      expectSpecularCleared(surface);
      view.unmount();
    }

    render(
      <div data-edit-mode="true">
        <GlassSurface ariaLabel={VISUAL_POLISH_TEST_CONSTANTS.SURFACE_ARIA_LABEL}>
          <span>body</span>
        </GlassSurface>
      </div>,
    );
    const nestedSurface = screen.getByLabelText(VISUAL_POLISH_TEST_CONSTANTS.SURFACE_ARIA_LABEL);
    stubCardRect(nestedSurface);
    movePointerAndFlush(nestedSurface);
    expectSpecularCleared(nestedSurface);
  });

  it("exposes explicit data-widget-eyebrow attribute on standard widgets and omits it on full-bleed quick_note", () => {
    const snapshot = cloneFixtureSnapshot();
    const projectsWidget = snapshot.widgets.find((item) => item.id === "w-project-pods");
    const noteWidget = snapshot.widgets.find((item) => item.id === "w-quick-note");
    expect(projectsWidget).toBeDefined();
    expect(noteWidget).toBeDefined();
    if (projectsWidget === undefined || noteWidget === undefined) {
      return;
    }

    const projectsView = renderSingleWidgetHost(projectsWidget, snapshot);
    expect(
      projectsView.container.querySelectorAll(VISUAL_POLISH_TEST_CONSTANTS.WIDGET_EYEBROW_SELECTOR),
    ).toHaveLength(1);
    projectsView.unmount();

    const noteView = renderSingleWidgetHost(noteWidget, snapshot);
    expect(
      noteView.container.querySelectorAll(VISUAL_POLISH_TEST_CONSTANTS.WIDGET_EYEBROW_SELECTOR),
    ).toHaveLength(0);
    noteView.unmount();
  });

  it("zeroes enter stagger animation-delay under data-render-surface native per glassOptics.css", () => {
    const testDir = path.dirname(fileURLToPath(import.meta.url));
    const cssPath = path.resolve(testDir, VISUAL_POLISH_TEST_CONSTANTS.GLASS_OPTICS_CSS_REL_PATH);
    const glassOpticsCss = readFileSync(cssPath, "utf-8");
    const nativeBlockMatch = glassOpticsCss.match(
      VISUAL_POLISH_TEST_CONSTANTS.NATIVE_STAGGER_BLOCK_PATTERN,
    );
    expect(nativeBlockMatch).not.toBeNull();
    expect(nativeBlockMatch?.[0] ?? "").toContain(
      VISUAL_POLISH_TEST_CONSTANTS.NATIVE_STAGGER_ZERO_DECL,
    );
    expect(glassOpticsCss).toContain(VISUAL_POLISH_TEST_CONSTANTS.MOCK_STAGGER_DECL);

    const styleEl = document.createElement("style");
    styleEl.textContent = nativeBlockMatch?.[0] ?? "";
    document.head.appendChild(styleEl);

    const snapshot = cloneFixtureSnapshot();
    const baseWidget = snapshot.widgets[0];
    expect(baseWidget).toBeDefined();
    if (baseWidget === undefined) {
      return;
    }
    const targetWidget = {
      ...baseWidget,
      grid: VISUAL_POLISH_TEST_CONSTANTS.STAGGER_CAPPED_GRID,
    };
    document.documentElement.dataset.renderSurface = "native";
    const view = renderSingleWidgetHost(targetWidget, {
      ...snapshot,
      theme: { ...snapshot.theme, reducedMotion: false },
    });
    const card = view.container.querySelector<HTMLElement>(".sd-glass-card.sd-widget-enter");
    expect(card).not.toBeNull();
    if (card !== null) {
      expect(card.style.getPropertyValue("--sd-enter-delay")).toBe(
        VISUAL_POLISH_TEST_CONSTANTS.EXPECTED_DELAY_CAPPED,
      );
      expect(window.getComputedStyle(card).animationDelay).toBe(
        VISUAL_POLISH_TEST_CONSTANTS.EXPECTED_COMPUTED_DELAY_ZERO,
      );
    }
    view.unmount();
  });
});

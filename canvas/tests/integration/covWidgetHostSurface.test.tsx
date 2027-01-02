// 覆盖 WidgetHostSurface 完整液态玻璃表面层与 ZenPillCollapsedSurface 迷你胶囊折叠态测试。
import type { PluginRuntimeStatus, RustPluginSummary, WidgetInstance } from "@bridge/types";
import { resolveWidgetAppearance } from "@design-system/widgetAppearance";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { BaseWidgetTemplate, type WidgetActionContext } from "@widgets/core/BaseWidgetTemplate";
import type { WidgetHostProps } from "@widgets/core/WidgetHost";
import { WidgetHostSurface, ZenPillCollapsedSurface } from "@widgets/core/WidgetHostSurface";
import { WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import { createRef } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { CANVAS_CONSTANTS } from "../../src/constants";
import {
  makeTestGridConfig,
  makeTestPlugin,
  makeTestSchemaWidget,
  makeTestSignals,
  makeTestTheme,
} from "./covTestFixtures";

const WIDGET_ID = "surface-widget-1"; // 宿主表面测试小组件标识
const WIDGET_TITLE = "测试小组件"; // 宿主表面测试标题
const PLUGIN_ID = "surface-plugin-1"; // 宿主表面绑定插件标识
const DARK_THEME = makeTestTheme(); // 宿主测试用暗色系统主题

/** 用于验证 WidgetHostSurface 双击与微标图标钩子的最小模板子类。 */
class StubWidgetTemplate extends BaseWidgetTemplate {
  readonly templateId = "quick_note" as const;
  readonly onDoubleClickSpy = vi.fn<(ctx: WidgetActionContext) => void>();

  /** 渲染测试用主体节点。 */
  renderBody() {
    return <div data-menu-item-id="row-42">主体内容</div>;
  }

  /** 返回测试用语义微标图标。 */
  override renderEyebrowIcon() {
    return <span data-stub-icon="true">★</span>;
  }

  /** 转发主区域双击回调至测试探针。 */
  override handlePrimaryDoubleClick(context: WidgetActionContext): void {
    this.onDoubleClickSpy(context);
  }
}

/** 构造宿主表面测试用内置小组件实例。 */
function makeWidget(overrides?: {
  locked?: boolean;
  appearance?: WidgetInstance["appearance"];
}): WidgetInstance {
  return makeTestSchemaWidget({
    id: WIDGET_ID,
    title: WIDGET_TITLE,
    locked: overrides?.locked ?? false,
    appearance: overrides?.appearance ?? null,
    spec: {
      schemaVersion: 1,
      template: "quick_note",
      config: { placeholder: "note", monospace: false, copyable: true },
    },
  });
}

/** 构造宿主表面测试用绑定 Rust 插件摘要。 */
function makePlugin(status: PluginRuntimeStatus): RustPluginSummary {
  return makeTestPlugin(PLUGIN_ID, { status });
}

/** 构造最小小组件拖拽缩放手势句柄桩对象。 */
function makeTestGestures(isInteracting = false) {
  return {
    isResizing: false,
    isInteracting,
    dragOffset: null,
    resizeSize: null,
    handleCardPointerDown: vi.fn(),
    handleResizePointerDown: vi.fn(),
  };
}

/** 构造最小 WidgetHostProps 对象以渲染完整与折叠表面层。 */
function makeHostProps(
  overrides?: Partial<WidgetHostProps>,
  omitCollapse = false,
): WidgetHostProps {
  const widget = overrides?.widget ?? makeWidget();
  return {
    widget,
    allWidgets: [widget],
    grid: makeTestGridConfig(),
    gridContainerRef: createRef<HTMLElement>(),
    signals: makeTestSignals(),
    theme: DARK_THEME,
    registry: {
      resolve: () => undefined,
    } as unknown as WidgetHostProps["registry"],
    isEditing: false,
    isPending: false,
    onToggleLock: vi.fn(),
    ...(omitCollapse ? {} : { onToggleCollapse: vi.fn() }),
    onOpenStyleStudio: vi.fn(),
    onOpenPluginInspector: vi.fn(),
    onOpenContextMenu: vi.fn(),
    onInvokeAction: vi.fn().mockResolvedValue(undefined),
    onUpdateState: vi.fn().mockResolvedValue(undefined),
    onRefreshSignals: vi.fn().mockResolvedValue(undefined),
    onCommitPlacement: vi.fn(),
    onSnapPreviewChange: vi.fn(),
    onSyncHitRegions: vi.fn(),
    onSetDragging: vi.fn(),
    onNotifyToast: vi.fn(),
    ...overrides,
  };
}

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("WidgetHostSurface 迷你胶囊折叠态与完整液态玻璃表面层全分支测试", () => {
  it("ZenPillCollapsedSurface 覆盖模板/沙箱图标、全部插件状态徽标、锁定徽标、点击展开与右键菜单", () => {
    const template = new StubWidgetTemplate();
    const resolved = resolveWidgetAppearance({
      appearance: undefined,
      theme: DARK_THEME,
      templateDefaultTint: null,
      templateDefaultAccent: null,
      isDragging: false,
    });
    const hostProps = makeHostProps({ widget: makeWidget({ locked: true }) });

    const cases: readonly {
      plugin: RustPluginSummary | undefined;
      useTemplate: boolean;
      expectedBadge: string;
    }[] = [
      {
        plugin: makePlugin("pending_approval"),
        useTemplate: true,
        expectedBadge: WIDGET_CORE_CONSTANTS.ZEN_PILL_PLUGIN_PENDING_BADGE,
      },
      {
        plugin: makePlugin("running"),
        useTemplate: false,
        expectedBadge: WIDGET_CORE_CONSTANTS.ZEN_PILL_PLUGIN_RUNNING_BADGE,
      },
      {
        plugin: makePlugin("compile_error"),
        useTemplate: false,
        expectedBadge: WIDGET_CORE_CONSTANTS.ZEN_PILL_PLUGIN_ERROR_BADGE,
      },
      {
        plugin: makePlugin("runtime_error"),
        useTemplate: false,
        expectedBadge: WIDGET_CORE_CONSTANTS.ZEN_PILL_PLUGIN_ERROR_BADGE,
      },
      {
        plugin: makePlugin("stopped"),
        useTemplate: false,
        expectedBadge: WIDGET_CORE_CONSTANTS.ZEN_PILL_LOCKED_BADGE,
      },
    ];

    const zenGestures = makeTestGestures(false);

    const { rerender } = render(
      <ZenPillCollapsedSurface
        props={hostProps}
        template={template}
        boundPlugin={cases[0]?.plugin}
        resolvedAppearance={resolved}
        resolvedTheme={DARK_THEME}
        isBlurPreviewing={false}
        surfaceEnterStyle={{}}
        gestures={zenGestures}
        isDesktopHovered={false}
      />,
    );

    for (const item of cases) {
      rerender(
        <ZenPillCollapsedSurface
          props={hostProps}
          template={item.useTemplate ? template : undefined}
          boundPlugin={item.plugin}
          resolvedAppearance={resolved}
          resolvedTheme={DARK_THEME}
          isBlurPreviewing={false}
          surfaceEnterStyle={{}}
          gestures={zenGestures}
          isDesktopHovered={false}
        />,
      );
      expect(screen.getByText(item.expectedBadge)).toBeTruthy();
    }

    const unlockedProps = makeHostProps({
      widget: makeWidget({ locked: false }),
    });
    rerender(
      <ZenPillCollapsedSurface
        props={unlockedProps}
        template={undefined}
        boundPlugin={undefined}
        resolvedAppearance={resolved}
        resolvedTheme={DARK_THEME}
        isBlurPreviewing={false}
        surfaceEnterStyle={{}}
        gestures={zenGestures}
        isDesktopHovered={false}
      />,
    );
    expect(screen.getByText(WIDGET_CORE_CONSTANTS.ZEN_PILL_ACTIVE_BADGE)).toBeTruthy();

    const expandBtn = document.querySelector<HTMLButtonElement>(
      `[data-zen-pill-expand="${WIDGET_ID}"]`,
    );
    expect(expandBtn).not.toBeNull();
    if (expandBtn !== null) {
      fireEvent.click(expandBtn);
      fireEvent.contextMenu(expandBtn, { clientX: 120, clientY: 80 });
    }
    expect(unlockedProps.onToggleCollapse).toHaveBeenCalledWith(WIDGET_ID);
    expect(unlockedProps.onOpenContextMenu).toHaveBeenCalledWith(WIDGET_ID, {
      x: 120,
      y: 80,
    });
  });

  it("WidgetHostSurface 覆盖显式外观、双击顶标折叠、拖图浮标、双击透传、右键行项提取与编辑态按钮", () => {
    const template = new StubWidgetTemplate();
    const resolved = resolveWidgetAppearance({
      appearance: { preset: "warm_paper" },
      theme: DARK_THEME,
      templateDefaultTint: null,
      templateDefaultAccent: null,
      isDragging: false,
    });
    const hostProps = makeHostProps({
      isEditing: false,
      widget: makeWidget({ appearance: { preset: "warm_paper" } }),
    });
    const actionContext: WidgetActionContext = {
      widget: hostProps.widget,
      signals: makeTestSignals(),
      invokeAction: vi.fn().mockResolvedValue(undefined),
      updateState: vi.fn().mockResolvedValue(undefined),
      refreshSignals: vi.fn().mockResolvedValue(undefined),
    };
    const gestures = {
      isResizing: false,
      isInteracting: true,
      dragOffset: null,
      resizeSize: null,
      handleCardPointerDown: vi.fn(),
      handleResizePointerDown: vi.fn(),
    };
    const imageDrop = {
      isDropActive: true,
      handleDragEnter: vi.fn(),
      handleDragOver: vi.fn(),
      handleDragLeave: vi.fn(),
      handleDrop: vi.fn(),
    };

    const { rerender } = render(
      <WidgetHostSurface
        props={hostProps}
        template={template}
        boundPlugin={makePlugin("running")}
        actionContext={actionContext}
        presentation={{
          eyebrowLabel: WIDGET_TITLE,
          eyebrowIcon: template.renderEyebrowIcon(),
          eyebrowTrailing: null,
          bodyNode: template.renderBody(),
        }}
        resolvedAppearance={resolved}
        isBlurPreviewing={false}
        resolvedTheme={DARK_THEME}
        isFullBleed={false}
        surfaceEnterStyle={{}}
        gestures={gestures}
        layoutMotion={{
          motionKind: "none",
          isAnimating: false,
          isRelocating: false,
        }}
        imageDrop={imageDrop}
        flip={{ showBackFace: false, isFlipping: true, flipStage: "out" }}
        isDesktopHovered={false}
        sandboxPointer={null}
        onPointerTilt={vi.fn()}
        motionRef={createRef<HTMLDivElement>()}
        contentRef={createRef<HTMLDivElement>()}
      />,
    );

    expect(screen.getByText(WIDGET_CORE_CONSTANTS.DROP_IMAGE_HINT_TEXT)).toBeTruthy();
    const eyebrowEl = document.querySelector<HTMLElement>('[data-widget-eyebrow="true"]');
    expect(eyebrowEl).not.toBeNull();
    if (eyebrowEl !== null) {
      fireEvent.doubleClick(eyebrowEl);
    }
    expect(hostProps.onToggleCollapse).toHaveBeenCalledWith(WIDGET_ID);

    const rowEl = document.querySelector<HTMLElement>('[data-menu-item-id="row-42"]');
    expect(rowEl).not.toBeNull();
    if (rowEl !== null) {
      fireEvent.contextMenu(rowEl, { clientX: 210, clientY: 140 });
      fireEvent.doubleClick(rowEl);
    }
    expect(hostProps.onOpenContextMenu).toHaveBeenCalledWith(WIDGET_ID, {
      x: 210,
      y: 140,
      targetItemId: "row-42",
    });
    expect(template.onDoubleClickSpy).toHaveBeenCalledTimes(1);

    const editProps = makeHostProps({ isEditing: true }, true);
    rerender(
      <WidgetHostSurface
        props={editProps}
        template={template}
        boundPlugin={makePlugin("running")}
        actionContext={actionContext}
        presentation={{
          eyebrowLabel: WIDGET_TITLE,
          eyebrowIcon: null,
          eyebrowTrailing: null,
          bodyNode: <div>编辑态</div>,
        }}
        resolvedAppearance={resolveWidgetAppearance({
          appearance: undefined,
          theme: DARK_THEME,
          templateDefaultTint: null,
          templateDefaultAccent: null,
          isDragging: false,
        })}
        isBlurPreviewing={false}
        resolvedTheme={DARK_THEME}
        isFullBleed={true}
        surfaceEnterStyle={{}}
        gestures={{ ...gestures, isInteracting: false }}
        layoutMotion={{
          motionKind: "reflow",
          isAnimating: true,
          isRelocating: true,
        }}
        imageDrop={{ ...imageDrop, isDropActive: false }}
        flip={{ showBackFace: true, isFlipping: false, flipStage: "back" }}
        isDesktopHovered={true}
        sandboxPointer={null}
        onPointerTilt={vi.fn()}
        motionRef={createRef<HTMLDivElement>()}
        contentRef={createRef<HTMLDivElement>()}
      />,
    );

    fireEvent.click(
      screen.getByRole("button", {
        name: CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_LOCK,
      }),
    );
    expect(editProps.onToggleLock).toHaveBeenCalledWith(WIDGET_ID);
    fireEvent.click(
      screen.getByRole("button", {
        name: `${WIDGET_CORE_CONSTANTS.STYLE_BUTTON_ARIA_PREFIX}${WIDGET_TITLE}`,
      }),
    );
    expect(editProps.onOpenStyleStudio).toHaveBeenCalledWith(WIDGET_ID);
    fireEvent.click(
      screen.getByRole("button", {
        name: `${WIDGET_CORE_CONSTANTS.PLUGIN_SETTINGS_BUTTON_ARIA_PREFIX}${WIDGET_TITLE}`,
      }),
    );
    expect(editProps.onOpenPluginInspector).toHaveBeenCalledWith(WIDGET_ID);
  });
});

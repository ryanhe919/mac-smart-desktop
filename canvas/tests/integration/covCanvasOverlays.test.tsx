// 覆盖 CanvasOverlays 的 HUD 背板、桌面审校/错误浮标与右键上下文菜单全分支测试。
import type { StateSnapshot } from "@bridge/types";
import { CONTEXT_MENU_CONSTANTS, CONTEXT_MENU_SIZE_LABELS } from "@features/context-menu/constants";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import type { DesktopStateHandle } from "@store/useDesktopState";
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import {
  ActiveWidgetContextMenu,
  DesktopPlannerStatusOverlay,
  HudBackdropOverlay,
} from "../../src/CanvasOverlays";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { makeTestPlannerStatus, makeTestPlugin, makeTestSandboxWidget } from "./covTestFixtures";

/** 深拷贝桌面快照夹具。 */
function cloneSnapshot(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture as StateSnapshot);
}

/** 构造桌面状态句柄最小测试桩以覆盖审校状态浮标分支。 */
function makeMinimalDesktopState(overrides?: Partial<DesktopStateHandle>): DesktopStateHandle {
  return {
    snapshot: null,
    isAssistantBusy: false,
    liveToolProgress: null,
    liveThinkingMessage: null,
    assistantErrorMessage: null,
    assistantMessages: [],
    enterHUD: vi.fn().mockResolvedValue(undefined),
    ...overrides,
  } as unknown as DesktopStateHandle;
}

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe("CanvasOverlays HUD 背板、桌面错误浮标与右键上下文菜单全分支测试", () => {
  it("HudBackdropOverlay 覆盖隐藏、点击关闭与对称淡出退场动画", () => {
    vi.useFakeTimers();
    const onDismiss = vi.fn();
    const onSync = vi.fn();

    const { container, rerender } = render(
      <HudBackdropOverlay
        isHudMode={false}
        reducedMotion={false}
        onDismissHUD={onDismiss}
        onSyncHitRegions={onSync}
      />,
    );
    expect(container.firstChild).toBeNull();

    rerender(
      <HudBackdropOverlay
        isHudMode={true}
        reducedMotion={false}
        onDismissHUD={onDismiss}
        onSyncHitRegions={onSync}
      />,
    );
    fireEvent.click(
      screen.getByRole("button", {
        name: CANVAS_CONSTANTS.HUD_BACKDROP_ARIA_LABEL,
      }),
    );
    expect(onDismiss).toHaveBeenCalledTimes(1);

    rerender(
      <HudBackdropOverlay
        isHudMode={false}
        reducedMotion={false}
        onDismissHUD={onDismiss}
        onSyncHitRegions={onSync}
      />,
    );
    expect(
      document.querySelector(
        `[data-overlay-exiting="${LAYOUT_CONSTANTS.OVERLAY_EXIT_KIND_HUD_BACKDROP}"]`,
      ),
    ).not.toBeNull();

    act(() => {
      vi.advanceTimersByTime(LAYOUT_CONSTANTS.OVERLAY_EXIT_HUD_MS + 20);
    });
    expect(container.firstChild).toBeNull();
  });

  it("DesktopPlannerStatusOverlay 覆盖非激活、助手错误、提示词错误、Rust 工具链引导与状态胶囊", () => {
    const onDismiss = vi.fn();
    const idlePlanner = makeTestPlannerStatus();

    const { container, rerender } = render(
      <DesktopPlannerStatusOverlay
        isActive={false}
        plannerStatus={idlePlanner}
        isSubmittingPrompt={false}
        promptErrorMessage="不应显示"
        state={makeMinimalDesktopState()}
        onDismissError={onDismiss}
      />,
    );
    expect(container.firstChild).toBeNull();

    rerender(
      <DesktopPlannerStatusOverlay
        isActive={true}
        plannerStatus={idlePlanner}
        isSubmittingPrompt={false}
        promptErrorMessage="次级错误"
        state={makeMinimalDesktopState({
          assistantErrorMessage: "助手优先错误",
        })}
        onDismissError={onDismiss}
      />,
    );
    expect(screen.getByRole("alert").textContent).toContain("助手优先错误");
    fireEvent.click(
      screen.getByRole("button", {
        name: CANVAS_CONSTANTS.DESKTOP_ERROR_DISMISS_ARIA,
      }),
    );
    expect(onDismiss).toHaveBeenCalledTimes(1);

    rerender(
      <DesktopPlannerStatusOverlay
        isActive={true}
        plannerStatus={idlePlanner}
        isSubmittingPrompt={false}
        promptErrorMessage="规划提交失败"
        state={makeMinimalDesktopState()}
        onDismissError={onDismiss}
      />,
    );
    expect(screen.getByRole("alert").textContent).toContain("规划提交失败");

    rerender(
      <DesktopPlannerStatusOverlay
        isActive={true}
        plannerStatus={makeTestPlannerStatus({
          state: "error",
          errorCode: PROMPT_BAR_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE,
          message: "rustc not found",
        })}
        isSubmittingPrompt={false}
        promptErrorMessage={null}
        state={makeMinimalDesktopState()}
        onDismissError={onDismiss}
      />,
    );
    expect(screen.getByRole("alert").textContent).toContain(
      PROMPT_BAR_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE,
    );

    rerender(
      <DesktopPlannerStatusOverlay
        isActive={true}
        plannerStatus={makeTestPlannerStatus({
          state: "error",
          errorCode: PROMPT_BAR_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE,
          message: "请通过 rustup 安装工具链",
        })}
        isSubmittingPrompt={false}
        promptErrorMessage={null}
        state={makeMinimalDesktopState()}
        onDismissError={onDismiss}
      />,
    );
    expect(screen.getByRole("alert").textContent).toContain("请通过 rustup 安装工具链");

    rerender(
      <DesktopPlannerStatusOverlay
        isActive={true}
        plannerStatus={makeTestPlannerStatus({ state: "error" })}
        isSubmittingPrompt={false}
        promptErrorMessage={null}
        state={makeMinimalDesktopState()}
        onDismissError={onDismiss}
      />,
    );
    expect(screen.getByRole("alert").textContent).toContain(
      PROMPT_BAR_CONSTANTS.STATUS_ERROR_FALLBACK,
    );

    rerender(
      <DesktopPlannerStatusOverlay
        isActive={true}
        plannerStatus={makeTestPlannerStatus({ state: "thinking" })}
        isSubmittingPrompt={true}
        promptErrorMessage={null}
        state={makeMinimalDesktopState()}
        onDismissError={onDismiss}
      />,
    );
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("ActiveWidgetContextMenu 覆盖空态、全部菜单项转发、业务动作、沙箱兜底与同尺寸幂等拦截", () => {
    const snapshot = cloneSnapshot();
    const firstWidget = snapshot.widgets[0];
    expect(firstWidget).toBeDefined();
    if (firstWidget === undefined) {
      return;
    }
    firstWidget.pluginId = "bound-plugin-1";
    const sandboxWidget = makeTestSandboxWidget("w-sandbox-menu", "沙箱菜单测试");
    snapshot.widgets.push(sandboxWidget);
    snapshot.plugins = [makeTestPlugin("bound-plugin-1", { name: "绑定插件" })];

    const onSetEditMode = vi.fn();
    const onToggleLock = vi.fn();
    const onToggleCollapse = vi.fn();
    const onCommitPlacement = vi.fn();
    const onOpenStyleStudio = vi.fn();
    const onOpenPluginInspector = vi.fn();
    const onTweakPrompt = vi.fn();
    const onExportWidget = vi.fn();
    const onArchiveWidget = vi.fn();
    const onOpenDrawer = vi.fn();
    const onInvokeAction = vi.fn().mockResolvedValue(undefined);

    const baseProps = {
      snapshot,
      isEditMode: false,
      collapsedWidgetIds: new Set<string>(),
      onSetEditMode,
      onToggleLock,
      onToggleCollapse,
      onCommitPlacement,
      onOpenStyleStudio,
      onOpenPluginInspector,
      onTweakPrompt,
      onExportWidget,
      onArchiveWidget,
      onOpenDrawer,
      onInvokeAction,
      onUpdateState: vi.fn().mockResolvedValue(undefined),
      onRefreshSignals: vi.fn().mockResolvedValue(undefined),
      onSyncHitRegions: vi.fn(),
      onClose: vi.fn(),
    };

    const { rerender } = render(<ActiveWidgetContextMenu {...baseProps} menuState={null} />);
    expect(screen.queryByRole("menu")).toBeNull();

    rerender(
      <ActiveWidgetContextMenu
        {...baseProps}
        menuState={{
          widgetId: firstWidget.id,
          anchor: { x: 100, y: 100, targetItemId: "item-1" },
        }}
      />,
    );
    expect(screen.getByRole("menu")).toBeTruthy();

    fireEvent.click(
      screen.getByRole("menuitem", {
        name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL,
      }),
    );
    expect(onSetEditMode).toHaveBeenCalledWith(true);

    const lockLabel = firstWidget.locked
      ? CONTEXT_MENU_CONSTANTS.UNLOCK_POSITION_LABEL
      : CONTEXT_MENU_CONSTANTS.LOCK_POSITION_LABEL;
    fireEvent.click(screen.getByRole("menuitem", { name: lockLabel }));
    expect(onToggleLock).toHaveBeenCalledWith(firstWidget.id);

    fireEvent.click(
      screen.getByRole("menuitem", {
        name: CONTEXT_MENU_CONSTANTS.APPEARANCE_STUDIO_LABEL,
      }),
    );
    expect(onOpenStyleStudio).toHaveBeenCalledWith(firstWidget.id);

    fireEvent.click(
      screen.getByRole("menuitem", {
        name: CONTEXT_MENU_CONSTANTS.PLUGIN_INSPECTOR_LABEL,
      }),
    );
    expect(onOpenPluginInspector).toHaveBeenCalledWith(firstWidget.id);

    fireEvent.click(
      screen.getByRole("menuitem", {
        name: CONTEXT_MENU_CONSTANTS.TWEAK_PROMPT_LABEL,
      }),
    );
    expect(onTweakPrompt).toHaveBeenCalledWith(firstWidget.id);

    fireEvent.click(
      screen.getByRole("menuitem", {
        name: CONTEXT_MENU_CONSTANTS.COLLAPSE_PILL_LABEL,
      }),
    );
    expect(onToggleCollapse).toHaveBeenCalledWith(firstWidget.id);

    fireEvent.click(
      screen.getByRole("menuitem", {
        name: CONTEXT_MENU_CONSTANTS.EXPORT_WIDGET_LABEL,
      }),
    );
    expect(onExportWidget).toHaveBeenCalledWith(firstWidget.id);

    fireEvent.click(
      screen.getByRole("menuitem", {
        name: CONTEXT_MENU_CONSTANTS.ARCHIVE_LABEL,
      }),
    );
    expect(onArchiveWidget).toHaveBeenCalledWith(firstWidget.id);

    const drawerItem = screen.queryByRole("menuitem", {
      name: new RegExp(CONTEXT_MENU_CONSTANTS.VIEW_DRAWER_LABEL_PREFIX),
    });
    if (drawerItem !== null) {
      fireEvent.click(drawerItem);
      expect(onOpenDrawer).toHaveBeenCalledTimes(1);
    }

    const extraActionItem = screen.queryByRole("menuitem", {
      name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR,
    });
    if (extraActionItem !== null) {
      fireEvent.click(extraActionItem);
      expect(onInvokeAction).toHaveBeenCalledTimes(1);
    }

    const activeSize = firstWidget.sizeHint;
    const sameSizeBtn = screen.getByRole("menuitemradio", {
      name: CONTEXT_MENU_SIZE_LABELS[activeSize],
    });
    fireEvent.click(sameSizeBtn);
    expect(onCommitPlacement).not.toHaveBeenCalled();

    const diffSize = activeSize === "S" ? "M" : "S";
    const diffSizeBtn = screen.getByRole("menuitemradio", {
      name: CONTEXT_MENU_SIZE_LABELS[diffSize],
    });
    fireEvent.click(diffSizeBtn);
    expect(onCommitPlacement).toHaveBeenCalledTimes(1);

    const briefWidget = snapshot.widgets.find(
      (item) => item.renderMode === "schema" && item.spec.template === "context_brief",
    );
    if (briefWidget !== undefined) {
      rerender(
        <ActiveWidgetContextMenu
          {...baseProps}
          menuState={{ widgetId: briefWidget.id, anchor: { x: 90, y: 90 } }}
        />,
      );
      const refreshItem = screen.queryByRole("menuitem", {
        name: SCHEMA_WIDGET_CONSTANTS.MENU_REFRESH_BRIEF,
      });
      if (refreshItem !== null) {
        fireEvent.click(refreshItem);
        expect(baseProps.onRefreshSignals).toHaveBeenCalledTimes(1);
      }
    }

    rerender(
      <ActiveWidgetContextMenu
        {...baseProps}
        menuState={{ widgetId: sandboxWidget.id, anchor: { x: 80, y: 80 } }}
      />,
    );
    expect(screen.getByRole("menu")).toBeTruthy();
  });
});

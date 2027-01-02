// 覆盖 WidgetEditControls 编辑态锁定脉冲、调色盘、插件设置与缩放手柄全分支测试。
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { WidgetEditControls } from "@widgets/core/WidgetEditControls";
import { WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { CANVAS_CONSTANTS } from "../../src/constants";

const WIDGET_TITLE = "测试小组件"; // 编辑控件测试用小组件标题

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("WidgetEditControls 锁脉冲相位、调色盘、插件设置与缩放手柄分支测试", () => {
  it("非编辑态返回 null，编辑态覆盖锁定切换双相位脉冲、禁用态与可选控件显隐", () => {
    const onToggleLock = vi.fn();
    const onOpenStyle = vi.fn();
    const onOpenPlugin = vi.fn();
    const onResizeDown = vi.fn();
    const parentPointerDown = vi.fn();

    const { rerender } = render(
      <div onPointerDown={parentPointerDown}>
        <WidgetEditControls
          title={WIDGET_TITLE}
          locked={false}
          isEditing={false}
          isPending={false}
          isResizing={false}
          onToggleLock={onToggleLock}
          onResizePointerDown={onResizeDown}
        />
      </div>,
    );
    expect(screen.queryByRole("button")).toBeNull();

    rerender(
      <div onPointerDown={parentPointerDown}>
        <WidgetEditControls
          title={WIDGET_TITLE}
          locked={false}
          isEditing={true}
          isPending={false}
          isResizing={true}
          onToggleLock={onToggleLock}
          onOpenStyleStudio={onOpenStyle}
          onOpenPluginInspector={onOpenPlugin}
          onResizePointerDown={onResizeDown}
        />
      </div>,
    );

    const lockBtn = screen.getByRole("button", {
      name: CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_LOCK,
    });
    fireEvent.pointerDown(lockBtn);
    fireEvent.click(lockBtn);
    expect(onToggleLock).toHaveBeenCalledTimes(1);
    expect(parentPointerDown).not.toHaveBeenCalled();

    const styleBtn = screen.getByRole("button", {
      name: `${WIDGET_CORE_CONSTANTS.STYLE_BUTTON_ARIA_PREFIX}${WIDGET_TITLE}`,
    });
    fireEvent.pointerDown(styleBtn);
    fireEvent.click(styleBtn);
    expect(onOpenStyle).toHaveBeenCalledTimes(1);

    const pluginBtn = screen.getByRole("button", {
      name: `${WIDGET_CORE_CONSTANTS.PLUGIN_SETTINGS_BUTTON_ARIA_PREFIX}${WIDGET_TITLE}`,
    });
    fireEvent.pointerDown(pluginBtn);
    fireEvent.click(pluginBtn);
    expect(onOpenPlugin).toHaveBeenCalledTimes(1);

    const resizeBtn = screen.getByRole("button", {
      name: `${WIDGET_CORE_CONSTANTS.RESIZE_HANDLE_ARIA_PREFIX}${WIDGET_TITLE}`,
    });
    expect(resizeBtn.className).toContain("sd-edit-resize-handle--active");
    fireEvent.pointerDown(resizeBtn);
    expect(onResizeDown).toHaveBeenCalledTimes(1);

    rerender(
      <div onPointerDown={parentPointerDown}>
        <WidgetEditControls
          title={WIDGET_TITLE}
          locked={true}
          isEditing={true}
          isPending={true}
          isResizing={false}
          onToggleLock={onToggleLock}
          onResizePointerDown={onResizeDown}
        />
      </div>,
    );
    const unlockBtn = screen.getByRole("button", {
      name: CANVAS_CONSTANTS.TOGGLE_LOCK_ARIA_UNLOCK,
    }) as HTMLButtonElement;
    expect(unlockBtn.disabled).toBe(true);
    expect(document.querySelector('[data-lock-pulse="1"]')?.className).toContain(
      "sd-edit-lock-badge--pulse",
    );
    expect(
      screen.queryByRole("button", {
        name: `${WIDGET_CORE_CONSTANTS.RESIZE_HANDLE_ARIA_PREFIX}${WIDGET_TITLE}`,
      }),
    ).toBeNull();

    rerender(
      <div onPointerDown={parentPointerDown}>
        <WidgetEditControls
          title={WIDGET_TITLE}
          locked={false}
          isEditing={true}
          isPending={false}
          isResizing={false}
          onToggleLock={onToggleLock}
          onResizePointerDown={onResizeDown}
        />
      </div>,
    );
    expect(document.querySelector('[data-lock-pulse="2"]')?.className).toContain(
      "sd-edit-lock-badge--pulse-alt",
    );
  });
});

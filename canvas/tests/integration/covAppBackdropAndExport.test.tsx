// 覆盖 App 根组件异常降级、拖图换背景、批量撤销与 Mock 预设导出提示闭环测试。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { STYLE_STUDIO_CONSTANTS } from "@features/style-studio/constants";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import { afterEach, describe, expect, it, vi } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";

/** 构造支持定制单个 RPC 方法返回值的测试桥接客户端。 */
function createCustomBridge(
  mode: "mock" | "native",
  overrides: Partial<{
    [M in BridgeMethodName]: (
      params: BridgeMethodMap[M]["params"],
    ) => Promise<BridgeMethodMap[M]["result"]>;
  }>,
): { client: BridgeClient; calls: Array<{ method: BridgeMethodName; params: unknown }> } {
  const inner = createMockBridge();
  const calls: Array<{ method: BridgeMethodName; params: unknown }> = [];
  const client: BridgeClient = {
    mode,
    request: <M extends BridgeMethodName>(method: M, params: BridgeMethodMap[M]["params"]) => {
      calls.push({ method, params });
      const custom = overrides[method];
      if (custom !== undefined) {
        return custom(params);
      }
      return inner.request(method, params);
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return { client, calls };
}

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("App 异常降级、拖图换背景、批量换装撤销与预设导出闭环测试", () => {
  it("canvas.ready 失败时展示错误占位胶囊，不崩溃", async () => {
    const { client } = createCustomBridge("native", {
      [BRIDGE_METHODS.CANVAS_READY]: async () => {
        throw new Error("桥接初始化失败");
      },
    });
    render(<App bridgeClient={client} />);
    await waitFor(() => {
      expect(screen.getByText("桥接初始化失败")).toBeTruthy();
    });
  });

  it("覆盖拖入图片打开背景页签（含取消不打开）、批量换装撤销 Toast 与 Mock 导出预设 Toast", async () => {
    const { client, calls } = createCustomBridge("mock", {
      [BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET]: vi
        .fn()
        .mockResolvedValueOnce({
          assetRef: "dropped-bg",
          dominantColor: "#112233",
          avgLuminance: 0.2,
          p90Luminance: 0.4,
          cancelled: false,
        })
        .mockResolvedValueOnce({
          cancelled: true,
        }),
    });

    render(<App bridgeClient={client} />);
    await waitFor(() => {
      expect(document.querySelectorAll("[data-widget-id]").length).toBeGreaterThan(0);
    });

    const firstCard = document.querySelector<HTMLElement>("[data-widget-id]");
    const surface = firstCard?.querySelector<HTMLElement>(".sd-glass-card") ?? null;
    expect(firstCard).not.toBeNull();
    expect(surface).not.toBeNull();

    const pngFile = new File(["png"], "bg.png", { type: "image/png" });
    if (surface !== null) {
      fireEvent.drop(surface, {
        dataTransfer: { types: ["Files"], files: [pngFile], dropEffect: "copy" },
      });
    }
    await waitFor(() => {
      expect(
        screen.getByRole("dialog", { name: STYLE_STUDIO_CONSTANTS.PANEL_ARIA_LABEL }),
      ).toBeTruthy();
    });
    expect(screen.getByText(WIDGET_CORE_CONSTANTS.DROP_IMAGE_APPLIED_TOAST)).toBeTruthy();

    fireEvent.click(screen.getByRole("button", { name: STYLE_STUDIO_CONSTANTS.APPLY_ALL_LABEL }));
    await waitFor(() => {
      expect(
        screen.getByRole("button", { name: STYLE_STUDIO_CONSTANTS.UNDO_BUTTON_LABEL }),
      ).toBeTruthy();
    });
    fireEvent.click(screen.getByRole("button", { name: STYLE_STUDIO_CONSTANTS.UNDO_BUTTON_LABEL }));
    await waitFor(() => {
      expect(screen.getByText(STYLE_STUDIO_CONSTANTS.UNDO_RESTORED_TOAST)).toBeTruthy();
    });

    fireEvent.click(screen.getByRole("button", { name: STYLE_STUDIO_CONSTANTS.DONE_BUTTON_LABEL }));
    if (surface !== null) {
      fireEvent.drop(surface, {
        dataTransfer: { types: ["Files"], files: [pngFile], dropEffect: "copy" },
      });
    }
    await waitFor(() => {
      const pickCalls = calls.filter((c) => c.method === BRIDGE_METHODS.WIDGET_PICK_BACKDROP_ASSET);
      expect(pickCalls).toHaveLength(2);
    });

    if (surface !== null) {
      fireEvent.contextMenu(surface, { clientX: 120, clientY: 120 });
    }
    await waitFor(() => {
      expect(screen.getByRole("menu")).toBeTruthy();
    });
    fireEvent.click(
      screen.getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EXPORT_WIDGET_LABEL }),
    );
    await waitFor(() => {
      expect(screen.getByText(CANVAS_CONSTANTS.PRESET_EXPORT_OPENED_TOAST)).toBeTruthy();
    });
  });
});

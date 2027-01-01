// 验证小组件右键菜单「导出此小组件…」关闭菜单、发起 preset.exportWidgets、展示 Mock 轻提示与渲染 RPC 失败提示。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  BridgeRpcError,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { cloneFixtureSnapshot, resetDom } from "./bentoTestSupport";
import { PRESET_EXPORT_INTEGRATION_CONSTANTS as C } from "./presetExportConstants";

/** 记录测试期间捕获到的 Bridge RPC 方法名与参数对象。 */
interface RecordedRpcCall {
  method: BridgeMethodName;
  params: unknown;
}

/** 创建可指定桥接模式、记录全部 RPC 并可选注入 preset.exportWidgets 失败的测试客户端。 */
function createPresetTestBridge(options: {
  mode: "mock" | "native";
  failExportMessage?: string;
}): { client: BridgeClient; calls: RecordedRpcCall[] } {
  const snapshot = cloneFixtureSnapshot();
  snapshot.theme.reducedMotion = true;
  const inner = createMockBridge(snapshot);
  const calls: RecordedRpcCall[] = [];
  const request: BridgeClient["request"] = <M extends BridgeMethodName>(
    method: M,
    params: BridgeMethodMap[M]["params"],
  ) => {
    calls.push({ method, params });
    if (
      method === BRIDGE_METHODS.PRESET_EXPORT_WIDGETS &&
      options.failExportMessage !== undefined
    ) {
      return Promise.reject(
        new BridgeRpcError("PRESET_INVALID_ARCHIVE", options.failExportMessage),
      );
    }
    return inner.request(method, params);
  };
  const client: BridgeClient = {
    mode: options.mode,
    ...(options.mode === "mock" && inner.mockControls !== undefined
      ? { mockControls: inner.mockControls }
      : {}),
    request,
    subscribe: inner.subscribe,
    exportWidgetsPreset: (params = {}) => request(BRIDGE_METHODS.PRESET_EXPORT_WIDGETS, params),
    dispose: inner.dispose,
  };
  return { client, calls };
}

/** 对目标小组件卡片右键展开上下文菜单并返回菜单容器元素。 */
async function openTargetWidgetMenu(): Promise<HTMLElement> {
  const card = await screen.findByLabelText(C.TARGET_WIDGET_ARIA);
  fireEvent.contextMenu(card, {
    clientX: C.CONTEXT_ANCHOR_X,
    clientY: C.CONTEXT_ANCHOR_Y,
  });
  return screen.findByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });
}

describe("WidgetContextMenu preset single-widget export flow", () => {
  afterEach(() => {
    cleanup();
    resetDom();
  });

  it("displays export item, closes menu, dispatches preset.exportWidgets with widgetId, and shows mock toast", async () => {
    const { client, calls } = createPresetTestBridge({ mode: "mock" });
    try {
      render(<App bridgeClient={client} />);
      const menu = await openTargetWidgetMenu();
      const exportItem = within(menu).getByRole("menuitem", {
        name: CONTEXT_MENU_CONSTANTS.EXPORT_WIDGET_LABEL,
      });
      expect(exportItem).toBeTruthy();

      fireEvent.click(exportItem);

      await waitFor(() => {
        expect(
          screen.queryByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL }),
        ).toBeNull();
      });
      await waitFor(() => {
        const exportCalls = calls.filter(
          (entry) => entry.method === BRIDGE_METHODS.PRESET_EXPORT_WIDGETS,
        );
        expect(exportCalls).toHaveLength(1);
        expect(exportCalls[0]?.params).toEqual({ widgetIds: [C.TARGET_WIDGET_ID] });
      });
      expect(await screen.findByText(CANVAS_CONSTANTS.PRESET_EXPORT_OPENED_TOAST)).toBeTruthy();
    } finally {
      client.dispose();
    }
  });

  it("dispatches preset.exportWidgets in native mode without mock toast and renders error alert on RPC failure", async () => {
    const { client, calls } = createPresetTestBridge({
      mode: "native",
      failExportMessage: C.MOCK_RPC_FAILURE_MESSAGE,
    });
    try {
      render(<App bridgeClient={client} />);
      const menu = await openTargetWidgetMenu();
      const exportItem = within(menu).getByRole("menuitem", {
        name: CONTEXT_MENU_CONSTANTS.EXPORT_WIDGET_LABEL,
      });

      fireEvent.click(exportItem);

      await waitFor(() => {
        expect(
          screen.queryByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL }),
        ).toBeNull();
      });
      const alert = await screen.findByRole("alert");
      expect(alert.textContent).toContain(C.MOCK_RPC_FAILURE_MESSAGE);
      expect(screen.queryByText(CANVAS_CONSTANTS.PRESET_EXPORT_OPENED_TOAST)).toBeNull();
      const exportCalls = calls.filter(
        (entry) => entry.method === BRIDGE_METHODS.PRESET_EXPORT_WIDGETS,
      );
      expect(exportCalls).toHaveLength(1);
      expect(exportCalls[0]?.params).toEqual({ widgetIds: [C.TARGET_WIDGET_ID] });
    } finally {
      client.dispose();
    }
  });
});

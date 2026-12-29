// 验证 ContextBriefWidget 禁用芯片防串项与防冒泡以及 InboxDockWidget config.kinds 过滤对齐。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { SCHEMA_WIDGET_CONSTANTS } from "@widgets/schema/constants";
import { afterEach, describe, expect, it } from "vitest";
import { App } from "../../src/App";
import { CANVAS_CONSTANTS } from "../../src/constants";
import { cloneFixtureSnapshot, resetDom } from "./bentoTestSupport";
import { BRIDGE_INTEGRATION_CONSTANTS, CONTEXT_TARGETING_TEST_CONSTANTS as C } from "./constants";

/** 记录测试期间经原生 Bridge 发出的 RPC 调用方法名与参数。 */
interface RecordedCall {
  method: BridgeMethodName;
  params: unknown;
}

/** 创建可注入定制快照并记录全部 RPC 调用的原生模式测试桥接客户端。 */
function createGuardBridge(initialSnapshot: StateSnapshot): {
  client: BridgeClient;
  calls: RecordedCall[];
} {
  const inner = createMockBridge(initialSnapshot);
  const calls: RecordedCall[] = [];
  const client: BridgeClient = {
    mode: "native",
    request: <M extends BridgeMethodName>(method: M, params: BridgeMethodMap[M]["params"]) => {
      calls.push({ method, params });
      return inner.request(method, params);
    },
    subscribe: inner.subscribe,
    dispose: inner.dispose,
  };
  return { client, calls };
}

/** 对目标 DOM 节点派发右键上下文菜单事件并返回展开后的菜单容器节点。 */
async function openContextMenuOn(target: Element): Promise<HTMLElement> {
  fireEvent.contextMenu(target, {
    clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
    clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
  });
  return screen.findByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });
}

/** 构造首项关联项目、次项无项目且无文件路径的上下文简报测试快照。 */
function makeMixedWorkstreamSnapshot(): StateSnapshot {
  const snapshot = cloneFixtureSnapshot();
  const primaryStream = snapshot.signals["context.brief"].workstreams[0];
  if (primaryStream === undefined) {
    throw new Error("Expected primary workstream in fixture snapshot");
  }
  snapshot.signals["context.brief"].workstreams = [
    primaryStream,
    {
      title: C.DISABLED_WORKSTREAM_TITLE,
      detail: C.DISABLED_WORKSTREAM_DETAIL,
      projectId: null,
      filePath: null,
    },
  ];
  return snapshot;
}

/** 构造首项为截图、次项为下载并将 InboxDockWidget config.kinds 限定为 download 的快照。 */
function makeDownloadOnlyInboxSnapshot(removeDownloads: boolean): StateSnapshot {
  const snapshot = cloneFixtureSnapshot();
  for (const widget of snapshot.widgets) {
    if (widget.renderMode === "schema" && widget.spec.template === "inbox_dock") {
      widget.spec.config.kinds = [...C.INBOX_DOWNLOAD_ONLY_KINDS];
    }
  }
  if (removeDownloads) {
    snapshot.signals["inbox.recent"].items = snapshot.signals["inbox.recent"].items.filter(
      (item) => item.kind !== "download",
    );
  }
  return snapshot;
}

/** 断言至今尚未经 Bridge 发出任何 action.invoke 调用。 */
function expectNoActionInvoked(calls: readonly RecordedCall[]): void {
  const actionCalls = calls.filter((entry) => entry.method === BRIDGE_METHODS.ACTION_INVOKE);
  expect(actionCalls).toHaveLength(0);
}

/** 断言最近一次 action.invoke 调用严格命中收件浮岛的目标文件安全动作。 */
async function expectLatestInboxAction(
  calls: readonly RecordedCall[],
  expectedAction: Record<string, unknown>,
  expectedCount: number,
): Promise<void> {
  await waitFor(() => {
    const actionCalls = calls.filter((entry) => entry.method === BRIDGE_METHODS.ACTION_INVOKE);
    expect(actionCalls).toHaveLength(expectedCount);
    expect(actionCalls[actionCalls.length - 1]?.params).toEqual({
      widgetId: C.INBOX_WIDGET_ID,
      action: expectedAction,
    });
  });
}

describe("ContextBriefWidget disabled chip guards and InboxDockWidget kinds alignment", () => {
  afterEach(() => {
    cleanup();
    resetDom();
  });

  it("marks unactionable ContextBriefWidget chip aria-disabled without native disabled, isolates context menu, and blocks clicks", async () => {
    const { client, calls } = createGuardBridge(makeMixedWorkstreamSnapshot());
    try {
      render(<App bridgeClient={client} />);
      const briefCard = await screen.findByLabelText(C.BRIEF_WIDGET_ARIA);
      const disabledLabel = within(briefCard).getByText(C.DISABLED_WORKSTREAM_TITLE);
      const disabledButton = disabledLabel.closest("button");
      expect(disabledButton).not.toBeNull();
      expect(disabledButton?.getAttribute(C.ARIA_DISABLED_ATTR)).toBe(C.ATTR_TRUE);
      expect(disabledButton?.getAttribute(C.DATA_DISABLED_ATTR)).toBe(C.ATTR_TRUE);
      expect(disabledButton?.hasAttribute(C.NATIVE_DISABLED_ATTR)).toBe(false);

      const chipMenu = await openContextMenuOn(disabledLabel);
      expect(
        within(chipMenu).queryByRole("menuitem", {
          name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR,
        }),
      ).toBeNull();
      expect(
        within(chipMenu).queryByRole("menuitem", {
          name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_FINDER,
        }),
      ).toBeNull();
      expect(
        within(chipMenu).getByRole("menuitem", {
          name: SCHEMA_WIDGET_CONSTANTS.MENU_REFRESH_BRIEF,
        }),
      ).toBeTruthy();
      expect(
        within(chipMenu).getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL }),
      ).toBeTruthy();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      fireEvent.click(disabledLabel);
      fireEvent.doubleClick(disabledLabel);
      expectNoActionInvoked(calls);
    } finally {
      client.dispose();
    }
  });

  it("aligns InboxDockWidget blank context menu and double-click with config.kinds filtered download item", async () => {
    const snapshot = makeDownloadOnlyInboxSnapshot(false);
    expect(snapshot.signals["inbox.recent"].items[0]?.kind).toBe("screenshot");
    expect(snapshot.signals["inbox.recent"].items[1]?.kind).toBe("download");

    const { client, calls } = createGuardBridge(snapshot);
    try {
      render(<App bridgeClient={client} />);
      const inboxCard = await screen.findByLabelText(C.INBOX_WIDGET_ARIA);
      expect(within(inboxCard).getByText(C.EXPECTED_DOWNLOAD_ONLY_COUNT_LABEL)).toBeTruthy();

      const blankMenu = await openContextMenuOn(inboxCard);
      fireEvent.click(
        within(blankMenu).getByRole("menuitem", { name: SCHEMA_WIDGET_CONSTANTS.MENU_QUICK_LOOK }),
      );
      await expectLatestInboxAction(
        calls,
        { type: "quick_look_file", filePath: C.SECOND_INBOX_PATH },
        1,
      );

      fireEvent.doubleClick(inboxCard);
      await expectLatestInboxAction(
        calls,
        { type: "quick_look_file", filePath: C.SECOND_INBOX_PATH },
        2,
      );
    } finally {
      client.dispose();
    }
  });

  it("omits file menu items and skips action.invoke when InboxDockWidget is empty after config.kinds filtering", async () => {
    const { client, calls } = createGuardBridge(makeDownloadOnlyInboxSnapshot(true));
    try {
      render(<App bridgeClient={client} />);
      const inboxCard = await screen.findByLabelText(C.INBOX_WIDGET_ARIA);
      const blankMenu = await openContextMenuOn(inboxCard);

      expect(
        within(blankMenu).queryByRole("menuitem", {
          name: SCHEMA_WIDGET_CONSTANTS.MENU_QUICK_LOOK,
        }),
      ).toBeNull();
      expect(
        within(blankMenu).queryByRole("menuitem", {
          name: SCHEMA_WIDGET_CONSTANTS.MENU_REVEAL_FINDER,
        }),
      ).toBeNull();
      expect(
        within(blankMenu).queryByRole("menuitem", { name: SCHEMA_WIDGET_CONSTANTS.MENU_COPY_PATH }),
      ).toBeNull();
      expect(
        within(blankMenu).getByRole("menuitem", {
          name: CONTEXT_MENU_CONSTANTS.EDIT_DESKTOP_LABEL,
        }),
      ).toBeTruthy();

      fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
      fireEvent.doubleClick(inboxCard);
      expectNoActionInvoked(calls);
    } finally {
      client.dispose();
    }
  });
});

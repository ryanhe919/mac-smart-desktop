// 验证四大内置 Schema 小组件行级右键精准定位、条件菜单项过滤与卡片空白区回退首项行为。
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
import {
  BENTO_AI_TEST_CONSTANTS,
  BRIDGE_INTEGRATION_CONSTANTS,
  CONTEXT_TARGETING_TEST_CONSTANTS as C,
} from "./constants";

/** 记录测试期间经原生 Bridge 发出的 RPC 调用方法名与参数。 */
interface RecordedCall {
  method: BridgeMethodName;
  params: unknown;
}

/** 创建可注入初始快照并记录全部 RPC 调用的原生模式测试桥接客户端。 */
function createTargetingBridge(initialSnapshot?: StateSnapshot): {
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

/** 点击右键菜单指定标签项并断言最新一次 action.invoke 调用参数严格相等。 */
async function clickMenuItemAndExpectAction(
  menu: HTMLElement,
  label: string,
  calls: readonly RecordedCall[],
  widgetId: string,
  expectedAction: Record<string, unknown>,
): Promise<void> {
  fireEvent.click(within(menu).getByRole("menuitem", { name: label }));
  await waitFor(() => {
    const actionCalls = calls.filter((entry) => entry.method === BRIDGE_METHODS.ACTION_INVOKE);
    expect(actionCalls[actionCalls.length - 1]?.params).toEqual({
      widgetId,
      action: expectedAction,
    });
  });
}

/** 构造仅包含文件路径工作流主线的上下文简报快照。 */
function makeFileOnlyBriefSnapshot(): StateSnapshot {
  const snapshot = cloneFixtureSnapshot();
  snapshot.signals["context.brief"].workstreams = [
    {
      title: C.FILE_ONLY_WORKSTREAM_TITLE,
      detail: C.FILE_ONLY_WORKSTREAM_DETAIL,
      projectId: null,
      filePath: C.FILE_ONLY_WORKSTREAM_PATH,
    },
  ];
  return snapshot;
}

/** 核验项目舱首行四项菜单严格顺序并关闭首行菜单。 */
async function assertPrimaryProjectMenuOrder(container: HTMLElement): Promise<void> {
  const row1 = container.querySelector(`[data-project-id="${C.PRIMARY_PROJECT_ID}"]`);
  expect(row1).not.toBeNull();
  if (row1 === null) {
    return;
  }
  const menu1 = await openContextMenuOn(row1);
  const labels1 = within(menu1)
    .getAllByRole("menuitem")
    .map((node) => node.textContent?.trim() ?? "");
  const indexes = C.EXPECTED_PROJECT_MENU_ORDER.map((label) => labels1.indexOf(label));
  expect(indexes.every((idx) => idx >= 0)).toBe(true);
  expect(indexes).toEqual([...indexes].sort((a, b) => a - b));
  fireEvent.keyDown(window, { key: CANVAS_CONSTANTS.HUD_DISMISS_KEY });
}

/** 核验项目舱次行与第三行隐藏缺失外部链接并精准定位对应项目执行动作。 */
async function assertSecondaryProjectRowActions(
  container: HTMLElement,
  calls: readonly RecordedCall[],
): Promise<void> {
  const row2 = container.querySelector(`[data-project-id="${C.SECOND_PROJECT_ID}"]`);
  const row3 = container.querySelector(`[data-project-id="${C.THIRD_PROJECT_ID}"]`);
  expect(row2).not.toBeNull();
  expect(row3).not.toBeNull();
  if (row2 === null || row3 === null) {
    return;
  }

  const menu2 = await openContextMenuOn(row2);
  expect(
    within(menu2).queryByRole("menuitem", { name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_LINKED_WEB }),
  ).toBeNull();
  await clickMenuItemAndExpectAction(
    menu2,
    SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR,
    calls,
    BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
    { type: "open_project_editor", projectPath: C.SECOND_PROJECT_PATH },
  );

  const menu3 = await openContextMenuOn(row3);
  expect(
    within(menu3).queryByRole("menuitem", { name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_LINKED_WEB }),
  ).toBeNull();
  await clickMenuItemAndExpectAction(
    menu3,
    SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_FINDER,
    calls,
    BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
    { type: "reveal_in_finder", filePath: C.THIRD_PROJECT_PATH },
  );
}

/** 核验端口雷达有目录端口与无目录端口的行级右键差异及动作派发。 */
async function assertDevPortRowMenus(
  container: HTMLElement,
  calls: readonly RecordedCall[],
): Promise<void> {
  const port8080Row = container.querySelector(`[data-port="${C.SECOND_PORT_NUMBER}"]`);
  const port11434Row = container.querySelector(`[data-port="${C.THIRD_PORT_NUMBER}"]`);
  expect(port8080Row).not.toBeNull();
  expect(port11434Row).not.toBeNull();
  if (port8080Row === null || port11434Row === null) {
    return;
  }

  const menu8080 = await openContextMenuOn(port8080Row);
  await clickMenuItemAndExpectAction(
    menu8080,
    SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_ITERM,
    calls,
    BRIDGE_INTEGRATION_CONSTANTS.TEST_WIDGET_ID,
    { type: "open_in_iterm2", directoryPath: C.SECOND_PROJECT_PATH },
  );

  const menu11434 = await openContextMenuOn(port11434Row);
  expect(
    within(menu11434).queryByRole("menuitem", { name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_ITERM }),
  ).toBeNull();
  await clickMenuItemAndExpectAction(
    menu11434,
    SCHEMA_WIDGET_CONSTANTS.MENU_COPY_URL,
    calls,
    BRIDGE_INTEGRATION_CONSTANTS.TEST_WIDGET_ID,
    { type: "copy_text", text: C.THIRD_PORT_URL },
  );
}

/** 核验临时收件浮岛次行快速预览、Finder 定位与复制路径三项行级右键动作。 */
async function assertInboxSecondRowActions(
  container: HTMLElement,
  calls: readonly RecordedCall[],
): Promise<void> {
  const secondRow = container.querySelector(`[data-inbox-id="${C.SECOND_INBOX_ID}"]`);
  expect(secondRow).not.toBeNull();
  if (secondRow === null) {
    return;
  }

  const menuQuickLook = await openContextMenuOn(secondRow);
  await clickMenuItemAndExpectAction(
    menuQuickLook,
    SCHEMA_WIDGET_CONSTANTS.MENU_QUICK_LOOK,
    calls,
    C.INBOX_WIDGET_ID,
    { type: "quick_look_file", filePath: C.SECOND_INBOX_PATH },
  );

  const menuFinder = await openContextMenuOn(secondRow);
  await clickMenuItemAndExpectAction(
    menuFinder,
    SCHEMA_WIDGET_CONSTANTS.MENU_REVEAL_FINDER,
    calls,
    C.INBOX_WIDGET_ID,
    { type: "reveal_in_finder", filePath: C.SECOND_INBOX_PATH },
  );

  const menuCopy = await openContextMenuOn(secondRow);
  await clickMenuItemAndExpectAction(
    menuCopy,
    SCHEMA_WIDGET_CONSTANTS.MENU_COPY_PATH,
    calls,
    C.INBOX_WIDGET_ID,
    { type: "copy_text", text: C.SECOND_INBOX_PATH },
  );
}

describe("Row-level context menu targeting across all four built-in schema widgets", () => {
  afterEach(() => {
    cleanup();
    resetDom();
  });

  it("targets ProjectPodsWidget rows accurately, enforces menu order, hides missing external link, and falls back on blank area", async () => {
    const { client, calls } = createTargetingBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      await assertPrimaryProjectMenuOrder(container);
      await assertSecondaryProjectRowActions(container, calls);

      const blankMenu = await openContextMenuOn(projectCard);
      expect(
        within(blankMenu).getByRole("menuitem", {
          name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_LINKED_WEB,
        }),
      ).toBeTruthy();
      await clickMenuItemAndExpectAction(
        blankMenu,
        SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR,
        calls,
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
        {
          type: "open_project_editor",
          projectPath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
          editorId: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_PREFERRED_IDE,
        },
      );
    } finally {
      client.dispose();
    }
  });

  it("targets DevPortsWidget rows accurately, omits iTerm2 when cwd is null, and falls back to first port", async () => {
    const { client, calls } = createTargetingBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      const portsCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.TEST_WIDGET_ARIA_LABEL,
      );
      await assertDevPortRowMenus(container, calls);

      const blankMenu = await openContextMenuOn(portsCard);
      await clickMenuItemAndExpectAction(
        blankMenu,
        SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_BROWSER,
        calls,
        BRIDGE_INTEGRATION_CONSTANTS.TEST_WIDGET_ID,
        { type: "open_in_chrome", url: C.FIRST_PORT_URL },
      );
    } finally {
      client.dispose();
    }
  });

  it("targets InboxDockWidget second row with Quick Look, Finder, and Copy while blank area falls back to first item", async () => {
    const { client, calls } = createTargetingBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      const inboxCard = await screen.findByLabelText(C.INBOX_WIDGET_ARIA);
      await assertInboxSecondRowActions(container, calls);

      const blankMenu = await openContextMenuOn(inboxCard);
      await clickMenuItemAndExpectAction(
        blankMenu,
        SCHEMA_WIDGET_CONSTANTS.MENU_QUICK_LOOK,
        calls,
        C.INBOX_WIDGET_ID,
        { type: "quick_look_file", filePath: BENTO_AI_TEST_CONSTANTS.FIRST_INBOX_PATH },
      );
    } finally {
      client.dispose();
    }
  });

  it("targets ContextBriefWidget second chip and falls back to first stream on blank area", async () => {
    const { client, calls } = createTargetingBridge();
    try {
      render(<App bridgeClient={client} />);
      const briefCard = await screen.findByLabelText(C.BRIEF_WIDGET_ARIA);
      const secondChip = within(briefCard).getByText(C.SECOND_WORKSTREAM_TITLE);

      const chipMenu = await openContextMenuOn(secondChip);
      await clickMenuItemAndExpectAction(
        chipMenu,
        SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR,
        calls,
        C.BRIEF_WIDGET_ID,
        { type: "open_project_editor", projectPath: C.SECOND_PROJECT_PATH },
      );

      const blankMenu = await openContextMenuOn(briefCard);
      await clickMenuItemAndExpectAction(
        blankMenu,
        SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR,
        calls,
        C.BRIEF_WIDGET_ID,
        {
          type: "open_project_editor",
          projectPath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
          editorId: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_PREFERRED_IDE,
        },
      );
    } finally {
      client.dispose();
    }
  });

  it("falls back to Finder menu item when ContextBriefWidget stream only binds filePath", async () => {
    const { client, calls } = createTargetingBridge(makeFileOnlyBriefSnapshot());
    try {
      render(<App bridgeClient={client} />);
      const briefCard = await screen.findByLabelText(C.BRIEF_WIDGET_ARIA);
      const fileChip = within(briefCard).getByText(C.FILE_ONLY_WORKSTREAM_TITLE);
      const fileMenu = await openContextMenuOn(fileChip);
      expect(
        within(fileMenu).queryByRole("menuitem", {
          name: SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_EDITOR,
        }),
      ).toBeNull();
      await clickMenuItemAndExpectAction(
        fileMenu,
        SCHEMA_WIDGET_CONSTANTS.MENU_OPEN_FINDER,
        calls,
        C.BRIEF_WIDGET_ID,
        { type: "reveal_in_finder", filePath: C.FILE_ONLY_WORKSTREAM_PATH },
      );
    } finally {
      client.dispose();
    }
  });
});

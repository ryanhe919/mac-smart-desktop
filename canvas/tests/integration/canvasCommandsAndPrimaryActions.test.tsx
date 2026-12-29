// 验证 canvas.command 界面控制命令与项目舱和上下文简报主动作对齐编辑器集成行为。
import {
  BRIDGE_METHODS,
  type BridgeClient,
  type BridgeMethodMap,
  type BridgeMethodName,
  CANVAS_COMMANDS,
  type MockBridgeControls,
  type StateSnapshot,
  createMockBridge,
} from "@bridge/index";
import { CONTEXT_MENU_CONSTANTS } from "@features/context-menu/constants";
import { DRAWER_CONSTANTS } from "@features/drawer/constants";
import { PROMPT_BAR_CONSTANTS } from "@features/prompt-bar/constants";
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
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

/** 创建支持自定义初始快照并记录全部 RPC 调用与 mockControls 的测试桥接客户端。 */
function createCommandBridge(initialSnapshot?: StateSnapshot): {
  client: BridgeClient;
  controls: MockBridgeControls;
  calls: RecordedCall[];
} {
  const inner = createMockBridge(initialSnapshot);
  const controls = inner.mockControls;
  if (controls === undefined) {
    throw new Error("Expected mockControls on createMockBridge()");
  }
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
  return { client, controls, calls };
}

/** 断言最近一次 action.invoke 调用参数严格匹配预期组件标识与安全动作对象。 */
async function expectLatestAction(
  calls: readonly RecordedCall[],
  widgetId: string,
  expectedAction: Record<string, unknown>,
  expectedActionCount?: number,
): Promise<void> {
  await waitFor(() => {
    const actionCalls = calls.filter((entry) => entry.method === BRIDGE_METHODS.ACTION_INVOKE);
    if (expectedActionCount !== undefined) {
      expect(actionCalls).toHaveLength(expectedActionCount);
    }
    expect(actionCalls[actionCalls.length - 1]?.params).toEqual({
      widgetId,
      action: expectedAction,
    });
  });
}

/** 构造仅含文件路径无关联项目的上下文简报快照以验证 Finder 回退行为。 */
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

/** 打开指定组件卡片的右键上下文菜单并断言菜单节点已展示。 */
async function openWidgetContextMenu(card: HTMLElement): Promise<HTMLElement> {
  fireEvent.contextMenu(card, {
    clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
    clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
  });
  return screen.findByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL });
}

describe("canvas.command integration and editor-aligned primary actions", () => {
  afterEach(() => {
    cleanup();
    resetDom();
  });

  it("closes open widget context menu on open_drawer and enter_edit_mode including repeated dispatches", async () => {
    const { client, controls } = createCommandBridge();
    try {
      render(<App bridgeClient={client} />);
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );

      for (const command of [
        CANVAS_COMMANDS.OPEN_DRAWER,
        CANVAS_COMMANDS.OPEN_DRAWER,
        CANVAS_COMMANDS.ENTER_EDIT_MODE,
        CANVAS_COMMANDS.ENTER_EDIT_MODE,
      ]) {
        expect(await openWidgetContextMenu(projectCard)).toBeTruthy();
        act(() => controls.emitCanvasCommand(command));
        await waitFor(() => {
          expect(
            screen.queryByRole("menu", { name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL }),
          ).toBeNull();
        });
      }
    } finally {
      client.dispose();
    }
  });

  it("opens history drawer on open_drawer and clears drawer plus tweak target on enter_edit_mode", async () => {
    const { client, controls } = createCommandBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );

      act(() => controls.emitCanvasCommand(CANVAS_COMMANDS.OPEN_DRAWER));
      expect(
        await screen.findByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL }),
      ).toBeTruthy();

      fireEvent.contextMenu(projectCard, {
        clientX: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_X,
        clientY: BRIDGE_INTEGRATION_CONSTANTS.CONTEXT_MENU_ANCHOR_Y,
      });
      const menu = await screen.findByRole("menu", {
        name: CONTEXT_MENU_CONSTANTS.MENU_ARIA_LABEL,
      });
      fireEvent.click(
        within(menu).getByRole("menuitem", { name: CONTEXT_MENU_CONSTANTS.TWEAK_PROMPT_LABEL }),
      );
      expect(await screen.findByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL)).toBeTruthy();

      act(() => controls.emitCanvasCommand(CANVAS_COMMANDS.ENTER_EDIT_MODE));
      await waitFor(() => {
        expect(container.querySelector('[data-edit-mode="true"]')).not.toBeNull();
      });
      expect(screen.queryByRole("dialog", { name: DRAWER_CONSTANTS.DRAWER_ARIA_LABEL })).toBeNull();
      expect(screen.queryByLabelText(PROMPT_BAR_CONSTANTS.BAR_ARIA_LABEL)).toBeNull();
      expect(
        screen.getByRole("button", { name: CANVAS_CONSTANTS.EDIT_DONE_ARIA_LABEL }),
      ).toBeTruthy();
    } finally {
      client.dispose();
    }
  });

  it("clicks .sd-quick-btn--editor with and without preferredIde while keeping .sd-folder-btn on Finder", async () => {
    const { client, calls } = createCommandBridge();
    try {
      const { container } = render(<App bridgeClient={client} />);
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );

      const primaryEditorBtn = within(projectCard).getByRole("button", {
        name: C.PRIMARY_EDITOR_BTN_ARIA,
      });
      expect(primaryEditorBtn.matches(C.EDITOR_BTN_SELECTOR)).toBe(true);
      fireEvent.click(primaryEditorBtn);
      await expectLatestAction(calls, BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID, {
        type: "open_project_editor",
        projectPath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
        editorId: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_PREFERRED_IDE,
      });

      const secondEditorBtn = within(projectCard).getByRole("button", {
        name: C.SECOND_EDITOR_BTN_ARIA,
      });
      expect(secondEditorBtn.matches(C.EDITOR_BTN_SELECTOR)).toBe(true);
      fireEvent.click(secondEditorBtn);
      await expectLatestAction(calls, BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID, {
        type: "open_project_editor",
        projectPath: C.SECOND_PROJECT_PATH,
      });

      const secondFolderBtn = within(projectCard).getByRole("button", {
        name: C.SECOND_FOLDER_BTN_ARIA,
      });
      expect(secondFolderBtn.matches(C.FOLDER_BTN_SELECTOR)).toBe(true);
      fireEvent.click(secondFolderBtn);
      await expectLatestAction(calls, BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID, {
        type: "reveal_in_finder",
        filePath: C.SECOND_PROJECT_PATH,
      });
      expect(container.querySelectorAll(C.EDITOR_BTN_SELECTOR)).toHaveLength(3);
    } finally {
      client.dispose();
    }
  });

  it("invokes open_project_editor on blank double-click of ProjectPodsWidget and ContextBriefWidget", async () => {
    const { client, calls } = createCommandBridge();
    try {
      render(<App bridgeClient={client} />);
      const projectCard = await screen.findByLabelText(
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ARIA_LABEL,
      );
      const briefCard = screen.getByLabelText(C.BRIEF_WIDGET_ARIA);

      fireEvent.doubleClick(projectCard);
      await expectLatestAction(
        calls,
        BRIDGE_INTEGRATION_CONSTANTS.PROJECT_WIDGET_ID,
        {
          type: "open_project_editor",
          projectPath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
          editorId: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_PREFERRED_IDE,
        },
        1,
      );

      fireEvent.doubleClick(briefCard);
      await expectLatestAction(
        calls,
        C.BRIEF_WIDGET_ID,
        {
          type: "open_project_editor",
          projectPath: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_ROOT_PATH,
          editorId: BRIDGE_INTEGRATION_CONSTANTS.PRIMARY_PROJECT_PREFERRED_IDE,
        },
        2,
      );
    } finally {
      client.dispose();
    }
  });

  it("falls back to reveal_in_finder when clicking or double-clicking filePath-only ContextBriefWidget items", async () => {
    const { client, calls } = createCommandBridge(makeFileOnlyBriefSnapshot());
    try {
      render(<App bridgeClient={client} />);
      const briefCard = await screen.findByLabelText(C.BRIEF_WIDGET_ARIA);
      const fileChip = within(briefCard).getByText(C.FILE_ONLY_WORKSTREAM_TITLE);

      fireEvent.click(fileChip);
      await expectLatestAction(
        calls,
        C.BRIEF_WIDGET_ID,
        { type: "reveal_in_finder", filePath: C.FILE_ONLY_WORKSTREAM_PATH },
        1,
      );

      fireEvent.doubleClick(briefCard);
      await expectLatestAction(
        calls,
        C.BRIEF_WIDGET_ID,
        { type: "reveal_in_finder", filePath: C.FILE_ONLY_WORKSTREAM_PATH },
        2,
      );
    } finally {
      client.dispose();
    }
  });
});

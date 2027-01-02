// 验证五类内置 Schema 小组件全交互、行级右键精准路由、空态降级与动态刷新 E2E 闭环。
import { expect, test } from "@playwright/test";
import { SCHEMA_WIDGETS_E2E as W } from "./businessE2eConstants";
import { E2E_CONSTANTS } from "./constants";
import {
  emitMockCanvasCommand,
  openLightWarmDesktop,
  openWidgetContextMenu,
  pushMockEvent,
  readLastMockAction,
} from "./helpers";

test.describe("Schema Widgets Full Interactions, Row Context & Empty States E2E", () => {
  test("verifies DevPortsWidget browser open, copy feedback, row double-click, row context menu, and empty state", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const portsShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.DEV_PORTS_WIDGET_ID}"]`);
    await portsShell.getByRole("button", { name: W.PORT_5173_OPEN_ARIA }).click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.DEV_PORTS_WIDGET_ID,
        action: { type: "open_in_chrome", url: E2E_CONSTANTS.PRIMARY_PORT_URL },
      });

    const copyBtn = portsShell.getByRole("button", { name: W.PORT_5173_COPY_ARIA });
    await copyBtn.click();
    await expect(copyBtn).toHaveAttribute("data-copied", "true");
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.DEV_PORTS_WIDGET_ID,
        action: { type: "copy_text", text: E2E_CONSTANTS.PRIMARY_PORT_URL },
      });

    const secondPortRow = portsShell.locator('[data-port="8080"]');
    await secondPortRow.dblclick();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.DEV_PORTS_WIDGET_ID,
        action: { type: "open_in_chrome", url: W.PORT_8080_URL },
      });

    await secondPortRow.click({ button: "right" });
    const secondMenu = page.getByRole("menu");
    await expect(secondMenu).toBeVisible();
    await secondMenu.getByRole("menuitem", { name: W.MENU_OPEN_ITERM }).click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.DEV_PORTS_WIDGET_ID,
        action: { type: "open_in_iterm2", directoryPath: W.PORT_8080_CWD },
      });

    await portsShell.locator('[data-port="11434"]').click({ button: "right" });
    const thirdMenu = page.getByRole("menu");
    await expect(thirdMenu).toBeVisible();
    await expect(thirdMenu.getByRole("menuitem", { name: W.MENU_OPEN_ITERM })).toHaveCount(0);
    await thirdMenu.getByRole("menuitem", { name: W.MENU_COPY_URL }).click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.DEV_PORTS_WIDGET_ID,
        action: { type: "copy_text", text: W.PORT_11434_URL },
      });

    await pushMockEvent(page, "signal.updated", {
      signal: "ports.listening",
      data: { items: [], updatedAt: Date.now() },
    });
    await expect(portsShell).toContainText(W.EMPTY_PORTS_TEXT);
    await expect(portsShell).toContainText(W.EMPTY_PORTS_BADGE);
  });

  test("verifies ContextBriefWidget workstream chip, blank double-click, 2nd row context menu, refresh, and empty state", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const briefShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID}"]`);
    await briefShell.locator('[data-menu-item-id="0"]').click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID,
        action: {
          type: "open_project_editor",
          projectPath: E2E_CONSTANTS.PRIMARY_PROJECT_PATH,
          editorId: E2E_CONSTANTS.PRIMARY_PROJECT_EDITOR_ID,
        },
      });

    await briefShell.locator('[data-menu-item-id="1"]').click({ button: "right" });
    const secondChipMenu = page.getByRole("menu");
    await expect(secondChipMenu).toBeVisible();
    await secondChipMenu
      .getByRole("menuitem", { name: E2E_CONSTANTS.OPEN_FINDER_MENU_LABEL })
      .click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID,
        action: { type: "reveal_in_finder", filePath: E2E_CONSTANTS.SECOND_PROJECT_PATH },
      });

    await briefShell.locator(".sd-brief-lead").dblclick();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID,
        action: {
          type: "open_project_editor",
          projectPath: E2E_CONSTANTS.PRIMARY_PROJECT_PATH,
        },
      });

    const yesterdayMs = 1798516800000 - 86_400_000;
    await pushMockEvent(page, "signal.updated", {
      signal: "context.brief",
      data: {
        summary: "昨日上下文缓存用于验证刷新信号回写。",
        workstreams: [
          {
            title: W.BRIEF_CHIP_FIRST_TEXT,
            detail: "待刷新主线",
            projectId: E2E_CONSTANTS.PRIMARY_PROJECT_ID,
            filePath: null,
          },
        ],
        sourceMode: "rule",
        generatedAt: yesterdayMs,
      },
    });
    await expect(briefShell.locator(".sd-brief-meta")).toContainText(W.BRIEF_YESTERDAY_PREFIX);

    const refreshMenu = await openWidgetContextMenu(page, E2E_CONSTANTS.CONTEXT_BRIEF_WIDGET_ID);
    await refreshMenu.getByRole("menuitem", { name: W.MENU_REFRESH_BRIEF }).click();
    await expect(briefShell.locator(".sd-brief-meta")).toContainText(W.BRIEF_UPDATED_PREFIX);

    await pushMockEvent(page, "signal.updated", {
      signal: "context.brief",
      data: {
        summary: "",
        workstreams: [],
        sourceMode: "rule",
        generatedAt: Date.now(),
      },
    });
    await expect(briefShell).toContainText(W.EMPTY_BRIEF_TEXT);
  });

  test("verifies InboxDockWidget M-size wide card permanent actions, 2nd file row context menu, and empty state", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const inboxShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID}"]`);
    const resizeMenu = await openWidgetContextMenu(page, E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID);
    await resizeMenu.getByRole("menuitemradio", { name: E2E_CONSTANTS.SIZE_MEDIUM_LABEL }).click();

    const secondCard = inboxShell.locator(`[data-inbox-id="${W.INBOX_SECOND_ID}"]`);
    await expect(secondCard).toBeVisible();
    await expect(secondCard).not.toHaveClass(/sd-inbox-card--narrow/);
    await expect(secondCard.locator(".sd-widget-row-actions")).toBeVisible();

    await secondCard.getByRole("button", { name: W.INBOX_SECOND_FINDER_ARIA }).click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID,
        action: { type: "reveal_in_finder", filePath: W.INBOX_SECOND_PATH },
      });

    await secondCard.click({ button: "right" });
    const fileMenu = page.getByRole("menu");
    await expect(fileMenu).toBeVisible();
    await fileMenu.getByRole("menuitem", { name: W.MENU_QUICK_LOOK }).click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID,
        action: { type: "quick_look_file", filePath: W.INBOX_SECOND_PATH },
      });

    await secondCard.click({ button: "right" });
    const copyMenu = page.getByRole("menu");
    await expect(copyMenu).toBeVisible();
    await copyMenu.getByRole("menuitem", { name: W.MENU_COPY_PATH }).click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.INBOX_DOCK_WIDGET_ID,
        action: { type: "copy_text", text: W.INBOX_SECOND_PATH },
      });

    await pushMockEvent(page, "signal.updated", {
      signal: "inbox.recent",
      data: { items: [], updatedAt: Date.now() },
    });
    await expect(inboxShell).toContainText(W.EMPTY_INBOX_TEXT);
  });

  test("verifies QuickNoteWidget copy button lifecycle, edit readonly state, and BlocksWidget unlocked restore action", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const noteShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID}"]`);
    const noteCopyBtn = noteShell.getByRole("button", { name: W.QUICK_NOTE_COPY_ARIA });
    await expect(noteCopyBtn).toBeVisible();
    await noteCopyBtn.click();
    await expect(noteCopyBtn).toHaveAttribute("data-copied", "true");
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.QUICK_NOTE_WIDGET_ID,
        action: { type: "copy_text" },
      });
    const copiedAction = await readLastMockAction(page);
    expect(copiedAction?.action.text).toContain(W.QUICK_NOTE_INITIAL_SNIPPET);

    const textarea = noteShell.getByRole("textbox", { name: E2E_CONSTANTS.QUICK_NOTE_ARIA });
    await textarea.fill("");
    await expect(noteCopyBtn).toHaveCount(0);

    await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_ENTER_EDIT_MODE);
    await expect(textarea).toHaveAttribute("readonly", "");
    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(page.locator('[data-edit-mode="false"]')).toBeVisible();

    await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_OPEN_DRAWER);
    await page.getByRole("button", { name: W.ARCHIVED_BLOCKS_RESTORE_ARIA }).click();
    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);

    const blocksShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.ARCHIVED_BLOCKS_ID}"]`);
    await expect(blocksShell).toBeVisible();
    await expect(blocksShell).toHaveAttribute("data-locked", "false");
    await blocksShell.getByRole("button", { name: W.BLOCKS_PREVIEW_BTN_LABEL }).click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.ARCHIVED_BLOCKS_ID,
        action: { type: "open_in_chrome", url: E2E_CONSTANTS.PRIMARY_PORT_URL },
      });
  });
});

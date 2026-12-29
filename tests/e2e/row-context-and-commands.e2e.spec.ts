// 验证项目舱行级右键精准定位、编辑器主动作直达以及原生菜单栏 canvas.command 全链路 E2E 闭环。
import { expect, test } from "@playwright/test";
import { E2E_CONSTANTS } from "./constants";
import {
  emitMockCanvasCommand,
  openLightWarmDesktop,
  readLastMockAction,
} from "./helpers";

test.describe("Row-level context menu targeting and canvas.command E2E", () => {
  test("targets second project row via context menu and triggers open_project_editor without external link item", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const projectShell = page.locator(`[data-widget-id="${E2E_CONSTANTS.PROJECT_WIDGET_ID}"]`);
    const secondProjectRow = projectShell.locator(
      `[data-project-id="${E2E_CONSTANTS.SECOND_PROJECT_ID}"]`,
    );
    await secondProjectRow.click({ button: "right" });

    const secondMenu = page.getByRole("menu");
    await expect(secondMenu).toBeVisible();
    await expect(
      secondMenu.getByRole("menuitem", { name: E2E_CONSTANTS.OPEN_LINKED_WEB_MENU_LABEL }),
    ).toHaveCount(0);
    await secondMenu
      .getByRole("menuitem", { name: E2E_CONSTANTS.OPEN_EDITOR_MENU_LABEL })
      .click();

    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.PROJECT_WIDGET_ID,
        action: {
          type: "open_project_editor",
          projectPath: E2E_CONSTANTS.SECOND_PROJECT_PATH,
        },
      });
    const secondAction = await readLastMockAction(page);
    expect(secondAction?.action.editorId).toBeUndefined();

    const editorBtn = projectShell.getByRole("button", {
      name: E2E_CONSTANTS.PRIMARY_EDITOR_BTN_ARIA,
    });
    await editorBtn.click();
    await expect
      .poll(() => readLastMockAction(page))
      .toMatchObject({
        widgetId: E2E_CONSTANTS.PROJECT_WIDGET_ID,
        action: {
          type: "open_project_editor",
          projectPath: E2E_CONSTANTS.PRIMARY_PROJECT_PATH,
          editorId: E2E_CONSTANTS.PRIMARY_PROJECT_EDITOR_ID,
        },
      });
  });

  test("handles menu bar canvas.command open_drawer and enter_edit_mode cleanly end-to-end", async ({
    page,
  }) => {
    await openLightWarmDesktop(page);

    const drawer = page.getByRole("dialog", { name: E2E_CONSTANTS.HISTORY_DRAWER_ARIA });
    await expect(drawer).toHaveCount(0);

    await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_OPEN_DRAWER);
    await expect(drawer).toBeVisible();

    await emitMockCanvasCommand(page, E2E_CONSTANTS.CANVAS_CMD_ENTER_EDIT_MODE);
    await expect(drawer).toHaveCount(0);
    await expect(page.locator('[data-edit-mode="true"]')).toBeVisible();
    await expect(page.getByRole("button", { name: E2E_CONSTANTS.EDIT_DONE_ARIA })).toBeVisible();

    await page.keyboard.press(E2E_CONSTANTS.ESCAPE_KEY);
    await expect(page.locator('[data-edit-mode="false"]')).toBeVisible();
  });
});

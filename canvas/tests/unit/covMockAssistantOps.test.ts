// 覆盖 Mock 对话助手全部意图分支、涉锁确认、撤销检查点栈、壁纸切换与创意工作台场景。
import { MOCK_THEME_DEFAULTS } from "@bridge/constants";
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  type StateSnapshot,
} from "@bridge/index";
import { createMockAssistantController } from "@bridge/mockAssistantOps";
import { archiveMockWidget } from "@bridge/mockWidgetOps";
import { describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const SESSION_ID = "session-cov-1"; // 主测试对话会话标识
const OVERLONG_SESSION_ID = "s".repeat(BRIDGE_CONSTANTS.MAX_ID_LENGTH + 1); // 超长会话标识
const OVERLONG_MESSAGE = "m".repeat(BRIDGE_CONSTANTS.MAX_PROMPT_LENGTH + 1); // 超长消息文本
const ACTIVE_WIDGET_ID = "w-project-pods"; // 夹具首个活跃组件编号
const SECOND_WIDGET_ID = "w-dev-ports"; // 夹具第二个活跃组件编号

/** 克隆标准桌面状态快照夹具对象。 */
function cloneFixture(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture) as StateSnapshot;
}

describe("mockAssistantOps validation, inspect, preference, workbench and restore intents", () => {
  it("validates sessionId and message length limits and supports resetSession", () => {
    const snapshot = cloneFixture();
    const emit = vi.fn();
    const controller = createMockAssistantController(snapshot, emit);

    expect(() => controller.sendMessage({ sessionId: "", message: "检查桌面" })).toThrow(
      BRIDGE_ERROR_MESSAGES.INVALID_SESSION_ID,
    );
    expect(() =>
      controller.sendMessage({ sessionId: OVERLONG_SESSION_ID, message: "检查桌面" }),
    ).toThrow(BRIDGE_ERROR_MESSAGES.INVALID_SESSION_ID);
    expect(() => controller.sendMessage({ sessionId: SESSION_ID, message: "   " })).toThrow(
      BRIDGE_ERROR_MESSAGES.INVALID_PROMPT,
    );
    expect(() =>
      controller.sendMessage({ sessionId: SESSION_ID, message: OVERLONG_MESSAGE }),
    ).toThrow(BRIDGE_ERROR_MESSAGES.INVALID_PROMPT);
    expect(() => controller.resetSession({ sessionId: "" })).toThrow(
      BRIDGE_ERROR_MESSAGES.INVALID_SESSION_ID,
    );
    expect(() => controller.undoTurn({ sessionId: SESSION_ID })).toThrow(
      BRIDGE_ERROR_MESSAGES.NO_UNDO_CHECKPOINT,
    );

    const resetRes = controller.resetSession({ sessionId: SESSION_ID });
    expect(resetRes).toEqual({ sessionId: SESSION_ID, cleared: true });
  });

  it("handles read-only inspect (healthy, over-coverage and empty), preference and workbench intents", () => {
    const snapshot = cloneFixture();
    const emit = vi.fn();
    const controller = createMockAssistantController(snapshot, emit);

    const healthy = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "检查桌面布局覆盖率",
    });
    expect(healthy.canUndo).toBe(false);
    expect(healthy.visualScore).toBe(BRIDGE_CONSTANTS.MOCK_ASSISTANT_INSPECT_PASS_SCORE);

    snapshot.grid.maxCoverageRatio = 0.05;
    const warn = controller.sendMessage({ sessionId: SESSION_ID, message: "诊断当前桌面" });
    expect(warn.visualScore).toBe(BRIDGE_CONSTANTS.MOCK_ASSISTANT_INSPECT_WARN_SCORE);

    const pref = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "记住我的偏好：右侧放便签",
    });
    expect(pref.canUndo).toBe(false);
    expect(pref.toolCalls[0]?.tool).toBe("save_user_preference");

    const advice = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "推荐什么实用小组件比较合适",
    });
    expect(advice.canUndo).toBe(false);
    expect(advice.suggestions).toHaveLength(3);

    snapshot.signals["projects.recent"].items = [];
    const createdWb = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "帮我定制工作台打造高效桌面",
    });
    expect(createdWb.canUndo).toBe(true);
    expect(createdWb.suggestions).toHaveLength(3);

    snapshot.widgets = [];
    const emptyInspect = controller.sendMessage({ sessionId: SESSION_ID, message: "列出组件" });
    expect(emptyInspect.reply).toContain("无");
  });

  it("handles restore intent for empty drawer, matched title and fallback first archived widget", () => {
    const snapshot = cloneFixture();
    const emit = vi.fn();
    const controller = createMockAssistantController(snapshot, emit);

    snapshot.archivedWidgets = [];
    const emptyRestore = controller.sendMessage({ sessionId: SESSION_ID, message: "恢复历史组件" });
    expect(emptyRestore.canUndo).toBe(false);

    archiveMockWidget(snapshot, ACTIVE_WIDGET_ID);
    archiveMockWidget(snapshot, SECOND_WIDGET_ID);
    const byId = controller.sendMessage({
      sessionId: SESSION_ID,
      message: `找回 ${ACTIVE_WIDGET_ID}`,
    });
    expect(byId.canUndo).toBe(true);

    const fallback = controller.sendMessage({ sessionId: SESSION_ID, message: "放回桌面组件" });
    expect(fallback.canUndo).toBe(true);
  });
});

describe("mockAssistantOps single-widget, layout, cleanup, locked confirmation and wallpaper", () => {
  it("handles lock toggle, move/resize directions, locked confirmation flow and in-place edits", () => {
    const snapshot = cloneFixture();
    const emit = vi.fn();
    const controller = createMockAssistantController(snapshot, emit);

    const unlocked = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "解锁端口面板",
    });
    expect(unlocked.canUndo).toBe(true);

    const enlarged = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "把端口面板放大一点",
    });
    expect(enlarged.canUndo).toBe(true);

    controller.sendMessage({ sessionId: SESSION_ID, message: "把端口面板缩小" });
    controller.sendMessage({ sessionId: SESSION_ID, message: "把端口面板移到右边" });
    controller.sendMessage({ sessionId: SESSION_ID, message: "把端口面板移到左边" });

    controller.sendMessage({
      sessionId: SESSION_ID,
      message: "锁定项目卡片",
      focusedWidgetId: ACTIVE_WIDGET_ID,
    });
    const lockedMove = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "移动这个组件到右边",
      focusedWidgetId: ACTIVE_WIDGET_ID,
    });
    expect(lockedMove.pendingConfirmation?.operation).toBe("move_resize");

    const confirmedMove = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "确认",
    });
    expect(confirmedMove.canUndo).toBe(true);
    expect(confirmedMove.pendingConfirmation).toBeNull();

    const edited = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "微调简报展示层次",
    });
    expect(edited.visualScore).toBe(BRIDGE_CONSTANTS.MOCK_ASSISTANT_EDIT_SCORE);

    const editedFile = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "美化文件卡片样式",
    });
    expect(editedFile.canUndo).toBe(true);

    const editedNote = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "微调便签排版",
    });
    expect(editedNote.canUndo).toBe(true);
  });

  it("handles layout confirmation, cleanup with clock dedupe and stale confirmation target", () => {
    const snapshot = cloneFixture();
    const emit = vi.fn();
    const controller = createMockAssistantController(snapshot, emit);

    const first = snapshot.widgets[0];
    if (first !== undefined) {
      first.locked = true;
    }

    const layoutNoLocked = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "帮我整理桌面布局",
    });
    expect(layoutNoLocked.canUndo).toBe(true);

    const layoutWithLocked = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "帮我整理桌面布局含锁定组件",
    });
    expect(layoutWithLocked.pendingConfirmation?.operation).toBe("arrange_layout");

    const confirmedLayout = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "确认一并处理",
      confirmLockedIds: layoutWithLocked.pendingConfirmation?.widgetIds ?? [],
    });
    expect(confirmedLayout.canUndo).toBe(true);
    expect(confirmedLayout.visualScore).toBe(BRIDGE_CONSTANTS.MOCK_ASSISTANT_LAYOUT_SCORE);

    const staleConfirm = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "确认",
      confirmLockedIds: ["w-non-existent"],
    });
    expect(staleConfirm.canUndo).toBe(false);

    const cleanupClock1 = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "清理其余组件只保留模拟时钟",
    });
    expect(cleanupClock1.canUndo).toBe(true);
    expect(cleanupClock1.pendingConfirmation?.operation).toBe("archive");

    const confirmedArchive = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "好的",
    });
    expect(confirmedArchive.canUndo).toBe(true);

    const cleanupClock2 = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "只保留时钟",
    });
    expect(cleanupClock2.reply).toContain("已保留现有时钟组件");

    const firstWidgetId = snapshot.widgets[0]?.id;
    const focusedClean = controller.sendMessage(
      firstWidgetId === undefined
        ? { sessionId: SESSION_ID, message: "清理多余组件" }
        : { sessionId: SESSION_ID, message: "清理多余组件", focusedWidgetId: firstWidgetId },
    );
    expect(focusedClean.canUndo).toBe(false);

    const freshSnap = cloneFixture();
    for (const w of freshSnap.widgets) {
      w.locked = false;
    }
    const freshCtrl = createMockAssistantController(freshSnap, emit);
    const unlockedCleanup = freshCtrl.sendMessage({
      sessionId: SESSION_ID,
      message: "清理多余组件",
      focusedWidgetId: ACTIVE_WIDGET_ID,
    });
    expect(unlockedCleanup.canUndo).toBe(true);
    expect(freshSnap.widgets).toHaveLength(1);
  });

  it("handles design clock/general/rust plugin, wallpaper transitions and undo stack capping", () => {
    const snapshot = cloneFixture();
    const emit = vi.fn();
    const controller = createMockAssistantController(snapshot, emit);

    const clockDesign = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "新建一个极简模拟时钟",
    });
    expect(clockDesign.visualScore).toBe(BRIDGE_CONSTANTS.MOCK_ASSISTANT_CREATE_SCORE);

    const generalDesign = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "创建一个今日待办清单",
    });
    expect(generalDesign.canUndo).toBe(true);

    const rustCreate = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "新建一个 Rust CPU 监控插件",
    });
    expect(rustCreate.visualScore).toBe(BRIDGE_CONSTANTS.MOCK_PLUGIN_SCORE);

    const rustDirect = controller.sendMessage({
      sessionId: SESSION_ID,
      message: "查看本机 docker 和电池温度",
    });
    expect(rustDirect.visualScore).toBe(BRIDGE_CONSTANTS.MOCK_PLUGIN_SCORE);

    snapshot.theme.wallpaperTone = "dark";
    snapshot.theme.wallpaperLuminance = MOCK_THEME_DEFAULTS.LUMINANCE_DARK_GENERATED;
    controller.sendMessage({ sessionId: SESSION_ID, message: "换一张暗色壁纸" });
    expect(snapshot.theme.wallpaperLuminance).toBe(MOCK_THEME_DEFAULTS.LUMINANCE_DARK);

    controller.sendMessage({ sessionId: SESSION_ID, message: "换一张浅色壁纸" });
    expect(snapshot.theme.wallpaperLuminance).toBe(MOCK_THEME_DEFAULTS.LUMINANCE_LIGHT_GENERATED);
    controller.sendMessage({ sessionId: SESSION_ID, message: "更换浅色桌面背景" });
    expect(snapshot.theme.wallpaperLuminance).toBe(MOCK_THEME_DEFAULTS.LUMINANCE_LIGHT);

    controller.sendMessage({ sessionId: SESSION_ID, message: "换一张壁纸" });
    expect(snapshot.theme.wallpaperTone).toBe("vibrant");
    snapshot.theme.appearance = "light";
    controller.sendMessage({ sessionId: SESSION_ID, message: "换一张壁纸" });
    expect(snapshot.theme.wallpaperTone).toBe("light");
    snapshot.theme.wallpaperTone = "vibrant";
    snapshot.theme.appearance = "dark";
    controller.sendMessage({ sessionId: SESSION_ID, message: "换一张壁纸" });
    expect(snapshot.theme.wallpaperTone).toBe("dark");

    for (let idx = 0; idx < BRIDGE_CONSTANTS.MOCK_ASSISTANT_MAX_CHECKPOINTS + 2; idx += 1) {
      controller.sendMessage({ sessionId: SESSION_ID, message: `换一张壁纸 ${idx}` });
    }

    const undoLatest = controller.undoTurn({ sessionId: SESSION_ID });
    expect(undoLatest.canUndo).toBe(true);
    expect(emit).toHaveBeenCalledWith(BRIDGE_EVENT_TOPICS.THEME_UPDATED, expect.anything());

    expect(() =>
      controller.undoTurn({ sessionId: SESSION_ID, turnId: "turn-nonexistent" }),
    ).toThrow(BRIDGE_ERROR_MESSAGES.NO_UNDO_CHECKPOINT);

    const turnRes = controller.sendMessage({ sessionId: SESSION_ID, message: "换一张浅色壁纸" });
    const undoSpecific = controller.undoTurn({
      sessionId: SESSION_ID,
      turnId: turnRes.turnId,
    });
    expect(undoSpecific.undoneTurnId).toBe(turnRes.turnId);
  });
});

// 覆盖 Mock Bento 排版重排、局部轻推碰撞拒绝与小组件增删改查和导出边界校验。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  type GridRect,
  type StateSnapshot,
} from "@bridge/index";
import {
  arrangeWidgetsRespectingLocks,
  executeMockLayoutBeautify,
  updateMockWidgetPlacement,
} from "@bridge/mockLayoutOps";
import { submitMockPrompt } from "@bridge/mockPromptOps";
import {
  archiveMockWidget,
  deleteMockWidget,
  exportMockWidgetsPreset,
  mutateMockWidget,
  restoreMockWidget,
  updateMockWidgetState,
} from "@bridge/mockWidgetOps";
import { describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const ACTIVE_WIDGET_ID = "w-project-pods"; // 夹具内首个活跃小组件编号
const SECOND_WIDGET_ID = "w-dev-ports"; // 夹具内第二个活跃小组件编号
const MISSING_WIDGET_ID = "w-missing-999"; // 不存在的小组件编号
const TEST_TS = 1_760_000_000_000; // 确定性测试时间戳

/** 克隆标准桌面快照夹具并保证深拷贝隔离。 */
function cloneFixture(): StateSnapshot {
  return structuredClone(desktopSnapshotFixture) as StateSnapshot;
}

/** 将快照网格填满已锁定占位卡片以构造 LAYOUT_NO_SPACE 边界场景。 */
function fillSnapshotWithLockedWidgets(snapshot: StateSnapshot): void {
  const base = snapshot.widgets[0];
  if (base === undefined) {
    return;
  }
  snapshot.widgets = [
    {
      ...structuredClone(base),
      id: "w-lock-full",
      locked: true,
      grid: { x: 0, y: 0, w: snapshot.grid.columns, h: snapshot.grid.rows },
    },
  ];
}

describe("mockLayoutOps and mockWidgetOps placement, reflow, archive, restore and preset export", () => {
  it("handles layout beautify with prune, all-locked unlock, reflow and collision errors", () => {
    const snapshot = cloneFixture();
    const emit = vi.fn();
    submitMockPrompt(snapshot, { prompt: "做一个自定义监控卡片" }, emit, 1);
    submitMockPrompt(snapshot, { prompt: "做一个任务面板卡片" }, emit, 2);
    const pruned = executeMockLayoutBeautify(
      snapshot,
      "清理并整理多余小组件",
      "req-1",
      emit,
      TEST_TS,
    );
    expect(pruned.widgetId).toBe(BRIDGE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID);

    const emptySnap = cloneFixture();
    emptySnap.widgets = [];
    const emptyBeautify = executeMockLayoutBeautify(
      emptySnap,
      "美化排版",
      "req-empty",
      emit,
      TEST_TS,
    );
    expect(emptyBeautify.snapshot.widgets).toHaveLength(0);

    for (const widget of snapshot.widgets) {
      widget.locked = true;
    }
    const allLockedRes = executeMockLayoutBeautify(
      snapshot,
      "美化排版",
      "req-2",
      emit,
      TEST_TS + 1,
    );
    expect(allLockedRes.snapshot.widgets.every((w) => !w.locked)).toBe(true);

    const movedIds = arrangeWidgetsRespectingLocks(snapshot, TEST_TS + 2, new Set());
    expect(Array.isArray(movedIds)).toBe(true);

    const emitSnapshot = vi.fn();
    const target = snapshot.widgets.find((w) => w.id === ACTIVE_WIDGET_ID);
    const neighbor = snapshot.widgets.find((w) => w.id === SECOND_WIDGET_ID);
    if (target !== undefined && neighbor !== undefined) {
      neighbor.locked = false;
      const desiredRect = { ...neighbor.grid };
      const placed = updateMockWidgetPlacement(
        snapshot,
        ACTIVE_WIDGET_ID,
        desiredRect,
        false,
        emitSnapshot,
      );
      expect(placed.widget.grid).toEqual(desiredRect);
      expect(neighbor.grid).not.toEqual(desiredRect);
      expect(emitSnapshot).toHaveBeenCalledTimes(1);

      const sPlaced = updateMockWidgetPlacement(
        snapshot,
        ACTIVE_WIDGET_ID,
        { x: 0, y: 0, w: 2, h: 2 },
        false,
        emitSnapshot,
      );
      expect(sPlaced.widget.sizeHint).toBe("S");
      const mPlaced = updateMockWidgetPlacement(
        snapshot,
        ACTIVE_WIDGET_ID,
        { x: 0, y: 0, w: 4, h: 2 },
        false,
        emitSnapshot,
      );
      expect(mPlaced.widget.sizeHint).toBe("M");
      const lPlaced = updateMockWidgetPlacement(
        snapshot,
        ACTIVE_WIDGET_ID,
        { x: 0, y: 0, w: 4, h: 3 },
        false,
        emitSnapshot,
      );
      expect(lPlaced.widget.sizeHint).toBe("L");
      const xlPlaced = updateMockWidgetPlacement(
        snapshot,
        ACTIVE_WIDGET_ID,
        { x: 0, y: 0, w: 6, h: 4 },
        true,
        emitSnapshot,
      );
      expect(xlPlaced.widget.sizeHint).toBe("XL");
    }

    expect(() =>
      updateMockWidgetPlacement(
        snapshot,
        ACTIVE_WIDGET_ID,
        { x: -1, y: 0, w: 2, h: 2 },
        false,
        emitSnapshot,
      ),
    ).toThrow(BRIDGE_ERROR_MESSAGES.INVALID_GRID_PLACEMENT);

    expect(() =>
      updateMockWidgetPlacement(
        snapshot,
        MISSING_WIDGET_ID,
        { x: 0, y: 0, w: 2, h: 2 },
        false,
        emitSnapshot,
      ),
    ).toThrow(BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND);

    const lockedCollideSnap = cloneFixture();
    const second = lockedCollideSnap.widgets.find((w) => w.id === SECOND_WIDGET_ID);
    if (second !== undefined) {
      second.locked = true;
      expect(() =>
        updateMockWidgetPlacement(
          lockedCollideSnap,
          ACTIVE_WIDGET_ID,
          second.grid,
          false,
          emitSnapshot,
        ),
      ).toThrow(BRIDGE_ERROR_MESSAGES.LAYOUT_NO_SPACE);
    }

    const tinyReflowSnap = cloneFixture();
    tinyReflowSnap.grid = { ...tinyReflowSnap.grid, columns: 4, rows: 2 };
    const firstCard = structuredClone(tinyReflowSnap.widgets[0]);
    const secondCard = structuredClone(tinyReflowSnap.widgets[1]);
    if (firstCard !== undefined && secondCard !== undefined) {
      firstCard.grid = { x: 0, y: 0, w: 2, h: 2 };
      firstCard.locked = false;
      secondCard.grid = { x: 2, y: 0, w: 2, h: 2 };
      secondCard.locked = false;
      tinyReflowSnap.widgets = [firstCard, secondCard];
      expect(() =>
        updateMockWidgetPlacement(
          tinyReflowSnap,
          firstCard.id,
          { x: 1, y: 0, w: 2, h: 2 },
          false,
          emitSnapshot,
        ),
      ).toThrow(BRIDGE_ERROR_MESSAGES.LAYOUT_NO_SPACE);
    }
  });

  it("handles widget mutate, state, archive, restore, delete and preset export boundary checks", () => {
    const snapshot = cloneFixture();
    const sizes: Array<{ rect: GridRect; expected: string }> = [
      { rect: { x: 0, y: 0, w: 2, h: 2 }, expected: "S" },
      { rect: { x: 0, y: 0, w: 4, h: 2 }, expected: "M" },
      { rect: { x: 0, y: 0, w: 4, h: 3 }, expected: "L" },
      { rect: { x: 0, y: 0, w: 6, h: 4 }, expected: "XL" },
      { rect: { x: 0, y: 0, w: 3, h: 3 }, expected: "XL" },
    ];
    for (const item of sizes) {
      const res = mutateMockWidget(snapshot, ACTIVE_WIDGET_ID, true, item.rect);
      expect(res.widget.sizeHint).toBe(item.expected);
    }

    const updatedState = updateMockWidgetState(snapshot, ACTIVE_WIDGET_ID, { pinned: true });
    expect(updatedState.widgetId).toBe(ACTIVE_WIDGET_ID);

    archiveMockWidget(snapshot, ACTIVE_WIDGET_ID);
    expect(() => archiveMockWidget(snapshot, MISSING_WIDGET_ID)).toThrow(
      BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND,
    );

    const restored = restoreMockWidget(snapshot, ACTIVE_WIDGET_ID, true);
    expect(restored.widgetId).toBe(ACTIVE_WIDGET_ID);
    expect(() => restoreMockWidget(snapshot, MISSING_WIDGET_ID, false)).toThrow(
      BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND,
    );

    archiveMockWidget(snapshot, ACTIVE_WIDGET_ID);
    const fullSnap = cloneFixture();
    fullSnap.archivedWidgets = structuredClone(snapshot.archivedWidgets);
    fillSnapshotWithLockedWidgets(fullSnap);
    expect(() => restoreMockWidget(fullSnap, ACTIVE_WIDGET_ID, false)).toThrow(
      BRIDGE_ERROR_MESSAGES.LAYOUT_NO_SPACE,
    );

    deleteMockWidget(snapshot, ACTIVE_WIDGET_ID);
    deleteMockWidget(snapshot, SECOND_WIDGET_ID);
    expect(() => deleteMockWidget(snapshot, MISSING_WIDGET_ID)).toThrow(
      BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND,
    );

    const fresh = cloneFixture();
    expect(exportMockWidgetsPreset(fresh, {})).toEqual({ opened: true });
    expect(exportMockWidgetsPreset(fresh, { widgetIds: [ACTIVE_WIDGET_ID] })).toEqual({
      opened: true,
    });
    expect(() => exportMockWidgetsPreset(fresh, { widgetIds: [] })).toThrow(
      BRIDGE_ERROR_MESSAGES.INVALID_PRESET_WIDGET_IDS,
    );
    expect(() =>
      exportMockWidgetsPreset(fresh, { widgetIds: [ACTIVE_WIDGET_ID, ACTIVE_WIDGET_ID] }),
    ).toThrow(BRIDGE_ERROR_MESSAGES.INVALID_PRESET_WIDGET_IDS);
    expect(() => exportMockWidgetsPreset(fresh, { widgetIds: [""] })).toThrow(
      BRIDGE_ERROR_MESSAGES.INVALID_PRESET_WIDGET_IDS,
    );
    expect(() => exportMockWidgetsPreset(fresh, { widgetIds: [MISSING_WIDGET_ID] })).toThrow(
      BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND,
    );
  });
});

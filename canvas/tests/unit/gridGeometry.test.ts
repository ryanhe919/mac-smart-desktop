// 验证 gridGeometry 拖拽防压锁与尺寸预设同侧避中落位及无空位原位回退纯计算逻辑。
import type { GridRect, WidgetInstance } from "@bridge/types";
import {
  computeSizePresetGrid,
  computeSnappedMoveGrid,
  doGridRectsOverlap,
} from "@layout/gridGeometry";
import { describe, expect, it } from "vitest";
import { GRID_GEOMETRY_TEST_CONSTANTS as GC } from "./reflowAndBriefConstants";

/** 构造用于网格几何纯函数单元测试的最小合法速记组件实例。 */
function makeGridWidget(id: string, grid: GridRect, locked: boolean): WidgetInstance {
  return {
    id,
    title: id,
    source: "auto",
    status: "active",
    locked,
    sizeHint: "M",
    grid,
    priorityScore: 0.8,
    userPrompt: null,
    capabilities: { subscriptions: [], actions: [], storage: true },
    state: {},
    version: 1,
    createdAt: GC.BASE_TIMESTAMP_MS,
    updatedAt: GC.BASE_TIMESTAMP_MS,
    lastInteractedAt: GC.BASE_TIMESTAMP_MS,
    renderMode: "schema",
    spec: {
      schemaVersion: 1,
      template: "quick_note",
      config: { placeholder: "note", monospace: true, copyable: true },
    },
  };
}

describe("gridGeometry anchor-safe move and center-avoiding size preset calculations", () => {
  it("never overlaps locked widgets during computeSnappedMoveGrid and falls back to origin on full locked canvas", () => {
    const lockedTarget = makeGridWidget("w-locked-target", GC.LOCKED_TARGET_RECT, true);
    const lockedFillerA = makeGridWidget("w-fill-a", GC.FULL_FILLER_A, true);
    const lockedFillerB = makeGridWidget("w-fill-b", GC.FULL_FILLER_B, true);

    const moved = computeSnappedMoveGrid(
      GC.SMALL_ORIGIN_RECT,
      GC.DRAG_ONE_SLOT_RIGHT_PX,
      0,
      GC.METRICS,
      GC.DEFAULT_GRID,
      [lockedTarget, lockedFillerA, lockedFillerB],
    );
    expect(moved).toEqual(GC.SMALL_ORIGIN_RECT);
    expect(doGridRectsOverlap(moved, lockedTarget.grid)).toBe(false);
  });

  it("returns in-place L rect (8,0,4,3) when only unlocked neighbor sits beneath right-rail widget", () => {
    const target = makeGridWidget("w-right-top", GC.RIGHT_RAIL_M_RECT, false);
    const unlockedBelow = makeGridWidget("w-right-below", GC.RIGHT_RAIL_BELOW_RECT, false);

    const next = computeSizePresetGrid(target, GC.LARGE_PRESET, GC.DEFAULT_GRID, [unlockedBelow]);
    expect(next).toEqual(GC.RIGHT_RAIL_L_RECT);
  });

  it("stays on same right rail instead of teleporting to center when locked widget sits beneath", () => {
    const target = makeGridWidget("w-right-top", GC.RIGHT_RAIL_M_RECT, false);
    const lockedBelow = makeGridWidget("w-right-locked", GC.RIGHT_RAIL_BELOW_RECT, true);

    const next = computeSizePresetGrid(target, GC.LARGE_PRESET, GC.DEFAULT_GRID, [lockedBelow]);
    expect(next.x).toBe(GC.RIGHT_RAIL_X);
    expect(next.x).not.toBe(GC.CENTER_TELEPORT_X);
    expect(doGridRectsOverlap(next, lockedBelow.grid)).toBe(false);
  });

  it("returns original widget.grid when no legal non-overlapping slot exists for size preset", () => {
    const target = makeGridWidget("w-right-top", GC.RIGHT_RAIL_M_RECT, false);
    const lockedBelow = makeGridWidget("w-right-locked", GC.RIGHT_RAIL_BELOW_RECT, true);
    const lockedBottomRight = makeGridWidget("w-br", { x: 8, y: 4, w: 4, h: 4 }, true);
    const lockedLeftAndMid = makeGridWidget("w-lm", { x: 0, y: 0, w: 8, h: 8 }, true);

    const next = computeSizePresetGrid(target, GC.LARGE_PRESET, GC.DEFAULT_GRID, [
      lockedBelow,
      lockedBottomRight,
      lockedLeftAndMid,
    ]);
    expect(next).toEqual(target.grid);
  });
});

// 验证动态满画布缩放边界、跨邻居局部轻推与回退、XL 预设回显以及 Mock 提示词和四档面积推断。
import { updateMockWidgetPlacement } from "@bridge/mockLayoutOps";
import { resolveNewPromptSizeHint } from "@bridge/mockPromptOps";
import type { GridRect, SizeHint, StateSnapshot, WidgetInstance } from "@bridge/types";
import { computeSnappedResizeGrid, doGridRectsOverlap } from "@layout/gridGeometry";
import { resolveActiveSizeTier } from "@widgets/core/BaseWidgetTemplate";
import { SIZE_PRESET_GRID } from "@widgets/core/constants";
import {
  computeClampedResizePixels,
  resolveResizeBounds,
} from "@widgets/core/gesturePointerSession";
import { describe, expect, it } from "vitest";
import fixtureSnapshot from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { LARGE_WIDGET_UNIT_CONSTANTS as LC } from "./largeWidgetConstants";

/** 构造用于缩放与尺寸回显单元测试的最小合法速记小组件实例。 */
function makeUnitWidget(
  id: string,
  grid: GridRect,
  locked: boolean,
  sizeHint: SizeHint = "M",
): WidgetInstance {
  return {
    id,
    title: id,
    source: "user_prompt",
    status: "active",
    locked,
    sizeHint,
    grid,
    priorityScore: LC.DEFAULT_PRIORITY_SCORE,
    userPrompt: null,
    capabilities: { subscriptions: [], actions: [], storage: true },
    state: {},
    version: LC.DEFAULT_WIDGET_VERSION,
    createdAt: LC.BASE_TIMESTAMP_MS,
    updatedAt: LC.BASE_TIMESTAMP_MS,
    lastInteractedAt: LC.BASE_TIMESTAMP_MS,
    renderMode: "schema",
    spec: {
      schemaVersion: LC.DEFAULT_SCHEMA_VERSION,
      template: "quick_note",
      config: { placeholder: LC.DEFAULT_NOTE_PLACEHOLDER, monospace: true, copyable: true },
    },
  };
}

/** 构造给定尺寸的轻量 DOMRect 对象供像素钳位计算使用。 */
function makeStartRect(width: number, height: number): DOMRect {
  return {
    x: 0,
    y: 0,
    left: 0,
    top: 0,
    width,
    height,
    right: width,
    bottom: height,
    toJSON: () => ({}),
  };
}

describe("Large widget dynamic resize bounds, reflow fallback, XL presets, and mock inference", () => {
  it("resolves dynamic resize bounds matching grid.columns x grid.rows for standard and wide canvases", () => {
    expect(resolveResizeBounds(LC.STANDARD_GRID)).toEqual({
      minW: LC.MIN_SPAN,
      minH: LC.MIN_SPAN,
      maxW: LC.STANDARD_GRID.columns,
      maxH: LC.STANDARD_GRID.rows,
    });
    expect(resolveResizeBounds(LC.WIDE_GRID)).toEqual({
      minW: LC.MIN_SPAN,
      minH: LC.MIN_SPAN,
      maxW: LC.WIDE_GRID.columns,
      maxH: LC.WIDE_GRID.rows,
    });
  });

  it("allows computeClampedResizePixels and computeSnappedResizeGrid to resize from (0,0) to 8x6 and full 12x8", () => {
    const startRect = makeStartRect(LC.START_RECT_W_PX, LC.START_RECT_H_PX);
    const bounds = resolveResizeBounds(LC.STANDARD_GRID);

    const px8x6 = computeClampedResizePixels(
      startRect,
      LC.TARGET_8X6_DX,
      LC.TARGET_8X6_DY,
      LC.ORIGIN_RECT,
      LC.METRICS,
      LC.STANDARD_GRID,
    );
    expect(px8x6).toEqual({ width: LC.EXPECTED_8X6_PX_W, height: LC.EXPECTED_8X6_PX_H });

    const pxFull = computeClampedResizePixels(
      startRect,
      LC.OVERFLOW_DX,
      LC.OVERFLOW_DY,
      LC.ORIGIN_RECT,
      LC.METRICS,
      LC.STANDARD_GRID,
    );
    expect(pxFull).toEqual({ width: LC.EXPECTED_FULL_PX_W, height: LC.EXPECTED_FULL_PX_H });

    const snapped8x6 = computeSnappedResizeGrid(
      LC.ORIGIN_RECT,
      LC.TARGET_8X6_DX,
      LC.TARGET_8X6_DY,
      LC.METRICS,
      LC.STANDARD_GRID,
      [],
      bounds,
    );
    expect(snapped8x6).toEqual(LC.TARGET_8X6_RECT);

    const snappedFull = computeSnappedResizeGrid(
      LC.ORIGIN_RECT,
      LC.FULL_CANVAS_DX,
      LC.FULL_CANVAS_DY,
      LC.METRICS,
      LC.STANDARD_GRID,
      [],
      bounds,
    );
    expect(snappedFull).toEqual(LC.FULL_CANVAS_RECT);
  });

  it("allows crossing unlocked neighbor when reflowable, and falls back against locked anchor or no-space canvas", () => {
    const bounds = resolveResizeBounds(LC.STANDARD_GRID);
    const unlockedNeighbor = makeUnitWidget(
      LC.UNLOCKED_NEIGHBOR_ID,
      LC.NEIGHBOR_BLOCKING_RECT,
      false,
    );
    const crossed = computeSnappedResizeGrid(
      LC.ORIGIN_RECT,
      LC.TARGET_8X6_DX,
      LC.TARGET_8X6_DY,
      LC.METRICS,
      LC.STANDARD_GRID,
      [unlockedNeighbor],
      bounds,
    );
    expect(crossed).toEqual(LC.TARGET_8X6_RECT);

    const lockedNeighbor = makeUnitWidget(LC.LOCKED_NEIGHBOR_ID, LC.NEIGHBOR_BLOCKING_RECT, true);
    const blockedByLock = computeSnappedResizeGrid(
      LC.ORIGIN_RECT,
      LC.TARGET_8X6_DX,
      LC.TARGET_8X6_DY,
      LC.METRICS,
      LC.STANDARD_GRID,
      [lockedNeighbor],
      bounds,
    );
    expect(doGridRectsOverlap(blockedByLock, lockedNeighbor.grid)).toBe(false);
    expect(blockedByLock.w).toBe(LC.FALLBACK_LOCKED_MAX_W);
    expect(blockedByLock.h).toBe(LC.TARGET_8X6_RECT.h);

    const packedUnlocked = LC.FULL_PACKED_UNLOCKED_RECTS.map((rect, idx) =>
      makeUnitWidget(`${LC.PACKED_NEIGHBOR_ID_PREFIX}${idx}`, rect, false),
    );
    const blockedByNoSpace = computeSnappedResizeGrid(
      LC.ORIGIN_RECT,
      LC.TARGET_8X6_DX,
      LC.TARGET_8X6_DY,
      LC.METRICS,
      LC.STANDARD_GRID,
      packedUnlocked,
      bounds,
    );
    expect(blockedByNoSpace).toEqual(LC.ORIGIN_RECT);
    for (const neighbor of packedUnlocked) {
      expect(doGridRectsOverlap(blockedByNoSpace, neighbor.grid)).toBe(false);
    }
  });

  it("defines SIZE_PRESET_GRID.XL as 6x4 and resolves active size tier across all four presets and custom sizes", () => {
    expect(SIZE_PRESET_GRID.XL).toEqual({ w: LC.XL_PRESET_W, h: LC.XL_PRESET_H });
    for (const entry of LC.SIZE_TIER_PROBE_CASES) {
      const widget = makeUnitWidget(entry.id, entry.rect, false, entry.initialHint);
      expect(resolveActiveSizeTier(widget)).toBe(entry.expected);
    }
  });

  it("infers XL sizeHint from mock prompts and four-tier area boundaries in updateMockWidgetPlacement", () => {
    for (const prompt of LC.XL_PROMPTS) {
      expect(resolveNewPromptSizeHint(prompt)).toBe("XL");
    }
    expect(resolveNewPromptSizeHint(LC.COMPACT_PROMPT)).toBe("S");
    expect(resolveNewPromptSizeHint(LC.DEFAULT_PROMPT)).toBe("M");

    const baseSnapshot = structuredClone(fixtureSnapshot) as unknown as StateSnapshot;
    const soloWidget = makeUnitWidget(LC.AREA_PROBE_WIDGET_ID, LC.ORIGIN_RECT, false, "M");
    baseSnapshot.widgets = [soloWidget];
    for (const entry of LC.AREA_BOUNDARY_CASES) {
      const updated = updateMockWidgetPlacement(
        baseSnapshot,
        soloWidget.id,
        entry.rect,
        false,
        () => {},
      );
      expect(updated.widget.sizeHint).toBe(entry.expected);
    }
  });
});

// 验证 formatBriefFreshnessLabel 四档新鲜度文案与 ContextBriefWidget 紧凑两枚芯片及无重复 Key 渲染。
import type { ContextWorkstreamItem, SignalsMap, WidgetInstance } from "@bridge/types";
import { render } from "@testing-library/react";
import { formatBriefFreshnessLabel } from "@widgets/schema/ContextBriefParts";
import { ContextBriefWidget } from "@widgets/schema/ContextBriefWidget";
import { describe, expect, it, vi } from "vitest";
import fixtureJson from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { BRIEF_FRESHNESS_TEST_CONSTANTS as BC } from "./reflowAndBriefConstants";

/** 构造用于上下文简报紧凑渲染验证的深拷贝信号表与 4x2 组件实例。 */
function makeCompactBriefFixture(
  workstreams: ContextWorkstreamItem[],
  nowMs: number,
): { widget: WidgetInstance; signals: SignalsMap } {
  const cloned = structuredClone(fixtureJson) as {
    widgets: WidgetInstance[];
    signals: SignalsMap;
  };
  const briefWidget = cloned.widgets.find((item) => item.id === "w-context-brief");
  if (briefWidget === undefined) {
    throw new Error("Missing w-context-brief in shared fixture");
  }
  briefWidget.grid = { ...BC.COMPACT_GRID };
  cloned.signals["system.time"].now = nowMs;
  cloned.signals["context.brief"] = {
    summary: "聚焦 SmartDesktop 上下文简报去臃肿验收。",
    workstreams,
    sourceMode: "local_llm",
    generatedAt: nowMs - BC.FRESH_DELTA_MS,
  };
  return { widget: briefWidget, signals: cloned.signals };
}

describe("ContextBrief freshness labels and compact workstream cap", () => {
  it("formats same-day fresh, same-day stale, yesterday, and multi-day freshness labels accurately", () => {
    const nowMs = new Date(
      BC.NOW_LOCAL_YEAR,
      BC.NOW_LOCAL_MONTH,
      BC.NOW_LOCAL_DAY,
      BC.NOW_LOCAL_HOUR,
      BC.NOW_LOCAL_MINUTE,
      0,
    ).getTime();
    const yesterdayMs = new Date(
      BC.NOW_LOCAL_YEAR,
      BC.NOW_LOCAL_MONTH,
      BC.YESTERDAY_DAY,
      BC.YESTERDAY_HOUR,
      BC.YESTERDAY_MINUTE,
      0,
    ).getTime();
    const multiDayMs = new Date(
      BC.NOW_LOCAL_YEAR,
      BC.NOW_LOCAL_MONTH,
      BC.MULTIDAY_DAY,
      BC.MULTIDAY_HOUR,
      BC.MULTIDAY_MINUTE,
      0,
    ).getTime();

    expect(formatBriefFreshnessLabel(nowMs - BC.FRESH_DELTA_MS, nowMs)).toBe(
      BC.EXPECTED_FRESH_LABEL,
    );
    expect(formatBriefFreshnessLabel(nowMs - BC.STALE_DELTA_MS, nowMs)).toBe(
      BC.EXPECTED_STALE_LABEL,
    );
    expect(formatBriefFreshnessLabel(yesterdayMs, nowMs)).toBe(BC.EXPECTED_YESTERDAY_LABEL);
    expect(formatBriefFreshnessLabel(multiDayMs, nowMs)).toBe(BC.EXPECTED_MULTIDAY_LABEL);
  });

  it("caps 4x2 compact card to two workstream chips, reports total 3 条主线, and avoids duplicate React keys", () => {
    const nowMs = new Date(
      BC.NOW_LOCAL_YEAR,
      BC.NOW_LOCAL_MONTH,
      BC.NOW_LOCAL_DAY,
      BC.NOW_LOCAL_HOUR,
      BC.NOW_LOCAL_MINUTE,
      0,
    ).getTime();
    const duplicateWorkstreams: ContextWorkstreamItem[] = [
      {
        title: BC.DUPLICATE_STREAM_TITLE,
        detail: "分支 feat/a",
        projectId: "proj-smartdesktop",
        filePath: null,
      },
      {
        title: BC.DUPLICATE_STREAM_TITLE,
        detail: "分支 feat/b",
        projectId: null,
        filePath: "/tmp/b.md",
      },
      { title: "Third Stream", detail: "应被紧凑卡片裁剪", projectId: null, filePath: null },
    ];
    const { widget, signals } = makeCompactBriefFixture(duplicateWorkstreams, nowMs);
    const consoleErrorSpy = vi.spyOn(console, "error").mockImplementation(() => undefined);
    try {
      const template = new ContextBriefWidget();
      const { container } = render(
        template.renderBody({
          widget,
          signals,
          isEditing: false,
          invokeAction: vi.fn().mockResolvedValue(undefined),
          updateState: vi.fn().mockResolvedValue(undefined),
          refreshSignals: vi.fn().mockResolvedValue(undefined),
        }),
      );

      const chips = container.querySelectorAll("button[data-menu-item-id]");
      expect(chips.length).toBe(BC.EXPECTED_COMPACT_CHIP_COUNT);
      expect(container.textContent).toContain(BC.EXPECTED_COMPACT_META_TEXT);
      expect(container.textContent).not.toContain("Third Stream");
      const keyWarnings = consoleErrorSpy.mock.calls.filter((args) =>
        args.some((arg) => typeof arg === "string" && BC.REACT_KEY_WARNING_PATTERN.test(arg)),
      );
      expect(keyWarnings).toHaveLength(0);
    } finally {
      consoleErrorSpy.mockRestore();
    }
  });
});

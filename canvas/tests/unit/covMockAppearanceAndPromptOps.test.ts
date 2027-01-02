// 覆盖 Mock 外观控制、Prompt 自然语言生成、原位微调与模板构造全分支及负向边界。
import {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_MESSAGES,
  type StateSnapshot,
  type WidgetAppearance,
  type WidgetPickBackdropAssetParams,
} from "@bridge/index";
import { createMockAppearanceController } from "@bridge/mockAppearanceOps";
import {
  allocateMockPromptSlot,
  derivePromptTitle,
  resolveNewPromptSizeHint,
  submitMockPrompt,
} from "@bridge/mockPromptOps";
import {
  buildMockAnalogClockHtml,
  buildMockBlocksSpec,
  buildMockSandboxHtml,
  computeDeterministicHex64,
  escapeHtml,
} from "@bridge/mockPromptTemplates";
import { describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";

const ACTIVE_WIDGET_ID = "w-project-pods"; // 夹具内首个活跃小组件编号
const QUICK_NOTE_ID = "w-quick-note"; // 夹具内速记便签小组件编号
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

describe("mockAppearanceOps updateAppearance and pickBackdropAsset branches", () => {
  it("supports single update, applyToAll, setAsDefault, reset null and rejects invalid inputs", () => {
    const snapshot = cloneFixture();
    const onChanged = vi.fn();
    const controller = createMockAppearanceController(snapshot, onChanged);
    expect(controller.getDefaultAppearance()).toBeNull();

    const validAppearance: WidgetAppearance = { preset: "tinted_frost", inkMode: "auto" };
    const single = controller.updateAppearance({
      widgetId: ACTIVE_WIDGET_ID,
      appearance: validAppearance,
      setAsDefault: true,
    });
    expect(single.widget.appearance).toEqual(validAppearance);
    expect(controller.getDefaultAppearance()).toEqual(validAppearance);

    const all = controller.updateAppearance({
      widgetId: ACTIVE_WIDGET_ID,
      appearance: null,
      applyToAll: true,
      setAsDefault: true,
    });
    expect(all.snapshot.widgets.every((w) => w.appearance === null)).toBe(true);
    expect(controller.getDefaultAppearance()).toBeNull();

    expect(() =>
      controller.updateAppearance({ widgetId: MISSING_WIDGET_ID, appearance: null }),
    ).toThrow(BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND);

    expect(() =>
      controller.updateAppearance({
        widgetId: ACTIVE_WIDGET_ID,
        appearance: { preset: "not_a_preset" } as unknown as WidgetAppearance,
      }),
    ).toThrow(BRIDGE_ERROR_MESSAGES.INVALID_APPEARANCE);
  });

  it("picks file_picker cycling assets, matches AI prompt keywords and rejects bad mode or blur", () => {
    const snapshot = cloneFixture();
    const onChanged = vi.fn();
    const controller = createMockAppearanceController(snapshot, onChanged);

    const warm = controller.pickBackdropAsset({
      widgetId: ACTIVE_WIDGET_ID,
      mode: "ai_generate",
      prompt: "暖色落日黄昏",
      blurRadiusPx: 18,
    });
    expect(warm.assetRef).toBe("sunset_silk");

    const aurora = controller.pickBackdropAsset({
      widgetId: ACTIVE_WIDGET_ID,
      mode: "ai_generate",
      prompt: "极光森林青绿",
    });
    expect(aurora.assetRef).toBe("aurora_fjord");

    const bright = controller.pickBackdropAsset({
      widgetId: ACTIVE_WIDGET_ID,
      mode: "ai_generate",
      prompt: "清晨薄雾雪景",
    });
    expect(bright.assetRef).toBe("nordic_mist");

    const genericAi = controller.pickBackdropAsset({
      widgetId: ACTIVE_WIDGET_ID,
      mode: "ai_generate",
      prompt: "cyberpunk skyline",
    });
    expect(genericAi.assetRef).toBe("kyoto_rain");

    const filePick = controller.pickBackdropAsset({
      widgetId: ACTIVE_WIDGET_ID,
      mode: "file_picker",
    });
    expect(filePick.cancelled).toBe(false);
    expect(filePick.widget?.appearance?.backdrop?.image?.source).toBe("user_file");

    expect(() =>
      controller.pickBackdropAsset({
        widgetId: ACTIVE_WIDGET_ID,
        mode: "invalid_mode" as unknown as WidgetPickBackdropAssetParams["mode"],
      }),
    ).toThrow(BRIDGE_ERROR_MESSAGES.INVALID_APPEARANCE);

    expect(() =>
      controller.pickBackdropAsset({
        widgetId: ACTIVE_WIDGET_ID,
        mode: "file_picker",
        blurRadiusPx: BRIDGE_CONSTANTS.MAX_BLUR_RADIUS_PX + 5,
      }),
    ).toThrow(BRIDGE_ERROR_MESSAGES.INVALID_APPEARANCE);

    expect(() =>
      controller.pickBackdropAsset({
        widgetId: ACTIVE_WIDGET_ID,
        mode: "file_picker",
        blurRadiusPx: Number.NaN,
      }),
    ).toThrow(BRIDGE_ERROR_MESSAGES.INVALID_APPEARANCE);
  });
});

describe("mockPromptOps and mockPromptTemplates generation, tweaking and eviction", () => {
  it("formats templates, titles and size hints deterministically", () => {
    expect(escapeHtml(`<a href="x">'&'</a>`)).toBe(
      "&lt;a href=&quot;x&quot;&gt;&#39;&amp;&#39;&lt;/a&gt;",
    );
    expect(computeDeterministicHex64("abc")).toMatch(/^[a-f0-9]{64}$/);
    expect(buildMockSandboxHtml("测试", "倒计时", TEST_TS)).toContain("window.SmartDesktop");
    expect(buildMockAnalogClockHtml("时钟")).toContain("sd-clock-digital");
    expect(buildMockBlocksSpec("标题", "内容").template).toBe("blocks");

    expect(derivePromptTitle("请帮我！！", "默认标题")).toBe("默认标题");
    expect(
      derivePromptTitle("创建一个非常非常非常非常非常非常非常长的标题文本", "兜底").length,
    ).toBe(BRIDGE_CONSTANTS.MOCK_PROMPT_MAX_TITLE_LENGTH);
    expect(resolveNewPromptSizeHint("新建速记便签")).toBe("S");
    expect(resolveNewPromptSizeHint("做一个倒计时")).toBe("S");
    expect(resolveNewPromptSizeHint("新建一个全屏大型看板")).toBe("XL");
    expect(resolveNewPromptSizeHint("做一个普通卡片")).toBe("M");
  });

  it("handles prompt validation, creation variants, in-place tweaks, eviction and LAYOUT_NO_SPACE", () => {
    const snapshot = cloneFixture();
    const emit = vi.fn();

    expect(() => submitMockPrompt(snapshot, { prompt: "   " }, emit, 1)).toThrow(
      BRIDGE_ERROR_MESSAGES.INVALID_PROMPT,
    );
    expect(() =>
      submitMockPrompt(
        snapshot,
        { prompt: "a".repeat(BRIDGE_CONSTANTS.MAX_PROMPT_LENGTH + 1) },
        emit,
        1,
      ),
    ).toThrow(BRIDGE_ERROR_MESSAGES.INVALID_PROMPT);

    const noteCreated = submitMockPrompt(snapshot, { prompt: "新建备忘便签" }, emit, 1);
    expect(noteCreated.widgetId).toBe("w-prompt-1");

    const blocksCreated = submitMockPrompt(snapshot, { prompt: "生成一个任务概览面板" }, emit, 2);
    const sandboxCreated = submitMockPrompt(snapshot, { prompt: "做一个发布倒计时" }, emit, 3);
    const beautifyRes = submitMockPrompt(snapshot, { prompt: "帮我美化整个桌面布局" }, emit, 4);
    expect(beautifyRes.widgetId).toBe(BRIDGE_CONSTANTS.LAYOUT_PLAN_WIDGET_ID);

    const tweakedSandbox = submitMockPrompt(
      snapshot,
      { prompt: "改为冲刺倒计时", targetWidgetId: sandboxCreated.widgetId },
      emit,
      5,
    );
    expect(tweakedSandbox.widgetId).toBe(sandboxCreated.widgetId);

    submitMockPrompt(snapshot, { prompt: "改为代码便签", targetWidgetId: QUICK_NOTE_ID }, emit, 6);
    submitMockPrompt(
      snapshot,
      { prompt: "改为新的看板描述", targetWidgetId: blocksCreated.widgetId },
      emit,
      7,
    );
    submitMockPrompt(
      snapshot,
      { prompt: "微调项目卡片", targetWidgetId: ACTIVE_WIDGET_ID },
      emit,
      8,
    );

    expect(() =>
      submitMockPrompt(snapshot, { prompt: "微调", targetWidgetId: MISSING_WIDGET_ID }, emit, 9),
    ).toThrow(BRIDGE_ERROR_MESSAGES.WIDGET_NOT_FOUND);
    expect(snapshot.plannerStatus.state).toBe("error");

    const evictSnap = cloneFixture();
    evictSnap.grid = { ...evictSnap.grid, columns: 4, rows: 2 };
    const firstForEvict = evictSnap.widgets[0];
    if (firstForEvict !== undefined) {
      evictSnap.widgets = [
        {
          ...structuredClone(firstForEvict),
          id: "w-evict-me",
          locked: false,
          grid: { x: 0, y: 0, w: 4, h: 2 },
        },
      ];
    }
    const afterEvict = submitMockPrompt(evictSnap, { prompt: "新建一个日程卡片" }, emit, 10);
    expect(afterEvict.snapshot.archivedWidgets.some((w) => w.id === "w-evict-me")).toBe(true);

    const fullSnap = cloneFixture();
    fillSnapshotWithLockedWidgets(fullSnap);
    expect(() => submitMockPrompt(fullSnap, { prompt: "新建一个日程卡片" }, emit, 11)).toThrow(
      BRIDGE_ERROR_MESSAGES.LAYOUT_NO_SPACE,
    );
    expect(fullSnap.plannerStatus.errorCode).toBe("LAYOUT_NO_SPACE");

    const largeSlotSnap = cloneFixture();
    const lAlloc = allocateMockPromptSlot(largeSlotSnap, "L");
    expect(lAlloc.grid.w).toBe(BRIDGE_CONSTANTS.SIZE_L_GRID_W);
    expect(lAlloc.grid.h).toBe(BRIDGE_CONSTANTS.SIZE_L_GRID_H);
    const xlAlloc = allocateMockPromptSlot(largeSlotSnap, "XL");
    expect(xlAlloc.grid.w).toBe(BRIDGE_CONSTANTS.SIZE_XL_GRID_W);
    const rustPrompt = submitMockPrompt(largeSlotSnap, { prompt: "监控 CPU 与温度" }, emit, 12);
    expect(rustPrompt.widgetId).toContain(BRIDGE_CONSTANTS.MOCK_PLUGIN_WIDGET_PREFIX);
  });
});

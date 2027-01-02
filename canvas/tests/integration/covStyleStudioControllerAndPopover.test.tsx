// 覆盖 useStyleStudioController 防抖落盘/异常恢复与 StyleStudioPopover 页签/退场动画测试。
import type {
  StateSnapshot,
  WidgetAppearance,
  WidgetInstance,
  WidgetPickBackdropAssetParams,
  WidgetPickBackdropAssetResult,
  WidgetUpdateAppearanceParams,
  WidgetUpdateAppearanceResult,
} from "@bridge/types";
import { StyleStudioPopover } from "@features/style-studio/StyleStudioPopover";
import { STYLE_STUDIO_CONSTANTS as C } from "@features/style-studio/constants";
import {
  type StyleStudioControllerDeps,
  useStyleStudioController,
} from "@features/style-studio/useStyleStudioController";
import { act, cleanup, fireEvent, render, renderHook, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import desktopSnapshotFixture from "../../../shared/fixtures/desktop-snapshot.fixture.json";
import { makeTestSchemaWidget, makeTestTheme } from "./covTestFixtures";

const TEST_WIDGET_A_ID = "studio-widget-a"; // 主测小组件标识
const TEST_WIDGET_B_ID = "studio-widget-b"; // 批量应用副测小组件标识
const MISSING_WIDGET_ID = "studio-widget-missing"; // 不存在的目标小组件标识
const AI_PROMPT_TRIMMED = "雨夜东京霓虹散景"; // AI 氛围图提示词
const UNKNOWN_PRESET_ID = "custom_unknown_preset"; // 未注册预设标识以覆盖回退标签分支
const SAMPLE_BLUR_PX = 28; // 测试模糊度滑块像素值
const DARK_THEME = makeTestTheme(); // 暗色常规动效系统主题测试夹具
const SAMPLE_SNAPSHOT = structuredClone(desktopSnapshotFixture as StateSnapshot); // 外观更新返回结果测试快照

/** 构造用于样式工坊测试的最小内置小组件实例。 */
function makeWidget(id: string, title: string, appearance?: WidgetAppearance): WidgetInstance {
  return makeTestSchemaWidget({
    id,
    title,
    appearance: appearance ?? null,
    spec: {
      schemaVersion: 1,
      template: "quick_note",
      config: { placeholder: "note", monospace: false, copyable: true },
    },
  });
}

/** 构造样式工坊控制器全部依赖桩函数集合。 */
function makeControllerDeps(overrides?: Partial<StyleStudioControllerDeps>) {
  const widgetA = makeWidget(TEST_WIDGET_A_ID, "快速便签", {
    preset: "liquid_glass",
  });
  const widgetB = makeWidget(TEST_WIDGET_B_ID, "服务端口");
  const deps: StyleStudioControllerDeps = {
    widget: widgetA,
    widgets: [widgetA, widgetB],
    onSetPreview: vi.fn(),
    onClearPreview: vi.fn(),
    onUpdateAppearance: vi
      .fn<(p: WidgetUpdateAppearanceParams) => Promise<WidgetUpdateAppearanceResult | null>>()
      .mockResolvedValue({ widget: widgetA, snapshot: SAMPLE_SNAPSHOT }),
    onPickBackdropAsset: vi
      .fn<(p: WidgetPickBackdropAssetParams) => Promise<WidgetPickBackdropAssetResult | null>>()
      .mockResolvedValue({
        cancelled: false,
        assetRef: "picked-asset",
        dominantColor: "#112233",
        avgLuminance: 0.25,
        p90Luminance: 0.45,
      }),
    onBatchApplied: vi.fn(),
    onNotifyToast: vi.fn(),
    onClose: vi.fn(),
    ...overrides,
  };
  return deps;
}

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe("useStyleStudioController 防抖落盘、异步错误恢复与批量/默认反馈测试", () => {
  it("滑块防抖合并连续更新、立即提交取消挂起定时、卸载自动冲刷未落盘变更", () => {
    vi.useFakeTimers();
    const deps = makeControllerDeps();
    const { result, unmount } = renderHook(() =>
      useStyleStudioController(deps, { preset: "liquid_glass" }, "liquid_glass"),
    );

    act(() => {
      result.current.handlePreviewSlider({ preset: "frosted_photo" }, true);
      result.current.handlePreviewSlider({ preset: "aurora_mesh" }, false);
    });
    expect(deps.onSetPreview).toHaveBeenCalledTimes(2);
    expect(deps.onUpdateAppearance).not.toHaveBeenCalled();

    act(() => {
      vi.advanceTimersByTime(C.SLIDER_DEBOUNCE_MS);
    });
    expect(deps.onUpdateAppearance).toHaveBeenCalledTimes(1);
    expect(deps.onUpdateAppearance).toHaveBeenLastCalledWith({
      widgetId: TEST_WIDGET_A_ID,
      appearance: { preset: "aurora_mesh" },
    });

    act(() => {
      result.current.handlePreviewSlider({ preset: "warm_paper" }, true);
      result.current.handleCommitChange({ preset: "editorial_mono" });
    });
    expect(deps.onUpdateAppearance).toHaveBeenCalledTimes(2);
    act(() => {
      vi.advanceTimersByTime(C.SLIDER_DEBOUNCE_MS);
    });
    expect(deps.onUpdateAppearance).toHaveBeenCalledTimes(2);

    act(() => {
      result.current.handlePreviewSlider({ preset: "neon_telemetry" }, false);
    });
    unmount();
    expect(deps.onUpdateAppearance).toHaveBeenCalledTimes(3);
    expect(deps.onUpdateAppearance).toHaveBeenLastCalledWith({
      widgetId: TEST_WIDGET_A_ID,
      appearance: { preset: "neon_telemetry" },
    });
  });

  it("选图与 AI 生图在成功与异常拒绝时均正确复位忙态，批量应用与设为默认区分成功/null 返回", async () => {
    const failingPick = vi
      .fn<(p: WidgetPickBackdropAssetParams) => Promise<WidgetPickBackdropAssetResult | null>>()
      .mockRejectedValueOnce(new Error("picker failed"))
      .mockRejectedValueOnce(new Error("ai failed"));
    const sampleWidget = makeWidget(TEST_WIDGET_A_ID, "快速便签");
    const updateMock = vi
      .fn<(p: WidgetUpdateAppearanceParams) => Promise<WidgetUpdateAppearanceResult | null>>()
      .mockResolvedValueOnce({
        widget: sampleWidget,
        snapshot: SAMPLE_SNAPSHOT,
      })
      .mockResolvedValueOnce(null)
      .mockResolvedValueOnce({
        widget: sampleWidget,
        snapshot: SAMPLE_SNAPSHOT,
      })
      .mockResolvedValueOnce(null);
    const deps = makeControllerDeps({
      onPickBackdropAsset: failingPick,
      onUpdateAppearance: updateMock,
    });

    const { result } = renderHook(() =>
      useStyleStudioController(deps, { preset: "tinted_frost" }, UNKNOWN_PRESET_ID),
    );

    await expect(
      act(async () => {
        await result.current.handlePickLocalFile(SAMPLE_BLUR_PX);
      }),
    ).rejects.toThrow("picker failed");
    expect(result.current.isPickingFile).toBe(false);

    await expect(
      act(async () => {
        await result.current.handleGenerateAiBackdrop(AI_PROMPT_TRIMMED, SAMPLE_BLUR_PX);
      }),
    ).rejects.toThrow("ai failed");
    expect(result.current.isGeneratingAi).toBe(false);

    await act(async () => {
      result.current.handleApplyAll();
      await Promise.resolve();
    });
    expect(deps.onBatchApplied).toHaveBeenCalledWith(UNKNOWN_PRESET_ID, 2, {
      [TEST_WIDGET_A_ID]: { preset: "liquid_glass" },
      [TEST_WIDGET_B_ID]: null,
    });

    await act(async () => {
      result.current.handleApplyAll();
      await Promise.resolve();
    });
    expect(deps.onBatchApplied).toHaveBeenCalledTimes(1);
    expect(deps.onNotifyToast).toHaveBeenCalledWith(C.UPDATE_FAILED_TOAST);

    await act(async () => {
      result.current.handleSetDefault();
      await Promise.resolve();
    });
    expect(deps.onNotifyToast).toHaveBeenLastCalledWith(C.APPLIED_DEFAULT_TOAST);

    await act(async () => {
      result.current.handleSetDefault();
      await Promise.resolve();
    });
    expect(deps.onNotifyToast).toHaveBeenCalledTimes(3);
    expect(deps.onNotifyToast).toHaveBeenLastCalledWith(C.UPDATE_FAILED_TOAST);

    act(() => {
      result.current.handleDone();
    });
    expect(deps.onClearPreview).toHaveBeenCalledWith(TEST_WIDGET_A_ID);
    expect(deps.onClose).toHaveBeenCalledTimes(1);
  });
});

describe("StyleStudioPopover 空态、三页签切换、重置、选图/生图与对称退场动画测试", () => {
  it("空状态或找不到目标小组件返回 null，打开后支持切换页签、选图生图、重置关闭及退场卸载", () => {
    vi.useFakeTimers();
    const deps = makeControllerDeps();
    const onSyncHitRegions = vi.fn();
    const baseProps = {
      widgets: deps.widgets,
      theme: DARK_THEME,
      previewAppearances: {
        [TEST_WIDGET_A_ID]: {
          appearance: { preset: "warm_paper" as const },
          isBlurPreviewing: false,
        },
      },
      onSetPreview: deps.onSetPreview,
      onClearPreview: deps.onClearPreview,
      onUpdateAppearance: deps.onUpdateAppearance,
      onPickBackdropAsset: deps.onPickBackdropAsset,
      onBatchApplied: deps.onBatchApplied,
      onNotifyToast: deps.onNotifyToast,
      onSyncHitRegions,
      onClose: deps.onClose,
    };

    const { rerender } = render(<StyleStudioPopover {...baseProps} studioState={null} />);
    expect(screen.queryByRole("dialog")).toBeNull();

    rerender(
      <StyleStudioPopover
        {...baseProps}
        studioState={{ widgetId: MISSING_WIDGET_ID, initialTab: "style" }}
      />,
    );
    expect(screen.queryByRole("dialog")).toBeNull();

    rerender(
      <StyleStudioPopover
        {...baseProps}
        studioState={{ widgetId: TEST_WIDGET_A_ID, initialTab: "style" }}
      />,
    );
    expect(screen.getByRole("dialog", { name: C.PANEL_ARIA_LABEL })).toBeTruthy();

    fireEvent.click(screen.getByRole("tab", { name: "背景图" }));
    expect(screen.getByLabelText(C.BLUR_SLIDER_LABEL)).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: C.PICK_FILE_LABEL }));
    const aiInput = screen.getByLabelText(C.AI_PROMPT_PLACEHOLDER);
    fireEvent.change(aiInput, { target: { value: AI_PROMPT_TRIMMED } });
    const aiForm = aiInput.closest("form");
    if (aiForm !== null) {
      fireEvent.submit(aiForm);
    }

    fireEvent.click(screen.getByRole("tab", { name: "微效" }));
    expect(screen.getByRole("switch", { name: C.TOGGLE_EYEBROW_LABEL })).toBeTruthy();

    fireEvent.click(screen.getByRole("button", { name: C.RESET_BUTTON_LABEL }));
    expect(deps.onUpdateAppearance).toHaveBeenCalledWith({
      widgetId: TEST_WIDGET_A_ID,
      appearance: null,
    });

    fireEvent.click(screen.getByRole("button", { name: C.CLOSE_ARIA_LABEL }));
    expect(deps.onClose).toHaveBeenCalledTimes(1);

    rerender(<StyleStudioPopover {...baseProps} studioState={null} />);
    const exitingEl = document.querySelector<HTMLElement>('[data-style-studio="true"]');
    expect(exitingEl).not.toBeNull();
    expect(exitingEl?.getAttribute("aria-hidden")).toBe("true");
    expect(exitingEl?.className).toContain("sd-style-studio--exiting");

    act(() => {
      vi.advanceTimersByTime(C.EXIT_DURATION_MS + 20);
    });
    expect(document.querySelector('[data-style-studio="true"]')).toBeNull();
  });
});

// 覆盖 StyleStudioBackdropTab 内置氛围图、滑块、护盾、焦点九宫格、本地选图与 AI 生图测试。
import { BUILTIN_BACKDROPS } from "@design-system/builtinBackdrops";
import { StyleBackdropTab } from "@features/style-studio/StyleStudioBackdropTab";
import {
  STYLE_STUDIO_CONSTANTS as C,
  FOCAL_GRID_POINTS,
  INK_MODE_OPTIONS,
  SCRIM_STRENGTH_OPTIONS,
} from "@features/style-studio/constants";
import { cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

const AI_PROMPT_RAW = "  雨夜东京霓虹散景  "; // 含首尾空格的 AI 氛围图提示词
const AI_PROMPT_TRIMMED = "雨夜东京霓虹散景"; // 裁剪后的 AI 氛围图提示词
const SAMPLE_BLUR_PX = 28; // 测试模糊度滑块像素值
const SAMPLE_OPACITY_PCT = 80; // 测试通透度滑块百分比值
const SAMPLE_VIGNETTE_PCT = 45; // 测试暗角滑块百分比值

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("StyleStudioBackdropTab 全控件、无图补齐与忙态边界测试", () => {
  it("无图状态下调节滑块、护盾、焦点九宫格与墨水极性自动挂载首张内置图", () => {
    const onPreview = vi.fn();
    const onCommit = vi.fn();
    const onPick = vi.fn();
    const onGenerate = vi.fn();

    render(
      <StyleBackdropTab
        appearance={{ preset: "liquid_glass" }}
        scrimGuardrailActive={true}
        isPickingFile={false}
        isGeneratingAi={false}
        onPreviewSlider={onPreview}
        onCommitChange={onCommit}
        onPickLocalFile={onPick}
        onGenerateAiBackdrop={onGenerate}
      />,
    );

    expect(screen.getByText(C.SCRIM_GUARDRAIL_TEXT)).toBeTruthy();

    fireEvent.change(screen.getByLabelText(C.BLUR_SLIDER_LABEL), {
      target: { value: String(SAMPLE_BLUR_PX) },
    });
    expect(onPreview).toHaveBeenLastCalledWith(
      expect.objectContaining({
        preset: "frosted_photo",
        backdrop: expect.objectContaining({
          kind: "image",
          image: expect.objectContaining({ blurRadiusPx: SAMPLE_BLUR_PX }),
        }),
      }),
      true,
    );

    fireEvent.change(screen.getByLabelText(C.OPACITY_SLIDER_LABEL), {
      target: { value: String(SAMPLE_OPACITY_PCT) },
    });
    expect(onPreview).toHaveBeenLastCalledWith(
      expect.objectContaining({
        backdrop: expect.objectContaining({
          image: expect.objectContaining({ opacity: 0.8 }),
        }),
      }),
      false,
    );

    fireEvent.change(screen.getByLabelText(C.VIGNETTE_SLIDER_LABEL), {
      target: { value: String(SAMPLE_VIGNETTE_PCT) },
    });
    expect(onPreview).toHaveBeenLastCalledWith(
      expect.objectContaining({
        backdrop: expect.objectContaining({
          image: expect.objectContaining({ vignette: 0.45 }),
        }),
      }),
      false,
    );

    const scrimGroup = screen.getByRole("group", {
      name: C.SCRIM_SECTION_LABEL,
    });
    for (const opt of SCRIM_STRENGTH_OPTIONS) {
      fireEvent.click(within(scrimGroup).getByRole("button", { name: opt.label }));
      expect(onCommit).toHaveBeenLastCalledWith(
        expect.objectContaining({
          backdrop: expect.objectContaining({
            image: expect.objectContaining({ scrimStrength: opt.value }),
          }),
        }),
      );
    }

    const firstFocal = FOCAL_GRID_POINTS[0];
    if (firstFocal !== undefined) {
      fireEvent.click(screen.getByRole("button", { name: firstFocal.label }));
      expect(onCommit).toHaveBeenLastCalledWith(
        expect.objectContaining({
          backdrop: expect.objectContaining({
            image: expect.objectContaining({
              focalPoint: { x: firstFocal.x, y: firstFocal.y },
            }),
          }),
        }),
      );
    }

    for (const opt of INK_MODE_OPTIONS) {
      const buttons = screen.getAllByRole("button", { name: opt.label });
      const target = buttons[buttons.length - 1];
      if (target !== undefined) {
        fireEvent.click(target);
      }
      expect(onCommit).toHaveBeenLastCalledWith(expect.objectContaining({ inkMode: opt.value }));
    }
  });

  it("内置氛围图切换、本地选图、AI 生图空输入拦截、有效提交及忙态禁用全部生效", () => {
    const onPreview = vi.fn();
    const onCommit = vi.fn();
    const onPick = vi.fn();
    const onGenerate = vi.fn();
    const secondBuiltin = BUILTIN_BACKDROPS[1];

    const { rerender } = render(
      <StyleBackdropTab
        appearance={{
          preset: "frosted_photo",
          backdrop: {
            kind: "image",
            image: {
              source: "builtin",
              assetRef: BUILTIN_BACKDROPS[0]?.id ?? "mist",
              focalPoint: { x: 20, y: 20 },
              blurRadiusPx: 14,
              opacity: 0.65,
              scrimStrength: "light",
              scrimOpacityFloor: 0.3,
              vignette: 0.25,
              prompt: "",
            },
          },
        }}
        scrimGuardrailActive={false}
        isPickingFile={false}
        isGeneratingAi={false}
        onPreviewSlider={onPreview}
        onCommitChange={onCommit}
        onPickLocalFile={onPick}
        onGenerateAiBackdrop={onGenerate}
      />,
    );

    expect(screen.queryByText(C.SCRIM_GUARDRAIL_TEXT)).toBeNull();
    if (secondBuiltin !== undefined) {
      fireEvent.click(screen.getByRole("button", { name: secondBuiltin.label }));
      expect(onCommit).toHaveBeenLastCalledWith(
        expect.objectContaining({
          backdrop: expect.objectContaining({
            image: expect.objectContaining({
              assetRef: secondBuiltin.id,
              blurRadiusPx: 14,
              focalPoint: { x: 20, y: 20 },
            }),
          }),
        }),
      );
    }

    fireEvent.click(screen.getByRole("button", { name: C.PICK_FILE_LABEL }));
    expect(onPick).toHaveBeenCalledWith(14);

    const input = screen.getByLabelText(C.AI_PROMPT_PLACEHOLDER);
    const form = input.closest("form");
    expect(form).not.toBeNull();
    fireEvent.change(input, { target: { value: "   " } });
    if (form !== null) {
      fireEvent.submit(form);
    }
    expect(onGenerate).not.toHaveBeenCalled();

    fireEvent.change(input, { target: { value: AI_PROMPT_RAW } });
    if (form !== null) {
      fireEvent.submit(form);
    }
    expect(onGenerate).toHaveBeenCalledWith(AI_PROMPT_TRIMMED, 14);

    rerender(
      <StyleBackdropTab
        appearance={{ preset: "liquid_glass" }}
        scrimGuardrailActive={false}
        isPickingFile={true}
        isGeneratingAi={false}
        onPreviewSlider={onPreview}
        onCommitChange={onCommit}
        onPickLocalFile={onPick}
        onGenerateAiBackdrop={onGenerate}
      />,
    );
    expect(
      (
        screen.getByRole("button", {
          name: C.PICK_FILE_BUSY_LABEL,
        }) as HTMLButtonElement
      ).disabled,
    ).toBe(true);
    if (form !== null) {
      fireEvent.submit(form);
    }
    expect(onGenerate).toHaveBeenCalledTimes(1);

    rerender(
      <StyleBackdropTab
        appearance={{ preset: "liquid_glass" }}
        scrimGuardrailActive={false}
        isPickingFile={false}
        isGeneratingAi={true}
        onPreviewSlider={onPreview}
        onCommitChange={onCommit}
        onPickLocalFile={onPick}
        onGenerateAiBackdrop={onGenerate}
      />,
    );
    expect(
      (
        screen.getByRole("button", {
          name: C.AI_GENERATING_LABEL,
        }) as HTMLButtonElement
      ).disabled,
    ).toBe(true);
  });
});

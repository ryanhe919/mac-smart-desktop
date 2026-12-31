// 渲染样式工坊的「背景图」页签：本地选图、AI 生图、12 张内置氛围图、光学滑块与安全护盾。
import type {
  WidgetAppearance,
  WidgetBackdropImageConfig,
  WidgetBackdropScrimStrength,
  WidgetInkMode,
} from "@bridge/types";
import { ImageFileIcon, ShieldIcon, SparklesIcon } from "@design-system/Icons";
import { BUILTIN_BACKDROPS, type BuiltinBackdropPreset } from "@design-system/builtinBackdrops";
import { WIDGET_APPEARANCE_CONSTANTS as WAC } from "@design-system/constants";
import { type FormEvent, useState } from "react";
import { StudioSegmentGroup } from "./StyleStudioTabs";
import {
  STYLE_STUDIO_CONSTANTS as C,
  FOCAL_GRID_POINTS,
  INK_MODE_OPTIONS,
  SCRIM_STRENGTH_OPTIONS,
} from "./constants";

/** 背景图页签输入属性契约。 */
export interface StyleBackdropTabProps {
  readonly appearance: WidgetAppearance;
  readonly scrimGuardrailActive: boolean;
  readonly isPickingFile: boolean;
  readonly isGeneratingAi: boolean;
  readonly onPreviewSlider: (next: WidgetAppearance, isBlurPreviewing: boolean) => void;
  readonly onCommitChange: (next: WidgetAppearance) => void;
  readonly onPickLocalFile: (blurRadiusPx: number) => void;
  readonly onGenerateAiBackdrop: (prompt: string, blurRadiusPx: number) => void;
}

/** 根据内置氛围图预设构造完整的 frosted_photo 外观对象。 */
function buildBuiltinBackdropAppearance(
  current: WidgetAppearance,
  preset: BuiltinBackdropPreset,
): WidgetAppearance {
  const prevImg = current.backdrop?.image;
  return {
    ...current,
    preset: "frosted_photo",
    backdrop: {
      kind: "image",
      image: {
        source: "builtin",
        assetRef: preset.id,
        focalPoint: prevImg?.focalPoint ?? { x: WAC.DEFAULT_FOCAL_PCT, y: WAC.DEFAULT_FOCAL_PCT },
        blurRadiusPx: prevImg?.blurRadiusPx ?? WAC.DEFAULT_BLUR_RADIUS_PX,
        opacity: prevImg?.opacity ?? WAC.DEFAULT_IMAGE_OPACITY,
        scrimStrength: prevImg?.scrimStrength ?? "auto",
        scrimOpacityFloor: prevImg?.scrimOpacityFloor ?? WAC.SCRIM_HARD_FLOOR,
        vignette: prevImg?.vignette ?? WAC.DEFAULT_VIGNETTE,
        dominantColor: preset.dominantColor,
        avgLuminance: preset.avgLuminance,
        p90Luminance: preset.p90Luminance,
      },
    },
  };
}

/** 局部更新当前外观中的背景图光学配置，如尚未选图则自动套用首张内置氛围图。 */
function patchBackdropImage(
  current: WidgetAppearance,
  patch: Partial<WidgetBackdropImageConfig>,
): WidgetAppearance {
  const base =
    current.backdrop?.kind === "image" && current.backdrop.image !== undefined
      ? current
      : BUILTIN_BACKDROPS[0] !== undefined
        ? buildBuiltinBackdropAppearance(current, BUILTIN_BACKDROPS[0])
        : current;
  const currentImg = base.backdrop?.image;
  if (currentImg === undefined) {
    return base;
  }
  return {
    ...base,
    preset: "frosted_photo",
    backdrop: {
      kind: "image",
      image: { ...currentImg, ...patch },
    },
  };
}

/** 渲染本地选图按钮与一句话 AI 生成氛围图输入表单。 */
function BackdropSourceControls({
  blurRadiusPx,
  initialPrompt,
  isPickingFile,
  isGeneratingAi,
  onPickLocalFile,
  onGenerateAiBackdrop,
}: {
  blurRadiusPx: number;
  initialPrompt: string;
  isPickingFile: boolean;
  isGeneratingAi: boolean;
  onPickLocalFile: (blur: number) => void;
  onGenerateAiBackdrop: (prompt: string, blur: number) => void;
}) {
  const [prompt, setPrompt] = useState<string>(initialPrompt);
  const busy = isPickingFile || isGeneratingAi;

  const handleSubmit = (event: FormEvent<HTMLFormElement>): void => {
    event.preventDefault();
    const trimmed = prompt.trim();
    if (trimmed.length === 0 || busy) {
      return;
    }
    onGenerateAiBackdrop(trimmed, blurRadiusPx);
  };

  return (
    <div className="sd-studio-section">
      <div className="sd-studio-source-row">
        <button
          type="button"
          disabled={busy}
          className="sd-studio-action-btn sd-focus-ring"
          onClick={() => onPickLocalFile(blurRadiusPx)}
        >
          <ImageFileIcon size={12} />
          <span>{isPickingFile ? C.PICK_FILE_BUSY_LABEL : C.PICK_FILE_LABEL}</span>
        </button>
      </div>
      <form className="sd-studio-ai-form" onSubmit={handleSubmit}>
        <input
          type="text"
          value={prompt}
          maxLength={C.MAX_AI_PROMPT_LENGTH}
          disabled={busy}
          placeholder={C.AI_PROMPT_PLACEHOLDER}
          aria-label={C.AI_PROMPT_PLACEHOLDER}
          className="sd-studio-ai-input sd-focus-ring"
          onChange={(event) => setPrompt(event.target.value)}
        />
        <button
          type="submit"
          disabled={busy || prompt.trim().length === 0}
          className="sd-studio-ai-submit sd-focus-ring"
        >
          <SparklesIcon size={11} />
          <span>{isGeneratingAi ? C.AI_GENERATING_LABEL : C.AI_GENERATE_LABEL}</span>
        </button>
      </form>
    </div>
  );
}

/** 渲染 12 张内置精选低频氛围图的横向缩略图条。 */
function BuiltinBackdropStrip({
  activeRef,
  onSelect,
}: {
  activeRef: string | undefined;
  onSelect: (preset: BuiltinBackdropPreset) => void;
}) {
  return (
    <div className="sd-studio-section">
      <div className="sd-studio-label">{C.BUILTIN_SECTION_LABEL}</div>
      <div className="sd-studio-backdrop-strip">
        {BUILTIN_BACKDROPS.map((item) => {
          const active = activeRef === item.id;
          return (
            <button
              key={item.id}
              type="button"
              data-builtin-backdrop={item.id}
              aria-label={item.label}
              aria-pressed={active}
              title={item.label}
              className={
                active
                  ? "sd-studio-backdrop-thumb sd-studio-backdrop-thumb--active sd-focus-ring"
                  : "sd-studio-backdrop-thumb sd-focus-ring"
              }
              onClick={() => onSelect(item)}
            >
              <img src={item.dataUri} alt={item.label} draggable={false} />
            </button>
          );
        })}
      </div>
    </div>
  );
}

/** 渲染模糊度、通透度与暗角强度三条带等宽数值读数的光学微调滑块。 */
function BackdropOpticalSliders({
  blurRadiusPx,
  opacityPct,
  vignettePct,
  onBlurInput,
  onOpacityInput,
  onVignetteInput,
}: {
  blurRadiusPx: number;
  opacityPct: number;
  vignettePct: number;
  onBlurInput: (value: number) => void;
  onOpacityInput: (value: number) => void;
  onVignetteInput: (value: number) => void;
}) {
  return (
    <div className="sd-studio-section sd-studio-sliders">
      <label className="sd-studio-slider-row">
        <span className="sd-studio-slider-head">
          <span>{C.BLUR_SLIDER_LABEL}</span>
          <span className="sd-mono-tabular">{blurRadiusPx}px</span>
        </span>
        <input
          type="range"
          min={C.BLUR_MIN_PX}
          max={C.BLUR_MAX_PX}
          step={1}
          value={blurRadiusPx}
          aria-label={C.BLUR_SLIDER_LABEL}
          className="sd-studio-range"
          onChange={(event) => onBlurInput(Number(event.target.value))}
        />
      </label>
      <label className="sd-studio-slider-row">
        <span className="sd-studio-slider-head">
          <span>{C.OPACITY_SLIDER_LABEL}</span>
          <span className="sd-mono-tabular">{opacityPct}%</span>
        </span>
        <input
          type="range"
          min={C.OPACITY_MIN_PCT}
          max={C.OPACITY_MAX_PCT}
          step={1}
          value={opacityPct}
          aria-label={C.OPACITY_SLIDER_LABEL}
          className="sd-studio-range"
          onChange={(event) => onOpacityInput(Number(event.target.value))}
        />
      </label>
      <label className="sd-studio-slider-row">
        <span className="sd-studio-slider-head">
          <span>{C.VIGNETTE_SLIDER_LABEL}</span>
          <span className="sd-mono-tabular">{vignettePct}%</span>
        </span>
        <input
          type="range"
          min={C.VIGNETTE_MIN_PCT}
          max={C.VIGNETTE_MAX_PCT}
          step={1}
          value={vignettePct}
          aria-label={C.VIGNETTE_SLIDER_LABEL}
          className="sd-studio-range"
          onChange={(event) => onVignetteInput(Number(event.target.value))}
        />
      </label>
    </div>
  );
}

/** 渲染画面焦点九宫格微调与文字墨水极性分段区域。 */
function FocalAndInkSection({
  focalX,
  focalY,
  inkMode,
  onSelectFocal,
  onSelectInk,
}: {
  focalX: number;
  focalY: number;
  inkMode: WidgetInkMode;
  onSelectFocal: (x: number, y: number) => void;
  onSelectInk: (ink: WidgetInkMode) => void;
}) {
  return (
    <div className="sd-studio-dual-row">
      <div className="sd-studio-section sd-studio-focal-col">
        <div className="sd-studio-label">{C.FOCAL_SECTION_LABEL}</div>
        <fieldset className="sd-studio-focal-grid" aria-label={C.FOCAL_SECTION_LABEL}>
          {FOCAL_GRID_POINTS.map((pt) => {
            const active = Math.abs(focalX - pt.x) <= 18 && Math.abs(focalY - pt.y) <= 18;
            return (
              <button
                key={pt.label}
                type="button"
                aria-label={pt.label}
                aria-pressed={active}
                className={
                  active
                    ? "sd-studio-focal-cell sd-studio-focal-cell--active sd-focus-ring"
                    : "sd-studio-focal-cell sd-focus-ring"
                }
                onClick={() => onSelectFocal(pt.x, pt.y)}
              />
            );
          })}
        </fieldset>
      </div>
      <div className="sd-studio-section sd-studio-ink-col">
        <div className="sd-studio-label">{C.INK_SECTION_LABEL}</div>
        <StudioSegmentGroup
          ariaLabel={C.INK_SECTION_LABEL}
          options={INK_MODE_OPTIONS}
          value={inkMode}
          onChange={onSelectInk}
        />
      </div>
    </div>
  );
}

/** 渲染样式工坊「背景图」完整页签内容。 */
export function StyleBackdropTab(props: StyleBackdropTabProps) {
  const { appearance, scrimGuardrailActive } = props;
  const img = appearance.backdrop?.image;
  const blurRadiusPx = Math.round(img?.blurRadiusPx ?? WAC.DEFAULT_BLUR_RADIUS_PX);
  const opacityPct = Math.round((img?.opacity ?? WAC.DEFAULT_IMAGE_OPACITY) * C.PERCENT_DIVISOR);
  const vignettePct = Math.round((img?.vignette ?? WAC.DEFAULT_VIGNETTE) * C.PERCENT_DIVISOR);
  const scrimStrength: WidgetBackdropScrimStrength = img?.scrimStrength ?? "auto";
  const inkMode: WidgetInkMode = appearance.inkMode ?? "auto";
  const focalX = img?.focalPoint?.x ?? WAC.DEFAULT_FOCAL_PCT;
  const focalY = img?.focalPoint?.y ?? WAC.DEFAULT_FOCAL_PCT;

  return (
    <div className="sd-studio-tab-body">
      <BackdropSourceControls
        blurRadiusPx={blurRadiusPx}
        initialPrompt={img?.prompt ?? ""}
        isPickingFile={props.isPickingFile}
        isGeneratingAi={props.isGeneratingAi}
        onPickLocalFile={props.onPickLocalFile}
        onGenerateAiBackdrop={props.onGenerateAiBackdrop}
      />
      <BuiltinBackdropStrip
        activeRef={img?.assetRef}
        onSelect={(preset) =>
          props.onCommitChange(buildBuiltinBackdropAppearance(appearance, preset))
        }
      />
      <BackdropOpticalSliders
        blurRadiusPx={blurRadiusPx}
        opacityPct={opacityPct}
        vignettePct={vignettePct}
        onBlurInput={(value) =>
          props.onPreviewSlider(patchBackdropImage(appearance, { blurRadiusPx: value }), true)
        }
        onOpacityInput={(pct) =>
          props.onPreviewSlider(
            patchBackdropImage(appearance, {
              opacity: Number((pct / C.PERCENT_DIVISOR).toFixed(2)),
            }),
            false,
          )
        }
        onVignetteInput={(pct) =>
          props.onPreviewSlider(
            patchBackdropImage(appearance, {
              vignette: Number((pct / C.PERCENT_DIVISOR).toFixed(2)),
            }),
            false,
          )
        }
      />
      <div className="sd-studio-section">
        <div className="sd-studio-label-row">
          <span className="sd-studio-label">{C.SCRIM_SECTION_LABEL}</span>
          {scrimGuardrailActive ? (
            <output className="sd-studio-guardrail-badge">
              <ShieldIcon size={11} />
              <span>{C.SCRIM_GUARDRAIL_TEXT}</span>
            </output>
          ) : null}
        </div>
        <StudioSegmentGroup
          ariaLabel={C.SCRIM_SECTION_LABEL}
          options={SCRIM_STRENGTH_OPTIONS}
          value={scrimStrength}
          onChange={(nextScrim) =>
            props.onCommitChange(patchBackdropImage(appearance, { scrimStrength: nextScrim }))
          }
        />
      </div>
      <FocalAndInkSection
        focalX={focalX}
        focalY={focalY}
        inkMode={inkMode}
        onSelectFocal={(x, y) =>
          props.onCommitChange(patchBackdropImage(appearance, { focalPoint: { x, y } }))
        }
        onSelectInk={(nextInk) => props.onCommitChange({ ...appearance, inkMode: nextInk })}
      />
    </div>
  );
}

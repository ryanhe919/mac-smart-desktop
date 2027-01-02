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

/** 渲染一句话 AI 生成氛围图的单行输入表单与提交按钮。 */
function BackdropAiPromptForm({
  prompt,
  busy,
  isGeneratingAi,
  onPromptChange,
  onSubmit,
}: {
  prompt: string;
  busy: boolean;
  isGeneratingAi: boolean;
  onPromptChange: (value: string) => void;
  onSubmit: (event: FormEvent<HTMLFormElement>) => void;
}) {
  return (
    <form className="sd-studio-ai-form" onSubmit={onSubmit}>
      <input
        type="text"
        value={prompt}
        maxLength={C.MAX_AI_PROMPT_LENGTH}
        disabled={busy}
        placeholder={C.AI_PROMPT_PLACEHOLDER}
        aria-label={C.AI_PROMPT_PLACEHOLDER}
        className="sd-studio-ai-input sd-focus-ring"
        onChange={(event) => onPromptChange(event.target.value)}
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
  );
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
    if (trimmed.length > 0 && !busy) {
      onGenerateAiBackdrop(trimmed, blurRadiusPx);
    }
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
      <BackdropAiPromptForm
        prompt={prompt}
        busy={busy}
        isGeneratingAi={isGeneratingAi}
        onPromptChange={setPrompt}
        onSubmit={handleSubmit}
      />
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

/** 渲染单条带等宽读数标签的光学微调滑块行。 */
function OpticalSliderRow({
  label,
  valueText,
  min,
  max,
  value,
  onChange,
}: {
  label: string;
  valueText: string;
  min: number;
  max: number;
  value: number;
  onChange: (next: number) => void;
}) {
  return (
    <label className="sd-studio-slider-row">
      <span className="sd-studio-slider-head">
        <span>{label}</span>
        <span className="sd-mono-tabular">{valueText}</span>
      </span>
      <input
        type="range"
        min={min}
        max={max}
        step={1}
        value={value}
        aria-label={label}
        className="sd-studio-range"
        onChange={(event) => onChange(Number(event.target.value))}
      />
    </label>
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
      <OpticalSliderRow
        label={C.BLUR_SLIDER_LABEL}
        valueText={`${blurRadiusPx}px`}
        min={C.BLUR_MIN_PX}
        max={C.BLUR_MAX_PX}
        value={blurRadiusPx}
        onChange={onBlurInput}
      />
      <OpticalSliderRow
        label={C.OPACITY_SLIDER_LABEL}
        valueText={`${opacityPct}%`}
        min={C.OPACITY_MIN_PCT}
        max={C.OPACITY_MAX_PCT}
        value={opacityPct}
        onChange={onOpacityInput}
      />
      <OpticalSliderRow
        label={C.VIGNETTE_SLIDER_LABEL}
        valueText={`${vignettePct}%`}
        min={C.VIGNETTE_MIN_PCT}
        max={C.VIGNETTE_MAX_PCT}
        value={vignettePct}
        onChange={onVignetteInput}
      />
    </div>
  );
}

/** 判断九宫格单点坐标是否落在当前背景图焦点容差范围内。 */
function isFocalPointSelected(focalX: number, focalY: number, ptX: number, ptY: number): boolean {
  return (
    Math.abs(focalX - ptX) <= C.FOCAL_ACTIVE_TOLERANCE_PCT &&
    Math.abs(focalY - ptY) <= C.FOCAL_ACTIVE_TOLERANCE_PCT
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
            const active = isFocalPointSelected(focalX, focalY, pt.x, pt.y);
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

/** 渲染对比度安全保护层强度分段控制器与自动护盾生效徽章。 */
function BackdropScrimSection({
  scrimStrength,
  scrimGuardrailActive,
  onChange,
}: {
  scrimStrength: WidgetBackdropScrimStrength;
  scrimGuardrailActive: boolean;
  onChange: (nextScrim: WidgetBackdropScrimStrength) => void;
}) {
  return (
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
        onChange={onChange}
      />
    </div>
  );
}

/** 将百分比整数换算为保留两位小数的 0~1 光学系数。 */
function percentToUnitRatio(pct: number): number {
  return Number((pct / C.PERCENT_DIVISOR).toFixed(2));
}

/** 渲染样式工坊「背景图」完整页签内容。 */
export function StyleBackdropTab(props: StyleBackdropTabProps) {
  const { appearance, scrimGuardrailActive, onPreviewSlider, onCommitChange } = props;
  const img = appearance.backdrop?.image;
  const blurRadiusPx = Math.round(img?.blurRadiusPx ?? WAC.DEFAULT_BLUR_RADIUS_PX);
  const opacityPct = Math.round((img?.opacity ?? WAC.DEFAULT_IMAGE_OPACITY) * C.PERCENT_DIVISOR);
  const vignettePct = Math.round((img?.vignette ?? WAC.DEFAULT_VIGNETTE) * C.PERCENT_DIVISOR);
  const previewPatch = (patch: Partial<WidgetBackdropImageConfig>, blurPreview: boolean): void =>
    onPreviewSlider(patchBackdropImage(appearance, patch), blurPreview);
  const commitPatch = (patch: Partial<WidgetBackdropImageConfig>): void =>
    onCommitChange(patchBackdropImage(appearance, patch));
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
        onSelect={(preset) => onCommitChange(buildBuiltinBackdropAppearance(appearance, preset))}
      />
      <BackdropOpticalSliders
        blurRadiusPx={blurRadiusPx}
        opacityPct={opacityPct}
        vignettePct={vignettePct}
        onBlurInput={(value) => previewPatch({ blurRadiusPx: value }, true)}
        onOpacityInput={(pct) => previewPatch({ opacity: percentToUnitRatio(pct) }, false)}
        onVignetteInput={(pct) => previewPatch({ vignette: percentToUnitRatio(pct) }, false)}
      />
      <BackdropScrimSection
        scrimStrength={img?.scrimStrength ?? "auto"}
        scrimGuardrailActive={scrimGuardrailActive}
        onChange={(scrimStrength) => commitPatch({ scrimStrength })}
      />
      <FocalAndInkSection
        focalX={img?.focalPoint?.x ?? WAC.DEFAULT_FOCAL_PCT}
        focalY={img?.focalPoint?.y ?? WAC.DEFAULT_FOCAL_PCT}
        inkMode={appearance.inkMode ?? "auto"}
        onSelectFocal={(x, y) => commitPatch({ focalPoint: { x, y } })}
        onSelectInk={(inkMode) => onCommitChange({ ...appearance, inkMode })}
      />
    </div>
  );
}

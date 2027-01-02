// 渲染样式工坊的风格预设页签与微效细节页签面板控件（严格零嵌套模糊）。
import type {
  WidgetAppearance,
  WidgetBorderStyle,
  WidgetCornerStyle,
  WidgetDensity,
  WidgetStylePreset,
} from "@bridge/types";
import { CheckIcon } from "@design-system/Icons";
import { BUILTIN_BACKDROPS } from "@design-system/builtinBackdrops";
import { WIDGET_APPEARANCE_CONSTANTS } from "@design-system/constants";
import {
  BORDER_STYLE_OPTIONS,
  STYLE_STUDIO_CONSTANTS as C,
  CORNER_STYLE_OPTIONS,
  DENSITY_OPTIONS,
  STYLE_ACCENT_SWATCHES,
  STYLE_PRESET_CARDS,
  type StudioSegmentOption,
} from "./constants";

/** 风格与微效页签共享的外观测评与更新属性契约。 */
export interface StyleStudioTabProps {
  readonly appearance: WidgetAppearance;
  readonly onCommitChange: (next: WidgetAppearance) => void;
}

/** 渲染样式工坊内部通用分段胶囊选择器（零二次模糊）。 */
export function StudioSegmentGroup<T extends string>({
  ariaLabel,
  options,
  value,
  onChange,
}: {
  ariaLabel: string;
  options: readonly StudioSegmentOption<T>[];
  value: T;
  onChange: (next: T) => void;
}) {
  return (
    <fieldset aria-label={ariaLabel} className="sd-studio-segment">
      {options.map((opt) => {
        const active = opt.value === value;
        return (
          <button
            key={opt.value}
            type="button"
            aria-pressed={active}
            className={
              active
                ? "sd-studio-segment-btn sd-studio-segment-btn--active sd-focus-ring"
                : "sd-studio-segment-btn sd-focus-ring"
            }
            onClick={() => onChange(opt.value)}
          >
            {opt.label}
          </button>
        );
      })}
    </fieldset>
  );
}

/** 根据用户选中的风格预设生成完整的归一化外观对象并自动装配对应背景层。 */
export function applyPresetSelection(
  current: WidgetAppearance,
  preset: WidgetStylePreset,
): WidgetAppearance {
  if (preset === "frosted_photo") {
    const existingImg = current.backdrop?.image;
    const defaultBuiltin = BUILTIN_BACKDROPS[0];
    const image =
      existingImg ??
      (defaultBuiltin === undefined
        ? undefined
        : {
            source: "builtin" as const,
            assetRef: defaultBuiltin.id,
            focalPoint: { x: 50, y: 50 },
            blurRadiusPx: WIDGET_APPEARANCE_CONSTANTS.DEFAULT_BLUR_RADIUS_PX,
            opacity: WIDGET_APPEARANCE_CONSTANTS.DEFAULT_IMAGE_OPACITY,
            scrimStrength: "auto" as const,
            scrimOpacityFloor: WIDGET_APPEARANCE_CONSTANTS.SCRIM_HARD_FLOOR,
            vignette: WIDGET_APPEARANCE_CONSTANTS.DEFAULT_VIGNETTE,
            dominantColor: defaultBuiltin.dominantColor,
            avgLuminance: defaultBuiltin.avgLuminance,
            p90Luminance: defaultBuiltin.p90Luminance,
          });
    return {
      ...current,
      preset,
      backdrop: image === undefined ? { kind: "none" } : { kind: "image", image },
    };
  }
  if (preset === "aurora_mesh") {
    return {
      ...current,
      preset,
      backdrop: {
        kind: "mesh",
        mesh: current.backdrop?.mesh ?? {
          colors: [...WIDGET_APPEARANCE_CONSTANTS.DEFAULT_MESH_COLORS],
          angleDeg: WIDGET_APPEARANCE_CONSTANTS.DEFAULT_MESH_ANGLE_DEG,
          intensity: WIDGET_APPEARANCE_CONSTANTS.DEFAULT_MESH_INTENSITY_DARK,
        },
      },
    };
  }
  return {
    ...current,
    preset,
    backdrop: { kind: "none" },
  };
}

/** 渲染 2 列 7 套小组件风格视觉缩略瓷砖网格。 */
function PresetTileGrid({
  activePreset,
  onSelect,
}: {
  activePreset: WidgetStylePreset;
  onSelect: (preset: WidgetStylePreset) => void;
}) {
  return (
    <div className="sd-studio-section">
      <div className="sd-studio-label">{C.PRESET_SECTION_LABEL}</div>
      <div className="sd-studio-preset-grid">
        {STYLE_PRESET_CARDS.map((card) => {
          const selected = card.id === activePreset;
          return (
            <button
              key={card.id}
              type="button"
              data-preset-tile={card.id}
              aria-pressed={selected}
              className={
                selected
                  ? "sd-studio-preset-tile sd-studio-preset-tile--active sd-focus-ring"
                  : "sd-studio-preset-tile sd-focus-ring"
              }
              onClick={() => onSelect(card.id)}
            >
              <span
                className={`sd-studio-preset-swatch sd-studio-preset-swatch--${card.id}`}
                aria-hidden="true"
              />
              <span className="sd-studio-preset-copy">
                <span className="sd-studio-preset-name">{card.label}</span>
                <span className="sd-studio-preset-sub">{card.subtitle}</span>
              </span>
              {selected ? (
                <span className="sd-studio-preset-check" aria-hidden="true">
                  <CheckIcon size={10} />
                </span>
              ) : null}
            </button>
          );
        })}
      </div>
    </div>
  );
}

/** 渲染强调色点阵与跟随系统默认切换条。 */
function AccentOverrideSection({
  accentOverride,
  onChange,
}: {
  accentOverride: string | null | undefined;
  onChange: (hex: string | null) => void;
}) {
  const isSystem = accentOverride === undefined || accentOverride === null;
  return (
    <div className="sd-studio-section">
      <div className="sd-studio-label">{C.ACCENT_SECTION_LABEL}</div>
      <div className="sd-studio-swatch-row">
        <button
          type="button"
          aria-pressed={isSystem}
          className={
            isSystem
              ? "sd-studio-system-pill sd-studio-system-pill--active sd-focus-ring"
              : "sd-studio-system-pill sd-focus-ring"
          }
          onClick={() => onChange(null)}
        >
          {C.ACCENT_SYSTEM_LABEL}
        </button>
        {STYLE_ACCENT_SWATCHES.map((swatch) => {
          const active = accentOverride?.toUpperCase() === swatch.hex.toUpperCase();
          return (
            <button
              key={swatch.hex}
              type="button"
              aria-label={swatch.label}
              aria-pressed={active}
              title={swatch.label}
              className={
                active
                  ? "sd-studio-swatch-dot sd-studio-swatch-dot--active sd-focus-ring"
                  : "sd-studio-swatch-dot sd-focus-ring"
              }
              style={{ backgroundColor: swatch.hex }}
              onClick={() => onChange(swatch.hex)}
            />
          );
        })}
      </div>
    </div>
  );
}

/** 渲染样式工坊「风格」页签：7 套预设、强调色、圆角几何与内容密度。 */
export function StylePresetTab({ appearance, onCommitChange }: StyleStudioTabProps) {
  const activePreset: WidgetStylePreset = appearance.preset ?? "liquid_glass";
  const activeCorner: WidgetCornerStyle = appearance.cornerStyle ?? "default";
  const activeDensity: WidgetDensity = appearance.density ?? "comfortable";

  return (
    <div className="sd-studio-tab-body">
      <PresetTileGrid
        activePreset={activePreset}
        onSelect={(preset) => onCommitChange(applyPresetSelection(appearance, preset))}
      />
      <AccentOverrideSection
        accentOverride={appearance.accentOverride}
        onChange={(hex) => onCommitChange({ ...appearance, accentOverride: hex })}
      />
      <div className="sd-studio-section">
        <div className="sd-studio-label">{C.CORNER_SECTION_LABEL}</div>
        <StudioSegmentGroup
          ariaLabel={C.CORNER_SECTION_LABEL}
          options={CORNER_STYLE_OPTIONS}
          value={activeCorner}
          onChange={(cornerStyle) => onCommitChange({ ...appearance, cornerStyle })}
        />
      </div>
      <div className="sd-studio-section">
        <div className="sd-studio-label">{C.DENSITY_SECTION_LABEL}</div>
        <StudioSegmentGroup
          ariaLabel={C.DENSITY_SECTION_LABEL}
          options={DENSITY_OPTIONS}
          value={activeDensity}
          onChange={(density) => onCommitChange({ ...appearance, density })}
        />
      </div>
    </div>
  );
}

/** 渲染单条零嵌套模糊的微效布尔开关行。 */
function EffectToggleRow({
  label,
  checked,
  onToggle,
}: {
  label: string;
  checked: boolean;
  onToggle: (next: boolean) => void;
}) {
  return (
    <label className="sd-studio-toggle-row">
      <span className="sd-studio-toggle-label">{label}</span>
      <input
        type="checkbox"
        role="switch"
        aria-checked={checked}
        checked={checked}
        className="sd-studio-switch sd-focus-ring"
        onChange={(event) => onToggle(event.target.checked)}
      />
    </label>
  );
}

/** 渲染样式工坊「微效」页签：四项细节装饰开关与外层边框风格分段。 */
export function StyleEffectsTab({ appearance, onCommitChange }: StyleStudioTabProps) {
  const deco = appearance.decorations ?? {};
  const preset = appearance.preset ?? "liquid_glass";
  const backdropKind = appearance.backdrop?.kind ?? (preset === "aurora_mesh" ? "mesh" : "none");
  const defaultGrain =
    backdropKind === "image" || preset === "aurora_mesh" || preset === "warm_paper";
  const borderStyle: WidgetBorderStyle =
    appearance.borderStyle ??
    (preset === "editorial_mono" ? "hairline" : preset === "neon_telemetry" ? "glow" : "specular");
  const updateDeco = (patch: Partial<NonNullable<WidgetAppearance["decorations"]>>): void => {
    onCommitChange({ ...appearance, decorations: { ...deco, ...patch } });
  };

  return (
    <div className="sd-studio-tab-body">
      <div className="sd-studio-section">
        <div className="sd-studio-label">{C.DECORATIONS_SECTION_LABEL}</div>
        <div className="sd-studio-toggle-list">
          <EffectToggleRow
            label={C.TOGGLE_EYEBROW_LABEL}
            checked={deco.showEyebrow ?? true}
            onToggle={(showEyebrow) => updateDeco({ showEyebrow })}
          />
          <EffectToggleRow
            label={C.TOGGLE_TOP_BAR_LABEL}
            checked={deco.topAccentBar ?? preset === "warm_paper"}
            onToggle={(topAccentBar) => updateDeco({ topAccentBar })}
          />
          <EffectToggleRow
            label={C.TOGGLE_GRAIN_LABEL}
            checked={deco.grainOverlay ?? defaultGrain}
            onToggle={(grainOverlay) => updateDeco({ grainOverlay })}
          />
          <EffectToggleRow
            label={C.TOGGLE_SPECULAR_LABEL}
            checked={deco.cursorSpecular ?? true}
            onToggle={(cursorSpecular) => updateDeco({ cursorSpecular })}
          />
        </div>
      </div>
      <div className="sd-studio-section">
        <div className="sd-studio-label">{C.BORDER_SECTION_LABEL}</div>
        <StudioSegmentGroup
          ariaLabel={C.BORDER_SECTION_LABEL}
          options={BORDER_STYLE_OPTIONS}
          value={borderStyle}
          onChange={(nextBorder) => onCommitChange({ ...appearance, borderStyle: nextBorder })}
        />
      </div>
    </div>
  );
}

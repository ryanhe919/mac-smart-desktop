// 生成沙箱微组件注入的 11 项 Apple Liquid Glass 交互原语、15 项脚手架槽位样式并计算强调色前景墨色。
import { DESIGN_SYSTEM_CONSTANTS } from "@design-system/constants";
import { SANDBOX_CONSTANTS } from "./constants";
import { buildSandboxScaffoldStyles } from "./sandboxScaffoldStyles";

/** 将单个 8 位 sRGB 颜色通道值线性化为 WCAG 相对亮度分量。 */
function linearizeChannel(channelByte: number): number {
  const normalized = channelByte / DESIGN_SYSTEM_CONSTANTS.RGB_CHANNEL_MAX;
  if (normalized <= DESIGN_SYSTEM_CONSTANTS.SRGB_LINEAR_THRESHOLD) {
    return normalized / DESIGN_SYSTEM_CONSTANTS.SRGB_LINEAR_DIVISOR;
  }
  return (
    ((normalized + DESIGN_SYSTEM_CONSTANTS.SRGB_GAMMA_OFFSET) /
      DESIGN_SYSTEM_CONSTANTS.SRGB_GAMMA_DIVISOR) **
    DESIGN_SYSTEM_CONSTANTS.SRGB_GAMMA_EXPONENT
  );
}

/** 根据六位十六进制强调色相对亮度计算沙箱主按钮高对比度前景墨色。 */
export function resolveSandboxAccentInk(hexColor: string): string {
  if (!SANDBOX_CONSTANTS.HEX_COLOR_PATTERN.test(hexColor)) {
    return SANDBOX_CONSTANTS.ACCENT_INK_LIGHT;
  }
  const red = Number.parseInt(hexColor.slice(1, 3), 16);
  const green = Number.parseInt(hexColor.slice(3, 5), 16);
  const blue = Number.parseInt(hexColor.slice(5, 7), 16);
  const luminance =
    DESIGN_SYSTEM_CONSTANTS.LUMINANCE_RED_WEIGHT * linearizeChannel(red) +
    DESIGN_SYSTEM_CONSTANTS.LUMINANCE_GREEN_WEIGHT * linearizeChannel(green) +
    DESIGN_SYSTEM_CONSTANTS.LUMINANCE_BLUE_WEIGHT * linearizeChannel(blue);
  return luminance > SANDBOX_CONSTANTS.ACCENT_INK_LUMINANCE_THRESHOLD
    ? SANDBOX_CONSTANTS.ACCENT_INK_DARK
    : SANDBOX_CONSTANTS.ACCENT_INK_LIGHT;
}

/** 生成 11 项原语零二次模糊硬红线与次级按钮、主按钮样式规则。 */
function buildSandboxButtonStyles(): string[] {
  return [
    ".sd-btn, .sd-btn-primary, .sd-icon-btn, .sd-input, .sd-segmented, .sd-segmented-btn, .sd-segmented-btn--active, .sd-row, .sd-badge, .sd-divider, .sd-empty { backdrop-filter: none; -webkit-backdrop-filter: none; }",
    ".sd-btn { display: inline-flex; flex-shrink: 0; align-items: center; justify-content: center; gap: 5px; height: 27px; min-height: 26px; max-height: 28px; padding: 0 10px; border-radius: 8px; border: 0.5px solid rgba(255, 255, 255, 0.14); background: rgba(255, 255, 255, 0.07); box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.12); color: var(--sd-text-primary); font: 500 12px / 16px var(--sd-font-sans); white-space: nowrap; cursor: pointer; user-select: none; transition: background-color 120ms ease-out, border-color 120ms ease-out, transform 80ms ease-out; }",
    ".sd-btn:hover:not(:disabled) { background: rgba(255, 255, 255, 0.12); border-color: rgba(255, 255, 255, 0.22); color: #ffffff; }",
    ".sd-btn:active:not(:disabled) { background: rgba(255, 255, 255, 0.13); transform: scale(0.97); }",
    ".sd-btn:focus-visible, .sd-btn-primary:focus-visible, .sd-icon-btn:focus-visible { outline: 2px solid var(--sd-accent); outline-offset: 2px; }",
    ".sd-btn:disabled, .sd-icon-btn:disabled { opacity: 0.45; cursor: not-allowed; }",
    '[data-appearance="light"] .sd-btn { background: rgba(255, 255, 255, 0.52); border-color: rgba(15, 23, 42, 0.12); box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.78); }',
    '[data-appearance="light"] .sd-btn:hover:not(:disabled) { background: rgba(255, 255, 255, 0.72); border-color: rgba(15, 23, 42, 0.18); color: var(--sd-text-primary); }',
    '[data-appearance="light"] .sd-btn:active:not(:disabled) { background: rgba(15, 23, 42, 0.09); }',
    '[data-reduced-transparency="true"] .sd-btn { background: #2a2a31; border: 1px solid rgba(255, 255, 255, 0.2); box-shadow: none; }',
    '[data-reduced-transparency="true"] .sd-btn:hover:not(:disabled) { background: #35353e; }',
    '[data-reduced-transparency="true"] .sd-btn:active:not(:disabled) { background: #3f3f4a; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-btn { background: #e6e7ec; border-color: rgba(15, 23, 42, 0.18); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-btn:hover:not(:disabled) { background: #dadce4; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-btn:active:not(:disabled) { background: #cfd2dc; }',
    ".sd-btn-primary { display: inline-flex; flex-shrink: 0; align-items: center; justify-content: center; gap: 5px; height: 27px; min-height: 26px; max-height: 28px; padding: 0 11px; border-radius: 8px; border: 0.5px solid color-mix(in srgb, var(--sd-accent) 76%, #ffffff); background: var(--sd-accent); box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.28); color: var(--sd-rt-accent-ink, #0f172a); font: 600 12px / 16px var(--sd-font-sans); white-space: nowrap; cursor: pointer; user-select: none; transition: filter 120ms ease-out, transform 80ms ease-out; }",
    ".sd-btn-primary:hover:not(:disabled) { filter: brightness(1.08); }",
    ".sd-btn-primary:active:not(:disabled) { filter: brightness(0.95); transform: scale(0.97); }",
    ".sd-btn-primary:disabled { opacity: 0.48; cursor: not-allowed; }",
    '[data-appearance="light"] .sd-btn-primary { border-color: color-mix(in srgb, var(--sd-accent) 82%, #000000); box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.24); color: var(--sd-rt-accent-ink, #ffffff); }',
    '[data-appearance="light"] .sd-btn-primary:active:not(:disabled) { filter: brightness(0.94); }',
    '[data-reduced-transparency="true"] .sd-btn-primary { border: 1px solid color-mix(in srgb, var(--sd-accent) 72%, #ffffff); box-shadow: none; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-btn-primary { background: color-mix(in srgb, var(--sd-accent) 86%, #000000); border-color: color-mix(in srgb, var(--sd-accent) 70%, #000000); }',
  ];
}

/** 生成紧凑图标按钮与单行玻璃输入框四态样式规则。 */
function buildSandboxIconAndInputStyles(): string[] {
  return [
    ".sd-icon-btn { display: inline-flex; flex-shrink: 0; align-items: center; justify-content: center; width: 24px; height: 24px; padding: 0; border-radius: 7px; border: 0.5px solid rgba(255, 255, 255, 0.1); background: rgba(255, 255, 255, 0.06); color: var(--sd-text-secondary); cursor: pointer; user-select: none; transition: background-color 120ms ease-out, color 120ms ease-out, border-color 120ms ease-out, transform 80ms ease-out; }",
    ".sd-icon-btn--round { border-radius: var(--sd-radius-pill); }",
    ".sd-icon-btn:hover:not(:disabled) { background: rgba(255, 255, 255, 0.13); border-color: rgba(255, 255, 255, 0.2); color: var(--sd-text-primary); }",
    ".sd-icon-btn:active:not(:disabled) { background: rgba(255, 255, 255, 0.16); transform: scale(0.95); }",
    '[data-appearance="light"] .sd-icon-btn { background: rgba(15, 23, 42, 0.05); border-color: rgba(15, 23, 42, 0.09); }',
    '[data-appearance="light"] .sd-icon-btn:hover:not(:disabled) { background: rgba(15, 23, 42, 0.1); border-color: rgba(15, 23, 42, 0.16); }',
    '[data-appearance="light"] .sd-icon-btn:active:not(:disabled) { background: rgba(15, 23, 42, 0.15); }',
    '[data-reduced-transparency="true"] .sd-icon-btn { background: #2a2a31; border: 1px solid rgba(255, 255, 255, 0.18); color: var(--sd-text-primary); }',
    '[data-reduced-transparency="true"] .sd-icon-btn:hover:not(:disabled) { background: #35353e; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-icon-btn { background: #e6e7ec; border-color: rgba(15, 23, 42, 0.16); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-icon-btn:hover:not(:disabled) { background: #dadce4; }',
    ".sd-input { display: block; width: 100%; min-width: 0; height: 28px; padding: 0 9px; border-radius: 8px; border: 1px solid rgba(255, 255, 255, 0.14); background: rgba(0, 0, 0, 0.22); box-shadow: inset 0 1px 2px rgba(0, 0, 0, 0.18); color: var(--sd-text-primary); font: 400 12px / 16px var(--sd-font-sans); caret-color: var(--sd-accent); outline: none; transition: background-color 120ms ease-out, border-color 120ms ease-out, box-shadow 120ms ease-out; }",
    ".sd-input::placeholder { color: var(--sd-text-secondary); opacity: 0.78; }",
    ".sd-input:hover:not(:focus):not(:disabled) { border-color: rgba(255, 255, 255, 0.24); }",
    ".sd-input:focus { background: rgba(0, 0, 0, 0.28); border-color: var(--sd-accent); box-shadow: 0 0 0 2px color-mix(in srgb, var(--sd-accent) 26%, transparent); }",
    ".sd-input:disabled { opacity: 0.5; cursor: not-allowed; }",
    '[data-appearance="light"] .sd-input { background: rgba(255, 255, 255, 0.62); border-color: rgba(15, 23, 42, 0.14); box-shadow: inset 0 1px 2px rgba(15, 23, 42, 0.05); }',
    '[data-appearance="light"] .sd-input::placeholder { opacity: 0.8; }',
    '[data-appearance="light"] .sd-input:hover:not(:focus):not(:disabled) { border-color: rgba(15, 23, 42, 0.24); }',
    '[data-appearance="light"] .sd-input:focus { background: rgba(255, 255, 255, 0.84); border-color: var(--sd-accent); box-shadow: 0 0 0 2px color-mix(in srgb, var(--sd-accent) 22%, transparent); }',
    '[data-reduced-transparency="true"] .sd-input { background: #232329; border-color: rgba(255, 255, 255, 0.22); box-shadow: none; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-input { background: #ffffff; border-color: rgba(15, 23, 42, 0.22); }',
    '[data-reduced-transparency="true"] .sd-input:focus { border-color: var(--sd-accent); outline: 1px solid var(--sd-accent); box-shadow: none; }',
  ];
}

/** 生成分段控制器外槽与非激活/激活子项四态样式规则。 */
function buildSandboxSegmentedStyles(): string[] {
  return [
    ".sd-segmented { display: inline-flex; align-items: center; gap: 2px; min-height: 28px; padding: 2px; border-radius: 9px; border: 0.5px solid rgba(255, 255, 255, 0.1); background: rgba(0, 0, 0, 0.22); box-shadow: inset 0 1px 2px rgba(0, 0, 0, 0.16); }",
    '[data-appearance="light"] .sd-segmented { background: rgba(15, 23, 42, 0.06); border-color: rgba(15, 23, 42, 0.09); box-shadow: inset 0 1px 2px rgba(15, 23, 42, 0.05); }',
    '[data-reduced-transparency="true"] .sd-segmented { background: #18181c; border: 1px solid rgba(255, 255, 255, 0.16); box-shadow: none; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-segmented { background: #e2e3e8; border-color: rgba(15, 23, 42, 0.16); }',
    ".sd-segmented-btn { flex: 1 1 0; min-width: 0; display: inline-flex; align-items: center; justify-content: center; gap: 4px; height: 24px; padding: 0 9px; border: 0.5px solid transparent; border-radius: 7px; background: transparent; color: var(--sd-text-secondary); font: 500 11.5px / 15px var(--sd-font-sans); white-space: nowrap; cursor: pointer; user-select: none; transition: background-color 120ms ease-out, color 120ms ease-out, border-color 120ms ease-out; }",
    ".sd-segmented-btn:hover:not(.sd-segmented-btn--active):not(:disabled) { background: rgba(255, 255, 255, 0.06); color: var(--sd-text-primary); }",
    ".sd-segmented-btn:focus-visible { outline: 2px solid var(--sd-accent); outline-offset: 1px; }",
    '[data-appearance="light"] .sd-segmented-btn { color: rgba(15, 23, 42, 0.78); }',
    '[data-appearance="light"] .sd-segmented-btn:hover:not(.sd-segmented-btn--active):not(:disabled) { background: rgba(255, 255, 255, 0.4); color: var(--sd-text-primary); }',
    '[data-reduced-transparency="true"] .sd-segmented-btn:hover:not(.sd-segmented-btn--active):not(:disabled) { background: #282830; color: var(--sd-text-primary); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-segmented-btn { color: #2b3345; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-segmented-btn:hover:not(.sd-segmented-btn--active):not(:disabled) { background: #edeef2; color: var(--sd-text-primary); }',
    ".sd-segmented-btn--active { background: rgba(255, 255, 255, 0.15); border-color: rgba(255, 255, 255, 0.22); box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.18), 0 1px 2px rgba(0, 0, 0, 0.18); color: var(--sd-text-primary); font-weight: 600; }",
    '[data-appearance="light"] .sd-segmented-btn--active { background: rgba(255, 255, 255, 0.86); border-color: rgba(15, 23, 42, 0.1); box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.95), 0 1px 2px rgba(15, 23, 42, 0.08); color: var(--sd-text-primary); }',
    '[data-reduced-transparency="true"] .sd-segmented-btn--active { background: #36363f; border: 1px solid rgba(255, 255, 255, 0.24); box-shadow: none; color: var(--sd-text-primary); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-segmented-btn--active { background: #ffffff; border-color: rgba(15, 23, 42, 0.18); color: var(--sd-text-primary); }',
  ];
}

/** 生成可点击列表行、等宽数字徽章、发丝分割线、空态与减弱动效样式规则。 */
function buildSandboxRowAndDisplayStyles(): string[] {
  return [
    ".sd-row { display: flex; align-items: center; justify-content: space-between; gap: 8px; width: 100%; min-height: 30px; padding: 5px 8px; border-radius: 8px; border: 0.5px solid transparent; background: transparent; color: var(--sd-text-primary); font: 400 12px / 16px var(--sd-font-sans); text-align: left; cursor: pointer; transition: background-color 120ms ease-out, border-color 120ms ease-out, transform 80ms ease-out; }",
    ".sd-row > :first-child { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }",
    ".sd-row > :last-child:not(:first-child) { flex-shrink: 0; }",
    ".sd-row:hover { background: rgba(255, 255, 255, 0.08); border-color: rgba(255, 255, 255, 0.08); }",
    ".sd-row:active { background: rgba(255, 255, 255, 0.13); transform: scale(0.985); }",
    ".sd-row:focus-visible { outline: 2px solid var(--sd-accent); outline-offset: -2px; }",
    '[data-appearance="light"] .sd-row:hover { background: rgba(15, 23, 42, 0.06); border-color: rgba(15, 23, 42, 0.07); }',
    '[data-appearance="light"] .sd-row:active { background: rgba(15, 23, 42, 0.1); }',
    '[data-reduced-transparency="true"] .sd-row:hover { background: #2a2a30; border-color: rgba(255, 255, 255, 0.14); }',
    '[data-reduced-transparency="true"] .sd-row:active { background: #34343b; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-row:hover { background: #e8e8ec; border-color: rgba(15, 23, 42, 0.14); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-row:active { background: #dcdce2; }',
    ".sd-badge { display: inline-flex; flex-shrink: 0; align-items: center; justify-content: center; gap: 4px; height: 18px; min-width: 18px; padding: 0 6px; border-radius: var(--sd-radius-pill); border: 0.5px solid rgba(255, 255, 255, 0.16); background: rgba(255, 255, 255, 0.09); color: var(--sd-text-primary); font: 600 10.5px / 14px var(--sd-font-mono); font-variant-numeric: tabular-nums; white-space: nowrap; }",
    ".sd-badge--accent { background: color-mix(in srgb, var(--sd-accent) 18%, transparent); border-color: color-mix(in srgb, var(--sd-accent) 36%, transparent); }",
    ".sd-badge--success { background: color-mix(in srgb, var(--sd-success) 16%, transparent); border-color: color-mix(in srgb, var(--sd-success) 34%, transparent); }",
    ".sd-badge--warning { background: color-mix(in srgb, var(--sd-warning) 16%, transparent); border-color: color-mix(in srgb, var(--sd-warning) 34%, transparent); }",
    ".sd-badge--danger { background: color-mix(in srgb, var(--sd-danger) 16%, transparent); border-color: color-mix(in srgb, var(--sd-danger) 34%, transparent); }",
    '[data-appearance="light"] .sd-badge { background: rgba(15, 23, 42, 0.07); border-color: rgba(15, 23, 42, 0.12); }',
    '[data-reduced-transparency="true"] .sd-badge { background: #2c2c34; border: 1px solid rgba(255, 255, 255, 0.18); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-badge { background: #e4e6ec; border-color: rgba(15, 23, 42, 0.16); }',
    ".sd-divider { display: block; flex-shrink: 0; width: 100%; height: 0; margin: 6px 0; border: none; border-top: 0.5px solid rgba(255, 255, 255, 0.12); }",
    '[data-appearance="light"] .sd-divider { border-top-color: rgba(15, 23, 42, 0.1); }',
    '[data-reduced-transparency="true"] .sd-divider { border-top: 1px solid rgba(255, 255, 255, 0.18); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-divider { border-top-color: rgba(15, 23, 42, 0.18); }',
    ".sd-empty { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px; width: 100%; min-height: 56px; padding: 14px 12px; border: none; background: transparent; color: var(--sd-text-secondary); font: 400 12px / 17px var(--sd-font-sans); text-align: center; }",
    '[data-reduced-motion="true"] :is(.sd-btn, .sd-btn-primary, .sd-icon-btn, .sd-input, .sd-segmented-btn, .sd-row) { transition: none; transform: none; }',
    "@media (prefers-reduced-motion: reduce) { :is(.sd-btn, .sd-btn-primary, .sd-icon-btn, .sd-input, .sd-segmented-btn, .sd-row) { transition: none; transform: none; } }",
  ];
}

/** 生成沙箱全高弹性根容器与内部滚动区轻量布局辅助样式规则（强制零二次模糊）。 */
function buildSandboxLayoutHelperStyles(): string[] {
  return [
    ".sd-widget-root { width: 100%; height: 100%; display: flex; flex-direction: column; gap: var(--sd-card-gap, 8px); min-height: 0; overflow: hidden; backdrop-filter: none; -webkit-backdrop-filter: none; }",
    ".sd-scroll { flex: 1 1 auto; min-height: 0; overflow-y: auto; overflow-x: hidden; scrollbar-width: thin; backdrop-filter: none; -webkit-backdrop-filter: none; }",
  ];
}

/** 生成基于 data-card-ink 与 data-has-backdrop 的单卡墨水极性覆写规则，解决亮色系统配深底图发黑问题。 */
function buildSandboxCardInkOverrideStyles(): string[] {
  return [
    'html[data-card-ink="light"][data-has-backdrop="true"] { --sd-text-primary: rgba(245, 248, 255, 0.96); --sd-text-secondary: rgba(218, 226, 240, 0.86); }',
    'html[data-card-ink="light"][data-has-backdrop="true"] :is(.sd-bento-tile, .sd-glass-inset) { background: var(--sd-card-tile-bg, rgba(255, 255, 255, 0.11)); border-color: var(--sd-card-tile-border, rgba(255, 255, 255, 0.18)); box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.14); color: var(--sd-text-primary); }',
    'html[data-card-ink="light"][data-has-backdrop="true"] :is(.sd-btn, .sd-icon-btn, .sd-glass-pill, .sd-badge) { background: var(--sd-card-tile-bg, rgba(255, 255, 255, 0.12)); border-color: var(--sd-card-tile-border, rgba(255, 255, 255, 0.2)); color: var(--sd-text-primary); box-shadow: none; }',
    'html[data-card-ink="light"][data-has-backdrop="true"] :is(.sd-btn, .sd-icon-btn):hover:not(:disabled) { background: rgba(255, 255, 255, 0.2); color: #ffffff; }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-input { background: rgba(10, 14, 22, 0.36); border-color: rgba(255, 255, 255, 0.22); color: var(--sd-text-primary); }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-segmented { background: rgba(10, 14, 22, 0.32); border-color: rgba(255, 255, 255, 0.18); }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-segmented-btn { color: var(--sd-text-secondary); }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-segmented-btn--active { background: rgba(255, 255, 255, 0.22); border-color: rgba(255, 255, 255, 0.28); color: #ffffff; box-shadow: none; }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-row:hover { background: rgba(255, 255, 255, 0.12); border-color: rgba(255, 255, 255, 0.12); }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-divider { border-top-color: rgba(255, 255, 255, 0.18); }',
    'html[data-card-ink="dark"][data-has-backdrop="true"] { --sd-text-primary: rgba(20, 23, 30, 0.95); --sd-text-secondary: rgba(58, 68, 84, 0.88); }',
    'html[data-card-ink="dark"][data-has-backdrop="true"] :is(.sd-bento-tile, .sd-glass-inset, .sd-btn, .sd-segmented) { background: var(--sd-card-tile-bg, rgba(255, 255, 255, 0.62)); border-color: var(--sd-card-tile-border, rgba(23, 26, 33, 0.12)); color: var(--sd-text-primary); }',
    'html[data-widget-preset="warm_paper"] :is(.sd-bento-tile, .sd-glass-inset) { background: var(--sd-card-tile-bg); border-color: var(--sd-card-tile-border); }',
    'html[data-widget-preset="editorial_mono"] .sd-bento-tile { border-color: var(--sd-card-tile-border); }',
  ];
}

/** 组装全部 11 项交互原语、15 项标准脚手架槽位与单卡墨水覆写 CSS 规则列表。 */
export function buildSandboxInteractiveStyles(): string[] {
  return [
    ...buildSandboxButtonStyles(),
    ...buildSandboxIconAndInputStyles(),
    ...buildSandboxSegmentedStyles(),
    ...buildSandboxRowAndDisplayStyles(),
    ...buildSandboxLayoutHelperStyles(),
    ...buildSandboxCardInkOverrideStyles(),
    ...buildSandboxScaffoldStyles(),
  ];
}

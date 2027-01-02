// 生成 ADR-0014 统一小组件 15 项标准脚手架槽位的 Apple Liquid Glass 样式规则。

/** 生成 15 项标准槽位零二次模糊红线、隐藏态兜底及顶栏主体底栏基础样式规则。 */
function buildScaffoldLayoutSlotStyles(): string[] {
  return [
    ".sd-widget-root, .sd-scroll, .sd-w-header, .sd-w-title-group, .sd-w-title, .sd-w-subtitle, .sd-w-status, .sd-w-body, .sd-w-section, .sd-w-footer, .sd-w-actions, .sd-w-loading, .sd-w-error, .sd-w-banner, .sd-empty { backdrop-filter: none; -webkit-backdrop-filter: none; }",
    "[hidden] { display: none !important; }",
    ".sd-scroll { scrollbar-color: rgba(255, 255, 255, 0.2) transparent; }",
    ".sd-scroll::-webkit-scrollbar { width: 4px; height: 4px; }",
    ".sd-scroll::-webkit-scrollbar-thumb { border-radius: var(--sd-radius-pill); background: rgba(255, 255, 255, 0.2); }",
    ".sd-w-header { display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-shrink: 0; min-height: 22px; }",
    ".sd-w-title-group { display: flex; flex-direction: column; justify-content: center; gap: 1px; min-width: 0; flex: 1 1 auto; }",
    ".sd-w-title-group--inline { flex-direction: row; align-items: baseline; gap: 6px; }",
    ".sd-w-title { margin: 0; color: var(--sd-text-primary); font: 600 13px / 17px var(--sd-font-sans); letter-spacing: -0.008em; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }",
    ".sd-w-subtitle { margin: 0; color: var(--sd-text-secondary); font: 400 11px / 14px var(--sd-font-sans); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }",
    ".sd-w-status { display: inline-flex; align-items: center; justify-content: flex-end; gap: 5px; flex-shrink: 0; }",
    ".sd-w-body { flex: 1 1 auto; min-height: 0; display: flex; flex-direction: column; gap: var(--sd-card-gap, 8px); overflow: hidden; }",
    ".sd-w-section { display: flex; flex-direction: column; gap: 6px; min-width: 0; }",
    ".sd-w-section + .sd-w-section { padding-top: 6px; border-top: 0.5px solid rgba(255, 255, 255, 0.11); }",
    ".sd-w-footer { display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-shrink: 0; min-height: 26px; padding-top: 6px; border-top: 0.5px solid rgba(255, 255, 255, 0.11); color: var(--sd-text-secondary); font: 500 10.5px / 14px var(--sd-font-mono); font-variant-numeric: tabular-nums; }",
    ".sd-w-actions { display: inline-flex; align-items: center; justify-content: flex-end; gap: 6px; flex-shrink: 0; flex-wrap: nowrap; }",
  ];
}

/** 生成标准运行态加载骨架脉冲、可恢复错误区与语义提示横幅样式规则。 */
function buildScaffoldFeedbackSlotStyles(): string[] {
  return [
    "@keyframes sd-w-pulse { 0%, 100% { opacity: 0.45; } 50% { opacity: 0.92; } }",
    ".sd-w-loading { flex: 1 1 auto; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px; min-height: 56px; padding: 12px; color: var(--sd-text-secondary); font: 400 12px / 17px var(--sd-font-sans); text-align: center; }",
    ".sd-w-loading-bar { width: 68%; max-width: 180px; height: 8px; border-radius: var(--sd-radius-pill); background: rgba(255, 255, 255, 0.1); animation: sd-w-pulse 1400ms ease-in-out infinite; }",
    ".sd-w-error { display: flex; align-items: center; justify-content: space-between; gap: 8px; width: 100%; padding: 8px 10px; border-radius: var(--sd-radius-inner, 10px); border: 0.5px solid color-mix(in srgb, var(--sd-danger) 38%, transparent); background: color-mix(in srgb, var(--sd-danger) 14%, rgba(28, 16, 18, 0.42)); color: #ffb4ae; font: 500 12px / 16px var(--sd-font-sans); }",
    ".sd-w-banner { display: flex; align-items: center; justify-content: space-between; gap: 6px; flex-shrink: 0; min-height: 26px; padding: 4px 9px; border-radius: 8px; border: 0.5px solid rgba(255, 255, 255, 0.12); background: rgba(255, 255, 255, 0.065); color: var(--sd-text-primary); font: 500 11.5px / 15px var(--sd-font-sans); }",
    ".sd-w-banner--accent { background: color-mix(in srgb, var(--sd-accent) 16%, transparent); border-color: color-mix(in srgb, var(--sd-accent) 34%, transparent); }",
    ".sd-w-banner--success { background: color-mix(in srgb, var(--sd-success) 15%, transparent); border-color: color-mix(in srgb, var(--sd-success) 34%, transparent); }",
    ".sd-w-banner--warning { background: color-mix(in srgb, var(--sd-warning) 15%, transparent); border-color: color-mix(in srgb, var(--sd-warning) 34%, transparent); }",
  ];
}

/** 生成标准脚手架槽位在 Light 外观与无障碍降低透明度下的实面降级样式规则。 */
function buildScaffoldThemeOverrideStyles(): string[] {
  return [
    '[data-appearance="light"] .sd-scroll { scrollbar-color: rgba(15, 23, 42, 0.18) transparent; }',
    '[data-appearance="light"] .sd-scroll::-webkit-scrollbar-thumb { background: rgba(15, 23, 42, 0.18); }',
    '[data-appearance="light"] .sd-w-section + .sd-w-section, [data-appearance="light"] .sd-w-footer { border-top-color: rgba(15, 23, 42, 0.09); }',
    '[data-appearance="light"] .sd-w-loading-bar { background: rgba(15, 23, 42, 0.09); }',
    '[data-appearance="light"] .sd-w-error { border-color: color-mix(in srgb, var(--sd-danger) 30%, transparent); background: color-mix(in srgb, var(--sd-danger) 11%, rgba(255, 255, 255, 0.62)); color: #8f1d1e; }',
    '[data-appearance="light"] .sd-w-banner { border-color: rgba(15, 23, 42, 0.1); background: rgba(15, 23, 42, 0.055); }',
    '[data-reduced-transparency="true"] .sd-scroll { scrollbar-color: rgba(255, 255, 255, 0.34) transparent; }',
    '[data-reduced-transparency="true"] .sd-scroll::-webkit-scrollbar-thumb { background: rgba(255, 255, 255, 0.34); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-scroll { scrollbar-color: rgba(15, 23, 42, 0.3) transparent; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-scroll::-webkit-scrollbar-thumb { background: rgba(15, 23, 42, 0.3); }',
    '[data-reduced-transparency="true"] .sd-w-section + .sd-w-section, [data-reduced-transparency="true"] .sd-w-footer { border-top: 1px solid rgba(255, 255, 255, 0.18); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-w-section + .sd-w-section, [data-reduced-transparency="true"][data-appearance="light"] .sd-w-footer { border-top-color: rgba(15, 23, 42, 0.16); }',
    '[data-reduced-transparency="true"] .sd-w-loading-bar { background: #2e313b; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-w-loading-bar { background: #dfe2e8; }',
    '[data-reduced-transparency="true"] .sd-w-error { border: 1px solid rgba(255, 147, 139, 0.42); background: #361f22; color: #ffd0cc; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-w-error { border-color: rgba(189, 40, 41, 0.34); background: #fce8e8; color: #7f1819; }',
    '[data-reduced-transparency="true"] .sd-w-banner { border: 1px solid rgba(255, 255, 255, 0.18); background: #282b33; color: #f1f4fa; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-w-banner { border-color: rgba(15, 23, 42, 0.16); background: #eaecef; color: #171a21; }',
  ];
}

/** 生成标准脚手架槽位在模糊底图单卡墨水极性与减弱动态效果下的覆写样式规则。 */
function buildScaffoldCardInkAndMotionStyles(): string[] {
  return [
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-scroll { scrollbar-color: rgba(255, 255, 255, 0.26) transparent; }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-scroll::-webkit-scrollbar-thumb { background: rgba(255, 255, 255, 0.26); }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-section + .sd-w-section, html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-footer { border-top-color: rgba(255, 255, 255, 0.18); }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-loading-bar { background: rgba(255, 255, 255, 0.16); }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-error { border-color: rgba(255, 147, 139, 0.42); background: color-mix(in srgb, var(--sd-danger) 22%, rgba(16, 12, 16, 0.58)); color: #ffd4d0; }',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-banner { border-color: var(--sd-card-tile-border, rgba(255, 255, 255, 0.18)); background: var(--sd-card-tile-bg, rgba(12, 16, 24, 0.34)); color: var(--sd-text-primary); }',
    'html[data-card-ink="dark"][data-has-backdrop="true"] .sd-scroll { scrollbar-color: rgba(23, 26, 33, 0.22) transparent; }',
    'html[data-card-ink="dark"][data-has-backdrop="true"] .sd-scroll::-webkit-scrollbar-thumb { background: rgba(23, 26, 33, 0.22); }',
    'html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-section + .sd-w-section, html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-footer { border-top-color: rgba(23, 26, 33, 0.12); }',
    'html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-loading-bar { background: rgba(23, 26, 33, 0.12); }',
    'html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-error { border-color: rgba(189, 40, 41, 0.3); background: color-mix(in srgb, var(--sd-danger) 12%, rgba(255, 255, 255, 0.78)); color: #7f1819; }',
    'html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-banner { border-color: var(--sd-card-tile-border, rgba(23, 26, 33, 0.12)); background: var(--sd-card-tile-bg, rgba(255, 255, 255, 0.68)); color: var(--sd-text-primary); }',
    '[data-reduced-motion="true"] .sd-w-loading-bar { animation: none; opacity: 0.72; }',
    "@media (prefers-reduced-motion: reduce) { .sd-w-loading-bar { animation: none; opacity: 0.72; } }",
  ];
}

/** 组装全部 15 项统一小组件标准脚手架槽位的 Apple Liquid Glass 样式规则列表。 */
export function buildSandboxScaffoldStyles(): string[] {
  return [
    ...buildScaffoldLayoutSlotStyles(),
    ...buildScaffoldFeedbackSlotStyles(),
    ...buildScaffoldThemeOverrideStyles(),
    ...buildScaffoldCardInkAndMotionStyles(),
  ];
}

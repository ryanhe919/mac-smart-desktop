// 组装含严格 CSP、HTML 壳清洗、19 项 Liquid Glass 变量、Bento 与 11 项交互原语及健康探针 SDK 的沙箱文档。
import type { LiquidGlassTokenMap, ThemeState } from "@bridge/types";
import { resolveLiquidGlassTokens } from "@design-system/themeTokens";
import type { SandboxAppearanceSyncPayload } from "@design-system/widgetAppearance";
import { HTML_ENTITY_DECODE_MAP, SANDBOX_CONSTANTS } from "./constants";
import { buildSandboxInteractiveStyles, resolveSandboxAccentInk } from "./sandboxInteractiveStyles";
import { buildSandboxSdkScript } from "./sandboxSdkScript";

/** 组装隔离沙箱微组件 HTML 文档所需的输入参数定义。 */
export interface AssembleSandboxDocumentParams {
  html: string;
  channelToken: string;
  theme: ThemeState;
  tokens?: LiquidGlassTokenMap;
  initialState?: Record<string, unknown>;
  initialPluginConfig?: Record<string, unknown>;
  appearanceSync?: SandboxAppearanceSyncPayload;
}

/** 规范化清洗沙箱 HTML 片段后提取的自定义样式与主体内容结构。 */
interface NormalizedSandboxHtml {
  extractedCss: string;
  bodyHtml: string;
}

/** 将 19 项 Liquid Glass CSS 变量、单卡风格覆盖变量与强调色前景墨色序列化为 :root 声明块文本。 */
function buildRootTokenDeclarations(
  tokens: LiquidGlassTokenMap,
  accentInk: string,
  appearanceVars?: Readonly<Record<string, string>>,
): string {
  const merged: Record<string, string> = { ...tokens, ...(appearanceVars ?? {}) };
  const tokenLines = Object.entries(merged).map(([name, value]) => `${name}: ${value};`);
  tokenLines.push(`${SANDBOX_CONSTANTS.ACCENT_INK_CSS_VAR}: ${accentInk};`);
  return tokenLines.join("\n  ");
}

/** 从一段 HTML 文本中提取全部内联 style 标签内的 CSS 规则列表。 */
function collectInlineStyles(fragment: string): string[] {
  const styles: string[] = [];
  const regex = new RegExp(
    SANDBOX_CONSTANTS.STYLE_TAG_PATTERN.source,
    SANDBOX_CONSTANTS.STYLE_TAG_PATTERN.flags,
  );
  for (const match of fragment.matchAll(regex)) {
    const css = match[1]?.trim();
    if (css !== undefined && css.length > 0) {
      styles.push(css);
    }
  }
  return styles;
}

/** 清洗误含完整 HTML 文档壳的 AI 沙箱片段，保留内联样式、主体与尾部脚本。 */
export function normalizeSandboxHtml(rawHtml: string): NormalizedSandboxHtml {
  if (!SANDBOX_CONSTANTS.DOCUMENT_SHELL_DETECT_PATTERN.test(rawHtml)) {
    return { extractedCss: "", bodyHtml: rawHtml };
  }
  const styles: string[] = [];
  const withoutDoctype = rawHtml.replace(SANDBOX_CONSTANTS.DOCTYPE_STRIP_PATTERN, "");
  const withoutHead = withoutDoctype.replace(
    SANDBOX_CONSTANTS.HEAD_BLOCK_PATTERN,
    (_full, headContent: string) => {
      styles.push(...collectInlineStyles(headContent));
      return "";
    },
  );
  const bodyMatch = SANDBOX_CONSTANTS.BODY_BLOCK_PATTERN.exec(withoutHead);
  let bodyContent = withoutHead;
  if (bodyMatch !== null) {
    const innerBody = bodyMatch[1] ?? "";
    const outsideBody = withoutHead.replace(bodyMatch[0], "");
    const trailingScripts = outsideBody.match(SANDBOX_CONSTANTS.SCRIPT_TAG_PATTERN) ?? [];
    bodyContent = `${innerBody}${trailingScripts.join("")}`;
  }
  const cleanedBody = bodyContent.replace(SANDBOX_CONSTANTS.SHELL_TAG_STRIP_PATTERN, "").trim();
  return { extractedCss: styles.join("\n"), bodyHtml: cleanedBody };
}

/** 还原常见 HTML 实体并折叠空白为小写文本以供沙箱标题去重比对。 */
function normalizeComparableText(raw: string): string {
  const decoded = raw.replace(
    SANDBOX_CONSTANTS.HTML_ENTITY_PATTERN,
    (entity) => HTML_ENTITY_DECODE_MAP[entity.toLowerCase()] ?? entity,
  );
  return decoded.replace(SANDBOX_CONSTANTS.WHITESPACE_COLLAPSE_PATTERN, " ").trim().toLowerCase();
}

/** 提取标题主分隔符之前的有效前缀并按 ASCII 与非 ASCII 最小长度过滤短词。 */
function extractTitlePrefix(normalizedTitle: string): string | null {
  const candidate =
    normalizedTitle.split(SANDBOX_CONSTANTS.TITLE_PREFIX_SEPARATOR_PATTERN)[0]?.trim() ?? "";
  if (candidate.length === 0 || candidate === normalizedTitle) {
    return null;
  }
  const minLength = SANDBOX_CONSTANTS.ASCII_ONLY_PATTERN.test(candidate)
    ? SANDBOX_CONSTANTS.MIN_ASCII_PREFIX_LENGTH
    : SANDBOX_CONSTANTS.MIN_NON_ASCII_PREFIX_LENGTH;
  return candidate.length >= minLength ? candidate : null;
}

/** 转义正则特殊元字符以便安全构造字面量词边界匹配模式。 */
function escapeRegExp(raw: string): string {
  return raw.replace(SANDBOX_CONSTANTS.REGEX_META_CHAR_PATTERN, "\\$&");
}

/** 判断候选题头是否在可见正文开头头部区域内满足词边界或子串匹配。 */
function matchesVisibleHeaderText(visibleText: string, candidate: string): boolean {
  if (!SANDBOX_CONSTANTS.ASCII_ONLY_PATTERN.test(candidate)) {
    const matchIndex = visibleText.indexOf(candidate);
    return matchIndex !== -1 && matchIndex < SANDBOX_CONSTANTS.TITLE_HEADER_ZONE_MAX_OFFSET;
  }
  const escaped = escapeRegExp(candidate);
  const leading = SANDBOX_CONSTANTS.ASCII_WORD_START_PATTERN.test(candidate)
    ? SANDBOX_CONSTANTS.WORD_BOUNDARY_TOKEN
    : "";
  const trailing = SANDBOX_CONSTANTS.ASCII_WORD_END_PATTERN.test(candidate)
    ? SANDBOX_CONSTANTS.WORD_BOUNDARY_TOKEN
    : "";
  const match = new RegExp(`${leading}${escaped}${trailing}`).exec(visibleText);
  return match !== null && match.index < SANDBOX_CONSTANTS.TITLE_HEADER_ZONE_MAX_OFFSET;
}

/** 判断沙箱 HTML 是否已自带标题或头部元素，供宿主外壳隐藏重复顶标。 */
export function hasEmbeddedSandboxTitle(html: string, title: string): boolean {
  const bodyHtml = normalizeSandboxHtml(html).bodyHtml;
  const visibleMarkup = bodyHtml
    .replace(SANDBOX_CONSTANTS.HTML_COMMENT_PATTERN, "")
    .replace(SANDBOX_CONSTANTS.SCRIPT_TAG_PATTERN, "")
    .replace(SANDBOX_CONSTANTS.STYLE_TAG_PATTERN, "");
  if (
    SANDBOX_CONSTANTS.EMBEDDED_HEADING_PATTERN.test(visibleMarkup) ||
    SANDBOX_CONSTANTS.EMBEDDED_TITLE_CLASS_PATTERN.test(visibleMarkup)
  ) {
    return true;
  }
  const normalizedTitle = normalizeComparableText(title);
  if (normalizedTitle.length < SANDBOX_CONSTANTS.MIN_TITLE_MATCH_LENGTH) {
    return false;
  }
  const visibleText = normalizeComparableText(
    visibleMarkup.replace(SANDBOX_CONSTANTS.HTML_TAG_STRIP_PATTERN, " "),
  );
  if (matchesVisibleHeaderText(visibleText, normalizedTitle)) {
    return true;
  }
  const prefix = extractTitlePrefix(normalizedTitle);
  return prefix !== null && matchesVisibleHeaderText(visibleText, prefix);
}

/** 生成沙箱内 8 个 Apple WidgetKit Bento 工具类样式（覆盖暗亮与降透明且零嵌套模糊）。 */
function buildSandboxBentoUtilityStyles(): string[] {
  return [
    ".sd-bento-grid { display: grid; gap: var(--sd-card-gap, 8px); grid-template-columns: repeat(auto-fit, minmax(84px, 1fr)); }",
    ".sd-bento-grid--2 { grid-template-columns: repeat(2, minmax(0, 1fr)); }",
    ".sd-bento-grid--3 { grid-template-columns: repeat(3, minmax(0, 1fr)); }",
    ".sd-bento-tile { border-radius: var(--sd-radius-inner, 12px); padding: 9px 10px; background: rgba(255, 255, 255, 0.055); border: 0.5px solid rgba(255, 255, 255, 0.10); box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.12); backdrop-filter: none; -webkit-backdrop-filter: none; }",
    '[data-appearance="light"] .sd-bento-tile { background: rgba(255, 255, 255, 0.46); border-color: rgba(15, 23, 42, 0.08); box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.72); }',
    '[data-reduced-transparency="true"] .sd-bento-tile { background: #26262C; border-color: rgba(255, 255, 255, 0.14); box-shadow: none; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-bento-tile { background: #EAECEF; border-color: rgba(15, 23, 42, 0.12); box-shadow: none; }',
    ".sd-hero-value { font-family: var(--sd-card-surface-font-display, var(--sd-font-sans)); font-size: 26px; line-height: 30px; font-weight: 600; letter-spacing: -0.025em; font-variant-numeric: tabular-nums; color: var(--sd-text-primary); }",
    ".sd-sub-label { font-size: 11px; line-height: 14px; font-weight: 500; color: var(--sd-text-secondary); }",
    ".sd-accent-pill { display: inline-flex; flex-shrink: 0; align-items: center; gap: 4px; height: 20px; padding: 0 8px; white-space: nowrap; border-radius: var(--sd-radius-pill); font-size: 11px; font-weight: 500; background: color-mix(in srgb, var(--sd-accent) 18%, transparent); border: 0.5px solid color-mix(in srgb, var(--sd-accent) 38%, transparent); color: var(--sd-text-primary); backdrop-filter: none; -webkit-backdrop-filter: none; }",
    '[data-appearance="light"] .sd-accent-pill { background: color-mix(in srgb, var(--sd-accent) 12%, transparent); border-color: color-mix(in srgb, var(--sd-accent) 28%, transparent); }',
    '[data-reduced-transparency="true"] .sd-accent-pill { background: color-mix(in srgb, var(--sd-accent) 26%, #23262D); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-accent-pill { background: color-mix(in srgb, var(--sd-accent) 16%, #F3F5F8); }',
    ".sd-status-dot { display: inline-block; width: 7px; height: 7px; flex-shrink: 0; border-radius: 9999px; background: var(--sd-success); box-shadow: 0 0 6px color-mix(in srgb, var(--sd-success) 55%, transparent); }",
    ".sd-status-dot--accent { background: var(--sd-accent); box-shadow: 0 0 6px color-mix(in srgb, var(--sd-accent) 55%, transparent); }",
    ".sd-status-dot--warning { background: var(--sd-warning); box-shadow: 0 0 6px color-mix(in srgb, var(--sd-warning) 55%, transparent); }",
    ".sd-status-dot--danger { background: var(--sd-danger); box-shadow: 0 0 6px color-mix(in srgb, var(--sd-danger) 55%, transparent); }",
    '[data-reduced-transparency="true"] .sd-status-dot { box-shadow: none; }',
    ".sd-progress-track { width: 100%; height: 6px; border-radius: var(--sd-radius-pill); overflow: hidden; background: rgba(255, 255, 255, 0.10); }",
    '[data-appearance="light"] .sd-progress-track { background: rgba(15, 23, 42, 0.09); }',
    '[data-reduced-transparency="true"] .sd-progress-track { background: #32323A; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-progress-track { background: #DCDCE2; }',
    ".sd-progress-fill { height: 100%; border-radius: var(--sd-radius-pill); background: linear-gradient(90deg, var(--sd-accent) 0%, color-mix(in srgb, var(--sd-accent) 68%, #ffffff) 100%); }",
    '[data-appearance="light"] .sd-progress-fill { background: linear-gradient(90deg, var(--sd-accent) 0%, color-mix(in srgb, var(--sd-accent) 78%, #60a5fa) 100%); }',
    '[data-reduced-transparency="true"] .sd-progress-fill { background: var(--sd-accent); }',
  ];
}

/** 生成注入沙箱 iframe 的基础透明 Reset 与 Apple Liquid Glass 全量展示及交互原语样式。 */
function buildSandboxBaseStyles(
  tokens: LiquidGlassTokenMap,
  accentInk: string,
  extractedCss: string,
  appearanceVars?: Readonly<Record<string, string>>,
): string {
  const baseLines = [
    `:root {\n  color-scheme: dark light;\n  ${buildRootTokenDeclarations(tokens, accentInk, appearanceVars)}\n}`,
    "*, *::before, *::after { box-sizing: border-box; }",
    "html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: transparent; color: var(--sd-text-primary); font-family: var(--sd-font-sans); -webkit-font-smoothing: antialiased; text-rendering: optimizeLegibility; overflow: auto; scrollbar-width: thin; scrollbar-color: transparent transparent; }",
    "h1, h2, h3, h4, p, ul, ol { margin: 0; }",
    "ul, ol { padding: 0; list-style: none; }",
    "body:hover { scrollbar-color: rgba(255, 255, 255, 0.16) transparent; }",
    ".sd-glass-card { position: relative; border-radius: var(--sd-radius-outer); background: var(--sd-glass-bg-subtle); border: 1px solid var(--sd-glass-specular-border); box-shadow: var(--sd-glass-inner-glow); color: var(--sd-text-primary); backdrop-filter: none; -webkit-backdrop-filter: none; }",
    ".sd-glass-pill { display: inline-flex; flex-shrink: 0; align-items: center; justify-content: center; gap: 4px; white-space: nowrap; border-radius: var(--sd-radius-pill); background: rgba(255, 255, 255, 0.08); border: 0.5px solid rgba(255, 255, 255, 0.14); padding: 3px 10px; color: var(--sd-text-primary); font-size: 12px; line-height: 16px; backdrop-filter: none; -webkit-backdrop-filter: none; }",
    ".sd-glass-inset { border-radius: var(--sd-radius-inner); background: rgba(255, 255, 255, 0.05); border: 0.5px solid rgba(255, 255, 255, 0.09); color: var(--sd-text-primary); backdrop-filter: none; -webkit-backdrop-filter: none; }",
    '[data-appearance="light"] .sd-glass-pill { background: rgba(15, 23, 42, 0.06); border-color: rgba(15, 23, 42, 0.10); }',
    '[data-appearance="light"] .sd-glass-inset { background: rgba(15, 23, 42, 0.04); border-color: rgba(15, 23, 42, 0.08); }',
    '[data-reduced-transparency="true"] .sd-glass-pill { background: #25282E; border-color: rgba(242, 247, 255, 0.20); }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-glass-pill { background: #EDF0F4; border-color: rgba(34, 47, 78, 0.16); }',
    '[data-reduced-transparency="true"] .sd-glass-inset { background: #2B2E36; }',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-glass-inset { background: #EDF0F4; }',
    ...buildSandboxBentoUtilityStyles(),
    ...buildSandboxInteractiveStyles(),
    ".sd-mono-tabular { font-family: var(--sd-font-mono); font-variant-numeric: tabular-nums; }",
    ".sd-text-primary { color: var(--sd-text-primary); }",
    ".sd-text-secondary { color: var(--sd-text-secondary); }",
    ".sd-truncate { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }",
    '[data-reduced-motion="true"] *, [data-reduced-motion="true"] *::before, [data-reduced-motion="true"] *::after { animation: none !important; transition: none !important; }',
    "@media (prefers-reduced-motion: reduce) { *, *::before, *::after { animation: none !important; transition: none !important; } }",
  ];
  if (extractedCss.length > 0) {
    baseLines.push(extractedCss);
  }
  return baseLines.join("\n");
}

/** 组装包含严格 CSP、壳清洗、完整 Liquid Glass 与交互原语样式及健康探测 SDK 的沙箱文档。 */
export function assembleSandboxDocument(params: AssembleSandboxDocumentParams): string {
  const tokens = params.tokens ?? resolveLiquidGlassTokens(params.theme);
  const effectiveAccent = params.appearanceSync?.cssVars["--sd-accent"] ?? params.theme.accentColor;
  const accentInk = resolveSandboxAccentInk(effectiveAccent);
  const initialState = params.initialState ?? {};
  const initialPluginConfig = params.initialPluginConfig ?? {};
  const normalized = normalizeSandboxHtml(params.html);
  const styleText = buildSandboxBaseStyles(
    tokens,
    accentInk,
    normalized.extractedCss,
    params.appearanceSync?.cssVars,
  );
  const sdkScript = buildSandboxSdkScript(params.channelToken, initialState, initialPluginConfig);
  const { appearance, wallpaperTone, reducedTransparency, reducedMotion } = params.theme;
  const sync = params.appearanceSync;
  const presetAttr = sync === undefined ? "" : ` data-widget-preset="${sync.preset}"`;
  const inkAttr =
    sync === undefined
      ? ` data-card-ink="${appearance === "dark" ? "light" : "dark"}"`
      : ` data-card-ink="${sync.cardInk}"`;
  const backdropAttr = sync === undefined ? "" : ` data-has-backdrop="${String(sync.hasBackdrop)}"`;
  const densityAttr = sync === undefined ? "" : ` data-density="${sync.density}"`;

  return [
    "<!doctype html>",
    `<html lang="zh-CN" data-appearance="${appearance}" data-wallpaper-tone="${wallpaperTone}" data-reduced-transparency="${String(reducedTransparency)}" data-reduced-motion="${String(reducedMotion)}"${presetAttr}${inkAttr}${backdropAttr}${densityAttr}>`,
    "<head>",
    '<meta charset="utf-8" />',
    `<meta http-equiv="Content-Security-Policy" content="${SANDBOX_CONSTANTS.STRICT_CSP}" />`,
    `<style>${styleText}</style>`,
    `<script>${sdkScript}</script>`,
    "</head>",
    `<body>${normalized.bodyHtml}</body>`,
    "</html>",
  ].join("");
}

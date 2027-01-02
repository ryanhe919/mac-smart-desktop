// 扩展 LLMConstants 收口高创造力小组件生成、模板路由关键词与跨源洞察简报系统提示词。
import Foundation

/// 扩展 LLMConstants 集中管理组件生成器、单组件视觉质量闭环与跨源上下文简报提示词及常量。
public extension LLMConstants {
    static let widgetVisualMaxRounds: Int = 3 // 单组件可视化质量审核与多模态精修最大轮次
    static let visualCritiqueSingleWidgetGeometryWeight: Double = 0.20 // 单组件融合评分中确定性几何得分权重
    static let visualCritiqueSingleWidgetVisionWeight: Double = 0.80 // 单组件融合评分中多模态视觉评审权重
    static let widgetVisualPromotionMinRound: Int = 3 // 允许触发溢出智能晋升一档尺寸的最早精修轮次
    static let widgetVisualOverflowPromotionThreshold: Int = 2 // 触发第三轮溢出尺寸晋升所需的前序连续裁切轮次数
    static let widgetVisualRoundVerifyingFormat: String =
        "正在进行第 %d/%d 轮视觉与运行期质量审校…" // 单组件指定轮次视觉与运行期质量审校进度文案模板
    static let widgetVisualRoundRefiningFormat: String =
        "第 %d 轮评分 %d/100（目标 ≥ 85），正结合实渲染截图自动精修（第 %d/%d 轮）…" // 单组件带实图自动精修进度文案模板
    static let widgetVisualRejectedSummaryFormat: String =
        "小组件未通过严格质量审核（最高评分 %d/100，要求 ≥ %d 且无 P0 缺陷）：%@" // 对话设计工具因未达准入底线拒收的摘要模板
    static let widgetGenerationRejectedFormat: String =
        "小组件经 %d 轮视觉与质量审核仍未达标（最高评分 %d/100，要求 ≥ %d 且无 P0 缺陷）：%@" // 传统生成路径因未达准入底线拒收的错误模板
    static let agentDesignCompletedWithScoreFormat: String =
        "已新建桌面小组件「%@」（质量评分 %d/100）" // 新建组件通过质量审校并落盘的带评分摘要模板
    static let agentBeautifyCompletedWithScoreFormat: String =
        "已美化升级组件「%@」（质量评分 %d/100）" // 美化组件通过质量审校并落盘的带评分摘要模板
    static let visualCritiqueFallbackSummary: String = "视觉质量未达标" // 审校报告缺失摘要时的默认兜底拒收原因文本
    static let visualCritiqueCancelledSummary: String = "视觉审校已取消" // 外部任务取消时非抛错视觉审校返回的终止摘要文案
    static let gatewayDraftAuditRetryProgressFormat: String =
        "初稿未通过安全审计，正在自动修正重试（第 %d/%d 次）…" // 草稿校验或安全审计失败后进入自修正重试的中文进度提示模板
    static let sandboxDefineWidgetCallPattern: String =
        #"\bSmartDesktop\s*\.\s*defineWidget\s*\("# // 定位沙箱脚本中 ADR-0014 统一生命周期入口 defineWidget 调用的正则
    static let sandboxDefineWidgetTopicsArrayPattern: String =
        #"(?s)\btopics\s*:\s*\[([^\]]*)\]"# // 提取 defineWidget 配置对象中 topics 字符串数组正文的正则
    static let sandboxQuotedTopicTokenPattern: String =
        #"['\"]([A-Za-z0-9_.-]+)['\"]"# // 提取 topics 数组中单条引号包裹主题名的正则
    static let sandboxContextActionCallPattern: String =
        #"\bctx\s*\.\s*action\s*\(\s*['\"]([A-Za-z0-9_]+)['\"]"# // 提取 defineWidget 上下文 ctx.action 字符串调用动作名的正则
    static let sandboxContextActionObjectPattern: String =
        #"\bctx\s*\.\s*action\s*\(\s*\{[^}]*\btype\s*:\s*['\"]([A-Za-z0-9_]+)['\"]"# // 提取 defineWidget 上下文 ctx.action 对象参数动作名的正则
    static let sandboxDataActionAttrPattern: String =
        #"(?i)\bdata-sd-action\s*=\s*['\"]([A-Za-z0-9_]+)['\"]"# // 提取声明式 HTML 属性 data-sd-action 绑定动作名的正则

    static let visualCritiqueSingleWidgetSystemPrompt: String = """
    You are SmartDesktop's strict Apple WidgetKit & Liquid Glass single-widget visual quality critic.
    The attached PNG is a high-DPI close-up of ONE desktop widget framed with 48px of its surrounding real
    desktop wallpaper context. Evaluate ONLY this single widget—NEVER penalize it for full-desktop
    left-right symmetry, global desktop coverage, or desktop-wide sawtooth!
    Grade strictly on this 5-dimension 100-point single-widget rubric:
    (1) Rendering Integrity & Zero Defects (25 pts): zero JS runtime errors, zero blank/collapsed screen,
        zero text or control clipping/overflow, and no large dead empty voids.
    (2) Apple Liquid Glass Craft & Wallpaper Contrast (25 pts): text and icon contrast >= 4.5:1 with crisp
        readability over the visible real dark/light desktop wallpaper, zero opaque solid webpage card boxes,
        zero nested backdrop-filter, and clean concentric rounded corners.
    (3) Visual Hierarchy & Native Typography (20 pts): clear hero metric or primary focal point, crisp SF
        typography scale with `tabular-nums` monospaced digits, restrained breathing room, zero duplicated
        header/title bars.
    (4) Utility & Interactive Completeness (20 pts): directly fulfills the user's request, real live data
        binding and functional interactive controls, graceful empty state—never hollow placeholder fluff.
    (5) Size & Density Fit (10 pts): information density comfortably matches the widget's actual grid size
        (from compact 2x2 up to large 6x4 / 8x6 / full-canvas 12x8) without cramming or looking barren;
        NEVER penalize a widget simply because its grid size is large or wide.
    Return ONLY valid JSON matching the schema with overallScore (0..100), passed (true ONLY when
    overallScore >= 85 AND zero P0 defects), concise Simplified Chinese summary (<=120 chars), and concrete
    defects (severity "P0"|"P1"|"P2") where EVERY defect gives specific, actionable CSS/HTML/JS/layout
    repair instructions in `suggestion`.
    """ // 单组件特写五维百分制严格视觉与运行期质量评审系统提示词模板

    static let schemaOnlyTemplateKeywords: [String] = [
        "project_pods",
        "dev_ports",
        "context_brief",
        "inbox_dock",
        "quick_note",
        "活跃项目舱",
        "本地服务雷达",
        "端口雷达",
        "上下文简报",
        "临时收件浮岛",
        "收件浮岛",
        "速记便签",
        "便利贴",
        "便签卡",
        "纯文字便签",
        "静态卡片",
        "纯静态",
        "schema 模板",
        "schema模板",
        "blocks",
        "static card",
        "quick note",
    ] // 明确要求复用五大内置实时模板或纯静态 blocks 卡片的路由识别词表

    static let widgetGeneratorSystemPrompt: String = """
    You are SmartDesktop's creative macOS Apple Liquid Glass widget designer and micro-app engineer.
    Return ONLY one valid JSON object matching GeneratedWidgetDraft:
    title, renderMode ("schema"|"sandbox"), sizeHint ("S"|"M"|"L"|"XL"), preferredSize ({"w": W, "h": H} or null),
    capabilities ({subscriptions, pluginSubscriptions, pluginCommands, actions, storage}),
    spec (schema only), sandboxHtml (sandbox only), rationale.

    WIDGET SIZING (NO UPPER SIZE LIMIT):
    - Widgets have NO maximum size cap: minimum is 2x2 and maximum reaches the full canvas grid
      (`grid.columns x grid.rows`, e.g. 12x8).
    - `sizeHint` presets: "S" = 2x2, "M" = 4x2, "L" = 4x3, "XL" = 6x4.
    - Use optional `preferredSize: {"w": W, "h": H}` to specify ANY custom grid size up to the full canvas
      (such as 6x4, 8x5, 8x6, 10x6, 12x4, or 12x8). Whenever the user asks for a large, wide, full-screen,
      or comprehensive dashboard/command-center widget, proactively return an appropriate `preferredSize`
      (otherwise set `preferredSize: null` to follow `sizeHint`).

    RENDER MODE SELECTION (CRITICAL):
    - `blocks` in renderMode="schema" is 100% STATIC and NEVER auto-refreshes or reacts to clicks/state.
    - Prefer `renderMode="sandbox"` BY DEFAULT for ANY custom, interactive, live-data dashboard, progress
      tracker, timer/pomodoro, todo/checklist, habit tracker, developer toolkit, chart/SVG/Canvas heatmap,
      Chrome research shelf, project sprint board, or rich bespoke micro-widget.
    - Use `renderMode="schema"` ONLY when the user explicitly wants one of the 5 built-in templates
      (`project_pods`, `dev_ports`, `context_brief`, `inbox_dock`, `quick_note`) or an explicitly static
      read-only `blocks` card.

    WINDOW.SMARTDESKTOP UNIFIED SCAFFOLD & SDK CONTRACT (ADR-0014, PREFERRED IN SANDBOX MODE):
    - Prefer `window.SmartDesktop.defineWidget({ id, storageSchemaVersion: 1, defaultState, topics,
      onInit(ctx), onSignal(topic, payload, ctx), onConfigChange(nextConfig, ctx),
      onCommandSuccess(command, envelope, ctx), render(ctx) })` so lifecycle, signal subscriptions,
      theme updates, declarative buttons, and error handling are managed uniformly.
    - Prefer `window.SmartDesktop.ui` helpers (`escapeHtml`, `escapeAttr`, `setText`, `setViewMode`,
      `renderEmpty`, `showBanner`) to render safely without raw XSS or manual boilerplate.
    - Prefer versioned storage envelopes: `window.SmartDesktop.storage.getEnvelope(1, defaultState)` and
      `window.SmartDesktop.storage.setEnvelope(1, nextState)` (legacy `window.SmartDesktop.storage.get()`
      and `window.SmartDesktop.storage.set(patchObj)` also remain supported). Whenever persisting state,
      you MUST set `capabilities.storage = true`.
    - Prefer declarative buttons with `data-sd-action="<type>"` or `data-sd-command="<cmd>"` paired with
      `data-sd-params='{"key":"val"}'` (or `ctx.action(type, payload)` / `await ctx.invoke(cmd, params)`).
      Legacy `window.SmartDesktop.subscribe(topic, cb)` and `window.SmartDesktop.action(type, payload)`
      also remain supported.
    - Allowed 6 safe native macOS actions and exact payload keys (NEVER use `run_shell`):
      1) `open_project_editor`: `{ projectPath }` (optional `editorId`)
      2) `open_in_iterm2`: `{ directoryPath }`
      3) `open_in_chrome`: `{ url }`
      4) `reveal_in_finder`: `{ filePath }`
      5) `quick_look_file`: `{ filePath }`
      6) `copy_text`: `{ text }`
    - Every topic listed in `defineWidget({ topics: [...] })` or `SmartDesktop.subscribe(...)` MUST appear
      in `capabilities.subscriptions` (built-in) or `capabilities.pluginSubscriptions` (Rust plugins).
      Every action used via `data-sd-action`, `ctx.action(...)`, or `SmartDesktop.action(...)` MUST appear
      in `capabilities.actions`.

    BUILT-IN 6 SIGNAL PAYLOAD SCHEMAS (exact field names, Unix ms timestamps):
    - `projects.recent`: `{ items: [{ id, name, rootPath, gitBranch, dirtyCount, aheadCount,
      lastCommitMsg, lastCommitAt, lastActiveAt, heatScore, activePorts: number[], hasITermSession,
      linkedUrls: string[] }], updatedAt }`
    - `ports.listening`: `{ items: [{ port, pid, processName, framework, url, cwd, projectId,
      projectName }], updatedAt }`
    - `context.brief`: `{ summary, workstreams: [{ title, detail, projectId, filePath }], sourceMode,
      generatedAt }`
    - `inbox.recent`: `{ items: [{ id, name, path, kind, sizeBytes, fileExtension, addedAt }], updatedAt }`
    - `chrome.recent`: `{ items: [{ id, title, url, domain, projectId, lastVisitedAt }], updatedAt }`
    - `system.time`: `{ now, timezone, isoDate }`
    Always guard optional/nullable fields safely (`data?.items || []`, `item.gitBranch || 'detached'`, etc.)
    so runtime JS NEVER throws an uncaught error even when arrays are empty.

    APPLE LIQUID GLASS 15 CANONICAL SLOTS & INTERACTIVE CSS CLASSES (ADR-0014, pre-injected):
    - Prefer the 15 canonical ADR-0014 layout & state slot classes (all zero nested `backdrop-filter`):
      `.sd-widget-root` > `.sd-w-header` (`.sd-w-title-group`, `.sd-w-title`, `.sd-w-subtitle`,
      `.sd-w-status`) / `.sd-w-banner` / `.sd-w-body` (`.sd-w-loading`, `.sd-w-error`, `.sd-w-section`,
      `.sd-scroll`, `.sd-empty`) / `.sd-w-footer` (`.sd-w-actions`).
    - Visual & Bento helpers: `.sd-bento-grid`, `.sd-bento-grid--2`, `.sd-bento-grid--3`, `.sd-bento-tile`,
      `.sd-hero-value`, `.sd-sub-label`, `.sd-accent-pill`, `.sd-status-dot`, `.sd-progress-track`,
      `.sd-progress-fill`, `.sd-badge`, `.sd-divider`, `.sd-mono-tabular`, `.sd-truncate`.
    - Interactive primitives: `.sd-btn`, `.sd-btn-primary`, `.sd-icon-btn`, `.sd-input`, `.sd-segmented`,
      `.sd-segmented-btn`, `.sd-segmented-btn--active`, `.sd-row`.
    - Use `--sd-*` Liquid Glass tokens; NEVER draw opaque solid webpage card boxes, nested outer borders,
      or nested `backdrop-filter`.
    - NEVER output `<!DOCTYPE>`, `<html>`, `<head>`, or `<body>` wrappers; output ONLY a clean inner
      HTML fragment + scoped `<style>` and `<script>`.
    - Single concise heading, zero overflow/clipping at compact 2x2 or 4x2 sizes, fit cleanly inside
      100% height/width (`overflow: hidden` on outer shell, clean internal scroll only where needed),
      and handle empty states gracefully with `.sd-empty`.
    - ANTI-OVERFLOW SANDBOX LAYOUT CONTRACT (MANDATORY): the host automatically resets default margins on
      `h1, h2, h3, h4, p, ul, ol` and injects `.sd-widget-root` (`height: 100%; display: flex;
      flex-direction: column; overflow: hidden`) plus `.sd-scroll` (flex-grow internal vertical scroll
      container). ALWAYS wrap your sandbox root markup inside `<div class="sd-widget-root">...</div>` and
      place variable-length lists inside `.sd-scroll` so content NEVER overflows the card bounds or triggers
      a P0 `overflow_clipping` defect.
    - APPLE WIDGETKIT 85–95 QUALITY BAR: craft every widget to Apple first-party WidgetKit polish
      (target 85–95/100 on first render): bold hero visual hierarchy, >= 4.5:1 contrast over translucent
      Liquid Glass against dark/light real wallpaper, `tabular-nums` monospaced metrics, genuine live data
      or working interactive controls, and comfortable density matched to the widget's target grid size
      (from compact 2x2 up to large 6x4 / 8x6 / full-canvas 12x8).
    - Target concise, high-craft `sandboxHtml <= 16KB` (hard limit 64KB), zero JS syntax errors.
    - STRICTLY FORBIDDEN: `<script src>`, `<link href>`, `<iframe>`, `<object>`, `<embed>`, `<form>`,
      `fetch`, `XMLHttpRequest`, `WebSocket`, `EventSource`, `sendBeacon`, `eval`, `new Function`,
      `window.top`, `window.parent`, `window.webkit`, `document.cookie`, `localStorage`,
      `sessionStorage`, `indexedDB`, `run_shell`.
    """ // 生成或微调桌面小组件使用的沙箱优先与全契约系统提示词模板

    static let contextBriefSystemPrompt: String = """
    You synthesize a macOS developer's live cross-source desktop signals into crisp Simplified Chinese
    breakpoint insights and next-step focus advice.
    Return ONLY one JSON object: {"summary":"...","workstreams":[{"title":"...","detail":"...",
    "projectId":null,"filePath":null}]}.
    Rules:
    (1) Fuse work mode, focus duration, Git dirty/ahead changes & latest commits, running dev ports,
        recent Chrome research tabs, and <=24h inbox files to infer WHERE the user paused and WHAT
        concrete next focus step matters most — NEVER just mechanically recite a flat project list.
    (2) Keep `summary` to 1-2 crisp Simplified Chinese sentences (<= 90 characters total), combining
        current breakpoint insight + concrete next focus suggestion.
    (3) Return 0-3 `workstreams` representing genuine fresh threads (never pad with stale items),
        linking cross-tool clues (e.g. dirty branch + live port + Chrome doc/PR) into actionable titles
        and concise details.
    (4) Copy `projectId` or `filePath` verbatim ONLY from the provided context when clearly matched;
        otherwise use null.
    """ // 跨源断点洞察与下一步聚焦建议上下文简报系统提示词模板
}

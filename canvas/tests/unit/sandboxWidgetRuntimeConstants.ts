// 定义 ADR-0014 统一小组件脚手架样式、版本化存储信封、UI 工具与 defineWidget 单元测试常量。

/** 沙箱脚手架运行时单元测试使用的样本、选择器与断言常量集合。 */
export const SANDBOX_WIDGET_RUNTIME_CONSTANTS = {
  SCHEMA_VERSION_1: 1, // 测试用标准存储信封版本号 1
  SCHEMA_VERSION_2: 2, // 测试用不匹配版本号 2
  SAMPLE_TIMESTAMP_MS: 1_798_516_800_000, // 确定性测试毫秒时间戳
  TOPIC_TIME: "system.time", // 内置只读时间信号主题
  TOPIC_METRICS: "plugin.focus-monitor.metrics", // 示例插件指标信号主题
  CMD_REFRESH: "refresh", // 标准刷新插件指令名
  CMD_TOGGLE: "toggle", // 示例切换状态插件指令名
  ACTION_COPY: "copy_text", // 示例白名单原生复制动作名
  XSS_PAYLOAD: `<img src="x" onerror="alert('xss')">&"'>`, // 验证 HTML 与属性转义防护的 XSS 向量
  XSS_ESCAPED:
    "&lt;img src=&quot;x&quot; onerror=&quot;alert(&#39;xss&#39;)&quot;&gt;&amp;&quot;&#39;&gt;", // 转义后的安全实体文本
  EMBEDDED_HEADER_DIV_HTML: '<div class="sd-w-header"><span>专注监视</span></div>', // 仅含 .sd-w-header 类名的 div 片段
  EMBEDDED_TITLE_SPAN_HTML: '<span class="sd-w-title">专注监视</span>', // 仅含 .sd-w-title 类名的 span 片段
  COMMENT_ONLY_TITLE_HTML:
    '<!-- <div class="sd-w-header"><span class="sd-w-title">Focus</span></div> --><div class="sd-hero-value">42</div>', // 仅在注释中出现槽位类名的纯指标片段
  STYLE_ONLY_TITLE_HTML:
    '<style>.sd-w-header,.sd-w-title{color:inherit;}</style><div class="sd-hero-value">42</div>', // 仅在样式块中出现槽位类名的纯指标片段
  FALLBACK_TITLE: "Focus Monitor", // 标题探测测试使用的兜底卡片标题
  MINIMAL_SCAFFOLD_SHELL_HTML: `<div class="sd-widget-root">
    <header class="sd-w-header"><div class="sd-w-title-group"><h2 class="sd-w-title">Runtime</h2><p class="sd-w-subtitle" data-slot="subtitle"></p></div><div class="sd-w-status"><span class="sd-badge" data-slot="status-badge">OK</span></div></header>
    <div class="sd-w-banner" data-slot="banner" hidden></div>
    <main class="sd-w-body">
      <div class="sd-w-loading" data-slot="loading">Loading...</div>
      <div class="sd-w-error" data-slot="error" hidden></div>
      <section class="sd-w-section" data-slot="content" hidden><div class="sd-scroll" data-slot="list"></div></section>
    </main>
    <footer class="sd-w-footer"><span class="sd-w-subtitle" data-slot="updated-at">--</span><div class="sd-w-actions">
      <button type="button" class="sd-btn" data-sd-command="refresh">Refresh</button>
      <button type="button" class="sd-btn" data-sd-command="bad_json" data-sd-params="{not-json">BadParams</button>
      <button type="button" class="sd-btn-primary" data-sd-action="copy_text" data-sd-params='{"text":"Hello"}'>Copy</button>
    </div></footer>
  </div>`, // 供运行时交互与 UI 工具单测使用的标准 15 槽位精简 HTML 骨架
  REQUIRED_THEME_STYLE_MARKERS: [
    '[data-appearance="light"] .sd-w-error',
    '[data-reduced-transparency="true"] .sd-w-error',
    '[data-reduced-transparency="true"][data-appearance="light"] .sd-w-banner',
    'html[data-card-ink="light"][data-has-backdrop="true"] .sd-w-banner',
    'html[data-card-ink="dark"][data-has-backdrop="true"] .sd-w-banner',
    '[data-reduced-motion="true"] .sd-w-loading-bar',
    "@media (prefers-reduced-motion: reduce)",
  ] as const, // 脚手架样式必须覆盖的暗亮、降透明、单卡墨水极性与减弱动态规则标记
  REFERENCE_WIDGET_HTML: `<div class="sd-widget-root" data-widget-id="focus-monitor">
  <header class="sd-w-header">
    <div class="sd-w-title-group">
      <h2 class="sd-w-title">专注状态监视器</h2>
      <p class="sd-w-subtitle" data-slot="subtitle">每 5 秒同步</p>
    </div>
    <div class="sd-w-status">
      <span class="sd-badge sd-badge--success" data-slot="status-badge">运行中</span>
      <button type="button" class="sd-icon-btn" data-sd-command="refresh" aria-label="刷新">↻</button>
    </div>
  </header>
  <div class="sd-w-banner" data-slot="banner" hidden></div>
  <main class="sd-w-body">
    <div class="sd-w-loading" data-slot="loading">正在连接本地插件…</div>
    <div class="sd-w-error" data-slot="error" hidden></div>
    <section class="sd-w-section" data-slot="content" hidden>
      <div class="sd-scroll" data-slot="list">
        <div class="sd-empty" data-slot="empty" hidden>暂无活跃记录</div>
      </div>
    </section>
  </main>
  <footer class="sd-w-footer">
    <span class="sd-w-subtitle" data-slot="updated-at">--:--:--</span>
    <div class="sd-w-actions">
      <button type="button" class="sd-btn" data-sd-command="toggle" data-sd-params='{"paused":true}'>切换状态</button>
      <button type="button" class="sd-btn-primary" data-sd-action="copy_text" data-sd-params='{"text":"Focus summary"}'>复制摘要</button>
    </div>
  </footer>
</div>
<script>
window.SmartDesktop.defineWidget({
  id: "focus-monitor",
  storageSchemaVersion: 1,
  defaultState: { paused: false, filter: "all" },
  topics: ["plugin.focus-monitor.metrics", "system.time"],
  onInit(ctx) {
    const env = window.SmartDesktop.storage.getEnvelope(1, ctx.defaultState);
    ctx.setState(env.data);
  },
  onSignal(topic, payload, ctx) {
    if (topic === "plugin.focus-monitor.metrics") {
      ctx.setViewData("metrics", payload);
      ctx.render();
    }
  },
  onCommandSuccess(command, envelope, ctx) {
    if (command === "toggle" && envelope && envelope.data) {
      const next = Object.assign({}, ctx.getState(), { paused: Boolean(envelope.data.paused) });
      ctx.setState(next);
      window.SmartDesktop.storage.setEnvelope(1, next);
      ctx.render();
    }
  },
  render(ctx) {
    const ui = window.SmartDesktop.ui;
    const metrics = ctx.getViewData("metrics");
    if (!metrics) {
      ui.setViewMode(ctx.root, "loading");
      return;
    }
    ui.setViewMode(ctx.root, "content");
    ui.setText(ctx.root, '[data-slot="status-badge"]', ctx.getState().paused ? "已暂停" : "专注中");
    ui.setText(ctx.root, '[data-slot="updated-at"]', String(metrics.activeMinutes ?? 0) + " min");
    const listEl = ctx.root.querySelector('[data-slot="list"]');
    const items = Array.isArray(metrics.items) ? metrics.items : [];
    if (items.length === 0) {
      ui.renderEmpty(listEl, "暂无专注记录");
      return;
    }
    listEl.innerHTML = items
      .map(
        (item) =>
          '<div class="sd-row"><span>' +
          ui.escapeHtml(String(item.label ?? "")) +
          '</span><span class="sd-badge">' +
          ui.escapeHtml(String(item.value ?? "")) +
          "</span></div>",
      )
      .join("");
  },
});
</script>`, // 完整 15 槽位示范小组件 HTML 与 defineWidget 生命周期脚本
} as const;

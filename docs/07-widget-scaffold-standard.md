# SmartDesktop 统一小组件与 Rust 插件脚手架标准手册（ADR-0014）

> **权威定位**：面向所有 **运行时 AI 生成/编辑 Agent** 与 **仓库内开发/测试 Agent 及工程师** 的唯一脚手架速查手册。  
> **权威契约**：[shared/widget-schema/widget-scaffold.schema.json](../shared/widget-schema/widget-scaffold.schema.json) · [shared/fixtures/widget-scaffold.fixture.json](../shared/fixtures/widget-scaffold.fixture.json) · [ADR-0014](./adr/ADR-0014-unified-widget-scaffold-and-plugin-standard.md)  
> **核心原则**：**统一骨架、统一信封、统一测试，编写时只需填充功能代码**；严格遵循 [docs/06-liquid-glass-design-spec.md](./06-liquid-glass-design-spec.md) 与单层模糊红线。

---

## 0. 目标类型选型速查

| `kind` | 适用场景 | 产物形态 | 必须声明的契约 |
| :--- | :--- | :--- | :--- |
| `sandbox` | 纯前端交互微组件、仅订阅内置 `SignalTopic` 或本地状态 | 自包含 HTML/CSS/JS（`defineWidget`） | `WidgetScaffoldSpec`（不含 `plugin`） |
| `rust_plugin` | 需采集本机指标、执行只读 CLI、或提供双向指令控制 | Rust 插件（`sd_plugin_sdk`）+ 配套沙箱前端 | `WidgetScaffoldSpec`（必填 `plugin` 且 `pluginId` 与 `topics`/`commands` 对齐） |
| `schema` | 内置声明式核心组件（`canvas/src/widgets/schema/`） | React TSX 组件 + 注册中心条目 | `WidgetScaffoldSpec` + `widget-spec.schema.json` |

---

## 1. 统一 HTML/CSS 槽位结构模板

所有沙箱与 Rust 插件前端**必须**采用三段式标准槽位骨架（全部 15 个标准类定义于 `WidgetScaffoldSlotClass`，均由宿主自动注入且强制 `backdrop-filter: none`）：

```html
<div class="sd-widget-root" data-widget-id="focus-monitor">
  <!-- 顶栏：标题组 + 实时状态/紧凑操作 -->
  <header class="sd-w-header">
    <div class="sd-w-title-group">
      <h2 class="sd-w-title">专注状态监视器</h2>
      <p class="sd-w-subtitle" data-slot="subtitle">每 5 秒同步</p>
    </div>
    <div class="sd-w-status">
      <span class="sd-badge sd-badge--success" data-slot="status-badge">运行中</span>
      <button
        type="button"
        class="sd-icon-btn"
        data-sd-command="refresh"
        aria-label="立即刷新"
        title="立即刷新"
      >↻</button>
    </div>
  </header>

  <!-- 可选轻量提示横幅（默认隐藏） -->
  <div class="sd-w-banner" data-slot="banner" hidden></div>

  <!-- 主体区：自适应剩余高度，内部可含分组区块与滚动列表 -->
  <main class="sd-w-body">
    <div class="sd-w-loading" data-slot="loading">正在连接本地插件…</div>
    <div class="sd-w-error" data-slot="error" hidden></div>

    <section class="sd-w-section" data-slot="content" hidden>
      <div class="sd-scroll" data-slot="list">
        <!-- 业务列表项使用 .sd-row / .sd-badge；无数据时显示 .sd-empty -->
        <div class="sd-empty" data-slot="empty" hidden>暂无活跃记录</div>
      </div>
    </section>
  </main>

  <!-- 底栏：可选操作条与摘要 -->
  <footer class="sd-w-footer">
    <span class="sd-w-subtitle" data-slot="updated-at">--:--:--</span>
    <div class="sd-w-actions">
      <button type="button" class="sd-btn" data-sd-command="toggle">切换状态</button>
      <button
        type="button"
        class="sd-btn-primary"
        data-sd-action="copy_text"
        data-sd-params='{"text":"Focus summary"}'
      >复制摘要</button>
    </div>
  </footer>
</div>
```

### 15 个标准槽位类速查表（`WidgetScaffoldSlotClass`）

| 槽位类名 | 层级与职责 | 样式红线 |
| :--- | :--- | :--- |
| `.sd-widget-root` | 全高纵向 Flex 根容器（`height: 100%; overflow: hidden`） | 禁写外框纯色背景与卡片阴影 |
| `.sd-w-header` | 顶栏横向容器（`flex-shrink: 0`） | 单行紧凑，防换行挤压 |
| `.sd-w-title-group` | 标题与副标题纵向分组（`min-width: 0` 支撑省略号） | 标题超长自动单行截断 |
| `.sd-w-title` | 卡片主标题（`SF Pro` Semibold，`var(--sd-text-primary)`） | 禁硬编码颜色 |
| `.sd-w-subtitle` | 副标题或时间戳（`var(--sd-text-secondary)`，`tabular-nums`） | 数值/时间等宽对齐 |
| `.sd-w-status` | 顶栏右侧状态徽章与图标按钮组（`flex-shrink: 0`） | 与 `.sd-badge` / `.sd-icon-btn` 配合 |
| `.sd-w-body` | 主体内容容器（`flex: 1 1 auto; min-height: 0`） | 承载业务区块与状态切换 |
| `.sd-w-section` | 主体内逻辑分区容器 | 复用内嵌浅色边线，禁二级模糊 |
| `.sd-scroll` | 主体内唯一纵向滚动区域（`overflow-y: auto; scrollbar-width: thin`） | 列表溢出必须放入 `.sd-scroll` |
| `.sd-w-footer` | 贴底摘要与操作栏（`flex-shrink: 0`） | 高度紧凑，不侵占主体空间 |
| `.sd-w-actions` | 底栏右侧按钮组（`display: flex; gap: 6px`） | 复用 `.sd-btn` / `.sd-btn-primary` |
| `.sd-w-loading` | 初始加载态占位区 | 收到首帧信号或状态恢复后隐藏 |
| `.sd-w-error` | 可恢复错误提示区 | 自动承接运行期或命令失败消息 |
| `.sd-w-banner` | 顶部轻量状态/告警提示条 | 用于非阻断反馈（如配置更新） |
| `.sd-empty` | 无数据空态占位 | 居中次级文案，简洁明确 |

---

## 2. 统一前端交互与数据存储代码模板

前端脚本**只需调用** `window.SmartDesktop.defineWidget({...})`，由运行时统一管理生命周期、主题联动、版本化存储信封、信号订阅、声明式按钮派发（`data-sd-command` / `data-sd-action`）与防重入错误处理：

```javascript
window.SmartDesktop.defineWidget({
  id: "focus-monitor",
  storageSchemaVersion: 1,
  defaultState: { paused: false, selectedFilter: "all" },
  topics: ["plugin.focus-monitor.metrics", "system.time"],

  onInit(ctx) {
    // 读取版本化存储信封（自动兼容空态与旧版本回退）
    const env = window.SmartDesktop.storage.getEnvelope(1, ctx.defaultState);
    ctx.setState(env.data);
  },

  onSignal(topic, payload, ctx) {
    if (topic === "plugin.focus-monitor.metrics") {
      ctx.setViewData("metrics", payload);
      ctx.render();
    }
  },

  onConfigChange(nextConfig, ctx) {
    window.SmartDesktop.ui.showBanner(ctx.root, "配置已热更新");
    ctx.render();
  },

  onCommandSuccess(command, envelope, ctx) {
    if (command === "toggle" && envelope.data) {
      const next = Object.assign({}, ctx.getState(), { paused: Boolean(envelope.data.paused) });
      ctx.setState(next);
      window.SmartDesktop.storage.setEnvelope(1, next);
      ctx.render();
    }
  },

  render(ctx) {
    const ui = window.SmartDesktop.ui;
    const metrics = ctx.getViewData("metrics");
    const state = ctx.getState();

    if (!metrics) {
      ui.setViewMode(ctx.root, "loading");
      return;
    }

    ui.setViewMode(ctx.root, "content");
    ui.setText(ctx.root, '[data-slot="status-badge"]', state.paused ? "已暂停" : "专注中");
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
          '<button type="button" class="sd-row" data-sd-action="copy_text" data-sd-params=\'' +
          ui.escapeAttr(JSON.stringify({ text: String(item.label ?? "") })) +
          '\'><span>' +
          ui.escapeHtml(String(item.label ?? "")) +
          '</span><span class="sd-badge">' +
          ui.escapeHtml(String(item.value ?? "")) +
          "</span></button>"
      )
      .join("");
  },
});
```

> **命令手动触发写法**：若需在自定义逻辑中显式调用插件指令，请使用 `await ctx.invoke("toggle", { paused: !cur })`（内置按钮忙态防重入、超时映射与 `.sd-w-error` 错误回显），禁止裸吞 `Promise` 异常。

---

## 3. 统一 Rust 插件标准代码模板（`sd_plugin_sdk` 四段式）

所有 Rust 插件遵循纯 `std` + `sd_plugin_sdk` 固定四段式结构：`init` → `on_tick` → `on_command`（必含 `"refresh"`）→ `on_config_change`，末尾固定一行 `sd_plugin_sdk::run!(PluginStruct);`：

```rust
// 专注状态监视器 Rust 插件（遵循 ADR-0014 统一脚手架标准）。
use sd_plugin_sdk::{json, Context, JsonValue, LogLevel, Plugin, PluginError};

const STORAGE_SCHEMA_VERSION: u32 = 1; // KV 状态信封版本号
const KV_STATE_KEY: &str = "state"; // 插件持久化状态 KV 键名
const TOPIC_METRICS: &str = "plugin.focus-monitor.metrics"; // 推送的指标信号主题

/// 维护专注状态监视器的运行态配置与暂停标记。
struct FocusMonitorPlugin {
    paused: bool,
    limit: usize,
}

impl FocusMonitorPlugin {
    /// 将当前插件状态按版本化 KV 信封写入宿主代管存储。
    fn persist_state(&self, ctx: &mut Context) -> Result<(), PluginError> {
        ctx.kv_set_envelope(
            KV_STATE_KEY,
            STORAGE_SCHEMA_VERSION,
            json!({ "paused": self.paused }),
        )
    }

    /// 采样并推送 camelCase 指标信号载荷。
    fn emit_metrics(&self, ctx: &mut Context) -> Result<(), PluginError> {
        let payload = json!({
            "paused": self.paused,
            "activeMinutes": 25,
            "items": [
                { "label": "Deep Work", "value": "25m" }
            ],
            "updatedAt": ctx.now_ms()
        });
        ctx.emit(TOPIC_METRICS, payload)
    }
}

impl Plugin for FocusMonitorPlugin {
    /// 1. 初始化：读取配置并从版本化 KV 信封恢复状态。
    fn init(ctx: &mut Context) -> Result<Self, PluginError> {
        let limit = ctx.config().get_i64("limit").unwrap_or(5).clamp(1, 20) as usize;
        let paused = ctx
            .kv_get_envelope(KV_STATE_KEY, STORAGE_SCHEMA_VERSION)
            .and_then(|data| data.get_bool("paused"))
            .unwrap_or(false);
        ctx.log(LogLevel::Info, "focus-monitor initialized");
        Ok(Self { paused, limit })
    }

    /// 2. 定时采样：推送最新 camelCase 指标帧。
    fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
        self.emit_metrics(ctx)
    }

    /// 3. 双向指令：强制支持 "refresh"，所有成功响应统一走 ctx.ok_response。
    fn on_command(
        &mut self,
        cmd: &str,
        params: &JsonValue,
        ctx: &mut Context,
    ) -> Result<JsonValue, PluginError> {
        match cmd {
            "refresh" => {
                self.on_tick(ctx)?;
                Ok(ctx.ok_response(None))
            }
            "toggle" => {
                self.paused = params.get_bool("paused").unwrap_or(!self.paused);
                self.persist_state(ctx)?;
                self.emit_metrics(ctx)?;
                Ok(ctx.ok_response(Some(json!({ "paused": self.paused }))))
            }
            _ => Err(PluginError::unknown_command(cmd)),
        }
    }

    /// 4. 配置热更新：实时更新参数并立即推送一次最新状态。
    fn on_config_change(&mut self, cfg: &JsonValue, ctx: &mut Context) -> Result<(), PluginError> {
        if let Some(next_limit) = cfg.get_i64("limit") {
            self.limit = next_limit.clamp(1, 20) as usize;
        }
        self.emit_metrics(ctx)
    }
}

sd_plugin_sdk::run!(FocusMonitorPlugin);
```

---

## 4. 统一接口交互与存储信封格式表

所有跨端载荷严格遵循 [shared/widget-schema/widget-scaffold.schema.json](../shared/widget-schema/widget-scaffold.schema.json) 与 [shared/protocol/bridge-envelope.schema.json](../shared/protocol/bridge-envelope.schema.json)：

| 契约类型 | 产生/消费方 | 严格 JSON 结构 | 核心约束 |
| :--- | :--- | :--- | :--- |
| **`WidgetStorageEnvelope`** | 前端 `storage.getEnvelope` / `setEnvelope` | `{ "schemaVersion": 1, "data": { ... }, "updatedAt": 1798516800000 }` | `additionalProperties: false`；`schemaVersion >= 1`；`data` 必须为对象；`updatedAt` 为 Unix 毫秒时间戳 `TimestampMs` |
| **`PluginKVEnvelope`** | Rust `ctx.kv_get_envelope` / `kv_set_envelope` | `{ "schemaVersion": 1, "data": <any>, "updatedAt": 1798516800000 }` | `additionalProperties: false`；`schemaVersion >= 1`；`data` 允许任意 JSON 值；总 KV 配额 ≤ 64 KB |
| **`PluginCommandSuccessEnvelope`** | Rust `on_command` via `ctx.ok_response(...)` | `{ "ok": true, "data": { ... }, "updatedAt": 1798516800000 }` | `additionalProperties: false`；`ok` 恒为 `true`；`data` 可选（纯 ack 指令如 `"refresh"` 可省略或为空对象） |
| **保留通用指令 `PluginStandardCommandName`** | 前端刷新按钮 → Rust `on_command` | `"refresh"` | 所有带周期信号的交互型 Rust 插件须支持 `"refresh"`，立即执行一次 `on_tick` 并返回 `ctx.ok_response(None)` |
| **插件信号载荷** | Rust `ctx.emit` → Bridge → 前端 `onSignal` | 顶层 JSON 对象，所有键名使用 **camelCase** | Topic 固定为 `plugin.<pluginId>.<metric>`；时间戳统一 `TimestampMs`（毫秒整数），禁传秒级浮点或格式化日期作为唯一时间源 |
| **指令错误响应** | Rust `Err(PluginError)` → 前端 `ctx.invoke` reject | `{ code: BridgeErrorCode, message: string }` | 未知指令用 `PluginError::unknown_command(cmd)`，参数非法用 `PluginError::invalid_params(...)`，禁止泄露敏感凭据 |

---

## 5. 统一测试格式模板

### 5.1 Rust 插件单元测试模板（`sd_plugin_sdk::testing::TestContext`）

无需拉起真实子进程或真实 stdin/stdout，所有 Rust 插件在 `src/main.rs` 末尾附带统一格式的 `#[cfg(test)] mod tests`，必须覆盖 4 项基线（初始化、定时信号、`"refresh"` + 业务指令成功信封、KV 信封与未知指令错误）：

```rust
#[cfg(test)]
mod tests {
    use super::*;
    use sd_plugin_sdk::testing::TestContext;

    #[test]
    fn scaffold_contract_baseline() {
        let mut ctx = TestContext::new("focus-monitor")
            .with_config(json!({ "limit": 8 }))
            .with_now_ms(1_798_516_800_000);

        let mut plugin = FocusMonitorPlugin::init(&mut ctx).expect("init should succeed");
        plugin.on_tick(&mut ctx).expect("on_tick should succeed");

        let signals = ctx.emitted_signals();
        assert_eq!(signals.len(), 1);
        assert_eq!(signals[0].topic, TOPIC_METRICS);
        assert_eq!(signals[0].data.get_bool("paused"), Some(false));

        let refresh_res = plugin
            .on_command("refresh", &json!({}), &mut ctx)
            .expect("refresh command should succeed");
        assert_eq!(refresh_res.get_bool("ok"), Some(true));
        assert_eq!(refresh_res.get_i64("updatedAt"), Some(1_798_516_800_000));

        let toggle_res = plugin
            .on_command("toggle", &json!({ "paused": true }), &mut ctx)
            .expect("toggle command should succeed");
        assert_eq!(toggle_res.get_bool("ok"), Some(true));
        assert_eq!(
            toggle_res.get("data").and_then(|d| d.get_bool("paused")),
            Some(true)
        );

        let kv = ctx.kv_get_envelope(KV_STATE_KEY, STORAGE_SCHEMA_VERSION);
        assert_eq!(kv.and_then(|v| v.get_bool("paused")), Some(true));

        let err = plugin
            .on_command("unknown_cmd", &json!({}), &mut ctx)
            .expect_err("unknown command must fail");
        assert_eq!(err.code, "UNKNOWN_COMMAND");
    }
}
```

### 5.2 前端沙箱契约测试模板（Vitest `describeSandboxWidgetContract`）

前端小组件统一调用 `describeSandboxWidgetContract` 验证槽位、零二次模糊、生命周期、版本化存储信封与指令派发：

```ts
// 验证专注状态监视器沙箱小组件满足 ADR-0014 统一脚手架契约。
import { describeSandboxWidgetContract } from "../helpers/sandboxWidgetContract";
import scaffoldSpec from "../../../shared/fixtures/widget-scaffold.fixture.json";
import widgetHtml from "./focus-monitor.html?raw";

describeSandboxWidgetContract({
  name: "focus-monitor",
  scaffold: scaffoldSpec,
  html: widgetHtml,
  sampleSignals: {
    "plugin.focus-monitor.metrics": {
      paused: false,
      activeMinutes: 25,
      items: [{ label: "Deep Work", value: "25m" }],
      updatedAt: 1798516800000,
    },
  },
  commandCases: [
    {
      selector: '[data-sd-command="refresh"]',
      expectedCommand: "refresh",
      mockResponse: { ok: true, updatedAt: 1798516800000 },
    },
    {
      selector: '[data-sd-command="toggle"]',
      expectedCommand: "toggle",
      mockResponse: { ok: true, data: { paused: true }, updatedAt: 1798516800000 },
      assertStorageEnvelope: { schemaVersion: 1, data: { paused: true } },
    },
  ],
});
```

---

## 6. 脚手架一键命令与交付前自检

### 6.1 一键生成与校验命令

```bash
# 1. 生成纯沙箱微组件脚手架
./scripts/scaffold-widget.sh --kind sandbox --id quick-timer --title "专注计时器" --size S

# 2. 生成 Rust 插件 + 沙箱前端双端脚手架
./scripts/scaffold-widget.sh --kind rust-plugin --id focus-monitor --title "专注状态监视器" --size M

# 3. 生成内置 Schema 组件脚手架
./scripts/scaffold-widget.sh --kind schema --id build-status --title "构建状态" --size M

# 4. 校验任意小组件目录是否满足 widget-scaffold.schema.json 与代码红线
./scripts/scaffold-widget.sh --validate <widget-or-plugin-dir>
```

### 6.2 交付前 5 项必检清单
1. `scaffold.json` 通过 [widget-scaffold.schema.json](../shared/widget-schema/widget-scaffold.schema.json) 校验，且 `capabilities` 与 `plugin.topics` / `plugin.commands` 零偏差。
2. HTML 仅使用 `WidgetScaffoldSlotClass` 标准槽位与 11 项 Liquid Glass 原语，**零嵌套 `backdrop-filter`**、**零硬编码实色**。
3. 前端状态读写均走 `storage.getEnvelope` / `setEnvelope`，按钮交互优先走 `data-sd-command` / `data-sd-action` 或 `ctx.invoke`。
4. Rust 插件实现 `"refresh"` 指令并全部以 `ctx.ok_response` / `ctx.kv_*_envelope` 返回标准信封，信号键名全 camelCase。
5. 补齐 Rust `TestContext` 与前端 `describeSandboxWidgetContract` 双端测试，且 `./scripts/check-standards.sh` 与 `./scripts/test-fast.sh` 全绿通过。

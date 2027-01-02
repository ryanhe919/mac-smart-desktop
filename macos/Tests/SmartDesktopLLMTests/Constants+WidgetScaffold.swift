// 扩展 LLMTestConstants 收口 ADR-0014 统一小组件脚手架审计、跨端契约与蓝图测试常量。
import Foundation

/// 扩展大模型测试常量以集中管理 ADR-0014 统一脚手架审计、契约与提示词断言夹具。
extension LLMTestConstants {
    static let scaffoldPluginId: String = "focus-monitor" // ADR-0014 脚手架契约测试使用的插件标识
    static let scaffoldPluginName: String = "Focus Monitor" // ADR-0014 脚手架契约测试插件名称
    static let scaffoldPluginDesc: String = "Unified scaffold focus monitor plugin" // ADR-0014 脚手架测试插件描述
    static let scaffoldPluginTopic: String = "plugin.focus-monitor.metrics" // ADR-0014 脚手架测试插件信号主题
    static let scaffoldUndeclaredPluginTopic: String = "plugin.focus-monitor.secret" // 未声明插件主题越权拦截负例
    static let scaffoldRefreshCommand: String = "refresh" // ADR-0014 保留刷新指令名
    static let scaffoldToggleCommand: String = "toggle" // ADR-0014 示例切换状态指令名
    static let scaffoldUndeclaredCommand: String = "reset_all" // 未声明越权指令负例名称
    static let scaffoldAuditTimestampMs: Int64 = 1_798_516_800_000 // 脚手架审计测试固定毫秒时间戳
    static let scaffoldIntervalMs: Int = 5_000 // 脚手架测试插件采样间隔毫秒数
    static let scaffoldSampleMinutes: Int64 = 25 // 跨端契约样本载荷专注分钟数

    static let scaffoldValidDefineWidgetHTML: String = """
    <div class="sd-widget-root">
      <header class="sd-w-header"><h2 class="sd-w-title">Focus</h2></header>
      <main class="sd-w-body"><div id="m"></div></main>
      <footer class="sd-w-footer">
        <button type="button" class="sd-btn" data-sd-command="refresh">刷新</button>
        <button type="button" class="sd-btn-primary" data-sd-action="copy_text" data-sd-params='{"text":"ok"}'>复制</button>
      </footer>
    </div>
    <script>
    window.SmartDesktop.defineWidget({
      id: "focus-monitor",
      storageSchemaVersion: 1,
      defaultState: { paused: false },
      topics: ["system.time", "plugin.focus-monitor.metrics"],
      onSignal(topic, payload, ctx) {
        if (topic === "plugin.focus-monitor.metrics") { ctx.setViewData("m", payload); ctx.render(); }
      },
      render(ctx) {
        const m = ctx.getViewData("m");
        if (m) { document.getElementById("m").textContent = String(m.activeMinutes) + String(m.updatedAt); }
        ctx.action("copy_text", { text: "summary" });
      }
    });
    </script>
    """ // 同时覆盖 defineWidget.topics、ctx.action、data-sd-action 与 data-sd-command 的合法脚手架 HTML

    static let scaffoldUndeclaredBuiltInTopicHTML: String = """
    <div class="sd-widget-root"></div>
    <script>
    window.SmartDesktop.defineWidget({
      id: "focus-monitor",
      topics: ["ports.listening"],
      render(ctx) { ctx.getState(); }
    });
    </script>
    """ // 通过 defineWidget.topics 订阅未声明内置主题的越权拦截负例

    static let scaffoldUndeclaredPluginTopicHTML: String = """
    <div class="sd-widget-root"></div>
    <script>
    window.SmartDesktop.defineWidget({
      id: "focus-monitor",
      topics: ["plugin.focus-monitor.secret"],
      render(ctx) { ctx.getState(); }
    });
    </script>
    """ // 通过 defineWidget.topics 订阅未声明插件主题的越权拦截负例

    static let scaffoldUndeclaredCtxActionHTML: String = """
    <div class="sd-widget-root"></div>
    <script>
    window.SmartDesktop.defineWidget({
      id: "focus-monitor",
      topics: ["system.time"],
      render(ctx) { ctx.action("open_in_chrome", { url: "https://example.com" }); }
    });
    </script>
    """ // 通过 ctx.action 调用未在 capabilities.actions 声明动作的越权拦截负例

    static let scaffoldUndeclaredDataActionHTML: String = """
    <div class="sd-widget-root">
      <button type="button" data-sd-action="reveal_in_finder" data-sd-params='{"filePath":"/tmp"}'>打开</button>
    </div>
    """ // 通过 data-sd-action 声明未授权动作的越权拦截负例

    static let scaffoldForbiddenCtxRunShellHTML: String = """
    <div class="sd-widget-root"></div>
    <script>
    window.SmartDesktop.defineWidget({
      id: "focus-monitor",
      topics: [],
      render(ctx) { ctx.action("run_shell", { cmd: "id" }); }
    });
    </script>
    """ // 通过 ctx.action 调用禁用 run_shell 的安全拦截负例

    static let scaffoldForbiddenDataRunShellHTML: String = """
    <div class="sd-widget-root">
      <button type="button" data-sd-action="run_shell" data-sd-params='{"cmd":"id"}'>执行</button>
    </div>
    """ // 通过 data-sd-action 调用禁用 run_shell 的安全拦截负例

    static let scaffoldCrossContractRustSource: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};
    struct FocusPlugin;
    impl Plugin for FocusPlugin {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> { Ok(Self) }
        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            ctx.emit("plugin.focus-monitor.metrics", json!({ "activeMinutes": 25, "updatedAt": ctx.now_ms() }))
        }
        fn on_command(&mut self, cmd: &str, _p: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh" => { self.on_tick(ctx)?; Ok(ctx.ok_response(None)) }
                "toggle" => Ok(ctx.ok_response(Some(json!({ "paused": true })))),
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }
        fn on_config_change(&mut self, _cfg: &JsonValue, ctx: &mut Context) -> Result<(), PluginError> {
            self.on_tick(ctx)
        }
    }
    sd_plugin_sdk::run!(FocusPlugin);
    """ // 符合 ADR-0014 四段式与跨端契约闭环的 Rust 插件测试源码

    static let scaffoldCrossContractHTML: String = """
    <div class="sd-widget-root">
      <button type="button" class="sd-icon-btn" data-sd-command="refresh">↻</button>
      <button type="button" class="sd-btn" id="tgl">Toggle</button>
    </div>
    <script>
    window.SmartDesktop.defineWidget({
      id: "focus-monitor",
      topics: ["plugin.focus-monitor.metrics"],
      onSignal(topic, data, ctx) {
        if (topic === "plugin.focus-monitor.metrics") {
          ctx.setViewData("m", { a: data.activeMinutes, u: data.updatedAt });
          ctx.render();
        }
      },
      onInit(ctx) {
        document.getElementById("tgl").addEventListener("click", function() {
          ctx.invoke("toggle", { paused: true });
        });
      },
      render(ctx) { ctx.getViewData("m"); }
    });
    </script>
    """ // 同时使用 defineWidget.topics、data-sd-command 与 ctx.invoke 的跨端契约合规 HTML

    static let scaffoldArchetypeRequiredTokens: [String] = [
        "sd_plugin_sdk",
        "fn on_command",
        "\"refresh\"",
        "ctx.ok_response",
    ] // 全部 4 套黄金蓝图必须共同具备的 ADR-0014 契约标记

    static let scaffoldWidgetPromptRequiredTokens: [String] = [
        "defineWidget",
        "sd-w-header",
        "getEnvelope",
        "setEnvelope",
    ] // widgetGeneratorSystemPrompt 必须包含的 ADR-0014 前端脚手架标记

    static let scaffoldRustPromptRequiredTokens: [String] = [
        "defineWidget",
        "sd-w-header",
        "ok_response",
        "kv_get_envelope",
    ] // rustPluginSystemPrompt 与 rustPluginEditSystemPrompt 必须包含的双端脚手架标记
}

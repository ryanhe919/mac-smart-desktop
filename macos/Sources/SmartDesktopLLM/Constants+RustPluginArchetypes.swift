// 扩展 LLMConstants 收口四套 sd_plugin_sdk 黄金蓝图、跨端契约校验、编译修复与实景门禁常量。
import Foundation

/// 扩展 LLMConstants 集中管理 1-Shot 黄金蓝图库、跨端契约规则、锁定 HTML 仅修 Rust 与离屏审校常量。
public extension LLMConstants {
    static let rustCompileMaxDiagnostics: Int = 6 // 反馈给编译修复模型的 rustc 结构化诊断条目上限
    static let rustPluginVisualGateVerifying: String =
        "正在使用模拟样本离屏渲染并执行插件组件视觉审校…" // Rust 插件组件进入实景样本离屏视觉门禁的进度文案
    static let rustPluginVisualGateRefiningDirective: String = """
    Visual-only HTML refinement for an already compiled Rust plugin widget.
    Modify ONLY `sandboxHtml` to fix every visual, contrast, spacing, clipping, and overflow defect.
    STRICTLY preserve ALL subscribed plugin topics (`defineWidget({ topics })` or `SmartDesktop.subscribe`),
    ALL dataContract camelCase field reads, ALL plugin commands (`data-sd-command`, `ctx.invoke`, or
    `SmartDesktop.plugin.invoke`), and NEVER add nested backdrop-filter.
    """ // 实景视觉门禁精修阶段约束模型仅调整 HTML 外观且锁定全部跨端契约的提示词指令

    static let crossContractTopicExtractPattern: String =
        #"\bplugin\.[a-z][a-z0-9_-]{1,31}\.[a-z][a-z0-9_-]{1,31}\b"# // 从 Rust 字符串字面量中提取插件主题的正则
    static let crossContractCamelCasePattern: String =
        #"^[a-z][a-zA-Z0-9]{0,63}$"# // 校验 dataContract 字段名严格遵循 camelCase 的正则
    static let crossContractCommandNamePattern: String =
        #"^[a-z][a-z0-9_-]{0,31}$"# // 校验 commandContract 指令名合法性的正则
    static let crossContractScriptBlockPattern: String =
        #"(?is)<\s*script\b[^>]*>(.*?)</\s*script\s*>"# // 提取沙箱 HTML 中全部内联脚本块的正则
    static let crossContractPluginInvokePattern: String =
        #"SmartDesktop\s*\.\s*plugin\s*\.\s*invoke\s*\(\s*['\"]([^'\"]+)['\"]"# // 提取沙箱调用插件双向指令名的正则
    static let crossContractContextInvokePattern: String =
        #"\bctx\s*\.\s*invoke\s*\(\s*['\"]([^'\"]+)['\"]"# // 提取 defineWidget 上下文 ctx.invoke 调用插件双向指令名的正则
    static let crossContractDataCommandAttrPattern: String =
        #"(?i)\bdata-sd-command\s*=\s*['\"]([^'\"]+)['\"]"# // 提取声明式 HTML 属性 data-sd-command 绑定插件双向指令名的正则
    static let crossContractOnCommandFnPattern: String =
        #"\bfn\s+on_command\b"# // 检测 Rust 源码是否实现 Plugin::on_command 处理函数的正则

    static let rustSourceRepairSystemPrompt: String = """
    You are a Rust compiler repair specialist for SmartDesktop plugins.
    Fix ALL rustc compilation errors in `rustSource` ONLY.
    The manifest, topics, dataContract fields, commandContract handlers, and frontend HTML are LOCKED.
    Return ONLY a JSON object with `rustSource` (full fixed Rust source) and optional `permissions`.
    Keep using `sd_plugin_sdk` (or std-only if the original did), ZERO external crates, ZERO unsafe,
    ZERO direct filesystem writes, and keep EVERY topic string, camelCase JSON field key, and
    `on_command` match arm intact.
    """ // 锁定 manifest/dataContract/html 仅修复 Rust 编译错误的轻量系统提示词

    static let rustSourceRepairJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["rustSource","permissions"],"properties":{\
    "rustSource":{"type":"string"},"permissions":{"anyOf":[{"type":"null"},{"type":"object",\
    "additionalProperties":false,"required":["readSystemMetrics","readFilesystemPaths",\
    "networkLocalhost","spawnSubprocess"],"properties":{"readSystemMetrics":{"type":"boolean"},\
    "readFilesystemPaths":{"type":"array","items":{"type":"string"}},"networkLocalhost":{"type":"boolean"},\
    "spawnSubprocess":{"type":"boolean"}}}]}}}
    """ // 约束编译修复阶段仅输出 rustSource 与可选 permissions 的轻量 JSON Schema

    static let rustArchetypeInteractiveTimerKeywords: [String] = [
        "番茄",
        "倒计时",
        "计时器",
        "专注",
        "打卡",
        "计数器",
        "习惯",
        "提醒",
        "pomodoro",
        "timer",
        "countdown",
        "stopwatch",
        "focus",
        "counter",
        "habit",
        "interactive",
    ] // 匹配 interactive_timer 状态化双向交互黄金蓝图的关键词表

    static let rustArchetypeLocalhostHTTPKeywords: [String] = [
        "ollama",
        "localhost",
        "127.0.0.1",
        "本地服务",
        "本地接口",
        "api",
        "http",
        "redis",
        "postgres",
        "mysql",
        "llm",
        "health",
        "endpoint",
        "server",
        "port",
        "端口探活",
        "服务状态",
    ] // 匹配 localhost_http 本机回环接口探活黄金蓝图的关键词表

    static let rustArchetypeReadonlyCLIKeywords: [String] = [
        "docker",
        "kubernetes",
        "k8s",
        "git",
        "commit",
        "热力图",
        "heatmap",
        "容器",
        "brew",
        "进程",
        "process",
        "ps",
        "tmux",
        "cli",
        "命令行",
        "agent",
        "subagent",
        "session",
        "会话",
        "orca",
        "claude",
        "codex",
    ] // 匹配 readonly_cli 只读命令行工具采集黄金蓝图的关键词表

    static let rustArchetypeSystemMetricsKeywords: [String] = [
        "cpu",
        "gpu",
        "温度",
        "功耗",
        "内存",
        "磁盘",
        "硬盘",
        "电池",
        "风扇",
        "网速",
        "网络流量",
        "负载",
        "系统监控",
        "硬件",
        "memory",
        "disk",
        "battery",
        "thermal",
        "metric",
        "load",
    ] // 匹配 system_metrics macOS 原生系统指标黄金蓝图的关键词表

    static let rustArchetypeSystemMetricsExample: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};

    struct SystemMetrics;

    impl Plugin for SystemMetrics {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> {
            Ok(Self)
        }

        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            let load = ctx.run_cmd_readonly("sysctl", &["-n", "vm.loadavg"]).unwrap_or_default();
            let load1m: f64 = load.split_whitespace().nth(1).and_then(|s| s.parse().ok()).unwrap_or(0.0);
            let mem = ctx.run_cmd_readonly("vm_stat", &[]).unwrap_or_default();
            let active_pages = mem.lines().filter(|l| l.contains("Pages active")).count();
            ctx.emit(
                "plugin.sys-metrics.overview",
                json!({ "loadAvg1m": load1m, "activeSampleCount": active_pages, "updatedAt": ctx.now_ms() }),
            )
        }

        fn on_command(&mut self, cmd: &str, _p: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh" => { self.on_tick(ctx)?; Ok(ctx.ok_response(None)) }
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }

        fn on_config_change(&mut self, _cfg: &JsonValue, ctx: &mut Context) -> Result<(), PluginError> {
            self.on_tick(ctx)
        }
    }

    sd_plugin_sdk::run!(SystemMetrics);
    """ // 系统指标采集型 ADR-0014 1-Shot 黄金蓝图范例（33 行）

    static let rustArchetypeLocalhostHTTPExample: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};
    use std::io::{Read, Write};
    use std::net::TcpStream;
    use std::time::{Duration, Instant};
    struct LocalServiceProbe;
    impl Plugin for LocalServiceProbe {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> { Ok(Self) }
        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            let start = Instant::now();
            let (mut online, mut status_code) = (false, 0_i64);
            if let Ok(mut stream) = TcpStream::connect(("127.0.0.1", 11434)) {
                let _ = stream.set_read_timeout(Some(Duration::from_millis(800)));
                let _ = stream.set_write_timeout(Some(Duration::from_millis(800)));
                let req = b"GET /api/tags HTTP/1.1\\r\\nHost: 127.0.0.1\\r\\nConnection: close\\r\\n\\r\\n";
                let mut buf = [0u8; 64];
                if stream.write_all(req).is_ok() {
                    if let Ok(n) = stream.read(&mut buf) {
                        let head = String::from_utf8_lossy(&buf[..n]);
                        status_code = head.split_whitespace().nth(1).and_then(|s| s.parse().ok()).unwrap_or(0);
                        online = (200..400).contains(&status_code);
                    }
                }
            }
            ctx.emit("plugin.local-probe.status", json!({ "online": online, "statusCode": status_code, "latencyMs": start.elapsed().as_millis() as i64, "updatedAt": ctx.now_ms() }))
        }
        fn on_command(&mut self, cmd: &str, _p: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh" => { self.on_tick(ctx)?; Ok(ctx.ok_response(None)) }
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }
        fn on_config_change(&mut self, _cfg: &JsonValue, ctx: &mut Context) -> Result<(), PluginError> { self.on_tick(ctx) }
    }
    sd_plugin_sdk::run!(LocalServiceProbe);
    """ // 本机回环 HTTP 探活型 ADR-0014 1-Shot 黄金蓝图范例（34 行）

    static let rustArchetypeReadonlyCLIExample: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};

    struct ReadonlyCliWatcher {
        include_all: bool,
    }

    impl Plugin for ReadonlyCliWatcher {
        fn init(ctx: &mut Context) -> Result<Self, PluginError> {
            Ok(Self { include_all: ctx.config().get_bool("includeAll").unwrap_or(false) })
        }

        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            let args: &[&str] = if self.include_all { &["ps", "-a", "--format", "{{.Names}}"] } else { &["ps", "--format", "{{.Names}}"] };
            let out = ctx.run_cmd_readonly("docker", args).unwrap_or_default();
            let names: Vec<&str> = out.lines().map(str::trim).filter(|s| !s.is_empty()).collect();
            let first_name = names.first().copied().unwrap_or("none");
            ctx.emit("plugin.docker-watch.containers", json!({ "runningCount": names.len(), "topContainer": first_name, "updatedAt": ctx.now_ms() }))
        }

        fn on_command(&mut self, cmd: &str, _p: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh" => { self.on_tick(ctx)?; Ok(ctx.ok_response(None)) }
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }

        fn on_config_change(&mut self, cfg: &JsonValue, ctx: &mut Context) -> Result<(), PluginError> {
            self.include_all = cfg.get_bool("includeAll").unwrap_or(self.include_all);
            self.on_tick(ctx)
        }
    }

    sd_plugin_sdk::run!(ReadonlyCliWatcher);
    """ // 只读 CLI 工具采集型 ADR-0014 1-Shot 黄金蓝图范例（33 行）

    static let rustArchetypeInteractiveTimerExample: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};

    struct FocusTimer { remaining_sec: i64, running: bool }

    impl Plugin for FocusTimer {
        fn init(ctx: &mut Context) -> Result<Self, PluginError> {
            let state = ctx.kv_get_envelope("state", 1);
            let remaining_sec = state.and_then(|v| v.get_i64("remainingSec")).unwrap_or(1500);
            let running = state.and_then(|v| v.get_bool("running")).unwrap_or(false);
            Ok(Self { remaining_sec, running })
        }
        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            if self.running && self.remaining_sec > 0 {
                self.remaining_sec -= 1;
                let _ = ctx.kv_set_envelope("state", 1, json!({ "remainingSec": self.remaining_sec, "running": self.running }));
            }
            ctx.emit("plugin.focus-timer.state", json!({ "remainingSec": self.remaining_sec, "running": self.running, "updatedAt": ctx.now_ms() }))
        }
        fn on_command(&mut self, cmd: &str, _p: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh" => { self.on_tick(ctx)?; return Ok(ctx.ok_response(None)); }
                "toggle" => self.running = !self.running,
                "reset" => { self.running = false; self.remaining_sec = 1500; }
                _ => return Err(PluginError::unknown_command(cmd)),
            }
            let _ = ctx.kv_set_envelope("state", 1, json!({ "remainingSec": self.remaining_sec, "running": self.running }));
            self.on_tick(ctx)?;
            Ok(ctx.ok_response(Some(json!({ "remainingSec": self.remaining_sec, "running": self.running }))))
        }
        fn on_config_change(&mut self, _cfg: &JsonValue, ctx: &mut Context) -> Result<(), PluginError> { self.on_tick(ctx) }
    }

    sd_plugin_sdk::run!(FocusTimer);
    """ // 交互计时与托管 KV 信封型 ADR-0014 1-Shot 黄金蓝图范例（33 行）
}

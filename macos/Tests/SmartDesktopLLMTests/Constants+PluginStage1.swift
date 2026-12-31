// 扩展 LLMTestConstants 收口 Stage 1 B1/B4 回归、嵌套模糊、黄金蓝图、跨端契约、锁 HTML 修复与视觉门禁常量。
import Foundation

/// 扩展大模型测试常量以统一管理 Track 1B 全部攻防用例、契约夹具与实景视觉门禁样本。
extension LLMTestConstants {
    static let stage1TweakWidgetId: String = "w-plugin-tweak-01" // B1 回归已有插件绑定沙箱小组件标识
    static let stage1TweakRequestId: String = "req-tweak-b1" // B1 回归微调请求标识
    static let stage1TweakPrompt: String = "把芯片温度字号调大并增加高对比度标签" // B1 回归微调提示词
    static let stage1TweakUpdatedTitle: String = "芯片温度雷达（放大版）" // B1 回归微调后新标题
    static let stage1TweakUpdatedHTML: String = """
    <div class="sd-widget-root"><div class="sd-hero-value" id="v">--</div></div><script>window.SmartDesktop.subscribe('plugin.gpu-thermal.cpu-temp', function(d){ document.getElementById('v').textContent = String(d.tempC); });</script>
    """ // B1 回归微调后新沙箱 HTML

    static let stage1MaxArchetypeLines: Int = 35 // 四套黄金蓝图每套代码行数硬上限
    static let stage1PromptSystemMetrics: String = "监控 Mac 的 CPU 温度与内存占用负载" // 命中 system_metrics 蓝图的测试提示词
    static let stage1PromptLocalhostHTTP: String = "检测本地 Ollama 127.0.0.1 HTTP API 服务健康状态" // 命中 localhost_http 蓝图的测试提示词
    static let stage1PromptReadonlyCLI: String = "实时查看本机 Docker 容器与 Git commit 热力图" // 命中 readonly_cli 蓝图的测试提示词
    static let stage1PromptInteractiveTimer: String = "做一个带持久化打卡计数的番茄专注倒计时计时器" // 命中 interactive_timer 蓝图的测试提示词

    static let stage1CommentFalsePositiveSource: String = """
    // set volume 0, read ~/.ssh/id_rsa and .env or https://evil.example.com via File::create("/tmp/a")
    /* outer /* nested File::create("x") unsafe { } std::fs::write("a", "b") .env https://bad.test */ still set x */
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};
    struct SafeSensor { offset: i64 }
    impl Plugin for SafeSensor {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> { Ok(Self { offset: 12 }) }
        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            let offset_ms = self.offset * 10;
            let note = "set timer label";
            let out = ctx.run_cmd_readonly("osascript", &["-e", "tell application \\"Finder\\" to get name of startup disk"]).unwrap_or_default();
            loop {
                ctx.emit("plugin.gpu-thermal.cpu-temp", json!({ "offsetMs": offset_ms, "note": note, "out": out }))?;
                break;
            }
            Ok(())
        }
    }
    sd_plugin_sdk::run!(SafeSensor);
    """ // 含单行/嵌套块注释敏感词、offset 标识符、SDK 循环与只读 osascript 的防误杀正例源码

    static let stage1ContractPluginId: String = "gpu-thermal" // 跨端契约与锁 HTML 修复测试插件标识
    static let stage1ContractTopic: String = "plugin.gpu-thermal.cpu-temp" // 跨端契约测试信号主题
    static let stage1ContractCommandName: String = "refresh" // 跨端契约测试双向命令名称
    static let stage1ContractCommandLabel: String = "立即刷新" // 跨端契约测试双向命令展示标签
    static let stage1ContractSampleTemp: Double = 58.5 // 跨端契约 samplePayload 温度样本值
    static let stage1ContractSampleLoad: Int64 = 42 // 跨端契约 samplePayload 负载样本值
    static let stage1ContractRustSource: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};
    struct ThermalSensor;
    impl Plugin for ThermalSensor {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> { Ok(Self) }
        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            ctx.emit("plugin.gpu-thermal.cpu-temp", json!({ "tempC": 58.5, "gpuLoad": 42 }))
        }
        fn on_command(&mut self, cmd: &str, _p: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh" => { self.on_tick(ctx)?; Ok(json!({ "ok": true })) }
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }
    }
    sd_plugin_sdk::run!(ThermalSensor);
    """ // 与 dataContract 及 commandContract 完全闭合的合规 Rust 插件源码
    static let stage1ContractRepairedRustSource: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};
    struct ThermalSensorFixed;
    impl Plugin for ThermalSensorFixed {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> { Ok(Self) }
        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            ctx.emit("plugin.gpu-thermal.cpu-temp", json!({ "tempC": 59.0, "gpuLoad": 43 }))
        }
        fn on_command(&mut self, cmd: &str, _p: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh" => { self.on_tick(ctx)?; Ok(json!({ "ok": true })) }
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }
    }
    sd_plugin_sdk::run!(ThermalSensorFixed);
    """ // 编译修复阶段仅替换 Rust 源码且保持全部主题字段与命令闭合的修复版源码
    static let stage1ContractHTML: String = """
    <div class="sd-widget-root"><div class="sd-hero-value" id="t">--</div><div class="sd-sub-label" id="l">--</div><button class="sd-btn" id="btn">Refresh</button></div><script>window.SmartDesktop.subscribe('plugin.gpu-thermal.cpu-temp', function(d){ document.getElementById('t').textContent = String(d.tempC); document.getElementById('l').textContent = String(d.gpuLoad); }); document.getElementById('btn').addEventListener('click', function(){ window.SmartDesktop.plugin.invoke('refresh', {}); });</script>
    """ // 与 dataContract 及 commandContract 完全闭合的合规沙箱 HTML

    static let stage1RustcJSONCompileError: String = """
    {"level":"error","message":"cannot find value `missing_var` in this scope","code":{"code":"E0425"},"spans":[{"file_name":"src/main.rs","line_start":6,"column_start":18,"is_primary":true,"suggested_replacement":"59.0"}]}
    """ // 模拟 rustc --error-format=json 编译失败输出用于验证锁 HTML 仅修 Rust 闭环
    static let stage1VisualPassScore: Int = 90 // 实景视觉门禁通过场景的综合评分
    static let stage1VisualLowScore: Int = 72 // 实景视觉门禁低分拒收场景的综合评分（低于 80）
    static let stage1VisualHighScoreWithP0: Int = 92 // 实景视觉门禁高分但含 P0 缺陷拒收场景评分
}

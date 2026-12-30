// 扩展 LLMTestConstants 定义 Rust 源码审计、插件编译自修正与 Agent 第 14 工具测试常量。
import Foundation

/// 扩展大模型测试常量以收口 Rust 插件审计与 AI 自动编译生成测试夹具。
extension LLMTestConstants {
    static let rustPluginId: String = "gpu-thermal" // 测试 Rust 插件唯一标识（含连字符）
    static let rustPluginTopic: String = "plugin.gpu-thermal.cpu-temp" // 测试 Rust 插件信号主题（含连字符）
    static let rustPluginUndeclaredTopic: String = "plugin.gpu-thermal.secret-metric" // 未在能力清单声明的插件主题负例
    static let rustPluginName: String = "GPU 温度监控" // 测试 Rust 插件展示名称
    static let rustPluginDesc: String = "实时采集本机芯片温度与功耗" // 测试 Rust 插件功能简介
    static let rustPluginWidgetTitle: String = "芯片温度雷达" // 测试配套沙箱组件标题
    static let rustPluginPrompt: String = "帮我做一个实时监控本机 GPU 温度的 Rust 小组件" // 测试自然语言需求提示词
    static let rustPluginIntervalMs: Int = 2_000 // 测试 Rust 插件默认采样间隔毫秒数
    static let rustPluginHash: String = "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789" // 测试固定 64 位 SHA-256 哈希
    static let rustPluginClockMs: Int64 = 1_798_516_970_000 // 测试固定毫秒时间戳
    static let rustPluginRustcPath: String = "/Users/alice/.cargo/bin/rustc" // 模拟可用 rustc 绝对路径
    static let rustPluginRustcVersion: String = "rustc 1.84.0 (mock)" // 模拟可用 rustc 版本号
    static let rustPluginCompileErrorMsg: String = "error[E0425]: cannot find value `temp` in this scope" // 模拟 rustc 编译失败 stderr 片段
    static let rustPluginAgentCallId: String = "call-rust-plugin-01" // Agent 调用第 14 工具使用的调用标识
    static let rustPluginAgentFinalReply: String = "已为你编译 GPU 温度监控 Rust 插件，请审查源码后批准运行。" // Agent 完成第 14 工具后的最终回复
    static let rustPluginSafeSource: String = """
    use std::thread;
    use std::time::{Duration, SystemTime, UNIX_EPOCH};
    fn main() {
        let ts = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_millis();
        println!(r#"{{"topic":"plugin.gpu-thermal.cpu-temp","data":{{"tempC":48.2}},"ts":{}}}"#, ts);
        thread::sleep(Duration::from_millis(2000));
    }
    """ // 合规零依赖 std-only Rust 监控插件源码样本
    static let rustPluginUnsafeSource: String = """
    fn main() { unsafe { let p: *const u8 = std::ptr::null(); let _ = p; } }
    """ // 包含 unsafe 块应被 RustCodeAuditor 拦截的违规源码样本
    static let rustPluginSafeHTML: String = """
    <div id="v">--</div><script>window.SmartDesktop.subscribe('plugin.gpu-thermal.cpu-temp', function(d){ document.getElementById('v').textContent = String(d.tempC); });</script>
    """ // 订阅已声明含连字符插件主题的合规沙箱前端 HTML 样本
    static let rustPluginUndeclaredHTML: String = """
    <div id="v">--</div><script>window.SmartDesktop.subscribe('plugin.gpu-thermal.secret-metric', function(){});</script>
    """ // 订阅未声明插件主题应被 SandboxCodeAuditor 拦截的 HTML 样本
}

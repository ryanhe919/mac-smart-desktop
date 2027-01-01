// 扩展 CollectorsTestConstants 收口插件环境变量清洗、SDK 100KB 解析与 agent-office 示例插件实跑测试常量。
import Foundation

/// 扩展采集器测试常量以统一管理环境白名单清洗、SDK 载荷上限与示例插件编译运行测试夹具。
extension CollectorsTestConstants {
    static let envSanitizerPluginId: String = "env-check" // 环境变量清洗单元测试使用的插件标识
    static let envSanitizerCustomBinDir: String = "/custom/bin" // 模拟调用方自定义前置 PATH 目录
    static let envSanitizerHomebrewBinDir: String = "/opt/homebrew/bin" // 用于验证去重保留顺序的 Homebrew 目录
    static let envSanitizerUsrBinDir: String = "/usr/bin" // 用于验证已有系统目录保留顺序的测试条目
    static let envSanitizerUsrLocalBinDir: String = "/usr/local/bin" // 用于验证追加补全的本地工具目录
    static let envSanitizerOrcaBinDir: String = "/Applications/Orca.app/Contents/Resources/bin" // 用于验证追加补全的 Orca CLI 目录
    static let envSanitizerExistingPATH: String = "/custom/bin:/opt/homebrew/bin:/usr/bin" // 模拟已有且含部分兜底条目的输入 PATH
    static let envSanitizerSecretKey: String = "OPENAI_API_KEY" // 必须被白名单清洗剥离的敏感环境变量键名
    static let envSanitizerSecretValue: String = "sk-secret" // 必须被白名单清洗剥离的敏感密钥测试值

    static let sdkLimitsPluginId: String = "sdk-limits" // SDK 100KB 解析与 64KB 线帧上限测试插件标识
    static let sdkLimitsTopic: String = "plugin.sdk-limits.metrics" // SDK 载荷上下限测试信号主题
    static let sdkLimitsMinParsedBytes: Int64 = 100_000 // 验证 JsonValue::parse 突破 64KB 解析的最小字节阈值
    static let sdkLimitsReadTimeoutSec: TimeInterval = 10.0 // 实编实跑 SDK 限制验证插件等待帧的超时秒数
    static let sdkLimitsPluginSource: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};

    struct LimitsPlugin;

    impl Plugin for LimitsPlugin {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> {
            Ok(Self)
        }

        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            let big_json = format!("{{\\"blob\\":\\"{}\\"}}", "a".repeat(100_000));
            let parsed_bytes = JsonValue::parse(&big_json)
                .ok()
                .and_then(|v| v.get_str("blob").map(|s| s.len() as i64))
                .unwrap_or(0);
            let oversized = "x".repeat(66_000);
            let wire_reject_ok = ctx.emit("plugin.sdk-limits.metrics", json!({ "big": oversized })).is_err();
            ctx.emit(
                "plugin.sdk-limits.metrics",
                json!({
                    "parsedBytes": parsed_bytes,
                    "wireRejectOk": wire_reject_ok
                }),
            )
        }
    }

    sd_plugin_sdk::run!(LimitsPlugin);
    """ // 实编校验 JsonValue::parse 解析 100KB JSON 且 ctx.emit 拒绝 >=64KB 线帧的内联插件源码

    static let agentOfficePluginDirRelPath: String = "examples/plugins/agent-office" // 仓库内 agent-office 示例插件相对路径
    static let agentOfficeManifestFileName: String = "manifest.json" // agent-office 示例插件清单文件名
    static let agentOfficeMainSourceRelPath: String = "src/main.rs" // agent-office 示例插件 Rust 源码相对路径
    static let agentOfficeExpectedTopic: String = "plugin.agent-office.rooms" // agent-office 示例插件主信号主题
    static let agentOfficeRefreshCommand: String = "refresh_now" // agent-office 示例插件刷新房间双向指令名
    static let agentOfficeRefreshReqId: String = "req-agent-office-refresh-01" // 测试发送 refresh_now 指令使用的请求标识
    static let agentOfficeCommandTimeoutMs: Int = 10_000 // 发送 refresh_now 指令携带的超时毫秒数
    static let agentOfficeReadTimeoutSec: TimeInterval = 15.0 // 实编实跑 agent-office 等待首帧与命令响应的超时秒数
    static let agentOfficeRequiredPayloadKeys: [String] = [
        "rooms",
        "totalRooms",
        "activeRooms",
        "totalAgents",
        "workingAgents",
        "sources",
        "scannedAtMs",
    ] // agent-office rooms 信号载荷必须全部包含的顶层契约字段列表
}

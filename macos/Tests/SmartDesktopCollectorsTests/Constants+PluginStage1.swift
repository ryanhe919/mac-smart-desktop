// 扩展 CollectorsTestConstants 收口 Stage 1 熔断、代际竞态、限流日志、SDK、KV、快照与孤儿暂停测试常量。
import Foundation

/// 扩展采集器测试常量以统一管理 Track 1A 回归与新特性验证夹具。
extension CollectorsTestConstants {
    static let stage1CircuitPluginId: String = "crash-loop" // B2 熔断回归测试插件标识
    static let stage1CircuitTopic: String = "plugin.crash-loop.metrics" // B2 熔断回归测试信号主题
    static let stage1CircuitMaxWaitSteps: Int = 180 // 等待三次指数退避重启并触发熔断的最大轮询步数
    static let stage1CircuitPollNanos: UInt64 = 100_000_000 // 熔断状态轮询步长纳秒数（100ms）

    static let stage1GenPluginId: String = "gen-race" // B3 代际竞态回归测试插件标识
    static let stage1GenTopic: String = "plugin.gen-race.metrics" // B3 代际竞态回归测试信号主题
    static let stage1ExpectedRunnerGen: UInt64 = 7 // 直接校验 Runner 退出代际透传的期望代际号

    static let stage1DropPluginId: String = "noisy-drop" // B4-runner 丢帧限流日志测试插件标识
    static let stage1DropTopic: String = "plugin.noisy-drop.metrics" // B4-runner 丢帧限流日志测试信号主题
    static let stage1DropMalformedCount: Int = 8 // 单次突发输出非法 NDJSON 行数量
    static let stage1DropOversizedCount: Int = 4 // 单次突发输出超长 NDJSON 行数量
    static let stage1DropWindowBaseSec: TimeInterval = 1_000.0 // 丢帧告警限流器单元测试起始秒数
    static let stage1DropWindowAfterSec: TimeInterval = 1_061.0 // 超过 60s 窗口后的再次放行测试秒数

    static let stage1OpsPluginId: String = "ops-sensor" // KV 与轮转日志测试插件标识
    static let stage1OpsTopic: String = "plugin.ops-sensor.metrics" // KV 与轮转日志测试信号主题
    static let stage1KVDebounceWaitNanos: UInt64 = 750_000_000 // 等待 500ms KV 防抖落盘的纳秒时长
    static let stage1KVOversizedValueLen: Int = 66_000 // 触发 KV 64KB 总配额拦截的超长字符串长度
    static let stage1LogRotationLineLen: Int = 900 // 触发 256KB 单文件日志轮转的单行正文字符长度
    static let stage1LogRotationCount: Int = 340 // 触发日志轮转且不触碰每秒限流的累计日志条数
    static let stage1LogTailLimit: Int = 25 // 验证 readPluginLogs 截断与尾部拼接的行数上限

    static let stage1SnapPluginId: String = "snap-sensor" // 快照 FIFO 与回滚测试插件标识
    static let stage1SnapTopic: String = "plugin.snap-sensor.metrics" // 快照 FIFO 与回滚测试信号主题
    static let stage1SnapBaseTsMs: Int64 = 1_798_517_000_000 // 四份快照时间戳基准毫秒值
    static let stage1SnapStepTsMs: Int64 = 1_000 // 相邻快照时间戳递增步长毫秒值
    static let stage1SnapV1Source: String = "fn main() { println!(\"v1\"); }\n" // 快照 v1 版本示例源码
    static let stage1SnapV2Source: String = "fn main() { println!(\"v2\"); }\n" // 快照 v2 版本示例源码

    static let stage1OrphanAIId: String = "ai-orphan" // 应被自动暂停的孤儿 AI 插件标识
    static let stage1OrphanAITopic: String = "plugin.ai-orphan.metrics" // 孤儿 AI 插件信号主题
    static let stage1ActiveAIId: String = "ai-active" // 仍被小组件引用不应暂停的 AI 插件标识
    static let stage1ActiveAITopic: String = "plugin.ai-active.metrics" // 活跃 AI 插件信号主题
    static let stage1LocalUserId: String = "local-sensor" // 不应被孤儿暂停的本地手动插件标识
    static let stage1LocalUserTopic: String = "plugin.local-sensor.metrics" // 本地手动插件信号主题

    static let stage1FakeCommitHash: String = "abcdef1234567890abcdef1234567890abcdef12" // 模拟 rustc -vV 输出的 commit-hash
    static let stage1VerboseVersionOutput: String = """
    rustc 1.84.0 (abcdef123 2025-01-07)
    binary: rustc
    commit-hash: abcdef1234567890abcdef1234567890abcdef12
    host: aarch64-apple-darwin
    """ // 模拟 rustc -vV 完整多行版本横幅
    static let stage1SDKPluginId: String = "sdk-e2e" // 实编实跑 sd_plugin_sdk 端到端测试插件标识
    static let stage1SDKTopic: String = "plugin.sdk-e2e.metrics" // 实编实跑 sd_plugin_sdk 端到端测试信号主题
    static let stage1SDKPingSeqPrimary: Int64 = 42 // 首轮心跳 ping/pong 校验序号
    static let stage1SDKPingSeqAfterPanic: Int64 = 43 // panic 隔离恢复后的二次心跳 ping/pong 校验序号
    static let stage1SDKCmdPanicReqId: String = "req-panic-01" // 触发 on_command panic 隔离验证的请求标识
    static let stage1SDKReadTimeoutSec: TimeInterval = 5.0 // 实跑 SDK 二进制读取 stdout 帧的超时秒数
    static let stage1ExpectedBundleSDKSubpath: String = "rust-sdk/sd_plugin_sdk/src/lib.rs" // App Bundle Resources 内嵌微 SDK 源码的预期相对路径
    static let stage1MockRustcPath: String = "/mock/rustc" // 模拟微 SDK rlib 编译流程使用的虚拟 rustc 路径
    static let stage1MockRlibPayload: String = "mock-rlib" // 模拟 rustc 输出的占位 rlib 二进制正文
    static let stage1BundleResourcesDirName: String = "mock-bundle-resources" // 模拟 App Bundle Resources 根目录名称
    static let stage1BundleSDKLibContent: String = "pub fn bundled_sdk_marker() -> u32 { 2026 }\n" // 模拟随包嵌入的 sd_plugin_sdk lib.rs 源码样本
    static let stage1BundleSDKCargoContent: String = "[package]\nname = \"sd_plugin_sdk\"\nversion = \"0.1.0\"\nedition = \"2021\"\n# bundled-marker\n" // 模拟随包嵌入的 sd_plugin_sdk Cargo.toml 清单样本
    static let stage1FallbackSDKDirName: String = "fallback-sdk-only" // 仅含 src/lib.rs 缺少 sibling Cargo.toml 的兜底镜像测试目录名
    static let stage1FallbackCargoExpectedName: String = "name = \"sd_plugin_sdk\"" // 缺少随包 Cargo.toml 时兜底生成清单应包含的 crate 名称片段
    static let stage1SDKPluginSource: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, LogLevel, Plugin, PluginError};

    struct E2EPlugin {
        tag: String,
        seed: i64,
    }

    impl Plugin for E2EPlugin {
        fn init(ctx: &mut Context) -> Result<Self, PluginError> {
            let tag = ctx.config().get_str("tag").unwrap_or("none").to_string();
            let seed = ctx.kv_get("seed").and_then(|v| v.as_i64()).unwrap_or(0);
            Ok(Self { tag, seed })
        }

        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            ctx.emit(
                "plugin.sdk-e2e.metrics",
                json!({
                    "tag": self.tag.as_str(),
                    "seed": self.seed,
                    "nanVal": f64::NAN,
                    "infVal": f64::INFINITY
                }),
            )
        }

        fn on_command(&mut self, cmd: &str, _params: &JsonValue, _ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "boom" => panic!("deliberate test panic"),
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }

        fn on_shutdown(&mut self, ctx: &mut Context) {
            ctx.log(LogLevel::Info, "bye-from-shutdown");
        }
    }

    sd_plugin_sdk::run!(E2EPlugin);
    """ // 用于实编实跑校验 init/ready/signal/NaN->null/ping->pong/catch_unwind/shutdown 的真实 SDK 插件源码
}

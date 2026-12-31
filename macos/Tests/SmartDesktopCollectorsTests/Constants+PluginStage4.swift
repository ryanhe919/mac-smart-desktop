// 扩展 CollectorsTestConstants 定义 Stage 4 实编 v2 双向插件、热调参、日志钳制与回滚失败测试常量。
import Foundation

/// 扩展采集器测试常量以收口 Stage 4 双向命令、并发熔断、异常退出、热配置与日志回滚夹具。
extension CollectorsTestConstants {
    static let stage4BidirPluginId: String = "s4-bidir" // Stage 4 实编 v2 双向插件标识
    static let stage4BidirTopic: String = "plugin.s4-bidir.metrics" // Stage 4 实编 v2 双向插件信号主题
    static let stage4ReadyWaitMaxSteps: Int = 100 // 等待实跑插件进入 v2 ready 状态的最大轮询步数
    static let stage4ReadyPollNanos: UInt64 = 50_000_000 // 等待 v2 ready 状态的轮询间隔纳秒数（50ms）
    static let stage4MinCommandTimeoutMs: Int = 500 // 触发 PLUGIN_COMMAND_TIMEOUT 的最小合法超时毫秒数
    static let stage4NormalCommandTimeoutMs: Int = 5_000 // 常规双向命令调用超时毫秒数
    static let stage4HotConfigTag: String = "hot-v2-tag" // 热更新 config.updated 推送的新配置标签值
    static let stage4HotConfigIntervalMs: Int = 1_500 // 热更新 config.updated 推送的新采样间隔毫秒数
    static let stage4BusyTotalRequests: Int = 9 // 超过 8 并发上限触发 PLUGIN_BUSY 的并发调用总数
    static let stage4SlowCancelDelayMs: Int64 = 900 // 慢命令耗时毫秒数（大于 500ms 超时阈值）
    static let stage4HoldDelayMs: Int64 = 250 // 并发占槽慢命令耗时毫秒数
    static let stage4LogsOverflowCount: Int = 230 // 用于验证 getPluginLogs 上限钳制至 200 行的日志总条数
    static let stage4LogsZeroLimit: Int = 0 // 触发 getPluginLogs 下限钳制至 1 行的入参
    static let stage4LogsOverLimit: Int = 999 // 触发 getPluginLogs 上限钳制至 200 行的入参
    static let stage4MissingSnapshotId: String = "nonexistent-snapshot-id" // 验证 rollbackPlugin 拒绝未知快照的标识
    static let stage4OpsPluginId: String = "s4-ops" // 日志钳制与回滚失败测试插件标识
    static let stage4OpsTopic: String = "plugin.s4-ops.metrics" // 日志钳制与回滚失败测试信号主题
    static let stage4BidirPluginSource: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, LogLevel, Plugin, PluginError};
    use std::thread;
    use std::time::Duration;

    struct Stage4BidirPlugin {
        tag: String,
        config_changes: i64,
    }

    impl Plugin for Stage4BidirPlugin {
        fn init(ctx: &mut Context) -> Result<Self, PluginError> {
            let tag = ctx.config().get_str("tag").unwrap_or("initial").to_string();
            Ok(Self { tag, config_changes: 0 })
        }

        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            ctx.emit("plugin.s4-bidir.metrics", json!({ "tag": self.tag.as_str(), "changes": self.config_changes }))
        }

        fn on_config_change(&mut self, cfg: &JsonValue, ctx: &mut Context) -> Result<(), PluginError> {
            if let Some(next_tag) = cfg.get_str("tag") {
                self.tag = next_tag.to_string();
            }
            self.config_changes += 1;
            ctx.log(LogLevel::Info, "config-hot-reloaded");
            Ok(())
        }

        fn on_command(&mut self, cmd: &str, params: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "echo" => {
                    let msg = params.get_str("msg").unwrap_or("");
                    Ok(json!({ "echo": msg, "tag": self.tag.as_str(), "changes": self.config_changes }))
                }
                "fail_biz" => Err(PluginError::new("BIZ_REJECTED", "business rule rejected")),
                "panic_boom" => panic!("deliberate stage4 panic"),
                "slow_cancel" => {
                    let ms = params.get_i64("delayMs").unwrap_or(900).max(50) as u64;
                    thread::sleep(Duration::from_millis(ms));
                    Ok(json!({ "done": true }))
                }
                "burst_and_reply" => {
                    for idx in 0..10 {
                        let _ = ctx.emit("plugin.s4-bidir.metrics", json!({ "seq": idx }));
                    }
                    Ok(json!({ "bypassed": true, "emitted": 10 }))
                }
                "hold" => {
                    let ms = params.get_i64("delayMs").unwrap_or(250).max(50) as u64;
                    thread::sleep(Duration::from_millis(ms));
                    Ok(json!({ "held": true }))
                }
                "crash_now" => std::process::exit(42),
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }
    }

    sd_plugin_sdk::run!(Stage4BidirPlugin);
    """ // 覆盖成功/业务失败/panic恢复/超时取消/并发占槽/信号限流旁路/热配置/异常退出的真实 v2 SDK 插件源码
}

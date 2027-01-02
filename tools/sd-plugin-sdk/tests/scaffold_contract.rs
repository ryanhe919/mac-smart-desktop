// 验证 sd_plugin_sdk 的 ADR-0014 版本化 KV 信封、标准指令成功信封与 TestContext 全生命周期闭环。
use sd_plugin_sdk::testing::{
    assert_camel_case_keys, assert_command_ok_envelope, TestContext,
};
use sd_plugin_sdk::{json, Context, JsonValue, LogLevel, Plugin, PluginError};

const PLUGIN_ID: &str = "focus-sample"; // 集成测试示例插件唯一标识
const TOPIC_METRICS: &str = "plugin.focus-sample.metrics"; // 示例插件推送的指标信号主题
const KV_STATE_KEY: &str = "state"; // 示例插件版本化状态 KV 键名
const SCHEMA_V1: u32 = 1; // 示例插件 KV 信封版本号 1
const SCHEMA_V2: u32 = 2; // 不匹配版本号测试样本 2
const FIXED_TS_MS: i64 = 1_798_516_800_000; // 确定性测试 Unix 毫秒时间戳
const SECOND_TS_MS: i64 = 1_798_516_805_000; // 次轮确定性测试 Unix 毫秒时间戳
const DEFAULT_LIMIT: i64 = 5; // 插件默认条目展示上限

/// 遵循 ADR-0014 四段式契约的集成测试示例插件结构。
struct FocusSamplePlugin {
    limit: i64,
    paused: bool,
    refresh_count: i64,
}

impl FocusSamplePlugin {
    /// 将当前插件运行态以版本化 KV 信封写入宿主代管存储。
    fn persist(&self, ctx: &mut Context) -> Result<(), PluginError> {
        ctx.kv_set_envelope(
            KV_STATE_KEY,
            SCHEMA_V1,
            json!({ "paused": self.paused, "refreshCount": self.refresh_count }),
        )
    }

    /// 采集模拟只读命令输出并推送标准 camelCase 指标信号帧。
    fn emit_metrics(&self, ctx: &mut Context) -> Result<(), PluginError> {
        let raw = ctx
            .run_cmd_readonly("sysctl", &["-n", "vm.loadavg"])
            .unwrap_or_else(|_| "0.00".to_string());
        ctx.emit(
            TOPIC_METRICS,
            json!({
                "paused": self.paused,
                "limit": self.limit,
                "refreshCount": self.refresh_count,
                "loadSummary": raw.trim(),
                "updatedAt": ctx.now_ms()
            }),
        )
    }
}

impl Plugin for FocusSamplePlugin {
    /// 初始化插件配置并从版本化 KV 信封恢复暂停态与刷新计数。
    fn init(ctx: &mut Context) -> Result<Self, PluginError> {
        let limit = ctx.config().get_i64("limit").unwrap_or(DEFAULT_LIMIT);
        let state = ctx.kv_get_envelope(KV_STATE_KEY, SCHEMA_V1);
        let paused = state.and_then(|v| v.get_bool("paused")).unwrap_or(false);
        let refresh_count = state.and_then(|v| v.get_i64("refreshCount")).unwrap_or(0);
        ctx.log(LogLevel::Info, "focus-sample initialized");
        Ok(Self {
            limit,
            paused,
            refresh_count,
        })
    }

    /// 定时采样并推送最新指标帧。
    fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
        self.emit_metrics(ctx)
    }

    /// 响应 refresh 与 toggle 双向指令并返回标准 PluginCommandSuccessEnvelope。
    fn on_command(
        &mut self,
        cmd: &str,
        params: &JsonValue,
        ctx: &mut Context,
    ) -> Result<JsonValue, PluginError> {
        match cmd {
            "refresh" => {
                self.refresh_count += 1;
                self.persist(ctx)?;
                self.on_tick(ctx)?;
                Ok(ctx.ok_response(None))
            }
            "toggle" => {
                self.paused = params.get_bool("paused").unwrap_or(!self.paused);
                self.persist(ctx)?;
                self.emit_metrics(ctx)?;
                Ok(ctx.ok_response(Some(json!({ "paused": self.paused }))))
            }
            _ => Err(PluginError::unknown_command(cmd)),
        }
    }

    /// 热更新插件配置参数并立即推送新帧。
    fn on_config_change(&mut self, cfg: &JsonValue, ctx: &mut Context) -> Result<(), PluginError> {
        if let Some(next_limit) = cfg.get_i64("limit") {
            self.limit = next_limit;
        }
        ctx.log(LogLevel::Info, "focus-sample config updated");
        self.emit_metrics(ctx)
    }
}

/// 验证 Context::kv_set_envelope 与 kv_get_envelope 的版本匹配读取、失配返回 None 与完整信封字段。
#[test]
fn kv_envelope_roundtrip_and_version_mismatch() {
    let mut ctx = TestContext::new(PLUGIN_ID).with_now_ms(FIXED_TS_MS);
    ctx.kv_set_envelope(KV_STATE_KEY, SCHEMA_V1, json!({ "paused": true, "count": 4 }))
        .expect("kv_set_envelope should succeed");

    let raw = ctx.kv_get(KV_STATE_KEY).expect("raw kv entry must exist");
    assert_eq!(raw.get_i64("schemaVersion"), Some(i64::from(SCHEMA_V1)));
    assert_eq!(raw.get_i64("updatedAt"), Some(FIXED_TS_MS));
    assert_eq!(
        raw.get("data").and_then(|d| d.get_bool("paused")),
        Some(true)
    );

    let matched = ctx
        .kv_get_envelope(KV_STATE_KEY, SCHEMA_V1)
        .expect("matching schemaVersion must return data");
    assert_eq!(matched.get_bool("paused"), Some(true));
    assert_eq!(matched.get_i64("count"), Some(4));
    assert!(ctx.kv_get_envelope(KV_STATE_KEY, SCHEMA_V2).is_none());
}

/// 验证 Context::ok_response、ok_ack 与非对象自动包装 value 字段均满足标准成功信封契约。
#[test]
fn ok_response_ack_object_and_scalar_wrapping() {
    let ctx = TestContext::new(PLUGIN_ID).with_now_ms(FIXED_TS_MS);

    let none_res = ctx.ok_response(None);
    assert_command_ok_envelope(&none_res);
    assert_eq!(none_res.get_bool("ok"), Some(true));
    assert_eq!(none_res.get_i64("updatedAt"), Some(FIXED_TS_MS));
    assert!(none_res.get("data").is_none());

    let ack_res = ctx.ok_ack();
    assert_command_ok_envelope(&ack_res);
    assert_eq!(ack_res, none_res);

    let obj_res = ctx.ok_response(Some(json!({ "paused": true, "count": 2 })));
    assert_command_ok_envelope(&obj_res);
    assert_eq!(
        obj_res.get("data").and_then(|d| d.get_bool("paused")),
        Some(true)
    );
    assert_eq!(
        obj_res.get("data").and_then(|d| d.get_i64("count")),
        Some(2)
    );

    let scalar_res = ctx.ok_response(Some(JsonValue::from("done")));
    assert_command_ok_envelope(&scalar_res);
    assert_eq!(
        scalar_res.get("data").and_then(|d| d.get_str("value")),
        Some("done")
    );
}

/// 验证 TestContext 的模拟命令成功/错误、预置 KV 信封、日志信号收集与清理能力。
#[test]
fn test_context_mocks_commands_kv_logs_and_clear() {
    let mut ctx = TestContext::new(PLUGIN_ID)
        .with_now_ms(SECOND_TS_MS)
        .with_config(json!({ "limit": 9 }))
        .with_kv_envelope(KV_STATE_KEY, SCHEMA_V1, json!({ "paused": true }))
        .with_cmd_output("uptime", &[], Ok("12:00 up 3 days"))
        .with_cmd_output("failbin", &["--bad"], Err("simulated exit 1"));

    assert_eq!(ctx.now_ms(), SECOND_TS_MS);
    assert_eq!(ctx.config().get_i64("limit"), Some(9));
    assert_eq!(
        ctx.kv_get_envelope(KV_STATE_KEY, SCHEMA_V1)
            .and_then(|d| d.get_bool("paused")),
        Some(true)
    );
    assert_eq!(
        ctx.run_cmd_readonly("uptime", &[]).expect("mocked ok cmd"),
        "12:00 up 3 days"
    );
    let mock_err = ctx
        .run_cmd_readonly("failbin", &["--bad"])
        .expect_err("mocked err cmd");
    assert!(mock_err.message.contains("simulated exit 1"));
    let missing_err = ctx
        .run_cmd_readonly("unregistered", &[])
        .expect_err("unregistered cmd must fail without spawning subprocess");
    assert!(missing_err.message.contains("No mock command output"));

    ctx.log(LogLevel::Warn, "test warning");
    let now = ctx.now_ms();
    ctx.emit("status", json!({ "healthy": true, "updatedAt": now }))
        .expect("emit short topic");
    assert_eq!(ctx.emitted_logs().len(), 1);
    assert_eq!(ctx.emitted_logs()[0].level, "warn");
    assert_eq!(ctx.emitted_logs()[0].message, "test warning");
    assert_eq!(ctx.emitted_signals().len(), 1);
    assert_eq!(ctx.emitted_signals()[0].topic, "plugin.focus-sample.status");
    assert_camel_case_keys(&ctx.emitted_signals()[0].data);

    ctx.clear_emitted();
    assert!(ctx.emitted_signals().is_empty());
    assert!(ctx.emitted_logs().is_empty());
}

/// 验证示例插件完整执行 init、on_tick、refresh、toggle、unknown 指令与 on_config_change 闭环。
#[test]
fn full_plugin_lifecycle_scaffold_contract_loop() {
    let mut ctx = TestContext::new(PLUGIN_ID)
        .with_now_ms(FIXED_TS_MS)
        .with_config(json!({ "limit": 7 }))
        .with_kv_envelope(
            KV_STATE_KEY,
            SCHEMA_V1,
            json!({ "paused": false, "refreshCount": 2 }),
        )
        .with_cmd_output("sysctl", &["-n", "vm.loadavg"], Ok("{ 1.25 1.10 0.95 }\n"));

    let mut plugin = FocusSamplePlugin::init(&mut ctx).expect("init must succeed");
    assert_eq!(ctx.emitted_logs().len(), 1);

    plugin.on_tick(&mut ctx).expect("on_tick must succeed");
    assert_eq!(ctx.emitted_signals().len(), 1);
    let tick_sig = &ctx.emitted_signals()[0];
    assert_eq!(tick_sig.topic, TOPIC_METRICS);
    assert_eq!(tick_sig.ts, FIXED_TS_MS);
    assert_camel_case_keys(&tick_sig.data);
    assert_eq!(tick_sig.data.get_i64("limit"), Some(7));
    assert_eq!(tick_sig.data.get_i64("refreshCount"), Some(2));
    assert_eq!(tick_sig.data.get_str("loadSummary"), Some("{ 1.25 1.10 0.95 }"));

    let refresh_res = plugin
        .on_command("refresh", &json!({}), &mut ctx)
        .expect("refresh command must succeed");
    assert_command_ok_envelope(&refresh_res);
    assert!(refresh_res.get("data").is_none());
    assert_eq!(
        ctx.kv_get_envelope(KV_STATE_KEY, SCHEMA_V1)
            .and_then(|d| d.get_i64("refreshCount")),
        Some(3)
    );

    let toggle_res = plugin
        .on_command("toggle", &json!({ "paused": true }), &mut ctx)
        .expect("toggle command must succeed");
    assert_command_ok_envelope(&toggle_res);
    assert_eq!(
        toggle_res.get("data").and_then(|d| d.get_bool("paused")),
        Some(true)
    );

    let unknown_err = plugin
        .on_command("unknown", &json!({}), &mut ctx)
        .expect_err("unknown command must return UNKNOWN_COMMAND");
    assert_eq!(unknown_err.code, "UNKNOWN_COMMAND");

    ctx.clear_emitted();
    plugin
        .on_config_change(&json!({ "limit": 12 }), &mut ctx)
        .expect("on_config_change must succeed");
    assert_eq!(ctx.emitted_logs().len(), 1);
    assert_eq!(ctx.emitted_signals().len(), 1);
    assert_eq!(ctx.emitted_signals()[0].data.get_i64("limit"), Some(12));
    assert_camel_case_keys(&ctx.emitted_signals()[0].data);
}

/// 验证 assert_camel_case_keys 在遇到蛇形命名键时触发断言失败。
#[test]
#[should_panic(expected = "Expected camelCase JSON key")]
fn assert_camel_case_keys_rejects_snake_case() {
    assert_camel_case_keys(&json!({ "refresh_count": 1 }));
}

/// 验证 assert_command_ok_envelope 在遇到额外字段或 ok=false 时触发断言失败。
#[test]
#[should_panic(expected = "Unexpected extra key")]
fn assert_command_ok_envelope_rejects_extra_fields() {
    assert_command_ok_envelope(&json!({ "ok": true, "updatedAt": FIXED_TS_MS, "extra": 1 }));
}

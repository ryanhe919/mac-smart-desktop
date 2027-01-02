// 定义 Stage 4 前端跨端校验器单元测试使用的 21 错误码、v2 摘要与四条新 RPC 常量。

/** Stage 4 跨端入站校验单元测试统一夹具与断言常量集合。 */
export const PLUGIN_STAGE4_VALIDATOR_CONSTANTS = {
  EXPECTED_ERROR_CODE_COUNT: 21, // 含 ADR-0013 方案包错误码在内的跨端共享机器可读错误码总数
  EXPECTED_RPC_METHOD_COUNT: 30, // 含 canvas.enterHUD 与 canvas.clearPlannerStatus 在内的 Web 到 Native RPC 方法总数
  ALL_BRIDGE_ERROR_CODES: [
    "INVALID_PARAMS",
    "UNKNOWN_METHOD",
    "WIDGET_NOT_FOUND",
    "WIDGET_LOCKED",
    "LAYOUT_NO_SPACE",
    "CAPABILITY_DENIED",
    "ACTION_FORBIDDEN",
    "ACTION_FAILED",
    "LLM_UNAVAILABLE",
    "LLM_INVALID_OUTPUT",
    "RUST_TOOLCHAIN_MISSING",
    "PLUGIN_COMPILE_FAILED",
    "PLUGIN_AUDIT_FAILED",
    "PLUGIN_NOT_FOUND",
    "PLUGIN_NOT_RUNNING",
    "PLUGIN_COMMAND_TIMEOUT",
    "PLUGIN_COMMAND_FAILED",
    "PLUGIN_ROLLBACK_FAILED",
    "PRESET_INVALID_ARCHIVE",
    "PRESET_AUDIT_FAILED",
    "INTERNAL_ERROR",
  ] as const, // 跨端契约闭合的全部 21 个机器可读错误码枚举集合
  UNKNOWN_ERROR_CODE: "PLUGIN_SHELL_EXEC", // 未在契约声明应被 isBridgeResponse 拒绝的非法错误码
  VALID_PLUGIN_ID: "gpu-thermal", // 合法 Rust 插件标识样本
  VALID_TOPIC: "plugin.gpu-thermal.metrics", // 合法插件信号主题样本
  VALID_CMD_PRIMARY: "refresh_now", // 首条合法双向插件指令名称
  VALID_CMD_SECONDARY: "set_threshold", // 第二条合法双向插件指令名称
  INVALID_COMMANDS: ["", "RefreshNow", "1bad", "bad.cmd", `a${"b".repeat(32)}`] as const, // 应被 isPluginCommandName 拒绝的非法指令名负例
  VALID_HASH: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", // 合法 64 位小写 SHA-256 哈希
  VALID_TS_MS: 1_798_517_100_000, // 固定毫秒时间戳夹具
  VALID_TIMEOUT_MS: 5_000, // 合法双向命令超时毫秒数
  INVALID_TIMEOUT_TOO_SMALL: 499, // 低于 500ms 下限的非法超时负例
  INVALID_TIMEOUT_TOO_LARGE: 30_001, // 高于 30000ms 上限的非法超时负例
  VALID_SNAPSHOT_COUNT: 3, // 合法回滚快照计数样本
  OVER_MAX_SNAPSHOT_COUNT: 11, // 超过 10 份上限的非法快照计数负例
  INVALID_PROTOCOL_VERSION: 3, // 未声明的非法协议版本号负例
  VALID_DURATION_MS: 14, // plugin.invokeCommand 合法响应耗时毫秒数
  SAMPLE_LOG_LINE: "[1798517100000] [INFO] v2 ready", // plugin.getLogs 合法脱敏日志行样本
  SAMPLE_TEMP_C: 53.6, // samplePayloads 示例温度浮点值
  VALID_EXECUTION_ENGINES: ["native", "wasm"] as const, // ADR-0010 Phase 2 合法插件执行引擎枚举值列表
  INVALID_EXECUTION_ENGINES: ["docker", "", null, 42] as const, // 应被 isRustPluginSummary 拒绝的非法 executionEngine 负例
  INVALID_WASM_TARGET_FLAGS: ["true", "false", null, 1, {}] as const, // 应被 isRustToolchainStatus 拒绝的非布尔 wasmTargetAvailable 负例
  SAMPLE_RUSTC_PATH: "/Users/dev/.cargo/bin/rustc", // 工具链探测状态测试用 rustc 路径样本
  SAMPLE_RUSTC_VERSION: "rustc 1.90.0", // 工具链探测状态测试用 rustc 版本横幅样本
  SAMPLE_INSTALL_HINT: "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh", // 工具链探测状态测试用安装指引样本
} as const;

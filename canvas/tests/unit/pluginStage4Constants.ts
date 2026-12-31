// 定义 Stage 4 前端跨端校验器单元测试使用的 19 错误码、v2 摘要与四条新 RPC 常量。

/** Stage 4 跨端入站校验单元测试统一夹具与断言常量集合。 */
export const PLUGIN_STAGE4_VALIDATOR_CONSTANTS = {
  EXPECTED_ERROR_CODE_COUNT: 19, // Stage 4 升级后跨端共享机器可读错误码总数
  EXPECTED_RPC_METHOD_COUNT: 26, // Stage 4 升级后 Web 到 Native RPC 方法总数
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
    "INTERNAL_ERROR",
  ] as const, // 跨端契约闭合的全部 19 个机器可读错误码枚举集合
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
} as const;

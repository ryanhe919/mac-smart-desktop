// 定义 Rust 插件前端入站边界校验单元测试使用的正负例与协议夹具常量。

/** Rust 插件前端校验单元测试统一夹具与断言常量集合。 */
export const PLUGIN_VALIDATOR_TEST_CONSTANTS = {
  VALID_PLUGIN_ID: "gpu-thermal", // 合法小写连字符 Rust 插件标识符
  VALID_TOPIC: "plugin.gpu-thermal.cpu-temp", // 合法含连字符的 Rust 插件信号主题
  SECOND_VALID_TOPIC: "plugin.gpu-thermal.power_w", // 合法含下划线的第二插件信号主题
  VALID_HASH: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", // 合法 64 位小写 SHA-256 哈希
  INVALID_HASH_UPPER: "0123456789ABCDEF0123456789abcdef0123456789abcdef0123456789abcdef", // 含大写字母的非法哈希负例
  VALID_TS_MS: 1_798_516_980_000, // 合法事件与插件摘要毫秒时间戳
  VALID_INTERVAL_MS: 2_000, // 合法插件名义采样间隔毫秒数
  TOO_SMALL_INTERVAL_MS: 100, // 低于 500ms 下限的非法采样间隔负例
  TOO_LARGE_INTERVAL_MS: 4_000_000, // 超过 3600000ms 上限的非法采样间隔负例
  RUSTC_PATH: "/Users/dev/.cargo/bin/rustc", // 模拟探测到的 rustc 绝对路径
  RUSTC_VERSION: "rustc 1.84.0", // 模拟探测到的 rustc 版本横幅
  CARGO_PATH: "/Users/dev/.cargo/bin/cargo", // 模拟探测到的 cargo 绝对路径
  CARGO_VERSION: "cargo 1.84.0", // 模拟探测到的 cargo 版本横幅
  INSTALL_HINT: "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh", // 缺失工具链标准安装指引
  PLUGIN_NAME: "GPU Thermal", // 插件测试展示名称
  PLUGIN_DESC: "Reads Apple Silicon thermal metrics.", // 插件测试简介文案
  PLUGIN_VERSION: "1.0.0", // 插件测试语义版本号
  SOURCE_PREVIEW: 'fn main() { println!("ok"); }', // 插件测试源码预览片段
  TEMP_C_VALUE: 51.2, // 插件信号帧示例温度数值
  OVERLONG_ERROR_LENGTH: 501, // 超过 500 字符上限的非法错误摘要长度
  TOO_MANY_FS_PATHS: 17, // 超过 16 条路径上限的非法文件系统权限数组长度
  INVALID_PLUGIN_IDS: ["", "a", "1bad", "GpuThermal", "../escape", "bad.id"] as const, // 应被 isPluginId 拒绝的负例列表
  INVALID_TOPICS: [
    "system.gpu-thermal.metrics",
    "plugin.a.b",
    "plugin.GpuThermal.metrics",
    "plugin.gpu-thermal.Metrics",
    "plugin.gpu-thermal",
  ] as const, // 应被 isPluginSignalTopic 拒绝的负例列表
  VALID_TOOLCHAIN_SOURCES: ["bundled", "managed", "custom", "system", "none"] as const, // 合法本机 Rust 工具链来源层级全部 5 个枚举值
  INVALID_TOOLCHAIN_SOURCES: ["unknown", "BUNDLED", "", "local", null, 42] as const, // 应被 isRustToolchainStatus 拒绝的非法 source 值列表
  VALID_TOOLCHAIN_DIAGNOSTIC: "检测到系统 rustc，但缺少 Xcode 命令行链接器（clang/SDK）", // 合法工具链缺失诊断提示样例
  MAX_TOOLCHAIN_DIAGNOSTIC_LENGTH: 500, // 工具链诊断说明允许的最大字符边界长度
  OVERLONG_TOOLCHAIN_DIAGNOSTIC_LENGTH: 501, // 超过 500 字符上限的非法工具链诊断说明长度
  INVALID_TOOLCHAIN_DIAGNOSTICS: [123, true, {}, []] as const, // 应被 isRustToolchainStatus 拒绝的非字符串非空 diagnostic 类型负例
} as const;

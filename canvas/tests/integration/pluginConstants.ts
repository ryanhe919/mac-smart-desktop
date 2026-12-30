// 定义 Rust 插件前端集成测试使用的沙箱订阅、门禁四态与工具链缺失指引常量。

/** Rust 插件前端集成测试统一夹具与断言常量集合。 */
export const RUST_PLUGIN_FLOW_TEST_CONSTANTS = {
  PLUGIN_ID: "gpu-thermal", // 测试主 Rust 插件标识
  DECLARED_TOPIC: "plugin.gpu-thermal.cpu-temp", // 组件声明允许订阅的插件信号主题
  UNDECLARED_TOPIC: "plugin.gpu-thermal.secret", // 未声明应被拒绝并返回 CAPABILITY_DENIED 的插件信号主题
  WIDGET_ID: "w-rust-gpu-01", // 绑定 Rust 插件的沙箱小组件标识
  WIDGET_TITLE: "GPU 温度雷达", // 绑定 Rust 插件的沙箱小组件标题
  PLUGIN_NAME: "GPU 温度监控", // 插件摘要展示名称
  PLUGIN_DESC: "实时采集本机芯片温度与功耗", // 插件摘要简介文本
  PLUGIN_VERSION: "1.0.0", // 插件语义版本号
  PLUGIN_HASH: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", // 测试 64 位 SHA-256 哈希
  SOURCE_PREVIEW: 'fn main() {\n    println!("gpu-thermal-live");\n}', // 待授权卡片展开后可见的 Rust 源码片段
  COMPILE_ERROR_TEXT: "error[E0425]: cannot find value `temp` in ~/src/main.rs", // 编译失败态脱敏错误文本
  RUNTIME_ERROR_TEXT: "plugin exited unexpectedly after 3 retries (exit=1)", // 运行异常态脱敏错误文本
  INITIAL_TEMP_C: 49.5, // 插件初始信号帧温度数值
  UPDATED_TEMP_C: 56.8, // 插件增量更新信号帧温度数值
  VALID_TS_MS: 1_798_516_990_000, // 初始信号帧与插件时间戳
  UPDATED_TS_MS: 1_798_516_995_000, // 增量信号帧更新时间戳
  INTERVAL_MS: 2_000, // 插件名义采样间隔毫秒数
  SANDBOX_HTML: "<div>gpu-sandbox</div>", // 沙箱宿主测试 HTML 片段
  TOKEN_EXTRACT_REGEX: /var TOKEN="([^"]+)"/, // 从沙箱 srcdoc 提取不可预测信道令牌的正则
  RUSTUP_KEYWORD: "rustup", // 工具链缺失错误指引中必须包含的 rustup 关键词
  TOOLCHAIN_MISSING_PROMPT: "帮我做一个 Rust CPU 监控小组件", // 触发工具链缺失报错的输入需求
  TOOLCHAIN_RAW_ERROR: "Local Rust compiler not found", // 不含 rustup 关键词用于验证前端自动补全指引的原始错误文案
} as const;

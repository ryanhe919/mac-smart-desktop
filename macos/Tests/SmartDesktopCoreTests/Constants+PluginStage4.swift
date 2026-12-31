// 扩展 CoreTestConstants 定义 Stage 4 双向插件参数校验、错误码与 v2 摘要扩展测试常量。
import Foundation

/// 扩展核心测试常量以收口 Stage 4 双向插件字段校验、指令白名单与 v2 摘要测试夹具。
extension CoreTestConstants {
    static let stage4CmdPrimary: String = "refresh_now" // Stage 4 首条合法双向插件指令名
    static let stage4CmdSecondary: String = "set_threshold" // Stage 4 第二条合法双向插件指令名
    static let stage4CmdInvalidUpper: String = "RefreshNow" // 含大写字符的非法插件指令名负例
    static let stage4CmdInvalidLong: String = "a" + String(repeating: "b", count: 32) // 超过 32 字符上限的非法指令名负例
    static let stage4FieldStrKey: String = "host" // 字符串类型字段规格键名
    static let stage4FieldIntKey: String = "port" // 整数类型字段规格键名
    static let stage4FieldNumKey: String = "ratio" // 浮点数值类型字段规格键名
    static let stage4FieldBoolKey: String = "enabled" // 布尔类型字段规格键名
    static let stage4FieldEnumKey: String = "mode" // 枚举类型字段规格键名
    static let stage4FieldPathKey: String = "socketPath" // 路径类型字段规格键名
    static let stage4IntMin: Double = 1024 // 整数端口字段允许的最小值
    static let stage4IntMax: Double = 65_535 // 整数端口字段允许的最大值
    static let stage4NumMin: Double = 0.0 // 浮点比例字段允许的最小值
    static let stage4NumMax: Double = 1.0 // 浮点比例字段允许的最大值
    static let stage4EnumOptions: [String] = ["fast", "balanced", "deep"] // 枚举字段允许的选项白名单
    static let stage4SamplePortValid: Int64 = 8_080 // 合法端口整数样本
    static let stage4SamplePortTooLow: Int64 = 80 // 低于最小值的非法端口整数负例
    static let stage4SamplePortTooHigh: Int64 = 70_000 // 高于最大值的非法端口整数负例
    static let stage4SampleRatioValid: Double = 0.75 // 合法浮点比例样本
    static let stage4SampleRatioTooHigh: Double = 1.5 // 超过最大值的非法浮点比例负例
    static let stage4SamplePathValid: String = "/tmp/sd-plugin.sock" // 合法非空路径样本
    static let stage4ProtocolVersionV2: Int = 2 // Stage 4 双向插件协议版本号
    static let stage4SnapshotCount: Int = 3 // Stage 4 插件摘要回滚快照计数样本
    static let stage4CommandTimeoutMs: Int = 5_000 // Stage 4 插件指令超时毫秒样本
    static let stage4ErrorSampleMsg: String = "stage4 plugin error diagnostic" // Stage 4 错误码映射统一诊断文案
    static let wasmResolverReadDirPath: String = "~/Documents/Notes" // 仅声明只读目录用于验证允许走 WASM 沙箱的路径样本
    static let wasmExecutionEngineKey: String = "executionEngine" // RustPluginSummary 编码输出中的执行引擎 JSON 键名
    static let wasmTargetAvailableKey: String = "wasmTargetAvailable" // RustToolchainStatus 编码输出中的 WASM 目标可用性 JSON 键名
    static let wasmSampleRustcPath: String = "/Users/dev/.cargo/bin/rustc" // 工具链状态编解码测试用 rustc 路径样本
    static let wasmSampleRustcVersion: String = "rustc 1.90.0" // 工具链状态编解码测试用 rustc 版本横幅样本
}

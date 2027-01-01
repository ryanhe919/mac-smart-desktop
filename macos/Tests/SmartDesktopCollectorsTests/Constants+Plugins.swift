// 扩展 CollectorsTestConstants 定义 Rust 工具链探测、编译与插件宿主边界测试常量。
import Foundation

/// 扩展采集器测试常量以收口 Rust 工具链、编译器与插件宿主安全边界测试夹具。
extension CollectorsTestConstants {
    static let pluginTempPrefix: String = "smartdesktop-rust-plugin-test-" // Rust 插件临时根目录前缀
    static let pluginCLTTempPrefix: String = "smartdesktop-mock-clt-" // 模拟 Xcode 命令行工具临时开发者目录前缀
    static let pluginMockShellScript: String = "#!/bin/sh\nexit 0\n" // 测试桩可执行脚本最小内容
    static let pluginExecutableMode: Int = 0o755 // 模拟可执行二进制使用的 POSIX 权限位
    static let pluginNonExecutableMode: Int = 0o644 // 模拟缺失执行权限文件使用的 POSIX 权限位
    static let pluginFakeHomeDir: String = "/Users/qa-tester" // 工具链探测与错误脱敏使用的固定虚拟主目录
    static let pluginCustomPathDir: String = "/custom/rust/bin" // 模拟 PATH 中高优先级自定义工具链目录
    static let pluginRustcVersionBanner: String = "rustc 1.84.0 (9fc6b4312 2025-01-07)" // 模拟 rustc --version 输出横幅
    static let pluginCargoVersionBanner: String = "cargo 1.84.0 (66221abde 2024-11-19)" // 模拟 cargo --version 输出横幅
    static let pluginClockSeconds: TimeInterval = 1_798_516_960.0 // 插件测试注入时钟秒级时间戳
    static let pluginClockMs: Int64 = 1_798_516_960_000 // 插件测试注入时钟毫秒时间戳
    static let pluginId: String = "gpu-thermal" // 测试主 Rust 插件唯一标识
    static let pluginCargoId: String = "disk-watch" // 测试本地 Cargo 插件唯一标识
    static let pluginOtherId: String = "other-plugin" // 用于构造跨插件伪造主题负例的插件标识
    static let pluginTopic: String = "plugin.gpu-thermal.metrics" // 测试主插件声明的合法信号主题
    static let pluginCargoTopic: String = "plugin.disk-watch.usage" // 测试本地 Cargo 插件声明的合法信号主题
    static let pluginUndeclaredTopic: String = "plugin.gpu-thermal.hidden" // 归属同插件但未在清单声明的主题负例
    static let pluginForgedTopic: String = "plugin.other-plugin.metrics" // 跨插件伪造主题负例
    static let pluginName: String = "GPU Thermal" // 测试主插件展示名称
    static let pluginDesc: String = "Monitors GPU temperature." // 测试主插件简介文本
    static let pluginIntervalMs: Int = 2_000 // 测试主插件名义采样间隔毫秒数
    static let pluginSourceBody: String = "fn main() { println!(\"ok\"); }\n" // 测试主插件单文件示例源码
    static let pluginTamperedSourceBody: String = "fn main() { println!(\"tampered\"); }\n" // 模拟磁盘篡改后的插件源码
    static let pluginCargoTomlBody: String = "[package]\nname = \"disk-watch\"\nversion = \"0.1.0\"\nedition = \"2021\"\n" // 本地 Cargo 插件示例清单
    static let pluginOversizedBytes: Int = 66_000 // 超过 64KB 单行上限用于触发截断丢弃的字节长度
    static let pluginLongErrorRepeatCount: Int = 700 // 超过 500 字符上限用于验证编译器 stderr 截断的重复次数
    static let pluginBurstLineCount: Int = 12 // 用于验证令牌桶限流拦截连续高频刷屏的突发输出条数
    static let pluginPollStepNanos: UInt64 = 20_000_000 // 异步等待插件信号帧到达的轮询步长纳秒数
    static let pluginPollMaxSteps: Int = 80 // 异步等待插件信号帧到达的最大轮询次数
    static let pluginScriptWaitNanos: UInt64 = 250_000_000 // 突发脚本输出结束后等待管道消费完成的稳定时长
    static let pluginInvalidTraversalId: String = "../escape" // 含路径穿越字符的非法插件标识负例
    static let pluginInvalidUppercaseId: String = "GpuThermal" // 含大写字母的非法插件标识负例
    static let pluginCorruptedManifestJSON: String = "{not-valid-manifest-json" // 模拟磁盘损坏的 manifest.json 样本
    static let pluginWhitespaceOnlySource: String = "   \n\t  \n" // 模拟仅含空白字符的无效 src/main.rs 样本
    static let pluginRecompileSourceV2: String = "fn main() { println!(\"v2-pending\"); }\n" // 原地重编待批准版本示例源码
    static let pluginRecompileSourceV3: String = "fn main() { println!(\"v3-auto-restart\"); }\n" // 原地重编自动重启版本示例源码
    static let pluginPidFilePrefix: String = "pid-gen-" // 模拟插件记录运行期子进程 PID 的文件名前缀
    static let pluginRecompileSignalV1: String = #"{"topic":"plugin.gpu-thermal.metrics","data":{"ver":1},"ts":1798516960000}"# // 原地重编初版模拟插件输出的 NDJSON 信号帧
    static let pluginRecompileSignalV2: String = #"{"topic":"plugin.gpu-thermal.metrics","data":{"ver":2},"ts":1798516960000}"# // 原地重编第二版模拟插件输出的 NDJSON 信号帧
    static let pluginRecompileSignalV3: String = #"{"topic":"plugin.gpu-thermal.metrics","data":{"ver":3},"ts":1798516960000}"# // 原地重编第三版自动重启输出的 NDJSON 信号帧
    static let pluginRecompileSleepSeconds: Int = 30 // 模拟长驻插件子进程休眠保活秒数
}

// 定义插件宿主、进程运行器、v2 协议、Wasm 运行器与工具链覆盖率深化测试常量集合。
import Foundation

/// 覆盖率深化测试模块共用的插件与工具链测试常量定义。
enum CoveragePluginTestConstants {
    static let missingPluginId: String = "missing-plugin-id" // 验证插件不存在时抛出 pluginNotFound 的测试标识
    static let singlePluginId: String = "cov-single-plugin" // 单文件扫描编译覆盖测试插件标识
    static let singleTopic: String = "plugin.cov-single-plugin.metrics" // 单文件测试插件信号主题
    static let failSinglePluginId: String = "cov-fail-single" // 验证单文件编译失败落盘 compileError 的插件标识
    static let failSingleTopic: String = "plugin.cov-fail-single.metrics" // 失败单文件测试插件主题
    static let cargoPluginId: String = "cov-cargo-plugin" // 延迟编译 Cargo 插件测试标识
    static let cargoTopic: String = "plugin.cov-cargo-plugin.metrics" // 延迟编译 Cargo 插件信号主题
    static let cmdPluginId: String = "cov-cmd-plugin" // 双向指令与热配置覆盖测试插件标识
    static let cmdTopic: String = "plugin.cov-cmd-plugin.state" // 双向指令测试插件信号主题
    static let snapPluginId: String = "cov-snap-plugin" // 快照回滚异常边界测试插件标识
    static let snapTopic: String = "plugin.cov-snap-plugin.state" // 快照回滚测试插件信号主题
    static let orphanDiskPluginId: String = "cov-orphan-disk" // 仅磁盘目录存在的待移除插件标识
    static let invalidDirName: String = "INVALID_PLUGIN_ID" // 非法插件目录名验证扫描忽略逻辑
    static let mismatchDirName: String = "cov-mismatch-dir" // 与 manifest.id 不一致的目录名
    static let sampleRustSourceV1: String = "fn main() { println!(\"v1\"); }\n" // 示例插件源码首版内容
    static let sampleRustSourceV2: String = "fn main() { println!(\"v2\"); }\n" // 示例插件源码篡改或升级版内容
    static let sampleCargoToml: String = "[package]\nname = \"cov_cargo\"\nversion = \"0.1.0\"\nedition = \"2021\"\n" // 示例 Cargo 清单内容
    static let sampleValidCommand: String = "ping_cmd" // 声明在 manifest 中的合法指令名
    static let sampleUndeclaredCommand: String = "undeclared_cmd" // 未声明在 manifest 中的非法指令名
    static let sampleRequiredParamKey: String = "target" // 指令声明必填参数键名
    static let sampleConfigKey: String = "mode" // 配置 schema 声明必填字段键名
    static let sampleConfigValueA: String = "fast" // 配置字段测试值 A
    static let sampleConfigValueB: String = "deep" // 配置字段测试值 B
    static let invalidLowIntervalMs: Int = 50 // 低于允许下限的非法采样间隔毫秒数
    static let invalidHighIntervalMs: Int = 99_999_999 // 高于允许上限的非法采样间隔毫秒数
    static let validOverrideIntervalMs: Int = 2500 // 合法的采样间隔覆盖值毫秒数
    static let defaultIntervalMs: Int = 5000 // 默认测试插件采样间隔毫秒数
    static let clockBaseSeconds: TimeInterval = 1_798_700_000.0 // 插件宿主测试时钟基准秒数
    static let clockBaseMs: Int64 = 1_798_700_000_000 // 插件宿主测试时钟基准毫秒数
    static let fakeHomeDir: String = "/Users/qa-plugin-home" // 插件日志脱敏测试虚拟家目录
    static let compileErrorMessage: String = "mock rustc compile failure" // 模拟编译器抛出的编译失败文案
    static let missingSnapshotId: String = "snap-does-not-exist" // 验证指定快照缺失时报错的标识
    static let waitStepNs: UInt64 = 20_000_000 // 异步状态等待单步纳秒间隔
    static let waitMaxSteps: Int = 100 // 异步状态等待最大步数
    static let sleepScript: String = "#!/bin/sh\nsleep 10\n" // 保持驻留用于宿主状态机测试的占位脚本
    static let v2ReadyAndEchoScript: String = """
    #!/bin/sh
    printf '{"v":2,"type":"ready","protocolVersion":2,"capabilities":["commands","config","kv","logs"]}\n'
    while IFS= read -r line; do
      case "$line" in
        *'"type":"command"'*)
          id=$(printf '%s' "$line" | sed -n 's/.*"reqId":"\\([^"]*\\)".*/\\1/p')
          printf '{"v":2,"type":"response","reqId":"%s","ok":true,"data":{"echo":"ok"}}\n' "$id"
          ;;
        *'"type":"shutdown"'*)
          exit 0
          ;;
      esac
    done
    """ // 支持 v2 ready 握手、指令回显与优雅退出的轻量测试脚本
    static let v2ErrorResponseScript: String = """
    #!/bin/sh
    printf '{"v":2,"type":"ready","protocolVersion":2,"capabilities":["commands"]}\n'
    while IFS= read -r line; do
      case "$line" in
        *'"type":"command"'*)
          id=$(printf '%s' "$line" | sed -n 's/.*"reqId":"\\([^"]*\\)".*/\\1/p')
          printf '{"v":2,"type":"response","reqId":"%s","ok":false,"error":{"code":"E_REJECT","message":"plugin rejected command"}}\n' "$id"
          ;;
        *'"type":"shutdown"'*)
          exit 0
          ;;
      esac
    done
    """ // 返回 ok=false 错误响应帧的轻量 v2 测试脚本
    static let v2CrashOnCommandScript: String = """
    #!/bin/sh
    printf '{"v":2,"type":"ready","protocolVersion":2,"capabilities":["commands"]}\n'
    while IFS= read -r line; do
      case "$line" in
        *'"type":"command"'*)
          echo "fatal crash stderr" >&2
          exit 42
          ;;
      esac
    done
    """ // 收到指令后打印 stderr 并立即异常退出的测试脚本
    static let v2HangOnCommandScript: String = """
    #!/bin/sh
    printf '{"v":2,"type":"ready","protocolVersion":2,"capabilities":["commands"]}\n'
    while IFS= read -r line; do
      case "$line" in
        *'"type":"shutdown"'*)
          exit 0
          ;;
      esac
    done
    """ // 握手后吞掉指令帧不回复以触发命令超时的测试脚本
    static let v2NoReadySignalScript: String = """
    #!/bin/sh
    printf '{"topic":"plugin.cov-single-plugin.metrics","data":{"v":1},"ts":1798700000000}\n'
    printf '{"v":2,"type":"pong","seq":1,"ts":1798700000000}\n'
    printf '{"v":2,"type":"kv.set","key":"k1","value":"v1"}\n'
    printf '{"v":2,"type":"kv.delete","key":"k1"}\n'
    printf '{"v":2,"type":"log","level":"info","message":"hello from /Users/qa-plugin-home/work","ts":1798700000000}\n'
    sleep 5
    """ // 发送 v1 信号与多种 v2 帧的轻量脚本
    static let installerTempPrefix: String = "sd-cov-installer-" // 工具链安装器异常覆盖测试临时目录前缀
    static let wasmRunnerTempPrefix: String = "sd-cov-wasm-" // Wasm 运行器异常覆盖测试临时目录前缀
    static let wasmTopic: String = "plugin.cov-wasm.metrics" // Wasm 覆盖测试信号主题
    static let wasmPluginId: String = "cov-wasm" // Wasm 覆盖测试插件标识
}

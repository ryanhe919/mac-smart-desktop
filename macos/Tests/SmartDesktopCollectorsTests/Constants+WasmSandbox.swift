// 扩展 CollectorsTestConstants 收口 WASM 沙箱安全边界与真实 wasm32-wasip1 端到端测试常量。
import Foundation

/// 扩展采集器测试常量以收口 WASM 字节码夹具、资源配额边界与实编沙箱插件源码。
extension CollectorsTestConstants {
    static let wasmFuelTightBudget: UInt64 = 10_000 // 用于确定性触发 Out-of-Fuel Trap 的小步数预算
    static let wasmFuelHighBudget: UInt64 = 1_000_000_000 // 用于隔离测试 Epoch 定时中断的高 Fuel 预算
    static let wasmEpochShortTimeoutSeconds: TimeInterval = 0.1 // 触发 Epoch 中断测试使用的短超时秒数
    static let wasmEpochMaxElapsedSeconds: TimeInterval = 2.0 // Epoch 中断必须在此时长内确定性返回的上限秒数
    static let wasmCustomMemoryLimitBytes: Int = 131_072 // 自定义线性内存硬上限测试值（2 页 = 128 KB）
    static let wasmCustomTableLimit: Int = 32 // 自定义表元素上限测试值
    static let wasmPageSizeBytes: Int = 65_536 // WebAssembly 标准单页线性内存字节大小（64 KB）
    static let wasmGrowOnePage: UInt32 = 1 // 合法单页内存增长请求页数
    static let wasmGrowExceedCustomPages: UInt32 = 2 // 突破 2 页自定义上限的内存增长请求页数
    static let wasmGrowExceed32MBPages: UInt32 = 512 // 从 1 页起增长以突破 32MB 硬上限的请求页数
    static let wasmGrowDeniedSentinel: UInt32 = .max // WebAssembly memory.grow 被拒绝时返回的 i32(-1) 无符号位模式
    static let wasmWasiEnosysCode: UInt32 = 52 // WASI 禁用的 sock_accept 桩函数返回的 ENOSYS 错误码
    static let wasmBaseCapabilityCount: Int = 6 // 无只读目录时 WASI 最小白名单能力集合数量（不含 sockets 与 fileSystem）
    static let wasmWithFSCapabilityCount: Int = 7 // 存在合法只读目录时附加 fileSystem 后的 WASI 能力集合数量
    static let wasmExportSpinName: String = "spin" // 死循环测试模块导出的函数名
    static let wasmExportNoopName: String = "noop" // 超限初始内存测试模块导出的空函数名
    static let wasmExportGrowName: String = "grow" // 动态内存增长测试模块导出的函数名
    static let wasmExportTrySocketName: String = "try_socket" // WASI sock_accept 调用测试模块导出的函数名
    static let wasmTempPreopenPrefix: String = "sd-wasm-preopen-" // 临时合法 WASI 只读预打开目录名称前缀
    static let wasmInvalidTraversalPath: String = "/tmp/../etc" // 含路径穿越应被 WASI 白名单拒绝的负例路径
    static let wasmDeniedEtcPath: String = "/etc" // 受保护系统目录 /etc 负例路径
    static let wasmDeniedSystemPath: String = "/System" // 受保护系统目录 /System 负例路径
    static let wasmDeniedSystemSubPath: String = "/System/Library" // 受保护系统子目录 /System/Library 负例路径

    static let wasmInfiniteLoopModuleBytes: [UInt8] = [
        0x00, 0x61, 0x73, 0x6D, 0x01, 0x00, 0x00, 0x00,
        0x01, 0x04, 0x01, 0x60, 0x00, 0x00,
        0x03, 0x02, 0x01, 0x00,
        0x07, 0x08, 0x01, 0x04, 0x73, 0x70, 0x69, 0x6E, 0x00, 0x00,
        0x0A, 0x09, 0x01, 0x07, 0x00, 0x03, 0x40, 0x0C, 0x00, 0x0B, 0x0B,
    ] // 导出无限循环函数 spin() 的极小合法 WebAssembly 模块字节码

    static let wasmOversizedInitialMemoryBytes: [UInt8] = [
        0x00, 0x61, 0x73, 0x6D, 0x01, 0x00, 0x00, 0x00,
        0x01, 0x04, 0x01, 0x60, 0x00, 0x00,
        0x03, 0x02, 0x01, 0x00,
        0x05, 0x04, 0x01, 0x00, 0x81, 0x04,
        0x07, 0x11, 0x02,
        0x06, 0x6D, 0x65, 0x6D, 0x6F, 0x72, 0x79, 0x02, 0x00,
        0x04, 0x6E, 0x6F, 0x6F, 0x70, 0x00, 0x00,
        0x0A, 0x04, 0x01, 0x02, 0x00, 0x0B,
    ] // 声明 513 页（> 32MB）初始线性内存的极小合法 WebAssembly 模块字节码

    static let wasmMemoryGrowModuleBytes: [UInt8] = [
        0x00, 0x61, 0x73, 0x6D, 0x01, 0x00, 0x00, 0x00,
        0x01, 0x06, 0x01, 0x60, 0x01, 0x7F, 0x01, 0x7F,
        0x03, 0x02, 0x01, 0x00,
        0x05, 0x03, 0x01, 0x00, 0x01,
        0x07, 0x11, 0x02,
        0x06, 0x6D, 0x65, 0x6D, 0x6F, 0x72, 0x79, 0x02, 0x00,
        0x04, 0x67, 0x72, 0x6F, 0x77, 0x00, 0x00,
        0x0A, 0x08, 0x01, 0x06, 0x00, 0x20, 0x00, 0x40, 0x00, 0x0B,
    ] // 声明 1 页初始内存并导出 memory.grow 包装函数 grow(delta) 的极小合法字节码

    static let wasmSockAcceptModuleBytes: [UInt8] = [
        0x00, 0x61, 0x73, 0x6D, 0x01, 0x00, 0x00, 0x00,
        0x01, 0x0C, 0x02,
        0x60, 0x03, 0x7F, 0x7F, 0x7F, 0x01, 0x7F,
        0x60, 0x00, 0x01, 0x7F,
        0x02, 0x26, 0x01,
        0x16, 0x77, 0x61, 0x73, 0x69, 0x5F, 0x73, 0x6E, 0x61, 0x70, 0x73, 0x68,
        0x6F, 0x74, 0x5F, 0x70, 0x72, 0x65, 0x76, 0x69, 0x65, 0x77, 0x31,
        0x0B, 0x73, 0x6F, 0x63, 0x6B, 0x5F, 0x61, 0x63, 0x63, 0x65, 0x70, 0x74,
        0x00, 0x00,
        0x03, 0x02, 0x01, 0x01,
        0x05, 0x03, 0x01, 0x00, 0x01,
        0x07, 0x17, 0x02,
        0x06, 0x6D, 0x65, 0x6D, 0x6F, 0x72, 0x79, 0x02, 0x00,
        0x0A, 0x74, 0x72, 0x79, 0x5F, 0x73, 0x6F, 0x63, 0x6B, 0x65, 0x74, 0x00, 0x01,
        0x0A, 0x0C, 0x01, 0x0A, 0x00,
        0x41, 0x03, 0x41, 0x00, 0x41, 0x00, 0x10, 0x00, 0x0B,
    ] // 导入并调用 wasi_snapshot_preview1.sock_accept 返回错误码的极小合法字节码

    static let wasmE2EPluginId: String = "wasm-e2e-demo" // WASM 端到端实编测试插件标识
    static let wasmE2ETopic: String = "plugin.wasm-e2e-demo.metrics" // WASM 端到端实编测试插件信号主题
    static let wasmE2EInitialIntervalMs: Int = 500 // WASM 端到端测试插件周期采样间隔（500ms 加速首帧+周期 tick 验证）
    static let wasmE2EUpdatedIntervalMs: Int = 700 // 热更新测试使用的目标采样间隔毫秒数
    static let wasmE2EHotTag: String = "wasm-hot-tag" // 热更新 config.updated 推送的新配置标签值
    static let wasmE2EKVKey: String = "counter" // 宿主代管 KV 写入与持久化断言使用的键名
    static let wasmE2EKVValue: Int64 = 42 // 宿主代管 KV 写入与持久化断言使用的整数值
    static let wasmE2EVersionV1: String = "v1" // 回滚前首版 WASM 插件版本标识字符串
    static let wasmE2EVersionV2: String = "v2" // 升级编译后的新版 WASM 插件版本标识字符串
    static let wasmE2ESignalWaitMaxSteps: Int = 60 // 等待首帧与周期 tick 信号到达的最大轮询步数
    static let wasmE2ESignalPollNanos: UInt64 = 50_000_000 // 等待信号或 KV 落盘的轮询间隔纳秒数（50ms）
    static let wasmE2EKVFlushWaitNanos: UInt64 = 750_000_000 // 等待宿主防抖 500ms KV 原子落盘的安全等待纳秒数
    static let wasmE2EExpectedMinTicks: Int = 2 // 首帧加至少一次周期 tick 的最小信号帧断言数量
    static let wasmE2ESubprocessDeniedFragment: String = "WASM sandbox" // WASM 下调用 run_cmd_readonly 预期报错片段
    static let wasmE2ELogMarker: String = "wasm-e2e-log-marker" // 写入轮转日志并由 getPluginLogs 校验的特征文本
    static let wasmE2ECmdVersion: String = "version" // 查询当前运行 WASM 版本的双向命令名
    static let wasmE2ECmdEcho: String = "echo" // 回显参数与热配置状态的双向命令名
    static let wasmE2ECmdTrySubprocess: String = "try_subprocess" // 验证 run_cmd_readonly 在 WASM 下明确拒绝的命令名
    static let wasmE2ECmdWriteKV: String = "write_kv" // 触发宿主代管 KV 与结构化日志写入的命令名
    static let wasmE2ECmdReadKV: String = "read_kv" // 读取宿主同步 KV 状态的双向命令名

    /// 生成指定版本标签的纯 std sd_plugin_sdk 无高危权限 WASM 插件源码。
    static func wasmE2EPluginSource(versionTag: String) -> String {
        """
        use sd_plugin_sdk::{json, Context, JsonValue, LogLevel, Plugin, PluginError};

        struct WasmE2EPlugin {
            tag: String,
            changes: i64,
            ticks: i64,
        }

        impl Plugin for WasmE2EPlugin {
            fn init(ctx: &mut Context) -> Result<Self, PluginError> {
                let tag = ctx.config().get_str("tag").unwrap_or("initial").to_string();
                ctx.log(LogLevel::Info, "wasm-e2e-init-\(versionTag)");
                Ok(Self { tag, changes: 0, ticks: 0 })
            }

            fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
                self.ticks += 1;
                ctx.emit(
                    "plugin.wasm-e2e-demo.metrics",
                    json!({
                        "version": "\(versionTag)",
                        "tag": self.tag.as_str(),
                        "tick": self.ticks
                    })
                )
            }

            fn on_config_change(&mut self, cfg: &JsonValue, ctx: &mut Context) -> Result<(), PluginError> {
                if let Some(next_tag) = cfg.get_str("tag") {
                    self.tag = next_tag.to_string();
                }
                self.changes += 1;
                ctx.log(LogLevel::Info, "wasm-e2e-config-updated");
                Ok(())
            }

            fn on_command(&mut self, cmd: &str, params: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
                match cmd {
                    "version" => Ok(json!({ "version": "\(versionTag)" })),
                    "echo" => {
                        let msg = params.get_str("msg").unwrap_or("");
                        Ok(json!({
                            "echo": msg,
                            "tag": self.tag.as_str(),
                            "changes": self.changes,
                            "version": "\(versionTag)"
                        }))
                    }
                    "try_subprocess" => {
                        let out = ctx.run_cmd_readonly("/bin/echo", &["hi"])?;
                        Ok(json!({ "stdout": out }))
                    }
                    "write_kv" => {
                        let key = params.get_str("key").unwrap_or("counter");
                        let val = params.get_i64("value").unwrap_or(0);
                        ctx.kv_set(key, JsonValue::from(val))?;
                        ctx.log(LogLevel::Info, "wasm-e2e-log-marker");
                        Ok(json!({ "saved": true, "key": key, "value": val }))
                    }
                    "read_kv" => {
                        let key = params.get_str("key").unwrap_or("counter");
                        let val = ctx.kv_get(key).cloned().unwrap_or(JsonValue::Null);
                        Ok(json!({ "key": key, "value": val }))
                    }
                    _ => Err(PluginError::unknown_command(cmd)),
                }
            }
        }

        sd_plugin_sdk::run!(WasmE2EPlugin);
        """
    }
}

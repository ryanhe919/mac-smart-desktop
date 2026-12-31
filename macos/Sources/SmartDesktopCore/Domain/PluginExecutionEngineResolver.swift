// 定义插件执行引擎类型枚举与基于权限边界的 Native/WASM 双模纯领域路由解析器。
import Foundation

/// 标识驱动 Rust 插件运行的底层执行引擎：原生 Mach-O 子进程或进程内 WasmKit WASI 沙箱。
public enum PluginExecutionEngine: String, Codable, Sendable, CaseIterable, Equatable {
    case native
    case wasm
}

/// 依据插件权限边界、显式偏好与 wasm32-wasip1 目标可用性决定执行引擎的纯领域解析器。
public enum PluginExecutionEngineResolver {
    /// 结合显式引擎偏好、系统级权限需求与工具链 WASM 目标支持情况返回最终执行引擎。
    public static func resolve(
        permissions: PluginPermissions,
        preferred: PluginExecutionEngine? = nil,
        wasmTargetAvailable: Bool
    ) -> PluginExecutionEngine {
        if preferred == .native {
            return .native
        }
        if permissions.spawnSubprocess || permissions.networkLocalhost || permissions.readSystemMetrics {
            return .native
        }
        if wasmTargetAvailable {
            return .wasm
        }
        return .native
    }
}

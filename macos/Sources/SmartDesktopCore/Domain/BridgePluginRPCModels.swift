// 定义九条 Rust 插件管理与双向交互 RPC 方法的强类型请求参数与返回结果契约模型。
import Foundation

/// 封装 plugin.list 方法的返回插件摘要列表与本机 Rust 工具链状态。
public struct PluginListResult: Codable, Sendable, Equatable {
    public let plugins: [RustPluginSummary]
    public let rustToolchain: RustToolchainStatus

    /// 使用插件摘要列表与工具链状态初始化列表查询结果。
    public init(plugins: [RustPluginSummary], rustToolchain: RustToolchainStatus) {
        self.plugins = plugins
        self.rustToolchain = rustToolchain
    }
}

/// 封装 plugin.approve 方法的入参模型。
public struct PluginApproveParams: Codable, Sendable, Equatable {
    public let pluginId: String

    /// 使用目标插件标识初始化授权批准参数。
    public init(pluginId: String) {
        self.pluginId = pluginId
    }
}

/// 封装 plugin.approve 方法的返回插件摘要与权威桌面状态快照。
public struct PluginApproveResult: Codable, Sendable, Equatable {
    public let plugin: RustPluginSummary
    public let snapshot: StateSnapshot

    /// 使用批准后的插件摘要与最新全量快照初始化授权结果。
    public init(plugin: RustPluginSummary, snapshot: StateSnapshot) {
        self.plugin = plugin
        self.snapshot = snapshot
    }
}

/// 封装 plugin.setEnabled 方法的入参模型。
public struct PluginSetEnabledParams: Codable, Sendable, Equatable {
    public let pluginId: String
    public let enabled: Bool

    /// 使用目标插件标识与期望启停状态初始化开关参数。
    public init(pluginId: String, enabled: Bool) {
        self.pluginId = pluginId
        self.enabled = enabled
    }
}

/// 封装 plugin.setEnabled 方法的返回插件摘要与权威桌面状态快照。
public struct PluginSetEnabledResult: Codable, Sendable, Equatable {
    public let plugin: RustPluginSummary
    public let snapshot: StateSnapshot

    /// 使用更新后的插件摘要与最新全量快照初始化启停结果。
    public init(plugin: RustPluginSummary, snapshot: StateSnapshot) {
        self.plugin = plugin
        self.snapshot = snapshot
    }
}

/// 封装 plugin.remove 方法的入参模型。
public struct PluginRemoveParams: Codable, Sendable, Equatable {
    public let pluginId: String

    /// 使用待移除插件标识初始化删除参数。
    public init(pluginId: String) {
        self.pluginId = pluginId
    }
}

/// 封装 plugin.remove 方法的返回权威桌面状态快照。
public struct PluginRemoveResult: Codable, Sendable, Equatable {
    public let snapshot: StateSnapshot

    /// 使用删除插件并同步组件后的最新快照初始化移除结果。
    public init(snapshot: StateSnapshot) {
        self.snapshot = snapshot
    }
}

/// 封装 plugin.scanLocal 方法的返回插件列表、工具链状态与权威快照。
public struct PluginScanLocalResult: Codable, Sendable, Equatable {
    public let plugins: [RustPluginSummary]
    public let rustToolchain: RustToolchainStatus
    public let snapshot: StateSnapshot

    /// 使用扫描后的插件列表、工具链状态与权威快照初始化本地扫描结果。
    public init(
        plugins: [RustPluginSummary],
        rustToolchain: RustToolchainStatus,
        snapshot: StateSnapshot
    ) {
        self.plugins = plugins
        self.rustToolchain = rustToolchain
        self.snapshot = snapshot
    }
}

/// 封装 plugin.invokeCommand 方法的入参模型。
public struct PluginInvokeCommandParams: Codable, Sendable, Equatable {
    public let widgetId: String
    public let command: String
    public let params: JSONObject?
    public let timeoutMs: Int?

    /// 使用来源组件标识、指令名称、可选参数对象与可选超时毫秒数初始化双向指令调用参数。
    public init(
        widgetId: String,
        command: String,
        params: JSONObject? = nil,
        timeoutMs: Int? = nil
    ) {
        self.widgetId = widgetId
        self.command = command
        self.params = params
        self.timeoutMs = timeoutMs
    }
}

/// 封装 plugin.invokeCommand 方法的返回插件标识、指令名、结果载荷与耗时毫秒数。
public struct PluginInvokeCommandResult: Codable, Sendable, Equatable {
    public let pluginId: String
    public let command: String
    public let data: JSONObject
    public let durationMs: Int

    /// 使用执行插件标识、指令名、返回数据对象与毫秒级耗时初始化双向指令执行结果。
    public init(
        pluginId: String,
        command: String,
        data: JSONObject,
        durationMs: Int
    ) {
        self.pluginId = pluginId
        self.command = command
        self.data = data
        self.durationMs = durationMs
    }
}

/// 封装 plugin.updateConfig 方法的入参模型。
public struct PluginUpdateConfigParams: Codable, Sendable, Equatable {
    public let pluginId: String
    public let config: JSONObject
    public let intervalMs: Int?

    /// 使用目标插件标识、配置键值对象与可选采样间隔覆盖初始化热配置更新参数。
    public init(
        pluginId: String,
        config: JSONObject,
        intervalMs: Int? = nil
    ) {
        self.pluginId = pluginId
        self.config = config
        self.intervalMs = intervalMs
    }
}

/// 封装 plugin.updateConfig 方法的返回更新后插件摘要与权威桌面状态快照。
public struct PluginUpdateConfigResult: Codable, Sendable, Equatable {
    public let plugin: RustPluginSummary
    public let snapshot: StateSnapshot

    /// 使用配置更新后的插件摘要与最新权威状态快照初始化配置更新结果。
    public init(plugin: RustPluginSummary, snapshot: StateSnapshot) {
        self.plugin = plugin
        self.snapshot = snapshot
    }
}

/// 封装 plugin.getLogs 方法的入参模型。
public struct PluginGetLogsParams: Codable, Sendable, Equatable {
    public let pluginId: String
    public let limit: Int?

    /// 使用目标插件标识与可选返回日志最大条数初始化运行日志读取参数。
    public init(pluginId: String, limit: Int? = nil) {
        self.pluginId = pluginId
        self.limit = limit
    }
}

/// 封装 plugin.getLogs 方法的返回插件标识、脱敏日志行数组与截断标志。
public struct PluginGetLogsResult: Codable, Sendable, Equatable {
    public let pluginId: String
    public let lines: [String]
    public let truncated: Bool

    /// 使用目标插件标识、最新日志行列表与是否存在历史截断标记初始化日志查询结果。
    public init(pluginId: String, lines: [String], truncated: Bool) {
        self.pluginId = pluginId
        self.lines = lines
        self.truncated = truncated
    }
}

/// 封装 plugin.rollback 方法的入参模型。
public struct PluginRollbackParams: Codable, Sendable, Equatable {
    public let pluginId: String
    public let snapshotId: String?

    /// 使用目标插件标识与可选历史快照标识初始化零编译回滚参数。
    public init(pluginId: String, snapshotId: String? = nil) {
        self.pluginId = pluginId
        self.snapshotId = snapshotId
    }
}

/// 封装 plugin.rollback 方法的返回回滚后插件摘要与权威桌面状态快照。
public struct PluginRollbackResult: Codable, Sendable, Equatable {
    public let plugin: RustPluginSummary
    public let snapshot: StateSnapshot

    /// 使用回滚完成的插件摘要与最新权威状态快照初始化插件回滚结果。
    public init(plugin: RustPluginSummary, snapshot: StateSnapshot) {
        self.plugin = plugin
        self.snapshot = snapshot
    }
}

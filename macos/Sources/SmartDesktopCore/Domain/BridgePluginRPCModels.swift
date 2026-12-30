// 定义五条 Rust 插件管理 RPC 方法的强类型请求参数与返回结果契约模型。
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

// 定义五类内置模板配置与声明式 Schema 组件规格联合体。
import Foundation

/// 标识声明式 Schema 组件的模板类型名称。
public enum SchemaTemplateKind: String, Codable, Sendable, Equatable {
    case projectPods = "project_pods"
    case devPorts = "dev_ports"
    case contextBrief = "context_brief"
    case inboxDock = "inbox_dock"
    case quickNote = "quick_note"
    case blocks = "blocks"
}

/// 定义活跃项目舱模板的展示与动作配置。
public struct ProjectPodsConfig: Codable, Sendable, Equatable {
    public let maxItems: Int
    public let showGitDiff: Bool
    public let showPorts: Bool
    public let showITermBadge: Bool
    public let actions: [ActionType]

    /// 初始化活跃项目舱模板配置。
    public init(
        maxItems: Int,
        showGitDiff: Bool,
        showPorts: Bool,
        showITermBadge: Bool,
        actions: [ActionType]
    ) {
        self.maxItems = maxItems
        self.showGitDiff = showGitDiff
        self.showPorts = showPorts
        self.showITermBadge = showITermBadge
        self.actions = actions
    }
}

/// 定义本地服务端口雷达模板的展示与动作配置。
public struct DevPortsConfig: Codable, Sendable, Equatable {
    public let maxItems: Int
    public let showFramework: Bool
    public let showProjectLink: Bool
    public let actions: [ActionType]

    /// 初始化本地服务端口雷达模板配置。
    public init(maxItems: Int, showFramework: Bool, showProjectLink: Bool, actions: [ActionType]) {
        self.maxItems = maxItems
        self.showFramework = showFramework
        self.showProjectLink = showProjectLink
        self.actions = actions
    }
}

/// 定义上下文简报模板的展示配置。
public struct ContextBriefConfig: Codable, Sendable, Equatable {
    public let maxWorkstreams: Int
    public let showRefreshButton: Bool

    /// 初始化上下文简报模板配置。
    public init(maxWorkstreams: Int, showRefreshButton: Bool) {
        self.maxWorkstreams = maxWorkstreams
        self.showRefreshButton = showRefreshButton
    }
}

/// 定义临时收件浮岛模板的展示与动作配置。
public struct InboxDockConfig: Codable, Sendable, Equatable {
    public let maxItems: Int
    public let kinds: [InboxItemKind]
    public let showThumbnails: Bool
    public let actions: [ActionType]

    /// 初始化临时收件浮岛模板配置。
    public init(maxItems: Int, kinds: [InboxItemKind], showThumbnails: Bool, actions: [ActionType]) {
        self.maxItems = maxItems
        self.kinds = kinds
        self.showThumbnails = showThumbnails
        self.actions = actions
    }
}

/// 定义快速便签模板的输入与交互配置。
public struct QuickNoteConfig: Codable, Sendable, Equatable {
    public let placeholder: String
    public let monospace: Bool
    public let copyable: Bool

    /// 初始化快速便签模板配置。
    public init(placeholder: String, monospace: Bool, copyable: Bool) {
        self.placeholder = placeholder
        self.monospace = monospace
        self.copyable = copyable
    }
}

/// 表示声明式 Schema 组件的六种合法规格联合体。
public enum SchemaSpec: Codable, Sendable, Equatable {
    case projectPods(ProjectPodsConfig)
    case devPorts(DevPortsConfig)
    case contextBrief(ContextBriefConfig)
    case inboxDock(InboxDockConfig)
    case quickNote(QuickNoteConfig)
    case blocks(BlockNode)

    /// 从带版本号与模板判别键的 JSON 对象解码 Schema 规格。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int.self, forKey: .schemaVersion)
        guard version == CoreConstants.schemaVersionCurrent else {
            throw DecodingError.dataCorruptedError(
                forKey: .schemaVersion,
                in: container,
                debugDescription: "Unsupported schemaVersion"
            )
        }
        let template = try container.decode(SchemaTemplateKind.self, forKey: .template)
        switch template {
        case .projectPods:
            self = .projectPods(try container.decode(ProjectPodsConfig.self, forKey: .config))
        case .devPorts:
            self = .devPorts(try container.decode(DevPortsConfig.self, forKey: .config))
        case .contextBrief:
            self = .contextBrief(try container.decode(ContextBriefConfig.self, forKey: .config))
        case .inboxDock:
            self = .inboxDock(try container.decode(InboxDockConfig.self, forKey: .config))
        case .quickNote:
            self = .quickNote(try container.decode(QuickNoteConfig.self, forKey: .config))
        case .blocks:
            self = .blocks(try container.decode(BlockNode.self, forKey: .root))
        }
    }

    /// 将 Schema 规格编码为符合契约的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(CoreConstants.schemaVersionCurrent, forKey: .schemaVersion)
        switch self {
        case let .projectPods(config):
            try container.encode(SchemaTemplateKind.projectPods, forKey: .template)
            try container.encode(config, forKey: .config)
        case let .devPorts(config):
            try container.encode(SchemaTemplateKind.devPorts, forKey: .template)
            try container.encode(config, forKey: .config)
        case let .contextBrief(config):
            try container.encode(SchemaTemplateKind.contextBrief, forKey: .template)
            try container.encode(config, forKey: .config)
        case let .inboxDock(config):
            try container.encode(SchemaTemplateKind.inboxDock, forKey: .template)
            try container.encode(config, forKey: .config)
        case let .quickNote(config):
            try container.encode(SchemaTemplateKind.quickNote, forKey: .template)
            try container.encode(config, forKey: .config)
        case let .blocks(root):
            try container.encode(SchemaTemplateKind.blocks, forKey: .template)
            try container.encode(root, forKey: .root)
        }
    }

    /// 定义 Schema 规格编解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case template
        case config
        case root
    }
}

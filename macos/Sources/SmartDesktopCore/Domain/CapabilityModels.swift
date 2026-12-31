// 定义组件只读信号订阅主题、安全动作白名单与能力声明契约模型。
import Foundation

/// 标识组件可订阅的本地只读信号主题白名单。
public enum SignalTopic: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case projectsRecent = "projects.recent"
    case portsListening = "ports.listening"
    case contextBrief = "context.brief"
    case inboxRecent = "inbox.recent"
    case chromeRecent = "chrome.recent"
    case systemTime = "system.time"
}

/// 标识组件可调用的六类受控原生安全动作白名单。
public enum ActionType: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case openProjectEditor = "open_project_editor"
    case openInITerm2 = "open_in_iterm2"
    case openInChrome = "open_in_chrome"
    case revealInFinder = "reveal_in_finder"
    case quickLookFile = "quick_look_file"
    case copyText = "copy_text"
}

/// 标识临时收件浮岛支持的本地文件来源分类。
public enum InboxItemKind: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case download
    case screenshot
}

/// 声明单个小组件被授权的信号订阅、可选插件主题订阅、插件指令白名单、动作白名单与持久化存储能力。
public struct WidgetCapabilities: Codable, Sendable, Equatable {
    public let subscriptions: [SignalTopic]
    public let pluginSubscriptions: [String]?
    public let pluginCommands: [String]
    public let actions: [ActionType]
    public let storage: Bool

    /// 使用订阅列表、可选插件主题列表、可选插件指令白名单、动作白名单与存储权限初始化能力声明。
    public init(
        subscriptions: [SignalTopic],
        pluginSubscriptions: [String]? = nil,
        pluginCommands: [String] = [],
        actions: [ActionType],
        storage: Bool
    ) {
        self.subscriptions = subscriptions
        let normalized = pluginSubscriptions?.filter { !$0.isEmpty }
        self.pluginSubscriptions = (normalized?.isEmpty == false) ? normalized : nil
        self.pluginCommands = Self.normalizeValidCommands(pluginCommands)
        self.actions = actions
        self.storage = storage
    }

    /// 解码组件能力声明并向后兼容未包含 pluginSubscriptions 或 pluginCommands 的历史数据。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        subscriptions = try container.decode([SignalTopic].self, forKey: .subscriptions)
        let decodedPlugins = try container.decodeIfPresent([String].self, forKey: .pluginSubscriptions)
        let normalized = decodedPlugins?.filter { !$0.isEmpty }
        pluginSubscriptions = (normalized?.isEmpty == false) ? normalized : nil
        let decodedCommands = try container.decodeIfPresent([String].self, forKey: .pluginCommands) ?? []
        pluginCommands = try Self.validateAndDeduplicateCommands(decodedCommands, in: container)
        actions = try container.decode([ActionType].self, forKey: .actions)
        storage = try container.decode(Bool.self, forKey: .storage)
    }

    /// 编码组件能力声明并在可选插件订阅或插件指令为空时省略对应键以保持向后兼容。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(subscriptions, forKey: .subscriptions)
        if let pluginSubscriptions, !pluginSubscriptions.isEmpty {
            try container.encode(pluginSubscriptions, forKey: .pluginSubscriptions)
        }
        if !pluginCommands.isEmpty {
            try container.encode(pluginCommands, forKey: .pluginCommands)
        }
        try container.encode(actions, forKey: .actions)
        try container.encode(storage, forKey: .storage)
    }

    /// 过滤并按首次出现顺序去重合法的插件双向指令名称。
    private static func normalizeValidCommands(_ rawCommands: [String]) -> [String] {
        var seen: Set<String> = []
        return rawCommands.filter { command in
            PluginSignalTopicValidator.isValidPluginCommandName(command) && seen.insert(command).inserted
        }
    }

    /// 校验解码得到的全部插件双向指令名称合法并按序去重。
    private static func validateAndDeduplicateCommands(
        _ rawCommands: [String],
        in container: KeyedDecodingContainer<CodingKeys>
    ) throws -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for command in rawCommands {
            guard PluginSignalTopicValidator.isValidPluginCommandName(command) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .pluginCommands,
                    in: container,
                    debugDescription: "Invalid plugin command name '\(command)'"
                )
            }
            if seen.insert(command).inserted {
                result.append(command)
            }
        }
        return result
    }

    /// 定义组件能力声明编解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case subscriptions
        case pluginSubscriptions
        case pluginCommands
        case actions
        case storage
    }
}

/// 表示面向原生安全执行器的强类型白名单动作负载。
public enum SafeAction: Codable, Sendable, Equatable {
    case openProjectEditor(projectPath: String, editorId: String?)
    case openInITerm2(directoryPath: String)
    case openInChrome(url: String)
    case revealInFinder(filePath: String)
    case quickLookFile(filePath: String)
    case copyText(text: String)

    /// 返回当前安全动作对应的白名单动作类型。
    public var actionType: ActionType {
        switch self {
        case .openProjectEditor:
            .openProjectEditor
        case .openInITerm2:
            .openInITerm2
        case .openInChrome:
            .openInChrome
        case .revealInFinder:
            .revealInFinder
        case .quickLookFile:
            .quickLookFile
        case .copyText:
            .copyText
        }
    }

    /// 从带类型判别字段的 JSON 对象解码并校验非空字段的强类型安全动作。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let actionType = try container.decode(ActionType.self, forKey: .type)
        switch actionType {
        case .openProjectEditor:
            let path = try Self.decodeNonEmptyString(from: container, forKey: .projectPath)
            let editorId = try Self.decodeOptionalNonEmptyString(from: container, forKey: .editorId)
            self = .openProjectEditor(projectPath: path, editorId: editorId)
        case .openInITerm2:
            let path = try Self.decodeNonEmptyString(from: container, forKey: .directoryPath)
            self = .openInITerm2(directoryPath: path)
        case .openInChrome:
            let url = try Self.decodeNonEmptyString(from: container, forKey: .url)
            self = .openInChrome(url: url)
        case .revealInFinder:
            let path = try Self.decodeNonEmptyString(from: container, forKey: .filePath)
            self = .revealInFinder(filePath: path)
        case .quickLookFile:
            let path = try Self.decodeNonEmptyString(from: container, forKey: .filePath)
            self = .quickLookFile(filePath: path)
        case .copyText:
            let text = try Self.decodeNonEmptyString(from: container, forKey: .text)
            self = .copyText(text: text)
        }
    }

    /// 将强类型安全动作编码为带类型判别字段的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(actionType, forKey: .type)
        switch self {
        case let .openProjectEditor(projectPath, editorId):
            try container.encode(projectPath, forKey: .projectPath)
            try container.encodeIfPresent(editorId, forKey: .editorId)
        case let .openInITerm2(directoryPath):
            try container.encode(directoryPath, forKey: .directoryPath)
        case let .openInChrome(url):
            try container.encode(url, forKey: .url)
        case let .revealInFinder(filePath):
            try container.encode(filePath, forKey: .filePath)
        case let .quickLookFile(filePath):
            try container.encode(filePath, forKey: .filePath)
        case let .copyText(text):
            try container.encode(text, forKey: .text)
        }
    }

    /// 解码并校验必填字符串字段非空。
    private static func decodeNonEmptyString(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) throws -> String {
        let value = try container.decode(String.self, forKey: key)
        guard !value.isEmpty else {
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: container,
                debugDescription: "SafeAction field '\(key.rawValue)' must not be empty"
            )
        }
        return value
    }

    /// 解码可选字符串字段并在存在时校验其非空。
    private static func decodeOptionalNonEmptyString(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) throws -> String? {
        guard let value = try container.decodeIfPresent(String.self, forKey: key) else {
            return nil
        }
        guard !value.isEmpty else {
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: container,
                debugDescription: "SafeAction optional field '\(key.rawValue)' must not be empty"
            )
        }
        return value
    }

    /// 定义安全动作编解码使用的 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case type
        case projectPath
        case editorId
        case directoryPath
        case url
        case filePath
        case text
    }
}

// 定义契约先行 Rust 原生采集插件草稿、数据与指令契约、轻量编译修复草稿及交付结果模型。
import Foundation
import SmartDesktopCore

/// 标识数据契约字段允许声明的基础 JSON 值类型枚举。
public enum RustPluginFieldType: String, Codable, Sendable, CaseIterable, Equatable {
    case string
    case number
    case boolean
    case array
    case object

    /// 判断给定的强类型 JSONValue 是否符合当前数据契约字段声明的基础类型。
    public func matches(_ value: JSONValue) -> Bool {
        switch (self, value) {
        case (.string, .string):
            true
        case (.number, .int), (.number, .double):
            true
        case (.boolean, .bool):
            true
        case (.array, .array):
            true
        case (.object, .object):
            true
        default:
            false
        }
    }
}

/// 描述插件信号主题下单个 camelCase 数据字段的名称、类型与可选说明。
public struct RustPluginFieldContract: Codable, Sendable, Equatable {
    public let name: String
    public let type: RustPluginFieldType
    public let description: String?

    /// 使用字段名称、基础类型与可选说明初始化单字段数据契约。
    public init(name: String, type: RustPluginFieldType, description: String? = nil) {
        self.name = name
        self.type = type
        self.description = description
    }
}

/// 描述单个插件信号主题的字段结构契约与用于实景离屏审校及预览的真实样本载荷。
public struct RustPluginTopicContract: Codable, Sendable, Equatable {
    public let topic: String
    public let fields: [RustPluginFieldContract]
    public let samplePayload: JSONObject

    /// 使用主题标识、字段定义列表与非空样本 JSON 对象初始化主题数据契约。
    public init(topic: String, fields: [RustPluginFieldContract], samplePayload: JSONObject) {
        self.topic = topic
        self.fields = fields
        self.samplePayload = samplePayload
    }
}

/// 描述沙箱小组件可经由 SmartDesktop.plugin.invoke 触发的单条双向插件指令契约。
public struct RustPluginCommandContract: Codable, Sendable, Equatable {
    public let name: String
    public let label: String
    public let mutating: Bool
    public let description: String?

    /// 使用指令名、展示标签、写操作标记与可选说明初始化双向指令契约。
    public init(name: String, label: String, mutating: Bool = false, description: String? = nil) {
        self.name = name
        self.label = label
        self.mutating = mutating
        self.description = description
    }
}

/// 封装编译报错自愈阶段锁定 manifest/dataContract/html 后仅修复 Rust 源码的轻量草稿模型。
public struct RustSourceRepairDraft: Codable, Sendable, Equatable {
    public let rustSource: String
    public let permissions: PluginPermissions?

    /// 使用修复后的 Rust 源码与可选权限更新初始化编译修复草稿。
    public init(rustSource: String, permissions: PluginPermissions? = nil) {
        self.rustSource = rustSource
        self.permissions = permissions
    }

    /// 在单一信任边界剥离代码围栏、解码并校验修复后的 Rust 源码非空。
    public static func decodeAndValidate(from rawOutput: String) throws -> RustSourceRepairDraft {
        let jsonText = LLMProviderSupport.extractJSONObject(from: rawOutput)
        let decoded: RustSourceRepairDraft
        do {
            decoded = try JSONDecoder().decode(RustSourceRepairDraft.self, from: Data(jsonText.utf8))
        } catch {
            throw SmartDesktopError.llmInvalidOutput("Invalid Rust source repair JSON: \(error.localizedDescription)")
        }
        guard !decoded.rustSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Rust source repair draft requires non-empty rustSource")
        }
        return decoded
    }
}

/// 映射大模型生成的契约先行 Rust 采集源码、配套液态玻璃沙箱组件及复合能力声明草稿模型。
public struct RustPluginGenerationDraft: Codable, Sendable, Equatable {
    public let pluginId: String
    public let name: String
    public let description: String
    public let topics: [String]
    public let permissions: PluginPermissions
    public let intervalMs: Int
    public let rustSource: String
    public let widgetTitle: String
    public let sizeHint: SizeHint
    public let preferredSize: WidgetGridSize?
    public let html: String
    public let subscriptions: [SignalTopic]?
    public let actions: [ActionType]?
    public let storage: Bool?
    public let dataContract: [RustPluginTopicContract]?
    public let commandContract: [RustPluginCommandContract]?

    /// 使用插件元数据、源码、沙箱前端、可选复合能力、数据及指令契约与可选建议尺寸初始化草稿模型。
    public init(
        pluginId: String,
        name: String,
        description: String,
        topics: [String],
        permissions: PluginPermissions,
        intervalMs: Int,
        rustSource: String,
        widgetTitle: String,
        sizeHint: SizeHint,
        html: String,
        subscriptions: [SignalTopic]? = nil,
        actions: [ActionType]? = nil,
        storage: Bool? = nil,
        dataContract: [RustPluginTopicContract]? = nil,
        commandContract: [RustPluginCommandContract]? = nil,
        preferredSize: WidgetGridSize? = nil
    ) {
        self.pluginId = pluginId
        self.name = name
        self.description = description
        self.topics = topics
        self.permissions = permissions
        self.intervalMs = intervalMs
        self.rustSource = rustSource
        self.widgetTitle = widgetTitle
        self.sizeHint = sizeHint
        self.preferredSize = preferredSize
        self.html = html
        self.subscriptions = subscriptions
        self.actions = actions
        self.storage = storage
        self.dataContract = dataContract
        self.commandContract = commandContract
    }

    /// 提取已声明数据契约中按主题索引的非空样本 JSON 载荷映射供离屏仿真与预览使用。
    public var samplePayloadsByTopic: [String: JSONObject] {
        guard let dataContract else {
            return [:]
        }
        var map: [String: JSONObject] = [:]
        for entry in dataContract where !entry.samplePayload.isEmpty {
            map[entry.topic] = entry.samplePayload
        }
        return map
    }

    /// 在锁定 manifest、dataContract、commandContract 与 html 的前提下生成替换 Rust 源码的新副本。
    public func withRepairedRust(
        source: String,
        permissions updatedPermissions: PluginPermissions? = nil
    ) -> RustPluginGenerationDraft {
        RustPluginGenerationDraft(
            pluginId: pluginId,
            name: name,
            description: description,
            topics: topics,
            permissions: updatedPermissions ?? permissions,
            intervalMs: intervalMs,
            rustSource: source,
            widgetTitle: widgetTitle,
            sizeHint: sizeHint,
            html: html,
            subscriptions: subscriptions,
            actions: actions,
            storage: storage,
            dataContract: dataContract,
            commandContract: commandContract,
            preferredSize: preferredSize
        )
    }

    /// 在锁定 Rust 源码、元数据与全部跨端契约的前提下生成替换沙箱 HTML 的新副本。
    public func withRefinedHTML(_ newHTML: String) -> RustPluginGenerationDraft {
        RustPluginGenerationDraft(
            pluginId: pluginId,
            name: name,
            description: description,
            topics: topics,
            permissions: permissions,
            intervalMs: intervalMs,
            rustSource: rustSource,
            widgetTitle: widgetTitle,
            sizeHint: sizeHint,
            html: newHTML,
            subscriptions: subscriptions,
            actions: actions,
            storage: storage,
            dataContract: dataContract,
            commandContract: commandContract,
            preferredSize: preferredSize
        )
    }

    /// 在单一信任边界剥离代码围栏、解码并校验全部必填字段与主题命名空间合法性。
    public static func decodeAndValidate(from rawOutput: String) throws -> RustPluginGenerationDraft {
        let jsonText = LLMProviderSupport.extractJSONObject(from: rawOutput)
        let decoded: RustPluginGenerationDraft
        do {
            decoded = try JSONDecoder().decode(RustPluginGenerationDraft.self, from: Data(jsonText.utf8))
        } catch {
            throw SmartDesktopError.llmInvalidOutput("Invalid Rust plugin draft JSON: \(error.localizedDescription)")
        }
        try validate(decoded)
        return decoded
    }

    /// 校验插件标识、名称、简介、归属主题列表、采样间隔与非空源码及前端 HTML。
    static func validate(_ draft: RustPluginGenerationDraft) throws {
        guard PluginSignalTopicValidator.isValidPluginId(draft.pluginId) else {
            throw SmartDesktopError.llmInvalidOutput("Invalid pluginId '\(draft.pluginId)'")
        }
        guard !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !draft.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !draft.widgetTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SmartDesktopError.llmInvalidOutput(
                "Rust plugin draft requires non-empty name, description, and widgetTitle"
            )
        }
        guard !draft.topics.isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Rust plugin draft requires at least one topic")
        }
        for topic in draft.topics {
            guard PluginSignalTopicValidator.isTopic(topic, ownedBy: draft.pluginId) else {
                throw SmartDesktopError.llmInvalidOutput(
                    "Topic '\(topic)' must match 'plugin.\(draft.pluginId).<metric>'"
                )
            }
        }
        guard !draft.rustSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !draft.html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Rust plugin draft requires non-empty rustSource and html")
        }
    }

    /// 转换为包含指令规格与验真样本载荷的标准化 RustPluginManifest 静态元数据清单模型，并按需保留既有插件元数据。
    public func makeManifest(preserving existing: RustPluginManifest? = nil) -> RustPluginManifest {
        let clampedInterval = min(
            CoreConstants.pluginMaxIntervalMs,
            max(CoreConstants.pluginMinIntervalMs, intervalMs)
        )
        let boundedName = String(
            name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CoreConstants.pluginMaxNameLength)
        )
        let boundedDesc = String(
            description.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CoreConstants.pluginMaxDescriptionLength)
        )
        var seen: Set<String> = []
        let uniqueTopics = topics.filter { seen.insert($0).inserted }
        let manifestCommands = mapCommandSpecs()
        let samples = samplePayloadsByTopic
        return RustPluginManifest(
            id: pluginId,
            name: boundedName,
            description: boundedDesc,
            version: existing?.version ?? CoreConstants.pluginDefaultVersion,
            buildKind: existing?.buildKind ?? .rustcSingle,
            source: existing?.source ?? .aiGenerated,
            topics: uniqueTopics,
            permissions: permissions,
            intervalMs: clampedInterval,
            commands: manifestCommands,
            configSchema: existing?.configSchema,
            samplePayloads: samples.isEmpty ? nil : samples,
            executionEngine: existing?.executionEngine
        )
    }

    /// 将草稿中声明的双向指令契约按序去重映射为强类型 PluginCommandSpec 列表。
    private func mapCommandSpecs() -> [PluginCommandSpec]? {
        guard let commandContract, !commandContract.isEmpty else {
            return nil
        }
        var seenNames: Set<String> = []
        let specs = commandContract.compactMap { entry -> PluginCommandSpec? in
            guard PluginSignalTopicValidator.isValidPluginCommandName(entry.name),
                  seenNames.insert(entry.name).inserted else {
                return nil
            }
            let trimmedLabel = entry.label.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedLabel = trimmedLabel.isEmpty ? entry.name : trimmedLabel
            return PluginCommandSpec(
                name: entry.name,
                label: String(resolvedLabel.prefix(CoreConstants.pluginFieldLabelMaxLength)),
                description: entry.description.map { String($0.prefix(CoreConstants.pluginMaxDescriptionLength)) },
                mutating: entry.mutating
            )
        }
        return specs.isEmpty ? nil : specs
    }
}

/// 封装 AI 编写编译 Rust 插件并落位桌面小组件后的完整交付结果。
public struct RustPluginGenerationResult: Sendable, Equatable {
    public let plugin: RustPluginSummary
    public let widget: WidgetInstance
    public let snapshot: StateSnapshot
    public let autoApproved: Bool

    /// 使用注册插件摘要、落位组件、最新权威快照与自动批准标志初始化生成结果。
    public init(
        plugin: RustPluginSummary,
        widget: WidgetInstance,
        snapshot: StateSnapshot,
        autoApproved: Bool
    ) {
        self.plugin = plugin
        self.widget = widget
        self.snapshot = snapshot
        self.autoApproved = autoApproved
    }
}

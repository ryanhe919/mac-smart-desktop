// 定义 AI 生成 Rust 原生采集插件与全能力配套沙箱组件的结构化草稿及交付结果模型。
import Foundation
import SmartDesktopCore

/// 映射大模型生成的 Rust 采集源码、配套液态玻璃沙箱组件及可选复合能力声明草稿模型。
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
    public let html: String
    public let subscriptions: [SignalTopic]?
    public let actions: [ActionType]?
    public let storage: Bool?

    /// 使用插件元数据、源码、沙箱前端及可选复合内置订阅、动作与存储声明初始化草稿模型。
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
        storage: Bool? = nil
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
        self.html = html
        self.subscriptions = subscriptions
        self.actions = actions
        self.storage = storage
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
    private static func validate(_ draft: RustPluginGenerationDraft) throws {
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

    /// 转换为标准化 RustPluginManifest 静态元数据清单模型。
    public func makeManifest() -> RustPluginManifest {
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
        return RustPluginManifest(
            id: pluginId,
            name: boundedName,
            description: boundedDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: uniqueTopics,
            permissions: permissions,
            intervalMs: clampedInterval
        )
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

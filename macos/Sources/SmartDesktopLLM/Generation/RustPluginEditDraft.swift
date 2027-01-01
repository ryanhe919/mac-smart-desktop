// 定义支持单边源码或前端原样透传保留的 Rust 插件增量编辑草稿解码与合并模型。
import Foundation
import SmartDesktopCore

/// 映射增量修改场景下允许 rustSource 与 html 单边置 null 原样保留既有版本的插件草稿模型。
public struct RustPluginEditDraft: Codable, Sendable, Equatable {
    public let pluginId: String
    public let name: String
    public let description: String
    public let topics: [String]
    public let permissions: PluginPermissions
    public let intervalMs: Int
    public let rustSource: String?
    public let widgetTitle: String
    public let sizeHint: SizeHint
    public let preferredSize: WidgetGridSize?
    public let html: String?
    public let subscriptions: [SignalTopic]?
    public let actions: [ActionType]?
    public let storage: Bool?
    public let dataContract: [RustPluginTopicContract]?
    public let commandContract: [RustPluginCommandContract]?

    /// 使用插件元数据、可选增量 Rust 源码、可选增量沙箱前端、复合能力契约与可选建议尺寸初始化增量编辑草稿。
    public init(
        pluginId: String,
        name: String,
        description: String,
        topics: [String],
        permissions: PluginPermissions,
        intervalMs: Int,
        rustSource: String? = nil,
        widgetTitle: String,
        sizeHint: SizeHint,
        html: String? = nil,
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

    /// 在单一信任边界解码增量草稿、对空置源码或前端无损回填既有内容并复用全量草稿合法性校验。
    public static func decodeAndValidate(
        from rawOutput: String,
        existingRustSource: String,
        existingHTML: String
    ) throws -> RustPluginGenerationDraft {
        let jsonText = LLMProviderSupport.extractJSONObject(from: rawOutput)
        let decoded: RustPluginEditDraft
        do {
            decoded = try JSONDecoder().decode(RustPluginEditDraft.self, from: Data(jsonText.utf8))
        } catch {
            throw SmartDesktopError.llmInvalidOutput("Invalid Rust plugin edit draft JSON: \(error.localizedDescription)")
        }
        let resolved = RustPluginGenerationDraft(
            pluginId: decoded.pluginId,
            name: decoded.name,
            description: decoded.description,
            topics: decoded.topics,
            permissions: decoded.permissions,
            intervalMs: decoded.intervalMs,
            rustSource: resolveOptionalText(decoded.rustSource, fallback: existingRustSource),
            widgetTitle: decoded.widgetTitle,
            sizeHint: decoded.sizeHint,
            html: resolveOptionalText(decoded.html, fallback: existingHTML),
            subscriptions: decoded.subscriptions,
            actions: decoded.actions,
            storage: decoded.storage,
            dataContract: decoded.dataContract,
            commandContract: decoded.commandContract,
            preferredSize: decoded.preferredSize
        )
        try RustPluginGenerationDraft.validate(resolved)
        return resolved
    }

    /// 将空值或纯空白字符串回填为既有文本，否则无损保留模型返回的新文本。
    private static func resolveOptionalText(_ candidate: String?, fallback: String) -> String {
        guard let candidate,
              !candidate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return fallback
        }
        return candidate
    }
}

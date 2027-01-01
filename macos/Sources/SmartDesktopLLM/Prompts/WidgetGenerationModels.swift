// 定义 LLM 结构化生成草稿模型、单一信任边界校验解码与已验证产物封装。
import Foundation
import SmartDesktopCore

/// 表示大模型为生成式桌面小组件建议的目标网格宽高尺寸。
public struct WidgetGridSize: Codable, Sendable, Equatable {
    public let w: Int
    public let h: Int

    /// 使用目标网格列宽与行高初始化组件建议尺寸值对象。
    public init(w: Int, h: Int) {
        self.w = w
        self.h = h
    }

    /// 将建议网格宽高钳位至当前画布允许的最小与最大行列范围内，非法非正尺寸返回空值。
    public func clampedDimensions(in grid: GridConfig) -> (w: Int, h: Int)? {
        guard w >= 1, h >= 1 else {
            return nil
        }
        let maxW = max(1, grid.columns)
        let maxH = max(1, grid.rows)
        let minW = min(CoreConstants.layoutMinWidgetDimension, maxW)
        let minH = min(CoreConstants.layoutMinWidgetDimension, maxH)
        return (w: min(max(w, minW), maxW), h: min(max(h, minH), maxH))
    }

    /// 按首选网格、建议宽高与语义尺寸档位三级优先级解析并钳位新建组件的初始网格宽高。
    public static func resolveDimensions(
        preferredGrid: GridRect? = nil,
        preferredSize: WidgetGridSize?,
        sizeHint: SizeHint,
        in grid: GridConfig
    ) -> (w: Int, h: Int) {
        if let preferredGrid,
           preferredGrid.w >= CoreConstants.layoutMinWidgetDimension,
           preferredGrid.h >= CoreConstants.layoutMinWidgetDimension,
           preferredGrid.x >= 0,
           preferredGrid.y >= 0,
           preferredGrid.x + preferredGrid.w <= grid.columns,
           preferredGrid.y + preferredGrid.h <= grid.rows {
            return (w: preferredGrid.w, h: preferredGrid.h)
        }
        if let clamped = preferredSize?.clampedDimensions(in: grid) {
            return clamped
        }
        let fallback = LayoutSolver.dimensions(for: sizeHint)
        let maxW = max(1, grid.columns)
        let maxH = max(1, grid.rows)
        return (w: min(max(1, fallback.w), maxW), h: min(max(1, fallback.h), maxH))
    }
}

/// 表示大模型返回的桌面小组件结构化草稿，在入口完成一次性合法性校验。
public struct GeneratedWidgetDraft: Codable, Sendable, Equatable {
    public let title: String
    public let renderMode: WidgetRenderMode
    public let sizeHint: SizeHint
    public let preferredSize: WidgetGridSize?
    public let capabilities: WidgetCapabilities
    public let spec: SchemaSpec?
    public let sandboxHtml: String?
    public let rationale: String?

    /// 使用全部结构化生成字段初始化组件草稿模型。
    public init(
        title: String,
        renderMode: WidgetRenderMode,
        sizeHint: SizeHint,
        capabilities: WidgetCapabilities,
        spec: SchemaSpec? = nil,
        sandboxHtml: String? = nil,
        rationale: String? = nil,
        preferredSize: WidgetGridSize? = nil
    ) {
        self.title = title
        self.renderMode = renderMode
        self.sizeHint = sizeHint
        self.preferredSize = preferredSize
        self.capabilities = capabilities
        self.spec = spec
        self.sandboxHtml = sandboxHtml
        self.rationale = rationale
    }

    /// 在解码入口按 renderMode 互斥解码 spec 或 sandboxHtml 并去重能力列表。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decode(String.self, forKey: .title).trimmingCharacters(in: .whitespacesAndNewlines)
        renderMode = try container.decode(WidgetRenderMode.self, forKey: .renderMode)
        sizeHint = try container.decode(SizeHint.self, forKey: .sizeHint)
        preferredSize = try container.decodeIfPresent(WidgetGridSize.self, forKey: .preferredSize)
        let rawCapabilities = try container.decode(WidgetCapabilities.self, forKey: .capabilities)
        capabilities = Self.deduplicatedCapabilities(rawCapabilities)
        rationale = try container.decodeIfPresent(String.self, forKey: .rationale)
        switch renderMode {
        case .schema:
            spec = try container.decodeIfPresent(SchemaSpec.self, forKey: .spec)
            let rawHTML = try container.decodeIfPresent(String.self, forKey: .sandboxHtml)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            sandboxHtml = (rawHTML?.isEmpty == false) ? rawHTML : nil
        case .sandbox:
            spec = nil
            let rawHTML = try container.decodeIfPresent(String.self, forKey: .sandboxHtml)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            sandboxHtml = (rawHTML?.isEmpty == false) ? rawHTML : nil
        }
    }

    /// 返回面向 CLI 与结构化输出接口使用的紧凑 JSON Schema 字符串。
    public static var compactJSONSchema: String {
        LLMConstants.generatedWidgetDraftJSONSchema
    }

    /// 在单一信任边界解析原始模型文本并一次性校验草稿全部结构与能力约束。
    public static func decodeAndValidate(from rawOutput: String) throws -> GeneratedWidgetDraft {
        let jsonText = LLMProviderSupport.extractJSONObject(from: rawOutput)
        let draft: GeneratedWidgetDraft
        do {
            draft = try JSONDecoder().decode(GeneratedWidgetDraft.self, from: Data(jsonText.utf8))
        } catch {
            throw SmartDesktopError.llmInvalidOutput("Invalid widget draft JSON: \(error.localizedDescription)")
        }
        try draft.validate()
        return draft
    }

    /// 校验草稿标题长度、互斥负载完整性以及 Schema 动作与能力声明的一致性。
    public func validate() throws {
        guard !title.isEmpty, title.count <= LLMConstants.maxWidgetTitleLength else {
            throw SmartDesktopError.llmInvalidOutput("Widget title must be 1..80 characters")
        }
        if let pluginTopics = capabilities.pluginSubscriptions {
            for topic in pluginTopics where !PluginSignalTopicValidator.isValidPluginSignalTopic(topic) {
                throw SmartDesktopError.llmInvalidOutput("Invalid plugin subscription topic '\(topic)'")
            }
        }
        for command in capabilities.pluginCommands where !PluginSignalTopicValidator.isValidPluginCommandName(command) {
            throw SmartDesktopError.llmInvalidOutput("Invalid plugin command '\(command)'")
        }
        switch renderMode {
        case .schema:
            guard let spec else {
                throw SmartDesktopError.llmInvalidOutput("Schema widget draft must include a valid 'spec' object")
            }
            guard sandboxHtml == nil else {
                throw SmartDesktopError.llmInvalidOutput("Schema widget draft must not include 'sandboxHtml'")
            }
            try validateSchemaActions(in: spec)
        case .sandbox:
            guard let html = sandboxHtml, !html.isEmpty else {
                throw SmartDesktopError.llmInvalidOutput("Sandbox widget draft must include non-empty 'sandboxHtml'")
            }
            guard html.utf8.count <= LLMConstants.maxSandboxHTMLBytes else {
                throw SmartDesktopError.llmInvalidOutput("Sandbox HTML exceeds 65536-byte size limit")
            }
        }
    }

    /// 校验 Schema 规格中引用的全部动作均已显式声明在 capabilities.actions 白名单中。
    private func validateSchemaActions(in spec: SchemaSpec) throws {
        let declared = Set(capabilities.actions)
        let used = Self.collectActionTypes(in: spec)
        let undeclared = used.filter { !declared.contains($0) }.map(\.rawValue).sorted()
        guard undeclared.isEmpty else {
            let list = undeclared.joined(separator: ", ")
            throw SmartDesktopError.llmInvalidOutput(
                "Schema spec uses actions not declared in capabilities.actions: \(list)"
            )
        }
    }

    /// 收集任意 Schema 规格或递归积木树中声明的全部安全动作类型。
    private static func collectActionTypes(in spec: SchemaSpec) -> Set<ActionType> {
        switch spec {
        case let .projectPods(config):
            Set(config.actions)
        case let .devPorts(config):
            Set(config.actions)
        case .contextBrief, .quickNote:
            []
        case let .inboxDock(config):
            Set(config.actions)
        case let .blocks(root):
            collectBlockActions(in: root)
        }
    }

    /// 递归遍历声明式积木节点并汇总全部内嵌安全动作类型。
    private static func collectBlockActions(in node: BlockNode) -> Set<ActionType> {
        switch node {
        case let .stack(stack):
            stack.children.reduce(into: Set<ActionType>()) { $0.formUnion(collectBlockActions(in: $1)) }
        case let .list(list):
            Set(list.items.compactMap { $0.action?.actionType })
        case let .buttonRow(row):
            Set(row.buttons.map(\.action.actionType))
        case .header, .metric, .badge, .progress, .markdown:
            []
        }
    }

    /// 对内置订阅主题、插件信号主题、插件指令与动作白名单按出现顺序去重以符合 Schema uniqueItems 契约。
    private static func deduplicatedCapabilities(_ raw: WidgetCapabilities) -> WidgetCapabilities {
        var seenTopics: Set<SignalTopic> = []
        let subscriptions = raw.subscriptions.filter { seenTopics.insert($0).inserted }
        var seenPluginTopics: Set<String> = []
        let pluginSubscriptions = raw.pluginSubscriptions?
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seenPluginTopics.insert($0).inserted }
        var seenPluginCommands: Set<String> = []
        let pluginCommands = raw.pluginCommands
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seenPluginCommands.insert($0).inserted }
        var seenActions: Set<ActionType> = []
        let actions = raw.actions.filter { seenActions.insert($0).inserted }
        return WidgetCapabilities(
            subscriptions: subscriptions,
            pluginSubscriptions: pluginSubscriptions,
            pluginCommands: pluginCommands,
            actions: actions,
            storage: raw.storage
        )
    }
}

/// 封装已通过结构化解码与沙箱静态安全审计的可落地强类型生成组件产物。
public struct VerifiedWidgetDraft: Sendable, Equatable {
    public let draft: GeneratedWidgetDraft
    public let payload: WidgetPayload
    public let providerId: String
    public let modelName: String

    /// 使用校验通过的草稿、强类型互斥负载与来源通道元数据初始化验证结果。
    public init(draft: GeneratedWidgetDraft, payload: WidgetPayload, providerId: String, modelName: String) {
        self.draft = draft
        self.payload = payload
        self.providerId = providerId
        self.modelName = modelName
    }
}

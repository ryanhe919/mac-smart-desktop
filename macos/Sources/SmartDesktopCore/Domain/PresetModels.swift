// 定义与 shared/preset-schema/preset-bundle.schema.json 对齐的方案元数据、布局与组件契约模型。
import Foundation

/// 标识桌面方案包的导出粒度：完整桌面方案或选定组件子集。
public enum PresetScope: String, Codable, Sendable, Equatable, CaseIterable {
    case desktopPreset = "desktop_preset"
    case widgetSubset = "widget_subset"
}

/// 封装 .sdpreset 方案包的可移植描述元数据与显式隐私披露标志。
public struct PresetMetadata: Codable, Sendable, Equatable {
    public var presetId: String
    public var name: String
    public var description: String?
    public var author: String?
    public var tags: [String]?
    public let createdAt: Int64
    public var updatedAt: Int64
    public let sourceAppVersion: String
    public let includesWidgetState: Bool
    public let includesWallpaper: Bool

    /// 使用方案标识、展示名、可选简介与署名及隐私披露标记初始化方案元数据。
    public init(
        presetId: String,
        name: String,
        description: String? = nil,
        author: String? = nil,
        tags: [String]? = nil,
        createdAt: Int64,
        updatedAt: Int64,
        sourceAppVersion: String,
        includesWidgetState: Bool,
        includesWallpaper: Bool
    ) {
        self.presetId = presetId
        self.name = name
        self.description = description
        self.author = author
        self.tags = tags
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.sourceAppVersion = sourceAppVersion
        self.includesWidgetState = includesWidgetState
        self.includesWallpaper = includesWallpaper
    }

    /// 解码方案元数据并拒绝契约中未声明的额外字段。
    public init(from decoder: Decoder) throws {
        try PresetUnknownKeyGuard.assertNoUnknownKeys(from: decoder, allowed: Self.allowedKeyNames)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        presetId = try container.decode(String.self, forKey: .presetId)
        name = try container.decode(String.self, forKey: .name)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        author = try container.decodeIfPresent(String.self, forKey: .author)
        tags = try container.decodeIfPresent([String].self, forKey: .tags)
        createdAt = try container.decode(Int64.self, forKey: .createdAt)
        updatedAt = try container.decode(Int64.self, forKey: .updatedAt)
        sourceAppVersion = try container.decode(String.self, forKey: .sourceAppVersion)
        includesWidgetState = try container.decode(Bool.self, forKey: .includesWidgetState)
        includesWallpaper = try container.decode(Bool.self, forKey: .includesWallpaper)
    }

    private static let allowedKeyNames: Set<String> = Set(CodingKeys.allCases.map(\.rawValue))

    /// 定义方案元数据允许编解码的全部 JSON 字段键名集合。
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case presetId
        case name
        case description
        case author
        case tags
        case createdAt
        case updatedAt
        case sourceAppVersion
        case includesWidgetState
        case includesWallpaper
    }
}

/// 封装与具体显示器分辨率无关的桌面网格基线与可选默认组件外观配置。
public struct PresetLayout: Codable, Sendable, Equatable {
    public let grid: GridConfig
    public let defaultWidgetAppearance: WidgetAppearance?

    /// 使用源桌面网格基线与可选默认组件外观初始化方案布局模型。
    public init(grid: GridConfig, defaultWidgetAppearance: WidgetAppearance? = nil) {
        self.grid = grid
        self.defaultWidgetAppearance = defaultWidgetAppearance
    }

    /// 解码方案布局模型并拒绝契约中未声明的额外字段。
    public init(from decoder: Decoder) throws {
        try PresetUnknownKeyGuard.assertNoUnknownKeys(from: decoder, allowed: Self.allowedKeyNames)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        grid = try container.decode(GridConfig.self, forKey: .grid)
        defaultWidgetAppearance = try container.decodeIfPresent(
            WidgetAppearance.self,
            forKey: .defaultWidgetAppearance
        )
    }

    private static let allowedKeyNames: Set<String> = Set(CodingKeys.allCases.map(\.rawValue))

    /// 定义方案布局模型允许编解码的全部 JSON 字段键名集合。
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case grid
        case defaultWidgetAppearance
    }
}

/// 表示方案包中单张小组件在声明式 Schema 与原始沙箱 HTML 之间严格互斥的负载。
public enum PresetWidgetPayload: Sendable, Equatable {
    case schema(SchemaSpec)
    case sandbox(String)
}

/// 表示方案包内与 WidgetInstance 字段名零映射差异的可移植单卡小组件条目。
public struct PresetWidgetEntry: Codable, Sendable, Equatable, Identifiable {
    public let presetWidgetKey: String
    public let title: String
    public let source: WidgetSource
    public let status: WidgetStatus
    public let locked: Bool
    public let sizeHint: SizeHint
    public let grid: GridRect
    public let priorityScore: Double
    public let userPrompt: String?
    public let pluginId: String?
    public let capabilities: WidgetCapabilities
    public let state: JSONObject
    public let appearance: WidgetAppearance?
    public let payload: PresetWidgetPayload

    /// 返回用于列表与视图绑定的方案内稳定组件键。
    public var id: String {
        presetWidgetKey
    }

    /// 返回当前组件条目对应的渲染运行时模式判别值。
    public var renderMode: WidgetRenderMode {
        switch payload {
        case .schema:
            .schema
        case .sandbox:
            .sandbox
        }
    }

    /// 当组件为声明式 Schema 模式时返回其规格配置。
    public var spec: SchemaSpec? {
        if case let .schema(value) = payload {
            return value
        }
        return nil
    }

    /// 当组件为沙箱模式时返回待接收端零信任重审的原始 HTML 文本。
    public var sandboxHtml: String? {
        if case let .sandbox(value) = payload {
            return value
        }
        return nil
    }

    /// 使用可移植小组件属性与严格互斥负载初始化方案包组件条目。
    public init(
        presetWidgetKey: String,
        title: String,
        source: WidgetSource,
        status: WidgetStatus,
        locked: Bool,
        sizeHint: SizeHint,
        grid: GridRect,
        priorityScore: Double,
        userPrompt: String?,
        pluginId: String? = nil,
        capabilities: WidgetCapabilities,
        state: JSONObject = [:],
        appearance: WidgetAppearance? = nil,
        payload: PresetWidgetPayload
    ) {
        self.presetWidgetKey = presetWidgetKey
        self.title = title
        self.source = source
        self.status = status
        self.locked = locked
        self.sizeHint = sizeHint
        self.grid = grid
        self.priorityScore = priorityScore
        self.userPrompt = userPrompt
        self.pluginId = pluginId
        self.capabilities = capabilities
        self.state = state
        self.appearance = appearance
        self.payload = payload
    }

    /// 解码方案组件条目、拒绝未知伪造属性并强制校验 spec 与 sandboxHtml 严格互斥。
    public init(from decoder: Decoder) throws {
        try PresetUnknownKeyGuard.assertNoUnknownKeys(from: decoder, allowed: Self.allowedKeyNames)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        presetWidgetKey = try container.decode(String.self, forKey: .presetWidgetKey)
        title = try container.decode(String.self, forKey: .title)
        let mode = try container.decode(WidgetRenderMode.self, forKey: .renderMode)
        source = try container.decode(WidgetSource.self, forKey: .source)
        status = try container.decode(WidgetStatus.self, forKey: .status)
        locked = try container.decode(Bool.self, forKey: .locked)
        sizeHint = try container.decode(SizeHint.self, forKey: .sizeHint)
        grid = try container.decode(GridRect.self, forKey: .grid)
        priorityScore = try container.decode(Double.self, forKey: .priorityScore)
        userPrompt = try container.decode(String?.self, forKey: .userPrompt)
        pluginId = try container.decodeIfPresent(String.self, forKey: .pluginId)
        capabilities = try container.decode(WidgetCapabilities.self, forKey: .capabilities)
        state = try container.decode(JSONObject.self, forKey: .state)
        appearance = try container.decodeIfPresent(WidgetAppearance.self, forKey: .appearance)
        payload = try Self.decodePayload(mode: mode, from: container)
    }

    /// 编码方案组件条目并确保显式写出可空 userPrompt 且 spec 与 sandboxHtml 互斥。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(presetWidgetKey, forKey: .presetWidgetKey)
        try container.encode(title, forKey: .title)
        try container.encode(renderMode, forKey: .renderMode)
        try container.encode(source, forKey: .source)
        try container.encode(status, forKey: .status)
        try container.encode(locked, forKey: .locked)
        try container.encode(sizeHint, forKey: .sizeHint)
        try container.encode(grid, forKey: .grid)
        try container.encode(priorityScore, forKey: .priorityScore)
        try container.encode(userPrompt, forKey: .userPrompt)
        try container.encode(pluginId, forKey: .pluginId)
        try container.encode(capabilities, forKey: .capabilities)
        try container.encode(state, forKey: .state)
        try container.encodeIfPresent(appearance, forKey: .appearance)
        switch payload {
        case let .schema(specValue):
            try container.encode(specValue, forKey: .spec)
        case let .sandbox(htmlValue):
            try container.encode(htmlValue, forKey: .sandboxHtml)
        }
    }

    /// 按渲染模式解码唯一合法的互斥负载并拒绝同时携带 spec 与 sandboxHtml。
    private static func decodePayload(
        mode: WidgetRenderMode,
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> PresetWidgetPayload {
        switch mode {
        case .schema:
            guard !container.contains(.sandboxHtml) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .sandboxHtml,
                    in: container,
                    debugDescription: "Schema preset widget must not include sandboxHtml"
                )
            }
            return try .schema(container.decode(SchemaSpec.self, forKey: .spec))
        case .sandbox:
            guard !container.contains(.spec) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .spec,
                    in: container,
                    debugDescription: "Sandbox preset widget must not include spec"
                )
            }
            return try .sandbox(container.decode(String.self, forKey: .sandboxHtml))
        }
    }

    private static let allowedKeyNames: Set<String> = Set(CodingKeys.allCases.map(\.rawValue))

    /// 定义方案包组件条目允许编解码的全部 JSON 字段键名集合。
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case presetWidgetKey
        case title
        case renderMode
        case source
        case status
        case locked
        case sizeHint
        case grid
        case priorityScore
        case userPrompt
        case pluginId
        case capabilities
        case state
        case appearance
        case spec
        case sandboxHtml
    }
}

/// 在单一解码边界拒绝契约中未声明字段的通用动态键检查辅助工具。
enum PresetUnknownKeyGuard {
    /// 扫描当前 JSON 对象容器键集并在发现白名单之外字段时抛出解码错误。
    static func assertNoUnknownKeys(from decoder: Decoder, allowed: Set<String>) throws {
        let dynamicContainer = try decoder.container(keyedBy: DynamicCodingKey.self)
        for key in dynamicContainer.allKeys where !allowed.contains(key.stringValue) {
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: dynamicContainer,
                debugDescription: "Unexpected property '\(key.stringValue)' in preset contract"
            )
        }
    }
}

/// 用于遍历 JSON 对象全部原始键名以执行额外字段白名单拦截的动态 CodingKey。
private struct DynamicCodingKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    /// 使用原始字符串键名初始化动态编码键。
    init?(stringValue: String) {
        self.stringValue = stringValue
        intValue = nil
    }

    /// 使用整型索引初始化动态编码键。
    init?(intValue: Int) {
        stringValue = "\(intValue)"
        self.intValue = intValue
    }
}

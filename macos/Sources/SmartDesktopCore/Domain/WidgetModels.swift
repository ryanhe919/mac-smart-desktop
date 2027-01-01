// 定义桌面小组件实例、网格坐标与沙箱微组件元数据契约模型。
import Foundation

/// 标识桌面小组件的来源方式。
public enum WidgetSource: String, Codable, Sendable, Equatable {
    case auto
    case userPrompt = "user_prompt"
}

/// 标识桌面小组件当前的生命周期挂载状态。
public enum WidgetStatus: String, Codable, Sendable, Equatable {
    case active
    case archived
}

/// 标识桌面小组件的渲染运行时模式。
public enum WidgetRenderMode: String, Codable, Sendable, Equatable {
    case schema
    case sandbox
}

/// 标识锚点感知排版器使用的语义尺寸档位。
public enum SizeHint: String, Codable, Sendable, Equatable {
    case small = "S"
    case medium = "M"
    case large = "L"
    case extraLarge = "XL"
}

/// 表示小组件在桌面网格坐标系中的 0 起始矩形区域。
public struct GridRect: Codable, Sendable, Equatable {
    public let x: Int
    public let y: Int
    public let w: Int
    public let h: Int

    /// 使用列坐标、行坐标与网格宽高初始化网格矩形。
    public init(x: Int, y: Int, w: Int, h: Int) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    /// 解码并校验网格矩形的非负坐标与正数尺寸约束。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedX = try container.decode(Int.self, forKey: .x)
        let decodedY = try container.decode(Int.self, forKey: .y)
        let decodedW = try container.decode(Int.self, forKey: .w)
        let decodedH = try container.decode(Int.self, forKey: .h)
        guard decodedX >= 0, decodedY >= 0, decodedW >= 1, decodedH >= 1 else {
            throw DecodingError.dataCorruptedError(
                forKey: .w,
                in: container,
                debugDescription: "GridRect requires x >= 0, y >= 0, w >= 1, h >= 1"
            )
        }
        x = decodedX
        y = decodedY
        w = decodedW
        h = decodedH
    }
}

/// 表示隔离沙箱微组件的打包内容与安全审计元数据。
public struct SandboxMetadata: Codable, Sendable, Equatable {
    public let bundleVersion: Int
    public let html: String
    public let cspProfile: String
    public let auditedAt: Int64
    public let contentHash: String

    /// 初始化沙箱微组件元数据。
    public init(
        bundleVersion: Int = CoreConstants.sandboxBundleVersionCurrent,
        html: String,
        cspProfile: String = CoreConstants.sandboxStrictCSPProfile,
        auditedAt: Int64,
        contentHash: String
    ) {
        self.bundleVersion = bundleVersion
        self.html = html
        self.cspProfile = cspProfile
        self.auditedAt = auditedAt
        self.contentHash = contentHash
    }

    /// 解码并校验沙箱打包版本与严格断网 CSP 标识。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int.self, forKey: .bundleVersion)
        let profile = try container.decode(String.self, forKey: .cspProfile)
        guard version == CoreConstants.sandboxBundleVersionCurrent,
              profile == CoreConstants.sandboxStrictCSPProfile else {
            throw DecodingError.dataCorruptedError(
                forKey: .cspProfile,
                in: container,
                debugDescription: "Invalid sandbox bundleVersion or cspProfile"
            )
        }
        bundleVersion = version
        html = try container.decode(String.self, forKey: .html)
        cspProfile = profile
        auditedAt = try container.decode(Int64.self, forKey: .auditedAt)
        contentHash = try container.decode(String.self, forKey: .contentHash)
    }
}

/// 表示组件在 Schema 模式与 Sandbox 模式之间严格互斥的渲染负载。
public enum WidgetPayload: Sendable, Equatable {
    case schema(SchemaSpec)
    case sandbox(SandboxMetadata)
}

/// 表示由原生侧权威持有的完整桌面小组件实例契约模型。
public struct WidgetInstance: Codable, Sendable, Equatable {
    public let id: String
    public var title: String
    public let source: WidgetSource
    public var status: WidgetStatus
    public var locked: Bool
    public var sizeHint: SizeHint
    public var grid: GridRect
    public var priorityScore: Double
    public var userPrompt: String?
    public var pluginId: String?
    public var capabilities: WidgetCapabilities
    public var state: JSONObject
    public var appearance: WidgetAppearance?
    public var version: Int
    public let createdAt: Int64
    public var updatedAt: Int64
    public var lastInteractedAt: Int64
    public var payload: WidgetPayload

    /// 返回当前组件对应的渲染模式判别值。
    public var renderMode: WidgetRenderMode {
        switch payload {
        case .schema:
            .schema
        case .sandbox:
            .sandbox
        }
    }

    /// 当组件为 Schema 模式时返回其声明式规格。
    public var spec: SchemaSpec? {
        if case let .schema(value) = payload {
            return value
        }
        return nil
    }

    /// 当组件为 Sandbox 模式时返回其沙箱元数据。
    public var sandbox: SandboxMetadata? {
        if case let .sandbox(value) = payload {
            return value
        }
        return nil
    }

    /// 使用全量权威属性与互斥渲染负载初始化桌面小组件实例。
    public init(
        id: String,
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
        state: JSONObject,
        appearance: WidgetAppearance? = nil,
        version: Int,
        createdAt: Int64,
        updatedAt: Int64,
        lastInteractedAt: Int64,
        payload: WidgetPayload
    ) {
        self.id = id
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
        self.version = version
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastInteractedAt = lastInteractedAt
        self.payload = payload
    }

    /// 从 JSON 容器解码小组件实例并强制校验 spec 与 sandbox 互斥约束。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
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
        version = try container.decode(Int.self, forKey: .version)
        createdAt = try container.decode(Int64.self, forKey: .createdAt)
        updatedAt = try container.decode(Int64.self, forKey: .updatedAt)
        lastInteractedAt = try container.decode(Int64.self, forKey: .lastInteractedAt)
        payload = try Self.decodePayload(mode: mode, from: container)
    }

    /// 将小组件实例编码为满足 Schema 互斥与显式空值约束的 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(renderMode, forKey: .renderMode)
        try container.encode(source, forKey: .source)
        try container.encode(status, forKey: .status)
        try container.encode(locked, forKey: .locked)
        try container.encode(sizeHint, forKey: .sizeHint)
        try container.encode(grid, forKey: .grid)
        try container.encode(priorityScore, forKey: .priorityScore)
        try container.encode(userPrompt, forKey: .userPrompt)
        try container.encodeIfPresent(pluginId, forKey: .pluginId)
        try container.encode(capabilities, forKey: .capabilities)
        try container.encode(state, forKey: .state)
        try container.encodeIfPresent(appearance, forKey: .appearance)
        try container.encode(version, forKey: .version)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(lastInteractedAt, forKey: .lastInteractedAt)
        switch payload {
        case let .schema(specValue):
            try container.encode(specValue, forKey: .spec)
        case let .sandbox(sandboxValue):
            try container.encode(sandboxValue, forKey: .sandbox)
        }
    }

    /// 校验并解码当前渲染模式对应的唯一互斥组件负载。
    private static func decodePayload(
        mode: WidgetRenderMode,
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> WidgetPayload {
        switch mode {
        case .schema:
            guard !container.contains(.sandbox) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .sandbox,
                    in: container,
                    debugDescription: "Schema widget must not include sandbox"
                )
            }
            return try .schema(container.decode(SchemaSpec.self, forKey: .spec))
        case .sandbox:
            guard !container.contains(.spec) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .spec,
                    in: container,
                    debugDescription: "Sandbox widget must not include spec"
                )
            }
            return try .sandbox(container.decode(SandboxMetadata.self, forKey: .sandbox))
        }
    }

    /// 定义小组件实例编解码使用的全部 JSON 字段键名。
    private enum CodingKeys: String, CodingKey {
        case id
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
        case version
        case createdAt
        case updatedAt
        case lastInteractedAt
        case spec
        case sandbox
    }
}

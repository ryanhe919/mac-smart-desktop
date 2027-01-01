// 定义方案包内的插件条目、背景图资产条目、壁纸条目与 preset.json 根对象契约模型。
import Foundation

/// 封装方案包内仅含纯文本源码与脱敏配置的 Rust 插件描述条目（严禁携带授权态）。
public struct PresetPluginEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let description: String
    public let version: String
    public let buildKind: PluginBuildKind
    public let topics: [String]
    public let permissions: PluginPermissions
    public let intervalMs: Int
    public let commands: [PluginCommandSpec]?
    public let configSchema: [PluginFieldSpec]?
    public let sanitizedConfig: JSONObject?
    public let samplePayloads: [String: JSONObject]?
    public let executionEngine: PluginExecutionEngine?
    public let sourceSha256: String
    public let archiveDir: String
    public let sourceFiles: [String]

    /// 使用插件静态元数据、脱敏配置、样本载荷、源码哈希与归档源码文件列表初始化插件条目。
    public init(
        id: String,
        name: String,
        description: String,
        version: String,
        buildKind: PluginBuildKind,
        topics: [String],
        permissions: PluginPermissions,
        intervalMs: Int,
        commands: [PluginCommandSpec]? = nil,
        configSchema: [PluginFieldSpec]? = nil,
        sanitizedConfig: JSONObject? = nil,
        samplePayloads: [String: JSONObject]? = nil,
        executionEngine: PluginExecutionEngine? = nil,
        sourceSha256: String,
        archiveDir: String,
        sourceFiles: [String]
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.version = version
        self.buildKind = buildKind
        self.topics = topics
        self.permissions = permissions
        self.intervalMs = intervalMs
        self.commands = commands
        self.configSchema = configSchema
        self.sanitizedConfig = sanitizedConfig
        self.samplePayloads = samplePayloads
        self.executionEngine = executionEngine
        self.sourceSha256 = sourceSha256
        self.archiveDir = archiveDir
        self.sourceFiles = sourceFiles
    }

    /// 解码方案包插件条目并拒绝任何未定义字段（如伪造 approvalState 或 enabled）。
    public init(from decoder: Decoder) throws {
        try PresetUnknownKeyGuard.assertNoUnknownKeys(from: decoder, allowed: Self.allowedKeyNames)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        description = try container.decode(String.self, forKey: .description)
        version = try container.decode(String.self, forKey: .version)
        buildKind = try container.decode(PluginBuildKind.self, forKey: .buildKind)
        topics = try container.decode([String].self, forKey: .topics)
        permissions = try container.decode(PluginPermissions.self, forKey: .permissions)
        intervalMs = try container.decode(Int.self, forKey: .intervalMs)
        commands = try container.decodeIfPresent([PluginCommandSpec].self, forKey: .commands)
        configSchema = try container.decodeIfPresent([PluginFieldSpec].self, forKey: .configSchema)
        sanitizedConfig = try container.decodeIfPresent(JSONObject.self, forKey: .sanitizedConfig)
        samplePayloads = try container.decodeIfPresent([String: JSONObject].self, forKey: .samplePayloads)
        executionEngine = try container.decodeIfPresent(PluginExecutionEngine.self, forKey: .executionEngine)
        sourceSha256 = try container.decode(String.self, forKey: .sourceSha256)
        archiveDir = try container.decode(String.self, forKey: .archiveDir)
        sourceFiles = try container.decode([String].self, forKey: .sourceFiles)
    }

    private static let allowedKeyNames: Set<String> = Set(CodingKeys.allCases.map(\.rawValue))

    /// 定义方案包插件条目允许编解码的全部 JSON 字段键名集合。
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case name
        case description
        case version
        case buildKind
        case topics
        case permissions
        case intervalMs
        case commands
        case configSchema
        case sanitizedConfig
        case samplePayloads
        case executionEngine
        case sourceSha256
        case archiveDir
        case sourceFiles
    }
}

/// 封装方案包内受控组件背景图及其可选低清原图缓存的完整性校验描述符。
public struct PresetAssetEntry: Codable, Sendable, Equatable {
    public let assetRef: String
    public let archivePath: String
    public let sha256: String
    public let mimeType: String
    public let sizeBytes: Int
    public let rawArchivePath: String?
    public let rawSha256: String?
    public let rawSizeBytes: Int?

    /// 使用资产标识、归档路径、哈希、MIME、字节数及可选低清原图描述符初始化资产条目。
    public init(
        assetRef: String,
        archivePath: String,
        sha256: String,
        mimeType: String,
        sizeBytes: Int,
        rawArchivePath: String? = nil,
        rawSha256: String? = nil,
        rawSizeBytes: Int? = nil
    ) {
        self.assetRef = assetRef
        self.archivePath = archivePath
        self.sha256 = sha256
        self.mimeType = mimeType
        self.sizeBytes = sizeBytes
        self.rawArchivePath = rawArchivePath
        self.rawSha256 = rawSha256
        self.rawSizeBytes = rawSizeBytes
    }

    /// 解码背景图资产描述符并拒绝契约中未声明的额外字段。
    public init(from decoder: Decoder) throws {
        try PresetUnknownKeyGuard.assertNoUnknownKeys(from: decoder, allowed: Self.allowedKeyNames)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        assetRef = try container.decode(String.self, forKey: .assetRef)
        archivePath = try container.decode(String.self, forKey: .archivePath)
        sha256 = try container.decode(String.self, forKey: .sha256)
        mimeType = try container.decode(String.self, forKey: .mimeType)
        sizeBytes = try container.decode(Int.self, forKey: .sizeBytes)
        rawArchivePath = try container.decodeIfPresent(String.self, forKey: .rawArchivePath)
        rawSha256 = try container.decodeIfPresent(String.self, forKey: .rawSha256)
        rawSizeBytes = try container.decodeIfPresent(Int.self, forKey: .rawSizeBytes)
    }

    private static let allowedKeyNames: Set<String> = Set(CodingKeys.allCases.map(\.rawValue))

    /// 定义背景图资产条目允许编解码的全部 JSON 字段键名集合。
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case assetRef
        case archivePath
        case sha256
        case mimeType
        case sizeBytes
        case rawArchivePath
        case rawSha256
        case rawSizeBytes
    }
}

/// 封装方案包内可选打包桌面壁纸的完整性校验与视觉预览元数据。
public struct PresetWallpaperEntry: Codable, Sendable, Equatable {
    public let archivePath: String
    public let sha256: String
    public let mimeType: String
    public let sizeBytes: Int
    public let wallpaperTone: WallpaperTone?
    public let wallpaperLuminance: Double?
    public let dominantColor: String?

    /// 使用壁纸归档路径、SHA-256、MIME、体积及可选视觉色调元数据初始化壁纸条目。
    public init(
        archivePath: String,
        sha256: String,
        mimeType: String,
        sizeBytes: Int,
        wallpaperTone: WallpaperTone? = nil,
        wallpaperLuminance: Double? = nil,
        dominantColor: String? = nil
    ) {
        self.archivePath = archivePath
        self.sha256 = sha256
        self.mimeType = mimeType
        self.sizeBytes = sizeBytes
        self.wallpaperTone = wallpaperTone
        self.wallpaperLuminance = wallpaperLuminance
        self.dominantColor = dominantColor
    }

    /// 解码方案壁纸描述符并拒绝契约中未声明的额外字段。
    public init(from decoder: Decoder) throws {
        try PresetUnknownKeyGuard.assertNoUnknownKeys(from: decoder, allowed: Self.allowedKeyNames)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        archivePath = try container.decode(String.self, forKey: .archivePath)
        sha256 = try container.decode(String.self, forKey: .sha256)
        mimeType = try container.decode(String.self, forKey: .mimeType)
        sizeBytes = try container.decode(Int.self, forKey: .sizeBytes)
        wallpaperTone = try container.decodeIfPresent(WallpaperTone.self, forKey: .wallpaperTone)
        wallpaperLuminance = try container.decodeIfPresent(Double.self, forKey: .wallpaperLuminance)
        dominantColor = try container.decodeIfPresent(String.self, forKey: .dominantColor)
    }

    private static let allowedKeyNames: Set<String> = Set(CodingKeys.allCases.map(\.rawValue))

    /// 定义方案壁纸条目允许编解码的全部 JSON 字段键名集合。
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case archivePath
        case sha256
        case mimeType
        case sizeBytes
        case wallpaperTone
        case wallpaperLuminance
        case dominantColor
    }
}

/// 映射 .sdpreset 归档内唯一事实源 preset.json 的完整桌面方案包根模型。
public struct PresetBundle: Codable, Sendable, Equatable {
    public let schemaVersion: Int
    public let scope: PresetScope
    public var metadata: PresetMetadata
    public let layout: PresetLayout
    public let widgets: [PresetWidgetEntry]
    public let plugins: [PresetPluginEntry]
    public let assets: [PresetAssetEntry]
    public let wallpaper: PresetWallpaperEntry?

    /// 使用契约版本号、粒度、元数据、布局基线、组件、插件、资产与可选壁纸初始化方案包模型。
    public init(
        schemaVersion: Int = CoreConstants.presetSchemaVersionCurrent,
        scope: PresetScope,
        metadata: PresetMetadata,
        layout: PresetLayout,
        widgets: [PresetWidgetEntry],
        plugins: [PresetPluginEntry] = [],
        assets: [PresetAssetEntry] = [],
        wallpaper: PresetWallpaperEntry? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.scope = scope
        self.metadata = metadata
        self.layout = layout
        self.widgets = widgets
        self.plugins = plugins
        self.assets = assets
        self.wallpaper = wallpaper
    }

    /// 解码方案包根对象并校验无未知顶层字段及契约版本号为 1。
    public init(from decoder: Decoder) throws {
        try PresetUnknownKeyGuard.assertNoUnknownKeys(from: decoder, allowed: Self.allowedKeyNames)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int.self, forKey: .schemaVersion)
        guard version == CoreConstants.presetSchemaVersionCurrent else {
            throw DecodingError.dataCorruptedError(
                forKey: .schemaVersion,
                in: container,
                debugDescription: "Unsupported preset schemaVersion \(version)"
            )
        }
        schemaVersion = version
        scope = try container.decode(PresetScope.self, forKey: .scope)
        metadata = try container.decode(PresetMetadata.self, forKey: .metadata)
        layout = try container.decode(PresetLayout.self, forKey: .layout)
        widgets = try container.decode([PresetWidgetEntry].self, forKey: .widgets)
        plugins = try container.decode([PresetPluginEntry].self, forKey: .plugins)
        assets = try container.decode([PresetAssetEntry].self, forKey: .assets)
        wallpaper = try container.decode(PresetWallpaperEntry?.self, forKey: .wallpaper)
    }

    /// 编码方案包根对象并始终显式编码可空 wallpaper 键以满足契约必填要求。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(scope, forKey: .scope)
        try container.encode(metadata, forKey: .metadata)
        try container.encode(layout, forKey: .layout)
        try container.encode(widgets, forKey: .widgets)
        try container.encode(plugins, forKey: .plugins)
        try container.encode(assets, forKey: .assets)
        try container.encode(wallpaper, forKey: .wallpaper)
    }

    private static let allowedKeyNames: Set<String> = Set(CodingKeys.allCases.map(\.rawValue))

    /// 定义方案包根对象允许编解码的全部 JSON 字段键名集合。
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case schemaVersion
        case scope
        case metadata
        case layout
        case widgets
        case plugins
        case assets
        case wallpaper
    }
}

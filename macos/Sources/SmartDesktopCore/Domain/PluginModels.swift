// 定义 Rust 插件扩展体系的元数据、权限清单、工具链探测状态、信号帧与主题校验模型。
import Foundation

/// 标识 Rust 插件的构建形态：零外部依赖单文件编译或标准本地 Cargo 项目。
public enum PluginBuildKind: String, Codable, Sendable, CaseIterable, Equatable {
    case rustcSingle = "rustc_single"
    case cargo
}

/// 标识 Rust 插件的来源渠道：由 AI 自动生成编译或开发者手工放入本地目录。
public enum PluginSource: String, Codable, Sendable, CaseIterable, Equatable {
    case aiGenerated = "ai_generated"
    case local
}

/// 标识用户对编译后 Rust 插件可执行二进制的授权门禁状态。
public enum PluginApprovalState: String, Codable, Sendable, CaseIterable, Equatable {
    case pending
    case approved
    case rejected
}

/// 标识由 RustPluginHost 管理的 Rust 插件实时运行生命周期状态。
public enum PluginRuntimeStatus: String, Codable, Sendable, CaseIterable, Equatable {
    case pendingApproval = "pending_approval"
    case running
    case stopped
    case compileError = "compile_error"
    case runtimeError = "runtime_error"
}

/// 声明 Rust 插件在静态安全审计与人工授权卡片中公示的本地能力边界。
public struct PluginPermissions: Codable, Sendable, Equatable {
    public let readSystemMetrics: Bool
    public let readFilesystemPaths: [String]
    public let networkLocalhost: Bool
    public let spawnSubprocess: Bool

    /// 使用四类能力声明初始化 Rust 插件权限清单。
    public init(
        readSystemMetrics: Bool = false,
        readFilesystemPaths: [String] = [],
        networkLocalhost: Bool = false,
        spawnSubprocess: Bool = false
    ) {
        self.readSystemMetrics = readSystemMetrics
        self.readFilesystemPaths = readFilesystemPaths
        self.networkLocalhost = networkLocalhost
        self.spawnSubprocess = spawnSubprocess
    }
}

/// 标识当前生效的 Rust 工具链四级解析层级来源（内置离线、静默托管、自定义、系统或未就绪）。
public enum RustToolchainSource: String, Codable, Sendable, CaseIterable, Equatable {
    case bundled
    case managed
    case custom
    case system
    case none
}

/// 封装本机 Rust 工具链多级解析探测结果、来源层级、可选诊断信息、WASM 目标可用性与标准安装指引。
public struct RustToolchainStatus: Codable, Sendable, Equatable {
    public let available: Bool
    public let rustcPath: String?
    public let rustcVersion: String?
    public let cargoPath: String?
    public let cargoVersion: String?
    public let installHint: String
    public let checkedAt: Int64
    public let source: RustToolchainSource?
    public let diagnostic: String?
    public let wasmTargetAvailable: Bool?

    /// 使用可用状态、编译器路径版本、安装指引、探测时间戳及可选来源、诊断文本与 WASM 目标可用性初始化工具链状态。
    public init(
        available: Bool,
        rustcPath: String? = nil,
        rustcVersion: String? = nil,
        cargoPath: String? = nil,
        cargoVersion: String? = nil,
        installHint: String = CoreConstants.rustupInstallHint,
        checkedAt: Int64 = 0,
        source: RustToolchainSource? = nil,
        diagnostic: String? = nil,
        wasmTargetAvailable: Bool? = nil
    ) {
        self.available = available
        self.rustcPath = rustcPath
        self.rustcVersion = rustcVersion
        self.cargoPath = cargoPath
        self.cargoVersion = cargoVersion
        self.installHint = installHint
        self.checkedAt = checkedAt
        self.source = source
        self.diagnostic = diagnostic
        self.wasmTargetAvailable = wasmTargetAvailable
    }

    /// 构造表示本机未检测到可用 Rust 编译器时的标准不可用状态。
    public static func unavailable(
        checkedAt: Int64 = 0,
        source: RustToolchainSource? = nil,
        diagnostic: String? = nil,
        wasmTargetAvailable: Bool? = nil
    ) -> RustToolchainStatus {
        RustToolchainStatus(
            available: false,
            rustcPath: nil,
            rustcVersion: nil,
            cargoPath: nil,
            cargoVersion: nil,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: checkedAt,
            source: source,
            diagnostic: diagnostic,
            wasmTargetAvailable: wasmTargetAvailable
        )
    }

    /// 将工具链探测状态编码为显式保留全部必填可空键并按需附带可选字段的契约 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(available, forKey: .available)
        try container.encode(rustcPath, forKey: .rustcPath)
        try container.encode(rustcVersion, forKey: .rustcVersion)
        try container.encode(cargoPath, forKey: .cargoPath)
        try container.encode(cargoVersion, forKey: .cargoVersion)
        try container.encode(installHint, forKey: .installHint)
        try container.encode(checkedAt, forKey: .checkedAt)
        try container.encodeIfPresent(source, forKey: .source)
        try container.encodeIfPresent(diagnostic, forKey: .diagnostic)
        try container.encodeIfPresent(wasmTargetAvailable, forKey: .wasmTargetAvailable)
    }
}

/// 封装工具链四级解析后的完整可用状态以及便携 sysroot、链接器、WASM 目标状态与预编译 SDK 路径。
public struct ResolvedRustToolchain: Sendable, Equatable {
    public let status: RustToolchainStatus
    public let sysrootURL: URL?
    public let linkerURL: URL?
    public let sdkRlibURL: URL?
    public let sdkSourceURL: URL?
    public let abiURL: URL?
    public let wasmTargetAvailable: Bool
    public let wasmSdkRlibURL: URL?

    /// 使用工具链状态及可选便携 sysroot、链接器、预编译 SDK rlib、源码、ABI 清单与 WASM 产物地址初始化解析结果。
    public init(
        status: RustToolchainStatus,
        sysrootURL: URL? = nil,
        linkerURL: URL? = nil,
        sdkRlibURL: URL? = nil,
        sdkSourceURL: URL? = nil,
        abiURL: URL? = nil,
        wasmTargetAvailable: Bool = false,
        wasmSdkRlibURL: URL? = nil
    ) {
        self.status = status
        self.sysrootURL = sysrootURL
        self.linkerURL = linkerURL
        self.sdkRlibURL = sdkRlibURL
        self.sdkSourceURL = sdkSourceURL
        self.abiURL = abiURL
        self.wasmTargetAvailable = wasmTargetAvailable
        self.wasmSdkRlibURL = wasmSdkRlibURL
    }

    /// 返回当前解析工具链是否具备脱离系统 CLT 的完整便携 sysroot 与链接器驱动。
    public var isPortable: Bool {
        status.available && sysrootURL != nil && linkerURL != nil
    }
}

/// 映射插件目录 manifest.json 唯一真源文件的静态元数据契约模型。
public struct RustPluginManifest: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let description: String
    public let version: String
    public let buildKind: PluginBuildKind
    public let source: PluginSource
    public let topics: [String]
    public let permissions: PluginPermissions
    public let intervalMs: Int
    public let commands: [PluginCommandSpec]?
    public let configSchema: [PluginFieldSpec]?
    public let samplePayloads: [String: JSONObject]?
    public let executionEngine: PluginExecutionEngine?

    /// 使用插件静态元数据、声明主题、权限清单与可选指令、配置规格、样本载荷及执行引擎初始化插件清单模型。
    public init(
        id: String,
        name: String,
        description: String,
        version: String = CoreConstants.pluginDefaultVersion,
        buildKind: PluginBuildKind,
        source: PluginSource,
        topics: [String],
        permissions: PluginPermissions,
        intervalMs: Int = CoreConstants.pluginDefaultIntervalMs,
        commands: [PluginCommandSpec]? = nil,
        configSchema: [PluginFieldSpec]? = nil,
        samplePayloads: [String: JSONObject]? = nil,
        executionEngine: PluginExecutionEngine? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.version = version
        self.buildKind = buildKind
        self.source = source
        self.topics = topics
        self.permissions = permissions
        self.intervalMs = intervalMs
        self.commands = commands
        self.configSchema = configSchema
        self.samplePayloads = samplePayloads
        self.executionEngine = executionEngine
    }

    /// 返回附带更新后执行引擎字段的插件清单副本。
    public func withExecutionEngine(_ engine: PluginExecutionEngine) -> RustPluginManifest {
        RustPluginManifest(
            id: id,
            name: name,
            description: description,
            version: version,
            buildKind: buildKind,
            source: source,
            topics: topics,
            permissions: permissions,
            intervalMs: intervalMs,
            commands: commands,
            configSchema: configSchema,
            samplePayloads: samplePayloads,
            executionEngine: engine
        )
    }
}

/// 表示同步给画布与设置页的单个已注册 Rust 插件权威元数据与运行态摘要。
public struct RustPluginSummary: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let description: String
    public let version: String
    public let buildKind: PluginBuildKind
    public let source: PluginSource
    public let topics: [String]
    public let permissions: PluginPermissions
    public var intervalMs: Int
    public var approvalState: PluginApprovalState
    public var enabled: Bool
    public var status: PluginRuntimeStatus
    public var sourceHash: String
    public var sourcePreview: String?
    public var lastError: String?
    public var lastSignalAt: Int64?
    public let createdAt: Int64
    public var updatedAt: Int64
    public var protocolVersion: Int?
    public var commands: [PluginCommandSpec]?
    public var configSchema: [PluginFieldSpec]?
    public var config: JSONObject?
    public var snapshotCount: Int?
    public var samplePayloads: [String: JSONObject]?
    public var executionEngine: PluginExecutionEngine?

    /// 使用完整插件元数据、授权态、运行态、哈希摘要、时间戳及可选双向能力与执行引擎元数据初始化插件摘要模型。
    public init(
        id: String,
        name: String,
        description: String,
        version: String,
        buildKind: PluginBuildKind,
        source: PluginSource,
        topics: [String],
        permissions: PluginPermissions,
        intervalMs: Int,
        approvalState: PluginApprovalState,
        enabled: Bool,
        status: PluginRuntimeStatus,
        sourceHash: String,
        sourcePreview: String? = nil,
        lastError: String? = nil,
        lastSignalAt: Int64? = nil,
        createdAt: Int64,
        updatedAt: Int64,
        protocolVersion: Int? = nil,
        commands: [PluginCommandSpec]? = nil,
        configSchema: [PluginFieldSpec]? = nil,
        config: JSONObject? = nil,
        snapshotCount: Int? = nil,
        samplePayloads: [String: JSONObject]? = nil,
        executionEngine: PluginExecutionEngine? = nil
    ) {
        let normalized = PluginContractNormalizer.normalizeSummaryFields(
            id: id,
            name: name,
            description: description,
            version: version,
            permissions: permissions,
            intervalMs: intervalMs,
            sourcePreview: sourcePreview,
            lastError: lastError,
            commands: commands,
            configSchema: configSchema,
            snapshotCount: snapshotCount
        )
        self.id = id
        self.name = normalized.name
        self.description = normalized.description
        self.version = normalized.version
        self.buildKind = buildKind
        self.source = source
        self.topics = topics
        self.permissions = normalized.permissions
        self.intervalMs = normalized.intervalMs
        self.approvalState = approvalState
        self.enabled = enabled
        self.status = status
        self.sourceHash = sourceHash
        self.sourcePreview = normalized.sourcePreview
        self.lastError = normalized.lastError
        self.lastSignalAt = lastSignalAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.protocolVersion = protocolVersion
        self.commands = normalized.commands
        self.configSchema = normalized.configSchema
        self.config = config
        self.snapshotCount = normalized.snapshotCount
        self.samplePayloads = samplePayloads
        self.executionEngine = executionEngine
    }

    /// 将插件摘要编码为显式保留全部十八项必填键并按需附带可选 v2 与执行引擎键的契约 JSON 对象。
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(description, forKey: .description)
        try container.encode(version, forKey: .version)
        try container.encode(buildKind, forKey: .buildKind)
        try container.encode(source, forKey: .source)
        try container.encode(topics, forKey: .topics)
        try container.encode(permissions, forKey: .permissions)
        try container.encode(intervalMs, forKey: .intervalMs)
        try container.encode(approvalState, forKey: .approvalState)
        try container.encode(enabled, forKey: .enabled)
        try container.encode(status, forKey: .status)
        try container.encode(sourceHash, forKey: .sourceHash)
        try container.encode(sourcePreview, forKey: .sourcePreview)
        try container.encode(lastError, forKey: .lastError)
        try container.encode(lastSignalAt, forKey: .lastSignalAt)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encodeIfPresent(protocolVersion, forKey: .protocolVersion)
        try container.encodeIfPresent(commands, forKey: .commands)
        try container.encodeIfPresent(configSchema, forKey: .configSchema)
        try container.encodeIfPresent(config, forKey: .config)
        try container.encodeIfPresent(snapshotCount, forKey: .snapshotCount)
        try container.encodeIfPresent(samplePayloads, forKey: .samplePayloads)
        try container.encodeIfPresent(executionEngine, forKey: .executionEngine)
    }
}

/// 封装经 RustPluginHost 单一信任边界校验后的插件实时 NDJSON 遥测信号帧。
public struct PluginSignalData: Codable, Sendable, Equatable {
    public let topic: String
    public let data: JSONValue
    public let ts: Int64

    /// 使用插件信号主题、JSON 对象数据载荷与 Unix 毫秒时间戳初始化插件信号帧。
    public init(topic: String, data: JSONValue, ts: Int64) {
        self.topic = topic
        self.data = data
        self.ts = ts
    }

    /// 解码并校验插件信号帧的主题格式、JSON 对象载荷类型与非负毫秒时间戳。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedTopic = try container.decode(String.self, forKey: .topic)
        guard PluginSignalTopicValidator.isValidPluginSignalTopic(decodedTopic) else {
            throw DecodingError.dataCorruptedError(
                forKey: .topic,
                in: container,
                debugDescription: "Invalid PluginSignalTopic format"
            )
        }
        let decodedData = try container.decode(JSONValue.self, forKey: .data)
        guard case .object = decodedData else {
            throw DecodingError.dataCorruptedError(
                forKey: .data,
                in: container,
                debugDescription: "PluginSignalData.data must be a JSON object"
            )
        }
        let decodedTs = try container.decode(Int64.self, forKey: .ts)
        guard decodedTs >= 0 else {
            throw DecodingError.dataCorruptedError(
                forKey: .ts,
                in: container,
                debugDescription: "PluginSignalData.ts must be non-negative"
            )
        }
        topic = decodedTopic
        data = decodedData
        ts = decodedTs
    }
}

/// 封装通过 plugin.stateChanged 事件向画布推送的插件摘要列表与工具链状态负载。
public struct PluginStateChangedPayload: Codable, Sendable, Equatable {
    public let plugins: [RustPluginSummary]
    public let rustToolchain: RustToolchainStatus

    /// 使用最新插件摘要列表与本机 Rust 工具链状态初始化状态变更事件负载。
    public init(plugins: [RustPluginSummary], rustToolchain: RustToolchainStatus) {
        self.plugins = plugins
        self.rustToolchain = rustToolchain
    }
}

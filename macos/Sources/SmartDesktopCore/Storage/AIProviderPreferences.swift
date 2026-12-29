// 定义 AI 模型路由模式、订阅 CLI 种类、本地模型协议及可持久化 AI 偏好模型。
import Foundation

/// 标识 LLM 网关路由四类提供者时采用的调度与降级模式。
public enum LLMRouteMode: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case hybrid
    case cliOnly = "cli_only"
    case localOnly = "local_only"
    case cloudOnly = "cloud_only"

    /// 返回用于选择器与列表绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }
}

/// 标识本机零 API 费订阅代理 CLI 的优先提供者种类。
public enum CLIProviderKind: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case antigravity
    case codex

    /// 返回用于选择器与列表绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }
}

/// 标识本机离线大模型服务使用的 HTTP 接口协议类型。
public enum LocalLLMProtocol: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case ollama
    case openAICompatible = "openai_compatible"

    /// 返回用于选择器与列表绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }
}

/// 封装持久化在用户偏好中的 AI 路由与各模型通道非敏感配置，绝不存储任何 API Key。
public struct AIProviderPreferences: Codable, Sendable, Equatable {
    public var routeMode: LLMRouteMode
    public var primaryCLI: CLIProviderKind
    public var antigravityPath: String?
    public var antigravityModel: String?
    public var codexPath: String?
    public var codexModel: String?
    public var localProtocol: LocalLLMProtocol
    public var localBaseURL: String
    public var localModel: String
    public var geminiFastModel: String
    public var geminiProModel: String
    public var geminiImageModel: String

    /// 使用全量非敏感通道参数初始化 AI 模型偏好配置模型。
    public init(
        routeMode: LLMRouteMode = .hybrid,
        primaryCLI: CLIProviderKind = .antigravity,
        antigravityPath: String? = nil,
        antigravityModel: String? = nil,
        codexPath: String? = nil,
        codexModel: String? = nil,
        localProtocol: LocalLLMProtocol = .ollama,
        localBaseURL: String = CoreConstants.aiDefaultOllamaBaseURL,
        localModel: String = CoreConstants.aiDefaultLocalModel,
        geminiFastModel: String = CoreConstants.aiDefaultGeminiFastModel,
        geminiProModel: String = CoreConstants.aiDefaultGeminiProModel,
        geminiImageModel: String = CoreConstants.aiDefaultGeminiImageModel
    ) {
        self.routeMode = routeMode
        self.primaryCLI = primaryCLI
        self.antigravityPath = antigravityPath
        self.antigravityModel = antigravityModel
        self.codexPath = codexPath
        self.codexModel = codexModel
        self.localProtocol = localProtocol
        self.localBaseURL = localBaseURL
        self.localModel = localModel
        self.geminiFastModel = geminiFastModel
        self.geminiProModel = geminiProModel
        self.geminiImageModel = geminiImageModel
    }

    /// 兼容缺失新字段的历史 JSON 并为缺省项回填默认 AI 偏好配置。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.defaultPreferences
        routeMode = try container.decodeIfPresent(LLMRouteMode.self, forKey: .routeMode) ?? defaults.routeMode
        primaryCLI = try container.decodeIfPresent(CLIProviderKind.self, forKey: .primaryCLI) ?? defaults.primaryCLI
        antigravityPath = try container.decodeIfPresent(String.self, forKey: .antigravityPath)
        antigravityModel = try container.decodeIfPresent(String.self, forKey: .antigravityModel)
        codexPath = try container.decodeIfPresent(String.self, forKey: .codexPath)
        codexModel = try container.decodeIfPresent(String.self, forKey: .codexModel)
        localProtocol = try container.decodeIfPresent(LocalLLMProtocol.self, forKey: .localProtocol)
            ?? defaults.localProtocol
        localBaseURL = try container.decodeIfPresent(String.self, forKey: .localBaseURL) ?? defaults.localBaseURL
        localModel = try container.decodeIfPresent(String.self, forKey: .localModel) ?? defaults.localModel
        geminiFastModel = try container.decodeIfPresent(String.self, forKey: .geminiFastModel)
            ?? defaults.geminiFastModel
        geminiProModel = try container.decodeIfPresent(String.self, forKey: .geminiProModel)
            ?? defaults.geminiProModel
        geminiImageModel = try container.decodeIfPresent(String.self, forKey: .geminiImageModel)
            ?? defaults.geminiImageModel
    }

    /// 返回默认混合路由且优先使用 Antigravity CLI 的初始 AI 偏好配置。
    public static var defaultPreferences: AIProviderPreferences {
        AIProviderPreferences()
    }
}

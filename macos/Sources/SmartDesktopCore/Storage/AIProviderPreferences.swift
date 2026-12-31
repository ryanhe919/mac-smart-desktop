// 定义固定单选 AI 通道枚举、本地模型协议及兼容历史迁移的可持久化 AI 偏好模型。
import Foundation

/// 标识网关固定单选生效的四类 AI 模型与订阅代理通道。
public enum AIProviderChoice: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case antigravity
    case codex
    case local
    case gemini

    /// 返回用于选择器与列表绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }
}

/// 标识本机或自托管兼容大模型服务使用的四类 HTTP 接口协议类型。
public enum LocalLLMProtocol: String, Codable, Sendable, CaseIterable, Equatable, Identifiable {
    case ollama
    case openAICompatible = "openai_compatible"
    case openAIResponses = "openai_responses"
    case anthropicCompatible = "anthropic_compatible"

    /// 返回用于选择器与列表绑定的稳定唯一标识。
    public var id: String {
        rawValue
    }
}

/// 封装持久化在用户偏好中的固定 AI 通道与各通道非敏感配置，绝不存储任何 API Key。
public struct AIProviderPreferences: Codable, Sendable, Equatable {
    public var selectedProvider: AIProviderChoice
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

    /// 声明当前版本持久化编码与解码使用的规范字段键表。
    private enum CodingKeys: String, CodingKey {
        case selectedProvider
        case antigravityPath
        case antigravityModel
        case codexPath
        case codexModel
        case localProtocol
        case localBaseURL
        case localModel
        case geminiFastModel
        case geminiProModel
        case geminiImageModel
    }

    /// 声明历史版本状态库 JSON 迁移所需的已废弃路由字段键表。
    private enum LegacyCodingKeys: String, CodingKey {
        case routeMode
        case primaryCLI
    }

    /// 使用固定单选通道及全量非敏感通道参数初始化 AI 模型偏好配置模型。
    public init(
        selectedProvider: AIProviderChoice = .antigravity,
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
        self.selectedProvider = selectedProvider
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

    /// 兼容历史状态库中的旧路由字段并在解码时迁移为固定单选通道。
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.defaultPreferences
        if let decodedProvider = try container.decodeIfPresent(AIProviderChoice.self, forKey: .selectedProvider) {
            selectedProvider = decodedProvider
        } else {
            selectedProvider = Self.migrateLegacyProvider(from: decoder)
        }
        antigravityPath = try container.decodeIfPresent(String.self, forKey: .antigravityPath)
        antigravityModel = try container.decodeIfPresent(String.self, forKey: .antigravityModel)
        codexPath = try container.decodeIfPresent(String.self, forKey: .codexPath)
        codexModel = try container.decodeIfPresent(String.self, forKey: .codexModel)
        if let rawProtocol = try container.decodeIfPresent(String.self, forKey: .localProtocol),
           let decodedProtocol = LocalLLMProtocol(rawValue: rawProtocol) {
            localProtocol = decodedProtocol
        } else {
            localProtocol = defaults.localProtocol
        }
        localBaseURL = try container.decodeIfPresent(String.self, forKey: .localBaseURL) ?? defaults.localBaseURL
        localModel = try container.decodeIfPresent(String.self, forKey: .localModel) ?? defaults.localModel
        geminiFastModel = try container.decodeIfPresent(String.self, forKey: .geminiFastModel)
            ?? defaults.geminiFastModel
        geminiProModel = try container.decodeIfPresent(String.self, forKey: .geminiProModel)
            ?? defaults.geminiProModel
        geminiImageModel = try container.decodeIfPresent(String.self, forKey: .geminiImageModel)
            ?? defaults.geminiImageModel
    }

    /// 返回默认固定选用 Antigravity CLI 的初始 AI 偏好配置。
    public static var defaultPreferences: AIProviderPreferences {
        AIProviderPreferences()
    }

    /// 从历史 JSON 的 routeMode 与 primaryCLI 字段推断迁移后的固定单选通道。
    private static func migrateLegacyProvider(from decoder: Decoder) -> AIProviderChoice {
        guard let legacy = try? decoder.container(keyedBy: LegacyCodingKeys.self) else {
            return .antigravity
        }
        let legacyRoute = try? legacy.decodeIfPresent(String.self, forKey: .routeMode)
        let legacyPrimary = try? legacy.decodeIfPresent(String.self, forKey: .primaryCLI)
        if legacyRoute == CoreConstants.aiLegacyRouteLocalOnly {
            return .local
        }
        if legacyRoute == CoreConstants.aiLegacyRouteCloudOnly {
            return .gemini
        }
        return legacyPrimary == CoreConstants.aiLegacyPrimaryCodex ? .codex : .antigravity
    }
}

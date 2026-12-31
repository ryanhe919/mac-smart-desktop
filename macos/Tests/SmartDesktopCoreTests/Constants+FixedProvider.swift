// 扩展 CoreTestConstants 收口固定单选 AI 通道偏好迁移与编解码回归测试常量。
import Foundation

/// 扩展核心测试常量以管理历史路由 JSON 迁移矩阵与新字段编码校验样本。
extension CoreTestConstants {
    static let fixedProviderExpectedCaseCount: Int = 4 // 固定单选 AI 通道枚举预期总数
    static let localProtocolExpectedCaseCount: Int = 4 // 本地及自托管兼容模型协议枚举预期总数
    static let unknownLocalProtocolJSON: String = """
    {"selectedProvider":"local","localProtocol":"legacy_unknown_v0","localModel":"qwen3:8b"}
    """ // 含未知历史 localProtocol 字符串应安全回退为 ollama 的 JSON 样本
    static let fixedProviderFieldKey: String = "selectedProvider" // 新版固定单选通道持久化 JSON 键名
    static let legacyRouteModeFieldKey: String = "routeMode" // 已废弃历史路由模式 JSON 键名
    static let legacyPrimaryCLIFieldKey: String = "primaryCLI" // 已废弃历史首选 CLI JSON 键名
    static let customAntigravityPath: String = "/opt/homebrew/bin/agy" // 往返编码测试使用的 Antigravity 自定义路径
    static let customAntigravityModel: String = "gemini-2.5-pro" // 往返编码测试使用的 Antigravity 模型覆写名
    static let customCodexPath: String = "/opt/homebrew/bin/codex" // 往返编码测试使用的 Codex 自定义路径
    static let customCodexModel: String = "gpt-5.3-codex" // 往返编码测试使用的 Codex 模型覆写名
    static let customLocalBaseURL: String = "http://127.0.0.1:8080/v1" // 往返编码测试使用的本机 OpenAI 兼容端点地址
    static let customLocalModel: String = "qwen3-coder:14b" // 往返编码测试使用的本机模型名称
    static let customGeminiFastModel: String = "gemini-2.5-flash-lite" // 往返编码测试使用的云端轻量模型名称
    static let customGeminiProModel: String = "gemini-2.5-pro-exp" // 往返编码测试使用的云端主力模型名称
    static let customGeminiImageModel: String = "gemini-3-pro-image-preview" // 往返编码测试使用的云端生图模型名称

    static let legacyLocalOnlyJSON: String = """
    {"routeMode":"local_only","primaryCLI":"codex","localModel":"llama3.2:latest"}
    """ // 历史仅本地模式且附带 codex 首选字段的 JSON 迁移样本
    static let legacyCloudOnlyJSON: String = """
    {"routeMode":"cloud_only","primaryCLI":"codex","geminiProModel":"gemini-2.5-pro"}
    """ // 历史仅云端模式 JSON 迁移样本
    static let legacyCLIOnlyCodexJSON: String = """
    {"routeMode":"cli_only","primaryCLI":"codex"}
    """ // 历史 cli_only 且首选 codex 的 JSON 迁移样本
    static let legacyHybridCodexJSON: String = """
    {"routeMode":"hybrid","primaryCLI":"codex"}
    """ // 历史 hybrid 且首选 codex 的 JSON 迁移样本
    static let legacyCLIOnlyAgyJSON: String = """
    {"routeMode":"cli_only","primaryCLI":"antigravity"}
    """ // 历史 cli_only 且首选 antigravity 的 JSON 迁移样本
    static let legacyHybridDefaultJSON: String = """
    {"routeMode":"hybrid"}
    """ // 历史 hybrid 且缺失 primaryCLI 的 JSON 迁移样本
    static let explicitSelectedOverridesLegacyJSON: String = """
    {"selectedProvider":"codex","routeMode":"local_only","primaryCLI":"antigravity"}
    """ // 同时存在新旧字段时优先采纳 selectedProvider 的 JSON 样本
    static let legacyLocalModelOverride: String = "llama3.2:latest" // 历史仅本地迁移样本保留的本地模型名
}

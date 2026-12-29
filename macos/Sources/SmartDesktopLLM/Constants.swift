// 定义 SmartDesktopLLM 双模型网关模块的基础端点与超时重试常量。
import Foundation

/// 双模型网关模块使用的统一常量集合。
public enum LLMConstants {
    public static let geminiBaseURL: String = "https://generativelanguage.googleapis.com/v1beta/models" // Gemini 接口根地址
    public static let defaultGeminiFastModel: String = "gemini-2.5-flash" // 默认轻量规划与摘要云端模型
    public static let defaultGeminiProModel: String = "gemini-2.5-pro" // 默认高质量生成式组件云端模型
    public static let defaultOllamaBaseURL: String = "http://127.0.0.1:11434" // 默认本机 Ollama 服务根地址
    public static let keychainServiceName: String = "com.smartdesktop.app.llm" // 存储模型凭据的 Keychain 服务名
    public static let defaultRequestTimeoutSeconds: TimeInterval = 30.0 // 单次模型推理请求超时秒数
    public static let maxSchemaRetryCount: Int = 1 // Schema 结构化解析失败后的最大重试次数
    public static let maxSandboxAuditRetryCount: Int = 2 // 沙箱静态安全审计未通过时的最大自修正轮次
}

// 实现直连 Google AI Studio 的 GeminiAPIProvider，凭据仅从 Keychain 读取并经请求头发送。
import Foundation
import SmartDesktopCore

/// 通过 Google AI Studio REST 接口提供 Flash 与 Pro 双档云端推理能力的模型提供者。
public struct GeminiAPIProvider: LLMProvider {
    public let id: String = LLMConstants.providerIdGemini
    public let displayName: String = LLMConstants.providerNameGemini

    let credentialStore: any CredentialStoring
    private let fastModel: String
    private let proModel: String
    let imageModel: String
    let baseURL: String
    let transport: any HTTPTransportProtocol
    let clock: any ClockProtocol

    /// 使用凭据存储、三档模型配置与可注入 HTTP 传输初始化 Gemini 云端通道。
    public init(
        credentialStore: any CredentialStoring = KeychainCredentialStore(),
        fastModel: String = CoreConstants.aiDefaultGeminiFastModel,
        proModel: String = CoreConstants.aiDefaultGeminiProModel,
        imageModel: String = CoreConstants.aiDefaultGeminiImageModel,
        baseURL: String = LLMConstants.geminiBaseURL,
        transport: any HTTPTransportProtocol = URLSessionHTTPTransport(),
        clock: any ClockProtocol = SystemClock()
    ) {
        self.credentialStore = credentialStore
        self.fastModel = fastModel
        self.proModel = proModel
        self.imageModel = imageModel
        self.baseURL = baseURL
        self.transport = transport
        self.clock = clock
    }

    /// 按任务档位选取 Flash 或 Pro 模型，经 x-goog-api-key 请求头发起结构化 JSON 补全。
    public func complete(_ request: LLMRequest) async throws -> LLMResponse {
        let apiKey = try loadValidatedAPIKey()
        let model = selectModel(for: request)
        let urlRequest = try makeGenerateRequest(request, model: model, apiKey: apiKey)
        let startMs = clock.nowTimestampMs()
        let response = try await sendRequest(urlRequest)
        let content = try parseGeneratedText(from: response.data)
        let latencyMs = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: clock.nowTimestampMs())
        return LLMResponse(providerId: id, modelName: model, content: content, latencyMs: latencyMs)
    }

    /// 校验 Keychain API Key 是否已配置并通过零 Token 模型元数据接口探测云端连通性。
    public func healthCheck() async -> ProviderHealth {
        guard let apiKey = try? credentialStore.loadGeminiAPIKey()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !apiKey.isEmpty
        else {
            return ProviderHealth(
                id: id,
                displayName: displayName,
                status: .misconfigured,
                detail: LLMConstants.healthDetailAPIKeyMissing
            )
        }
        guard let url = URL(string: "\(trimmedBaseURL)/\(fastModel)") else {
            return ProviderHealth(
                id: id,
                displayName: displayName,
                status: .misconfigured,
                detail: "Gemini 模型端点配置无效"
            )
        }
        var request = URLRequest(url: url)
        request.httpMethod = LLMConstants.httpMethodGET
        request.timeoutInterval = LLMConstants.healthCheckTimeoutSeconds
        request.setValue(apiKey, forHTTPHeaderField: LLMConstants.headerGeminiAPIKey)
        do {
            let response = try await transport.send(request)
            return mapHealthStatus(for: response.statusCode)
        } catch {
            return ProviderHealth(
                id: id,
                displayName: displayName,
                status: .unavailable,
                detail: error.localizedDescription
            )
        }
    }

    /// 按任务类型选择 Flash 轻量模型、Pro 高质量生成模型或云端壁纸生图模型。
    public func selectModel(for request: LLMRequest) -> String {
        if let override = request.preferredModel?.trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            return override
        }
        switch request.taskKind {
        case .widgetSandboxCodeGen, .rustPluginCodeGen:
            return proModel.trimmingCharacters(in: .whitespacesAndNewlines)
        case .wallpaperImageGen:
            return imageModel.trimmingCharacters(in: .whitespacesAndNewlines)
        case .contextSummarize, .layoutPlan, .widgetSchemaGen, .visualReview, .agentStep:
            return fastModel.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// 从凭据库读取并校验非空的 Google AI Studio API Key。
    func loadValidatedAPIKey() throws -> String {
        let key = try credentialStore.loadGeminiAPIKey()?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let key, !key.isEmpty else {
            throw SmartDesktopError.llmUnavailable("Google AI Studio API Key is not configured")
        }
        return key
    }

    /// 构造带 x-goog-api-key 请求头与 application/json 输出配置的 Gemini 请求。
    private func makeGenerateRequest(
        _ request: LLMRequest,
        model: String,
        apiKey: String
    ) throws -> URLRequest {
        guard let url = URL(string: "\(trimmedBaseURL)/\(model)\(LLMConstants.geminiGenerateSuffix)") else {
            throw SmartDesktopError.llmUnavailable("Invalid Gemini API model URL")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = LLMConstants.httpMethodPOST
        urlRequest.timeoutInterval = request.timeoutSeconds
        urlRequest.setValue(LLMConstants.contentTypeJSON, forHTTPHeaderField: LLMConstants.headerContentType)
        urlRequest.setValue(apiKey, forHTTPHeaderField: LLMConstants.headerGeminiAPIKey)
        var userParts = [GeminiPart(text: request.userPrompt)]
        for attachment in request.attachments {
            let inline = GeminiInlineData(
                mimeType: attachment.mimeType,
                data: attachment.data.base64EncodedString()
            )
            userParts.append(GeminiPart(inlineData: inline))
        }
        let body = GeminiGenerateRequest(
            systemInstruction: GeminiContent(parts: [GeminiPart(text: request.systemPrompt)]),
            contents: [GeminiContent(parts: userParts)],
            generationConfig: GeminiGenerationConfig(
                responseMimeType: LLMConstants.contentTypeJSON,
                temperature: LLMConstants.temperature(for: request.taskKind)
            )
        )
        urlRequest.httpBody = try JSONEncoder().encode(body)
        return urlRequest
    }

    /// 发送网络请求并将认证、限流与网络故障转换为不含密钥的安全领域错误。
    func sendRequest(_ urlRequest: URLRequest) async throws -> HTTPResponsePayload {
        let response: HTTPResponsePayload
        do {
            response = try await transport.send(urlRequest)
        } catch let error as SmartDesktopError {
            throw error
        } catch {
            throw SmartDesktopError.llmUnavailable("Gemini API request failed: \(error.localizedDescription)")
        }
        if response.statusCode == LLMConstants.httpStatusUnauthorized
            || response.statusCode == LLMConstants.httpStatusForbidden {
            throw SmartDesktopError.llmUnavailable("Gemini API authentication rejected")
        }
        if response.statusCode == LLMConstants.httpStatusRateLimited {
            throw SmartDesktopError.llmUnavailable("Gemini API rate limit exceeded")
        }
        let successRange = LLMConstants.httpSuccessMinStatus ... LLMConstants.httpSuccessMaxStatus
        guard successRange.contains(response.statusCode) else {
            throw SmartDesktopError.llmUnavailable("Gemini API returned HTTP \(response.statusCode)")
        }
        return response
    }

    /// 从 Gemini generateContent 响应候选分片中拼接并清洗结构化文本结果。
    private func parseGeneratedText(from data: Data) throws -> String {
        guard let decoded = try? JSONDecoder().decode(GeminiGenerateResponse.self, from: data) else {
            throw SmartDesktopError.llmInvalidOutput("Failed decoding Gemini API response JSON")
        }
        let joined = decoded.candidates?
            .first?
            .content?
            .parts?
            .compactMap(\.text)
            .joined(separator: "\n") ?? ""
        let cleaned = LLMProviderSupport.stripCodeFences(from: joined)
        guard !cleaned.isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Gemini API returned empty candidate text")
        }
        return cleaned
    }

    /// 将元数据探测接口返回状态码映射为设置页通道健康状态模型。
    private func mapHealthStatus(for statusCode: Int) -> ProviderHealth {
        if (LLMConstants.httpSuccessMinStatus ... LLMConstants.httpSuccessMaxStatus).contains(statusCode) {
            return ProviderHealth(
                id: id,
                displayName: displayName,
                status: .ready,
                detail: "\(LLMConstants.healthDetailReadyPrefix) · \(fastModel)"
            )
        }
        if statusCode == LLMConstants.httpStatusUnauthorized || statusCode == LLMConstants.httpStatusForbidden {
            return ProviderHealth(
                id: id,
                displayName: displayName,
                status: .misconfigured,
                detail: LLMConstants.healthDetailAPIKeyInvalid
            )
        }
        return ProviderHealth(
            id: id,
            displayName: displayName,
            status: .unavailable,
            detail: "HTTP \(statusCode)"
        )
    }

    /// 返回去除尾部斜杠的规范化 Gemini 根地址。
    var trimmedBaseURL: String {
        baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
    }
}

/// 编码 Gemini generateContent 请求载荷结构。
private struct GeminiGenerateRequest: Encodable {
    let systemInstruction: GeminiContent
    let contents: [GeminiContent]
    let generationConfig: GeminiGenerationConfig
}

/// 编码 Gemini 对话与系统指令内容块结构。
private struct GeminiContent: Encodable {
    let parts: [GeminiPart]
}

/// 编码 Gemini 多模态内联图像数据分片结构。
private struct GeminiInlineData: Encodable {
    let mimeType: String
    let data: String
}

/// 编码 Gemini 单条文本或多模态内联图像分片结构。
private struct GeminiPart: Encodable {
    let text: String?
    let inlineData: GeminiInlineData?

    /// 使用纯文本内容初始化文本分片。
    init(text: String) {
        self.text = text
        inlineData = nil
    }

    /// 使用内联多模态图像载荷初始化图像分片。
    init(inlineData: GeminiInlineData) {
        text = nil
        self.inlineData = inlineData
    }
}

/// 编码 Gemini 输出 MIME 类型与采样温度配置结构。
private struct GeminiGenerationConfig: Encodable {
    let responseMimeType: String
    let temperature: Double
}

/// 解码 Gemini generateContent 响应体候选结果。
private struct GeminiGenerateResponse: Decodable {
    let candidates: [Candidate]?

    /// 表示单条生成候选结构。
    struct Candidate: Decodable {
        let content: Content?
    }

    /// 表示候选回复内容分片数组容器。
    struct Content: Decodable {
        let parts: [Part]?
    }

    /// 表示单条可选文本分片。
    struct Part: Decodable {
        let text: String?
    }
}

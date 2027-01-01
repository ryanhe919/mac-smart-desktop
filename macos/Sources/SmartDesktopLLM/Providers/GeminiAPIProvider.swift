// 实现直连 Google AI Studio 的 GeminiAPIProvider，支持流式 SSE 思考分离与 HTTP 400 降级重试。
import Foundation
import SmartDesktopCore

/// 通过 Google AI Studio REST 与 SSE 接口提供云端推理及思考流分离的模型提供者。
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

    /// 按任务档位选取 Flash 或 Pro 模型，经 x-goog-api-key 请求头发起非流式结构化补全。
    public func complete(_ request: LLMRequest) async throws -> LLMResponse {
        try await executeCompletion(request, onStreamEvent: nil)
    }

    /// 在提供流式回调时通过 streamGenerateContent SSE 实时分离思考分片与结构化正文。
    public func complete(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse {
        try await executeCompletion(request, onStreamEvent: onStreamEvent)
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

    /// 统一调度 Gemini 流式与非流式调用并在 agentStep 遭遇 HTTP 400 时剔除 thinkingConfig 静默重试。
    private func executeCompletion(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse {
        let apiKey = try loadValidatedAPIKey()
        let model = selectModel(for: request)
        let streaming = onStreamEvent != nil
        let wantThoughts = request.taskKind == .agentStep
        let startMs = clock.nowTimestampMs()
        let parsed = try await executeWithThinkingFallback(
            request: request,
            model: model,
            apiKey: apiKey,
            streaming: streaming,
            includeThoughts: wantThoughts,
            onStreamEvent: onStreamEvent
        )
        let cleaned = LLMProviderSupport.stripCodeFences(from: parsed.content)
        guard !cleaned.isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Gemini API returned empty candidate text")
        }
        let latencyMs = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: clock.nowTimestampMs())
        return LLMResponse(
            providerId: id,
            modelName: model,
            content: cleaned,
            latencyMs: latencyMs,
            thinking: parsed.thinking
        )
    }

    /// 执行单次 Gemini 请求并在启用 thinkingConfig 收到 HTTP 400 时去掉该配置静默重试一次。
    private func executeWithThinkingFallback(
        request: LLMRequest,
        model: String,
        apiKey: String,
        streaming: Bool,
        includeThoughts: Bool,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> ParsedThinkingContent {
        let primaryReq = try makeGenerateRequest(
            request,
            model: model,
            apiKey: apiKey,
            streaming: streaming,
            includeThoughts: includeThoughts
        )
        let primary = try await performTransport(primaryReq, onStreamEvent: onStreamEvent)
        if includeThoughts, primary.response.statusCode == LLMConstants.httpStatusBadRequest {
            try Task.checkCancellation()
            let fallbackReq = try makeGenerateRequest(
                request,
                model: model,
                apiKey: apiKey,
                streaming: streaming,
                includeThoughts: false
            )
            let fallback = try await performTransport(fallbackReq, onStreamEvent: onStreamEvent)
            try validateGeminiStatus(fallback.response)
            return try finalizeGeminiOutput(fallback.response, accumulator: fallback.accumulator)
        }
        try validateGeminiStatus(primary.response)
        return try finalizeGeminiOutput(primary.response, accumulator: primary.accumulator)
    }

    /// 按是否提供流式回调选择流式 SSE 或普通 HTTP 发送请求并返回原始响应与汇聚器。
    private func performTransport(
        _ urlRequest: URLRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> (response: HTTPResponsePayload, accumulator: HTTPStreamAccumulator?) {
        do {
            if let onStreamEvent {
                let accumulator = HTTPStreamAccumulator(format: .gemini, onEvent: onStreamEvent)
                let response = try await transport.sendStreaming(urlRequest) { accumulator.ingestLine($0) }
                return (response, accumulator)
            }
            let response = try await transport.send(urlRequest)
            return (response, nil)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
            throw CancellationError()
        } catch let error as SmartDesktopError {
            throw error
        } catch {
            throw SmartDesktopError.llmUnavailable("Gemini API request failed: \(error.localizedDescription)")
        }
    }

    /// 终结 Gemini 响应解析并严格分离 thought 分片与结构化正文。
    private func finalizeGeminiOutput(
        _ response: HTTPResponsePayload,
        accumulator: HTTPStreamAccumulator?
    ) throws -> ParsedThinkingContent {
        if let accumulator {
            guard let parsed = accumulator.finalize(fallbackData: response.data) else {
                throw SmartDesktopError.llmInvalidOutput("Failed decoding Gemini API response JSON")
            }
            return parsed
        }
        guard let parsed = HTTPResponseThinkingParser.parse(format: .gemini, data: response.data) else {
            throw SmartDesktopError.llmInvalidOutput("Failed decoding Gemini API response JSON")
        }
        return parsed
    }

    /// 构造带 x-goog-api-key 请求头、可选 SSE 后缀与可选 thinkingConfig 的 Gemini 请求。
    private func makeGenerateRequest(
        _ request: LLMRequest,
        model: String,
        apiKey: String,
        streaming: Bool,
        includeThoughts: Bool
    ) throws -> URLRequest {
        let suffix = streaming ? LLMConstants.geminiStreamGenerateSuffix : LLMConstants.geminiGenerateSuffix
        guard let url = URL(string: "\(trimmedBaseURL)/\(model)\(suffix)") else {
            throw SmartDesktopError.llmUnavailable("Invalid Gemini API model URL")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = LLMConstants.httpMethodPOST
        urlRequest.timeoutInterval = LLMConstants.resolvedHTTPTimeout(for: request.timeoutSeconds)
        urlRequest.setValue(LLMConstants.contentTypeJSON, forHTTPHeaderField: LLMConstants.headerContentType)
        urlRequest.setValue(apiKey, forHTTPHeaderField: LLMConstants.headerGeminiAPIKey)
        if streaming {
            urlRequest.setValue(LLMConstants.contentTypeEventStream, forHTTPHeaderField: LLMConstants.headerAccept)
        }
        var userParts = [GeminiPart(text: request.userPrompt)]
        for attachment in request.attachments {
            let inline = GeminiInlineData(
                mimeType: attachment.mimeType,
                data: attachment.data.base64EncodedString()
            )
            userParts.append(GeminiPart(inlineData: inline))
        }
        let thinkingConfig = includeThoughts ? GeminiThinkingConfig(includeThoughts: true) : nil
        let body = GeminiGenerateRequest(
            systemInstruction: GeminiContent(parts: [GeminiPart(text: request.systemPrompt)]),
            contents: [GeminiContent(parts: userParts)],
            generationConfig: GeminiGenerationConfig(
                responseMimeType: LLMConstants.contentTypeJSON,
                temperature: LLMConstants.temperature(for: request.taskKind),
                thinkingConfig: thinkingConfig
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
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
            throw CancellationError()
        } catch let error as SmartDesktopError {
            throw error
        } catch {
            throw SmartDesktopError.llmUnavailable("Gemini API request failed: \(error.localizedDescription)")
        }
        try validateGeminiStatus(response)
        return response
    }

    /// 将 Gemini 非 2xx 状态码转换为不含密钥的安全领域错误。
    private func validateGeminiStatus(_ response: HTTPResponsePayload) throws {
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

/// 编码 Gemini 请求返回推理思考分片的 thinkingConfig 结构。
private struct GeminiThinkingConfig: Encodable {
    let includeThoughts: Bool
}

/// 编码 Gemini 输出 MIME 类型、采样温度与可选思考配置结构。
private struct GeminiGenerationConfig: Encodable {
    let responseMimeType: String
    let temperature: Double
    let thinkingConfig: GeminiThinkingConfig?
}

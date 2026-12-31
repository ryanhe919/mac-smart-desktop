// 实现支持 Ollama 原生协议与 OpenAI 兼容本地服务端点的离线模型通道。
import Foundation
import SmartDesktopCore

/// 对接本机 Ollama 或 OpenAI 兼容推理服务的本地离线 LLMProvider 实现。
public struct LocalLLMProvider: LLMProvider {
    public let id: String = LLMConstants.providerIdLocal

    private let protocolKind: LocalLLMProtocol
    private let baseURL: String
    private let modelName: String
    private let transport: any HTTPTransportProtocol
    private let clock: any ClockProtocol

    /// 返回当前本地模型协议对应的中文通道展示名称。
    public var displayName: String {
        switch protocolKind {
        case .ollama:
            LLMConstants.providerNameLocalOllama
        case .openAICompatible:
            LLMConstants.providerNameLocalOpenAI
        }
    }

    /// 使用本地协议类型、基础地址、目标模型名及可注入 HTTP 传输初始化本地通道。
    public init(
        protocolKind: LocalLLMProtocol = .ollama,
        baseURL: String = CoreConstants.aiDefaultOllamaBaseURL,
        modelName: String = CoreConstants.aiDefaultLocalModel,
        transport: any HTTPTransportProtocol = URLSessionHTTPTransport(),
        clock: any ClockProtocol = SystemClock()
    ) {
        self.protocolKind = protocolKind
        self.baseURL = baseURL
        self.modelName = modelName
        self.transport = transport
        self.clock = clock
    }

    /// 按当前协议向本地服务发起非流式结构化补全请求并返回生成文本。
    public func complete(_ request: LLMRequest) async throws -> LLMResponse {
        let targetModel = resolvedModel(for: request)
        guard !targetModel.isEmpty else {
            throw SmartDesktopError.llmUnavailable("Local LLM model name is not configured")
        }
        let startMs = clock.nowTimestampMs()
        let urlRequest = try makeCompletionRequest(request, model: targetModel)
        let response = try await performRequest(urlRequest)
        let content = try parseCompletionContent(from: response.data)
        let latencyMs = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: clock.nowTimestampMs())
        return LLMResponse(
            providerId: id,
            modelName: targetModel,
            content: content,
            latencyMs: latencyMs
        )
    }

    /// 拉取本机 Ollama 或 OpenAI 兼容服务当前已安装的模型标识列表。
    public func listModels() async throws -> [String] {
        let endpoint = try makeEndpointURL(forModels: true)
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = LLMConstants.httpMethodGET
        urlRequest.timeoutInterval = LLMConstants.healthCheckTimeoutSeconds
        let response = try await performRequest(urlRequest)
        let decoder = JSONDecoder()
        switch protocolKind {
        case .ollama:
            let decoded = try decoder.decode(OllamaTagsResponse.self, from: response.data)
            return decoded.models.map(\.name).sorted()
        case .openAICompatible:
            let decoded = try decoder.decode(OpenAIModelsResponse.self, from: response.data)
            return decoded.data.map(\.id).sorted()
        }
    }

    /// 通过拉取本地模型列表实时检测本地服务在线状态与当前所选模型就绪度。
    public func healthCheck() async -> ProviderHealth {
        do {
            let models = try await listModels()
            guard !models.isEmpty else {
                return ProviderHealth(
                    id: id,
                    displayName: displayName,
                    status: .misconfigured,
                    detail: LLMConstants.healthDetailNoLocalModels
                )
            }
            let configured = modelName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard isConfiguredModelInstalled(configured, in: models) else {
                let preview = models.prefix(LLMConstants.localHealthPreviewModelLimit).joined(separator: ", ")
                let detail = String(format: LLMConstants.healthDetailModelMissingFormat, configured, preview)
                return ProviderHealth(id: id, displayName: displayName, status: .misconfigured, detail: detail)
            }
            let detail = "\(LLMConstants.healthDetailReadyPrefix) · \(models.count) 个模型"
            return ProviderHealth(id: id, displayName: displayName, status: .ready, detail: detail)
        } catch let error as SmartDesktopError {
            return ProviderHealth(id: id, displayName: displayName, status: .unavailable, detail: error.userMessage)
        } catch {
            return ProviderHealth(
                id: id,
                displayName: displayName,
                status: .unavailable,
                detail: error.localizedDescription
            )
        }
    }

    /// 构造适配当前本地协议及可选多模态图像附件的对话补全 POST 请求对象。
    private func makeCompletionRequest(_ request: LLMRequest, model: String) throws -> URLRequest {
        let endpoint = try makeEndpointURL(forModels: false)
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = LLMConstants.httpMethodPOST
        urlRequest.timeoutInterval = request.timeoutSeconds
        urlRequest.setValue(LLMConstants.contentTypeJSON, forHTTPHeaderField: LLMConstants.headerContentType)
        let encoder = JSONEncoder()
        switch protocolKind {
        case .ollama:
            urlRequest.httpBody = try encodeOllamaBody(request: request, model: model, encoder: encoder)
        case .openAICompatible:
            urlRequest.httpBody = try encodeOpenAIBody(request: request, model: model, encoder: encoder)
        }
        return urlRequest
    }

    /// 按 Ollama 协议编码对话请求体并在附带图像时写入 user.images Base64 数组。
    private func encodeOllamaBody(
        request: LLMRequest,
        model: String,
        encoder: JSONEncoder
    ) throws -> Data {
        let base64Images = request.attachments.isEmpty
            ? nil
            : request.attachments.map { $0.data.base64EncodedString() }
        let messages = [
            OllamaChatMessage(role: LLMConstants.localRoleSystem, content: request.systemPrompt, images: nil),
            OllamaChatMessage(role: LLMConstants.localRoleUser, content: request.userPrompt, images: base64Images),
        ]
        let payload = OllamaChatRequest(
            model: model,
            messages: messages,
            stream: false,
            format: request.jsonSchema == nil ? nil : LLMConstants.ollamaFormatJSON,
            options: OllamaChatOptions(temperature: LLMConstants.temperature(for: request.taskKind))
        )
        return try encoder.encode(payload)
    }

    /// 按 OpenAI 兼容协议编码纯文本或多模态 content blocks 对话请求体。
    private func encodeOpenAIBody(
        request: LLMRequest,
        model: String,
        encoder: JSONEncoder
    ) throws -> Data {
        let format = request.jsonSchema == nil
            ? nil
            : OpenAIResponseFormat(type: LLMConstants.openAIResponseFormatJSON)
        let userContent = buildOpenAIUserContent(request: request)
        let messages = [
            OpenAIChatMessage(role: LLMConstants.localRoleSystem, content: .text(request.systemPrompt)),
            OpenAIChatMessage(role: LLMConstants.localRoleUser, content: userContent),
        ]
        let payload = OpenAIChatRequest(
            model: model,
            messages: messages,
            temperature: LLMConstants.temperature(for: request.taskKind),
            responseFormat: format
        )
        return try encoder.encode(payload)
    }

    /// 根据是否存在图像附件生成 OpenAI 纯文本或多模态分片消息内容。
    private func buildOpenAIUserContent(request: LLMRequest) -> OpenAIMessageContent {
        guard !request.attachments.isEmpty else {
            return .text(request.userPrompt)
        }
        var blocks = [OpenAIContentPart.text(request.userPrompt)]
        for attachment in request.attachments {
            let dataURI = "data:\(attachment.mimeType);base64,\(attachment.data.base64EncodedString())"
            blocks.append(.imageURL(dataURI))
        }
        return .parts(blocks)
    }

    /// 发起 HTTP 请求并统一拦截连接失败与非 2xx 响应状态码。
    private func performRequest(_ request: URLRequest) async throws -> HTTPResponsePayload {
        let response: HTTPResponsePayload
        do {
            response = try await transport.send(request)
        } catch let error as SmartDesktopError {
            throw error
        } catch {
            throw SmartDesktopError.llmUnavailable("Local LLM request failed: \(error.localizedDescription)")
        }
        let successRange = LLMConstants.httpSuccessMinStatus ... LLMConstants.httpSuccessMaxStatus
        guard successRange.contains(response.statusCode) else {
            if let detail = extractErrorDetail(from: response.data) {
                throw SmartDesktopError.llmUnavailable("Local LLM returned HTTP \(response.statusCode): \(detail)")
            }
            throw SmartDesktopError.llmUnavailable("Local LLM returned HTTP \(response.statusCode)")
        }
        return response
    }

    /// 核验当前配置的模型是否已安装，Ollama 协议额外兼容匹配带 :latest 后缀的条目。
    private func isConfiguredModelInstalled(_ configuredModel: String, in models: [String]) -> Bool {
        guard !configuredModel.isEmpty else {
            return false
        }
        if models.contains(configuredModel) {
            return true
        }
        guard protocolKind == .ollama, !configuredModel.contains(":") else {
            return false
        }
        return models.contains(configuredModel + LLMConstants.localModelLatestSuffix)
    }

    /// 从本地服务非 2xx 响应 JSON 中提取并截断可读的错误正文。
    private func extractErrorDetail(from data: Data) -> String? {
        guard !data.isEmpty,
              let envelope = try? JSONDecoder().decode(LocalLLMErrorEnvelope.self, from: data),
              let rawMessage = envelope.message else {
            return nil
        }
        let trimmed = rawMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        return String(trimmed.prefix(LLMConstants.maxLocalErrorDetailLength))
    }

    /// 按当前协议解码补全响应体并提取净输出内容文本。
    private func parseCompletionContent(from data: Data) throws -> String {
        let decoder = JSONDecoder()
        let rawText: String?
        switch protocolKind {
        case .ollama:
            let decoded = try? decoder.decode(OllamaChatResponse.self, from: data)
            rawText = decoded?.message?.content
        case .openAICompatible:
            let decoded = try? decoder.decode(OpenAIChatResponse.self, from: data)
            rawText = decoded?.choices.first?.message.content
        }
        guard let rawText else {
            throw SmartDesktopError.llmInvalidOutput("Local LLM returned malformed response body")
        }
        let cleaned = LLMProviderSupport.stripCodeFences(from: rawText)
        guard !cleaned.isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Local LLM returned empty message content")
        }
        return cleaned
    }

    /// 规范化基础服务地址并拼接对话补全或模型列表端点 URL。
    private func makeEndpointURL(forModels: Bool) throws -> URL {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        let path: String
        switch protocolKind {
        case .ollama:
            path = forModels ? LLMConstants.ollamaTagsPath : LLMConstants.ollamaChatPath
        case .openAICompatible:
            if normalized.hasSuffix(LLMConstants.openAIV1Suffix) {
                path = forModels ? LLMConstants.openAIModelsSubpath : LLMConstants.openAIChatSubpath
            } else {
                path = forModels ? LLMConstants.openAIModelsPath : LLMConstants.openAIChatPath
            }
        }
        guard let url = URL(string: normalized + path),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw SmartDesktopError.llmUnavailable("Invalid local LLM base URL")
        }
        return url
    }

    /// 解析单次请求覆盖后的本地模型名称。
    private func resolvedModel(for request: LLMRequest) -> String {
        (request.preferredModel ?? modelName).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

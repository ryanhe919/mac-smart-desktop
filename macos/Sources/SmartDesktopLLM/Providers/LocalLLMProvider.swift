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

    /// 通过拉取本地模型列表实时检测本地服务在线状态与模型就绪度。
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

    /// 构造适配当前本地协议的对话补全 POST 请求对象。
    private func makeCompletionRequest(_ request: LLMRequest, model: String) throws -> URLRequest {
        let endpoint = try makeEndpointURL(forModels: false)
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = LLMConstants.httpMethodPOST
        urlRequest.timeoutInterval = request.timeoutSeconds
        urlRequest.setValue(LLMConstants.contentTypeJSON, forHTTPHeaderField: LLMConstants.headerContentType)
        let messages = [
            ChatMessagePayload(role: LLMConstants.localRoleSystem, content: request.systemPrompt),
            ChatMessagePayload(role: LLMConstants.localRoleUser, content: request.userPrompt),
        ]
        let encoder = JSONEncoder()
        switch protocolKind {
        case .ollama:
            let payload = OllamaChatRequest(
                model: model,
                messages: messages,
                stream: false,
                format: request.jsonSchema == nil ? nil : LLMConstants.ollamaFormatJSON
            )
            urlRequest.httpBody = try encoder.encode(payload)
        case .openAICompatible:
            let format = request.jsonSchema == nil
                ? nil
                : OpenAIResponseFormat(type: LLMConstants.openAIResponseFormatJSON)
            let payload = OpenAIChatRequest(
                model: model,
                messages: messages,
                temperature: LLMConstants.defaultLLMTemperature,
                responseFormat: format
            )
            urlRequest.httpBody = try encoder.encode(payload)
        }
        return urlRequest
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
            throw SmartDesktopError.llmUnavailable("Local LLM returned HTTP \(response.statusCode)")
        }
        return response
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

/// 编码 Ollama 与 OpenAI 兼容对话补全共享的角色消息条目。
private struct ChatMessagePayload: Encodable {
    let role: String
    let content: String
}

/// 编码 Ollama /api/chat 非流式结构化请求体。
private struct OllamaChatRequest: Encodable {
    let model: String
    let messages: [ChatMessagePayload]
    let stream: Bool
    let format: String?
}

/// 解码 Ollama /api/chat 返回的消息内容负载。
private struct OllamaChatResponse: Decodable {
    let message: MessageContent?

    /// 表示 Ollama 单条回复消息结构。
    struct MessageContent: Decodable {
        let content: String
    }
}

/// 解码 Ollama /api/tags 返回的已安装模型列表。
private struct OllamaTagsResponse: Decodable {
    let models: [ModelEntry]

    /// 表示 Ollama 单条已安装模型描述。
    struct ModelEntry: Decodable {
        let name: String
    }
}

/// 编码 OpenAI 兼容接口的 JSON 响应格式控制字段。
private struct OpenAIResponseFormat: Encodable {
    let type: String
}

/// 编码 OpenAI 兼容 /v1/chat/completions 请求体。
private struct OpenAIChatRequest: Encodable {
    let model: String
    let messages: [ChatMessagePayload]
    let temperature: Double
    let responseFormat: OpenAIResponseFormat?

    /// 映射 Swift 属性至 OpenAI 蛇形字段键名。
    private enum CodingKeys: String, CodingKey {
        case model
        case messages
        case temperature
        case responseFormat = "response_format"
    }
}

/// 解码 OpenAI 兼容 /v1/chat/completions 响应体。
private struct OpenAIChatResponse: Decodable {
    let choices: [Choice]

    /// 表示单条候选补全结果。
    struct Choice: Decodable {
        let message: Message
    }

    /// 表示候选回复中的消息文本字段。
    struct Message: Decodable {
        let content: String
    }
}

/// 解码 OpenAI 兼容 /v1/models 返回的模型目录响应。
private struct OpenAIModelsResponse: Decodable {
    let data: [ModelEntry]

    /// 表示 OpenAI 兼容目录中的单个模型标识项。
    struct ModelEntry: Decodable {
        let id: String
    }
}

// 实现支持 Ollama、OpenAI Chat、OpenAI Responses 与 Anthropic 四类协议的本地及自托管模型通道。
import Foundation
import SmartDesktopCore

/// 对接本机 Ollama 或 OpenAI / Anthropic 兼容推理服务的四协议 LLMProvider 实现。
public struct LocalLLMProvider: LLMProvider {
    public let id: String = LLMConstants.providerIdLocal

    let protocolKind: LocalLLMProtocol
    let baseURL: String
    let modelName: String
    private let transport: any HTTPTransportProtocol
    private let clock: any ClockProtocol

    /// 返回当前本地模型协议对应的中文通道展示名称。
    public var displayName: String {
        switch protocolKind {
        case .ollama:
            LLMConstants.providerNameLocalOllama
        case .openAICompatible:
            LLMConstants.providerNameLocalOpenAI
        case .openAIResponses:
            LLMConstants.providerNameLocalOpenAIResponses
        case .anthropicCompatible:
            LLMConstants.providerNameLocalAnthropic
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

    /// 按当前协议向本地服务发起非流式结构化补全请求并分离思考文本与纯净正文。
    public func complete(_ request: LLMRequest) async throws -> LLMResponse {
        try await executeCompletion(request, onStreamEvent: nil)
    }

    /// 在提供流式回调时发起 stream: true 实时推送思考增量并自动兼容非流式完整 JSON 响应。
    public func complete(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse {
        try await executeCompletion(request, onStreamEvent: onStreamEvent)
    }

    /// 拉取四类协议端点当前可用模型列表，Anthropic 端点返回 404 时优雅回退当前配置模型。
    public func listModels() async throws -> [String] {
        let endpoint = try makeEndpointURL(forModels: true)
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = LLMConstants.httpMethodGET
        urlRequest.timeoutInterval = LLMConstants.healthCheckTimeoutSeconds
        if protocolKind == .anthropicCompatible {
            urlRequest.setValue(
                LLMConstants.anthropicAPIVersion,
                forHTTPHeaderField: LLMConstants.headerAnthropicVersion
            )
        }
        let response = try await sendRawRequest(urlRequest)
        if protocolKind == .anthropicCompatible, response.statusCode == LLMConstants.httpStatusNotFound {
            let configured = modelName.trimmingCharacters(in: .whitespacesAndNewlines)
            return configured.isEmpty ? [] : [configured]
        }
        try validateSuccessStatus(response)
        let decoder = JSONDecoder()
        switch protocolKind {
        case .ollama:
            let decoded = try decoder.decode(OllamaTagsResponse.self, from: response.data)
            return decoded.models.map(\.name).sorted()
        case .openAICompatible, .openAIResponses, .anthropicCompatible:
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

    /// 统一调度四类本地协议的流式与非流式请求、状态校验、思考分离与正文净化。
    private func executeCompletion(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse {
        let targetModel = resolvedModel(for: request)
        guard !targetModel.isEmpty else {
            throw SmartDesktopError.llmUnavailable("Local LLM model name is not configured")
        }
        let streaming = onStreamEvent != nil
        let startMs = clock.nowTimestampMs()
        let urlRequest = try makeCompletionRequest(request, model: targetModel, streaming: streaming)
        let parsed: ParsedThinkingContent
        if let onStreamEvent {
            let accumulator = HTTPStreamAccumulator(format: streamFormat, onEvent: onStreamEvent)
            let response = try await sendStreamingRequest(urlRequest) { accumulator.ingestLine($0) }
            try validateSuccessStatus(response)
            guard let finalized = accumulator.finalize(fallbackData: response.data) else {
                throw SmartDesktopError.llmInvalidOutput("Local LLM returned malformed response body")
            }
            parsed = finalized
        } else {
            let response = try await sendRawRequest(urlRequest)
            try validateSuccessStatus(response)
            guard let decoded = HTTPResponseThinkingParser.parse(format: streamFormat, data: response.data) else {
                throw SmartDesktopError.llmInvalidOutput("Local LLM returned malformed response body")
            }
            parsed = decoded
        }
        let cleaned = LLMProviderSupport.stripCodeFences(from: parsed.content)
        guard !cleaned.isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Local LLM returned empty message content")
        }
        let latencyMs = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: clock.nowTimestampMs())
        return LLMResponse(
            providerId: id,
            modelName: targetModel,
            content: cleaned,
            latencyMs: latencyMs,
            thinking: parsed.thinking
        )
    }

    /// 发送非流式 HTTP 请求并将底层传输错误包装为统一的通道不可用错误。
    private func sendRawRequest(_ request: URLRequest) async throws -> HTTPResponsePayload {
        do {
            return try await transport.send(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
            throw CancellationError()
        } catch let error as SmartDesktopError {
            throw error
        } catch {
            throw SmartDesktopError.llmUnavailable("Local LLM request failed: \(error.localizedDescription)")
        }
    }

    /// 发送流式 HTTP 请求并将底层传输错误包装为统一的通道不可用错误。
    private func sendStreamingRequest(
        _ request: URLRequest,
        onLine: @escaping @Sendable (String) -> Void
    ) async throws -> HTTPResponsePayload {
        do {
            return try await transport.sendStreaming(request, onLine: onLine)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
            throw CancellationError()
        } catch let error as SmartDesktopError {
            throw error
        } catch {
            throw SmartDesktopError.llmUnavailable("Local LLM request failed: \(error.localizedDescription)")
        }
    }

    /// 校验 HTTP 响应属于 2xx 成功区间，否则提取截断错误详情并抛出通道不可用错误。
    private func validateSuccessStatus(_ response: HTTPResponsePayload) throws {
        let successRange = LLMConstants.httpSuccessMinStatus ... LLMConstants.httpSuccessMaxStatus
        guard successRange.contains(response.statusCode) else {
            if let detail = extractErrorDetail(from: response.data) {
                throw SmartDesktopError.llmUnavailable("Local LLM returned HTTP \(response.statusCode): \(detail)")
            }
            throw SmartDesktopError.llmUnavailable("Local LLM returned HTTP \(response.statusCode)")
        }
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

    /// 将本地协议枚举映射为统一 HTTP 流式与非流式思考解析器格式标识。
    private var streamFormat: HTTPStreamFormat {
        switch protocolKind {
        case .ollama:
            .ollama
        case .openAICompatible:
            .openAIChat
        case .openAIResponses:
            .openAIResponses
        case .anthropicCompatible:
            .anthropic
        }
    }

    /// 解析单次请求覆盖后的本地模型名称。
    private func resolvedModel(for request: LLMRequest) -> String {
        (request.preferredModel ?? modelName).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

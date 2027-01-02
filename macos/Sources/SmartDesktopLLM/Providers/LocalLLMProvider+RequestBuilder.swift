// 扩展 LocalLLMProvider 实现四类本地与兼容协议的端点拼接与请求体编码。
import Foundation
import SmartDesktopCore

/// 为 LocalLLMProvider 扩展 Ollama、OpenAI Chat/Responses 与 Anthropic 协议的请求构造能力。
extension LocalLLMProvider {
    /// 构造适配四类协议、流式标志及可选多模态图像附件的补全 POST 请求对象。
    func makeCompletionRequest(
        _ request: LLMRequest,
        model: String,
        streaming: Bool
    ) throws -> URLRequest {
        let endpoint = try makeEndpointURL(forModels: false)
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = LLMConstants.httpMethodPOST
        urlRequest.timeoutInterval = LLMConstants.resolvedHTTPTimeout(for: request.timeoutSeconds)
        urlRequest.setValue(LLMConstants.contentTypeJSON, forHTTPHeaderField: LLMConstants.headerContentType)
        if protocolKind == .anthropicCompatible {
            urlRequest.setValue(
                LLMConstants.anthropicAPIVersion,
                forHTTPHeaderField: LLMConstants.headerAnthropicVersion
            )
        }
        if streaming, protocolKind != .ollama {
            urlRequest.setValue(LLMConstants.contentTypeEventStream, forHTTPHeaderField: LLMConstants.headerAccept)
        }
        urlRequest.httpBody = try encodeRequestBody(request: request, model: model, streaming: streaming)
        return urlRequest
    }

    /// 规范化基础服务地址、阻断非回环明文 HTTP 并拼接四类兼容协议目标端点 URL。
    func makeEndpointURL(forModels: Bool) throws -> URL {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        let fullURLString = buildEndpointString(from: normalized, forModels: forModels)
        guard let url = URL(string: fullURLString),
              let scheme = url.scheme?.lowercased(),
              scheme == LLMConstants.httpScheme || scheme == LLMConstants.httpsScheme,
              let host = url.host?.lowercased(),
              !host.isEmpty else {
            throw SmartDesktopError.llmUnavailable("Invalid local LLM base URL")
        }
        if scheme == LLMConstants.httpScheme, !LLMConstants.rustAuditLoopbackHosts.contains(host) {
            throw SmartDesktopError.llmUnavailable(
                "Plaintext HTTP local LLM endpoint requires a loopback host; use HTTPS for remote endpoints"
            )
        }
        return url
    }

    /// 按当前协议编码对话补全请求的 JSON 字节体。
    private func encodeRequestBody(
        request: LLMRequest,
        model: String,
        streaming: Bool
    ) throws -> Data {
        let encoder = JSONEncoder()
        switch protocolKind {
        case .ollama:
            return try encodeOllamaBody(request: request, model: model, streaming: streaming, encoder: encoder)
        case .openAICompatible:
            return try encodeOpenAIBody(request: request, model: model, streaming: streaming, encoder: encoder)
        case .openAIResponses:
            return try encodeResponsesBody(request: request, model: model, streaming: streaming, encoder: encoder)
        case .anthropicCompatible:
            return try encodeAnthropicBody(request: request, model: model, streaming: streaming, encoder: encoder)
        }
    }

    /// 按 Ollama 协议编码对话请求体并在附带图像时写入 user.images Base64 数组。
    private func encodeOllamaBody(
        request: LLMRequest,
        model: String,
        streaming: Bool,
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
            stream: streaming,
            format: request.jsonSchema == nil ? nil : LLMConstants.ollamaFormatJSON,
            options: OllamaChatOptions(temperature: LLMConstants.temperature(for: request.taskKind))
        )
        return try encoder.encode(payload)
    }

    /// 按 OpenAI Chat Completions 协议编码纯文本或多模态对话请求体。
    private func encodeOpenAIBody(
        request: LLMRequest,
        model: String,
        streaming: Bool,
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
            responseFormat: format,
            stream: streaming ? true : nil
        )
        return try encoder.encode(payload)
    }

    /// 按 OpenAI Responses API 协议编码含指令与可选图像输入的请求体。
    private func encodeResponsesBody(
        request: LLMRequest,
        model: String,
        streaming: Bool,
        encoder: JSONEncoder
    ) throws -> Data {
        var parts = [OpenAIResponsesContentPart.inputText(request.userPrompt)]
        for attachment in request.attachments {
            let uri = "data:\(attachment.mimeType);base64,\(attachment.data.base64EncodedString())"
            parts.append(.inputImage(uri))
        }
        let textConfig = request.jsonSchema == nil
            ? nil
            : OpenAIResponsesTextConfig(format: OpenAIResponseFormat(type: LLMConstants.openAIResponseFormatJSON))
        let instructions = request.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = OpenAIResponsesRequest(
            model: model,
            instructions: instructions.isEmpty ? nil : instructions,
            input: [OpenAIResponsesInputMessage(role: LLMConstants.localRoleUser, content: parts)],
            temperature: LLMConstants.temperature(for: request.taskKind),
            text: textConfig,
            stream: streaming ? true : nil
        )
        return try encoder.encode(payload)
    }

    /// 按 Anthropic Messages API 协议编码含 max_tokens、系统提示与多模态消息块的请求体。
    private func encodeAnthropicBody(
        request: LLMRequest,
        model: String,
        streaming: Bool,
        encoder: JSONEncoder
    ) throws -> Data {
        let content: AnthropicMessageContent
        if request.attachments.isEmpty {
            content = .text(request.userPrompt)
        } else {
            var blocks = [AnthropicContentBlock.text(request.userPrompt)]
            for attachment in request.attachments {
                blocks.append(.image(mediaType: attachment.mimeType, base64Data: attachment.data.base64EncodedString()))
            }
            content = .blocks(blocks)
        }
        let system = request.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = AnthropicMessagesRequest(
            model: model,
            maxTokens: LLMConstants.anthropicMaxTokens(for: request.taskKind),
            system: system.isEmpty ? nil : system,
            messages: [AnthropicMessage(role: LLMConstants.localRoleUser, content: content)],
            temperature: LLMConstants.temperature(for: request.taskKind),
            stream: streaming ? true : nil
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

    /// 按四类协议规则计算补全端点或模型列表端点的完整地址字符串。
    private func buildEndpointString(from normalized: String, forModels: Bool) -> String {
        switch protocolKind {
        case .ollama:
            if forModels {
                let root = stripSuffix(LLMConstants.ollamaChatPath, from: normalized)
                return root + LLMConstants.ollamaTagsPath
            }
            return normalized.hasSuffix(LLMConstants.ollamaChatPath)
                ? normalized
                : normalized + LLMConstants.ollamaChatPath
        case .openAICompatible:
            return buildVersionedEndpoint(
                normalized: normalized,
                subpath: LLMConstants.openAIChatSubpath,
                fullPath: LLMConstants.openAIChatPath,
                forModels: forModels
            )
        case .openAIResponses:
            return buildVersionedEndpoint(
                normalized: normalized,
                subpath: LLMConstants.openAIResponsesSubpath,
                fullPath: LLMConstants.openAIResponsesPath,
                forModels: forModels
            )
        case .anthropicCompatible:
            return buildVersionedEndpoint(
                normalized: normalized,
                subpath: LLMConstants.anthropicMessagesSubpath,
                fullPath: LLMConstants.anthropicMessagesPath,
                forModels: forModels
            )
        }
    }

    /// 统一拼接含 /v1 前缀或全路径后缀的 OpenAI 与 Anthropic 兼容端点地址。
    private func buildVersionedEndpoint(
        normalized: String,
        subpath: String,
        fullPath: String,
        forModels: Bool
    ) -> String {
        if forModels {
            let base = stripSuffix(subpath, from: normalized)
            if base.hasSuffix(LLMConstants.openAIV1Suffix) {
                return base + LLMConstants.openAIModelsSubpath
            }
            return base + LLMConstants.openAIModelsPath
        }
        if normalized.hasSuffix(subpath) {
            return normalized
        }
        if normalized.hasSuffix(LLMConstants.openAIV1Suffix) {
            return normalized + subpath
        }
        return normalized + fullPath
    }

    /// 若字符串包含指定路径后缀则剥离之，否则原样返回。
    private func stripSuffix(_ suffix: String, from text: String) -> String {
        text.hasSuffix(suffix) ? String(text.dropLast(suffix.count)) : text
    }
}

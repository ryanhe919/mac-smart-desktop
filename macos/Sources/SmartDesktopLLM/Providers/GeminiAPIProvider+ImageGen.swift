// 扩展 GeminiAPIProvider 实现基于 Google AI Studio Nano Banana REST 接口的桌面壁纸生图。
import Foundation
import SmartDesktopCore

/// 为 GeminiAPIProvider 扩展经 Keychain 请求头鉴权的云端桌面壁纸生图能力。
extension GeminiAPIProvider: ImageGeneratingProvider {
    /// 调用 Google AI Studio 生图端点、解码首个内联图像分片并在单边界执行魔数与体积校验。
    public func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse {
        let apiKey = try loadValidatedAPIKey()
        let model = try resolvedImageModel(for: request)
        let urlRequest = try makeImageGenerateRequest(request, model: model, apiKey: apiKey)
        let startMs = clock.nowTimestampMs()
        try Task.checkCancellation()
        let response = try await sendRequest(urlRequest)
        let extracted = try extractInlineImage(from: response.data)
        let validated = try WallpaperImageValidator.validate(extracted.data)
        let latencyMs = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: clock.nowTimestampMs())
        return LLMImageGenerationResponse(
            providerId: id,
            modelName: model,
            image: validated,
            summary: extracted.summary,
            latencyMs: latencyMs
        )
    }

    /// 构造携带 x-goog-api-key 请求头与 IMAGE/TEXT 响应模态配置的 Gemini 生图请求。
    private func makeImageGenerateRequest(
        _ request: LLMImageGenerationRequest,
        model: String,
        apiKey: String
    ) throws -> URLRequest {
        guard let url = URL(string: "\(trimmedBaseURL)/\(model)\(LLMConstants.geminiGenerateSuffix)") else {
            throw SmartDesktopError.llmUnavailable("Invalid Gemini image model URL")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = LLMConstants.httpMethodPOST
        urlRequest.timeoutInterval = LLMConstants.resolvedHTTPTimeout(for: request.timeoutSeconds)
        urlRequest.setValue(LLMConstants.contentTypeJSON, forHTTPHeaderField: LLMConstants.headerContentType)
        urlRequest.setValue(apiKey, forHTTPHeaderField: LLMConstants.headerGeminiAPIKey)
        let prompt = WallpaperImageGenSupport.buildVisualPrompt(for: request)
        let aspectRatio = normalizedGeminiAspectRatio(request.aspectRatio)
        let body = GeminiImageGenerateRequest(
            contents: [GeminiImageContent(parts: [GeminiImageTextPart(text: prompt)])],
            generationConfig: GeminiImageGenerationConfig(
                responseModalities: LLMConstants.geminiResponseModalitiesImageText,
                imageConfig: GeminiImageConfig(aspectRatio: aspectRatio)
            )
        )
        urlRequest.httpBody = try JSONEncoder().encode(body)
        return urlRequest
    }

    /// 从 Gemini generateContent 响应候选分片中提取首个内联图像字节与可选文本摘要。
    private func extractInlineImage(from data: Data) throws -> (data: Data, summary: String?) {
        guard let decoded = try? JSONDecoder().decode(GeminiImageGenerateResponse.self, from: data) else {
            throw SmartDesktopError.llmUnavailable("Failed decoding Gemini image generation response JSON")
        }
        let parts = decoded.candidates?.first?.content?.parts ?? []
        let summaryText = parts
            .compactMap(\.text)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        for part in parts {
            guard let encoded = part.resolvedInlineData?.data else {
                continue
            }
            guard encoded.utf8.count <= CoreConstants.wallpaperMaxBase64Chars else {
                throw SmartDesktopError.llmInvalidOutput("Gemini inline image Base64 payload exceeds size limit")
            }
            guard let imageData = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters),
                  !imageData.isEmpty
            else {
                continue
            }
            return (imageData, summaryText.isEmpty ? nil : summaryText)
        }
        throw SmartDesktopError.llmUnavailable("Gemini image API response contained no inline image data")
    }

    /// 将请求画幅比例映射至 Gemini 支持集合，非支持比例与 16:10 统一安全回退至 16:9。
    private func normalizedGeminiAspectRatio(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard LLMConstants.geminiSupportedImageAspectRatios.contains(trimmed) else {
            return CoreConstants.wallpaperDefaultAspectRatio
        }
        return trimmed
    }

    /// 解析并校验单段安全的有效 Gemini 生图模型标识符以防止 URL 路径或查询注入。
    private func resolvedImageModel(for request: LLMImageGenerationRequest) throws -> String {
        let selected: String
        if let override = request.preferredModel?.trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            selected = override
        } else {
            let configured = imageModel.trimmingCharacters(in: .whitespacesAndNewlines)
            selected = configured.isEmpty ? CoreConstants.aiDefaultGeminiImageModel : configured
        }
        guard WallpaperImageGenSupport.isSafeSinglePathSegment(selected) else {
            throw SmartDesktopError.llmUnavailable("Invalid Gemini image model identifier")
        }
        return selected
    }
}

/// 编码 Gemini Nano Banana 图文生图请求载荷结构。
private struct GeminiImageGenerateRequest: Encodable {
    let contents: [GeminiImageContent]
    let generationConfig: GeminiImageGenerationConfig
}

/// 编码 Gemini 生图请求中的单轮对话内容数组容器。
private struct GeminiImageContent: Encodable {
    let parts: [GeminiImageTextPart]
}

/// 编码 Gemini 生图请求的单条纯文本提示词分片。
private struct GeminiImageTextPart: Encodable {
    let text: String
}

/// 编码 Gemini 图文生图响应模态与画幅比例配置对象。
private struct GeminiImageGenerationConfig: Encodable {
    let responseModalities: [String]
    let imageConfig: GeminiImageConfig
}

/// 编码 Gemini 生图配置中的画面宽高比选项。
private struct GeminiImageConfig: Encodable {
    let aspectRatio: String
}

/// 解码 Gemini 图文生图响应中的候选内容与内联图像分片结构。
private struct GeminiImageGenerateResponse: Decodable {
    let candidates: [Candidate]?

    /// 表示单条生图候选结构。
    struct Candidate: Decodable {
        let content: Content?
    }

    /// 表示候选回复内的多模态分片数组容器。
    struct Content: Decodable {
        let parts: [Part]?
    }

    /// 表示可能包含文本或驼峰/蛇形内联图像数据的单个响应分片。
    struct Part: Decodable {
        let text: String?
        let inlineData: InlineData?
        let snakeInlineData: InlineData?

        /// 返回驼峰或蛇形命名的首个有效内联图像负载。
        var resolvedInlineData: InlineData? {
            inlineData ?? snakeInlineData
        }

        /// 映射响应分片可能采用的驼峰或蛇形键名。
        private enum CodingKeys: String, CodingKey {
            case text
            case inlineData
            case snakeInlineData = "inline_data"
        }
    }

    /// 表示响应内联图像的媒体类型与 Base64 字节载荷。
    struct InlineData: Decodable {
        let mimeType: String?
        let data: String
    }
}

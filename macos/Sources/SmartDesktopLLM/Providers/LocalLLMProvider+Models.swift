// 定义 LocalLLMProvider 对接 Ollama、OpenAI Chat/Responses 与 Anthropic 四类端点的请求与响应模型。
import Foundation

/// 编码 Ollama 对话补全角色消息及可选多模态 Base64 图像数组。
struct OllamaChatMessage: Encodable {
    let role: String
    let content: String
    let images: [String]?
}

/// 编码 Ollama /api/chat 模型采样温度选项。
struct OllamaChatOptions: Encodable {
    let temperature: Double
}

/// 编码 Ollama /api/chat 流式或非流式结构化请求体。
struct OllamaChatRequest: Encodable {
    let model: String
    let messages: [OllamaChatMessage]
    let stream: Bool
    let format: String?
    let options: OllamaChatOptions
}

/// 解码 Ollama /api/tags 返回的已安装模型列表。
struct OllamaTagsResponse: Decodable {
    let models: [ModelEntry]

    /// 表示 Ollama 单条已安装模型描述。
    struct ModelEntry: Decodable {
        let name: String
    }
}

/// 编码 OpenAI 兼容接口的 JSON 响应格式控制字段。
struct OpenAIResponseFormat: Encodable {
    let type: String
}

/// 表示 OpenAI 兼容消息体中纯文本或多模态分片数组两种编码形态。
enum OpenAIMessageContent: Encodable {
    case text(String)
    case parts([OpenAIContentPart])

    /// 按消息内容形态将纯文本直接编码为字符串或将多模态内容编码为分片数组。
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .text(value):
            try container.encode(value)
        case let .parts(items):
            try container.encode(items)
        }
    }
}

/// 编码 OpenAI 兼容多模态消息体中的单条文本或图片链接分片。
struct OpenAIContentPart: Encodable {
    let type: String
    let text: String?
    let imageUrl: OpenAIImageURL?

    /// 构造 OpenAI 多模态文本分片。
    static func text(_ value: String) -> OpenAIContentPart {
        OpenAIContentPart(type: LLMConstants.openAIContentTypeText, text: value, imageUrl: nil)
    }

    /// 构造 OpenAI 多模态 Base64 Data URI 图像分片。
    static func imageURL(_ uri: String) -> OpenAIContentPart {
        OpenAIContentPart(
            type: LLMConstants.openAIContentTypeImageURL,
            text: nil,
            imageUrl: OpenAIImageURL(url: uri)
        )
    }

    /// 映射 Swift 属性至 OpenAI 多模态分片蛇形键名。
    private enum CodingKeys: String, CodingKey {
        case type
        case text
        case imageUrl = "image_url"
    }
}

/// 编码 OpenAI 多模态 image_url 对象的地址字段。
struct OpenAIImageURL: Encodable {
    let url: String
}

/// 编码 OpenAI 兼容对话补全单条角色消息结构。
struct OpenAIChatMessage: Encodable {
    let role: String
    let content: OpenAIMessageContent
}

/// 编码 OpenAI 兼容 /v1/chat/completions 请求体，流式开启时附带 stream: true。
struct OpenAIChatRequest: Encodable {
    let model: String
    let messages: [OpenAIChatMessage]
    let temperature: Double
    let responseFormat: OpenAIResponseFormat?
    let stream: Bool?

    /// 映射 Swift 属性至 OpenAI 蛇形字段键名。
    private enum CodingKeys: String, CodingKey {
        case model
        case messages
        case temperature
        case responseFormat = "response_format"
        case stream
    }
}

/// 编码 OpenAI Responses API /v1/responses 请求体。
struct OpenAIResponsesRequest: Encodable {
    let model: String
    let instructions: String?
    let input: [OpenAIResponsesInputMessage]
    let temperature: Double
    let text: OpenAIResponsesTextConfig?
    let stream: Bool?
}

/// 编码 OpenAI Responses API 的文本输出格式容器。
struct OpenAIResponsesTextConfig: Encodable {
    let format: OpenAIResponseFormat
}

/// 编码 OpenAI Responses API 输入消息角色与内容分片数组。
struct OpenAIResponsesInputMessage: Encodable {
    let role: String
    let content: [OpenAIResponsesContentPart]
}

/// 编码 OpenAI Responses API 单条输入文本或图像链接分片。
struct OpenAIResponsesContentPart: Encodable {
    let type: String
    let text: String?
    let imageUrl: String?

    /// 构造 Responses 输入文本分片。
    static func inputText(_ value: String) -> OpenAIResponsesContentPart {
        OpenAIResponsesContentPart(type: LLMConstants.openAIResponsesInputTextType, text: value, imageUrl: nil)
    }

    /// 构造 Responses 输入 Base64 Data URI 图像分片。
    static func inputImage(_ uri: String) -> OpenAIResponsesContentPart {
        OpenAIResponsesContentPart(type: LLMConstants.openAIResponsesInputImageType, text: nil, imageUrl: uri)
    }

    /// 映射 Swift 属性至 Responses 输入分片蛇形键名。
    private enum CodingKeys: String, CodingKey {
        case type
        case text
        case imageUrl = "image_url"
    }
}

/// 编码 Anthropic Messages API /v1/messages 请求体。
struct AnthropicMessagesRequest: Encodable {
    let model: String
    let maxTokens: Int
    let system: String?
    let messages: [AnthropicMessage]
    let temperature: Double
    let stream: Bool?

    /// 映射 Swift 属性至 Anthropic 蛇形字段键名。
    private enum CodingKeys: String, CodingKey {
        case model
        case maxTokens = "max_tokens"
        case system
        case messages
        case temperature
        case stream
    }
}

/// 编码 Anthropic Messages API 单条角色消息。
struct AnthropicMessage: Encodable {
    let role: String
    let content: AnthropicMessageContent
}

/// 表示 Anthropic 消息体的纯文本或多模态分片数组编码形态。
enum AnthropicMessageContent: Encodable {
    case text(String)
    case blocks([AnthropicContentBlock])

    /// 将纯文本或内容分片数组编码为 Anthropic 消息体字段。
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .text(value):
            try container.encode(value)
        case let .blocks(items):
            try container.encode(items)
        }
    }
}

/// 编码 Anthropic 多模态消息体中的文本或 Base64 图像块。
struct AnthropicContentBlock: Encodable {
    let type: String
    let text: String?
    let source: AnthropicImageSource?

    /// 构造 Anthropic 文本内容块。
    static func text(_ value: String) -> AnthropicContentBlock {
        AnthropicContentBlock(type: LLMConstants.anthropicContentTypeText, text: value, source: nil)
    }

    /// 构造 Anthropic Base64 图像内容块。
    static func image(mediaType: String, base64Data: String) -> AnthropicContentBlock {
        AnthropicContentBlock(
            type: LLMConstants.anthropicContentTypeImage,
            text: nil,
            source: AnthropicImageSource(
                type: LLMConstants.anthropicImageSourceBase64,
                mediaType: mediaType,
                data: base64Data
            )
        )
    }
}

/// 编码 Anthropic 图像内容块中的 Base64 数据源结构。
struct AnthropicImageSource: Encodable {
    let type: String
    let mediaType: String
    let data: String

    /// 映射 Swift 属性至 Anthropic 图像源蛇形键名。
    private enum CodingKeys: String, CodingKey {
        case type
        case mediaType = "media_type"
        case data
    }
}

/// 解码 OpenAI 与 Anthropic 兼容 /v1/models 返回的模型目录响应。
struct OpenAIModelsResponse: Decodable {
    let data: [ModelEntry]

    /// 表示模型目录中的单个模型标识项。
    struct ModelEntry: Decodable {
        let id: String
    }
}

/// 解码 Ollama 字符串型错误或 OpenAI / Anthropic 嵌套对象型错误响应正文。
struct LocalLLMErrorEnvelope: Decodable {
    let message: String?

    /// 映射错误响应体顶层 error 键名。
    private enum CodingKeys: String, CodingKey {
        case error
    }

    /// 映射嵌套错误对象中的 message 字段。
    private struct NestedError: Decodable {
        let message: String?
    }

    /// 兼容提取纯字符串或对象内嵌 message 的本地服务端错误正文。
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let plain = try? container.decode(String.self, forKey: .error) {
            message = plain
            return
        }
        if let nested = try? container.decode(NestedError.self, forKey: .error) {
            message = nested.message
            return
        }
        message = nil
    }
}

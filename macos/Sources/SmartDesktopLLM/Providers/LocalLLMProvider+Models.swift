// 定义 LocalLLMProvider 对接 Ollama 与 OpenAI 兼容端点使用的多模态请求与响应载荷模型。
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

/// 编码 Ollama /api/chat 非流式结构化请求体。
struct OllamaChatRequest: Encodable {
    let model: String
    let messages: [OllamaChatMessage]
    let stream: Bool
    let format: String?
    let options: OllamaChatOptions
}

/// 解码 Ollama /api/chat 返回的消息内容负载。
struct OllamaChatResponse: Decodable {
    let message: MessageContent?

    /// 表示 Ollama 单条回复消息结构。
    struct MessageContent: Decodable {
        let content: String
    }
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

/// 编码 OpenAI 兼容 /v1/chat/completions 请求体。
struct OpenAIChatRequest: Encodable {
    let model: String
    let messages: [OpenAIChatMessage]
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
struct OpenAIChatResponse: Decodable {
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
struct OpenAIModelsResponse: Decodable {
    let data: [ModelEntry]

    /// 表示 OpenAI 兼容目录中的单个模型标识项。
    struct ModelEntry: Decodable {
        let id: String
    }
}

/// 解码 Ollama 字符串型错误或 OpenAI 兼容嵌套对象型错误响应正文。
struct LocalLLMErrorEnvelope: Decodable {
    let message: String?

    /// 映射错误响应体顶层 error 键名。
    private enum CodingKeys: String, CodingKey {
        case error
    }

    /// 映射 OpenAI 兼容嵌套错误对象中的 message 字段。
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

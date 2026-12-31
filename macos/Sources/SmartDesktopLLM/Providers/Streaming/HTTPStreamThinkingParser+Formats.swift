// 扩展 HTTPResponseThinkingParser 实现 Ollama、OpenAI Chat/Responses、Anthropic 与 Gemini 五类格式解析。
import Foundation

/// 为 HTTPResponseThinkingParser 扩展五类主流模型接口的流式帧与非流式 JSON 提取逻辑。
extension HTTPResponseThinkingParser {
    /// 解析 Ollama 非流式 JSON 响应，提取原生 thinking 与 content 内联思考标签。
    static func parseOllamaNonStream(_ dict: [String: Any]) -> ParsedThinkingContent? {
        let message = dict[LLMConstants.streamKeyMessage] as? [String: Any]
        let rawContent = (message?[LLMConstants.streamKeyContent] as? String)
            ?? (dict[LLMConstants.streamKeyResponse] as? String)
        let nativeThinking = (message?[LLMConstants.streamKeyThinking] as? String)
            ?? (dict[LLMConstants.streamKeyThinking] as? String)
        guard rawContent != nil || nativeThinking != nil else {
            return nil
        }
        let split = StreamingThinkTagSplitter.split(rawContent ?? "")
        let combined = joinThinking(nativeThinking, split.thinking)
        return ParsedThinkingContent(content: split.content, thinking: combined)
    }

    /// 提取 Ollama NDJSON 单帧中的原生思考字段与消息内容增量。
    static func extractOllamaStreamFrame(_ dict: [String: Any]) -> HTTPFrameDelta {
        let message = dict[LLMConstants.streamKeyMessage] as? [String: Any]
        let thinking = (message?[LLMConstants.streamKeyThinking] as? String)
            ?? (dict[LLMConstants.streamKeyThinking] as? String)
            ?? ""
        let content = (message?[LLMConstants.streamKeyContent] as? String)
            ?? (dict[LLMConstants.streamKeyResponse] as? String)
            ?? ""
        return HTTPFrameDelta(thinking: thinking, content: content, splitThinkTagsInContent: true)
    }

    /// 解析 OpenAI Chat Completions 非流式响应的多方言推理字段与正文内容。
    static func parseOpenAIChatNonStream(_ dict: [String: Any]) -> ParsedThinkingContent? {
        guard let choices = dict[LLMConstants.streamKeyChoices] as? [[String: Any]],
              let first = choices.first,
              let message = first[LLMConstants.streamKeyMessage] as? [String: Any] else {
            return nil
        }
        let extracted = extractOpenAIMessageFields(from: message)
        let split = StreamingThinkTagSplitter.split(extracted.content)
        let combined = joinThinking(extracted.thinking, split.thinking)
        return ParsedThinkingContent(content: split.content, thinking: combined)
    }

    /// 提取 OpenAI Chat Completions SSE 单帧 delta 中的多方言推理文本与内容增量。
    static func extractOpenAIChatStreamFrame(_ dict: [String: Any]) -> HTTPFrameDelta {
        guard let choices = dict[LLMConstants.streamKeyChoices] as? [[String: Any]],
              let first = choices.first,
              let delta = first[LLMConstants.streamKeyDelta] as? [String: Any] else {
            return HTTPFrameDelta(thinking: "", content: "", splitThinkTagsInContent: true)
        }
        let extracted = extractOpenAIMessageFields(from: delta)
        return HTTPFrameDelta(
            thinking: extracted.thinking,
            content: extracted.content,
            splitThinkTagsInContent: true
        )
    }

    /// 解析 OpenAI Responses API 非流式响应中的 reasoning 摘要项与 output_text 正文。
    static func parseOpenAIResponsesNonStream(_ dict: [String: Any]) -> ParsedThinkingContent? {
        var thinkingParts: [String] = []
        var contentParts: [String] = []
        if let output = dict[LLMConstants.streamKeyOutput] as? [[String: Any]] {
            for item in output {
                collectResponsesOutputItem(item, thinkingParts: &thinkingParts, contentParts: &contentParts)
            }
        }
        if contentParts.isEmpty, let directText = dict[LLMConstants.streamKeyOutputText] as? String {
            contentParts.append(directText)
        }
        guard !thinkingParts.isEmpty || !contentParts.isEmpty else {
            return nil
        }
        let split = StreamingThinkTagSplitter.split(contentParts.joined())
        let combined = joinThinking(thinkingParts.joined(separator: "\n"), split.thinking)
        return ParsedThinkingContent(content: split.content, thinking: combined)
    }

    /// 提取 OpenAI Responses API SSE 单帧中的推理增量、正文增量或终态补齐项。
    static func extractOpenAIResponsesStreamFrame(
        _ dict: [String: Any],
        sseEvent: String?,
        hasThinking: Bool,
        hasContent: Bool
    ) -> HTTPFrameDelta {
        let eventType = (dict[LLMConstants.streamKeyType] as? String) ?? sseEvent ?? ""
        if eventType == LLMConstants.responsesEventReasoningSummaryDelta
            || eventType == LLMConstants.responsesEventReasoningTextDelta {
            let text = (dict[LLMConstants.streamKeyDelta] as? String) ?? ""
            return HTTPFrameDelta(thinking: text, content: "", splitThinkTagsInContent: false)
        }
        if eventType == LLMConstants.responsesEventOutputTextDelta {
            let text = (dict[LLMConstants.streamKeyDelta] as? String) ?? ""
            return HTTPFrameDelta(thinking: "", content: text, splitThinkTagsInContent: true)
        }
        if eventType == LLMConstants.responsesEventOutputItemAdded
            || eventType == LLMConstants.responsesEventOutputItemDone,
           let item = dict[LLMConstants.streamKeyItem] as? [String: Any] {
            var thinkingParts: [String] = []
            var contentParts: [String] = []
            collectResponsesOutputItem(item, thinkingParts: &thinkingParts, contentParts: &contentParts)
            let thinking = hasThinking ? "" : thinkingParts.joined(separator: "\n")
            let content = hasContent ? "" : contentParts.joined()
            return HTTPFrameDelta(thinking: thinking, content: content, splitThinkTagsInContent: true)
        }
        if eventType == LLMConstants.responsesEventCompleted,
           let response = dict[LLMConstants.streamKeyResponse] as? [String: Any],
           let parsed = parseOpenAIResponsesNonStream(response) {
            let thinking = hasThinking ? "" : (parsed.thinking ?? "")
            let content = hasContent ? "" : parsed.content
            return HTTPFrameDelta(thinking: thinking, content: content, splitThinkTagsInContent: false)
        }
        return HTTPFrameDelta(thinking: "", content: "", splitThinkTagsInContent: true)
    }

    /// 解析 Anthropic Messages API 非流式响应中的 thinking 块与 text 块内容。
    static func parseAnthropicNonStream(_ dict: [String: Any]) -> ParsedThinkingContent? {
        guard let blocks = dict[LLMConstants.streamKeyContent] as? [[String: Any]] else {
            return nil
        }
        var thinkingParts: [String] = []
        var contentParts: [String] = []
        for block in blocks {
            let blockType = (block[LLMConstants.streamKeyType] as? String)?.lowercased() ?? ""
            if blockType == LLMConstants.streamKeyThinking,
               let text = block[LLMConstants.streamKeyThinking] as? String, !text.isEmpty {
                thinkingParts.append(text)
            } else if blockType == LLMConstants.anthropicContentTypeText,
                      let text = block[LLMConstants.streamKeyText] as? String {
                contentParts.append(text)
            }
        }
        guard !thinkingParts.isEmpty || !contentParts.isEmpty else {
            return nil
        }
        let split = StreamingThinkTagSplitter.split(contentParts.joined())
        let combined = joinThinking(thinkingParts.joined(separator: "\n"), split.thinking)
        return ParsedThinkingContent(content: split.content, thinking: combined)
    }

    /// 提取 Anthropic Messages API SSE 单帧中的 thinking_delta 与 text_delta 增量。
    static func extractAnthropicStreamFrame(_ dict: [String: Any], sseEvent: String?) -> HTTPFrameDelta {
        let eventType = (dict[LLMConstants.streamKeyType] as? String) ?? sseEvent ?? ""
        if eventType == LLMConstants.anthropicEventContentBlockDelta,
           let delta = dict[LLMConstants.streamKeyDelta] as? [String: Any] {
            let deltaType = (delta[LLMConstants.streamKeyType] as? String) ?? ""
            if deltaType == LLMConstants.streamKeyThinkingDelta {
                let text = (delta[LLMConstants.streamKeyThinking] as? String) ?? ""
                return HTTPFrameDelta(thinking: text, content: "", splitThinkTagsInContent: false)
            }
            if deltaType == LLMConstants.streamKeyTextDelta {
                let text = (delta[LLMConstants.streamKeyText] as? String) ?? ""
                return HTTPFrameDelta(thinking: "", content: text, splitThinkTagsInContent: true)
            }
        }
        if eventType == LLMConstants.anthropicEventContentBlockStart,
           let block = dict[LLMConstants.streamKeyContentBlock] as? [String: Any] {
            let blockType = (block[LLMConstants.streamKeyType] as? String) ?? ""
            if blockType == LLMConstants.streamKeyThinking {
                let text = (block[LLMConstants.streamKeyThinking] as? String) ?? ""
                return HTTPFrameDelta(thinking: text, content: "", splitThinkTagsInContent: false)
            }
            if blockType == LLMConstants.anthropicContentTypeText {
                let text = (block[LLMConstants.streamKeyText] as? String) ?? ""
                return HTTPFrameDelta(thinking: "", content: text, splitThinkTagsInContent: true)
            }
        }
        return HTTPFrameDelta(thinking: "", content: "", splitThinkTagsInContent: true)
    }

    /// 严格依据 part.thought 布尔标志解析 Gemini 非流式响应，确保思考文本不污染正文。
    static func parseGeminiNonStream(_ dict: [String: Any]) -> ParsedThinkingContent? {
        let delta = extractGeminiStreamFrame(dict)
        guard !delta.content.isEmpty || !delta.thinking.isEmpty else {
            return nil
        }
        return ParsedThinkingContent(content: delta.content, thinking: delta.thinking)
    }

    /// 解析数组形式的 Gemini 分片响应并严格分离 thought 分片与正文分片。
    static func parseGeminiChunkArray(_ chunks: [[String: Any]]) -> ParsedThinkingContent? {
        var thinking = ""
        var content = ""
        for chunk in chunks {
            let delta = extractGeminiStreamFrame(chunk)
            thinking.append(delta.thinking)
            content.append(delta.content)
        }
        guard !content.isEmpty || !thinking.isEmpty else {
            return nil
        }
        return ParsedThinkingContent(content: content, thinking: thinking)
    }

    /// 严格按 part.thought == true 提取 Gemini 单帧候选中的思考分片与纯净正文分片。
    static func extractGeminiStreamFrame(_ dict: [String: Any]) -> HTTPFrameDelta {
        guard let candidates = dict[LLMConstants.streamKeyCandidates] as? [[String: Any]],
              let first = candidates.first,
              let contentObj = first[LLMConstants.streamKeyContent] as? [String: Any],
              let parts = contentObj[LLMConstants.streamKeyParts] as? [[String: Any]] else {
            return HTTPFrameDelta(thinking: "", content: "", splitThinkTagsInContent: false)
        }
        var thinking = ""
        var content = ""
        for part in parts {
            guard let text = part[LLMConstants.streamKeyText] as? String, !text.isEmpty else {
                continue
            }
            if (part[LLMConstants.streamKeyThought] as? Bool) == true {
                thinking.append(text)
            } else {
                content.append(text)
            }
        }
        return HTTPFrameDelta(thinking: thinking, content: content, splitThinkTagsInContent: false)
    }

    /// 从 OpenAI Chat Completions 消息或增量字典中统一提取多方言推理文本与字符串或数组正文。
    private static func extractOpenAIMessageFields(from container: [String: Any]) -> (thinking: String, content: String) {
        var thinkingParts: [String] = []
        for key in LLMConstants.openAIReasoningTextKeys {
            if let value = container[key] as? String, !value.isEmpty {
                thinkingParts.append(value)
                break
            }
        }
        if let details = container[LLMConstants.streamKeyReasoningDetails] {
            let detailText = extractTextFragments(from: details)
            if !detailText.isEmpty {
                thinkingParts.append(detailText)
            }
        }
        var content = ""
        if let rawContent = container[LLMConstants.streamKeyContent] as? String {
            content = rawContent
        } else if let partArray = container[LLMConstants.streamKeyContent] as? [[String: Any]] {
            let parsedParts = extractOpenAIContentParts(partArray)
            if !parsedParts.thinking.isEmpty {
                thinkingParts.append(parsedParts.thinking)
            }
            content = parsedParts.content
        }
        return (thinkingParts.joined(), content)
    }

    /// 从数组形态的 OpenAI 消息内容分片中分别提取思考分片与普通文本分片。
    private static func extractOpenAIContentParts(_ parts: [[String: Any]]) -> (thinking: String, content: String) {
        var thinking = ""
        var content = ""
        for part in parts {
            let partType = (part[LLMConstants.streamKeyType] as? String)?.lowercased() ?? ""
            if partType == LLMConstants.streamKeyThinking || partType == LLMConstants.responsesItemTypeReasoning {
                let piece = (part[LLMConstants.streamKeyThinking] as? String)
                    ?? (part[LLMConstants.streamKeyText] as? String)
                    ?? ""
                thinking.append(piece)
            } else if let text = part[LLMConstants.streamKeyText] as? String {
                content.append(text)
            }
        }
        return (thinking, content)
    }

    /// 从 OpenAI Responses API 单条 output 项中按类型收集推理摘要或消息正文。
    private static func collectResponsesOutputItem(
        _ item: [String: Any],
        thinkingParts: inout [String],
        contentParts: inout [String]
    ) {
        let itemType = (item[LLMConstants.streamKeyType] as? String)?.lowercased() ?? ""
        if itemType == LLMConstants.responsesItemTypeReasoning {
            let summaryText = extractTextFragments(from: item[LLMConstants.streamKeySummary])
            let bodyText = extractTextFragments(from: item[LLMConstants.streamKeyContent])
            let directText = (item[LLMConstants.streamKeyText] as? String) ?? ""
            let merged = [summaryText, bodyText, directText].filter { !$0.isEmpty }.joined(separator: "\n")
            if !merged.isEmpty {
                thinkingParts.append(merged)
            }
            return
        }
        guard itemType == LLMConstants.responsesItemTypeMessage,
              let contents = item[LLMConstants.streamKeyContent] as? [[String: Any]] else {
            return
        }
        for block in contents {
            let blockType = (block[LLMConstants.streamKeyType] as? String)?.lowercased() ?? ""
            guard blockType == LLMConstants.streamKeyOutputText || blockType == LLMConstants.anthropicContentTypeText,
                  let text = block[LLMConstants.streamKeyText] as? String else {
                continue
            }
            contentParts.append(text)
        }
    }

    /// 从字符串、字典或嵌套数组中容错提取 text 或 summary 文本片段。
    static func extractTextFragments(from value: Any?) -> String {
        if let plain = value as? String {
            return plain
        }
        if let dict = value as? [String: Any] {
            return (dict[LLMConstants.streamKeyText] as? String)
                ?? (dict[LLMConstants.streamKeySummary] as? String)
                ?? ""
        }
        if let array = value as? [Any] {
            return array.map { extractTextFragments(from: $0) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
        }
        return ""
    }

    /// 将原生思考字段与内联思考标签内容合并去重为可选非空思考文本。
    static func joinThinking(_ primary: String?, _ secondary: String?) -> String? {
        let first = (primary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let second = (secondary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if first.isEmpty, second.isEmpty {
            return nil
        }
        if first.isEmpty {
            return second
        }
        if second.isEmpty || first.contains(second) {
            return first
        }
        return "\(first)\n\(second)"
    }
}

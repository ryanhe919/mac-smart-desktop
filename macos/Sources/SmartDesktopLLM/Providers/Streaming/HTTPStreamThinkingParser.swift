// 提供五类 HTTP 模型接口的统一流式逐行思考汇聚器与非流式响应思考解析入口。
import Foundation

/// 封装从任意流式或非流式模型响应中分离得到的纯净正文与可选思考内容。
public struct ParsedThinkingContent: Sendable, Equatable {
    public let content: String
    public let thinking: String?

    /// 使用纯净正文文本与可选思考文本初始化解析结果。
    public init(content: String, thinking: String?) {
        self.content = content
        self.thinking = (thinking?.isEmpty == false) ? thinking : nil
    }
}

/// 枚举五类支持流式与非流式思考提取的 HTTP 模型接口协议格式。
public enum HTTPStreamFormat: Sendable, Equatable {
    case ollama
    case openAIChat
    case openAIResponses
    case anthropic
    case gemini
}

/// 封装从单帧流式 JSON 中解析出的思考增量、正文增量及是否需过内联标签状态机的标记。
struct HTTPFrameDelta {
    let thinking: String
    let content: String
    let splitThinkTagsInContent: Bool
}

/// 线程安全地按行消费五类 HTTP 模型接口的 NDJSON 或 SSE 流并实时派发思考与正文事件。
public final class HTTPStreamAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private let format: HTTPStreamFormat
    private let onEvent: (@Sendable (LLMStreamEvent) -> Void)?
    private var splitter = StreamingThinkTagSplitter()
    private var thinkingBuffer = ""
    private var contentBuffer = ""
    private var currentSSEEvent: String?
    private var receivedStreamFrames = false

    /// 使用目标协议格式与可选流式事件回调初始化 HTTP 流式汇聚器。
    public init(
        format: HTTPStreamFormat,
        onEvent: (@Sendable (LLMStreamEvent) -> Void)? = nil
    ) {
        self.format = format
        self.onEvent = onEvent
    }

    /// 消费来自 HTTP 流式传输的单行文本并即时解析及派发思考与正文增量事件。
    public func ingestLine(_ rawLine: String) {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            lock.withLock { currentSSEEvent = nil }
            return
        }
        if format == .ollama {
            ingestJSONPayload(trimmed, sseEvent: nil)
            return
        }
        if trimmed.hasPrefix(LLMConstants.sseEventPrefix) {
            let eventName = String(trimmed.dropFirst(LLMConstants.sseEventPrefix.count))
                .trimmingCharacters(in: .whitespaces)
            lock.withLock { currentSSEEvent = eventName }
            return
        }
        guard trimmed.hasPrefix(LLMConstants.sseDataPrefix) else {
            return
        }
        let payload = String(trimmed.dropFirst(LLMConstants.sseDataPrefix.count))
            .trimmingCharacters(in: .whitespaces)
        guard !payload.isEmpty, payload != LLMConstants.sseDoneMarker else {
            return
        }
        let eventName = lock.withLock { currentSSEEvent }
        ingestJSONPayload(payload, sseEvent: eventName)
    }

    /// 结束流式汇聚并冲刷残留思考标签，若未收到流式帧则回退解析完整非流式响应体。
    public func finalize(fallbackData: Data) -> ParsedThinkingContent? {
        let (streamedResult, hadFrames, flushedEvents) = lock.withLock {
            () -> (ParsedThinkingContent?, Bool, [LLMStreamEvent]) in
            var events: [LLMStreamEvent] = []
            let tail = splitter.finish()
            if !tail.thinking.isEmpty {
                appendBoundedThinking(tail.thinking)
                events.append(.thinkingDelta(tail.thinking))
            }
            if !tail.content.isEmpty {
                contentBuffer.append(tail.content)
                events.append(.contentDelta(tail.content))
            }
            guard receivedStreamFrames, !contentBuffer.isEmpty || !thinkingBuffer.isEmpty else {
                return (nil, false, events)
            }
            let parsed = ParsedThinkingContent(content: contentBuffer, thinking: thinkingBuffer)
            return (parsed, true, events)
        }
        for event in flushedEvents {
            onEvent?(event)
        }
        if hadFrames, let streamedResult {
            return streamedResult
        }
        guard let fallback = HTTPResponseThinkingParser.parse(format: format, data: fallbackData) else {
            return nil
        }
        if let thinking = fallback.thinking, !thinking.isEmpty {
            onEvent?(.thinkingDelta(thinking))
        }
        return fallback
    }

    /// 解码单帧 JSON 载荷并按当前协议格式提取思考与正文增量后立即通知回调。
    private func ingestJSONPayload(_ jsonText: String, sseEvent: String?) {
        guard let object = try? JSONSerialization.jsonObject(with: Data(jsonText.utf8)),
              let dict = object as? [String: Any] else {
            return
        }
        let events = lock.withLock { () -> [LLMStreamEvent] in
            receivedStreamFrames = true
            let delta = HTTPResponseThinkingParser.extractStreamFrame(
                format: format,
                dict: dict,
                sseEvent: sseEvent,
                hasThinking: !thinkingBuffer.isEmpty,
                hasContent: !contentBuffer.isEmpty
            )
            return applyFrameDelta(delta)
        }
        for event in events {
            onEvent?(event)
        }
    }

    /// 在锁内合并单帧思考与正文增量并返回本次需派发给回调的有序事件列表。
    private func applyFrameDelta(_ delta: HTTPFrameDelta) -> [LLMStreamEvent] {
        var events: [LLMStreamEvent] = []
        if !delta.thinking.isEmpty {
            appendBoundedThinking(delta.thinking)
            events.append(.thinkingDelta(delta.thinking))
        }
        guard !delta.content.isEmpty else {
            return events
        }
        if delta.splitThinkTagsInContent {
            let split = splitter.ingest(delta.content)
            if !split.thinking.isEmpty {
                appendBoundedThinking(split.thinking)
                events.append(.thinkingDelta(split.thinking))
            }
            if !split.content.isEmpty {
                contentBuffer.append(split.content)
                events.append(.contentDelta(split.content))
            }
        } else {
            contentBuffer.append(delta.content)
            events.append(.contentDelta(delta.content))
        }
        return events
    }

    /// 按单步流式思考缓冲上限截断追加思考增量以防超长推理耗尽内存。
    private func appendBoundedThinking(_ chunk: String) {
        let remaining = LLMConstants.thinkingStreamMaxBufferChars - thinkingBuffer.count
        guard remaining > 0 else {
            return
        }
        thinkingBuffer.append(contentsOf: chunk.prefix(remaining))
    }
}

/// 统一承载五类 HTTP 模型接口非流式 JSON 响应与单帧流式 JSON 的思考分离解析器。
public enum HTTPResponseThinkingParser {
    /// 按指定 HTTP 协议格式解析完整非流式响应字节并分离思考文本与纯净正文。
    public static func parse(format: HTTPStreamFormat, data: Data) -> ParsedThinkingContent? {
        guard !data.isEmpty,
              let jsonObject = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        if format == .gemini, let array = jsonObject as? [[String: Any]] {
            return parseGeminiChunkArray(array)
        }
        guard let dict = jsonObject as? [String: Any] else {
            return nil
        }
        switch format {
        case .ollama:
            return parseOllamaNonStream(dict)
        case .openAIChat:
            return parseOpenAIChatNonStream(dict)
        case .openAIResponses:
            return parseOpenAIResponsesNonStream(dict)
        case .anthropic:
            return parseAnthropicNonStream(dict)
        case .gemini:
            return parseGeminiNonStream(dict)
        }
    }

    /// 按协议格式从单帧流式 JSON 字典中提取增量思考文本与正文文本。
    static func extractStreamFrame(
        format: HTTPStreamFormat,
        dict: [String: Any],
        sseEvent: String?,
        hasThinking: Bool,
        hasContent: Bool
    ) -> HTTPFrameDelta {
        switch format {
        case .ollama:
            return extractOllamaStreamFrame(dict)
        case .openAIChat:
            return extractOpenAIChatStreamFrame(dict)
        case .openAIResponses:
            return extractOpenAIResponsesStreamFrame(
                dict,
                sseEvent: sseEvent,
                hasThinking: hasThinking,
                hasContent: hasContent
            )
        case .anthropic:
            return extractAnthropicStreamFrame(dict, sseEvent: sseEvent)
        case .gemini:
            return extractGeminiStreamFrame(dict)
        }
    }
}

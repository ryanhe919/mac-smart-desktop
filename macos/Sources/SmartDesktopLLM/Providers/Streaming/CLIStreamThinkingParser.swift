// 实现 Antigravity CLI stream-json 与 Codex CLI --json 逐行 JSONL 流式思考与活动解析器。
import Foundation
import SmartDesktopCore

/// 线程安全地逐行解析 Antigravity CLI stream-json 事件并兼容旧版单行 json 封包。
public final class AntigravityStreamParser: @unchecked Sendable {
    private let lock = NSLock()
    private let onEvent: (@Sendable (LLMStreamEvent) -> Void)?
    private var splitter = StreamingThinkTagSplitter()
    private var thinkingBuffer = ""
    private var contentBuffer = ""
    private var resultStatus: String?
    private var resultError: String?
    private var resultStructuredJSON: String?
    private var resultResponse: String?
    private var resultThinking: String?

    /// 使用可选流式事件回调初始化 Antigravity CLI 流式解析器。
    public init(onEvent: (@Sendable (LLMStreamEvent) -> Void)? = nil) {
        self.onEvent = onEvent
    }

    /// 消费单行 Antigravity 标准输出文本并实时派发思考增量、工具活动或正文增量。
    public func ingestLine(_ rawLine: String) {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8)),
              let dict = object as? [String: Any] else {
            return
        }
        let events = lock.withLock { handleJSONObject(dict) }
        for event in events {
            onEvent?(event)
        }
    }

    /// 结束解析、校验终态结果状态并优先返回 structured_output 或净化后的正文与思考文本。
    public func finalize(fullStdout: String) throws -> ParsedThinkingContent {
        let snapshot = lock.withLock { flushAndSnapshot() }
        for event in snapshot.flushedEvents {
            onEvent?(event)
        }
        if let status = snapshot.status {
            guard status.uppercased() == LLMConstants.agySuccessStatus else {
                let reason = snapshot.error ?? "Antigravity CLI returned status '\(status)'"
                throw SmartDesktopError.llmInvalidOutput(reason)
            }
            if let structured = snapshot.structuredJSON, !structured.isEmpty {
                let thinking = HTTPResponseThinkingParser.joinThinking(snapshot.thinking, snapshot.resultThinking)
                return ParsedThinkingContent(content: structured, thinking: thinking)
            }
            if let response = snapshot.response {
                let split = StreamingThinkTagSplitter.split(response)
                let cleaned = LLMProviderSupport.stripCodeFences(from: split.content)
                if !cleaned.isEmpty {
                    let merged = HTTPResponseThinkingParser.joinThinking(
                        HTTPResponseThinkingParser.joinThinking(snapshot.thinking, snapshot.resultThinking),
                        split.thinking
                    )
                    return ParsedThinkingContent(content: cleaned, thinking: merged)
                }
            }
        }
        let cleanedStreamed = LLMProviderSupport.stripCodeFences(from: snapshot.content)
        if !cleanedStreamed.isEmpty {
            let thinking = HTTPResponseThinkingParser.joinThinking(snapshot.thinking, snapshot.resultThinking)
            return ParsedThinkingContent(content: cleanedStreamed, thinking: thinking)
        }
        let fallbackContent = try AntigravityCLIProvider.extractStructuredContent(from: fullStdout)
        let split = StreamingThinkTagSplitter.split(fallbackContent)
        let merged = HTTPResponseThinkingParser.joinThinking(snapshot.thinking, split.thinking)
        return ParsedThinkingContent(content: split.content, thinking: merged)
    }

    /// 在锁内按事件类型分发处理单条 Antigravity JSONL 对象并返回待派发事件。
    private func handleJSONObject(_ dict: [String: Any]) -> [LLMStreamEvent] {
        let rawEvent = (dict[LLMConstants.streamKeyEvent] as? String)
            ?? (dict[LLMConstants.streamKeyType] as? String)
        let eventType = rawEvent?.lowercased()
        if eventType == LLMConstants.agyEventStepUpdate {
            let payload = (dict[LLMConstants.agyPayloadKeyStepUpdate] as? [String: Any]) ?? dict
            return handleStepUpdate(payload)
        }
        if eventType == LLMConstants.agyEventAgentResponse {
            return handleAgentResponse(dict)
        }
        if eventType == LLMConstants.agyEventResult || (eventType == nil && dict[LLMConstants.streamKeyStatus] != nil) {
            let payload = (dict[LLMConstants.agyPayloadKeyResult] as? [String: Any]) ?? dict
            return handleResultEnvelope(payload)
        }
        return []
    }

    /// 解析 step_update 事件中的思考片段、正文增量或工具活动信息并生成对应流式事件。
    private func handleStepUpdate(_ dict: [String: Any]) -> [LLMStreamEvent] {
        var events: [LLMStreamEvent] = []
        let stepType = (dict[LLMConstants.streamKeyStepType] as? String)?.lowercased() ?? ""
        if let thinking = extractAgyThinkingText(from: dict, stepType: stepType), !thinking.isEmpty {
            appendBoundedThinking(thinking)
            events.append(.thinkingDelta(thinking))
        }
        if stepType == LLMConstants.agyEventAgentResponse {
            events.append(contentsOf: handleAgentResponse(dict))
        }
        if !LLMConstants.agyIgnoredActivityStepTypes.contains(stepType),
           !LLMConstants.agyThinkingStepTypes.contains(stepType),
           let activity = extractAgyToolActivity(from: dict, stepType: stepType) {
            events.append(.toolActivity(activity))
        }
        return events
    }

    /// 解析 agent_response 文本增量并通过标签状态机分离潜在内联思考内容。
    private func handleAgentResponse(_ dict: [String: Any]) -> [LLMStreamEvent] {
        guard let text = firstNonEmptyString(in: dict, keys: LLMConstants.agyTextDeltaKeys) else {
            return []
        }
        var events: [LLMStreamEvent] = []
        let split = splitter.ingest(text)
        if !split.thinking.isEmpty {
            appendBoundedThinking(split.thinking)
            events.append(.thinkingDelta(split.thinking))
        }
        if !split.content.isEmpty {
            contentBuffer.append(split.content)
            events.append(.contentDelta(split.content))
        }
        return events
    }

    /// 捕获 result 或旧版单行封包的终态状态、structured_output、response 与可选 thinking。
    private func handleResultEnvelope(_ dict: [String: Any]) -> [LLMStreamEvent] {
        resultStatus = (dict[LLMConstants.streamKeyStatus] as? String) ?? LLMConstants.agySuccessStatus
        resultError = dict[LLMConstants.streamKeyError] as? String
        resultResponse = dict[LLMConstants.streamKeyResponse] as? String
        resultStructuredJSON = serializeStructuredField(dict[LLMConstants.streamKeyStructuredOutput])
        guard let thinking = firstNonEmptyString(in: dict, keys: LLMConstants.agyThinkingFieldKeys) else {
            return []
        }
        resultThinking = thinking
        guard thinkingBuffer.isEmpty else {
            return []
        }
        appendBoundedThinking(thinking)
        return [.thinkingDelta(thinking)]
    }

    /// 冲刷思考标签状态机尾部并返回不可变结果快照供锁外校验。
    private func flushAndSnapshot() -> AntigravityFinalSnapshot {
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
        return AntigravityFinalSnapshot(
            status: resultStatus,
            error: resultError,
            structuredJSON: resultStructuredJSON,
            response: resultResponse,
            resultThinking: resultThinking,
            thinking: thinkingBuffer,
            content: contentBuffer,
            flushedEvents: events
        )
    }

    /// 按单步流式思考缓冲上限截断追加思考增量以防超长推理耗尽内存。
    private func appendBoundedThinking(_ chunk: String) {
        let remaining = LLMConstants.thinkingStreamMaxBufferChars - thinkingBuffer.count
        guard remaining > 0 else {
            return
        }
        thinkingBuffer.append(contentsOf: chunk.prefix(remaining))
    }

    /// 从 step_update 字典中按优先顺序提取思考文本增量或 thinking 步骤文本。
    private func extractAgyThinkingText(from dict: [String: Any], stepType: String) -> String? {
        if let direct = firstNonEmptyString(in: dict, keys: LLMConstants.agyThinkingFieldKeys) {
            return direct
        }
        guard LLMConstants.agyThinkingStepTypes.contains(stepType) else {
            return nil
        }
        return firstNonEmptyString(in: dict, keys: LLMConstants.agyTextDeltaKeys)
    }

    /// 从非思考类 step_update 字典中提取工具名或步骤类型作为工具活动提示。
    private func extractAgyToolActivity(from dict: [String: Any], stepType: String) -> String? {
        if let toolName = firstNonEmptyString(
            in: dict,
            keys: [LLMConstants.streamKeyToolName, LLMConstants.streamKeyTool]
        ) {
            return "\(LLMConstants.agentToolActivityPrefix)\(toolName)"
        }
        guard !stepType.isEmpty,
              !LLMConstants.agyThinkingStepTypes.contains(stepType),
              !LLMConstants.agyIgnoredActivityStepTypes.contains(stepType) else {
            return nil
        }
        return "\(LLMConstants.agentToolActivityPrefix)\(stepType)"
    }

    /// 将任意 JSON 字典中的 structured_output 值序列化为标准 JSON 字符串。
    private func serializeStructuredField(_ rawValue: Any?) -> String? {
        guard let rawValue, !(rawValue is NSNull) else {
            return nil
        }
        if let plain = rawValue as? String {
            let cleaned = LLMProviderSupport.stripCodeFences(from: plain)
            return cleaned.isEmpty ? nil : cleaned
        }
        guard JSONSerialization.isValidJSONObject(rawValue),
              let data = try? JSONSerialization.data(withJSONObject: rawValue),
              let text = String(data: data, encoding: .utf8),
              !text.isEmpty else {
            return nil
        }
        return text
    }

    /// 按候选键顺序返回字典中首个非空字符串值。
    private func firstNonEmptyString(in dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let value = dict[key] as? String, !value.isEmpty {
                return value
            }
        }
        return nil
    }
}

/// 封装 Antigravity 流式解析结束时锁外校验所需的不可变结果快照。
private struct AntigravityFinalSnapshot {
    let status: String?
    let error: String?
    let structuredJSON: String?
    let response: String?
    let resultThinking: String?
    let thinking: String
    let content: String
    let flushedEvents: [LLMStreamEvent]
}

/// 线程安全地逐行解析 Codex CLI --json 事件流中的推理摘要、工具活动与助手消息兜底。
public final class CodexStreamParser: @unchecked Sendable {
    private let lock = NSLock()
    private let onEvent: (@Sendable (LLMStreamEvent) -> Void)?
    private var thinkingBuffer = ""
    private var emittedReasoningByItemId: [String: String] = [:]
    private var latestAgentMessage: String?

    /// 使用可选流式事件回调初始化 Codex CLI 流式解析器。
    public init(onEvent: (@Sendable (LLMStreamEvent) -> Void)? = nil) {
        self.onEvent = onEvent
    }

    /// 消费单行 Codex JSONL 输出并实时派发推理增量与工具活动事件。
    public func ingestLine(_ rawLine: String) {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8)),
              let dict = object as? [String: Any] else {
            return
        }
        let events = lock.withLock { handleJSONObject(dict) }
        for event in events {
            onEvent?(event)
        }
    }

    /// 结合 -o 输出文件或 JSONL agent_message 兜底生成最终净正文与合并后的思考内容，未流式输出时补发思考增量。
    public func finalize(outputFileContent: String?) -> ParsedThinkingContent? {
        let (streamedThinking, fallbackMessage) = lock.withLock { (thinkingBuffer, latestAgentMessage) }
        let rawContent: String
        if let fileText = outputFileContent?.trimmingCharacters(in: .whitespacesAndNewlines), !fileText.isEmpty {
            rawContent = fileText
        } else if let messageText = fallbackMessage?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !messageText.isEmpty {
            rawContent = messageText
        } else {
            return nil
        }
        let split = StreamingThinkTagSplitter.split(rawContent)
        let cleaned = LLMProviderSupport.stripCodeFences(from: split.content)
        guard !cleaned.isEmpty else {
            return nil
        }
        let splitThinking = split.thinking.trimmingCharacters(in: .whitespacesAndNewlines)
        let shouldEmitFallbackThinking = lock.withLock { () -> Bool in
            guard thinkingBuffer.isEmpty, !splitThinking.isEmpty else {
                return false
            }
            appendBoundedThinking(splitThinking)
            return true
        }
        if shouldEmitFallbackThinking {
            onEvent?(.thinkingDelta(splitThinking))
        }
        let merged = HTTPResponseThinkingParser.joinThinking(streamedThinking, splitThinking)
        return ParsedThinkingContent(content: cleaned, thinking: merged)
    }

    /// 在锁内按 Codex JSONL 事件类型提取推理增量、工具活动或最终助手消息。
    private func handleJSONObject(_ dict: [String: Any]) -> [LLMStreamEvent] {
        let eventType = (dict[LLMConstants.streamKeyType] as? String) ?? ""
        if LLMConstants.codexReasoningDeltaEvents.contains(eventType) {
            let delta = (dict[LLMConstants.streamKeyDelta] as? String)
                ?? (dict[LLMConstants.streamKeyText] as? String)
                ?? ""
            guard !delta.isEmpty else {
                return []
            }
            appendBoundedThinking(delta)
            return [.thinkingDelta(delta)]
        }
        guard LLMConstants.codexItemEvents.contains(eventType),
              let item = dict[LLMConstants.streamKeyItem] as? [String: Any] else {
            return []
        }
        return handleItemEvent(item, eventType: eventType)
    }

    /// 按 item.type 分类处理推理条目、工具活动条目与 agent_message 兜底文本。
    private func handleItemEvent(_ item: [String: Any], eventType: String) -> [LLMStreamEvent] {
        let itemType = (item[LLMConstants.streamKeyType] as? String) ?? ""
        if itemType == LLMConstants.responsesItemTypeReasoning {
            return handleReasoningItem(item)
        }
        if LLMConstants.codexToolActivityTypes.contains(itemType) {
            guard eventType == LLMConstants.codexEventItemStarted else {
                return []
            }
            let detail = extractCodexToolDetail(item, fallbackType: itemType)
            return [.toolActivity("\(LLMConstants.agentToolActivityPrefix)\(detail)")]
        }
        if itemType == LLMConstants.codexAgentMessageType || itemType == LLMConstants.responsesItemTypeMessage {
            let text = (item[LLMConstants.streamKeyText] as? String)
                ?? HTTPResponseThinkingParser.extractTextFragments(from: item[LLMConstants.streamKeyContent])
            if !text.isEmpty {
                latestAgentMessage = text
            }
        }
        return []
    }

    /// 按条目 ID 去重并计算累积推理文本的真实增量片段后派发思考事件。
    private func handleReasoningItem(_ item: [String: Any]) -> [LLMStreamEvent] {
        let parts = [
            item[LLMConstants.streamKeyText] as? String ?? "",
            HTTPResponseThinkingParser.extractTextFragments(from: item[LLMConstants.streamKeySummary]),
            HTTPResponseThinkingParser.extractTextFragments(from: item[LLMConstants.streamKeyContent]),
        ].filter { !$0.isEmpty }
        let combined = parts.joined(separator: "\n")
        guard !combined.isEmpty else {
            return []
        }
        let itemId = (item[LLMConstants.streamKeyId] as? String) ?? LLMConstants.responsesItemTypeReasoning
        let previous = emittedReasoningByItemId[itemId] ?? ""
        let delta: String
        if previous.isEmpty {
            delta = combined
        } else if combined == previous {
            return []
        } else if combined.hasPrefix(previous) {
            delta = String(combined.dropFirst(previous.count))
        } else {
            delta = "\n\(combined)"
        }
        emittedReasoningByItemId[itemId] = combined
        guard !delta.isEmpty else {
            return []
        }
        appendBoundedThinking(delta)
        return [.thinkingDelta(delta)]
    }

    /// 按单步流式思考缓冲上限截断追加推理文本以防超长推理耗尽内存。
    private func appendBoundedThinking(_ chunk: String) {
        let remaining = LLMConstants.thinkingStreamMaxBufferChars - thinkingBuffer.count
        guard remaining > 0 else {
            return
        }
        thinkingBuffer.append(contentsOf: chunk.prefix(remaining))
    }

    /// 从 Codex 命令执行、MCP 调用或网页搜索条目中提取简短工具活动标签。
    private func extractCodexToolDetail(_ item: [String: Any], fallbackType: String) -> String {
        for key in [LLMConstants.streamKeyCommand, LLMConstants.streamKeyName, LLMConstants.streamKeyQuery] {
            if let value = item[key] as? String, !value.isEmpty {
                return value
            }
        }
        return fallbackType
    }
}

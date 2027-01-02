// 深度验证 HTTP/CLI 流式思考解析器五类格式、标签状态机、空帧、噪声与异常终态分支。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopLLM

/// 在并发测试中安全收集流式事件的线程安全记录器。
private final class StreamEventBox: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [LLMStreamEvent] = []

    /// 追加单条流式事件。
    func append(_ event: LLMStreamEvent) {
        lock.withLock { items.append(event) }
    }

    /// 返回当前已记录的全部流式事件。
    func all() -> [LLMStreamEvent] {
        lock.withLock { items }
    }
}

/// 覆盖 HTTPStreamThinkingParser、Formats、CLIStreamThinkingParser 与 ThinkTagSplitter 的测试套件。
@Suite
struct CoverageStreamingParsersTests {
    /// 验证 Ollama、OpenAI Chat/Responses、Anthropic 与 Gemini 非流式解析器全部空态与多形态分支。
    @Test
    func httpFormatNonStreamParsersCoverEmptyAndMultiShapeFallbacks() {
        #expect(HTTPResponseThinkingParser.parseOllamaNonStream([:]) == nil)
        let ollama = HTTPResponseThinkingParser.parseOllamaNonStream([
            "response": "<think>t1</think>ans",
            "thinking": "t0",
        ])
        #expect(ollama?.content == "ans")
        #expect(ollama?.thinking == "t0\nt1")

        #expect(HTTPResponseThinkingParser.parseOpenAIChatNonStream([:]) == nil)
        let chat = HTTPResponseThinkingParser.parseOpenAIChatNonStream([
            "choices": [[
                "message": [
                    "reasoning_details": [["summary": "s1"], "plain-detail"],
                    "content": [
                        ["type": "thinking", "thinking": "t2"],
                        ["type": "reasoning", "text": "t3"],
                        ["type": "text", "text": "body"],
                    ],
                ],
            ]],
        ])
        #expect(chat?.content == "body")
        #expect(chat?.thinking?.contains("s1") == true)
        #expect(chat?.thinking?.contains("t2t3") == true)

        #expect(HTTPResponseThinkingParser.parseOpenAIResponsesNonStream([:]) == nil)
        let directResp = HTTPResponseThinkingParser.parseOpenAIResponsesNonStream(["output_text": "direct-out"])
        #expect(directResp?.content == "direct-out")
        let skippedResp = HTTPResponseThinkingParser.parseOpenAIResponsesNonStream([
            "output": [
                ["type": "unknown_item"],
                ["type": "message", "content": [["type": "image", "text": "ignored"], ["type": "text", "text": "ok"]]],
            ],
        ])
        #expect(skippedResp?.content == "ok")

        #expect(HTTPResponseThinkingParser.parseAnthropicNonStream([:]) == nil)
        #expect(HTTPResponseThinkingParser.parseAnthropicNonStream(["content": []]) == nil)
        #expect(HTTPResponseThinkingParser.parseGeminiNonStream([:]) == nil)
        #expect(HTTPResponseThinkingParser.parseGeminiChunkArray([[:]]) == nil)
        let chunks = HTTPResponseThinkingParser.parseGeminiChunkArray([
            ["candidates": [["content": ["parts": [["text": "", "thought": true], ["text": "th", "thought": true]]]]]],
            ["candidates": [["content": ["parts": [["text": "final"]]]]]],
        ])
        #expect(chunks?.thinking == "th")
        #expect(chunks?.content == "final")
    }

    /// 验证五类流式帧提取器对缺字段、response.completed 补齐、content_block_start 与文本合并边界。
    @Test
    func httpFormatStreamFrameExtractorsCoverEdgeEventsAndHelpers() {
        let emptyOllama = HTTPResponseThinkingParser.extractOllamaStreamFrame([:])
        #expect(emptyOllama.content.isEmpty && emptyOllama.thinking.isEmpty)
        let emptyChat = HTTPResponseThinkingParser.extractOpenAIChatStreamFrame([:])
        #expect(emptyChat.content.isEmpty)

        let completed = HTTPResponseThinkingParser.extractOpenAIResponsesStreamFrame(
            ["type": "response.completed", "response": ["output_text": "done-body"]],
            sseEvent: nil,
            hasThinking: false,
            hasContent: false
        )
        #expect(completed.content == "done-body")
        let completedNoOp = HTTPResponseThinkingParser.extractOpenAIResponsesStreamFrame(
            ["type": "response.completed", "response": ["output_text": "done-body"]],
            sseEvent: nil,
            hasThinking: true,
            hasContent: true
        )
        #expect(completedNoOp.content.isEmpty)
        let unknownResp = HTTPResponseThinkingParser.extractOpenAIResponsesStreamFrame(
            ["type": "ping"],
            sseEvent: nil,
            hasThinking: false,
            hasContent: false
        )
        #expect(unknownResp.content.isEmpty)

        let anthText = HTTPResponseThinkingParser.extractAnthropicStreamFrame(
            ["type": "content_block_start", "content_block": ["type": "text", "text": "hello"]],
            sseEvent: nil
        )
        #expect(anthText.content == "hello")
        let anthUnknown = HTTPResponseThinkingParser.extractAnthropicStreamFrame(["type": "ping"], sseEvent: nil)
        #expect(anthUnknown.content.isEmpty)

        #expect(HTTPResponseThinkingParser.extractTextFragments(from: "str") == "str")
        #expect(HTTPResponseThinkingParser.extractTextFragments(from: ["summary": "sum"]) == "sum")
        #expect(HTTPResponseThinkingParser.extractTextFragments(from: 42).isEmpty)
        #expect(HTTPResponseThinkingParser.joinThinking("  ", " ") == nil)
        #expect(HTTPResponseThinkingParser.joinThinking(nil, "b") == "b")
        #expect(HTTPResponseThinkingParser.joinThinking("ab", "b") == "ab")
    }

    /// 验证 HTTPStreamThinkingParser 回退非流式解析、尾缓冲冲刷、Gemini 数组与无效 JSON 忽略路径。
    @Test
    func httpStreamThinkingParserCoversFallbackFinishAndArrayParsing() {
        let box = StreamEventBox()
        let parser = HTTPStreamAccumulator(format: .ollama) { box.append($0) }
        parser.ingestLine("")
        parser.ingestLine("not-json-at-all")
        let fallbackBody = Data(#"{"message":{"thinking":"fb-think","content":"fb-body"}}"#.utf8)
        let result = parser.finalize(fallbackData: fallbackBody)
        #expect(result?.content == "fb-body")
        #expect(result?.thinking == "fb-think")
        #expect(box.all().contains(.thinkingDelta("fb-think")))

        let box2 = StreamEventBox()
        let tailParser = HTTPStreamAccumulator(format: .openAIChat) { box2.append($0) }
        tailParser.ingestLine("data: {\"choices\":[{\"delta\":{\"content\":\"<think>tail-th\"}}]}")
        let tailResult = tailParser.finalize(fallbackData: Data())
        #expect(tailResult?.thinking == "tail-th")
        #expect(box2.all().contains(.thinkingDelta("tail-th")))

        let tailBodyParser = HTTPStreamAccumulator(format: .openAIChat) { box2.append($0) }
        tailBodyParser.ingestLine("data: {\"choices\":[{\"delta\":{\"content\":\"ok <thi\"}}]}")
        let tailBodyResult = tailBodyParser.finalize(fallbackData: Data())
        #expect(tailBodyResult?.content == "ok <thi")

        let geminiArrayData = Data(
            #"[{"candidates":[{"content":{"parts":[{"text":"t","thought":true},{"text":"c"}]}}]}]"#.utf8
        )
        let parsedArray = HTTPResponseThinkingParser.parse(format: .gemini, data: geminiArrayData)
        #expect(parsedArray?.thinking == "t")
        #expect(parsedArray?.content == "c")
        #expect(HTTPResponseThinkingParser.parse(format: .gemini, data: Data("invalid".utf8)) == nil)
        #expect(HTTPResponseThinkingParser.parse(format: .ollama, data: Data("[]".utf8)) == nil)
    }

    /// 验证 StreamingThinkTagSplitter 空输入、未闭合思考尾冲刷与不完整标签尾冲刷边界。
    @Test
    func thinkTagSplitterFlushesEmptyUnclosedThinkingAndPartialTagTails() {
        var splitter = StreamingThinkTagSplitter()
        let empty = splitter.ingest("")
        #expect(empty.thinking.isEmpty && empty.content.isEmpty)

        let firstThink = splitter.ingest("\(LLMTestConstants.covThinkTagUnclosedInput)</thi")
        let flushedThink = splitter.finish()
        #expect(!firstThink.thinking.isEmpty)
        #expect(flushedThink.thinking == "</thi")
        #expect(flushedThink.content.isEmpty)

        var tailSplitter = StreamingThinkTagSplitter()
        let first = tailSplitter.ingest(LLMTestConstants.covThinkTagPartialTailInput)
        let flushedTail = tailSplitter.finish()
        #expect(first.content + flushedTail.content == LLMTestConstants.covThinkTagPartialTailInput)
    }

    /// 验证 AntigravityStreamParser 错误终态抛错、response 拆标签、流式正文、活动事件与全量回退。
    @Test
    func antigravityStreamParserCoversErrorStatusResponseFallbackAndToolActivity() throws {
        let errParser = AntigravityStreamParser()
        errParser.ingestLine("plain-noise-line")
        errParser.ingestLine(#"{"event":"result","status":"ERROR","error":"quota hit"}"#)
        #expect(throws: SmartDesktopError.self) {
            _ = try errParser.finalize(fullStdout: "")
        }

        let box = StreamEventBox()
        let respParser = AntigravityStreamParser { box.append($0) }
        respParser.ingestLine(#"{"event":"step_update","step_type":"thinking","delta":"t-step"}"#)
        respParser.ingestLine(
            #"{"event":"step_update","step_type":"\#(LLMTestConstants.covStreamToolActivityName)"}"#
        )
        respParser.ingestLine(#"{"event":"agent_response","delta":"<think>inline"}"#)
        respParser.ingestLine(#"{"event":"result","status":"SUCCESS","response":"<think>rt</think>```json\n{\"k\":1}\n```"}"#)
        let parsedResp = try respParser.finalize(fullStdout: "")
        #expect(parsedResp.content == #"{"k":1}"#)
        #expect(parsedResp.thinking?.contains("t-step") == true)
        #expect(box.all().contains(.toolActivity("\(LLMConstants.agentToolActivityPrefix)\(LLMTestConstants.covStreamToolActivityName)")))

        let streamedOnly = AntigravityStreamParser()
        streamedOnly.ingestLine(#"{"event":"agent_response","delta":"{\"streamed\":true}"}"#)
        let streamedRes = try streamedOnly.finalize(fullStdout: "")
        #expect(streamedRes.content == #"{"streamed":true}"#)

        let fallbackParser = AntigravityStreamParser()
        let fullStdout = #"{"status":"SUCCESS","structured_output":"```json\n{\"fb\":2}\n```"}"#
        let fbRes = try fallbackParser.finalize(fullStdout: fullStdout)
        #expect(fbRes.content == #"{"fb":2}"#)
    }

    /// 验证 CodexStreamParser 忽略噪声、空项并正确解析多段推理与最终代理消息。
    @Test
    func codexStreamParserCoversNoiseEmptyItemsAndMultiLineReasoning() {
        let box = StreamEventBox()
        let parser = CodexStreamParser { box.append($0) }
        parser.ingestLine("")
        parser.ingestLine("not json")
        parser.ingestLine(#"{"type":"thread.started"}"#)
        parser.ingestLine(#"{"type":"item.updated","item":{"type":"reasoning","text":""}}"#)
        parser.ingestLine(#"{"type":"item.completed","item":{"type":"reasoning","text":"line-1"}}"#)
        parser.ingestLine(#"{"type":"item.completed","item":{"type":"reasoning","text":"line-2"}}"#)
        parser.ingestLine(#"{"type":"item.completed","item":{"type":"agent_message","text":"{\"done\":true}"}}"#)
        let snapshot = parser.finalize(outputFileContent: nil)
        #expect(snapshot?.content == #"{"done":true}"#)
        #expect(snapshot?.thinking?.contains("line-1") == true)
        #expect(snapshot?.thinking?.contains("line-2") == true)
        #expect(!box.all().isEmpty)
    }
}

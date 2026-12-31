// 验证标签状态机及 Ollama、OpenAI Chat、OpenAI Responses、Anthropic 与 Gemini 五类 HTTP 接口流式思考解析。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 记录流式思考回调与 HTTP 请求的线程安全观测传输桩。
private final class StreamingHTTPStub: HTTPTransportProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var recordedRequests: [URLRequest] = []
    private let handler: @Sendable (URLRequest, Int) throws -> HTTPResponsePayload

    /// 使用按调用序号动态返回响应的闭包初始化 HTTP 传输测试桩。
    init(handler: @escaping @Sendable (URLRequest, Int) throws -> HTTPResponsePayload) {
        self.handler = handler
    }

    /// 记录请求并返回对应 HTTP 响应负载。
    func send(_ request: URLRequest) async throws -> HTTPResponsePayload {
        let index = lock.withLock { () -> Int in
            let current = recordedRequests.count
            recordedRequests.append(request)
            return current
        }
        return try handler(request, index)
    }

    /// 返回迄今捕获的全部 HTTP 请求快照。
    func requests() -> [URLRequest] {
        lock.withLock { recordedRequests }
    }
}

/// 线程安全收集流式事件序列的测试辅助容器。
private final class StreamEventRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [LLMStreamEvent] = []

    /// 追加单条流式事件。
    func record(_ event: LLMStreamEvent) {
        lock.withLock { items.append(event) }
    }

    /// 提取已收到的全部思考增量文本拼接结果。
    func joinedThinking() -> String {
        lock.withLock {
            items.compactMap { event in
                if case let .thinkingDelta(text) = event {
                    return text
                }
                return nil
            }.joined()
        }
    }

    /// 返回已收集的全部流式事件列表快照。
    func allEvents() -> [LLMStreamEvent] {
        lock.withLock { items }
    }
}

/// 提供只读内存 Gemini 密钥的最小测试凭据库。
private struct StaticGeminiCredentialStore: CredentialStoring {
    let apiKey: String

    /// 读取测试用 Gemini API Key。
    func loadAPIKey(for account: String) throws -> String? {
        apiKey
    }

    /// 忽略写入操作以满足凭据协议。
    func saveAPIKey(_ apiKey: String, for account: String) throws {}

    /// 忽略删除操作以满足凭据协议。
    func deleteAPIKey(for account: String) throws {}
}

/// 覆盖思考标签跨分片状态机与五类 HTTP 模型接口流式及非流式思考分离的单元测试套件。
@Suite
struct HTTPStreamingThinkingTests {
    /// 验证 StreamingThinkTagSplitter 跨任意分片解析三类大小写思考标签及未闭合尾部。
    @Test
    func streamingThinkTagSplitterHandlesArbitraryChunksMixedCaseAndUnclosedTail() {
        var splitter = StreamingThinkTagSplitter()
        var thinking = ""
        var content = ""
        for chunk in LLMTestConstants.splitterChunksMixed {
            let piece = splitter.ingest(chunk)
            thinking.append(piece.thinking)
            content.append(piece.content)
        }
        let tail = splitter.finish()
        thinking.append(tail.thinking)
        content.append(tail.content)

        #expect(thinking == LLMTestConstants.splitterExpectedThinking)
        #expect(content == LLMTestConstants.splitterExpectedContent)
    }

    /// 验证 Ollama /api/chat 流式 NDJSON 的 message.thinking 与 think 剥离及非流式 JSON 兼容。
    @Test
    func ollamaParsesStreamNDJSONAndNonStreamWithThinkStripping() async throws {
        let transport = StreamingHTTPStub { _, index in
            let body = index == 0 ? LLMTestConstants.ollamaStreamNDJSON : LLMTestConstants.ollamaNonStreamJSON
            return HTTPResponsePayload(statusCode: 200, data: Data(body.utf8))
        }
        let provider = LocalLLMProvider(
            protocolKind: .ollama,
            baseURL: LLMTestConstants.streamBaseOllamaURL,
            modelName: LLMTestConstants.streamModelOllama,
            transport: transport
        )
        let recorder = StreamEventRecorder()
        let request = makeSampleRequest(taskKind: .agentStep)

        let streamed = try await provider.complete(request) { recorder.record($0) }
        #expect(streamed.content == LLMTestConstants.streamExpectedJSON)
        #expect(streamed.thinking == "原生思考一内联思考二")
        #expect(recorder.joinedThinking() == "原生思考一内联思考二")

        let nonStream = try await provider.complete(request)
        #expect(nonStream.content == LLMTestConstants.streamExpectedJSON)
        #expect(nonStream.thinking?.contains("非流式思考") == true)
        #expect(nonStream.thinking?.contains("补充思考") == true)
        #expect(transport.requests().first?.url?.path == "/api/chat")
    }

    /// 验证 OpenAI Chat Completions 覆盖五类推理方言、数组分片与 think 标签的流式与非流式解析。
    @Test
    func openAIChatParsesAllReasoningDialectsArrayPartsAndNonStream() async throws {
        let transport = StreamingHTTPStub { _, index in
            let body = index == 0 ? LLMTestConstants.openAIChatStreamSSE : LLMTestConstants.openAIChatNonStreamJSON
            return HTTPResponsePayload(statusCode: 200, data: Data(body.utf8))
        }
        let provider = LocalLLMProvider(
            protocolKind: .openAICompatible,
            baseURL: LLMTestConstants.streamBaseOpenAIURL,
            modelName: LLMTestConstants.streamModelOpenAI,
            transport: transport
        )
        let recorder = StreamEventRecorder()
        let request = makeSampleRequest(taskKind: .agentStep)

        let streamed = try await provider.complete(request) { recorder.record($0) }
        #expect(streamed.content == LLMTestConstants.streamExpectedJSON)
        for marker in ["方言A", "方言B", "方言C", "方言D", "方言E", "分片思", "标签思"] {
            #expect(streamed.thinking?.contains(marker) == true)
            #expect(recorder.joinedThinking().contains(marker))
        }

        let nonStream = try await provider.complete(request)
        #expect(nonStream.content == LLMTestConstants.streamExpectedJSON)
        #expect(nonStream.thinking?.contains("静态推理") == true)
        #expect(nonStream.thinking?.contains("明细推理") == true)
        #expect(nonStream.thinking?.contains("标签推理") == true)
        #expect(transport.requests().first?.url?.path == "/v1/chat/completions")
    }

    /// 验证 OpenAI Responses API /v1/responses SSE 增量与 output_item.done 去重及非流式 output 数组解析。
    @Test
    func openAIResponsesParsesSSEWithDeduplicationAndNonStreamOutputArray() async throws {
        let transport = StreamingHTTPStub { _, index in
            let body = index == 0
                ? LLMTestConstants.openAIResponsesStreamSSE
                : LLMTestConstants.openAIResponsesNonStreamJSON
            return HTTPResponsePayload(statusCode: 200, data: Data(body.utf8))
        }
        let provider = LocalLLMProvider(
            protocolKind: .openAIResponses,
            baseURL: LLMTestConstants.streamBaseOpenAIURL,
            modelName: LLMTestConstants.streamModelResponses,
            transport: transport
        )
        let recorder = StreamEventRecorder()
        let request = makeSampleRequest(taskKind: .agentStep)

        let streamed = try await provider.complete(request) { recorder.record($0) }
        #expect(streamed.content == LLMTestConstants.streamExpectedJSON)
        #expect(streamed.thinking == "摘要一段正文推理二段")
        #expect(recorder.joinedThinking() == "摘要一段正文推理二段")

        let nonStream = try await provider.complete(request)
        #expect(nonStream.content == LLMTestConstants.streamExpectedJSON)
        #expect(nonStream.thinking == "离线推理摘要")
        #expect(transport.requests().first?.url?.path == "/v1/responses")
    }

    /// 验证 Anthropic Messages API 请求头、max_tokens、SSE 与非流式块分离及 listModels 404 回退。
    @Test
    func anthropicMessagesSendsHeadersParsesStreamAndNonStreamAndHandles404Models() async throws {
        let transport = StreamingHTTPStub { req, _ in
            if req.httpMethod == LLMConstants.httpMethodGET {
                return HTTPResponsePayload(statusCode: 404, data: Data())
            }
            let accept = req.value(forHTTPHeaderField: LLMConstants.headerAccept)
            let body = accept == LLMConstants.contentTypeEventStream
                ? LLMTestConstants.anthropicStreamSSE
                : LLMTestConstants.anthropicNonStreamJSON
            return HTTPResponsePayload(statusCode: 200, data: Data(body.utf8))
        }
        let provider = LocalLLMProvider(
            protocolKind: .anthropicCompatible,
            baseURL: LLMTestConstants.streamBaseAnthropicURL,
            modelName: LLMTestConstants.streamModelAnthropic,
            transport: transport
        )
        let recorder = StreamEventRecorder()
        let request = makeSampleRequest(taskKind: .agentStep)

        let streamed = try await provider.complete(request) { recorder.record($0) }
        #expect(streamed.content == LLMTestConstants.streamExpectedJSON)
        #expect(streamed.thinking == "克劳德思考中")
        #expect(recorder.joinedThinking() == "克劳德思考中")

        let nonStream = try await provider.complete(request)
        #expect(nonStream.content == LLMTestConstants.streamExpectedJSON)
        #expect(nonStream.thinking == "静态块思考")

        let models = try await provider.listModels()
        #expect(models == [LLMTestConstants.streamModelAnthropic])

        let firstReq = try #require(transport.requests().first)
        #expect(firstReq.url?.path == "/v1/messages")
        #expect(firstReq.value(forHTTPHeaderField: LLMConstants.headerAnthropicVersion) == LLMConstants.anthropicAPIVersion)
        let reqBody = try decodeBodyDictionary(firstReq)
        let maxTokens = reqBody["max_tokens"] as? Int
        #expect(maxTokens == LLMConstants.anthropicDefaultMaxTokens)
    }

    /// 验证 Gemini agentStep 附带 thinkingConfig、遇 HTTP 400 去配置重试及 SSE 严格分离 part.thought。
    @Test
    func geminiIncludesThinkingConfigRetriesOn400AndSeparatesThoughtPartsInSSE() async throws {
        let transport = StreamingHTTPStub { _, index in
            if index == 0 {
                return HTTPResponsePayload(statusCode: 400, data: Data(LLMTestConstants.geminiBadRequestJSON.utf8))
            }
            return HTTPResponsePayload(statusCode: 200, data: Data(LLMTestConstants.geminiStreamSSE.utf8))
        }
        let provider = GeminiAPIProvider(
            credentialStore: StaticGeminiCredentialStore(apiKey: LLMTestConstants.streamGeminiAPIKey),
            fastModel: LLMTestConstants.streamModelGemini,
            baseURL: LLMTestConstants.streamBaseGeminiURL,
            transport: transport
        )
        let recorder = StreamEventRecorder()
        let request = makeSampleRequest(taskKind: .agentStep)

        let response = try await provider.complete(request) { recorder.record($0) }
        #expect(response.content == LLMTestConstants.streamExpectedJSON)
        #expect(response.thinking == "思考不应污染正文更多内部推理")
        #expect(recorder.joinedThinking() == "思考不应污染正文更多内部推理")
        #expect(!response.content.contains("思考"))

        let requests = transport.requests()
        #expect(requests.count == 2)
        #expect(requests[0].url?.absoluteString.contains(":streamGenerateContent?alt=sse") == true)
        let firstGen = try decodeBodyDictionary(requests[0])["generationConfig"] as? [String: Any]
        let firstThinking = firstGen?["thinkingConfig"] as? [String: Any]
        let includeThoughts = firstThinking?["includeThoughts"] as? Bool
        #expect(includeThoughts == true)

        let retryGen = try decodeBodyDictionary(requests[1])["generationConfig"] as? [String: Any]
        #expect(retryGen?.keys.contains("thinkingConfig") == false)
    }

    /// 构造标准流式测试推理请求。
    private func makeSampleRequest(taskKind: LLMTaskKind) -> LLMRequest {
        LLMRequest(
            taskKind: taskKind,
            systemPrompt: LLMTestConstants.streamSystemPrompt,
            userPrompt: LLMTestConstants.streamUserPrompt
        )
    }

    /// 将 URLRequest 请求体字节解码为字典以核验协议关键字段。
    private func decodeBodyDictionary(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        let obj = try JSONSerialization.jsonObject(with: data)
        return try #require(obj as? [String: Any])
    }
}

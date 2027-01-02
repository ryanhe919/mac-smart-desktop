// 验证 BridgeRouter 异步路由 widget.submitPrompt 的顺序进度推送、成功回包与边界错误码。
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 在内存中收集异步 BridgeRouter 发出的全部事件与响应原始 JSON 封包。
@MainActor
private final class AsyncPromptBridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 追加路由器发出的单条 JSON 字符串封包。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }

    /// 轮询等待收到预期数量的异步封包以避免测试竞态。
    func waitForMessageCount(_ expected: Int) async {
        for _ in 0 ..< AppUITestConstants.asyncPollMaxIterations where rawMessages.count < expected {
            try? await Task.sleep(nanoseconds: AppUITestConstants.asyncPollStepNanoseconds)
        }
    }
}

/// 替代真实大模型网关按顺序发射 thinking/generating/ready 并返回确定性快照的异步桩。
private final class MockWidgetPromptHandler: WidgetPromptHandling, @unchecked Sendable {
    private let lock = NSLock()
    private var receivedParams: [WidgetSubmitPromptParams] = []
    private let snapshotProvider: @MainActor @Sendable () -> StateSnapshot
    private let failureError: SmartDesktopError?

    /// 使用快照提供闭包与可选注入错误初始化异步提示词处理桩。
    init(
        snapshotProvider: @escaping @MainActor @Sendable () -> StateSnapshot,
        failureError: SmartDesktopError? = nil
    ) {
        self.snapshotProvider = snapshotProvider
        self.failureError = failureError
    }

    /// 依序推送三阶段规划状态并返回生成结果或在配置错误时抛出领域异常。
    func handlePrompt(
        requestId: String,
        params: WidgetSubmitPromptParams,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        lock.withLock { receivedParams.append(params) }
        await onStatus(
            PlannerStatusPayload(
                state: .thinking,
                requestId: requestId,
                targetWidgetId: params.targetWidgetId,
                message: AppUITestConstants.statusMsgThinking
            )
        )
        if let failureError {
            throw failureError
        }
        await onStatus(
            PlannerStatusPayload(
                state: .generating,
                requestId: requestId,
                targetWidgetId: params.targetWidgetId,
                message: AppUITestConstants.statusMsgGenerating
            )
        )
        await onStatus(
            PlannerStatusPayload(
                state: .ready,
                requestId: requestId,
                targetWidgetId: AppUITestConstants.generatedPromptWidgetId,
                message: AppUITestConstants.statusMsgReady
            )
        )
        let snapshot = await snapshotProvider()
        return WidgetSubmitPromptResult(
            widgetId: AppUITestConstants.generatedPromptWidgetId,
            snapshot: snapshot
        )
    }

    /// 返回迄今处理器接收到的全部参数列表快照。
    func calls() -> [WidgetSubmitPromptParams] {
        lock.withLock { receivedParams }
    }
}

/// 覆盖 BridgeRouter 异步 widget.submitPrompt 全链路事件序与边界校验的测试套件。
@Suite(.serialized)
@MainActor
struct BridgePromptRoutingTests {
    /// 验证 widget.submitPrompt 按序推送 thinking/generating/ready 事件并回传合法提交结果。
    @Test
    func bridgeRouterStreamsPlannerStatusesAndReturnsPromptResult() async throws {
        let store = try makeStore()
        let handler = MockWidgetPromptHandler(snapshotProvider: { store.currentSnapshot() })
        let (router, sink) = makeRouter(store: store, promptHandler: handler)

        let params = try JSONValue.encodeToObject(
            WidgetSubmitPromptParams(prompt: AppUITestConstants.validPromptText)
        )
        try sendPromptRequest(router, params: params)
        await sink.waitForMessageCount(AppUITestConstants.expectedPromptEnvelopeCount)

        #expect(sink.rawMessages.count == AppUITestConstants.expectedPromptEnvelopeCount)
        let statuses = try decodePlannerStatusEvents(from: Array(sink.rawMessages.prefix(3)))
        #expect(statuses.map(\.state) == [.thinking, .generating, .ready])
        #expect(statuses.allSatisfy { $0.requestId == AppUITestConstants.reqSubmitPromptId })

        let response = try decodeResponse(from: #require(sink.rawMessages.last))
        switch response {
        case let .success(id, result):
            #expect(id == AppUITestConstants.reqSubmitPromptId)
            let decoded = try JSONValue.decodeObject(WidgetSubmitPromptResult.self, from: result)
            #expect(decoded.widgetId == AppUITestConstants.generatedPromptWidgetId)
            #expect(decoded.snapshot.widgets.count == store.currentSnapshot().widgets.count)
        case let .failure(_, error):
            Issue.record("Expected success response for widget.submitPrompt, got \(error.code.rawValue)")
        }
    }

    /// 验证未注入 promptHandler 时 widget.submitPrompt 立即返回 llmUnavailable 错误码。
    @Test
    func bridgeRouterReturnsLLMUnavailableWhenPromptHandlerMissing() throws {
        let store = try makeStore()
        let (router, sink) = makeRouter(store: store, promptHandler: nil)

        let params = try JSONValue.encodeToObject(
            WidgetSubmitPromptParams(prompt: AppUITestConstants.validPromptText)
        )
        try sendPromptRequest(router, params: params)
        try assertFailureCode(sink, expected: .llmUnavailable)
    }

    /// 验证空文本、纯空白与超长 prompt 均在唯一边界被拦截返回 invalidParams 且零透传。
    @Test
    func bridgeRouterRejectsEmptyWhitespaceAndOverlongPrompts() throws {
        let store = try makeStore()
        let handler = MockWidgetPromptHandler(snapshotProvider: { store.currentSnapshot() })
        let (router, sink) = makeRouter(store: store, promptHandler: handler)

        let invalidPrompts = [
            "",
            AppUITestConstants.whitespacePromptText,
            String(repeating: AppUITestConstants.overlongPromptChar, count: AppUITestConstants.overlongPromptLength),
        ]
        for invalid in invalidPrompts {
            let params = try JSONValue.encodeToObject(WidgetSubmitPromptParams(prompt: invalid))
            try sendPromptRequest(router, params: params)
            try assertFailureCode(sink, expected: .invalidParams)
        }
        #expect(handler.calls().isEmpty)
    }

    /// 构造固定时钟与确定性时区的内存 SQLite 状态服务实例。
    private func makeStore() throws -> DesktopStateService {
        let fixedDate = Date(timeIntervalSince1970: AppUITestConstants.clockSeconds)
        let utc = try #require(TimeZone(identifier: AppUITestConstants.utcTimeZoneIdentifier))
        return try DesktopStateService(
            database: SQLiteDatabase.inMemory(),
            clock: PresetFixedClock(timestampMs: SystemClock.timestampMs(from: fixedDate)),
            timeZoneProvider: { utc }
        )
    }

    /// 构造挂载内存捕获出口与可选异步提示词处理器的 BridgeRouter。
    private func makeRouter(
        store: DesktopStateService,
        promptHandler: (any WidgetPromptHandling)?
    ) -> (BridgeRouter, AsyncPromptBridgeSink) {
        let fixedDate = Date(timeIntervalSince1970: AppUITestConstants.clockSeconds)
        let router = BridgeRouter(
            store: store,
            promptHandler: promptHandler,
            nowProvider: { fixedDate }
        )
        let sink = AsyncPromptBridgeSink()
        router.messageSink = sink
        return (router, sink)
    }

    /// 编码并向 BridgeRouter 投递单条 widget.submitPrompt JSON 请求封包。
    private func sendPromptRequest(_ router: BridgeRouter, params: JSONObject) throws {
        let request = BridgeRequest(
            id: AppUITestConstants.reqSubmitPromptId,
            method: BridgeMethod.widgetSubmitPrompt.rawValue,
            params: params
        )
        let data = try JSONEncoder().encode(request)
        try router.handleIncomingJSON(#require(String(data: data, encoding: .utf8)))
    }

    /// 将原始事件封包数组逐条解码为强类型 PlannerStatusPayload 列表。
    private func decodePlannerStatusEvents(from rawEvents: [String]) throws -> [PlannerStatusPayload] {
        let decoder = JSONDecoder()
        return try rawEvents.map { raw in
            let envelope = try decoder.decode(BridgeEvent.self, from: Data(raw.utf8))
            #expect(envelope.topic == BridgeEventTopic.plannerStatus.rawValue)
            return try JSONValue.decodeObject(PlannerStatusPayload.self, from: envelope.payload)
        }
    }

    /// 将单条原始 JSON 字符串解码为强类型 BridgeResponse。
    private func decodeResponse(from raw: String) throws -> BridgeResponse {
        try JSONDecoder().decode(BridgeResponse.self, from: Data(raw.utf8))
    }

    /// 断言最新响应封包携带预期请求标识与领域失败错误码。
    private func assertFailureCode(_ sink: AsyncPromptBridgeSink, expected: BridgeErrorCode) throws {
        let response = try decodeResponse(from: #require(sink.rawMessages.last))
        switch response {
        case let .failure(id, error):
            #expect(id == AppUITestConstants.reqSubmitPromptId)
            #expect(error.code == expected)
        case .success:
            Issue.record("Expected failure '\(expected.rawValue)', got success")
        }
    }
}

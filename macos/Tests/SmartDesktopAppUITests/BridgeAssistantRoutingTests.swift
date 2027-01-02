// 验证 BridgeRouter 对话助手三条异步 RPC 的入口边界校验、实时进度推送与状态快照同步。
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 在内存中收集异步 BridgeRouter 投递的全部事件与响应原始 JSON 封包。
@MainActor
private final class AsyncAssistantBridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 追加单条序列化后的 Bridge JSON 封包。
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

/// 替代真实对话 Agent 服务记录入参并按序发射进度、快照与三项 RPC 结果的异步测试桩。
private final class MockDesktopAssistantHandler: DesktopAssistantHandling, @unchecked Sendable {
    private let lock = NSLock()
    private var receivedSend: [AssistantSendMessageParams] = []
    private let snapshotProvider: @MainActor @Sendable () -> StateSnapshot

    /// 使用主线程快照提供闭包初始化对话助手处理桩。
    init(snapshotProvider: @escaping @MainActor @Sendable () -> StateSnapshot) {
        self.snapshotProvider = snapshotProvider
    }

    /// 记录入参、推送两阶段进度与快照变更事件并返回合法发送结果。
    func handleMessage(
        requestId: String,
        params: AssistantSendMessageParams,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async throws -> AssistantSendMessageResult {
        lock.withLock { receivedSend.append(params) }
        await onProgress(makeProgress(sessionId: params.sessionId, phase: .thinking, stepIndex: 0))
        let snapshot = await snapshotProvider()
        await onSnapshotChanged(snapshot)
        await onProgress(makeProgress(sessionId: params.sessionId, phase: .ready, stepIndex: 1))
        return AssistantSendMessageResult(
            sessionId: params.sessionId,
            turnId: AppUITestConstants.assistantTurnId,
            reply: AppUITestConstants.assistantReplyText,
            toolCalls: [],
            canUndo: true,
            visualScore: nil,
            pendingConfirmation: nil,
            snapshot: snapshot
        )
    }

    /// 返回确定性整轮撤销响应与当前桌面快照。
    func undoTurn(params: AssistantUndoTurnParams) async throws -> AssistantUndoTurnResult {
        let snapshot = await snapshotProvider()
        return AssistantUndoTurnResult(
            sessionId: params.sessionId,
            undoneTurnId: params.turnId ?? AppUITestConstants.assistantTurnId,
            reply: AppUITestConstants.assistantUndoReplyText,
            canUndo: false,
            snapshot: snapshot
        )
    }

    /// 返回会话已清空确认结果。
    func resetSession(params: AssistantResetSessionParams) async throws -> AssistantResetSessionResult {
        AssistantResetSessionResult(sessionId: params.sessionId, cleared: true)
    }

    /// 返回迄今接收到的全部 sendMessage 强类型参数记录。
    func sendCalls() -> [AssistantSendMessageParams] {
        lock.withLock { receivedSend }
    }

    /// 构造指定执行阶段的助手进度事件负载。
    private func makeProgress(
        sessionId: String,
        phase: AssistantProgressPhase,
        stepIndex: Int
    ) -> AssistantProgressPayload {
        let text = phase == .thinking ? AppUITestConstants.statusMsgThinking : AppUITestConstants.statusMsgReady
        return AssistantProgressPayload(
            sessionId: sessionId,
            turnId: AppUITestConstants.assistantTurnId,
            phase: phase,
            stepIndex: stepIndex,
            message: text
        )
    }
}

/// 覆盖 BridgeRouter 对话助手三条异步 RPC 路由与入口边界校验的测试套件。
@Suite(.serialized)
@MainActor
struct BridgeAssistantRoutingTests {
    /// 验证 assistant.sendMessage 按序推送进度与快照事件、去重确认列表并回传成功结果。
    @Test
    func bridgeRouterStreamsAssistantProgressSnapshotAndDeduplicatesConfirmIds() async throws {
        let store = try makeStore()
        let handler = MockDesktopAssistantHandler(snapshotProvider: { store.currentSnapshot() })
        let (router, sink) = makeRouter(store: store, assistantHandler: handler)
        let params = try JSONValue.encodeToObject(
            AssistantSendMessageParams(
                sessionId: AppUITestConstants.assistantSessionId,
                message: AppUITestConstants.assistantValidMessage,
                confirmLockedIds: [M1SeedConstants.projectPodsId, M1SeedConstants.projectPodsId]
            )
        )

        try sendRequest(
            router,
            id: AppUITestConstants.reqAssistantSendId,
            method: .assistantSendMessage,
            params: params
        )
        await sink.waitForMessageCount(AppUITestConstants.assistantExpectedSendEnvelopes)
        #expect(sink.rawMessages.count == AppUITestConstants.assistantExpectedSendEnvelopes)
        #expect(handler.sendCalls().first?.confirmLockedIds == [M1SeedConstants.projectPodsId])

        let events = try decodeEvents(Array(sink.rawMessages.prefix(3)))
        #expect(events.map(\.topic) == [
            BridgeEventTopic.assistantProgress.rawValue,
            BridgeEventTopic.stateSnapshot.rawValue,
            BridgeEventTopic.assistantProgress.rawValue,
        ])
        let decoded = try decodeSuccessPayload(
            AssistantSendMessageResult.self,
            from: sink,
            expectedId: AppUITestConstants.reqAssistantSendId
        )
        #expect(decoded.turnId == AppUITestConstants.assistantTurnId)
    }

    /// 验证 assistant.undoTurn 直接在响应中携带恢复快照无冗余双推，且 assistant.resetSession 返回 cleared=true。
    @Test
    func bridgeRouterHandlesUndoTurnWithSnapshotPushAndResetSession() async throws {
        let store = try makeStore()
        let handler = MockDesktopAssistantHandler(snapshotProvider: { store.currentSnapshot() })
        let (router, sink) = makeRouter(store: store, assistantHandler: handler)

        let undoParams = try JSONValue.encodeToObject(
            AssistantUndoTurnParams(sessionId: AppUITestConstants.assistantSessionId)
        )
        let undoId = AppUITestConstants.reqAssistantUndoId
        try sendRequest(router, id: undoId, method: .assistantUndoTurn, params: undoParams)
        await sink.waitForMessageCount(AppUITestConstants.assistantExpectedUndoEnvelopes)
        #expect(sink.rawMessages.count == AppUITestConstants.assistantExpectedUndoEnvelopes)
        let undoDecoded = try decodeSuccessPayload(AssistantUndoTurnResult.self, from: sink, expectedId: undoId)
        #expect(undoDecoded.undoneTurnId == AppUITestConstants.assistantTurnId)
        #expect(!undoDecoded.snapshot.widgets.isEmpty)

        let resetParams = try JSONValue.encodeToObject(
            AssistantResetSessionParams(sessionId: AppUITestConstants.assistantSessionId)
        )
        let resetId = AppUITestConstants.reqAssistantResetId
        try sendRequest(router, id: resetId, method: .assistantResetSession, params: resetParams)
        await sink.waitForMessageCount(AppUITestConstants.assistantExpectedUndoEnvelopes + 1)
        let decoded = try decodeSuccessPayload(AssistantResetSessionResult.self, from: sink, expectedId: resetId)
        #expect(decoded.cleared == true)
    }

    /// 验证空消息、超长消息、空 confirmLockedIds、非法 sessionId 与缺失 handler 均被入口边界拦截。
    @Test
    func bridgeRouterRejectsInvalidAssistantParamsAndMissingHandler() throws {
        let store = try makeStore()
        let handler = MockDesktopAssistantHandler(snapshotProvider: { store.currentSnapshot() })
        let (router, sink) = makeRouter(store: store, assistantHandler: handler)
        let sendId = AppUITestConstants.reqAssistantSendId
        for invalid in makeInvalidSendMessagePayloads() {
            let encoded = try JSONValue.encodeToObject(invalid)
            try sendRequest(router, id: sendId, method: .assistantSendMessage, params: encoded)
            try assertLastError(sink, expected: .invalidParams)
        }
        #expect(handler.sendCalls().isEmpty)

        let (noHandlerRouter, noHandlerSink) = makeRouter(store: store, assistantHandler: nil)
        let validParams = try JSONValue.encodeToObject(
            AssistantSendMessageParams(
                sessionId: AppUITestConstants.assistantSessionId,
                message: AppUITestConstants.assistantValidMessage
            )
        )
        try sendRequest(noHandlerRouter, id: sendId, method: .assistantSendMessage, params: validParams)
        try assertLastError(noHandlerSink, expected: .llmUnavailable)
    }

    /// 构造覆盖空消息、空白、超长消息、空确认列表与超长会话标识的非法参数样本集。
    private func makeInvalidSendMessagePayloads() -> [AssistantSendMessageParams] {
        let session = AppUITestConstants.assistantSessionId
        let overlongMsg = String(
            repeating: AppUITestConstants.overlongPromptChar,
            count: AppUITestConstants.overlongPromptLength
        )
        let overlongSession = String(repeating: "s", count: AppUITestConstants.assistantOverlongSessionLen)
        return [
            AssistantSendMessageParams(sessionId: session, message: ""),
            AssistantSendMessageParams(sessionId: session, message: AppUITestConstants.whitespacePromptText),
            AssistantSendMessageParams(sessionId: session, message: overlongMsg),
            AssistantSendMessageParams(
                sessionId: session,
                message: AppUITestConstants.assistantValidMessage,
                confirmLockedIds: []
            ),
            AssistantSendMessageParams(sessionId: overlongSession, message: AppUITestConstants.assistantValidMessage),
        ]
    }

    /// 构造固定时钟与确定性时区的内存 SQLite 状态服务。
    private func makeStore() throws -> DesktopStateService {
        let fixedDate = Date(timeIntervalSince1970: AppUITestConstants.clockSeconds)
        let utc = try #require(TimeZone(identifier: AppUITestConstants.utcTimeZoneIdentifier))
        return try DesktopStateService(
            database: SQLiteDatabase.inMemory(),
            clock: PresetFixedClock(timestampMs: SystemClock.timestampMs(from: fixedDate)),
            timeZoneProvider: { utc }
        )
    }

    /// 构造绑定测试消息出口与可选对话助手处理器的 BridgeRouter。
    private func makeRouter(
        store: DesktopStateService,
        assistantHandler: (any DesktopAssistantHandling)?
    ) -> (BridgeRouter, AsyncAssistantBridgeSink) {
        let fixedDate = Date(timeIntervalSince1970: AppUITestConstants.clockSeconds)
        let router = BridgeRouter(
            store: store,
            assistantHandler: assistantHandler,
            nowProvider: { fixedDate }
        )
        let sink = AsyncAssistantBridgeSink()
        router.messageSink = sink
        return (router, sink)
    }

    /// 编码并向 BridgeRouter 投递指定方法的 JSON 请求封包。
    private func sendRequest(
        _ router: BridgeRouter,
        id: String,
        method: BridgeMethod,
        params: JSONObject
    ) throws {
        let request = BridgeRequest(id: id, method: method.rawValue, params: params)
        let data = try JSONEncoder().encode(request)
        try router.handleIncomingJSON(#require(String(data: data, encoding: .utf8)))
    }

    /// 将多条原始 JSON 字符串解码为强类型 BridgeEvent 数组。
    private func decodeEvents(_ rawList: [String]) throws -> [BridgeEvent] {
        let decoder = JSONDecoder()
        return try rawList.map { raw in
            try decoder.decode(BridgeEvent.self, from: Data(raw.utf8))
        }
    }

    /// 解码最新成功响应封包并校验关联请求标识与强类型载荷。
    private func decodeSuccessPayload<T: Decodable>(
        _ type: T.Type,
        from sink: AsyncAssistantBridgeSink,
        expectedId: String
    ) throws -> T {
        let last = try #require(sink.rawMessages.last)
        let response = try JSONDecoder().decode(BridgeResponse.self, from: Data(last.utf8))
        guard case let .success(id, payload) = response else {
            throw SmartDesktopError.internalError("Expected success response for \(expectedId)")
        }
        #expect(id == expectedId)
        return try JSONValue.decodeObject(type, from: payload)
    }

    /// 断言最新响应为携带预期错误码的失败封包。
    private func assertLastError(_ sink: AsyncAssistantBridgeSink, expected: BridgeErrorCode) throws {
        let last = try #require(sink.rawMessages.last)
        let response = try JSONDecoder().decode(BridgeResponse.self, from: Data(last.utf8))
        guard case let .failure(_, error) = response else {
            Issue.record("Expected failure '\(expected.rawValue)', got success")
            return
        }
        #expect(error.code == expected)
    }
}

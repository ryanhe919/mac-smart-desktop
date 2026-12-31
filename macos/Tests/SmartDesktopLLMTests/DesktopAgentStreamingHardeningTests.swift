// 验证对话思考流跨分片隐私脱敏、4000 字符下发上限、异常后排空零残留与非流式响应思考回退。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 按固定步长推进毫秒时间戳以确保每次分片均触发节流判定的确定性测试时钟。
private final class HardeningTraceClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var currentMs: Int64
    private let stepMs: Int64

    /// 使用起始时间戳与单次推进毫秒步长初始化测试时钟。
    init(initialMs: Int64 = LLMTestConstants.streamFixedNowMs, stepMs: Int64 = LLMTestConstants.crossChunkClockStepMs) {
        currentMs = initialMs
        self.stepMs = stepMs
    }

    /// 读取并按步长递增当前 Unix 毫秒时间戳。
    func nowTimestampMs() -> Int64 {
        lock.withLock {
            let value = currentMs
            currentMs += stepMs
            return value
        }
    }

    /// 返回当前毫秒时间戳对应的日期对象。
    func now() -> Date {
        Date(timeIntervalSince1970: Double(nowTimestampMs()) / CoreConstants.millisecondsPerSecond)
    }
}

/// 描述单次模型调用的流式事件、可选模拟异常、响应正文与直出思考文本。
private struct HardeningTurnScript: Sendable {
    let events: [LLMStreamEvent]
    let content: String
    let directThinking: String?
    let errorToThrow: SmartDesktopError?

    /// 使用流式事件列表、响应正文、可选直出思考与可选异常构造脚本轮次。
    init(
        events: [LLMStreamEvent] = [],
        content: String = "",
        directThinking: String? = nil,
        errorToThrow: SmartDesktopError? = nil
    ) {
        self.events = events
        self.content = content
        self.directThinking = directThinking
        self.errorToThrow = errorToThrow
    }
}

/// 支持模拟流式分片、中途抛错与非流式直出思考文本的模型提供者测试桩。
private final class HardeningScriptedProvider: LLMProvider, @unchecked Sendable {
    let id: String = LLMConstants.providerIdAntigravity
    let displayName: String = LLMConstants.providerNameAntigravity

    private let lock = NSLock()
    private var turns: [HardeningTurnScript]

    /// 使用按序消费的测试脚本队列初始化提供者桩。
    init(turns: [HardeningTurnScript]) {
        self.turns = turns
    }

    /// 执行非流式补全并转发至统一脚本消费实现。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        try await complete(request, onStreamEvent: nil)
    }

    /// 按序派发流式事件、按需抛出异常或返回带直出思考的响应对象。
    func complete(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse {
        let script = try popNextTurn()
        var streamedParts: [String] = []
        for event in script.events {
            if case let .thinkingDelta(text) = event {
                streamedParts.append(text)
            }
            onStreamEvent?(event)
        }
        if let error = script.errorToThrow {
            throw error
        }
        let thinking = script.directThinking ?? (streamedParts.isEmpty ? nil : streamedParts.joined())
        return LLMResponse(
            providerId: id,
            modelName: LLMConstants.antigravityDefaultModelLabel,
            content: script.content,
            latencyMs: 10,
            thinking: thinking
        )
    }

    /// 返回就绪状态以满足模型提供者协议约束。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "hardening-stub")
    }

    /// 线程安全弹出队列首位测试脚本。
    private func popNextTurn() throws -> HardeningTurnScript {
        try lock.withLock {
            guard !turns.isEmpty else {
                throw SmartDesktopError.llmUnavailable("No hardening script turn left")
            }
            return turns.removeFirst()
        }
    }
}

/// 覆盖思考流跨分片隐私脱敏、4000 字符上限、异常后排空零残留与非流式响应思考回退的回归测试套件。
@Suite
@MainActor
struct DesktopAgentStreamingHardeningTests {
    /// 验证六类敏感凭据与路径拆分为 3 至 8 字符小分片流式下发后在每条增量与步骤轨迹中零泄露。
    @Test
    func crossChunkThinkingRedactionPreventsAllSixSecretCategoriesFromLeaking() async throws {
        let homePath = FileManager.default.homeDirectoryForCurrentUser.path
        let leakedPath = "\(homePath)\(LLMTestConstants.secretLeakHomeSuffix)"
        let rawThinking = [
            "分析密钥 \(LLMTestConstants.secretLeakAPIKey) ",
            "以及 \(LLMTestConstants.secretLeakOpenAIKey) ",
            "本地路径 \(leakedPath) ",
            "域名 \(LLMTestConstants.secretLeakBlockedDomain) ",
            "令牌 Bearer \(LLMTestConstants.secretLeakBearerToken) ",
            "口令 password: \(LLMTestConstants.secretLeakPasswordValue) 结束。",
        ].joined()
        let events = splitIntoSmallChunks(rawThinking).map { LLMStreamEvent.thinkingDelta($0) }
        let replyJSON = try encodeAgentStepJSON(finalReply: "完成跨分片脱敏核验。", thoughtSummary: "完成检查")
        let agent = try makeHardeningAgent(turns: [HardeningTurnScript(events: events, content: replyJSON)])

        let turn = try await sendAgentTurn(service: agent, message: "整理桌面布局")
        let deltaTexts = turn.collector.progressEvents
            .filter { $0.phase == .thinkingDelta }
            .compactMap(\.thinking)
        let persistedThinking = try #require(turn.result.steps?.first?.thinking)
        let allObservable = deltaTexts + [persistedThinking]
        let forbiddenSecrets = buildForbiddenSecrets(homePath: homePath)

        #expect(!deltaTexts.isEmpty)
        for text in allObservable {
            for secret in forbiddenSecrets {
                #expect(!text.contains(secret))
            }
        }
        let mergedDeltas = deltaTexts.joined()
        #expect(mergedDeltas.contains(LLMConstants.redactedAPIKeyToken))
        #expect(mergedDeltas.contains(LLMConstants.redactedSecretToken))
        #expect(mergedDeltas.contains(LLMConstants.redactedValueToken))
        #expect(mergedDeltas.contains(LLMConstants.redactedDomainToken))
        #expect(persistedThinking.contains(LLMConstants.redactedAPIKeyToken))
    }

    /// 验证超过 5000 字符的思考流下发总字符严格不超过 4000 且持久化轨迹同样受 4000 上限保护。
    @Test
    func thinkingStreamEnforces4000CharEmissionCap() async throws {
        let unitChunk = String(
            repeating: LLMTestConstants.overflowThinkingUnitChar,
            count: LLMTestConstants.overflowThinkingChunkLength
        )
        let events = (0 ..< LLMTestConstants.overflowThinkingChunkCount).map { _ in
            LLMStreamEvent.thinkingDelta(unitChunk)
        }
        let replyJSON = try encodeAgentStepJSON(finalReply: "超长思考已安全收敛。", thoughtSummary: "")
        let agent = try makeHardeningAgent(turns: [HardeningTurnScript(events: events, content: replyJSON)])

        let turn = try await sendAgentTurn(service: agent, message: "分析当前桌面")
        let emittedChars = turn.collector.progressEvents
            .filter { $0.phase == .thinkingDelta }
            .compactMap(\.thinking)
            .reduce(0) { $0 + $1.count }

        #expect(emittedChars > 0)
        #expect(emittedChars <= CoreConstants.assistantMaxThinkingLength)
        #expect((turn.result.steps?.first?.thinking?.count ?? 0) <= CoreConstants.assistantMaxThinkingLength)
    }

    /// 验证 gateway.complete 与 stepCodec.decodeDecision 抛错时排空思考流且 phase.error 后零残留思考增量。
    @Test
    func errorDuringGatewayOrDecisionDecodeDrainsThinkingWithZeroTrailingDeltas() async throws {
        let streamEvents = (0 ..< LLMTestConstants.errorDrainChunkCount).map { idx in
            LLMStreamEvent.thinkingDelta("\(LLMTestConstants.errorDrainThinkingPrefix)\(idx) ")
        }
        let gatewayFailAgent = try makeHardeningAgent(turns: [
            HardeningTurnScript(
                events: streamEvents,
                errorToThrow: .llmUnavailable(LLMTestConstants.errorDrainSimulatedFailureMsg)
            ),
        ])
        try await assertZeroThinkingDeltaAfterError(agent: gatewayFailAgent)

        let decodeFailAgent = try makeHardeningAgent(turns: [
            HardeningTurnScript(
                events: streamEvents,
                content: LLMTestConstants.errorDrainInvalidDecisionJSON
            ),
        ])
        try await assertZeroThinkingDeltaAfterError(agent: decodeFailAgent)
    }

    /// 验证非流式提供者仅返回 LLMResponse.thinking 时仍脱敏推送 thinking_delta 并持久化到步骤轨迹。
    @Test
    func nonStreamingResponseThinkingFallsBackWithRedactionIntoDeltaAndSteps() async throws {
        let rawResponseThinking = "\(LLMTestConstants.responseFallbackThinkingPrefix)\(LLMTestConstants.secretLeakAPIKey)"
        let replyJSON = try encodeAgentStepJSON(
            finalReply: LLMTestConstants.responseFallbackReplyText,
            thoughtSummary: "汇总完成"
        )
        let agent = try makeHardeningAgent(turns: [
            HardeningTurnScript(events: [], content: replyJSON, directThinking: rawResponseThinking),
        ])

        let turn = try await sendAgentTurn(service: agent, message: "查看桌面状态")
        let deltas = turn.collector.progressEvents.filter { $0.phase == .thinkingDelta }
        let persistedThinking = try #require(turn.result.steps?.first?.thinking)

        #expect(deltas.count == 1)
        let deltaThinking = try #require(deltas.first?.thinking)
        #expect(deltaThinking.contains(LLMTestConstants.responseFallbackThinkingPrefix))
        #expect(deltaThinking.contains(LLMConstants.redactedAPIKeyToken))
        #expect(!deltaThinking.contains(LLMTestConstants.secretLeakAPIKey))
        #expect(persistedThinking.contains(LLMTestConstants.responseFallbackThinkingPrefix))
        #expect(persistedThinking.contains(LLMConstants.redactedAPIKeyToken))
        #expect(!persistedThinking.contains(LLMTestConstants.secretLeakAPIKey))
    }

    /// 执行预期失败的对话轮次并断言 error 事件之后不存在任何残留 thinking_delta 回调。
    private func assertZeroThinkingDeltaAfterError(agent: DesktopAgentService) async throws {
        let collector = AgentEventCollector()
        var threwError = false
        do {
            _ = try await agent.handleMessage(
                requestId: LLMTestConstants.agentRequestId,
                params: AssistantSendMessageParams(
                    sessionId: LLMTestConstants.agentSessionPrimary,
                    message: "触发异常排空验证"
                ),
                onProgress: { collector.recordProgress($0) },
                onSnapshotChanged: { collector.recordSnapshot($0) }
            )
        } catch {
            threwError = true
        }
        await Task.yield()
        await Task.yield()

        #expect(threwError)
        let errorIndex = try #require(collector.progressEvents.firstIndex { $0.phase == .error })
        let trailingEvents = collector.progressEvents.dropFirst(errorIndex + 1)
        #expect(!trailingEvents.contains { $0.phase == .thinkingDelta })
    }

    /// 构造注入脚本化提供者与确定性推进时钟的对话 Agent 测试实例。
    private func makeHardeningAgent(turns: [HardeningTurnScript]) throws -> DesktopAgentService {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let provider = HardeningScriptedProvider(turns: turns)
        let unused = HardeningScriptedProvider(turns: [])
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
        return DesktopAgentService(store: store, gateway: gateway, clock: HardeningTraceClock())
    }

    /// 按 3 至 8 字符循环步长将长文本切分为跨令牌边界的小分片序列。
    private func splitIntoSmallChunks(_ text: String) -> [String] {
        var chunks: [String] = []
        var cursor = text.startIndex
        var stepIdx = 0
        while cursor < text.endIndex {
            let size = LLMTestConstants.crossChunkStepSizes[stepIdx % LLMTestConstants.crossChunkStepSizes.count]
            let end = text.index(cursor, offsetBy: size, limitedBy: text.endIndex) ?? text.endIndex
            chunks.append(String(text[cursor ..< end]))
            cursor = end
            stepIdx += 1
        }
        return chunks
    }

    /// 汇总跨分片脱敏测试严禁在任意输出中出现的敏感原文清单。
    private func buildForbiddenSecrets(homePath: String) -> [String] {
        var secrets = [
            LLMTestConstants.secretLeakAPIKey,
            LLMTestConstants.secretLeakOpenAIKey,
            LLMTestConstants.secretLeakBlockedDomain,
            LLMTestConstants.secretLeakBearerToken,
            LLMTestConstants.secretLeakPasswordValue,
        ]
        if homePath.count > 1 {
            secrets.append(homePath)
        }
        return secrets
    }
}

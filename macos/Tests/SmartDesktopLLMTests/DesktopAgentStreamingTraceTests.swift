// 验证 DesktopAgentService 流式思考推送、非推理补推、子步骤日志汇聚、步进轨迹持久化与隐私强脱敏。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 按固定步长推进毫秒时间戳以验证单步耗时与节流合批的确定性测试时钟。
private final class AdvancingTraceClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var currentMs: Int64
    private let stepMs: Int64

    /// 使用起始毫秒时间戳与每次读取递进步长初始化确定性时钟。
    init(initialMs: Int64 = LLMTestConstants.streamFixedNowMs, stepMs: Int64 = LLMTestConstants.streamStepAdvanceMs) {
        currentMs = initialMs
        self.stepMs = stepMs
    }

    /// 读取并按步长推进当前 Unix 毫秒时间戳。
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

/// 描述单次模型调用需按序派发的流式事件与最终返回的文本结果。
private struct ScriptedStreamTurn: Sendable {
    let events: [LLMStreamEvent]
    let content: String
}

/// 支持按任务类型回放真实流式思考与工具活动事件的模型提供者测试桩。
private final class StreamingScriptedProvider: LLMProvider, @unchecked Sendable {
    let id: String = LLMConstants.providerIdAntigravity
    let displayName: String = LLMConstants.providerNameAntigravity

    private let lock = NSLock()
    private var queues: [LLMTaskKind: [ScriptedStreamTurn]]

    /// 使用按任务类型分组的流式脚本队列初始化提供者桩。
    init(queues: [LLMTaskKind: [ScriptedStreamTurn]]) {
        self.queues = queues
    }

    /// 执行非流式补全并弹出队列首位脚本文本。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        try await complete(request, onStreamEvent: nil)
    }

    /// 依次派发脚本中的全部流式事件并返回最终结构化文本与汇聚思考文本。
    func complete(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse {
        let turn = try popTurn(for: request.taskKind)
        var thinkingParts: [String] = []
        for event in turn.events {
            if case let .thinkingDelta(chunk) = event {
                thinkingParts.append(chunk)
            }
            onStreamEvent?(event)
        }
        return LLMResponse(
            providerId: id,
            modelName: LLMConstants.antigravityDefaultModelLabel,
            content: turn.content,
            latencyMs: 12,
            thinking: thinkingParts.isEmpty ? nil : thinkingParts.joined()
        )
    }

    /// 返回就绪状态以满足 LLMProvider 协议。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "stub")
    }

    /// 线程安全弹出指定任务类型的下一条流式脚本。
    private func popTurn(for taskKind: LLMTaskKind) throws -> ScriptedStreamTurn {
        try lock.withLock {
            guard var list = queues[taskKind], !list.isEmpty else {
                throw SmartDesktopError.llmUnavailable("No scripted turn for \(taskKind.rawValue)")
            }
            let first = list.removeFirst()
            queues[taskKind] = list
            return first
        }
    }
}

/// 覆盖对话 Agent 流式思考、非推理模型补推、长耗时子步骤日志汇聚、快确认轨迹与隐私强脱敏的测试套件。
@Suite
@MainActor
struct DesktopAgentStreamingTraceTests {
    /// 验证多步 ReAct 实时推送 thinking_delta、长耗时工具子步骤日志汇聚及完整 steps 持久化返回。
    @Test
    func multiStepReActStreamsThinkingAggregatesToolLogsAndPersistsExecutionSteps() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let verifier = RecordingAgentVisualVerifier()
        let step1 = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "c-design",
                    tool: .designWidget,
                    arguments: ["prompt": "制作一个极简时钟组件"]
                ),
            ],
            finishAfterTools: false,
            thoughtSummary: "分析时钟布局并生成组件"
        )
        let step2 = try encodeAgentStepJSON(
            finalReply: "已为你创建好极简时钟组件。",
            thoughtSummary: "确认时钟组件已落盘并收敛回复"
        )
        let sandboxJSON = try makeSandboxWidgetSpecJSON()
        let visualCritiqueJSON = try makeHighScoreVisualReviewJSON()
        let gateway = makeStreamingGateway(queues: [
            .agentStep: [
                ScriptedStreamTurn(
                    events: [
                        .thinkingDelta(LLMTestConstants.traceNativeThinkingChunkA),
                        .thinkingDelta(LLMTestConstants.traceNativeThinkingChunkB),
                    ],
                    content: step1
                ),
                ScriptedStreamTurn(events: [], content: step2),
            ],
            .widgetSandboxCodeGen: [ScriptedStreamTurn(events: [], content: sandboxJSON)],
            .visualReview: [ScriptedStreamTurn(events: [], content: visualCritiqueJSON)],
        ])
        let agent = DesktopAgentService(
            store: store,
            gateway: gateway,
            visualVerifier: verifier,
            clock: AdvancingTraceClock()
        )

        let turn = try await sendAgentTurn(service: agent, message: "帮我做一个极简时钟组件")
        let thinkingEvents = turn.collector.progressEvents.filter { $0.phase == .thinkingDelta }
        #expect(thinkingEvents.count >= 2)
        #expect(thinkingEvents.contains { $0.thinking?.contains(LLMTestConstants.traceNativeThinkingChunkA) == true })
        #expect(turn.collector.progressEvents.contains {
            $0.stepIndex == 1 && $0.phase == .thinking && $0.thinking?.contains("确认时钟组件") == true
        })

        let steps = try #require(turn.result.steps)
        #expect(steps.count == 2)
        #expect(steps[0].stepIndex == 0)
        #expect(steps[0].title == "分析时钟布局并生成组件")
        #expect(steps[0].thinking?.contains(LLMTestConstants.traceNativeThinkingChunkA) == true)
        #expect((steps[0].durationMs ?? 0) > 0)
        #expect(steps[0].toolCalls.map(\.tool) == [.designWidget])
        #expect((steps[0].logs?.isEmpty == false))
        #expect(steps[1].stepIndex == 1)
        #expect(steps[1].status == .completed)
    }

    /// 验证非推理模型无原生思考流时补推 decision.thoughtSummary 且显式二次确认快路径同样返回 steps。
    @Test
    func nonReasoningFallbackEmitsThoughtSummaryAndQuickConfirmReturnsSteps() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let archiveLockedStep = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "c-arch",
                    tool: .archiveWidgets,
                    arguments: ["widgetIds": [M1SeedConstants.projectPodsId]]
                ),
            ],
            finishAfterTools: false,
            thoughtSummary: LLMTestConstants.traceNonReasoningSummary
        )
        let confirmAskStep = try encodeAgentStepJSON(
            finalReply: "已跳过锁定项目舱，是否确认收纳？",
            thoughtSummary: "向用户发起锁定项二次确认"
        )
        let gateway = makeStreamingGateway(queues: [
            .agentStep: [
                ScriptedStreamTurn(events: [], content: archiveLockedStep),
                ScriptedStreamTurn(events: [], content: confirmAskStep),
            ],
        ])
        let agent = DesktopAgentService(store: store, gateway: gateway, clock: AdvancingTraceClock())

        let turn1 = try await sendAgentTurn(service: agent, message: "收纳活跃项目舱")
        #expect(turn1.collector.progressEvents.contains {
            $0.stepIndex == 0 && $0.phase == .thinking && $0.thinking == LLMTestConstants.traceNonReasoningSummary
        })
        #expect(turn1.result.steps?.first?.status == .skippedLocked)
        #expect(turn1.result.pendingConfirmation != nil)

        let turn2 = try await sendAgentTurn(
            service: agent,
            message: "确认收纳",
            confirmLockedIds: [M1SeedConstants.projectPodsId]
        )
        let confirmSteps = try #require(turn2.result.steps)
        #expect(confirmSteps.count == 1)
        #expect(confirmSteps[0].stepIndex == 0)
        #expect(confirmSteps[0].status == .completed)
        #expect(confirmSteps[0].toolCalls.map(\.tool) == [.archiveWidgets])
    }

    /// 验证 PrivacyRedactor 强制脱敏思考流、CLI 工具活动与子步骤日志中的 API Key 和黑名单域名。
    @Test
    func privacyRedactorSanitizesThinkingStreamToolActivityAndStepLogs() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let verifier = RecordingAgentVisualVerifier()
        let leakyThinking = "检测密钥 \(LLMTestConstants.secretLeakAPIKey) 与 \(LLMTestConstants.secretLeakOpenAIKey) 链接 \(LLMTestConstants.secretLeakBlockedURL)"
        let leakyActivity = "正在读取 \(LLMTestConstants.secretLeakBlockedDomain) token=\(LLMTestConstants.secretLeakAPIKey)"
        let leakySummary = "整理 \(LLMTestConstants.secretLeakBlockedDomain) 含 \(LLMTestConstants.secretLeakOpenAIKey)"
        let step1 = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "c-design-leak",
                    tool: .designWidget,
                    arguments: ["prompt": "组件 \(LLMTestConstants.secretLeakAPIKey)"]
                ),
            ],
            finishAfterTools: true,
            finalReply: "已完成脱敏处理。",
            thoughtSummary: leakySummary
        )
        let fallbackReplyStep = try encodeAgentStepJSON(
            finalReply: "已完成脱敏处理。",
            thoughtSummary: "收尾确认"
        )
        let leakyReviewJSON = try makeLeakyVisualReviewJSON()
        let sandboxJSON = try makeSandboxWidgetSpecJSON()
        let gateway = try makeStreamingGateway(queues: [
            .agentStep: [
                ScriptedStreamTurn(
                    events: [
                        .thinkingDelta(leakyThinking),
                        .toolActivity(leakyActivity),
                    ],
                    content: step1
                ),
                ScriptedStreamTurn(events: [], content: fallbackReplyStep),
            ],
            .widgetSchemaGen: [ScriptedStreamTurn(events: [], content: sandboxJSON)],
            .widgetSandboxCodeGen: [
                ScriptedStreamTurn(events: [], content: sandboxJSON),
                ScriptedStreamTurn(events: [], content: sandboxJSON),
            ],
            .visualReview: [
                ScriptedStreamTurn(events: [], content: leakyReviewJSON),
                ScriptedStreamTurn(events: [], content: makeHighScoreVisualReviewJSON()),
            ],
        ])
        let agent = DesktopAgentService(
            store: store,
            gateway: gateway,
            visualVerifier: verifier,
            clock: AdvancingTraceClock()
        )

        let turn = try await sendAgentTurn(service: agent, message: "帮我处理组件")
        let allTexts = collectAllObservableTraceTexts(result: turn.result, events: turn.collector.progressEvents)
        for text in allTexts {
            #expect(!text.contains(LLMTestConstants.secretLeakAPIKey))
            #expect(!text.contains(LLMTestConstants.secretLeakOpenAIKey))
            #expect(!text.contains(LLMTestConstants.secretLeakBlockedDomain))
        }
        #expect(allTexts.contains { $0.contains(LLMConstants.redactedAPIKeyToken) })
        #expect(allTexts.contains {
            $0.contains(LLMConstants.redactedPrivateURLToken) || $0.contains(LLMConstants.redactedDomainToken)
        })
    }

    /// 构造在审校提示中夹带敏感密钥与黑名单域名的视觉评审 JSON 以验证子步骤日志脱敏。
    private func makeLeakyVisualReviewJSON() throws -> String {
        let payload: [String: Any] = [
            "score": 72,
            "dimensions": [
                "alignment": 18,
                "breathingSpace": 15,
                "visualBalance": 15,
                "bentoRhythm": 14,
                "proportionAndDensity": 10,
            ],
            "issues": ["发现泄漏 \(LLMTestConstants.secretLeakAPIKey) 来自 \(LLMTestConstants.secretLeakBlockedDomain)"],
            "refinementHints": ["移除 \(LLMTestConstants.secretLeakOpenAIKey)"],
            "summary": "含敏感信息 \(LLMTestConstants.secretLeakAPIKey) \(LLMTestConstants.secretLeakBlockedDomain)",
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try #require(String(data: data, encoding: .utf8))
    }

    /// 构造注入流式脚本提供者的单通道隔离网关。
    private func makeStreamingGateway(queues: [LLMTaskKind: [ScriptedStreamTurn]]) -> LLMGateway {
        let provider = StreamingScriptedProvider(queues: queues)
        let unused = StreamingScriptedProvider(queues: [:])
        return LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
    }

    /// 构造用于触发 design_widget 完整子步骤日志的合法沙箱组件生成 JSON。
    private func makeSandboxWidgetSpecJSON() throws -> String {
        let payload: [String: Any] = [
            "title": "极简时钟",
            "renderMode": "sandbox",
            "sizeHint": "small",
            "capabilities": [
                "subscriptions": ["system.time"],
                "actions": [],
                "storage": false,
            ],
            "html": LLMTestConstants.traceSandboxValidHTML,
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try #require(String(data: data, encoding: .utf8))
    }

    /// 构造用于通过离屏审校准入的高分视觉评审 JSON。
    private func makeHighScoreVisualReviewJSON() throws -> String {
        let payload: [String: Any] = [
            "score": 92,
            "dimensions": [
                "alignment": 24,
                "breathingSpace": 19,
                "visualBalance": 19,
                "bentoRhythm": 18,
                "proportionAndDensity": 12,
            ],
            "issues": [],
            "refinementHints": [],
            "summary": "排版清晰，符合 Liquid Glass 视觉规范。",
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try #require(String(data: data, encoding: .utf8))
    }

    /// 汇总单轮全部推送进度负载与返回轨迹中的可观测文本用于泄露巡检。
    private func collectAllObservableTraceTexts(
        result: AssistantSendMessageResult,
        events: [AssistantProgressPayload]
    ) -> [String] {
        var texts: [String] = []
        for event in events {
            texts.append(event.message)
            if let thinking = event.thinking {
                texts.append(thinking)
            }
        }
        for step in result.steps ?? [] {
            if let title = step.title {
                texts.append(title)
            }
            if let thinking = step.thinking {
                texts.append(thinking)
            }
            texts.append(contentsOf: step.logs ?? [])
        }
        return texts
    }
}

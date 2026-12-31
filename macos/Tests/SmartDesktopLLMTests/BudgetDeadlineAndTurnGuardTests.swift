// 验证网关截止时间钳制防双 CLI 击穿、单组件精修最小剩余时间与外层截止收口及代理轮次总预算保护。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 在每次推理回调中支持手动推进测试时钟并完整记录入站请求的线程安全提供者桩。
private final class ClockSteppingProvider: LLMProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let lock = NSLock()
    private var captured: [LLMRequest] = []
    private let handler: @Sendable (LLMRequest, Int) throws -> String

    /// 使用通道标识与按调用序号生成响应或抛错的闭包初始化时钟可控提供者桩。
    init(
        id: String,
        displayName: String? = nil,
        handler: @escaping @Sendable (LLMRequest, Int) throws -> String
    ) {
        self.id = id
        self.displayName = displayName ?? id
        self.handler = handler
    }

    /// 记录入站请求并执行预设闭包返回模拟模型输出。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        let callIndex = lock.withLock { () -> Int in
            let current = captured.count
            captured.append(request)
            return current
        }
        let content = try handler(request, callIndex)
        return LLMResponse(
            providerId: id,
            modelName: "\(id)-model",
            content: content,
            latencyMs: LLMTestConstants.scriptedLatencyMs
        )
    }

    /// 返回固定就绪的健康探测状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }

    /// 返回迄今记录的全部推理请求列表。
    func requests() -> [LLMRequest] {
        lock.withLock { captured }
    }
}

/// 覆盖 LLMGateway 截止时间钳制、SingleWidgetVisualRefiner 下轮剩余门槛与 DesktopAgentService 轮次总预算的套件。
@Suite
@MainActor
struct BudgetDeadlineAndTurnGuardTests {
    /// 验证主 CLI 失败后剩余预算不足十五秒时跳过备选 CLI 并抛出包含预算提示的聚合不可用错误。
    @Test
    func llmGatewaySkipsFallbackCLIWhenRemainingBudgetDropsBelowFifteenSeconds() async throws {
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let deadlineMs = makeDeadlineMs(clock: clock, budgetSeconds: LLMTestConstants.deadlineFallbackBudgetSeconds)
        let primary = ClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in
            clock.advance(by: LLMTestConstants.deadlinePrimaryConsumedSeconds)
            throw SmartDesktopError.llmUnavailable(LLMTestConstants.deadlinePrimaryFailureReason)
        }
        let fallback = ClockSteppingProvider(id: LLMConstants.providerIdCodex) { _, _ in
            LLMTestConstants.validSchemaDraftJSON
        }
        let gateway = makeCLIOnlyGateway(primary: primary, fallback: fallback, clock: clock)
        let request = makeTimeoutTestRequest(timeoutSeconds: LLMTestConstants.deadlineOriginalTimeoutSeconds)

        var capturedError: SmartDesktopError?
        do {
            _ = try await gateway.complete(request, deadlineMs: deadlineMs)
        } catch let error as SmartDesktopError {
            capturedError = error
        }

        #expect(primary.requests().count == 1)
        #expect(fallback.requests().isEmpty)
        #expect(capturedError?.code == .llmUnavailable)
        #expect(capturedError?.userMessage.contains(LLMTestConstants.deadlinePrimaryFailureReason) == true)
        #expect(capturedError?.userMessage.contains(LLMTestConstants.deadlineBudgetExceededNeedle) == true)
    }

    /// 验证截止时间剩余三十秒而原始超时一百二十秒时发往提供者的请求超时被精确钳制为三十秒。
    @Test
    func llmGatewayClampsProviderTimeoutSecondsToRemainingDeadline() async throws {
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let deadlineMs = makeDeadlineMs(clock: clock, budgetSeconds: LLMTestConstants.deadlineRemainingThirtySeconds)
        let primary = ClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in
            LLMTestConstants.validSchemaDraftJSON
        }
        let unused = ClockSteppingProvider(id: LLMConstants.providerIdCodex) { _, _ in
            throw SmartDesktopError.llmUnavailable(LLMTestConstants.deadlinePrimaryFailureReason)
        }
        let gateway = makeCLIOnlyGateway(primary: primary, fallback: unused, clock: clock)
        let request = makeTimeoutTestRequest(timeoutSeconds: LLMTestConstants.deadlineOriginalTimeoutSeconds)

        _ = try await gateway.complete(request, deadlineMs: deadlineMs)
        let sent = try #require(primary.requests().first)
        #expect(sent.timeoutSeconds == LLMTestConstants.deadlineRemainingThirtySeconds)
    }

    /// 验证 generateVerifiedDraft 首轮校验审计失败且剩余不足十五秒时不发起次轮自修正并直抛首轮错误。
    @Test
    func generateVerifiedDraftSkipsSelfCorrectionWhenRemainingBudgetBelowFifteenSeconds() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let deadlineMs = makeDeadlineMs(clock: clock, budgetSeconds: LLMTestConstants.deadlineDraftBudgetSeconds)
        let primary = ClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in
            clock.advance(by: LLMTestConstants.deadlineDraftConsumedSeconds)
            return LLMTestConstants.unsafeSandboxDraftJSON
        }
        let unused = ClockSteppingProvider(id: LLMConstants.providerIdCodex) { _, _ in
            throw SmartDesktopError.llmUnavailable(LLMTestConstants.deadlinePrimaryFailureReason)
        }
        let gateway = makeCLIOnlyGateway(primary: primary, fallback: unused, clock: clock)
        let context = WidgetPromptContext(
            userPrompt: LLMTestConstants.sandboxPromptText,
            snapshot: store.currentSnapshot()
        )

        var capturedError: SmartDesktopError?
        do {
            _ = try await gateway.generateVerifiedDraft(context: context, deadlineMs: deadlineMs)
        } catch let error as SmartDesktopError {
            capturedError = error
        }

        #expect(primary.requests().count == 1)
        #expect(capturedError?.code == .llmInvalidOutput)
        #expect(capturedError?.userMessage.contains(LLMTestConstants.ruleNetworkFetch) == true)
    }

    /// 验证单组件首轮结束已耗两百秒剩余四十秒低于四十五秒门槛时不启动次轮精修。
    @Test
    func singleWidgetRefinerStopsBeforeRoundTwoWhenRemainingBelowFortyFiveSeconds() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let verifier = InspectingVisualVerifier { _, _, _ in
            clock.advance(by: LLMTestConstants.refinerAdvanceTwoHundredSeconds)
            return VisualCaptureResult(
                pngData: Data(LLMTestConstants.round1CapturedPNGBytes),
                domIssues: [],
                captureLatencyMs: LLMTestConstants.agentCaptureLatencyMs
            )
        }
        let provider = makeTwoRoundFailingFirstProvider()
        let gateway = makeSingleCLIProviderGateway(provider: provider, clock: clock)
        let service = WidgetGenerationService(
            store: store,
            gateway: gateway,
            clock: clock,
            visualVerifier: verifier
        )

        var capturedError: SmartDesktopError?
        do {
            _ = try await service.handlePrompt(
                requestId: LLMTestConstants.refinerMinRemainingRequestId,
                params: WidgetSubmitPromptParams(prompt: LLMTestConstants.qualityLoopPromptText),
                onStatus: { _ in }
            )
        } catch let error as SmartDesktopError {
            capturedError = error
        }

        #expect(capturedError?.code == .llmInvalidOutput)
        #expect(verifier.callCount() == 1)
        #expect(provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }.count == 1)
    }

    /// 验证外层 turnDeadlineMs 早于单组件二百四十秒硬预算时严格按较早的外层截止时间收口。
    @Test
    func singleWidgetRefinerHonorsEarlierOuterTurnDeadlineOverWidgetHardBudget() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let outerDeadlineMs = makeDeadlineMs(clock: clock, budgetSeconds: LLMTestConstants.refinerOuterTurnBudgetSeconds)
        let verifier = InspectingVisualVerifier { _, _, _ in
            clock.advance(by: LLMTestConstants.refinerOuterAdvanceSixtySeconds)
            return VisualCaptureResult(
                pngData: Data(LLMTestConstants.round1CapturedPNGBytes),
                domIssues: [],
                captureLatencyMs: LLMTestConstants.agentCaptureLatencyMs
            )
        }
        let provider = makeTwoRoundFailingFirstProvider()
        let executor = AgentToolExecutor(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider: provider, clock: clock),
            sessionStore: AgentSessionStore(),
            visualVerifier: verifier,
            clock: clock
        )
        var context = makeTurnContextWithDeadline(store: store, deadlineMs: outerDeadlineMs)
        let call = AgentPlannedToolCall(
            callId: "d-outer-deadline",
            tool: .designWidget,
            arguments: .designWidget(
                prompt: LLMTestConstants.qualityLoopPromptText,
                preferredGrid: LLMTestConstants.cleanRightRailPreferredGrid
            )
        )

        let output = await executor.execute(call: call, context: &context)
        #expect(output.summary.status == .failed)
        #expect(output.errorKind == LLMConstants.agentErrorKindQualityRejected)
        #expect(verifier.callCount() == 1)
        #expect(provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }.count == 1)
    }

    /// 构造携带指定外层轮次截止时间戳的单轮工具执行上下文。
    private func makeTurnContextWithDeadline(
        store: DesktopStateService,
        deadlineMs: Int64
    ) -> AgentTurnExecutionContext {
        let snapshot = store.currentSnapshot()
        let params = AssistantSendMessageParams(
            sessionId: LLMTestConstants.agentSessionPrimary,
            message: LLMTestConstants.qualityLoopPromptText
        )
        return AgentTurnExecutionContext(
            sessionId: LLMTestConstants.agentSessionPrimary,
            turnId: LLMTestConstants.refinerOuterDeadlineTurnId,
            userMessage: LLMTestConstants.qualityLoopPromptText,
            lockedGuard: LockedWidgetGuard(initialSnapshot: snapshot, previousPending: nil, params: params),
            turnDeadlineMs: deadlineMs
        )
    }

    /// 验证 Step 0 消耗至剩余不足二十五秒且未走快路径时不再发 Step 1 并完整保留改动、检查点与快照。
    @Test
    func desktopAgentConvergesWithTurnBudgetReplyBeforeStepOneAndPreservesStepZeroState() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let sessionStore = AgentSessionStore()
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let archiveCall = makeAgentToolCallDict(
            callId: "c-budget-archive",
            tool: .archiveWidgets,
            arguments: ["widgetIds": [M1SeedConstants.inboxDockId]]
        )
        let step0JSON = try encodeAgentStepJSON(
            toolCalls: [archiveCall],
            finishAfterTools: false
        )
        let step1JSON = try encodeAgentStepJSON(finalReply: "should-not-run-step-1")
        let provider = ClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, index in
            if index == 0 {
                clock.advance(by: LLMTestConstants.agentBudgetAdvanceSeconds)
                return step0JSON
            }
            return step1JSON
        }
        let unused = ClockSteppingProvider(id: LLMTestConstants.unusedProviderId) { _, _ in
            throw SmartDesktopError.llmUnavailable(LLMTestConstants.deadlinePrimaryFailureReason)
        }
        let gateway = makeCLIOnlyGateway(primary: provider, fallback: unused, clock: clock)
        let agent = DesktopAgentService(
            store: store,
            gateway: gateway,
            sessionStore: sessionStore,
            clock: clock
        )

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.agentBudgetTurnMessage)
        #expect(provider.requests().count == 1)
        #expect(turn.result.reply == LLMConstants.agentTurnBudgetExceededReply)
        #expect(turn.result.toolCalls.count == 1)
        #expect(turn.result.toolCalls.first?.tool == .archiveWidgets)
        #expect(turn.result.toolCalls.first?.status == .completed)
        #expect(turn.result.canUndo == true)
        #expect(await sessionStore.checkpointCount(for: LLMTestConstants.agentSessionPrimary) == 1)
        #expect(turn.result.snapshot.archivedWidgets.contains { $0.id == M1SeedConstants.inboxDockId })
        #expect(!turn.result.snapshot.widgets.contains { $0.id == M1SeedConstants.inboxDockId })
    }

    /// 计算基于测试时钟当前时刻偏移指定预算秒数的毫秒截止时间戳。
    private func makeDeadlineMs(clock: MutableTestClock, budgetSeconds: TimeInterval) -> Int64 {
        clock.nowTimestampMs() + Int64((budgetSeconds * CoreConstants.millisecondsPerSecond).rounded())
    }

    /// 构造带可控时钟的 cli_only 双通道隔离测试网关。
    private func makeCLIOnlyGateway(
        primary: any LLMProvider,
        fallback: any LLMProvider,
        clock: MutableTestClock
    ) -> LLMGateway {
        let unused = ClockSteppingProvider(id: LLMTestConstants.unusedProviderId) { _, _ in
            throw SmartDesktopError.llmUnavailable(LLMTestConstants.deadlinePrimaryFailureReason)
        }
        return LLMGateway(
            preferences: AIProviderPreferences(routeMode: .cliOnly, primaryCLI: .antigravity),
            antigravityProvider: primary,
            codexProvider: fallback,
            localProvider: unused,
            geminiProvider: unused,
            clock: clock
        )
    }

    /// 构造注入指定可控时钟与单一脚本化主通道的隔离测试网关。
    private func makeSingleCLIProviderGateway(
        provider: TaskScriptedProvider,
        clock: MutableTestClock
    ) -> LLMGateway {
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        return LLMGateway(
            preferences: AIProviderPreferences(routeMode: .cliOnly, primaryCLI: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused,
            clock: clock
        )
    }

    /// 构造指定超时秒数的标准单次网关测试推理请求。
    private func makeTimeoutTestRequest(timeoutSeconds: TimeInterval) -> LLMRequest {
        LLMRequest(
            taskKind: .widgetSandboxCodeGen,
            systemPrompt: LLMTestConstants.sampleSystemPrompt,
            userPrompt: LLMTestConstants.sampleUserPrompt,
            timeoutSeconds: timeoutSeconds
        )
    }

    /// 构造首轮低分未达标且备有次轮草稿的脚本化提供者桩以验证不启动第二轮。
    private func makeTwoRoundFailingFirstProvider() -> TaskScriptedProvider {
        TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.qualityRound1DraftJSON),
                    .success(LLMTestConstants.qualityRound2DraftJSON),
                ],
                .visualReview: [
                    .success(LLMTestConstants.visionScore74JSON),
                    .success(LLMTestConstants.visionScore86JSON),
                ],
            ]
        )
    }
}

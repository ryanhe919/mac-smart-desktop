// 验证单组件三轮看图自愈、单调择优、无隐式耗时截断以及显式外部截止时间下的严格门禁边界。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖单组件三轮多模态看图自愈、单调择优与显式外部截止门禁边界的测试套件。
@Suite
@MainActor
struct WidgetQualitySelfHealTests {
    /// 验证三轮看图自愈依次携带上轮截图（52→74→89）通过落盘、回写 visualScore、发多轮进度并记诊断日志。
    @Test
    func threeRoundVisualSelfHealCarriesCapturedScreenshotsAndPersistsFinalPassingWidget() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let diagnostics = DiagnosticsRecorder()
        let round1PNG = Data(LLMTestConstants.round1CapturedPNGBytes)
        let round2PNG = Data(LLMTestConstants.round2CapturedPNGBytes)
        let round3PNG = Data(LLMTestConstants.round3CapturedPNGBytes)
        let verifier = makeSequentialPNGVerifier([round1PNG, round2PNG, round3PNG])
        let stepJSON = try makeCleanPreferredDesignStepJSON()
        let provider = makeAgentThreeRoundProvider(
            stepJSON: stepJSON,
            visionJSONs: [
                LLMTestConstants.visionScore40JSON,
                LLMTestConstants.visionScore68JSON,
                LLMTestConstants.visionScore86JSON,
            ]
        )
        let agent = DesktopAgentService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: verifier,
            diagnosticsRecorder: diagnostics
        )

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.qualityLoopPromptText)
        #expect(verifier.callCount() == LLMTestConstants.expectedThreeRoundsCount)
        #expect(turn.result.visualScore == LLMTestConstants.expectedScore89)
        let createdId = try #require(turn.result.toolCalls.first?.affectedWidgetIds.first)
        let persisted = try #require(store.widget(id: createdId))
        #expect(persisted.title == LLMTestConstants.qualityRound3Title)

        let genRequests = provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }
        #expect(genRequests.count == LLMTestConstants.expectedThreeRoundsCount)
        #expect(genRequests[0].attachments.isEmpty)
        #expect(genRequests[1].attachments.first?.data == round1PNG)
        #expect(genRequests[2].attachments.first?.data == round2PNG)

        let progressMessages = turn.collector.progressEvents.map(\.message)
        #expect(progressMessages.contains { $0.contains(LLMTestConstants.round1VerifyingProgressFragment) })
        #expect(progressMessages.contains { $0.contains(LLMTestConstants.round2VerifyingProgressFragment) })
        #expect(progressMessages.contains { $0.contains(LLMTestConstants.round3VerifyingProgressFragment) })
        #expect(progressMessages.contains { $0.contains(LLMTestConstants.refiningProgressFragment) })

        let review = try #require(diagnostics.snapshot().visualReviews.last)
        #expect(review.target == createdId)
        #expect(review.rounds == LLMTestConstants.expectedThreeRoundsCount)
        #expect(review.overallScore == LLMTestConstants.expectedScore89)
        #expect(review.passed)
    }

    /// 验证第 3 轮精修退化时单调保留第 2 轮更优版本并准确落盘与回写分数。
    @Test
    func threeRoundVisualSelfHealKeepsMonotonicallyBetterRoundTwoWhenRoundThreeRegresses() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let diagnostics = DiagnosticsRecorder()
        let verifier = makeSequentialPNGVerifier([
            Data(LLMTestConstants.round1CapturedPNGBytes),
            Data(LLMTestConstants.round2CapturedPNGBytes),
            Data(LLMTestConstants.round3CapturedPNGBytes),
        ])
        let stepJSON = try makeCleanPreferredDesignStepJSON()
        let provider = makeAgentThreeRoundProvider(
            stepJSON: stepJSON,
            visionJSONs: [
                LLMTestConstants.visionScore40JSON,
                LLMTestConstants.visionScore79JSON,
                LLMTestConstants.visionScore40JSON,
            ]
        )
        let agent = DesktopAgentService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: verifier,
            diagnosticsRecorder: diagnostics
        )

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.qualityLoopPromptText)
        #expect(verifier.callCount() == LLMTestConstants.expectedThreeRoundsCount)
        #expect(turn.result.visualScore == LLMTestConstants.expectedScore83)
        let createdId = try #require(turn.result.toolCalls.first?.affectedWidgetIds.first)
        let persisted = try #require(store.widget(id: createdId))
        #expect(persisted.title == LLMTestConstants.qualityRound2Title)

        let review = try #require(diagnostics.snapshot().visualReviews.last)
        #expect(review.rounds == LLMTestConstants.expectedThreeRoundsCount)
        #expect(review.overallScore == LLMTestConstants.expectedScore83)
        #expect(!review.passed)
    }

    /// 验证无外部截止时间时，长耗时（185s/240s）仍持续执行次轮精修直至达标落盘。
    @Test
    func refinementContinuesWithoutTruncationWhenNoExternalDeadline() async throws {
        let noDeadlineContinue = try await runExecutorBudgetCase(
            advanceSeconds: LLMTestConstants.hardBudgetAdvanceSeconds,
            explicitDeadlineBudgetSeconds: nil,
            visionJSONs: [LLMTestConstants.visionScore72JSON, LLMTestConstants.visionScore86JSON]
        )
        #expect(noDeadlineContinue.verifierCalls == LLMTestConstants.expectedTwoRoundsCount)
        #expect(noDeadlineContinue.output.summary.status == .completed)
        #expect(noDeadlineContinue.output.visualScore == LLMTestConstants.expectedScore89)
        #expect(noDeadlineContinue.storeCountDelta == 1)

        let p0NoDeadlineContinue = try await runExecutorBudgetCase(
            advanceSeconds: LLMTestConstants.belowHardBudgetAdvanceSeconds,
            explicitDeadlineBudgetSeconds: nil,
            visionJSONs: [LLMTestConstants.visionScore85WithP0JSON, LLMTestConstants.visionScore86JSON]
        )
        #expect(p0NoDeadlineContinue.verifierCalls == LLMTestConstants.expectedTwoRoundsCount)
        #expect(p0NoDeadlineContinue.output.summary.status == .completed)
        #expect(p0NoDeadlineContinue.output.visualScore == LLMTestConstants.expectedScore89)
        #expect(p0NoDeadlineContinue.storeCountDelta == 1)
    }

    /// 验证显式外部截止时间过期时提前结束精修，并按 80 分与零 P0 严格准入门禁收口或拒收。
    @Test
    func expiredExplicitDeadlineEnforcesStrictAcceptanceGate() async throws {
        let deadlineAccept82 = try await runExecutorBudgetCase(
            advanceSeconds: LLMTestConstants.hardBudgetOverAdvanceSeconds,
            explicitDeadlineBudgetSeconds: LLMTestConstants.explicitTightDeadlineBudgetSeconds,
            visionJSONs: [LLMTestConstants.visionScore78JSON]
        )
        #expect(deadlineAccept82.verifierCalls == 1)
        #expect(deadlineAccept82.output.summary.status == .completed)
        #expect(deadlineAccept82.output.visualScore == LLMTestConstants.expectedScore82)
        #expect(deadlineAccept82.storeCountDelta == 1)

        let deadlineReject79 = try await runExecutorBudgetCase(
            advanceSeconds: LLMTestConstants.hardBudgetOverAdvanceSeconds,
            explicitDeadlineBudgetSeconds: LLMTestConstants.explicitTightDeadlineBudgetSeconds,
            visionJSONs: [LLMTestConstants.visionScore74JSON]
        )
        #expect(deadlineReject79.verifierCalls == 1)
        #expect(deadlineReject79.output.summary.status == .failed)
        #expect(deadlineReject79.output.errorKind == LLMConstants.agentErrorKindQualityRejected)
        #expect(deadlineReject79.output.visualScore == LLMTestConstants.expectedScore79)
        #expect(deadlineReject79.storeCountDelta == 0)

        let deadlineRejectP0 = try await runExecutorBudgetCase(
            advanceSeconds: LLMTestConstants.hardBudgetOverAdvanceSeconds,
            explicitDeadlineBudgetSeconds: LLMTestConstants.explicitTightDeadlineBudgetSeconds,
            visionJSONs: [LLMTestConstants.visionScore85WithP0JSON]
        )
        #expect(deadlineRejectP0.verifierCalls == 1)
        #expect(deadlineRejectP0.output.summary.status == .failed)
        #expect(deadlineRejectP0.output.errorKind == LLMConstants.agentErrorKindQualityRejected)
        #expect(deadlineRejectP0.storeCountDelta == 0)
    }

    /// 在首轮审校进度点精准推进可控时钟以测试无外部截止持续精修与显式截止门禁分支。
    private func runExecutorBudgetCase(
        advanceSeconds: TimeInterval,
        explicitDeadlineBudgetSeconds: TimeInterval?,
        visionJSONs: [String]
    ) async throws -> (output: AgentToolExecutionOutput, verifierCalls: Int, storeCountDelta: Int) {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let initialCount = store.currentSnapshot().widgets.count
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.fixedStartEpochSeconds)
        let verifier = makeSequentialPNGVerifier([
            Data(LLMTestConstants.round1CapturedPNGBytes),
            Data(LLMTestConstants.round2CapturedPNGBytes),
            Data(LLMTestConstants.round3CapturedPNGBytes),
        ])
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.qualityRound1DraftJSON),
                    .success(LLMTestConstants.qualityRound2DraftJSON),
                    .success(LLMTestConstants.qualityRound3DraftJSON),
                ],
                .visualReview: visionJSONs.map { .success($0) },
            ]
        )
        let executor = AgentToolExecutor(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            sessionStore: AgentSessionStore(),
            visualVerifier: verifier,
            clock: clock
        )
        let explicitDeadlineMs = explicitDeadlineBudgetSeconds.map {
            clock.nowTimestampMs() + Int64(($0 * CoreConstants.millisecondsPerSecond).rounded())
        }
        var context = makeQualityLoopTurnContext(
            store: store,
            turnId: "turn-quality-self-heal",
            turnDeadlineMs: explicitDeadlineMs
        )
        let call = AgentPlannedToolCall(
            callId: "d-budget",
            tool: .designWidget,
            arguments: .designWidget(
                prompt: LLMTestConstants.qualityLoopPromptText,
                preferredGrid: LLMTestConstants.cleanRightRailPreferredGrid
            )
        )
        let output = await executor.execute(call: call, context: &context) { progressMessage in
            if progressMessage.contains(LLMTestConstants.round1VerifyingProgressFragment) {
                clock.advance(by: advanceSeconds)
            }
        }
        return (output, verifier.callCount(), store.currentSnapshot().widgets.count - initialCount)
    }

    /// 构造带首选右轨干净坐标的 design_widget 单步快路径决策 JSON 字符串。
    private func makeCleanPreferredDesignStepJSON() throws -> String {
        let rect = LLMTestConstants.cleanRightRailPreferredGrid
        return try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "d-loop",
                    tool: .designWidget,
                    arguments: [
                        "prompt": LLMTestConstants.qualityLoopPromptText,
                        "preferredGrid": ["x": rect.x, "y": rect.y, "w": rect.w, "h": rect.h],
                    ]
                ),
            ],
            finishAfterTools: true,
            finalReply: "已完成三轮看图自愈并落盘。"
        )
    }

    /// 按序返回指定 PNG 字节序列的离屏渲染记录验证器。
    private func makeSequentialPNGVerifier(_ pngs: [Data]) -> InspectingVisualVerifier {
        InspectingVisualVerifier { _, _, index in
            let safeIndex = min(index, max(0, pngs.count - 1))
            let data = pngs.isEmpty ? Data(LLMTestConstants.round1CapturedPNGBytes) : pngs[safeIndex]
            return VisualCaptureResult(pngData: data, domIssues: [], captureLatencyMs: 12)
        }
    }

    /// 构造包含一步 Agent 规划与三轮沙箱生成和视觉审校队列的脚本化提供者桩。
    private func makeAgentThreeRoundProvider(
        stepJSON: String,
        visionJSONs: [String]
    ) -> TaskScriptedProvider {
        TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .agentStep: [.success(stepJSON)],
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.qualityRound1DraftJSON),
                    .success(LLMTestConstants.qualityRound2DraftJSON),
                    .success(LLMTestConstants.qualityRound3DraftJSON),
                ],
                .visualReview: visionJSONs.map { .success($0) },
            ]
        )
    }
}

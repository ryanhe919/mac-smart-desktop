// 验证 AgentToolExecutor 与 WidgetGenerationService 双路径严格 ≥ 80 且零 P0 拒收门禁与无验证器直落盘。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖对话设计工具与传统组件生成服务严格质量准入门禁拒收行为的测试套件。
@Suite
@MainActor
struct WidgetQualityAcceptanceGateTests {
    /// 验证 AgentToolExecutor 新建与美化在最高 79 分或残留 P0 时均严禁落盘、不建检查点并返回拒收观测。
    @Test
    func agentDesignAndBeautifyToolsRejectBelow80OrWithP0WithoutMutatingStoreOrCheckpoint() async throws {
        assertAcceptanceGatePredicateRules()
        try await assertAgentDesignRejected(
            visionJSON: LLMTestConstants.visionScore74JSON,
            expectedScore: LLMTestConstants.expectedScore79,
            expectedDefectSnippet: LLMTestConstants.p1DensityDefectDetail
        )
        try await assertAgentDesignRejected(
            visionJSON: LLMTestConstants.visionScore85WithP0JSON,
            expectedScore: LLMTestConstants.expectedP0CappedScore,
            expectedDefectSnippet: LLMTestConstants.p0ContrastDefectDetail
        )
        try await assertAgentBeautifyRejected(
            visionJSON: LLMTestConstants.visionScore74JSON,
            expectedScore: LLMTestConstants.expectedScore79,
            expectedDefectSnippet: LLMTestConstants.p1DensityDefectDetail
        )
        try await assertAgentBeautifyRejected(
            visionJSON: LLMTestConstants.visionScore85WithP0JSON,
            expectedScore: LLMTestConstants.expectedP0CappedScore,
            expectedDefectSnippet: LLMTestConstants.p0ContrastDefectDetail
        )
    }

    /// 验证 WidgetGenerationService 三轮后低于 80 或含 P0 时严禁落盘并抛 llmInvalidOutput，无验证器则直落盘。
    @Test
    func widgetGenerationServiceEnforcesAcceptanceGateAndAllowsDirectPersistWithoutVerifier() async throws {
        try await assertGenerationServiceRejects(visionJSON: LLMTestConstants.visionScore74JSON)
        try await assertGenerationServiceRejects(visionJSON: LLMTestConstants.visionScore85WithP0JSON)

        let store = try makeAgentDesktopService(includeExistingClock: false)
        let initialCount = store.currentSnapshot().widgets.count
        let collector = ReviewStatusCollector()
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.widgetSandboxCodeGen: [.success(LLMTestConstants.qualityRound1DraftJSON)]]
        )
        let service = WidgetGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: nil
        )
        let result = try await service.handlePrompt(
            requestId: LLMTestConstants.qualityNoVerifierRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.qualityLoopPromptText),
            onStatus: { collector.append($0) }
        )
        #expect(store.currentSnapshot().widgets.count == initialCount + 1)
        #expect(store.widget(id: result.widgetId)?.title == LLMTestConstants.qualityRound1Title)
        #expect(collector.events.last?.state == .ready)
    }

    /// 直接校验 meetsWidgetAcceptanceGate 面对 88 分含 P0、79 分无 P0 与 80 分零 P0 的判定边界。
    private func assertAcceptanceGatePredicateRules() {
        let p0Defect = VisualCritiqueDefect(
            widgetId: LLMTestConstants.agentClockWidgetId,
            severity: CoreConstants.visualDefectSeverityP0,
            category: "contrast",
            description: LLMTestConstants.p0ContrastDefectDetail,
            suggestion: "raise contrast"
        )
        let highWithP0 = VisualCritiqueReport(
            overallScore: LLMTestConstants.expectedDirectGateScore88,
            geometryScore: CoreConstants.aestheticMaxTotalScore,
            visionScore: LLMTestConstants.expectedDirectGateScore88,
            passed: false,
            summary: "high score with P0",
            defects: [p0Defect],
            rounds: LLMTestConstants.expectedThreeRoundsCount,
            providerUsed: LLMConstants.providerIdAntigravity
        )
        let score79Clean = VisualCritiqueReport(
            overallScore: LLMTestConstants.expectedScore79,
            geometryScore: CoreConstants.aestheticMaxTotalScore,
            visionScore: LLMTestConstants.expectedScore79,
            passed: false,
            summary: "79 clean",
            defects: [],
            rounds: LLMTestConstants.expectedThreeRoundsCount,
            providerUsed: LLMConstants.providerIdAntigravity
        )
        let score80Clean = VisualCritiqueReport(
            overallScore: CoreConstants.widgetQualityMinAcceptScore,
            geometryScore: CoreConstants.aestheticMaxTotalScore,
            visionScore: CoreConstants.widgetQualityMinAcceptScore,
            passed: false,
            summary: "80 clean",
            defects: [],
            rounds: LLMTestConstants.expectedThreeRoundsCount,
            providerUsed: LLMConstants.providerIdAntigravity
        )
        #expect(!VisualCritiqueService.meetsWidgetAcceptanceGate(highWithP0))
        #expect(!VisualCritiqueService.meetsWidgetAcceptanceGate(score79Clean))
        #expect(VisualCritiqueService.meetsWidgetAcceptanceGate(score80Clean))
    }

    /// 验证 AgentToolExecutor 执行 design_widget 三轮均不达标时严禁写入存储或创建检查点。
    private func assertAgentDesignRejected(
        visionJSON: String,
        expectedScore: Int,
        expectedDefectSnippet: String
    ) async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let initialWidgets = store.currentSnapshot().widgets
        let sessionStore = AgentSessionStore()
        let verifier = makeThreeRoundPNGVerifier()
        let provider = makeThreeRoundWidgetProvider(visionJSONs: [visionJSON, visionJSON, visionJSON])
        let executor = AgentToolExecutor(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            sessionStore: sessionStore,
            visualVerifier: verifier
        )
        var context = makeQualityLoopTurnContext(store: store, turnId: "turn-quality-gate")
        let call = AgentPlannedToolCall(
            callId: "d-reject",
            tool: .designWidget,
            arguments: .designWidget(
                prompt: LLMTestConstants.qualityLoopPromptText,
                preferredGrid: LLMTestConstants.cleanRightRailPreferredGrid
            )
        )
        let output = await executor.execute(call: call, context: &context)
        #expect(verifier.callCount() == LLMTestConstants.expectedThreeRoundsCount)
        #expect(store.currentSnapshot().widgets == initialWidgets)
        #expect(await sessionStore.checkpointCount(for: LLMTestConstants.agentSessionPrimary) == 0)
        #expect(!context.hasSavedCheckpoint)
        #expect(output.summary.status == .failed)
        #expect(output.errorKind == LLMConstants.agentErrorKindQualityRejected)
        #expect(output.visualScore == expectedScore)
        #expect(output.observationForModel.contains(expectedDefectSnippet))
    }

    /// 验证 AgentToolExecutor 执行 beautify_or_edit_widget 三轮均不达标时保留原组件且不创建检查点。
    private func assertAgentBeautifyRejected(
        visionJSON: String,
        expectedScore: Int,
        expectedDefectSnippet: String
    ) async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let originalClock = try #require(store.widget(id: LLMTestConstants.agentClockWidgetId))
        let sessionStore = AgentSessionStore()
        let verifier = makeThreeRoundPNGVerifier()
        let provider = makeThreeRoundWidgetProvider(visionJSONs: [visionJSON, visionJSON, visionJSON])
        let executor = AgentToolExecutor(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            sessionStore: sessionStore,
            visualVerifier: verifier
        )
        var context = makeQualityLoopTurnContext(store: store, turnId: "turn-quality-gate")
        let call = AgentPlannedToolCall(
            callId: "b-reject",
            tool: .beautifyOrEditWidget,
            arguments: .beautifyOrEditWidget(
                widgetId: LLMTestConstants.agentClockWidgetId,
                prompt: LLMTestConstants.agentBeautifyPrompt,
                targetGrid: nil
            )
        )
        let output = await executor.execute(call: call, context: &context)
        #expect(verifier.callCount() == LLMTestConstants.expectedThreeRoundsCount)
        #expect(store.widget(id: LLMTestConstants.agentClockWidgetId) == originalClock)
        #expect(await sessionStore.checkpointCount(for: LLMTestConstants.agentSessionPrimary) == 0)
        #expect(!context.hasSavedCheckpoint)
        #expect(output.summary.status == .failed)
        #expect(output.errorKind == LLMConstants.agentErrorKindQualityRejected)
        #expect(output.visualScore == expectedScore)
        #expect(output.observationForModel.contains(expectedDefectSnippet))
    }

    /// 验证 WidgetGenerationService 三轮均不达标时严禁写入存储、抛出 llmInvalidOutput 并广播 error 状态。
    private func assertGenerationServiceRejects(visionJSON: String) async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let initialWidgets = store.currentSnapshot().widgets
        let collector = ReviewStatusCollector()
        let verifier = makeThreeRoundPNGVerifier()
        let provider = makeThreeRoundWidgetProvider(visionJSONs: [visionJSON, visionJSON, visionJSON])
        let service = WidgetGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: verifier
        )
        var capturedError: SmartDesktopError?
        do {
            _ = try await service.handlePrompt(
                requestId: LLMTestConstants.qualityGateRequestId,
                params: WidgetSubmitPromptParams(prompt: LLMTestConstants.qualityLoopPromptText),
                onStatus: { collector.append($0) }
            )
        } catch let error as SmartDesktopError {
            capturedError = error
        }
        #expect(verifier.callCount() == LLMTestConstants.expectedThreeRoundsCount)
        #expect(store.currentSnapshot().widgets == initialWidgets)
        #expect(capturedError?.code == .llmInvalidOutput)
        #expect(collector.events.last?.state == .error)
        #expect(collector.events.last?.errorCode == .llmInvalidOutput)
    }

    /// 构造三轮依次返回独立模拟截图且无 DOM 缺陷的记录验证器。
    private func makeThreeRoundPNGVerifier() -> InspectingVisualVerifier {
        let pngs = [
            Data(LLMTestConstants.round1CapturedPNGBytes),
            Data(LLMTestConstants.round2CapturedPNGBytes),
            Data(LLMTestConstants.round3CapturedPNGBytes),
        ]
        return InspectingVisualVerifier { _, _, index in
            let safeIndex = min(index, pngs.count - 1)
            return VisualCaptureResult(pngData: pngs[safeIndex], domIssues: [], captureLatencyMs: 12)
        }
    }

    /// 构造包含三轮沙箱草稿与指定视觉审校队列的脚本化提供者桩。
    private func makeThreeRoundWidgetProvider(visionJSONs: [String]) -> TaskScriptedProvider {
        TaskScriptedProvider(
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
    }
}

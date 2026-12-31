// 验证审校报告瞬态 PNG 序列化隔离、单组件与整桌双模式权重分流、局部重排仿真防假重叠与第三轮溢出尺寸晋升。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 VisualCritiqueReport 瞬态 PNG、双模式分流、假重叠回归与溢出尺寸晋升的测试套件。
@Suite
@MainActor
struct VisualCritiqueDualModeAndReflowTests {
    /// 验证 VisualCritiqueReport 的 capturedPNGData 编码不落盘、解码为 nil 且内存态原样透传给精修轮次。
    @Test
    func visualCritiqueReportExcludesCapturedPNGDataFromJSONAndPassesInMemory() async throws {
        let round1PNG = Data(LLMTestConstants.round1CapturedPNGBytes)
        let report = VisualCritiqueReport(
            overallScore: LLMTestConstants.expectedScore52,
            geometryScore: CoreConstants.aestheticMaxTotalScore,
            visionScore: LLMTestConstants.visionScoreRegressed,
            passed: false,
            summary: LLMTestConstants.p1DensityDefectDetail,
            defects: [],
            rounds: 1,
            providerUsed: LLMConstants.providerIdAntigravity,
            capturedPNGData: round1PNG
        )
        #expect(report.capturedPNGData == round1PNG)

        let encoded = try JSONEncoder().encode(report)
        let encodedText = try #require(String(data: encoded, encoding: .utf8))
        let jsonObject = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(!encodedText.contains(LLMTestConstants.transientReportPNGKey))
        #expect(jsonObject[LLMTestConstants.transientReportPNGKey] == nil)

        let decoded = try JSONDecoder().decode(VisualCritiqueReport.self, from: encoded)
        #expect(decoded.capturedPNGData == nil)
        #expect(decoded.overallScore == report.overallScore)
        #expect(decoded.geometryScore == report.geometryScore)
        #expect(decoded.visionScore == report.visionScore)
        #expect(decoded.summary == report.summary)

        try await assertCapturedPNGForwardedToRefinementRound(round1PNG: round1PNG)
    }

    /// 验证 VisualCritiqueService 按 focusWidgetId 严格分流单组件 0.20/0.80 (>=85) 与整桌 0.45/0.55 (>=82) 双模式。
    @Test
    func visualCritiqueServiceSplitsSingleWidgetAndFullDesktopModesWithDistinctWeightsAndThresholds() async throws {
        let snapshot = try makeAgentDesktopService(includeExistingClock: false).currentSnapshot()
        let verifier = makeCleanInspectingVerifier()
        let provider = makeDualModeReviewProvider()
        let service = VisualCritiqueService(gateway: makeSingleCLIProviderGateway(provider), visualVerifier: verifier)

        let singleReports = await [
            service.critique(snapshot: snapshot, focusWidgetId: M1SeedConstants.projectPodsId),
            service.critique(snapshot: snapshot, focusWidgetId: M1SeedConstants.projectPodsId),
            service.critique(snapshot: snapshot, focusWidgetId: M1SeedConstants.projectPodsId),
        ]
        let desktopReports = await [
            service.critique(snapshot: snapshot, focusWidgetId: nil),
            service.critique(snapshot: snapshot, focusWidgetId: nil),
            service.critique(snapshot: snapshot, focusWidgetId: nil),
        ]

        assertDualModeScoreBoundaries(single: singleReports, desktop: desktopReports)
        #expect(verifier.targets() == [
            M1SeedConstants.projectPodsId,
            M1SeedConstants.projectPodsId,
            M1SeedConstants.projectPodsId,
            nil,
            nil,
            nil,
        ])
        let prompts = provider.requests().map(\.systemPrompt)
        #expect(prompts.prefix(3).allSatisfy { $0 == LLMConstants.visualCritiqueSingleWidgetSystemPrompt })
        #expect(prompts.suffix(3).allSatisfy { $0 == LLMConstants.visualCritiqueDesktopSystemPrompt })
    }

    /// 验证新建与美化传入重叠坐标时仿真快照轻推未锁定邻居消除假重叠，撞锁定锚点时安全回退。
    @Test
    func designAndBeautifySimulationSnapshotsReflowUnlockedNeighborsWithoutFakeOverlapAndFallbackOnLocked() async throws {
        try await assertDesignPreferredGridReflowsUnlockedNeighbor()
        try await assertBeautifyTargetGridReflowsUnlockedNeighbor()
        try await assertLockedCollisionFallbacksProduceZeroOverlap()
    }

    /// 验证无首选坐标的 S 尺寸新建组件连续两轮溢出裁切后，第 3 轮获准晋升至 M (4x2) 并按新尺寸仿真验证。
    @Test
    func roundThreePromotesSizeFromSmallToMediumAfterTwoConsecutiveOverflows() async throws {
        try await runOverflowPromotionCase(
            round3DraftJSON: LLMTestConstants.qualityRound3PromotedMediumDraftJSON,
            expectedTitle: LLMTestConstants.qualityRound3PromotedTitle
        )
        try await runOverflowPromotionCase(
            round3DraftJSON: LLMTestConstants.qualityRound3DraftJSON,
            expectedTitle: LLMTestConstants.qualityRound3Title
        )
    }

    /// 验证首轮捕获的 PNG 截图字节在内存态透传为次轮生成请求的图像附件。
    private func assertCapturedPNGForwardedToRefinementRound(round1PNG: Data) async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let round2PNG = Data(LLMTestConstants.round2CapturedPNGBytes)
        let verifier = InspectingVisualVerifier { _, _, index in
            VisualCaptureResult(
                pngData: index == 0 ? round1PNG : round2PNG,
                domIssues: [],
                captureLatencyMs: LLMTestConstants.agentCaptureLatencyMs
            )
        }
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.qualityRound1DraftJSON),
                    .success(LLMTestConstants.qualityRound2DraftJSON),
                ],
                .visualReview: [
                    .success(LLMTestConstants.visionScore40JSON),
                    .success(LLMTestConstants.visionScore86JSON),
                ],
            ]
        )
        let service = WidgetGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: verifier
        )
        _ = try await service.handlePrompt(
            requestId: LLMTestConstants.qualityGateRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.qualityLoopPromptText),
            onStatus: { _ in }
        )
        let genRequests = provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }
        #expect(genRequests.count == LLMTestConstants.expectedTwoRoundsCount)
        #expect(genRequests[0].attachments.isEmpty)
        #expect(genRequests[1].attachments.map(\.filename) == [LLMConstants.agentWidgetSnapshotFilename])
        #expect(genRequests[1].attachments.first?.data == round1PNG)
    }

    /// 验证 design_widget 传入与未锁定组件重叠的 preferredGrid 时仿真快照局部轻推邻居且零重叠。
    private func assertDesignPreferredGridReflowsUnlockedNeighbor() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let originalDevPortsRect = try #require(store.widget(id: M1SeedConstants.devPortsId)?.grid)
        let verifier = makeCleanInspectingVerifier()
        let provider = makeSingleRoundPassProvider(draftJSON: LLMTestConstants.qualityRound1DraftJSON)
        let executor = makeExecutor(store: store, provider: provider, verifier: verifier)
        var context = makeQualityLoopTurnContext(store: store, turnId: "turn-reflow-check")

        let call = AgentPlannedToolCall(
            callId: "d-overlap-unlocked",
            tool: .designWidget,
            arguments: .designWidget(
                prompt: LLMTestConstants.qualityLoopPromptText,
                preferredGrid: LLMTestConstants.overlapUnlockedPreferredGrid
            )
        )
        let output = await executor.execute(call: call, context: &context)
        #expect(output.summary.status == .completed)
        let simulated = try #require(verifier.snapshots().first)
        let createdId = try #require(output.summary.affectedWidgetIds.first)
        #expect(simulated.widgets.first { $0.id == createdId }?.grid == LLMTestConstants.overlapUnlockedPreferredGrid)
        #expect(simulated.widgets.first { $0.id == M1SeedConstants.devPortsId }?.grid != originalDevPortsRect)
        #expect(hasNoGridOverlap(simulated.widgets))
    }

    /// 验证 beautify_or_edit_widget 传入与未锁定邻居重叠的 targetGrid 时仿真快照局部轻推邻居且零重叠。
    private func assertBeautifyTargetGridReflowsUnlockedNeighbor() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let originalDevPortsRect = try #require(store.widget(id: M1SeedConstants.devPortsId)?.grid)
        let verifier = makeCleanInspectingVerifier()
        let provider = makeSingleRoundPassProvider(draftJSON: LLMTestConstants.agentBeautifiedClockDraftJSON)
        let executor = makeExecutor(store: store, provider: provider, verifier: verifier)
        var context = makeQualityLoopTurnContext(store: store, turnId: "turn-reflow-check")

        let call = AgentPlannedToolCall(
            callId: "b-overlap-unlocked",
            tool: .beautifyOrEditWidget,
            arguments: .beautifyOrEditWidget(
                widgetId: LLMTestConstants.agentClockWidgetId,
                prompt: LLMTestConstants.agentBeautifyPrompt,
                targetGrid: LLMTestConstants.overlapUnlockedPreferredGrid
            )
        )
        let output = await executor.execute(call: call, context: &context)
        #expect(output.summary.status == .completed)
        let simulated = try #require(verifier.snapshots().first)
        let simClock = try #require(simulated.widgets.first { $0.id == LLMTestConstants.agentClockWidgetId })
        #expect(simClock.grid == LLMTestConstants.overlapUnlockedPreferredGrid)
        #expect(simulated.widgets.first { $0.id == M1SeedConstants.devPortsId }?.grid != originalDevPortsRect)
        #expect(hasNoGridOverlap(simulated.widgets))
    }

    /// 验证新建与美化撞击已锁定锚点时仿真快照保护锁定位置并安全回退无重叠。
    private func assertLockedCollisionFallbacksProduceZeroOverlap() async throws {
        try await assertDesignLockedCollisionFallback()
        try await assertBeautifyLockedCollisionFallback()
    }

    /// 验证 design_widget 撞击已锁定锚点时仿真快照回退无碰撞空位且保护锁定坐标。
    private func assertDesignLockedCollisionFallback() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let lockedRect = try #require(store.widget(id: M1SeedConstants.projectPodsId)?.grid)
        let verifier = makeCleanInspectingVerifier()
        let executor = makeExecutor(
            store: store,
            provider: makeSingleRoundPassProvider(draftJSON: LLMTestConstants.qualityRound1DraftJSON),
            verifier: verifier
        )
        var context = makeQualityLoopTurnContext(store: store, turnId: "turn-reflow-check")
        let output = await executor.execute(
            call: AgentPlannedToolCall(
                callId: "d-overlap-locked",
                tool: .designWidget,
                arguments: .designWidget(
                    prompt: LLMTestConstants.qualityLoopPromptText,
                    preferredGrid: LLMTestConstants.overlapLockedAnchorGrid
                )
            ),
            context: &context
        )
        #expect(output.summary.status == .completed)
        let simulated = try #require(verifier.snapshots().first)
        #expect(simulated.widgets.first { $0.id == M1SeedConstants.projectPodsId }?.grid == lockedRect)
        #expect(hasNoGridOverlap(simulated.widgets))
    }

    /// 验证 beautify_or_edit_widget 撞击已锁定锚点时仿真快照保持既有原位且保护锁定坐标。
    private func assertBeautifyLockedCollisionFallback() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let lockedRect = try #require(store.widget(id: M1SeedConstants.projectPodsId)?.grid)
        let originalClockRect = try #require(store.widget(id: LLMTestConstants.agentClockWidgetId)?.grid)
        let verifier = makeCleanInspectingVerifier()
        let executor = makeExecutor(
            store: store,
            provider: makeSingleRoundPassProvider(draftJSON: LLMTestConstants.agentBeautifiedClockDraftJSON),
            verifier: verifier
        )
        var context = makeQualityLoopTurnContext(store: store, turnId: "turn-reflow-check")
        _ = await executor.execute(
            call: AgentPlannedToolCall(
                callId: "b-overlap-locked",
                tool: .beautifyOrEditWidget,
                arguments: .beautifyOrEditWidget(
                    widgetId: LLMTestConstants.agentClockWidgetId,
                    prompt: LLMTestConstants.agentBeautifyPrompt,
                    targetGrid: LLMTestConstants.overlapLockedAnchorGrid
                )
            ),
            context: &context
        )
        let simulated = try #require(verifier.snapshots().first)
        #expect(simulated.widgets.first { $0.id == M1SeedConstants.projectPodsId }?.grid == lockedRect)
        #expect(simulated.widgets.first { $0.id == LLMTestConstants.agentClockWidgetId }?.grid == originalClockRect)
        #expect(hasNoGridOverlap(simulated.widgets))
    }

    /// 执行两轮连续溢出触发第三轮由 S 晋升至 M 的端到端验证并校验提示词、仿真尺寸与落盘尺寸。
    private func runOverflowPromotionCase(
        round3DraftJSON: String,
        expectedTitle: String
    ) async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let round2PNG = Data(LLMTestConstants.round2CapturedPNGBytes)
        let verifier = makeTwoRoundOverflowVerifier(round2PNG: round2PNG)
        let provider = makeOverflowPromotionProvider(round3DraftJSON: round3DraftJSON)
        let service = WidgetGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: verifier
        )
        let result = try await service.handlePrompt(
            requestId: LLMTestConstants.qualityGateRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.qualityLoopPromptText),
            onStatus: { _ in }
        )

        let genRequests = provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }
        #expect(genRequests.count == LLMTestConstants.expectedThreeRoundsCount)
        #expect(!genRequests[1].userPrompt.contains(LLMTestConstants.sizePromotionPromptHeader))
        #expect(genRequests[2].userPrompt.contains(LLMTestConstants.sizePromotionPromptHeader))
        #expect(genRequests[2].userPrompt.contains(LLMTestConstants.sizePromotionMediumFragment))
        #expect(genRequests[2].attachments.first?.data == round2PNG)

        let round3Sim = try #require(verifier.snapshots().last)
        let simWidget = try #require(round3Sim.widgets.first { $0.id == result.widgetId })
        #expect(simWidget.sizeHint == .medium)
        #expect(simWidget.grid.w == CoreConstants.sizeHintMediumWidth)
        #expect(simWidget.grid.h == CoreConstants.sizeHintMediumHeight)

        let persisted = try #require(store.widget(id: result.widgetId))
        #expect(persisted.title == expectedTitle)
        #expect(persisted.sizeHint == .medium)
        #expect(persisted.grid.w == CoreConstants.sizeHintMediumWidth)
        #expect(persisted.grid.h == CoreConstants.sizeHintMediumHeight)
    }

    /// 构造涵盖单组件与整桌六组边界得分的视觉评审提供者桩。
    private func makeDualModeReviewProvider() -> TaskScriptedProvider {
        TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .visualReview: [
                    .success(LLMTestConstants.dualModeVision70JSON),
                    .success(LLMTestConstants.dualModeVision80JSON),
                    .success(LLMTestConstants.dualModeVision81JSON),
                    .success(LLMTestConstants.dualModeVision70JSON),
                    .success(LLMTestConstants.dualModeVision65JSON),
                    .success(LLMTestConstants.dualModeVision67JSON),
                ],
            ]
        )
    }

    /// 断言单组件 0.20/0.80 (>=85) 与整桌 0.45/0.55 (>=82) 的融合分与通过阈值边界。
    private func assertDualModeScoreBoundaries(
        single: [VisualCritiqueReport],
        desktop: [VisualCritiqueReport]
    ) {
        #expect(single[0].overallScore == LLMTestConstants.dualModeExpectedWidget70Score)
        #expect(!single[0].passed)
        #expect(single[1].overallScore == LLMTestConstants.dualModeExpectedWidget84Score)
        #expect(!single[1].passed)
        #expect(single[2].overallScore == LLMTestConstants.dualModeExpectedWidget85Score)
        #expect(single[2].passed)
        #expect(desktop[0].overallScore == LLMTestConstants.dualModeExpectedDesktop70Score)
        #expect(desktop[0].passed)
        #expect(desktop[1].overallScore == LLMTestConstants.dualModeExpectedDesktop81Score)
        #expect(!desktop[1].passed)
        #expect(desktop[2].overallScore == LLMTestConstants.dualModeExpectedDesktop82Score)
        #expect(desktop[2].passed)
    }

    /// 构造前两轮返回内容溢出裁切缺陷、第三轮清零通过的离屏验证器桩。
    private func makeTwoRoundOverflowVerifier(round2PNG: Data) -> InspectingVisualVerifier {
        let round1PNG = Data(LLMTestConstants.round1CapturedPNGBytes)
        let round3PNG = Data(LLMTestConstants.round3CapturedPNGBytes)
        return InspectingVisualVerifier { snapshot, targetId, index in
            let png = index == 0 ? round1PNG : (index == 1 ? round2PNG : round3PNG)
            guard index < 2, let widgetId = targetId ?? snapshot.widgets.last?.id else {
                return VisualCaptureResult(pngData: png, domIssues: [], captureLatencyMs: 10)
            }
            let clipping = DOMVisualIssue(
                widgetId: widgetId,
                kind: .overflowClipping,
                detail: LLMTestConstants.overflowClippingDetail
            )
            return VisualCaptureResult(pngData: png, domIssues: [clipping], captureLatencyMs: 10)
        }
    }

    /// 构造两轮低分与第三轮高分达标的三轮溢出晋升测试提供者桩。
    private func makeOverflowPromotionProvider(round3DraftJSON: String) -> TaskScriptedProvider {
        TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.qualityRound1DraftJSON),
                    .success(LLMTestConstants.qualityRound2DraftJSON),
                    .success(round3DraftJSON),
                ],
                .visualReview: [
                    .success(LLMTestConstants.visionScore40JSON),
                    .success(LLMTestConstants.visionScore68JSON),
                    .success(LLMTestConstants.visionScore86JSON),
                ],
            ]
        )
    }

    /// 构造默认无 DOM 缺陷且返回固定截图的记录型离屏验证器。
    private func makeCleanInspectingVerifier() -> InspectingVisualVerifier {
        InspectingVisualVerifier { _, _, _ in
            VisualCaptureResult(
                pngData: Data(LLMTestConstants.round1CapturedPNGBytes),
                domIssues: [],
                captureLatencyMs: LLMTestConstants.agentCaptureLatencyMs
            )
        }
    }

    /// 构造单轮沙箱生成并高分通过审校的提供者桩。
    private func makeSingleRoundPassProvider(draftJSON: String) -> TaskScriptedProvider {
        TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [.success(draftJSON)],
                .visualReview: [.success(LLMTestConstants.visionScore86JSON)],
            ]
        )
    }

    /// 构造供局部重排回归使用的 AgentToolExecutor 测试实例。
    private func makeExecutor(
        store: DesktopStateService,
        provider: TaskScriptedProvider,
        verifier: InspectingVisualVerifier
    ) -> AgentToolExecutor {
        AgentToolExecutor(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            sessionStore: AgentSessionStore(),
            visualVerifier: verifier
        )
    }

    /// 校验一组活跃组件两两之间不存在任何网格矩形重叠。
    private func hasNoGridOverlap(_ widgets: [WidgetInstance]) -> Bool {
        for lhsIndex in widgets.indices {
            for rhsIndex in (lhsIndex + 1) ..< widgets.count {
                let lhs = widgets[lhsIndex].grid
                let rhs = widgets[rhsIndex].grid
                let overlapped = lhs.x < rhs.x + rhs.w
                    && rhs.x < lhs.x + lhs.w
                    && lhs.y < rhs.y + rhs.h
                    && rhs.y < lhs.y + lhs.h
                if overlapped {
                    return false
                }
            }
        }
        return true
    }
}

// 验证单组件在中央呼吸区审校解除误杀直通首轮，且越界或重叠时仍严格触发六十五分封顶拦截。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 VisualCritiqueService、WidgetGenerationService 与 SingleWidgetVisualRefiner 单组件中央呼吸区审校的套件。
@Suite
@MainActor
struct FocusedCenterCritiqueTests {
    /// 验证中央呼吸区组件在零 DOM 缺陷且视觉九十二分时融合分达八十五通过、无几何噪声，且首轮即收敛不重写。
    @Test
    func focusedCenterWidgetPassesOnFirstRoundWithoutGeometryDefectsOrExtraRewrites() async throws {
        let store = try makeLockedSideRailsStateService(lockCenterTopAndBottom: true)
        let focusWidget = makeCenterSandboxWidget(
            id: LLMTestConstants.centerFocusWidgetId,
            grid: LLMTestConstants.centerFocusGrid
        )
        var critiqueSnapshot = store.currentSnapshot()
        critiqueSnapshot.widgets.append(focusWidget)

        let critiqueProvider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.visualReview: [.success(LLMTestConstants.centerVisionScore92JSON)]]
        )
        let critiqueVerifier = makeCleanCenterVerifier()
        let critiqueService = VisualCritiqueService(
            gateway: makeSingleCLIProviderGateway(critiqueProvider),
            visualVerifier: critiqueVerifier
        )
        let directReport = await critiqueService.critique(
            snapshot: critiqueSnapshot,
            focusWidgetId: focusWidget.id
        )
        #expect(directReport.overallScore >= CoreConstants.widgetQualityPassThreshold)
        #expect(directReport.passed)
        #expect(!directReport.defects.contains { $0.category == LLMConstants.visualDefectCategoryGeometry })

        try await assertGenerationServicePassesCenterSlotInOneRound()
        try await assertAgentRefinerPassesCenterPreferredGridInOneRound()
    }

    /// 验证聚焦组件自身越界或与活跃邻居重叠时，即便视觉九十二分仍被六十五分封顶并判定不通过。
    @Test
    func focusedCritiqueCapsAtSixtyFiveWhenWidgetIsOutOfBoundsOrOverlapping() async throws {
        try await assertFocusedIntegrityBlockerCapsAtSixtyFive(
            widgetId: LLMTestConstants.centerOutOfBoundsWidgetId,
            grid: LLMTestConstants.centerOutOfBoundsGrid
        )
        try await assertFocusedIntegrityBlockerCapsAtSixtyFive(
            widgetId: LLMTestConstants.centerOverlapWidgetId,
            grid: LLMTestConstants.centerOverlapGrid
        )
    }

    /// 验证 WidgetGenerationService 在仅余中央槽位时首轮即达标落盘，不浪费第二或第三轮重写。
    private func assertGenerationServicePassesCenterSlotInOneRound() async throws {
        let store = try makeLockedSideRailsStateService(lockCenterTopAndBottom: true)
        let verifier = makeCleanCenterVerifier()
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.centerMediumDraftJSON),
                    .success(LLMTestConstants.qualityRound2DraftJSON),
                ],
                .visualReview: [.success(LLMTestConstants.centerVisionScore92JSON)],
            ]
        )
        let service = WidgetGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: verifier
        )
        let result = try await service.handlePrompt(
            requestId: LLMTestConstants.centerFocusRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.qualityLoopPromptText),
            onStatus: { _ in }
        )
        let persisted = try #require(store.widget(id: result.widgetId))
        #expect(persisted.grid == LLMTestConstants.centerFocusGrid)
        #expect(verifier.callCount() == 1)
        #expect(provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }.count == 1)
    }

    /// 验证 AgentToolExecutor 经 SingleWidgetVisualRefiner 审核中央首选槽位时首轮即通过不触发次轮精修。
    private func assertAgentRefinerPassesCenterPreferredGridInOneRound() async throws {
        let store = try makeLockedSideRailsStateService(lockCenterTopAndBottom: false)
        let verifier = makeCleanCenterVerifier()
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.centerMediumDraftJSON),
                    .success(LLMTestConstants.qualityRound2DraftJSON),
                ],
                .visualReview: [.success(LLMTestConstants.centerVisionScore92JSON)],
            ]
        )
        let executor = AgentToolExecutor(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            sessionStore: AgentSessionStore(),
            visualVerifier: verifier
        )
        var context = makeQualityLoopTurnContext(store: store, turnId: "turn-center-pass")
        let call = AgentPlannedToolCall(
            callId: "d-center-pass",
            tool: .designWidget,
            arguments: .designWidget(
                prompt: LLMTestConstants.qualityLoopPromptText,
                preferredGrid: LLMTestConstants.centerFocusGrid
            )
        )
        let output = await executor.execute(call: call, context: &context)
        #expect(output.summary.status == .completed)
        #expect((output.visualScore ?? 0) >= CoreConstants.widgetQualityPassThreshold)
        #expect(verifier.callCount() == 1)
        #expect(provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }.count == 1)
    }

    /// 验证指定越界或重叠坐标的聚焦组件在 VisualCritiqueService 中被六十五分硬封顶且不通过。
    private func assertFocusedIntegrityBlockerCapsAtSixtyFive(
        widgetId: String,
        grid: GridRect
    ) async throws {
        let store = try makeLockedSideRailsStateService(lockCenterTopAndBottom: false)
        var snapshot = store.currentSnapshot()
        snapshot.widgets.append(makeCenterSandboxWidget(id: widgetId, grid: grid))

        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.visualReview: [.success(LLMTestConstants.centerVisionScore92JSON)]]
        )
        let service = VisualCritiqueService(
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: makeCleanCenterVerifier()
        )
        let report = await service.critique(snapshot: snapshot, focusWidgetId: widgetId)
        #expect(!report.passed)
        #expect(report.overallScore <= LLMConstants.visualCritiqueP0ScoreCap)
    }

    /// 构造左右轨全部锁定占满且可选锁定中央上下带仅留中央四乘二空位的内存桌面状态服务。
    private func makeLockedSideRailsStateService(
        lockCenterTopAndBottom: Bool
    ) throws -> DesktopStateService {
        let database = try SQLiteDatabase.inMemory()
        let repo = WidgetRepository(database: database)
        var rects: [(String, GridRect)] = [
            ("w-rail-l1", GridRect(x: 0, y: 0, w: 4, h: 3)),
            ("w-rail-l2", GridRect(x: 0, y: 3, w: 4, h: 2)),
            ("w-rail-l3", GridRect(x: 0, y: 5, w: 4, h: 3)),
            ("w-rail-r1", GridRect(x: 8, y: 0, w: 4, h: 3)),
            ("w-rail-r2", GridRect(x: 8, y: 3, w: 4, h: 2)),
            ("w-rail-r3", GridRect(x: 8, y: 5, w: 4, h: 3)),
        ]
        if lockCenterTopAndBottom {
            rects.append(("w-center-top", GridRect(x: 4, y: 0, w: 4, h: 2)))
            rects.append(("w-center-bottom", GridRect(x: 4, y: 4, w: 4, h: 4)))
        }
        let widgets = rects.map { id, rect in
            makeLockedAnchorWidget(id: id, grid: rect)
        }
        try repo.upsertBatch(widgets)
        let tz = try #require(TimeZone(identifier: LLMTestConstants.utcTimeZoneIdentifier))
        return try DesktopStateService(database: database, timeZoneProvider: { tz })
    }

    /// 构造单个锁定便签锚点组件用于占满轨道或中央边界。
    private func makeLockedAnchorWidget(id: String, grid: GridRect) -> WidgetInstance {
        WidgetInstance(
            id: id,
            title: id,
            source: .auto,
            status: .active,
            locked: true,
            sizeHint: LayoutSolver.inferredSizeHint(for: grid),
            grid: grid,
            priorityScore: LLMTestConstants.fullLockPriority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            version: LLMTestConstants.initialWidgetVersion,
            createdAt: LLMTestConstants.auditTimestampMs,
            updatedAt: LLMTestConstants.auditTimestampMs,
            lastInteractedAt: LLMTestConstants.auditTimestampMs,
            payload: .schema(.quickNote(QuickNoteConfig(placeholder: "", monospace: true, copyable: true)))
        )
    }

    /// 构造位于指定坐标的合法沙箱测试组件用于单组件审校断言。
    private func makeCenterSandboxWidget(id: String, grid: GridRect) -> WidgetInstance {
        let bundle = SandboxMetadata(
            bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
            html: LLMTestConstants.validSandboxHTML,
            cspProfile: CoreConstants.sandboxStrictCSPProfile,
            auditedAt: LLMTestConstants.auditTimestampMs,
            contentHash: SandboxCodeAuditor.sha256Hex(of: LLMTestConstants.validSandboxHTML)
        )
        return WidgetInstance(
            id: id,
            title: id,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: grid,
            priorityScore: LLMTestConstants.fullLockPriority,
            userPrompt: LLMTestConstants.qualityLoopPromptText,
            capabilities: WidgetCapabilities(subscriptions: [.systemTime], actions: [], storage: false),
            state: [:],
            version: LLMTestConstants.initialWidgetVersion,
            createdAt: LLMTestConstants.auditTimestampMs,
            updatedAt: LLMTestConstants.auditTimestampMs,
            lastInteractedAt: LLMTestConstants.auditTimestampMs,
            payload: .sandbox(bundle)
        )
    }

    /// 构造返回合法模拟截图且无 DOM 缺陷的记录型离屏验证器桩。
    private func makeCleanCenterVerifier() -> InspectingVisualVerifier {
        InspectingVisualVerifier { _, _, _ in
            VisualCaptureResult(
                pngData: Data(LLMTestConstants.round1CapturedPNGBytes),
                domIssues: [],
                captureLatencyMs: LLMTestConstants.agentCaptureLatencyMs
            )
        }
    }
}

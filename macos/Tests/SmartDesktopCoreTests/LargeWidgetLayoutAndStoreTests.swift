// 验证 XL 档位与四档面积推断、大型组件预算突破、存储尺寸保留钳位及大尺幅美学豁免。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖取消小组件最大尺寸限制后的核心域模型、求解器预算、双存储落位与聚焦美学评估测试套件。
@Suite
struct LargeWidgetLayoutAndStoreTests {
    /// 验证 SizeHint.extraLarge 对应 6×4 及 Codable 编码，且 inferredSizeHint 准确区分四档面积边界。
    @Test
    func sizeHintExtraLargeDimensionsAndInferredFourTierAreaBoundaries() throws {
        let dims = LayoutSolver.dimensions(for: .extraLarge)
        #expect(dims.w == CoreTestConstants.xlExpectedWidth)
        #expect(dims.h == CoreTestConstants.xlExpectedHeight)
        #expect(SizeHint.extraLarge.rawValue == CoreTestConstants.xlRawValue)

        let encoded = try JSONEncoder().encode(SizeHint.extraLarge)
        let decoded = try JSONDecoder().decode(SizeHint.self, from: encoded)
        #expect(decoded == .extraLarge)

        let areaCases: [(w: Int, h: Int, expected: SizeHint)] = [
            (CoreTestConstants.areaBoundarySmallMinW, CoreTestConstants.areaBoundarySmallMinH, .small),
            (CoreTestConstants.areaBoundarySmallMaxW, CoreTestConstants.areaBoundarySmallMaxH, .small),
            (CoreTestConstants.areaBoundaryMediumMinW, CoreTestConstants.areaBoundaryMediumMinH, .medium),
            (CoreTestConstants.areaBoundaryMediumMaxW, CoreTestConstants.areaBoundaryMediumMaxH, .medium),
            (CoreTestConstants.areaBoundaryLargeMinW, CoreTestConstants.areaBoundaryLargeMinH, .large),
            (CoreTestConstants.areaBoundaryLargeMaxW, CoreTestConstants.areaBoundaryLargeMaxH, .large),
            (CoreTestConstants.areaBoundaryXLMinW, CoreTestConstants.areaBoundaryXLMinH, .extraLarge),
            (CoreTestConstants.xlExpectedWidth, CoreTestConstants.xlExpectedHeight, .extraLarge),
            (CoreTestConstants.fullCanvasW, CoreTestConstants.fullCanvasH, .extraLarge),
        ]
        for entry in areaCases {
            let rect = GridRect(x: 0, y: 0, w: entry.w, h: entry.h)
            #expect(LayoutSolver.inferredSizeHint(for: rect) == entry.expected)
        }
    }

    /// 验证 LayoutSolver.solve 放行新请求与用户创建大型组件突破 38% 覆盖率预算，同时后台 auto 组件仍受预算限制。
    @Test
    func layoutSolverAllowsLargeUserAndRequestedWidgetsBeyondBudgetWhileCappingAuto() {
        let solver = LayoutSolver()
        let grid = GridConfig.defaultConfig
        let requestedLarge = makeWidget(
            id: CoreTestConstants.largeWidgetIdRequested,
            rect: GridRect(x: 0, y: 0, w: CoreTestConstants.largeCustomW, h: CoreTestConstants.largeCustomH),
            source: .auto
        )
        let requestedPlan = solver.solve(grid: grid, widgets: [requestedLarge], newlyRequestedIds: [requestedLarge.id])
        #expect(requestedPlan.activeWidgets.map(\.id) == [requestedLarge.id])
        #expect(requestedPlan.archivedWidgets.isEmpty)

        let fullCanvasWidget = makeWidget(
            id: CoreTestConstants.largeWidgetIdFullCanvas,
            rect: GridRect(x: 0, y: 0, w: CoreTestConstants.fullCanvasW, h: CoreTestConstants.fullCanvasH),
            source: .userPrompt
        )
        let fullPlan = solver.solve(grid: grid, widgets: [fullCanvasWidget])
        #expect(fullPlan.activeWidgets.map(\.id) == [fullCanvasWidget.id])
        #expect(fullPlan.activeWidgets.first?.grid == fullCanvasWidget.grid)

        let userLarge = makeWidget(
            id: CoreTestConstants.largeWidgetIdUserPrompt,
            rect: GridRect(x: 0, y: 0, w: CoreTestConstants.largeCustomW, h: CoreTestConstants.largeCustomH),
            source: .userPrompt
        )
        let autoLarge = makeWidget(
            id: CoreTestConstants.largeWidgetIdAutoOverflow,
            rect: GridRect(x: 0, y: 0, w: CoreTestConstants.largeCustomW, h: CoreTestConstants.largeCustomH),
            source: .auto
        )
        #expect(solver.solve(grid: grid, widgets: [userLarge]).activeWidgets.map(\.id) == [userLarge.id])
        let autoPlan = solver.solve(grid: grid, widgets: [autoLarge])
        #expect(autoPlan.activeWidgets.isEmpty)
        #expect(autoPlan.archivedWidgets.map(\.id) == [autoLarge.id])
        #expect(autoPlan.overflowCount == 1)
    }

    /// 验证 DesktopStateService 与 M0SnapshotStore 在 preferredGrid 为空时保留自定义大尺寸并安全钳位越界宽高。
    @Test
    @MainActor
    func storesPreserveCustomLargeGridAndClampOverflowWhenPreferredGridNil() throws {
        let stateService = try DesktopStateService(database: SQLiteDatabase.inMemory())
        try assertStoreLargeWidgetBehavior(stateService)

        let snapshotStore = M0SnapshotStore(
            nowProvider: { Date(timeIntervalSince1970: CoreTestConstants.initialClockSeconds) }
        )
        try assertStoreLargeWidgetBehavior(snapshotStore)
    }

    /// 验证聚焦美学评估对 6×4、居中 8×5、宽屏 12×2、竖屏 2×8 与满画布 12×8 豁免扣分并保留 4×2 扣分。
    @Test
    func focusedAestheticEvaluatorExemptsOversizedWidgetsAndKeepsStandardCenterPenalty() {
        let evaluator = LayoutAestheticEvaluator()
        let grid = GridConfig.defaultConfig
        let cornerPeer = makeWidget(
            id: CoreTestConstants.largeWidgetIdPeerAnchor,
            rect: GridRect(
                x: CoreTestConstants.peerNonAlignedX,
                y: CoreTestConstants.peerNonAlignedY,
                w: CoreTestConstants.areaBoundarySmallMaxW,
                h: CoreTestConstants.areaBoundarySmallMaxH
            ),
            source: .auto
        )
        let exemptCases: [(id: String, rect: GridRect, others: [WidgetInstance])] = [
            (
                CoreTestConstants.largeWidgetIdAestheticXL,
                GridRect(
                    x: CoreTestConstants.centeredXLX,
                    y: CoreTestConstants.centeredXLY,
                    w: CoreTestConstants.xlExpectedWidth,
                    h: CoreTestConstants.xlExpectedHeight
                ),
                [cornerPeer]
            ),
            (
                CoreTestConstants.largeWidgetIdAestheticCenter8x5,
                GridRect(
                    x: CoreTestConstants.centeredLargeX,
                    y: CoreTestConstants.centeredLargeY,
                    w: CoreTestConstants.largeCustomW,
                    h: CoreTestConstants.centeredLargeH
                ),
                [cornerPeer]
            ),
            (
                CoreTestConstants.largeWidgetIdAestheticWide,
                GridRect(x: 0, y: 0, w: CoreTestConstants.fullCanvasW, h: CoreTestConstants.widescreenH),
                []
            ),
            (
                CoreTestConstants.largeWidgetIdAestheticFull,
                GridRect(x: 0, y: 0, w: CoreTestConstants.fullCanvasW, h: CoreTestConstants.fullCanvasH),
                []
            ),
        ]
        for entry in exemptCases {
            let focused = makeWidget(id: entry.id, rect: entry.rect, source: .userPrompt)
            assertOversizedFocusedFullScores(evaluator, focused: focused, others: entry.others, grid: grid)
        }
        assertPortraitProportionAndStandardCenterRegression(evaluator: evaluator, grid: grid)
    }

    /// 验证整桌评估对大型用户组件免除 65 封顶、38% 超覆屏与 2.5 比例扣分，同时保留对 auto 中央入侵组件的硬阻断。
    @Test
    func wholeDesktopAestheticEvaluatorExemptsLargeUserWidgetsAndBlocksAutoCenterInvaders() {
        let evaluator = LayoutAestheticEvaluator()
        let grid = GridConfig.defaultConfig
        let user8x6 = makeWidget(
            id: CoreTestConstants.largeWidgetIdWholeUser8x6,
            rect: GridRect(
                x: CoreTestConstants.centeredLargeX,
                y: CoreTestConstants.centeredLargeY,
                w: CoreTestConstants.largeCustomW,
                h: CoreTestConstants.largeCustomH
            ),
            source: .userPrompt
        )
        let report8x6 = evaluator.evaluate(grid: grid, widgets: [user8x6])
        #expect(report8x6.passed)
        #expect(report8x6.overallScore > CoreConstants.aestheticHardBlockerScoreCap)
        #expect(report8x6.breathingScore == CoreConstants.aestheticMaxBreathingScore)

        let user10x6 = makeWidget(
            id: CoreTestConstants.largeWidgetIdWholeUser10x6,
            rect: GridRect(
                x: CoreTestConstants.symmetricWideX,
                y: CoreTestConstants.symmetricWideY,
                w: CoreTestConstants.symmetricWideW,
                h: CoreTestConstants.symmetricWideH
            ),
            source: .userPrompt
        )
        let report10x6 = evaluator.evaluate(grid: grid, widgets: [user10x6])
        #expect(report10x6.passed)
        #expect(report10x6.overallScore > CoreConstants.aestheticHardBlockerScoreCap)
        #expect(report10x6.cohesionScore == CoreConstants.aestheticMaxCohesionScore)
        #expect(report10x6.breathingScore == CoreConstants.aestheticMaxBreathingScore)

        let user12x2 = makeWidget(
            id: CoreTestConstants.largeWidgetIdWholeUser12x2,
            rect: GridRect(x: 0, y: 0, w: CoreTestConstants.fullCanvasW, h: CoreTestConstants.widescreenH),
            source: .userPrompt
        )
        let report12x2 = evaluator.evaluate(grid: grid, widgets: [user12x2])
        #expect(report12x2.passed)
        #expect(report12x2.overallScore > CoreConstants.aestheticHardBlockerScoreCap)
        #expect(report12x2.proportionScore == CoreConstants.aestheticMaxProportionScore)
        #expect(report12x2.breathingScore == CoreConstants.aestheticMaxBreathingScore)

        assertWholeDesktopBlocksAutoCenterInvaders(evaluator: evaluator, grid: grid)
    }

    /// 验证聚焦美学评估对奇宽居中 5×4 与对称留边 10×6 宽板均给出满分齐平与紧凑节奏并通过判定。
    @Test
    func focusedAestheticEvaluatorPassesAlignmentAndCohesionForOddWidthAndSymmetricWideWidgets() {
        let evaluator = LayoutAestheticEvaluator()
        let grid = GridConfig.defaultConfig
        let cornerPeer = makeWidget(
            id: CoreTestConstants.largeWidgetIdPeerAnchor,
            rect: GridRect(
                x: CoreTestConstants.peerNonAlignedX,
                y: CoreTestConstants.peerNonAlignedY,
                w: CoreTestConstants.areaBoundarySmallMaxW,
                h: CoreTestConstants.areaBoundarySmallMaxH
            ),
            source: .auto
        )
        let oddCentered = makeWidget(
            id: CoreTestConstants.largeWidgetIdFocusedOdd5x4,
            rect: GridRect(
                x: CoreTestConstants.oddCenteredX,
                y: CoreTestConstants.oddCenteredY,
                w: CoreTestConstants.oddCenteredW,
                h: CoreTestConstants.oddCenteredH
            ),
            source: .userPrompt
        )
        assertOversizedFocusedFullScores(evaluator, focused: oddCentered, others: [cornerPeer], grid: grid)

        let symmetricWide = makeWidget(
            id: CoreTestConstants.largeWidgetIdFocusedSym10x6,
            rect: GridRect(
                x: CoreTestConstants.symmetricWideX,
                y: CoreTestConstants.symmetricWideY,
                w: CoreTestConstants.symmetricWideW,
                h: CoreTestConstants.symmetricWideH
            ),
            source: .userPrompt
        )
        assertOversizedFocusedFullScores(evaluator, focused: symmetricWide, others: [], grid: grid)
    }

    /// 验证整桌评估仍对 auto 来源的标准与大尺幅中央入侵组件施加 65 分封顶硬阻断。
    private func assertWholeDesktopBlocksAutoCenterInvaders(
        evaluator: LayoutAestheticEvaluator,
        grid: GridConfig
    ) {
        let autoStandardCenter = makeWidget(
            id: CoreTestConstants.focusedCenterWidgetId,
            rect: GridRect(
                x: CoreTestConstants.focusedCenterX,
                y: CoreTestConstants.focusedCenterY,
                w: CoreTestConstants.focusedCenterW,
                h: CoreTestConstants.focusedCenterH
            ),
            source: .auto
        )
        let standardReport = evaluator.evaluate(grid: grid, widgets: [autoStandardCenter])
        #expect(!standardReport.passed)
        #expect(standardReport.overallScore <= CoreConstants.aestheticHardBlockerScoreCap)
        #expect(standardReport.issues.contains { $0.contains(CoreTestConstants.focusedBreathingKeyword) })

        let autoLargeCenter = makeWidget(
            id: CoreTestConstants.largeWidgetIdWholeAutoLarge,
            rect: GridRect(
                x: CoreTestConstants.centeredLargeX,
                y: CoreTestConstants.centeredLargeY,
                w: CoreTestConstants.largeCustomW,
                h: CoreTestConstants.largeCustomH
            ),
            source: .auto
        )
        let largeAutoReport = evaluator.evaluate(grid: grid, widgets: [autoLargeCenter])
        #expect(!largeAutoReport.passed)
        #expect(largeAutoReport.overallScore <= CoreConstants.aestheticHardBlockerScoreCap)
        #expect(largeAutoReport.issues.contains { $0.contains(CoreTestConstants.focusedBreathingKeyword) })
    }

    /// 验证竖屏 2×8 大组件免除比例扣分，且标准 4×2 居中组件仍严格触发中央呼吸区扣分回归。
    private func assertPortraitProportionAndStandardCenterRegression(
        evaluator: LayoutAestheticEvaluator,
        grid: GridConfig
    ) {
        let portraitTall = makeWidget(
            id: CoreTestConstants.largeWidgetIdAestheticTall,
            rect: GridRect(x: 0, y: 0, w: CoreTestConstants.portraitTallW, h: CoreTestConstants.fullCanvasH),
            source: .userPrompt
        )
        let tallReport = evaluator.evaluateFocusedWidget(grid: grid, widgets: [portraitTall], focusWidgetId: portraitTall.id)
        #expect(tallReport.proportionScore == CoreConstants.aestheticMaxProportionScore)
        #expect(tallReport.passed)

        let standardCenter = makeWidget(
            id: CoreTestConstants.focusedCenterWidgetId,
            rect: GridRect(
                x: CoreTestConstants.focusedCenterX,
                y: CoreTestConstants.focusedCenterY,
                w: CoreTestConstants.focusedCenterW,
                h: CoreTestConstants.focusedCenterH
            ),
            source: .auto
        )
        let centerReport = evaluator.evaluateFocusedWidget(
            grid: grid,
            widgets: [standardCenter],
            focusWidgetId: standardCenter.id
        )
        #expect(centerReport.breathingScore < CoreConstants.aestheticMaxBreathingScore)
        #expect(centerReport.issues.contains { $0.contains(CoreTestConstants.focusedBreathingKeyword) })
    }

    /// 针对任意 SnapshotStoring 实现验证 8×6、12×8 原样落位与 20×15 越界钳位至满画布边界。
    @MainActor
    private func assertStoreLargeWidgetBehavior(_ store: any SnapshotStoring) throws {
        let customEightBySix = makeWidget(
            id: CoreTestConstants.largeWidgetIdStoreCustom,
            rect: GridRect(x: 0, y: 0, w: CoreTestConstants.largeCustomW, h: CoreTestConstants.largeCustomH),
            source: .userPrompt
        )
        let afterCustom = try store.upsertGeneratedWidget(customEightBySix, isNew: true, preferredGrid: nil)
        let placedCustom = try #require(afterCustom.widgets.first { $0.id == customEightBySix.id })
        #expect(placedCustom.grid.w == CoreTestConstants.largeCustomW)
        #expect(placedCustom.grid.h == CoreTestConstants.largeCustomH)

        let fullCanvas = makeWidget(
            id: CoreTestConstants.largeWidgetIdStoreFull,
            rect: GridRect(x: 0, y: 0, w: CoreTestConstants.fullCanvasW, h: CoreTestConstants.fullCanvasH),
            source: .userPrompt
        )
        let afterFull = try store.upsertGeneratedWidget(fullCanvas, isNew: true, preferredGrid: nil)
        let placedFull = try #require(afterFull.widgets.first { $0.id == fullCanvas.id })
        #expect(placedFull.grid == GridRect(x: 0, y: 0, w: CoreTestConstants.fullCanvasW, h: CoreTestConstants.fullCanvasH))

        let overflowWidget = makeWidget(
            id: CoreTestConstants.largeWidgetIdStoreClamp,
            rect: GridRect(x: 0, y: 0, w: CoreTestConstants.overflowClampW, h: CoreTestConstants.overflowClampH),
            source: .userPrompt
        )
        let afterClamp = try store.upsertGeneratedWidget(overflowWidget, isNew: true, preferredGrid: nil)
        let placedClamped = try #require(afterClamp.widgets.first { $0.id == overflowWidget.id })
        #expect(placedClamped.grid.w == CoreTestConstants.fullCanvasW)
        #expect(placedClamped.grid.h == CoreTestConstants.fullCanvasH)
    }

    /// 断言大尺幅聚焦组件在呼吸区、齐平度、紧凑度与比例四维均获满分且综合判定通过。
    private func assertOversizedFocusedFullScores(
        _ evaluator: LayoutAestheticEvaluator,
        focused: WidgetInstance,
        others: [WidgetInstance],
        grid: GridConfig
    ) {
        let report = evaluator.evaluateFocusedWidget(
            grid: grid,
            widgets: others + [focused],
            focusWidgetId: focused.id
        )
        #expect(report.breathingScore == CoreConstants.aestheticMaxBreathingScore)
        #expect(report.alignmentScore == CoreConstants.aestheticMaxAlignmentScore)
        #expect(report.cohesionScore == CoreConstants.aestheticMaxCohesionScore)
        #expect(report.proportionScore == CoreConstants.aestheticMaxProportionScore)
        #expect(report.passed)
    }

    /// 构造指定标识、网格矩形与来源的轻量活跃小组件测试夹具。
    private func makeWidget(
        id: String,
        rect: GridRect,
        source: WidgetSource
    ) -> WidgetInstance {
        WidgetInstance(
            id: id,
            title: CoreTestConstants.largeWidgetTitle,
            source: source,
            status: .active,
            locked: false,
            sizeHint: LayoutSolver.inferredSizeHint(for: rect),
            grid: rect,
            priorityScore: CoreTestConstants.largeWidgetPriority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            version: CoreTestConstants.focusedDefaultVersion,
            createdAt: CoreTestConstants.initialClockMs,
            updatedAt: CoreTestConstants.initialClockMs,
            lastInteractedAt: CoreTestConstants.initialClockMs,
            payload: .schema(
                .quickNote(
                    QuickNoteConfig(
                        placeholder: CoreTestConstants.focusedNotePlaceholder,
                        monospace: true,
                        copyable: true
                    )
                )
            )
        )
    }
}

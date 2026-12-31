// 验证五维布局美学评估器、Bento 求解回退、AI 布局原子提交与可视化审校诊断日志。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 LayoutAestheticEvaluator、LayoutSolver Bento 回退、applyAILayout 与视觉诊断记录器的套件。
@Suite
struct LayoutAestheticAndAILayoutTests {
    /// 验证默认 4-4-4 黄金 Bento 夹具布局与空桌面在五维评估器下得分高于九十分且通过准入。
    @Test
    @MainActor
    func goldenFourFourFourBentoLayoutScoresHighAndPasses() throws {
        let evaluator = LayoutAestheticEvaluator()
        let emptyReport = evaluator.evaluate(grid: .defaultConfig, widgets: [])
        #expect(emptyReport.overallScore == CoreConstants.aestheticMaxTotalScore)
        #expect(emptyReport.passed)

        let service = try makeInMemoryStateService()
        let snapshot = service.currentSnapshot()
        let report = LayoutAestheticEvaluator.evaluate(grid: snapshot.grid, widgets: snapshot.widgets)

        #expect(report.overallScore >= CoreTestConstants.aestheticGoldenMinScore)
        #expect(report.passed)
        #expect(report.alignmentScore == CoreConstants.aestheticMaxAlignmentScore)
        #expect(report.breathingScore == CoreConstants.aestheticMaxBreathingScore)
        #expect(report.balanceScore == CoreConstants.aestheticMaxBalanceScore)
        #expect(report.cohesionScore == CoreConstants.aestheticMaxCohesionScore)
        #expect(report.proportionScore == CoreConstants.aestheticMaxProportionScore)
        #expect(report.issues.isEmpty)
    }

    /// 验证锯齿错位与一格孤缝在对应轨道对齐和紧凑度维度触发扣分与可读缺陷提示。
    @Test
    func evaluatorPenalizesSawtoothAlignmentAndSingleCellSlits() {
        let evaluator = LayoutAestheticEvaluator()
        let grid = GridConfig.defaultConfig

        let sawtoothWidgets = [
            makeWidget(id: "w-l1", rect: GridRect(x: 0, y: 0, w: 4, h: 3), template: .projectPods),
            makeWidget(id: "w-r1", rect: GridRect(x: CoreTestConstants.aestheticRightRailX, y: 0, w: 4, h: 2), template: .devPorts),
            makeWidget(id: "w-r2", rect: GridRect(x: CoreTestConstants.aestheticSawtoothMidX, y: 2, w: 3, h: 2), template: .inboxDock),
            makeWidget(id: "w-r3", rect: GridRect(x: CoreTestConstants.aestheticRightHalfX, y: 4, w: 2, h: 2), template: .quickNote),
        ]
        let sawtoothReport = evaluator.evaluate(grid: grid, widgets: sawtoothWidgets)
        #expect(sawtoothReport.alignmentScore < CoreConstants.aestheticMaxAlignmentScore)
        #expect(sawtoothReport.issues.contains { $0.contains("锯齿") })

        let slitWidgets = [
            makeWidget(id: "w-slit-1", rect: GridRect(x: CoreTestConstants.aestheticSlitX, y: 0, w: 3, h: 2), template: .devPorts),
            makeWidget(id: "w-slit-2", rect: GridRect(x: CoreTestConstants.aestheticSlitX, y: 3, w: 3, h: 2), template: .contextBrief),
        ]
        let slitReport = evaluator.evaluate(grid: grid, widgets: slitWidgets)
        #expect(slitReport.cohesionScore < CoreConstants.aestheticMaxCohesionScore)
        #expect(slitReport.issues.contains { $0.contains("一格孤立裂缝") })
    }

    /// 验证重心偏斜、细长宽高比与低于模板最小规格分别在重心和比例维度触发准确扣分。
    @Test
    func evaluatorPenalizesImbalanceSlenderAspectAndUndersizedTemplate() {
        let evaluator = LayoutAestheticEvaluator()
        let grid = GridConfig.defaultConfig

        let imbalancedWidgets = [
            makeWidget(id: "w-imbal-1", rect: GridRect(x: 0, y: 0, w: 4, h: 3), template: .projectPods),
            makeWidget(id: "w-imbal-2", rect: GridRect(x: 0, y: 3, w: 4, h: 2), template: .contextBrief),
            makeWidget(id: "w-imbal-3", rect: GridRect(x: 0, y: 5, w: 4, h: 2), template: .devPorts),
        ]
        let balanceReport = evaluator.evaluate(grid: grid, widgets: imbalancedWidgets)
        #expect(balanceReport.balanceScore < CoreConstants.aestheticMaxBalanceScore)
        #expect(balanceReport.issues.contains { $0.contains("重心严重失衡") })

        let slenderWidgets = [
            makeWidget(
                id: "w-slender",
                rect: GridRect(
                    x: 0,
                    y: 0,
                    w: CoreTestConstants.aestheticSlenderWidth,
                    h: CoreTestConstants.aestheticSlenderHeight
                ),
                template: .quickNote
            ),
            makeWidget(id: "w-tiny-pod", rect: GridRect(x: 10, y: 0, w: 2, h: 2), template: .projectPods),
        ]
        let proportionReport = evaluator.evaluate(grid: grid, widgets: slenderWidgets)
        #expect(proportionReport.proportionScore < CoreConstants.aestheticMaxProportionScore)
        #expect(proportionReport.issues.contains { $0.contains("比例过于细长") })
        #expect(proportionReport.issues.contains { $0.contains("低于其模板推荐规格") })
    }

    /// 验证中央呼吸区重度侵入、重叠、越界与超覆屏预算均触发六十五分硬封顶及拦截。
    @Test
    func evaluatorBlocksCenterInvasionOverlapOutOfBoundsAndOverCoverage() {
        let cases: [(widgets: [WidgetInstance], keyword: String)] = [
            (
                [makeWidget(id: "w-center", rect: GridRect(x: CoreTestConstants.aestheticCenterInvadeX, y: CoreTestConstants.aestheticCenterInvadeY, w: 4, h: 2), template: .devPorts)],
                "中央壁纸呼吸区"
            ),
            (
                [
                    makeWidget(id: "w-ov-1", rect: GridRect(x: 0, y: 0, w: 4, h: 3), template: .projectPods),
                    makeWidget(id: "w-ov-2", rect: GridRect(x: 2, y: 1, w: 4, h: 2), template: .devPorts),
                ],
                "重叠"
            ),
            (
                [makeWidget(id: "w-oob", rect: GridRect(x: CoreTestConstants.outOfBoundsGridX, y: 0, w: CoreTestConstants.outOfBoundsGridW, h: 2), template: .devPorts)],
                "超出"
            ),
            (
                [
                    makeWidget(id: "w-cov-1", rect: GridRect(x: 0, y: 0, w: CoreTestConstants.aestheticOverCoverageWidth, h: CoreTestConstants.aestheticOverCoverageHeight), template: .projectPods),
                    makeWidget(id: "w-cov-2", rect: GridRect(x: 7, y: 0, w: CoreTestConstants.aestheticOverCoverageWidth, h: CoreTestConstants.aestheticOverCoverageHeight), template: .devPorts),
                ],
                "覆屏预算上限"
            ),
        ]
        for testCase in cases {
            let report = LayoutAestheticEvaluator.evaluate(grid: .defaultConfig, widgets: testCase.widgets)
            #expect(!report.passed)
            #expect(report.overallScore <= CoreTestConstants.aestheticHardBlockerCap)
            #expect(report.issues.contains { $0.contains(testCase.keyword) })
        }
    }

    /// 验证七组件五十八格存量桌面传入覆屏上限覆盖后不再被六十五分误封顶，而撑大至六十格仍触发硬阻断。
    @Test
    func evaluatorAllowsLegacyFiftyEightCellDesktopOverrideAndBlocksExpansionToSixty() {
        let legacyWidgets = makeSevenWidgetLegacyDesktop(expandedToSixty: false)
        let legacyArea = legacyWidgets.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        #expect(legacyWidgets.count == CoreTestConstants.legacyOverCoverageWidgetCount)
        #expect(legacyArea == CoreTestConstants.legacyOverCoverageCells)
        #expect(legacyArea > CoreTestConstants.layoutMaxBudgetCells)

        let defaultReport = LayoutAestheticEvaluator.evaluate(grid: .defaultConfig, widgets: legacyWidgets)
        #expect(!defaultReport.passed)
        #expect(defaultReport.overallScore <= CoreTestConstants.aestheticHardBlockerCap)
        #expect(defaultReport.issues.contains { $0.contains("覆屏预算上限") })

        let overrideReport = LayoutAestheticEvaluator.evaluate(
            grid: .defaultConfig,
            widgets: legacyWidgets,
            maxAllowedAreaOverride: CoreTestConstants.legacyOverCoverageCells
        )
        #expect(overrideReport.passed)
        #expect(overrideReport.overallScore > CoreTestConstants.aestheticHardBlockerCap)
        #expect(overrideReport.overallScore >= CoreConstants.aestheticPassThreshold)
        #expect(!overrideReport.issues.contains { $0.contains("覆屏预算上限") })

        let expandedWidgets = makeSevenWidgetLegacyDesktop(expandedToSixty: true)
        let expandedArea = expandedWidgets.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        #expect(expandedArea == CoreTestConstants.legacyExpandedCells)

        let expandedReport = LayoutAestheticEvaluator.evaluate(
            grid: .defaultConfig,
            widgets: expandedWidgets,
            maxAllowedAreaOverride: CoreTestConstants.legacyOverCoverageCells
        )
        #expect(!expandedReport.passed)
        #expect(expandedReport.overallScore <= CoreTestConstants.aestheticHardBlockerCap)
        #expect(expandedReport.issues.contains { $0.contains("覆屏预算上限") })
    }

    /// 验证 LayoutSolver 优先选择 Bento 轨道齐平槽位及 solveBentoPlacements 保护锁定锚点。
    @Test
    func layoutSolverPrefersFlushBentoRailsAndDeterministicallyProtectsLockedAnchors() throws {
        let solver = LayoutSolver()
        let grid = GridConfig.defaultConfig
        let leftAnchor = makeWidget(id: "w-anchor-left", rect: GridRect(x: 0, y: 0, w: 4, h: 3), locked: true, priority: 0.95, template: .projectPods)
        let placed = try solver.findPlacement(w: 4, h: 2, grid: grid, existingActive: [leftAnchor])
        let alignsFlushRail = (placed.rect.x == 0 && placed.rect.y == 3)
            || (placed.rect.x == CoreTestConstants.aestheticRightRailX && placed.rect.y == 0)
        #expect(alignsFlushRail)
        #expect(rectsOverlap(placed.rect, leftAnchor.grid) == false)

        let messy = makeMessyWidgets(leftAnchor: leftAnchor)
        let beforeReport = LayoutAestheticEvaluator.evaluate(grid: grid, widgets: messy)
        let protectedMap = solver.solveBentoPlacements(grid: grid, widgets: messy, allowMovingLocked: false)
        #expect(protectedMap[leftAnchor.id] == leftAnchor.grid)
        #expect(protectedMap["w-locked-right"] == GridRect(x: 10, y: 2, w: 2, h: 2))
        #expect(hasAnyOverlap(Array(protectedMap.values)) == false)
        let afterReport = LayoutAestheticEvaluator.evaluate(grid: grid, widgets: applyPlacements(protectedMap, to: messy))
        #expect(afterReport.overallScore > beforeReport.overallScore)

        let fullMap = solver.solveBentoPlacements(grid: grid, widgets: messy, allowMovingLocked: true)
        #expect(fullMap.count == messy.count)
        #expect(hasAnyOverlap(Array(fullMap.values)) == false)
    }

    /// 验证 applyAILayout 在局部整理时绝对保锁不动，全桌重排移动锁定组件后完整保留原锁定标记与内容落盘 SQLite。
    @Test
    @MainActor
    func applyAILayoutEnforcesLockContractAndPersistsFullRepackToSQLite() throws {
        let (tempDir, dbURL) = try makeTempSQLiteLocation()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let service = try DesktopStateService(database: SQLiteDatabase(url: dbURL), clock: AutoPlanTestClock(initialMs: CoreTestConstants.initialClockMs))
        _ = try service.setLocked(widgetId: M1SeedConstants.projectPodsId, locked: true)
        _ = try service.setLocked(widgetId: M1SeedConstants.quickNoteId, locked: true)
        let lockedNoteBefore = try #require(service.widget(id: M1SeedConstants.quickNoteId))
        let lockedPodsBefore = try #require(service.widget(id: M1SeedConstants.projectPodsId))
        let unlockedPortsBefore = try #require(service.widget(id: M1SeedConstants.devPortsId))

        let protectedSnap = try service.applyAILayout(
            placements: [
                M1SeedConstants.projectPodsId: GridRect(x: 4, y: 0, w: 4, h: 3),
                M1SeedConstants.quickNoteId: GridRect(x: 8, y: 4, w: 2, h: 2),
                M1SeedConstants.devPortsId: GridRect(x: 8, y: 4, w: 4, h: 2),
            ],
            allowMovingLocked: false,
            updatedAtMs: CoreTestConstants.aiLayoutUpdatedAtMs
        )
        let keptPods = try #require(protectedSnap.widgets.first { $0.id == M1SeedConstants.projectPodsId })
        let keptNote = try #require(protectedSnap.widgets.first { $0.id == M1SeedConstants.quickNoteId })
        #expect(keptPods.grid == lockedPodsBefore.grid && keptPods.locked)
        #expect(keptNote.grid == lockedNoteBefore.grid && keptNote.locked)
        let movedPorts = try #require(protectedSnap.widgets.first { $0.id == M1SeedConstants.devPortsId })
        #expect(movedPorts.grid == GridRect(x: 8, y: 4, w: 4, h: 2))
        #expect(movedPorts.locked == false)
        #expect(movedPorts.version == unlockedPortsBefore.version + 1)

        _ = try service.applyAILayout(
            placements: makeMirroredFullPlacements(),
            allowMovingLocked: true,
            updatedAtMs: CoreTestConstants.aiLayoutUpdatedAtMs + 100
        )
        let reopened = try DesktopStateService(database: SQLiteDatabase(url: dbURL), clock: AutoPlanTestClock(initialMs: CoreTestConstants.initialClockMs))
        let persistedNote = try #require(reopened.widget(id: M1SeedConstants.quickNoteId))
        let persistedPods = try #require(reopened.widget(id: M1SeedConstants.projectPodsId))
        let persistedPorts = try #require(reopened.widget(id: M1SeedConstants.devPortsId))
        #expect(persistedNote.grid == GridRect(x: 2, y: 2, w: 2, h: 2))
        #expect(persistedNote.locked == true)
        #expect(persistedNote.state == lockedNoteBefore.state)
        #expect(persistedNote.userPrompt == lockedNoteBefore.userPrompt)
        #expect(persistedPods.grid == GridRect(x: 8, y: 0, w: 4, h: 3))
        #expect(persistedPods.locked == true)
        #expect(persistedPorts.locked == false)
    }

    /// 验证 applyAILayout 在单一边界拒绝越界坐标与重叠排布且保持已存快照无污染。
    @Test
    @MainActor
    func applyAILayoutRejectsOutOfBoundsAndOverlappingPlacements() throws {
        let service = try makeInMemoryStateService()
        let before = service.currentSnapshot()

        #expect {
            _ = try service.applyAILayout(
                placements: [M1SeedConstants.devPortsId: GridRect(x: 11, y: 0, w: 3, h: 2)],
                allowMovingLocked: false,
                updatedAtMs: CoreTestConstants.aiLayoutUpdatedAtMs
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .invalidParams
        }
        #expect {
            _ = try service.applyAILayout(
                placements: [
                    M1SeedConstants.devPortsId: GridRect(x: 0, y: 0, w: 4, h: 2),
                    M1SeedConstants.inboxDockId: GridRect(x: 2, y: 1, w: 2, h: 2),
                ],
                allowMovingLocked: true,
                updatedAtMs: CoreTestConstants.aiLayoutUpdatedAtMs
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .invalidParams
        }
        #expect(service.currentSnapshot().widgets == before.widgets)
    }

    /// 验证 DiagnosticsRecorder.recordVisualReview 严格执行环形缓冲上限并输出脱敏诊断摘要。
    @Test
    func diagnosticsRecorderCapsVisualReviewsRingBufferAndExportsRedactedSummary() throws {
        let recorder = DiagnosticsRecorder()
        for index in 0 ..< CoreTestConstants.visualReviewOverflowCount {
            recorder.recordVisualReview(
                target: CoreConstants.layoutPlanTargetWidgetId,
                rounds: CoreTestConstants.visualReviewSampleRounds,
                overallScore: CoreTestConstants.visualReviewSampleOverallScore,
                geometryScore: CoreTestConstants.visualReviewSampleGeoScore,
                visionScore: CoreTestConstants.visualReviewSampleVisionScore,
                passed: true,
                providerUsed: CoreTestConstants.visualReviewProviderTag,
                summary: "\(CoreTestConstants.visualReviewSummaryPrefix)\(index)",
                timestampMs: CoreTestConstants.aiLayoutUpdatedAtMs + Int64(index)
            )
        }

        let snap = recorder.snapshot()
        #expect(snap.visualReviews.count == CoreConstants.diagnosticsMaxVisualReviews)
        let firstKeptIndex = CoreTestConstants.visualReviewOverflowCount - CoreConstants.diagnosticsMaxVisualReviews
        #expect(snap.visualReviews.first?.summary == "\(CoreTestConstants.visualReviewSummaryPrefix)\(firstKeptIndex)")
        let lastEntry = try #require(snap.visualReviews.last)
        #expect(lastEntry.summary == "\(CoreTestConstants.visualReviewSummaryPrefix)\(CoreTestConstants.visualReviewOverflowCount - 1)")

        let summaryText = recorder.exportRedactedSummary()
        #expect(summaryText.contains(CoreTestConstants.visualReviewRedactedHeader))
        #expect(summaryText.contains("score=\(CoreTestConstants.visualReviewSampleOverallScore)/100"))
        #expect(summaryText.contains("geo=\(CoreTestConstants.visualReviewSampleGeoScore)"))
        #expect(summaryText.contains("vis=\(CoreTestConstants.visualReviewSampleVisionScore)"))
        #expect(summaryText.contains("provider=\(CoreTestConstants.visualReviewProviderTag)"))
        #expect(summaryText.contains(lastEntry.summary))
    }

    /// 构造默认 M1 种子内存状态服务供布局评估与边界测试复用。
    @MainActor
    private func makeInMemoryStateService() throws -> DesktopStateService {
        try DesktopStateService(
            database: SQLiteDatabase.inMemory(),
            clock: AutoPlanTestClock(initialMs: CoreTestConstants.initialClockMs)
        )
    }

    /// 创建独立临时目录并返回 SQLite 磁盘持久化数据库文件地址。
    private func makeTempSQLiteLocation() throws -> (URL, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(CoreTestConstants.aiLayoutSQLiteDirPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (dir, dir.appendingPathComponent(CoreTestConstants.aiLayoutSQLiteFileName))
    }

    /// 构造七张齐平双轨活跃组件模拟五十八格存量桌面或撑大至六十格的越限场景。
    private func makeSevenWidgetLegacyDesktop(expandedToSixty: Bool) -> [WidgetInstance] {
        let inboxHeight = expandedToSixty ? CoreTestConstants.legacyTallCardHeight : CoreTestConstants.layoutSmallSpan
        return [
            makeWidget(id: "w-leg-1", rect: GridRect(x: 0, y: 0, w: 4, h: 3), template: .projectPods),
            makeWidget(id: "w-leg-2", rect: GridRect(x: 0, y: 3, w: 4, h: 2), template: .contextBrief),
            makeWidget(id: "w-leg-3", rect: GridRect(x: 0, y: CoreTestConstants.legacyBottomRowY, w: 4, h: 2), template: .devPorts),
            makeWidget(id: "w-leg-4", rect: GridRect(x: CoreTestConstants.aestheticRightRailX, y: 0, w: 4, h: 3), template: .devPorts),
            makeWidget(id: "w-leg-5", rect: GridRect(x: CoreTestConstants.aestheticRightRailX, y: 3, w: 4, h: 2), template: .contextBrief),
            makeWidget(id: "w-leg-6", rect: GridRect(x: CoreTestConstants.aestheticRightRailX, y: CoreTestConstants.legacyBottomRowY, w: 2, h: inboxHeight), template: .inboxDock),
            makeWidget(id: "w-leg-7", rect: GridRect(x: CoreTestConstants.aestheticRightHalfX, y: CoreTestConstants.legacyBottomRowY, w: 2, h: CoreTestConstants.legacyTallCardHeight), template: .quickNote),
        ]
    }

    /// 构造包含左右锁定锚点与凌乱未锁定组件的确定性 Bento 重排输入集合。
    private func makeMessyWidgets(leftAnchor: WidgetInstance) -> [WidgetInstance] {
        [
            leftAnchor,
            makeWidget(id: "w-messy-1", rect: GridRect(x: 5, y: 2, w: 4, h: 2), locked: false, priority: 0.88, template: .devPorts),
            makeWidget(id: "w-messy-2", rect: GridRect(x: 1, y: 5, w: 4, h: 2), locked: false, priority: 0.82, template: .contextBrief),
            makeWidget(id: "w-messy-3", rect: GridRect(x: 9, y: 5, w: 2, h: 2), locked: false, priority: 0.75, template: .inboxDock),
            makeWidget(id: "w-locked-right", rect: GridRect(x: 10, y: 2, w: 2, h: 2), locked: true, priority: 0.91, template: .quickNote),
        ]
    }

    /// 返回左右镜像互换后的全量零重叠 4-4-4 黄金坐标映射表。
    private func makeMirroredFullPlacements() -> [String: GridRect] {
        [
            M1SeedConstants.projectPodsId: GridRect(x: 8, y: 0, w: 4, h: 3),
            M1SeedConstants.contextBriefId: GridRect(x: 8, y: 3, w: 4, h: 2),
            M1SeedConstants.devPortsId: GridRect(x: 0, y: 0, w: 4, h: 2),
            M1SeedConstants.inboxDockId: GridRect(x: 0, y: 2, w: 2, h: 2),
            M1SeedConstants.quickNoteId: GridRect(x: 2, y: 2, w: 2, h: 2),
        ]
    }

    /// 按模板类型构造用于布局美学与 Bento 求解测试的小组件实例。
    private func makeWidget(
        id: String,
        rect: GridRect,
        locked: Bool = false,
        priority: Double = 0.85,
        template: TestTemplateKind
    ) -> WidgetInstance {
        let spec: SchemaSpec
        switch template {
        case .projectPods:
            spec = .projectPods(ProjectPodsConfig(maxItems: 4, showGitDiff: true, showPorts: true, showITermBadge: true, actions: []))
        case .devPorts:
            spec = .devPorts(DevPortsConfig(maxItems: 5, showFramework: true, showProjectLink: true, actions: []))
        case .contextBrief:
            spec = .contextBrief(ContextBriefConfig(maxWorkstreams: 3, showRefreshButton: true))
        case .inboxDock:
            spec = .inboxDock(InboxDockConfig(maxItems: 4, kinds: [.download, .screenshot], showThumbnails: true, actions: []))
        case .quickNote:
            spec = .quickNote(QuickNoteConfig(placeholder: "note", monospace: true, copyable: true))
        }
        return WidgetInstance(
            id: id,
            title: id,
            source: .auto,
            status: .active,
            locked: locked,
            sizeHint: LayoutSolver.inferredSizeHint(for: rect),
            grid: rect,
            priorityScore: priority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            version: 1,
            createdAt: CoreTestConstants.initialClockMs,
            updatedAt: CoreTestConstants.initialClockMs,
            lastInteractedAt: CoreTestConstants.initialClockMs,
            payload: .schema(spec)
        )
    }

    /// 将候选坐标映射应用到组件数组副本以计算重排后美学得分。
    private func applyPlacements(_ placements: [String: GridRect], to widgets: [WidgetInstance]) -> [WidgetInstance] {
        widgets.map { widget in
            var copy = widget
            if let rect = placements[widget.id] {
                copy.grid = rect
            }
            return copy
        }
    }

    /// 检测两个网格矩形是否存在非零面积重叠。
    private func rectsOverlap(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        lhs.x < (rhs.x + rhs.w) && (lhs.x + lhs.w) > rhs.x && lhs.y < (rhs.y + rhs.h) && (lhs.y + lhs.h) > rhs.y
    }

    /// 检测矩形列表中是否存在任意一对网格重叠。
    private func hasAnyOverlap(_ rects: [GridRect]) -> Bool {
        for i in 0 ..< rects.count {
            for j in (i + 1) ..< rects.count where rectsOverlap(rects[i], rects[j]) {
                return true
            }
        }
        return false
    }
}

/// 标识布局美学单元测试构造内置模板规格的轻量枚举类型。
private enum TestTemplateKind {
    case projectPods
    case devPorts
    case contextBrief
    case inboxDock
    case quickNote
}

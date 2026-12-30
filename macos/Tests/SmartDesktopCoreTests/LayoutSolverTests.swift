// 验证 LayoutSolver 锁定锚点铁律、覆盖率预算、边缘留白、防抖动、腾挪规则与规则上下文简报生成。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖锚点感知排版求解器与规则上下文简报生成器的全部核心约束单元测试套件。
@Suite
struct LayoutSolverTests {
    /// 验证无论注入多少高优先级或新请求未锁定候选，全部锁定锚点坐标尺寸内容均纹丝不动且零重叠。
    @Test
    func lockedAnchorsRemainImmutableUnderHighPriorityCandidates() throws {
        let solver = LayoutSolver()
        let grid = GridConfig.defaultConfig
        let lockedPrimary = makeWidget(
            id: "w-locked-1",
            rect: GridRect(x: 0, y: 0, w: 4, h: 3),
            locked: true,
            priority: 0.10,
            content: "anchor-alpha"
        )
        let lockedSecondary = makeWidget(
            id: "w-locked-2",
            rect: GridRect(x: 8, y: 5, w: 4, h: 3),
            locked: true,
            priority: 0.12,
            content: "anchor-beta"
        )
        let candidates = (0 ..< CoreTestConstants.layoutCandidateCount).map { index in
            makeWidget(
                id: "w-cand-\(index)",
                rect: GridRect(x: 0, y: 0, w: 3, h: 2),
                locked: false,
                priority: CoreTestConstants.layoutHighPriority - Double(index) * 0.01,
                content: "cand-\(index)"
            )
        }
        let requestedIds = Set(candidates.prefix(3).map(\.id))

        let plan = solver.solve(
            grid: grid,
            widgets: [lockedPrimary, lockedSecondary] + candidates,
            newlyRequestedIds: requestedIds
        )

        let activeLocked1 = try #require(plan.activeWidgets.first { $0.id == lockedPrimary.id })
        let activeLocked2 = try #require(plan.activeWidgets.first { $0.id == lockedSecondary.id })
        #expect(activeLocked1 == lockedPrimary)
        #expect(activeLocked2 == lockedSecondary)
        #expect(plan.archivedWidgets.contains { $0.id == lockedPrimary.id || $0.id == lockedSecondary.id } == false)
        #expect(hasAnyOverlap(plan.activeWidgets.map(\.grid)) == false)
    }

    /// 验证总面积超过 38% 覆盖率预算的低优先级未锁定组件自动转入 archived 且保持活跃面积达标。
    @Test
    func coverageBudgetOverflowsExcessUnlockedWidgetsToArchived() {
        let solver = LayoutSolver()
        let grid = GridConfig.defaultConfig
        let locked = makeWidget(id: "w-lock-a", rect: GridRect(x: 0, y: 0, w: 4, h: 3), locked: true, priority: 0.5)
        let high = makeWidget(id: "w-high", rect: GridRect(x: 9, y: 0, w: 3, h: 4), locked: false, priority: 0.95)
        let medium = makeWidget(id: "w-mid", rect: GridRect(x: 0, y: 4, w: 3, h: 4), locked: false, priority: 0.85)
        let overflowA = makeWidget(id: "w-over-a", rect: GridRect(x: 4, y: 0, w: 3, h: 2), locked: false, priority: 0.40)
        let overflowB = makeWidget(id: "w-over-b", rect: GridRect(x: 4, y: 6, w: 3, h: 2), locked: false, priority: 0.20)

        let plan = solver.solve(grid: grid, widgets: [locked, high, medium, overflowA, overflowB])
        let totalActiveArea = plan.activeWidgets.reduce(0) { $0 + $1.grid.w * $1.grid.h }

        #expect(totalActiveArea <= CoreTestConstants.layoutMaxBudgetCells)
        #expect(plan.activeWidgets.map(\.id).contains(locked.id))
        #expect(plan.activeWidgets.map(\.id).contains(high.id))
        #expect(plan.activeWidgets.map(\.id).contains(medium.id))
        #expect(plan.overflowCount == 2)
        #expect(Set(plan.archivedWidgets.map(\.id)) == Set([overflowA.id, overflowB.id]))
        #expect(plan.archivedWidgets.allSatisfy { $0.status == .archived && $0.locked == false })
    }

    /// 验证边缘偏好矩阵将中央 4...7 × 2...5 设为最低留白分且空画布落位优先贴边避开中央。
    @Test
    func preferenceMatrixProtectsCenterZoneAndFavorsEdges() throws {
        let grid = GridConfig.defaultConfig
        let matrix = LayoutSolver.makePreferenceMatrix(grid: grid)

        for col in CoreTestConstants.layoutCenterColMin ... CoreTestConstants.layoutCenterColMax {
            for row in CoreTestConstants.layoutCenterRowMin ... CoreTestConstants.layoutCenterRowMax {
                #expect(matrix[col][row] == CoreConstants.layoutCenterZoneScore)
            }
        }
        #expect(matrix[0][0] > matrix[CoreTestConstants.layoutCenterColMin][CoreTestConstants.layoutCenterRowMin])
        #expect(matrix[grid.columns - 1][grid.rows - 1] > matrix[CoreTestConstants.layoutCenterColMax][CoreTestConstants.layoutCenterRowMax])

        let solver = LayoutSolver()
        let placed = try solver.findPlacement(forSize: .small, grid: grid, existingActive: [])
        let centerRect = GridRect(
            x: CoreTestConstants.layoutCenterColMin,
            y: CoreTestConstants.layoutCenterRowMin,
            w: CoreTestConstants.layoutCenterColMax - CoreTestConstants.layoutCenterColMin + 1,
            h: CoreTestConstants.layoutCenterRowMax - CoreTestConstants.layoutCenterRowMin + 1
        )
        #expect(placed.evictedWidgetIds.isEmpty)
        #expect(rectsOverlap(placed.rect, centerRect) == false)
    }

    /// 验证防抖动保位加权在差值低于 0.15 时保住已有活跃组件原位，显著高分或新请求才可替换。
    @Test
    func antiJitterBonusPreservesPreviousActiveWidgetUntilThresholdExceeded() {
        let solver = LayoutSolver()
        let grid = GridConfig(columns: 6, rows: 4, cellGapPx: 14, safePaddingPx: 24, maxCoverageRatio: 0.25)
        let incumbent = makeWidget(
            id: "w-incumbent",
            rect: GridRect(x: 0, y: 0, w: 3, h: 2),
            locked: false,
            priority: CoreTestConstants.layoutMediumPriority
        )
        let slightlyHigher = makeWidget(
            id: "w-challenger-close",
            rect: GridRect(x: 3, y: 0, w: 3, h: 2),
            locked: false,
            priority: CoreTestConstants.layoutSlightlyHigherPriority
        )

        let stablePlan = solver.solve(
            grid: grid,
            widgets: [incumbent, slightlyHigher],
            previouslyActiveIds: [incumbent.id]
        )
        #expect(stablePlan.activeWidgets.map(\.id) == [incumbent.id])
        #expect(stablePlan.activeWidgets.first?.grid == incumbent.grid)
        #expect(stablePlan.archivedWidgets.map(\.id) == [slightlyHigher.id])

        let clearlyHigher = makeWidget(
            id: "w-challenger-strong",
            rect: GridRect(x: 3, y: 0, w: 3, h: 2),
            locked: false,
            priority: CoreTestConstants.layoutClearlyHigherPriority
        )
        let replacedPlan = solver.solve(
            grid: grid,
            widgets: [incumbent, clearlyHigher],
            previouslyActiveIds: [incumbent.id]
        )
        #expect(replacedPlan.activeWidgets.map(\.id) == [clearlyHigher.id])
        #expect(replacedPlan.archivedWidgets.map(\.id) == [incumbent.id])
    }

    /// 验证 findPlacement 空闲时优先选空位、空间紧张仅腾挪最低分未锁定组件且全锁定时抛 layoutNoSpace。
    @Test
    func findPlacementPrefersFreeSpaceEvictsLowestUnlockedAndThrowsWhenAllLocked() throws {
        let solver = LayoutSolver()
        let compactGrid = GridConfig(
            columns: CoreTestConstants.layoutCompactGridCols,
            rows: CoreTestConstants.layoutCompactGridRows,
            cellGapPx: 14,
            safePaddingPx: 24,
            maxCoverageRatio: 1.0
        )
        let lockedLeft = makeWidget(id: "w-locked-left", rect: GridRect(x: 0, y: 0, w: 4, h: 4), locked: true, priority: 0.1)
        let preferredFree = GridRect(x: 4, y: 0, w: 2, h: 2)
        let direct = try solver.findPlacement(
            w: CoreTestConstants.layoutSmallSpan,
            h: CoreTestConstants.layoutSmallSpan,
            grid: compactGrid,
            existingActive: [lockedLeft],
            preferredRect: preferredFree
        )
        #expect(direct.rect == preferredFree)
        #expect(direct.evictedWidgetIds.isEmpty)

        let lowUnlocked = makeWidget(
            id: "w-low",
            rect: GridRect(x: 4, y: 0, w: 2, h: 2),
            locked: false,
            priority: CoreTestConstants.layoutLowPriority
        )
        let midUnlocked = makeWidget(
            id: "w-mid",
            rect: GridRect(x: 4, y: 2, w: 2, h: 2),
            locked: false,
            priority: CoreTestConstants.layoutMidPriority
        )
        let evictedPlan = try solver.findPlacement(
            w: CoreTestConstants.layoutSmallSpan,
            h: CoreTestConstants.layoutSmallSpan,
            grid: compactGrid,
            existingActive: [lockedLeft, midUnlocked, lowUnlocked]
        )
        #expect(evictedPlan.evictedWidgetIds == [lowUnlocked.id])
        #expect(rectsOverlap(evictedPlan.rect, lockedLeft.grid) == false)

        let lockedRight = makeWidget(id: "w-locked-right", rect: GridRect(x: 4, y: 0, w: 2, h: 4), locked: true, priority: 0.1)
        #expect {
            _ = try solver.findPlacement(
                w: CoreTestConstants.layoutSmallSpan,
                h: CoreTestConstants.layoutSmallSpan,
                grid: compactGrid,
                existingActive: [lockedLeft, lockedRight]
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .layoutNoSpace
        }
    }

    /// 验证 RuleContextBriefBuilder 在空信号返回引导摘要并在真实多源信号下生成精炼主线摘要。
    @Test
    func ruleContextBriefBuilderHandlesEmptyAndPopulatedSignals() throws {
        let builder = RuleContextBriefBuilder()
        let emptyBrief = builder.build(
            projects: [],
            ports: [],
            inbox: [],
            generatedAt: CoreTestConstants.initialClockMs
        )
        #expect(emptyBrief.summary == CoreConstants.emptyBriefSummary)
        #expect(emptyBrief.workstreams.isEmpty)
        #expect(emptyBrief.sourceMode == .rule)

        let hotProject = ProjectSignalItem(
            id: "proj-hot",
            name: "SmartDesktop",
            rootPath: "/tmp/SmartDesktop",
            gitBranch: "feat/m1",
            dirtyCount: 3,
            aheadCount: 1,
            lastCommitMsg: "feat: add layout solver",
            lastCommitAt: CoreTestConstants.initialClockMs,
            lastActiveAt: CoreTestConstants.initialClockMs,
            heatScore: 0.96,
            activePorts: [CoreTestConstants.briefSamplePortNumber],
            hasITermSession: true,
            linkedUrls: [],
            preferredIde: nil
        )
        let linkedPort = DevPortSignalItem(
            port: CoreTestConstants.briefSamplePortNumber,
            pid: 1001,
            processName: "node",
            framework: "Vite",
            url: "http://localhost:5173",
            cwd: "/tmp/SmartDesktop/canvas",
            projectId: hotProject.id,
            projectName: hotProject.name
        )
        let unlinkedPort = DevPortSignalItem(
            port: CoreTestConstants.briefUnlinkedPortNumber,
            pid: 1002,
            processName: "ollama",
            framework: "Ollama",
            url: "http://localhost:11434",
            cwd: nil,
            projectId: nil,
            projectName: nil
        )
        let inboxItem = InboxSignalItem(
            id: "inbox-1",
            name: "Screenshot 2026.png",
            path: "/tmp/Screenshot 2026.png",
            kind: .screenshot,
            sizeBytes: CoreTestConstants.briefInboxFileSize,
            fileExtension: "png",
            thumbnailUrl: nil,
            addedAt: CoreTestConstants.advancedClockMs - CoreTestConstants.briefFreshInboxAgeMs
        )

        let populated = builder.build(
            projects: [hotProject],
            ports: [linkedPort, unlinkedPort],
            inbox: [inboxItem],
            generatedAt: CoreTestConstants.advancedClockMs
        )
        #expect(populated.sourceMode == .rule)
        #expect(populated.generatedAt == CoreTestConstants.advancedClockMs)
        #expect(populated.summary.contains("SmartDesktop"))
        #expect(populated.summary.contains("feat/m1"))
        #expect(populated.summary.contains("Vite :5173"))
        #expect(populated.summary.count <= CoreConstants.briefMaxSummaryChars)
        #expect(populated.workstreams.count == CoreConstants.maxBriefWorkstreams)
        let firstStream = try #require(populated.workstreams.first)
        #expect(firstStream.title == "SmartDesktop")
        #expect(firstStream.detail.contains("已连 iTerm2"))
    }

    /// 构造用于排版求解器单元测试的最小合法便签小组件实例。
    private func makeWidget(
        id: String,
        rect: GridRect,
        locked: Bool,
        priority: Double,
        content: String = "sample"
    ) -> WidgetInstance {
        let config = QuickNoteConfig(placeholder: "note", monospace: true, copyable: true)
        return WidgetInstance(
            id: id,
            title: id,
            source: .auto,
            status: .active,
            locked: locked,
            sizeHint: .medium,
            grid: rect,
            priorityScore: priority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: true),
            state: [M0SeedConstants.quickNoteStateKey: .string(content)],
            version: 1,
            createdAt: CoreTestConstants.initialClockMs,
            updatedAt: CoreTestConstants.initialClockMs,
            lastInteractedAt: CoreTestConstants.initialClockMs,
            payload: .schema(.quickNote(config))
        )
    }

    /// 检测两个网格矩形是否存在面积重叠。
    private func rectsOverlap(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        lhs.x < (rhs.x + rhs.w) && (lhs.x + lhs.w) > rhs.x && lhs.y < (rhs.y + rhs.h) && (lhs.y + lhs.h) > rhs.y
    }

    /// 检测一组网格矩形中是否存在任意两两重叠。
    private func hasAnyOverlap(_ rects: [GridRect]) -> Bool {
        for firstIdx in 0 ..< rects.count {
            for secondIdx in (firstIdx + 1) ..< rects.count {
                if rectsOverlap(rects[firstIdx], rects[secondIdx]) {
                    return true
                }
            }
        }
        return false
    }
}

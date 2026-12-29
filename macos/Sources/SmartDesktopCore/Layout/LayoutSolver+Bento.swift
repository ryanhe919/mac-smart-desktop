// 提供 Bento 轨道齐平打分、确定性美学择优重排与 AI 布局单一边界校验提交辅助方法。
import Foundation

/// 为 LayoutSolver 扩展 Bento 齐平评分、确定性美学重排与原子坐标校验能力。
extension LayoutSolver {
    /// 基于五维美学评分器为活跃组件求解最优且零重叠的确定性 Bento 轨道排布方案。
    public func solveBentoPlacements(
        grid: GridConfig,
        widgets: [WidgetInstance],
        allowMovingLocked: Bool
    ) -> [String: GridRect] {
        let active = widgets.filter { $0.status == .active }
        guard !active.isEmpty else {
            return [:]
        }
        let originalArea = active.reduce(0) { $0 + $1.grid.w * $1.grid.h }
        let baseline = Dictionary(uniqueKeysWithValues: active.map { ($0.id, $0.grid) })
        let byArea = packBentoCandidate(
            grid: grid,
            active: active,
            allowMovingLocked: allowMovingLocked,
            sortByAreaFirst: true
        )
        let byPriority = packBentoCandidate(
            grid: grid,
            active: active,
            allowMovingLocked: allowMovingLocked,
            sortByAreaFirst: false
        )
        let candidates = [baseline, byArea, byPriority].compactMap { $0 }
        return pickHighestAestheticCandidate(
            candidates,
            grid: grid,
            active: active,
            maxAllowedAreaOverride: originalArea
        )
    }

    /// 计算候选矩形与已有活跃组件共享轨道边缘及上下左右无缝贴合的 Bento 齐平加分。
    func bentoAlignmentBonus(
        for rect: GridRect,
        existingRects: [GridRect],
        grid: GridConfig
    ) -> Double {
        var bestEdge = 0.0
        var verticalFlush = false
        var horizontalFlush = false
        for other in existingRects {
            bestEdge = max(bestEdge, sharedRailEdgeBonus(rect, other))
            verticalFlush = verticalFlush || isVerticallyFlush(rect, other)
            horizontalFlush = horizontalFlush || isHorizontallyFlush(rect, other)
        }
        let flushBonus = (verticalFlush ? CoreConstants.layoutVerticalFlushBonus : 0.0)
            + (horizontalFlush ? CoreConstants.layoutHorizontalFlushBonus : 0.0)
        let alignsBoundary = alignsStandardRailBoundary(rect, grid: grid)
        let boundaryBonus = alignsBoundary ? CoreConstants.layoutRailBoundaryBonus : 0.0
        let topRailBonus = (rect.y == 0 && alignsBoundary) ? CoreConstants.layoutTopRailBonus : 0.0
        return bestEdge + flushBonus + boundaryBonus + topRailBonus
    }

    /// 计算候选矩形落入底部两行 Dock 净空带时的按格降权扣分。
    func dockBreathingPenalty(for rect: GridRect, grid: GridConfig) -> Double {
        guard grid.rows >= CoreConstants.layoutDockMinGridRows else {
            return (rect.y + rect.h >= grid.rows) ? CoreConstants.layoutDockRowPenalty : 0.0
        }
        let dockStartRow = max(0, grid.rows - CoreConstants.layoutDockBreathingRows)
        let overlapRows = max(0, (rect.y + rect.h) - max(rect.y, dockStartRow))
        guard overlapRows > 0 else {
            return 0.0
        }
        return Double(overlapRows * rect.w) * CoreConstants.layoutDockCellPenalty
    }

    /// 计算候选矩形与已有矩形共享单边或双边轨道线时的对齐加分。
    private func sharedRailEdgeBonus(_ rect: GridRect, _ other: GridRect) -> Double {
        let sharesLeft = rect.x == other.x
        let sharesRight = rect.x + rect.w == other.x + other.w
        if sharesLeft && sharesRight {
            return CoreConstants.layoutRailAlignBonus + CoreConstants.layoutRailBothEdgesBonus
        }
        return (sharesLeft || sharesRight) ? CoreConstants.layoutRailAlignBonus : 0.0
    }

    /// 计算候选矩形与画布边界或已有活跃组件之间制造一格孤立裂缝时的总惩罚扣分。
    func singleCellGapPenalty(
        for rect: GridRect,
        existingRects: [GridRect],
        grid: GridConfig
    ) -> Double {
        var gapCount = 0
        if rect.x == 1 || grid.columns - (rect.x + rect.w) == 1 {
            gapCount += 1
        }
        let hasTopCover = existingRects.contains { other in
            other.y == 0 && other.x < rect.x + rect.w && rect.x < other.x + other.w
        }
        if rect.y == 1 && !hasTopCover {
            gapCount += 1
        }
        for other in existingRects where createsSingleCellSlit(rect, other) {
            gapCount += 1
        }
        return Double(gapCount) * CoreConstants.layoutSingleCellGapPenalty
    }

    /// 按左右半区平衡偏置方向为候选矩形叠加轻量重心引导加分。
    func sideBalanceBonus(for rect: GridRect, grid: GridConfig, sideBias: Double) -> Double {
        guard sideBias != 0.0 else {
            return 0.0
        }
        let center = Double(rect.x) + Double(rect.w) / 2.0
        let mid = Double(grid.columns) / 2.0
        return center < mid ? -sideBias : sideBias
    }

    /// 按面积或优先级顺序依次为可移动组件寻找重心均衡且轨道齐平的无冲突坐标。
    private func packBentoCandidate(
        grid: GridConfig,
        active: [WidgetInstance],
        allowMovingLocked: Bool,
        sortByAreaFirst: Bool
    ) -> [String: GridRect]? {
        let fixed = allowMovingLocked ? [] : active.filter(\.locked)
        let movable = sortMovableWidgets(
            allowMovingLocked ? active : active.filter { !$0.locked },
            sortByAreaFirst: sortByAreaFirst
        )
        var occupied = makeOccupiedMatrix(grid: grid)
        var placedRects: [GridRect] = []
        var result: [String: GridRect] = [:]
        for item in fixed {
            markOccupied(item.grid, on: &occupied, grid: grid)
            placedRects.append(item.grid)
            result[item.id] = item.grid
        }
        let preferences = Self.makePreferenceMatrix(grid: grid)
        for item in movable {
            let bias = computeSideBalanceBias(rects: placedRects, cols: grid.columns)
            guard let rect = findDirectOrBestRect(
                w: item.grid.w,
                h: item.grid.h,
                preferredRect: nil,
                grid: grid,
                occupied: occupied,
                preferences: preferences,
                existingRects: placedRects,
                sideBias: bias
            ) else {
                return nil
            }
            markOccupied(rect, on: &occupied, grid: grid)
            placedRects.append(rect)
            result[item.id] = rect
        }
        return result
    }

    /// 根据当前已落位左右半区面积差计算向较轻一侧倾斜的平衡偏置量。
    func computeSideBalanceBias(rects: [GridRect], cols: Int) -> Double {
        let midCol = cols / 2
        var leftArea = 0
        var rightArea = 0
        for rect in rects {
            let area = rect.w * rect.h
            if rect.x + rect.w <= midCol {
                leftArea += area
            } else if rect.x >= midCol {
                rightArea += area
            }
        }
        if leftArea > rightArea {
            return CoreConstants.layoutRailBoundaryBonus
        }
        if rightArea > leftArea {
            return -CoreConstants.layoutRailBoundaryBonus
        }
        return 0.0
    }

    /// 按给定排序策略对可重排组件列表执行稳定降序排列。
    private func sortMovableWidgets(_ widgets: [WidgetInstance], sortByAreaFirst: Bool) -> [WidgetInstance] {
        widgets.sorted { lhs, rhs in
            let leftArea = lhs.grid.w * lhs.grid.h
            let rightArea = rhs.grid.w * rhs.grid.h
            if sortByAreaFirst && leftArea != rightArea {
                return leftArea > rightArea
            }
            if lhs.priorityScore != rhs.priorityScore {
                return lhs.priorityScore > rhs.priorityScore
            }
            if leftArea != rightArea {
                return leftArea > rightArea
            }
            return lhs.id < rhs.id
        }
    }

    /// 使用五维美学评估器从多组有效候选排布中严格择优选取综合得分最高方案。
    private func pickHighestAestheticCandidate(
        _ candidates: [[String: GridRect]],
        grid: GridConfig,
        active: [WidgetInstance],
        maxAllowedAreaOverride: Int
    ) -> [String: GridRect] {
        let evaluator = LayoutAestheticEvaluator()
        var best = candidates.first ?? [:]
        var bestScore = -1
        var bestPassed = false
        for candidate in candidates {
            let simulated = active.map { widget -> WidgetInstance in
                var copy = widget
                if let rect = candidate[widget.id] {
                    copy.grid = rect
                }
                return copy
            }
            let report = evaluator.evaluate(
                grid: grid,
                widgets: simulated,
                maxAllowedAreaOverride: maxAllowedAreaOverride
            )
            let isBetter = (report.passed && !bestPassed)
                || (report.passed == bestPassed && report.overallScore > bestScore)
            if isBetter {
                best = candidate
                bestScore = report.overallScore
                bestPassed = report.passed
            }
        }
        return best
    }

    /// 判断两矩形在纵向紧贴且横向投影存在交集。
    private func isVerticallyFlush(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        let touchesY = lhs.y == rhs.y + rhs.h || lhs.y + lhs.h == rhs.y
        return touchesY && lhs.x < rhs.x + rhs.w && rhs.x < lhs.x + lhs.w
    }

    /// 判断两矩形是否在横向紧贴且纵向投影存在交集。
    private func isHorizontallyFlush(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        let touchesX = lhs.x == rhs.x + rhs.w || lhs.x + lhs.w == rhs.x
        return touchesX && lhs.y < rhs.y + rhs.h && rhs.y < lhs.y + lhs.h
    }

    /// 判断候选矩形是否紧贴标准 4-4-4 双轨基准边缘列。
    private func alignsStandardRailBoundary(_ rect: GridRect, grid: GridConfig) -> Bool {
        let railWidth = CoreConstants.layoutStandardRailColumns
        let rightRailStart = max(0, grid.columns - railWidth)
        return rect.x == 0 || rect.x + rect.w == grid.columns || rect.x == rightRailStart
    }

    /// 判断两矩形在同向投影重叠时彼此是否留下一格不可用裂缝。
    private func createsSingleCellSlit(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        let yOverlap = lhs.y < rhs.y + rhs.h && rhs.y < lhs.y + lhs.h
        if yOverlap && max(rhs.x - (lhs.x + lhs.w), lhs.x - (rhs.x + rhs.w)) == 1 {
            return true
        }
        let xOverlap = lhs.x < rhs.x + rhs.w && rhs.x < lhs.x + lhs.w
        return xOverlap && max(rhs.y - (lhs.y + lhs.h), lhs.y - (rhs.y + rhs.h)) == 1
    }
}

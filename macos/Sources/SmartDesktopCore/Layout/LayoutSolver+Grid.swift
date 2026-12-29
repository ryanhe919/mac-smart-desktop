// 提供锚点感知排版求解器的视觉偏好矩阵、占用矩阵与候选排序辅助函数。
import Foundation

/// 为 LayoutSolver 扩展边缘视觉偏好打分、网格占用判定与候选优先级排序能力。
extension LayoutSolver {
    /// 预计算边缘高分、四角加权且中央视觉留白区低分的网格偏好权重矩阵。
    public static func makePreferenceMatrix(grid: GridConfig) -> [[Double]] {
        let cols = max(1, grid.columns)
        let rows = max(1, grid.rows)
        let centerColStart = Int((Double(cols) * CoreConstants.layoutCenterColumnStartRatio).rounded(.down))
        let centerColEnd = Int((Double(cols) * CoreConstants.layoutCenterColumnEndRatio).rounded(.up)) - 1
        let centerRowStart = Int((Double(rows) * CoreConstants.layoutCenterRowStartRatio).rounded(.down))
        let centerRowEnd = Int((Double(rows) * CoreConstants.layoutCenterRowEndRatio).rounded(.up)) - 1
        var matrix = Array(repeating: Array(repeating: CoreConstants.layoutEdgeBaseScore, count: rows), count: cols)
        for col in 0 ..< cols {
            for row in 0 ..< rows {
                matrix[col][row] = cellPreference(
                    col: col,
                    row: row,
                    cols: cols,
                    rows: rows,
                    centerCols: centerColStart ... max(centerColStart, centerColEnd),
                    centerRows: centerRowStart ... max(centerRowStart, centerRowEnd)
                )
            }
        }
        return matrix
    }

    /// 优先检验原位无冲突保位，否则结合边缘偏好、轨道齐平与反孤缝打分返回最优合法矩形。
    func findDirectOrBestRect(
        w: Int,
        h: Int,
        preferredRect: GridRect?,
        grid: GridConfig,
        occupied: [[Bool]],
        preferences: [[Double]],
        existingRects: [GridRect] = [],
        sideBias: Double = 0.0
    ) -> GridRect? {
        if let preferredRect,
           preferredRect.w == w,
           preferredRect.h == h,
           canPlace(preferredRect, in: grid, occupied: occupied) {
            return preferredRect
        }
        var bestRect: GridRect?
        var bestScore = -Double.greatestFiniteMagnitude
        let effectiveBias = (sideBias == 0.0 && !existingRects.isEmpty)
            ? computeSideBalanceBias(rects: existingRects, cols: grid.columns)
            : sideBias
        for row in 0 ... (grid.rows - h) {
            for col in 0 ... (grid.columns - w) {
                let candidate = GridRect(x: col, y: row, w: w, h: h)
                guard canPlace(candidate, in: grid, occupied: occupied) else {
                    continue
                }
                let score = scoreCandidateRect(
                    candidate,
                    grid: grid,
                    preferences: preferences,
                    existingRects: existingRects,
                    sideBias: effectiveBias
                )
                if score > bestScore {
                    bestScore = score
                    bestRect = candidate
                }
            }
        }
        return bestRect
    }

    /// 按新请求加分、基础优先级与原位防抖动加分对未锁定候选组件降序排序。
    func sortCandidates(
        _ candidates: [WidgetInstance],
        newlyRequestedIds: Set<String>,
        previouslyActiveIds: Set<String>
    ) -> [WidgetInstance] {
        candidates.sorted { lhs, rhs in
            let leftScore = candidateScore(
                lhs,
                newlyRequestedIds: newlyRequestedIds,
                previouslyActiveIds: previouslyActiveIds
            )
            let rightScore = candidateScore(
                rhs,
                newlyRequestedIds: newlyRequestedIds,
                previouslyActiveIds: previouslyActiveIds
            )
            if leftScore != rightScore {
                return leftScore > rightScore
            }
            if lhs.lastInteractedAt != rhs.lastInteractedAt {
                return lhs.lastInteractedAt > rhs.lastInteractedAt
            }
            return lhs.id < rhs.id
        }
    }

    /// 创建全部初始化为空闲状态的二维网格占用矩阵。
    func makeOccupiedMatrix(grid: GridConfig) -> [[Bool]] {
        Array(repeating: Array(repeating: false, count: max(1, grid.rows)), count: max(1, grid.columns))
    }

    /// 根据当前活跃组件列表构建完整的二维网格占用矩阵。
    func buildOccupied(from activeWidgets: [WidgetInstance], grid: GridConfig) -> [[Bool]] {
        var occupied = makeOccupiedMatrix(grid: grid)
        for widget in activeWidgets where widget.status == .active {
            markOccupied(widget.grid, on: &occupied, grid: grid)
        }
        return occupied
    }

    /// 将目标矩形覆盖的有效网格单元标记为已占用状态。
    func markOccupied(_ rect: GridRect, on occupied: inout [[Bool]], grid: GridConfig) {
        let maxCol = min(grid.columns, rect.x + rect.w)
        let maxRow = min(grid.rows, rect.y + rect.h)
        guard rect.x < maxCol, rect.y < maxRow else {
            return
        }
        for col in max(0, rect.x) ..< maxCol {
            for row in max(0, rect.y) ..< maxRow {
                occupied[col][row] = true
            }
        }
    }

    /// 统计占用矩阵中已被标记占用的网格单元总数。
    func countOccupied(_ occupied: [[Bool]]) -> Int {
        occupied.reduce(0) { partial, column in
            partial + column.filter { $0 }.count
        }
    }

    /// 返回状态转为历史抽屉且解除锁定标志的组件副本。
    func asArchived(_ widget: WidgetInstance) -> WidgetInstance {
        var copy = widget
        copy.status = .archived
        copy.locked = false
        return copy
    }

    /// 计算单个未锁定候选组件在排版排序中的综合优先级分值。
    private func candidateScore(
        _ widget: WidgetInstance,
        newlyRequestedIds: Set<String>,
        previouslyActiveIds: Set<String>
    ) -> Double {
        let newBonus = newlyRequestedIds.contains(widget.id) ? CoreConstants.layoutNewRequestBonus : 0.0
        let stabilityBonus = previouslyActiveIds.contains(widget.id) ? CoreConstants.stabilityPriorityBonus : 0.0
        return newBonus + widget.priorityScore + stabilityBonus
    }

    /// 计算单个网格单元格在边缘加权与中央留白降权策略下的偏好分值。
    private static func cellPreference(
        col: Int,
        row: Int,
        cols: Int,
        rows: Int,
        centerCols: ClosedRange<Int>,
        centerRows: ClosedRange<Int>
    ) -> Double {
        if centerCols.contains(col) && centerRows.contains(row) {
            return CoreConstants.layoutCenterZoneScore
        }
        var score = CoreConstants.layoutEdgeBaseScore
        let isOuterSide = col < centerCols.lowerBound || col > centerCols.upperBound
        let isOuterVertical = row < centerRows.lowerBound || row > centerRows.upperBound
        if isOuterSide {
            score += CoreConstants.layoutOuterSideBonus
        }
        if isOuterSide && isOuterVertical {
            score += CoreConstants.layoutCornerBonus
        }
        if col == 0 || col == cols - 1 || row == 0 || row == rows - 1 {
            score += CoreConstants.layoutCenterZoneScore
        }
        return score
    }

    /// 判断目标矩形是否完全落在网格边界内且不与任何已占用单元重叠。
    private func canPlace(_ rect: GridRect, in grid: GridConfig, occupied: [[Bool]]) -> Bool {
        guard rect.x >= 0,
              rect.y >= 0,
              rect.x + rect.w <= grid.columns,
              rect.y + rect.h <= grid.rows else {
            return false
        }
        for col in rect.x ..< (rect.x + rect.w) {
            for row in rect.y ..< (rect.y + rect.h) where occupied[col][row] {
                return false
            }
        }
        return true
    }

    /// 累加目标矩形覆盖的全部网格单元视觉偏好总分。
    func rectPreferenceScore(_ rect: GridRect, preferences: [[Double]]) -> Double {
        var total = 0.0
        for col in rect.x ..< (rect.x + rect.w) {
            for row in rect.y ..< (rect.y + rect.h) {
                total += preferences[col][row]
            }
        }
        return total
    }

    /// 综合单元格偏好分、轨道边缘齐平加分、无缝贴合加分与底部净空带惩罚计算候选落位总分。
    private func scoreCandidateRect(
        _ rect: GridRect,
        grid: GridConfig,
        preferences: [[Double]],
        existingRects: [GridRect],
        sideBias: Double
    ) -> Double {
        let base = rectPreferenceScore(rect, preferences: preferences)
        let alignment = bentoAlignmentBonus(for: rect, existingRects: existingRects, grid: grid)
        let gapPenalty = singleCellGapPenalty(for: rect, existingRects: existingRects, grid: grid)
        let dockPenalty = dockBreathingPenalty(for: rect, grid: grid)
        let balanceBonus = sideBalanceBonus(for: rect, grid: grid, sideBias: sideBias)
        return base + alignment + balanceBonus - gapPenalty - dockPenalty
    }
}

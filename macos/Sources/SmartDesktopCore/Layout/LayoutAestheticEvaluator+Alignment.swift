// 扩展 LayoutAestheticEvaluator 实现左右轨道齐平、中央留白与覆屏预算评分维度。
import Foundation

/// 为 LayoutAestheticEvaluator 扩展轨道对齐与中央呼吸留白两项核心几何维度评估。
extension LayoutAestheticEvaluator {
    /// 评估左右双轨齐平度、锯齿错位、水平顶缘基线与跨轨对称性（0..25 分）。
    func evaluateAlignment(grid: GridConfig, active: [WidgetInstance]) -> DimensionEvaluation {
        let cols = max(1, grid.columns)
        let midCol = cols / 2
        let leftRects = active.map(\.grid).filter { $0.x + $0.w <= midCol }
        let rightRects = active.map(\.grid).filter { $0.x >= midCol }
        let leftSummary = inspectRailEnvelope(rects: leftRects, isLeftRail: true, cols: cols)
        let rightSummary = inspectRailEnvelope(rects: rightRects, isLeftRail: false, cols: cols)
        var score = CoreConstants.aestheticMaxAlignmentScore
        var issues: [String] = []
        score -= scoreRailEdgeOrder(summary: leftSummary, label: "左侧", issues: &issues)
        score -= scoreRailEdgeOrder(summary: rightSummary, label: "右侧", issues: &issues)
        score -= evaluateCrossRailSymmetry(left: leftSummary, right: rightSummary, issues: &issues)
        return DimensionEvaluation(score: max(0, score), issues: issues)
    }

    /// 评估中央壁纸焦点区净空度、底部 Dock 呼吸区及整体覆屏预算健康度，大尺幅用户组件不触发中央呼吸区硬阻断（0..20 分）。
    func evaluateBreathing(
        grid: GridConfig,
        active: [WidgetInstance],
        regularOccupied: [[Bool]],
        totalArea: Int,
        largeUserArea: Int,
        maxAllowedAreaOverride: Int? = nil
    ) -> DimensionEvaluation {
        let cols = max(1, grid.columns)
        let rows = max(1, grid.rows)
        let centerInvaded = countCenterZoneCells(occupied: regularOccupied, cols: cols, rows: rows)
        var score = CoreConstants.aestheticMaxBreathingScore
        var issues: [String] = []
        if centerInvaded > 0 {
            let cap = CoreConstants.aestheticCenterMaxPenalty
            score -= min(cap, centerInvaded * CoreConstants.aestheticCenterCellPenalty)
            issues.append("中央壁纸呼吸区被侵入 \(centerInvaded) 格")
        }
        score -= evaluateCoveragePenalty(
            grid: grid,
            totalArea: totalArea,
            totalCells: cols * rows,
            largeUserArea: largeUserArea,
            maxAllowedAreaOverride: maxAllowedAreaOverride,
            issues: &issues
        )
        score -= evaluateDockCrowdingPenalty(active: active, rows: rows, issues: &issues)
        let blocker = centerInvaded >= CoreConstants.aestheticCenterHardBlockerCells
        return DimensionEvaluation(score: max(0, score), issues: issues, hasHardBlocker: blocker)
    }

    /// 汇总单侧轨道锯齿跳变与外缘脱离锚点带来的总扣分。
    private func scoreRailEdgeOrder(
        summary: RailSummary,
        label: String,
        issues: inout [String]
    ) -> Int {
        var penalty = summary.sawtoothCount * CoreConstants.aestheticSawtoothPenalty
        if summary.sawtoothCount > 0 {
            issues.append("\(label)轨道存在 \(summary.sawtoothCount) 处锯齿边缘错位")
        }
        if summary.missesOuterEdge {
            penalty += CoreConstants.aestheticRailOuterEdgePenalty
            issues.append("\(label)轨道组件未紧贴外缘基准线")
        }
        return penalty
    }

    /// 评估桌面覆盖率过高或过低对画框留白构图产生的扣分，兼容用户主动创建大组件面积预算。
    private func evaluateCoveragePenalty(
        grid: GridConfig,
        totalArea: Int,
        totalCells: Int,
        largeUserArea: Int,
        maxAllowedAreaOverride: Int?,
        issues: inout [String]
    ) -> Int {
        let safeTotalCells = Double(max(1, totalCells))
        let coverage = Double(totalArea) / safeTotalCells
        let maxCells = Int((safeTotalCells * grid.maxCoverageRatio).rounded(.down))
        let effectiveCells = effectiveMaxAllowedCells(
            grid: grid,
            largeUserArea: largeUserArea,
            maxAllowedAreaOverride: maxAllowedAreaOverride
        )
        let effectiveRatio = effectiveCells > maxCells
            ? Double(effectiveCells) / safeTotalCells
            : grid.maxCoverageRatio
        if coverage > effectiveRatio {
            let overPct = Int(((coverage - effectiveRatio) * CoreConstants.aestheticPercentScale).rounded(.up))
            return overPct * CoreConstants.aestheticOverCoveragePctPenalty
        }
        if coverage < CoreConstants.aestheticLowCoverageRatio {
            issues.append("桌面组件覆盖率偏低导致构图松散")
            return CoreConstants.aestheticLowCoveragePenalty
        }
        return 0
    }

    /// 评估组件压入画布最底行 Dock 净空带产生的扣分。
    private func evaluateDockCrowdingPenalty(
        active: [WidgetInstance],
        rows: Int,
        issues: inout [String]
    ) -> Int {
        let bottomCrowded = active.filter { $0.grid.y + $0.grid.h >= rows }.count
        guard bottomCrowded > 0 else {
            return 0
        }
        issues.append("组件压入最底行 Dock 净空带")
        return min(
            CoreConstants.aestheticDockMaxPenalty,
            bottomCrowded * CoreConstants.aestheticDockCrowdingPenalty
        )
    }

    /// 统计单侧轨道逐行包络跨度并计算锯齿错位次数与外缘锚定状态。
    private func inspectRailEnvelope(rects: [GridRect], isLeftRail: Bool, cols: Int) -> RailSummary {
        guard !rects.isEmpty else {
            return RailSummary(hasWidgets: false, sawtoothCount: 0, missesOuterEdge: false, minY: 0, maxY: 0, width: 0)
        }
        var rowSpans: [Int: (minCol: Int, maxCol: Int)] = [:]
        for rect in rects {
            for row in rect.y ..< (rect.y + rect.h) {
                let leftEdge = rect.x
                let rightEdge = rect.x + rect.w - 1
                if let existing = rowSpans[row] {
                    rowSpans[row] = (min(existing.minCol, leftEdge), max(existing.maxCol, rightEdge))
                } else {
                    rowSpans[row] = (leftEdge, rightEdge)
                }
            }
        }
        let sortedRows = rowSpans.keys.sorted()
        let sawtooth = countEnvelopeTransitions(sortedRows: sortedRows, rowSpans: rowSpans)
        let minCol = rowSpans.values.map(\.minCol).min() ?? 0
        let maxCol = rowSpans.values.map(\.maxCol).max() ?? 0
        let missesOuter = isLeftRail ? (minCol > 0) : (maxCol < cols - 1)
        let minY = sortedRows.first ?? 0
        let maxY = (sortedRows.last ?? 0) + 1
        return RailSummary(
            hasWidgets: true,
            sawtoothCount: sawtooth,
            missesOuterEdge: missesOuter,
            minY: minY,
            maxY: maxY,
            width: maxCol - minCol + 1
        )
    }

    /// 统计单侧轨道跨行包络左右边界发生跳变的锯齿次数。
    private func countEnvelopeTransitions(
        sortedRows: [Int],
        rowSpans: [Int: (minCol: Int, maxCol: Int)]
    ) -> Int {
        var transitions = 0
        for index in 1 ..< sortedRows.count {
            guard let prev = rowSpans[sortedRows[index - 1]],
                  let current = rowSpans[sortedRows[index]] else {
                continue
            }
            if prev.minCol != current.minCol || prev.maxCol != current.maxCol {
                transitions += 1
            }
        }
        return transitions
    }

    /// 比较左右双轨顶缘基线、底缘高差与宽度对称性并返回总扣分。
    private func evaluateCrossRailSymmetry(
        left: RailSummary,
        right: RailSummary,
        issues: inout [String]
    ) -> Int {
        guard left.hasWidgets, right.hasWidgets else {
            return 0
        }
        var penalty = 0
        if left.minY != right.minY {
            penalty += CoreConstants.aestheticTopBaselinePenalty
            issues.append("左右轨道顶缘未对齐")
        }
        if abs(left.maxY - right.maxY) > CoreConstants.aestheticHeightDiffMaxRows {
            penalty += CoreConstants.aestheticHeightDiffPenalty
            issues.append("左右轨道底缘高差过大")
        }
        if left.width != right.width {
            penalty += CoreConstants.aestheticWidthAsymmetryPenalty
            issues.append("左右轨道有效宽度不对称（左 \(left.width) 列 vs 右 \(right.width) 列）")
        }
        return penalty
    }

    /// 统计画布中央壁纸焦点区被组件覆盖的网格单元数。
    private func countCenterZoneCells(occupied: [[Bool]], cols: Int, rows: Int) -> Int {
        let colStart = Int((Double(cols) * CoreConstants.layoutCenterColumnStartRatio).rounded(.down))
        let colEnd = Int((Double(cols) * CoreConstants.layoutCenterColumnEndRatio).rounded(.up)) - 1
        let rowStart = Int((Double(rows) * CoreConstants.layoutCenterRowStartRatio).rounded(.down))
        let rowEnd = Int((Double(rows) * CoreConstants.layoutCenterRowEndRatio).rounded(.up)) - 1
        guard colStart <= colEnd, rowStart <= rowEnd else {
            return 0
        }
        var count = 0
        for col in colStart ... colEnd {
            for row in rowStart ... rowEnd where occupied[col][row] {
                count += 1
            }
        }
        return count
    }
}

/// 封装单侧轨道逐行包络分析产出的锯齿、外缘与纵向范围统计。
private struct RailSummary {
    let hasWidgets: Bool
    let sawtoothCount: Int
    let missesOuterEdge: Bool
    let minY: Int
    let maxY: Int
    let width: Int
}

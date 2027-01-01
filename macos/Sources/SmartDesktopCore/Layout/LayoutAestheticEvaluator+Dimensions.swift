// 扩展 LayoutAestheticEvaluator 实现视觉重心均衡、Bento 紧凑度与卡片比例三维评估。
import Foundation

/// 为 LayoutAestheticEvaluator 扩展重心平衡、紧凑节奏与比例密度三维评估方法。
extension LayoutAestheticEvaluator {
    /// 判断组件是否为刻意设计的跨轨或大尺幅组件（宽超单侧标准轨道或面积超出 L 档上限）。
    func isOversizedWidget(_ rect: GridRect) -> Bool {
        rect.w > CoreConstants.layoutStandardRailColumns
            || rect.w * rect.h > CoreConstants.sizeHintLargeMaxArea
    }

    /// 判断组件是否为用户主动创建且尺寸超过标准 4×3 规格或跨轨的大尺幅组件。
    func isLargeUserWidget(_ widget: WidgetInstance) -> Bool {
        widget.source == .userPrompt
            && (widget.grid.w > CoreConstants.sizeHintLargeWidth
                || widget.grid.h > CoreConstants.sizeHintLargeHeight)
    }

    /// 判断大尺幅组件在画布水平方向上是否对称或近似居中（左右外缘留白差不超过一列）。
    func isCenteredOversizedWidget(_ rect: GridRect, cols: Int) -> Bool {
        isOversizedWidget(rect)
            && abs(rect.x - (cols - (rect.x + rect.w))) <= CoreConstants.aestheticCenterAlignmentMaxMarginDiff
    }

    /// 判断大尺幅组件在画布纵向是否对称或近似居中（上下外缘留白差不超过一行）。
    func isVerticallyCenteredOversizedWidget(_ rect: GridRect, rows: Int) -> Bool {
        isOversizedWidget(rect)
            && abs(rect.y - (rows - (rect.y + rect.h))) <= CoreConstants.aestheticCenterAlignmentMaxMarginDiff
    }

    /// 评估单个聚焦组件相对轨道外缘与已有组件的齐平度，对大尺幅组件额外允许对称或近似居中（0..25 分）。
    func evaluateFocusedAlignment(
        focused: WidgetInstance,
        others: [WidgetInstance],
        grid: GridConfig
    ) -> DimensionEvaluation {
        let rect = focused.grid
        let cols = max(1, grid.columns)
        let railStart = max(0, cols - CoreConstants.layoutStandardRailColumns)
        let alignsRail = rect.x == 0 || rect.x + rect.w == cols || rect.x == railStart
        let alignsCenter = isCenteredOversizedWidget(rect, cols: cols)
        let alignsPeer = others.contains { other in
            rect.x == other.grid.x || rect.x + rect.w == other.grid.x + other.grid.w
        }
        if alignsRail || alignsCenter || alignsPeer || others.isEmpty {
            return DimensionEvaluation(score: CoreConstants.aestheticMaxAlignmentScore, issues: [])
        }
        let score = max(0, CoreConstants.aestheticMaxAlignmentScore - CoreConstants.aestheticSawtoothPenalty)
        return DimensionEvaluation(score: score, issues: ["组件 \(focused.id) 未与轨道边缘或其他组件齐平"])
    }

    /// 评估单个聚焦组件是否侵入中央壁纸焦点留白区，大尺幅跨轨组件豁免中央留白扣分（0..20 分）。
    func evaluateFocusedBreathing(focused: WidgetInstance, grid: GridConfig) -> DimensionEvaluation {
        if isOversizedWidget(focused.grid) {
            return DimensionEvaluation(score: CoreConstants.aestheticMaxBreathingScore, issues: [])
        }
        let cols = max(1, grid.columns)
        let rows = max(1, grid.rows)
        let colStart = Int((Double(cols) * CoreConstants.layoutCenterColumnStartRatio).rounded(.down))
        let colEnd = Int((Double(cols) * CoreConstants.layoutCenterColumnEndRatio).rounded(.up)) - 1
        let rowStart = Int((Double(rows) * CoreConstants.layoutCenterRowStartRatio).rounded(.down))
        let rowEnd = Int((Double(rows) * CoreConstants.layoutCenterRowEndRatio).rounded(.up)) - 1
        let overlapW = max(0, min(focused.grid.x + focused.grid.w, colEnd + 1) - max(focused.grid.x, colStart))
        let overlapH = max(0, min(focused.grid.y + focused.grid.h, rowEnd + 1) - max(focused.grid.y, rowStart))
        let invaded = overlapW * overlapH
        guard invaded > 0 else {
            return DimensionEvaluation(score: CoreConstants.aestheticMaxBreathingScore, issues: [])
        }
        let penalty = min(CoreConstants.aestheticCenterMaxPenalty, invaded * CoreConstants.aestheticCenterCellPenalty)
        let score = max(0, CoreConstants.aestheticMaxBreathingScore - penalty)
        let blocker = invaded >= CoreConstants.aestheticCenterHardBlockerCells
        return DimensionEvaluation(
            score: score,
            issues: ["组件 \(focused.id) 侵入中央壁纸呼吸区 \(invaded) 格"],
            hasHardBlocker: blocker
        )
    }

    /// 评估单个聚焦组件的最小尺寸与内置模板适配度，放宽宽高比以支持宽屏与竖屏大组件（0..15 分）。
    func evaluateFocusedProportion(focused: WidgetInstance) -> DimensionEvaluation {
        var score = CoreConstants.aestheticMaxProportionScore
        var issues: [String] = []
        let rect = focused.grid
        if rect.w < CoreConstants.layoutMinWidgetDimension
            || rect.h < CoreConstants.layoutMinWidgetDimension {
            score -= CoreConstants.aestheticExtremeAspectPenalty
            issues.append("组件 \(focused.id) 尺寸低于最小规格（\(rect.w)×\(rect.h)）")
        } else if !fitsRecommendedTemplateMinimum(focused) {
            score -= CoreConstants.aestheticTemplateFitPenalty
            issues.append("组件 \(focused.id) 尺寸低于其模板推荐规格")
        }
        return DimensionEvaluation(score: max(0, score), issues: issues)
    }

    /// 评估单个聚焦组件是否与画布边缘或相邻组件制造一格孤立裂缝，豁免对称居中宽板的外缘留白（0..20 分）。
    func evaluateFocusedCohesion(
        focused: WidgetInstance,
        others: [WidgetInstance],
        grid: GridConfig
    ) -> DimensionEvaluation {
        let rect = focused.grid
        let cols = max(1, grid.columns)
        var slits = 0
        let hasEdgeSlit = rect.x == 1 || cols - (rect.x + rect.w) == 1
        if hasEdgeSlit, !isCenteredOversizedWidget(rect, cols: cols) {
            slits += 1
        }
        for other in others where hasSingleCellGapBetween(rect, other.grid) {
            slits += 1
        }
        guard slits > 0 else {
            return DimensionEvaluation(score: CoreConstants.aestheticMaxCohesionScore, issues: [])
        }
        let penalty = min(CoreConstants.aestheticSingleGapMaxPenalty, slits * CoreConstants.aestheticSingleGapPenalty)
        let score = max(0, CoreConstants.aestheticMaxCohesionScore - penalty)
        return DimensionEvaluation(score: score, issues: ["组件 \(focused.id) 与周边形成 \(slits) 处一格孤立裂缝"])
    }

    /// 评估左右半区占用面积均衡度与全局加权视觉质心位置（0..20 分）。
    func evaluateBalance(grid: GridConfig, active: [WidgetInstance]) -> DimensionEvaluation {
        let cols = max(1, grid.columns)
        let rows = max(1, grid.rows)
        let stats = computeMassAndCentroid(active: active, cols: cols)
        guard stats.totalArea > 0 else {
            return DimensionEvaluation(score: CoreConstants.aestheticMaxBalanceScore, issues: [])
        }
        var score = CoreConstants.aestheticMaxBalanceScore
        var issues: [String] = []
        let diffRatio = abs(Double(stats.leftArea - stats.rightArea)) / Double(stats.totalArea)
        if diffRatio > CoreConstants.aestheticBalanceModerateDiff {
            score -= CoreConstants.aestheticBalanceSeverePenalty
            issues.append("左右半区组件面积重心严重失衡")
        } else if diffRatio > CoreConstants.aestheticBalanceIdealDiff {
            score -= CoreConstants.aestheticBalanceModeratePenalty
            issues.append("左右半区组件面积存在中度偏移")
        }
        let midX = Double(cols) / 2.0
        if abs(stats.centroidX - midX) > CoreConstants.aestheticCentroidXMargin {
            score -= CoreConstants.aestheticCentroidPenaltyStep
            issues.append("全局视觉水平质心偏离屏幕中轴")
        }
        let minY = Double(rows) * CoreConstants.aestheticCentroidYMinRatio
        let maxY = Double(rows) * CoreConstants.aestheticCentroidYMaxRatio
        if stats.centroidY < minY || stats.centroidY > maxY {
            score -= CoreConstants.aestheticCentroidPenaltyStep
            issues.append("全局视觉垂直质心偏离上部黄金阅读带")
        }
        return DimensionEvaluation(score: max(0, score), issues: issues)
    }

    /// 评估一格孤立裂缝、离散孤岛与多尺幅 Bento 紧凑节奏（0..20 分）。
    func evaluateCohesion(grid: GridConfig, active: [WidgetInstance]) -> DimensionEvaluation {
        var score = CoreConstants.aestheticMaxCohesionScore
        var issues: [String] = []
        let rects = active.map(\.grid)
        let slitCount = countSingleCellSlits(rects: rects, grid: grid)
        if slitCount > 0 {
            let penalty = min(
                CoreConstants.aestheticSingleGapMaxPenalty,
                slitCount * CoreConstants.aestheticSingleGapPenalty
            )
            score -= penalty
            issues.append("检测到 \(slitCount) 处一格孤立裂缝")
        }
        let islands = countIsolatedIslands(rects: rects, cols: max(1, grid.columns))
        if islands > 0 {
            let penalty = min(
                CoreConstants.aestheticIslandMaxPenalty,
                islands * CoreConstants.aestheticIslandPenalty
            )
            score -= penalty
            issues.append("检测到 \(islands) 个脱离轨道群组的悬浮孤岛组件")
        }
        let distinctAreas = Set(rects.map { $0.w * $0.h })
        if active.count >= CoreConstants.aestheticMinHierarchyWidgets, distinctAreas.count < 2 {
            score -= CoreConstants.aestheticUniformSizePenalty
            issues.append("组件尺幅过于单一，缺乏主次 Bento 层次")
        }
        return DimensionEvaluation(score: max(0, score), issues: issues)
    }

    /// 评估全部活跃小组件的宽高比舒适度与模板最小尺寸适配度，豁免用户主动创建大尺幅组件的宽高比上限（0..15 分）。
    func evaluateProportion(active: [WidgetInstance]) -> DimensionEvaluation {
        var score = CoreConstants.aestheticMaxProportionScore
        var issues: [String] = []
        for widget in active {
            let rect = widget.grid
            let w = Double(max(1, rect.w))
            let h = Double(max(1, rect.h))
            let aspect = max(w / h, h / w)
            let exceedsAspect = !isLargeUserWidget(widget) && aspect > CoreConstants.aestheticMaxAspectRatio
            if rect.w < CoreConstants.layoutMinWidgetDimension
                || rect.h < CoreConstants.layoutMinWidgetDimension
                || exceedsAspect {
                score -= CoreConstants.aestheticExtremeAspectPenalty
                issues.append("组件 \(widget.id) 比例过于细长或狭小（\(rect.w)×\(rect.h)）")
            } else if !fitsRecommendedTemplateMinimum(widget) {
                score -= CoreConstants.aestheticTemplateFitPenalty
                issues.append("组件 \(widget.id) 尺寸低于其模板推荐规格")
            }
        }
        return DimensionEvaluation(score: max(0, score), issues: issues)
    }

    /// 统计左右半区面积及面积加权的全局几何质心坐标。
    private func computeMassAndCentroid(active: [WidgetInstance], cols: Int) -> BalanceStats {
        let midCol = cols / 2
        var leftArea = 0
        var rightArea = 0
        var totalArea = 0
        var sumX = 0.0
        var sumY = 0.0
        for widget in active {
            let rect = widget.grid
            let area = rect.w * rect.h
            totalArea += area
            sumX += (Double(rect.x) + Double(rect.w) / 2.0) * Double(area)
            sumY += (Double(rect.y) + Double(rect.h) / 2.0) * Double(area)
            for col in rect.x ..< (rect.x + rect.w) {
                if col < midCol {
                    leftArea += rect.h
                } else {
                    rightArea += rect.h
                }
            }
        }
        let divisor = Double(max(1, totalArea))
        return BalanceStats(
            leftArea: leftArea,
            rightArea: rightArea,
            totalArea: totalArea,
            centroidX: sumX / divisor,
            centroidY: sumY / divisor
        )
    }

    /// 统计卡片间以及卡片与画布外缘之间宽或高恰好为一格的不可用孤立裂缝数，豁免居中大尺幅宽板的对称留白。
    private func countSingleCellSlits(rects: [GridRect], grid: GridConfig) -> Int {
        let cols = max(1, grid.columns)
        let rows = max(1, grid.rows)
        var slits = 0
        for index in rects.indices {
            let rect = rects[index]
            let hasHorizontalEdgeSlit = rect.x == 1 || cols - (rect.x + rect.w) == 1
            if hasHorizontalEdgeSlit, !isCenteredOversizedWidget(rect, cols: cols) {
                slits += 1
            }
            if rect.y == 1,
               !isVerticallyCenteredOversizedWidget(rect, rows: rows),
               !hasWidgetDirectlyAbove(rect, in: rects) {
                slits += 1
            }
            for otherIndex in (index + 1) ..< rects.count where hasSingleCellGapBetween(rect, rects[otherIndex]) {
                slits += 1
            }
        }
        return slits
    }

    /// 判断目标矩形正上方第零行是否存在覆盖其横向范围的组件。
    private func hasWidgetDirectlyAbove(_ rect: GridRect, in rects: [GridRect]) -> Bool {
        rects.contains { other in
            other.y == 0 && other.x < rect.x + rect.w && rect.x < other.x + other.w
        }
    }

    /// 判断两矩形在横向或纵向投影重叠时彼此间距是否恰好为一格。
    private func hasSingleCellGapBetween(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        let yOverlap = lhs.y < rhs.y + rhs.h && rhs.y < lhs.y + lhs.h
        if yOverlap, max(rhs.x - (lhs.x + lhs.w), lhs.x - (rhs.x + rhs.w)) == 1 {
            return true
        }
        let xOverlap = lhs.x < rhs.x + rhs.w && rhs.x < lhs.x + lhs.w
        return xOverlap && max(rhs.y - (lhs.y + lhs.h), lhs.y - (rhs.y + rhs.h)) == 1
    }

    /// 统计同侧多组件中与任何其他组件均未贴边相邻的悬浮孤岛数量。
    private func countIsolatedIslands(rects: [GridRect], cols: Int) -> Int {
        guard rects.count >= 2 else {
            return 0
        }
        let midCol = cols / 2
        let leftCount = rects.filter { $0.x + $0.w <= midCol }.count
        let rightCount = rects.filter { $0.x >= midCol }.count
        var islands = 0
        for (index, rect) in rects.enumerated() {
            let sideCount = rect.x + rect.w <= midCol ? leftCount : (rect.x >= midCol ? rightCount : rects.count)
            guard sideCount >= 2 else {
                continue
            }
            let hasNeighbor = rects.enumerated().contains { otherIndex, other in
                otherIndex != index && areOrthogonallyAdjacent(rect, other)
            }
            if !hasNeighbor {
                islands += 1
            }
        }
        return islands
    }

    /// 判断两个网格矩形是否在水平方向或垂直方向上无缝贴边相邻。
    private func areOrthogonallyAdjacent(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        let verticalTouch = (lhs.y + lhs.h == rhs.y || rhs.y + rhs.h == lhs.y)
            && lhs.x < rhs.x + rhs.w && rhs.x < lhs.x + lhs.w
        let horizontalTouch = (lhs.x + lhs.w == rhs.x || rhs.x + rhs.w == lhs.x)
            && lhs.y < rhs.y + rhs.h && rhs.y < lhs.y + lhs.h
        return verticalTouch || horizontalTouch
    }

    /// 校验内置模板组件尺寸是否达到清晰可读的最低推荐宽与高。
    private func fitsRecommendedTemplateMinimum(_ widget: WidgetInstance) -> Bool {
        guard let spec = widget.spec else {
            return true
        }
        switch spec {
        case .projectPods, .devPorts, .contextBrief:
            return widget.grid.w >= CoreConstants.aestheticWideTemplateMinWidth
                && widget.grid.h >= CoreConstants.layoutMinWidgetDimension
        case .inboxDock, .quickNote, .blocks:
            return widget.grid.w >= CoreConstants.layoutMinWidgetDimension
                && widget.grid.h >= CoreConstants.layoutMinWidgetDimension
        }
    }
}

/// 封装左右半区占地格数与全局几何质心的重心统计结构。
private struct BalanceStats {
    let leftArea: Int
    let rightArea: Int
    let totalArea: Int
    let centroidX: Double
    let centroidY: Double
}

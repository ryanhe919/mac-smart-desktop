// 实现五维一百分纯领域确定性桌面布局美学评估器，无副作用毫秒级量化排版质量。
import Foundation

/// 封装五维一百分桌面布局美学评分结果、结构化缺陷列表与准入判定结论。
public struct LayoutAestheticReport: Codable, Sendable, Equatable {
    public let alignmentScore: Int
    public let breathingScore: Int
    public let balanceScore: Int
    public let cohesionScore: Int
    public let proportionScore: Int
    public let overallScore: Int
    public let issues: [String]
    public let passed: Bool

    /// 使用五个维度的细分得分、总分、缺陷文案列表与准入状态初始化美学报告。
    public init(
        alignmentScore: Int,
        breathingScore: Int,
        balanceScore: Int,
        cohesionScore: Int,
        proportionScore: Int,
        overallScore: Int,
        issues: [String],
        passed: Bool
    ) {
        self.alignmentScore = alignmentScore
        self.breathingScore = breathingScore
        self.balanceScore = balanceScore
        self.cohesionScore = cohesionScore
        self.proportionScore = proportionScore
        self.overallScore = overallScore
        self.issues = issues
        self.passed = passed
    }
}

/// 纯领域无副作用的五维桌面布局美学评分器，量化轨道对齐、留白、均衡、紧凑度与比例。
public struct LayoutAestheticEvaluator: Sendable {
    /// 初始化纯领域桌面布局美学评估器。
    public init() {}

    /// 静态入口评估给定网格与活跃组件集合的五维美学得分与准入状态。
    public static func evaluate(
        grid: GridConfig,
        widgets: [WidgetInstance],
        maxAllowedAreaOverride: Int? = nil
    ) -> LayoutAestheticReport {
        LayoutAestheticEvaluator().evaluate(
            grid: grid,
            widgets: widgets,
            maxAllowedAreaOverride: maxAllowedAreaOverride
        )
    }

    /// 评估活跃小组件布局的五维一百分美学报告并检测重叠、越界与超覆屏硬缺陷。
    public func evaluate(
        grid: GridConfig,
        widgets: [WidgetInstance],
        maxAllowedAreaOverride: Int? = nil
    ) -> LayoutAestheticReport {
        let active = widgets.filter { $0.status == .active }
        guard !active.isEmpty else {
            return Self.perfectEmptyReport()
        }
        let integrity = inspectIntegrity(grid: grid, active: active, maxAllowedAreaOverride: maxAllowedAreaOverride)
        let alignment = evaluateAlignment(grid: grid, active: active)
        let breathing = evaluateBreathing(
            grid: grid,
            active: active,
            regularOccupied: integrity.regularOccupied,
            totalArea: integrity.totalArea,
            largeUserArea: integrity.largeUserArea,
            maxAllowedAreaOverride: maxAllowedAreaOverride
        )
        let balance = evaluateBalance(grid: grid, active: active)
        let cohesion = evaluateCohesion(grid: grid, active: active)
        let proportion = evaluateProportion(active: active)
        let rawSum = alignment.score + breathing.score + balance.score + cohesion.score + proportion.score
        let hasBlocker = integrity.hasHardBlocker || breathing.hasHardBlocker
        let overall = hasBlocker
            ? min(rawSum, CoreConstants.aestheticHardBlockerScoreCap)
            : max(0, min(CoreConstants.aestheticMaxTotalScore, rawSum))
        let allIssues = integrity.issues + alignment.issues + breathing.issues
            + balance.issues + cohesion.issues + proportion.issues
        return LayoutAestheticReport(
            alignmentScore: alignment.score,
            breathingScore: breathing.score,
            balanceScore: balance.score,
            cohesionScore: cohesion.score,
            proportionScore: proportion.score,
            overallScore: overall,
            issues: allIssues,
            passed: !hasBlocker && overall >= CoreConstants.aestheticPassThreshold
        )
    }

    /// 评估单个聚焦组件的自身边界、无碰撞、轨道贴合、呼吸留白与比例质量，不受存量满预算拖累。
    public func evaluateFocusedWidget(
        grid: GridConfig,
        widgets: [WidgetInstance],
        focusWidgetId: String
    ) -> LayoutAestheticReport {
        let active = widgets.filter { $0.status == .active }
        guard let focused = active.first(where: { $0.id == focusWidgetId }) else {
            return evaluate(grid: grid, widgets: widgets)
        }
        let others = active.filter { $0.id != focused.id }
        let integrity = inspectFocusedIntegrity(focused: focused, others: others, grid: grid)
        let alignment = evaluateFocusedAlignment(focused: focused, others: others, grid: grid)
        let breathing = evaluateFocusedBreathing(focused: focused, grid: grid)
        let cohesion = evaluateFocusedCohesion(focused: focused, others: others, grid: grid)
        let proportion = evaluateFocusedProportion(focused: focused)
        let balanceScore = CoreConstants.aestheticMaxBalanceScore
        let rawSum = alignment.score + breathing.score + balanceScore + cohesion.score + proportion.score
        let hasBlocker = integrity.hasHardBlocker
        let overall = hasBlocker
            ? min(rawSum, CoreConstants.aestheticHardBlockerScoreCap)
            : max(0, min(CoreConstants.aestheticMaxTotalScore, rawSum))
        let allIssues = integrity.issues + alignment.issues + breathing.issues + cohesion.issues + proportion.issues
        return LayoutAestheticReport(
            alignmentScore: alignment.score,
            breathingScore: breathing.score,
            balanceScore: balanceScore,
            cohesionScore: cohesion.score,
            proportionScore: proportion.score,
            overallScore: overall,
            issues: allIssues,
            passed: !hasBlocker && overall >= CoreConstants.aestheticPassThreshold
        )
    }

    /// 校验聚焦组件自身是否超出网格边界或与任意其他活跃组件发生重叠。
    private func inspectFocusedIntegrity(
        focused: WidgetInstance,
        others: [WidgetInstance],
        grid: GridConfig
    ) -> (hasHardBlocker: Bool, issues: [String]) {
        let cols = max(1, grid.columns)
        let rows = max(1, grid.rows)
        var issues: [String] = []
        let outOfBounds = !isWithinGrid(focused.grid, cols: cols, rows: rows)
        if outOfBounds {
            issues.append("组件 \(focused.id) 坐标超出 \(cols)×\(rows) 网格边界")
        }
        let overlapped = others.contains { rectsOverlap(focused.grid, $0.grid) }
        if overlapped {
            issues.append("组件 \(focused.id) 与其他活跃组件在网格上发生重叠")
        }
        return (outOfBounds || overlapped, issues)
    }

    /// 判断两个网格矩形是否存在面积交集。
    private func rectsOverlap(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        lhs.x < rhs.x + rhs.w && rhs.x < lhs.x + lhs.w
            && lhs.y < rhs.y + rhs.h && rhs.y < lhs.y + lhs.h
    }

    /// 校验活跃组件是否存在越界、网格重叠或总面积超出有效覆屏预算的硬缺陷，同时区分普通组件占用以保护大尺幅用户组件。
    private func inspectIntegrity(
        grid: GridConfig,
        active: [WidgetInstance],
        maxAllowedAreaOverride: Int?
    ) -> GeometryIntegrity {
        let cols = max(1, grid.columns)
        let rows = max(1, grid.rows)
        let scan = scanActiveGridOccupancy(active: active, cols: cols, rows: rows)
        var issues: [String] = []
        if scan.hasOutOfBounds {
            issues.append("检测到组件坐标超出 \(cols)×\(rows) 网格边界")
        }
        if scan.hasOverlap {
            issues.append("检测到多个活跃组件在网格上发生重叠")
        }
        let effectiveMaxCells = effectiveMaxAllowedCells(
            grid: grid,
            largeUserArea: scan.largeUserArea,
            maxAllowedAreaOverride: maxAllowedAreaOverride
        )
        let overCoverage = scan.totalArea > effectiveMaxCells
        if overCoverage {
            issues.append("组件总占位 \(scan.totalArea) 格超出覆屏预算上限 \(effectiveMaxCells) 格")
        }
        return GeometryIntegrity(
            regularOccupied: scan.regularOccupied,
            totalArea: scan.totalArea,
            largeUserArea: scan.largeUserArea,
            hasHardBlocker: scan.hasOutOfBounds || scan.hasOverlap || overCoverage,
            issues: issues
        )
    }

    /// 扫描活跃组件的越界、重叠与总占用面积并构建不含大尺幅用户组件的普通组件占用矩阵。
    private func scanActiveGridOccupancy(
        active: [WidgetInstance],
        cols: Int,
        rows: Int
    ) -> (regularOccupied: [[Bool]], totalArea: Int, largeUserArea: Int, hasOutOfBounds: Bool, hasOverlap: Bool) {
        var occupied = Array(repeating: Array(repeating: false, count: rows), count: cols)
        var regularOccupied = Array(repeating: Array(repeating: false, count: rows), count: cols)
        var hasOutOfBounds = false
        var hasOverlap = false
        var totalArea = 0
        var largeUserArea = 0
        for widget in active {
            let rect = widget.grid
            let area = max(0, rect.w) * max(0, rect.h)
            totalArea += area
            let isLargeUser = isLargeUserWidget(widget)
            if isLargeUser {
                largeUserArea += area
            }
            guard isWithinGrid(rect, cols: cols, rows: rows) else {
                hasOutOfBounds = true
                continue
            }
            if markAndDetectOverlap(rect, on: &occupied) {
                hasOverlap = true
            }
            if !isLargeUser {
                _ = markAndDetectOverlap(rect, on: &regularOccupied)
            }
        }
        return (regularOccupied, totalArea, largeUserArea, hasOutOfBounds, hasOverlap)
    }

    /// 计算计入可选存量覆屏上限或用户主动创建大组件面积后的有效覆屏单元预算。
    func effectiveMaxAllowedCells(
        grid: GridConfig,
        largeUserArea: Int,
        maxAllowedAreaOverride: Int?
    ) -> Int {
        let totalCells = max(1, grid.columns) * max(1, grid.rows)
        let maxCells = Int((Double(totalCells) * grid.maxCoverageRatio).rounded(.down))
        if let override = maxAllowedAreaOverride {
            return max(maxCells, override)
        }
        return min(totalCells, maxCells + largeUserArea)
    }

    /// 判断目标网格矩形是否完整落在画布列数与行数边界内。
    func isWithinGrid(_ rect: GridRect, cols: Int, rows: Int) -> Bool {
        rect.x >= 0 && rect.y >= 0 && rect.w >= 1 && rect.h >= 1
            && rect.x + rect.w <= cols && rect.y + rect.h <= rows
    }

    /// 标记目标矩形占用的网格单元并返回是否与已有占用发生碰撞。
    private func markAndDetectOverlap(_ rect: GridRect, on occupied: inout [[Bool]]) -> Bool {
        var collided = false
        for col in rect.x ..< (rect.x + rect.w) {
            for row in rect.y ..< (rect.y + rect.h) {
                if occupied[col][row] {
                    collided = true
                }
                occupied[col][row] = true
            }
        }
        return collided
    }

    /// 构造无活跃组件桌面时的默认满分美学评估报告。
    private static func perfectEmptyReport() -> LayoutAestheticReport {
        let total = CoreConstants.aestheticMaxAlignmentScore
            + CoreConstants.aestheticMaxBreathingScore
            + CoreConstants.aestheticMaxBalanceScore
            + CoreConstants.aestheticMaxCohesionScore
            + CoreConstants.aestheticMaxProportionScore
        return LayoutAestheticReport(
            alignmentScore: CoreConstants.aestheticMaxAlignmentScore,
            breathingScore: CoreConstants.aestheticMaxBreathingScore,
            balanceScore: CoreConstants.aestheticMaxBalanceScore,
            cohesionScore: CoreConstants.aestheticMaxCohesionScore,
            proportionScore: CoreConstants.aestheticMaxProportionScore,
            overallScore: total,
            issues: [],
            passed: true
        )
    }
}

/// 封装单维度美学子评分结果与对应缺陷文案列表。
struct DimensionEvaluation {
    let score: Int
    let issues: [String]
    let hasHardBlocker: Bool

    /// 使用维度得分、缺陷列表与可选硬缺陷标记初始化子评分结果。
    init(score: Int, issues: [String], hasHardBlocker: Bool = false) {
        self.score = score
        self.issues = issues
        self.hasHardBlocker = hasHardBlocker
    }
}

/// 封装布局几何完整性校验产出的普通组件占用矩阵、总格数、大尺幅用户组件面积与硬缺陷状态。
private struct GeometryIntegrity {
    let regularOccupied: [[Bool]]
    let totalArea: Int
    let largeUserArea: Int
    let hasHardBlocker: Bool
    let issues: [String]
}

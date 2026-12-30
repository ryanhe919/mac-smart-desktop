// 实现保护锁定锚点与非碰撞邻居不动、仅局部轻推碰撞未锁定邻居的网格求解器扩展。
import Foundation

/// 封装锚点安全局部重排求解后的活跃组件列表、变更子集与发生让位位移的邻居标识。
public struct LocalReflowResult: Sendable, Equatable {
    public let updated: [WidgetInstance]
    public let changed: [WidgetInstance]
    public let nudgedWidgetIds: [String]

    /// 使用更新后活跃组件列表、实际变更组件子集与被轻推邻居标识列表初始化局部重排结果。
    public init(updated: [WidgetInstance], changed: [WidgetInstance], nudgedWidgetIds: [String]) {
        self.updated = updated
        self.changed = changed
        self.nudgedWidgetIds = nudgedWidgetIds
    }
}

/// 为 LayoutSolver 扩展严格遵循防抖动与锁定保护硬不变量的锚点安全局部重排求解能力。
extension LayoutSolver {
    /// 校验目标坐标与锁定契约，保持非碰撞组件原位不动，仅将碰撞未锁定邻居局部轻推至最近合法空位。
    public func resolvePlacementWithLocalReflow(
        targetPlacements: [String: GridRect],
        activeWidgets: [WidgetInstance],
        grid: GridConfig,
        allowMovingLocked: Bool,
        updatedAtMs: Int64,
        minDimension: Int = CoreConstants.layoutMinWidgetDimension
    ) throws -> LocalReflowResult {
        guard !targetPlacements.isEmpty else {
            return LocalReflowResult(updated: activeWidgets, changed: [], nudgedWidgetIds: [])
        }
        try validateTargetPlacements(
            targetPlacements,
            activeWidgets: activeWidgets,
            grid: grid,
            allowMovingLocked: allowMovingLocked,
            minDimension: minDimension
        )
        let targetRects = Array(targetPlacements.values)
        let (fixedNonTarget, collidingUnlocked) = partitionNonTargetWidgets(
            activeWidgets: activeWidgets,
            targetIds: Set(targetPlacements.keys),
            targetRects: targetRects
        )
        let nudgedRects = try placeCollidingNeighbors(
            collidingUnlocked,
            targetRects: targetRects,
            fixedNonTarget: fixedNonTarget,
            grid: grid
        )
        return assembleLocalReflowResult(
            activeWidgets: activeWidgets,
            targetPlacements: targetPlacements,
            nudgedRects: nudgedRects,
            updatedAtMs: updatedAtMs
        )
    }

    /// 校验目标组件存在性、网格边界、最小尺寸、目标间零重叠及全部锁定锚点不可侵犯约束。
    private func validateTargetPlacements(
        _ targetPlacements: [String: GridRect],
        activeWidgets: [WidgetInstance],
        grid: GridConfig,
        allowMovingLocked: Bool,
        minDimension: Int
    ) throws {
        let activeById = Dictionary(uniqueKeysWithValues: activeWidgets.map { ($0.id, $0) })
        let sortedTargets = targetPlacements.sorted { $0.key < $1.key }
        var targetOccupied = makeOccupiedMatrix(grid: grid)
        for (widgetId, rect) in sortedTargets {
            guard let widget = activeById[widgetId] else {
                throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
            }
            guard rect.w >= minDimension, rect.h >= minDimension else {
                throw SmartDesktopError.invalidParams("Widget '\(widgetId)' size is below minimum \(minDimension)x\(minDimension)")
            }
            guard canPlace(rect, in: grid, occupied: targetOccupied) else {
                throw SmartDesktopError.invalidParams("Target placement for '\(widgetId)' exceeds bounds or overlaps another target")
            }
            if widget.locked, !allowMovingLocked, rect != widget.grid {
                throw SmartDesktopError.invalidParams("Cannot move locked widget '\(widgetId)'")
            }
            markOccupied(rect, on: &targetOccupied, grid: grid)
        }
        try validateNoOverlapWithOtherLocked(
            targetPlacements: targetPlacements,
            activeWidgets: activeWidgets
        )
    }

    /// 校验任意目标矩形不与未包含在目标集合中的已锁定锚点发生任何网格单元重叠。
    private func validateNoOverlapWithOtherLocked(
        targetPlacements: [String: GridRect],
        activeWidgets: [WidgetInstance]
    ) throws {
        let targetIds = Set(targetPlacements.keys)
        for widget in activeWidgets where widget.locked && !targetIds.contains(widget.id) {
            for rect in targetPlacements.values where rectsIntersect(rect, widget.grid) {
                throw SmartDesktopError.invalidParams("Target placement overlaps locked widget '\(widget.id)'")
            }
        }
    }

    /// 将非目标活跃组件拆分为保持原位不动的固定组件与需局部轻推的碰撞未锁定邻居。
    private func partitionNonTargetWidgets(
        activeWidgets: [WidgetInstance],
        targetIds: Set<String>,
        targetRects: [GridRect]
    ) -> (fixed: [WidgetInstance], collidingUnlocked: [WidgetInstance]) {
        var fixed: [WidgetInstance] = []
        var colliding: [WidgetInstance] = []
        for widget in activeWidgets where !targetIds.contains(widget.id) {
            let collides = targetRects.contains { rectsIntersect($0, widget.grid) }
            if collides, !widget.locked {
                colliding.append(widget)
            } else {
                fixed.append(widget)
            }
        }
        let sortedColliding = colliding.sorted { lhs, rhs in
            if lhs.priorityScore != rhs.priorityScore {
                return lhs.priorityScore > rhs.priorityScore
            }
            if lhs.lastInteractedAt != rhs.lastInteractedAt {
                return lhs.lastInteractedAt > rhs.lastInteractedAt
            }
            return lhs.id < rhs.id
        }
        return (fixed, sortedColliding)
    }

    /// 仅对碰撞的未锁定邻居按优先级降序寻找同侧且就近的合法空位，无合法空位时立即报错。
    private func placeCollidingNeighbors(
        _ collidingUnlocked: [WidgetInstance],
        targetRects: [GridRect],
        fixedNonTarget: [WidgetInstance],
        grid: GridConfig
    ) throws -> [String: GridRect] {
        var occupied = makeOccupiedMatrix(grid: grid)
        var existingRects: [GridRect] = []
        for rect in targetRects {
            markOccupied(rect, on: &occupied, grid: grid)
            existingRects.append(rect)
        }
        for widget in fixedNonTarget {
            markOccupied(widget.grid, on: &occupied, grid: grid)
            existingRects.append(widget.grid)
        }
        let preferences = Self.makePreferenceMatrix(grid: grid)
        var nudged: [String: GridRect] = [:]
        for neighbor in collidingUnlocked {
            guard let nextRect = findNearestLocalReflowRect(
                for: neighbor.grid,
                grid: grid,
                occupied: occupied,
                preferences: preferences,
                existingRects: existingRects
            ) else {
                throw SmartDesktopError.layoutNoSpace(
                    "No legal grid space to reflow colliding widget '\(neighbor.id)'"
                )
            }
            markOccupied(nextRect, on: &occupied, grid: grid)
            existingRects.append(nextRect)
            nudged[neighbor.id] = nextRect
        }
        return nudged
    }

    /// 结合同侧轨道保持、曼哈顿位移惩罚与 Bento 偏好打分为单个碰撞邻居寻找最佳合法空位。
    private func findNearestLocalReflowRect(
        for original: GridRect,
        grid: GridConfig,
        occupied: [[Bool]],
        preferences: [[Double]],
        existingRects: [GridRect]
    ) -> GridRect? {
        guard original.w <= grid.columns, original.h <= grid.rows else {
            return nil
        }
        let midCol = Double(grid.columns) / 2.0
        let originalOnLeft = Double(original.x) + Double(original.w) / 2.0 < midCol
        var bestRect: GridRect?
        var bestScore = -Double.greatestFiniteMagnitude
        for row in 0 ... (grid.rows - original.h) {
            for col in 0 ... (grid.columns - original.w) {
                let candidate = GridRect(x: col, y: row, w: original.w, h: original.h)
                guard canPlace(candidate, in: grid, occupied: occupied) else {
                    continue
                }
                let score = scoreLocalReflowCandidate(
                    candidate,
                    original: original,
                    originalOnLeft: originalOnLeft,
                    grid: grid,
                    preferences: preferences,
                    existingRects: existingRects
                )
                if score > bestScore {
                    bestScore = score
                    bestRect = candidate
                }
            }
        }
        return bestRect
    }

    /// 计算单个局部轻推候选位置综合得分：保留同侧轨道、惩罚长距离位移并兼顾呼吸区与齐平。
    private func scoreLocalReflowCandidate(
        _ candidate: GridRect,
        original: GridRect,
        originalOnLeft: Bool,
        grid: GridConfig,
        preferences: [[Double]],
        existingRects: [GridRect]
    ) -> Double {
        let base = rectPreferenceScore(candidate, preferences: preferences)
        let alignment = bentoAlignmentBonus(for: candidate, existingRects: existingRects, grid: grid)
        let gapPenalty = singleCellGapPenalty(for: candidate, existingRects: existingRects, grid: grid)
        let dockPenalty = dockBreathingPenalty(for: candidate, grid: grid)
        let distance = Double(abs(candidate.x - original.x) + abs(candidate.y - original.y))
        let distancePenalty = distance * CoreConstants.localReflowDistancePenaltyPerCell
        let candidateOnLeft = Double(candidate.x) + Double(candidate.w) / 2.0 < Double(grid.columns) / 2.0
        let sameSideBonus = candidateOnLeft == originalOnLeft ? CoreConstants.localReflowSameSideBonus : 0.0
        return base + alignment + sameSideBonus - distancePenalty - gapPenalty - dockPenalty
    }

    /// 组装最终活跃组件列表、变更子集与让位邻居标识，并同步 sizeHint 且保留原有锁定标记。
    private func assembleLocalReflowResult(
        activeWidgets: [WidgetInstance],
        targetPlacements: [String: GridRect],
        nudgedRects: [String: GridRect],
        updatedAtMs: Int64
    ) -> LocalReflowResult {
        var updated: [WidgetInstance] = []
        var changed: [WidgetInstance] = []
        var nudgedIds: [String] = []
        for widget in activeWidgets {
            let isTarget = targetPlacements[widget.id] != nil
            let nextRect = targetPlacements[widget.id] ?? nudgedRects[widget.id]
            guard let nextRect, nextRect != widget.grid else {
                updated.append(widget)
                continue
            }
            var copy = widget
            copy.grid = nextRect
            copy.sizeHint = Self.inferredSizeHint(for: nextRect)
            copy.updatedAt = updatedAtMs
            if isTarget {
                copy.lastInteractedAt = updatedAtMs
            } else {
                nudgedIds.append(widget.id)
            }
            copy.version += 1
            updated.append(copy)
            changed.append(copy)
        }
        return LocalReflowResult(updated: updated, changed: changed, nudgedWidgetIds: nudgedIds)
    }

    /// 判断两个网格矩形是否存在至少一个重叠的网格单元格。
    private func rectsIntersect(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        lhs.x < rhs.x + rhs.w
            && rhs.x < lhs.x + lhs.w
            && lhs.y < rhs.y + rhs.h
            && rhs.y < lhs.y + lhs.h
    }
}

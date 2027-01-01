// 实现严守锁定锚点硬约束的桌面弹性网格自动排版与空位求解器。
import Foundation

/// 封装自动排版求解器输出的活跃组件集合、已归档组件集合与溢出计数。
public struct LayoutPlan: Sendable, Equatable {
    public let activeWidgets: [WidgetInstance]
    public let archivedWidgets: [WidgetInstance]
    public let overflowCount: Int

    /// 使用求解后的活跃组件、归档组件与本次溢出计数初始化排版方案。
    public init(activeWidgets: [WidgetInstance], archivedWidgets: [WidgetInstance], overflowCount: Int) {
        self.activeWidgets = activeWidgets
        self.archivedWidgets = archivedWidgets
        self.overflowCount = overflowCount
    }
}

/// 封装单组件空位查找求得的目标网格坐标与被腾挪收纳的未锁定组件标识列表。
public struct PlacementResolution: Sendable, Equatable {
    public let rect: GridRect
    public let evictedWidgetIds: [String]

    /// 使用落位网格矩形与可选腾挪组件标识集合初始化落位结果。
    public init(rect: GridRect, evictedWidgetIds: [String]) {
        self.rect = rect
        self.evictedWidgetIds = evictedWidgetIds
    }
}

/// 纯函数无副作用的锚点感知桌面网格排版求解器，绝对不移动、修改或归档已锁定组件。
public struct LayoutSolver: Sendable {
    /// 初始化锚点感知排版求解器。
    public init() {}

    /// 将语义尺寸档位映射为标准网格宽与高。
    public static func dimensions(for sizeHint: SizeHint) -> (w: Int, h: Int) {
        switch sizeHint {
        case .small:
            (CoreConstants.sizeHintSmallWidth, CoreConstants.sizeHintSmallHeight)
        case .medium:
            (CoreConstants.sizeHintMediumWidth, CoreConstants.sizeHintMediumHeight)
        case .large:
            (CoreConstants.sizeHintLargeWidth, CoreConstants.sizeHintLargeHeight)
        case .extraLarge:
            (CoreConstants.sizeHintExtraLargeWidth, CoreConstants.sizeHintExtraLargeHeight)
        }
    }

    /// 优先取首选网格宽高，否则保留组件网格合法正宽高并钳位至画布范围，非法时回退语义尺寸档位。
    public static func resolvedDimensions(
        for widget: WidgetInstance,
        preferredGrid: GridRect?,
        in grid: GridConfig
    ) -> (w: Int, h: Int) {
        if let preferredGrid {
            return (w: preferredGrid.w, h: preferredGrid.h)
        }
        let maxCols = max(1, grid.columns)
        let maxRows = max(1, grid.rows)
        if widget.grid.w >= 1, widget.grid.h >= 1 {
            return (w: min(widget.grid.w, maxCols), h: min(widget.grid.h, maxRows))
        }
        let fallback = dimensions(for: widget.sizeHint)
        return (w: min(max(1, fallback.w), maxCols), h: min(max(1, fallback.h), maxRows))
    }

    /// 根据网格矩形面积反推对应的语义尺寸档位。
    public static func inferredSizeHint(for rect: GridRect) -> SizeHint {
        let area = rect.w * rect.h
        if area <= CoreConstants.sizeHintSmallMaxArea {
            return .small
        }
        if area <= CoreConstants.sizeHintMediumMaxArea {
            return .medium
        }
        if area <= CoreConstants.sizeHintLargeMaxArea {
            return .large
        }
        return .extraLarge
    }

    /// 在原位钉死全部已锁定组件的前提下，按预算与防抖动规则求解桌面完整排版结果。
    public func solve(
        grid: GridConfig,
        widgets: [WidgetInstance],
        newlyRequestedIds: Set<String> = [],
        previouslyActiveIds: Set<String> = []
    ) -> LayoutPlan {
        var occupied = makeOccupiedMatrix(grid: grid)
        let lockedActive = widgets.filter { $0.status == .active && $0.locked }
        for lockedWidget in lockedActive {
            markOccupied(lockedWidget.grid, on: &occupied, grid: grid)
        }
        let totalBudget = Int(Double(grid.columns * grid.rows) * grid.maxCoverageRatio)
        let existingActiveArea = widgets
            .filter { $0.status == .active && previouslyActiveIds.contains($0.id) }
            .reduce(0) { $0 + $1.grid.w * $1.grid.h }
        let effectiveBudget = max(totalBudget, existingActiveArea)
        let preferences = Self.makePreferenceMatrix(grid: grid)
        let unlockedCandidates = sortCandidates(
            widgets.filter { $0.status == .active && !$0.locked },
            newlyRequestedIds: newlyRequestedIds,
            previouslyActiveIds: previouslyActiveIds
        )
        let preArchived = widgets.filter { $0.status == .archived }
        return placeCandidates(
            unlockedCandidates,
            lockedActive: lockedActive,
            preArchived: preArchived,
            newlyRequestedIds: newlyRequestedIds,
            previouslyActiveIds: previouslyActiveIds,
            grid: grid,
            totalBudget: totalBudget,
            effectiveBudget: effectiveBudget,
            preferences: preferences,
            occupied: &occupied
        )
    }

    /// 为指定语义尺寸档位寻找不与已锁定组件冲突的合法网格空位，必要时仅腾挪最低分未锁定组件。
    public func findPlacement(
        forSize sizeHint: SizeHint,
        grid: GridConfig,
        existingActive: [WidgetInstance],
        preferredRect: GridRect? = nil
    ) throws -> PlacementResolution {
        let dims = Self.dimensions(for: sizeHint)
        return try findPlacement(
            w: dims.w,
            h: dims.h,
            grid: grid,
            existingActive: existingActive,
            preferredRect: preferredRect
        )
    }

    /// 为指定网格宽高寻找绕开所有活跃与锁定组件的合法空位，空间不足时仅腾挪最低分未锁定组件。
    public func findPlacement(
        w: Int,
        h: Int,
        grid: GridConfig,
        existingActive: [WidgetInstance],
        preferredRect: GridRect? = nil
    ) throws -> PlacementResolution {
        guard w >= 1, h >= 1, w <= grid.columns, h <= grid.rows else {
            throw SmartDesktopError.layoutNoSpace("Requested widget dimensions exceed canvas grid bounds")
        }
        let preferences = Self.makePreferenceMatrix(grid: grid)
        let initialOccupied = buildOccupied(from: existingActive, grid: grid)
        let activeRects = existingActive.filter { $0.status == .active }.map(\.grid)
        if let directRect = findDirectOrBestRect(
            w: w,
            h: h,
            preferredRect: preferredRect,
            grid: grid,
            occupied: initialOccupied,
            preferences: preferences,
            existingRects: activeRects
        ) {
            return PlacementResolution(rect: directRect, evictedWidgetIds: [])
        }
        return try evictUnlockedUntilPlaced(
            w: w,
            h: h,
            preferredRect: preferredRect,
            grid: grid,
            existingActive: existingActive,
            preferences: preferences
        )
    }

    /// 依次为排序后的未锁定候选组件尝试原位保位、最高分空位放置或溢出归档。
    private func placeCandidates(
        _ candidates: [WidgetInstance],
        lockedActive: [WidgetInstance],
        preArchived: [WidgetInstance],
        newlyRequestedIds: Set<String>,
        previouslyActiveIds: Set<String>,
        grid: GridConfig,
        totalBudget: Int,
        effectiveBudget: Int,
        preferences: [[Double]],
        occupied: inout [[Bool]]
    ) -> LayoutPlan {
        let fullCanvasBudget = grid.columns * grid.rows
        var usedArea = countOccupied(occupied)
        var active = lockedActive
        var archived = preArchived
        var overflowCount = 0
        for candidate in candidates {
            let area = candidate.grid.w * candidate.grid.h
            let allowedBudget = allowedAreaBudget(
                for: candidate,
                newlyRequestedIds: newlyRequestedIds,
                previouslyActiveIds: previouslyActiveIds,
                totalBudget: totalBudget,
                effectiveBudget: effectiveBudget,
                fullCanvasBudget: fullCanvasBudget
            )
            guard usedArea + area <= allowedBudget else {
                archived.append(asArchived(candidate))
                overflowCount += 1
                continue
            }
            if let placedRect = findDirectOrBestRect(
                w: candidate.grid.w,
                h: candidate.grid.h,
                preferredRect: candidate.grid,
                grid: grid,
                occupied: occupied,
                preferences: preferences,
                existingRects: active.map(\.grid)
            ) {
                var placed = candidate
                placed.grid = placedRect
                markOccupied(placedRect, on: &occupied, grid: grid)
                usedArea += area
                active.append(placed)
            } else {
                archived.append(asArchived(candidate))
                overflowCount += 1
            }
        }
        return LayoutPlan(activeWidgets: active, archivedWidgets: archived, overflowCount: overflowCount)
    }

    /// 计算单个候选组件允许使用的覆盖面积预算：用户新请求与既有用户创建组件不截断至自动预算。
    private func allowedAreaBudget(
        for candidate: WidgetInstance,
        newlyRequestedIds: Set<String>,
        previouslyActiveIds: Set<String>,
        totalBudget: Int,
        effectiveBudget: Int,
        fullCanvasBudget: Int
    ) -> Int {
        if newlyRequestedIds.contains(candidate.id) || candidate.source == .userPrompt {
            return fullCanvasBudget
        }
        if previouslyActiveIds.contains(candidate.id) {
            return effectiveBudget
        }
        return totalBudget
    }

    /// 按优先级由低到高逐一腾挪未锁定活跃组件直到出现合法空位，绝不触碰已锁定组件。
    private func evictUnlockedUntilPlaced(
        w: Int,
        h: Int,
        preferredRect: GridRect?,
        grid: GridConfig,
        existingActive: [WidgetInstance],
        preferences: [[Double]]
    ) throws -> PlacementResolution {
        var remaining = existingActive
        let unlockedAscending = existingActive
            .filter { $0.status == .active && !$0.locked }
            .sorted { lhs, rhs in
                if lhs.priorityScore != rhs.priorityScore {
                    return lhs.priorityScore < rhs.priorityScore
                }
                if lhs.lastInteractedAt != rhs.lastInteractedAt {
                    return lhs.lastInteractedAt < rhs.lastInteractedAt
                }
                return lhs.id > rhs.id
            }
        var evictedIds: [String] = []
        for victim in unlockedAscending {
            remaining.removeAll { $0.id == victim.id }
            evictedIds.append(victim.id)
            let occupied = buildOccupied(from: remaining, grid: grid)
            let remainingRects = remaining.filter { $0.status == .active }.map(\.grid)
            if let rect = findDirectOrBestRect(
                w: w,
                h: h,
                preferredRect: preferredRect,
                grid: grid,
                occupied: occupied,
                preferences: preferences,
                existingRects: remainingRects
            ) {
                return PlacementResolution(rect: rect, evictedWidgetIds: evictedIds)
            }
        }
        throw SmartDesktopError.layoutNoSpace("No available grid space without overlapping locked widgets")
    }
}

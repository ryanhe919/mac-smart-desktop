// 提供跨分辨率网格坐标比例适配以及替换归档与合并保留两种方案导入排布规划器。
import Foundation

/// 封装方案导入经过跨网格适配与无重叠排布后输出的最终活跃与历史抽屉组件集合。
public struct PresetAdaptedLayoutPlan: Sendable, Equatable {
    public let activeWidgets: [WidgetInstance]
    public let archivedWidgets: [WidgetInstance]
    public let archivedPreviousCount: Int
    public let overflowArchivedCount: Int

    /// 使用最终活跃组件、历史抽屉组件、收纳旧卡计数与溢出归档计数初始化排布方案。
    public init(
        activeWidgets: [WidgetInstance],
        archivedWidgets: [WidgetInstance],
        archivedPreviousCount: Int,
        overflowArchivedCount: Int
    ) {
        self.activeWidgets = activeWidgets
        self.archivedWidgets = archivedWidgets
        self.archivedPreviousCount = archivedPreviousCount
        self.overflowArchivedCount = overflowArchivedCount
    }
}

/// 纯领域无副作用的方案导入跨网格坐标比例适配与无冲突落位排布器。
public enum PresetLayoutAdapter {
    /// 将源桌面网格坐标系中的矩形按比例缩放并安全钳制到目标桌面网格边界内。
    public static func adaptRect(
        _ rect: GridRect,
        from sourceGrid: GridConfig,
        to targetGrid: GridConfig
    ) -> GridRect {
        let targetCols = max(1, targetGrid.columns)
        let targetRows = max(1, targetGrid.rows)
        let sourceCols = max(1, sourceGrid.columns)
        let sourceRows = max(1, sourceGrid.rows)
        if sourceCols == targetCols, sourceRows == targetRows {
            return clampRect(rect, columns: targetCols, rows: targetRows)
        }
        let colRatio = Double(targetCols) / Double(sourceCols)
        let rowRatio = Double(targetRows) / Double(sourceRows)
        let scaledW = max(1, min(targetCols, Int((Double(rect.w) * colRatio).rounded())))
        let scaledH = max(1, min(targetRows, Int((Double(rect.h) * rowRatio).rounded())))
        let scaledX = max(0, min(targetCols - scaledW, Int((Double(rect.x) * colRatio).rounded())))
        let scaledY = max(0, min(targetRows - scaledH, Int((Double(rect.y) * rowRatio).rounded())))
        return GridRect(x: scaledX, y: scaledY, w: scaledW, h: scaledH)
    }

    /// 构造替换模式排布方案：将全部既有活跃组件安全归档至历史抽屉，再无重叠落位导入组件。
    public static func buildReplacementPlan(
        importedWidgets: [WidgetInstance],
        existingActive: [WidgetInstance],
        existingArchived: [WidgetInstance],
        sourceGrid: GridConfig,
        targetGrid: GridConfig,
        timestampMs: Int64,
        layoutSolver: LayoutSolver = LayoutSolver()
    ) -> PresetAdaptedLayoutPlan {
        let archivedPrevious = existingActive.map { widget in
            makeArchivedCopy(widget, timestampMs: timestampMs, incrementVersion: true)
        }
        var occupied = makeEmptyMatrix(grid: targetGrid)
        let preferences = LayoutSolver.makePreferenceMatrix(grid: targetGrid)
        let placement = placeImportedWidgets(
            importedWidgets,
            initialActive: [],
            occupied: &occupied,
            sourceGrid: sourceGrid,
            targetGrid: targetGrid,
            preferences: preferences,
            timestampMs: timestampMs,
            layoutSolver: layoutSolver
        )
        let finalArchived = placement.overflowArchived + archivedPrevious + existingArchived
        return PresetAdaptedLayoutPlan(
            activeWidgets: placement.active,
            archivedWidgets: finalArchived,
            archivedPreviousCount: archivedPrevious.count,
            overflowArchivedCount: placement.overflowCount
        )
    }

    /// 构造合并模式排布方案：严守全部现有活跃组件与锁定锚点不动，为新导入组件寻位或溢出归档。
    public static func buildMergePlan(
        importedWidgets: [WidgetInstance],
        existingActive: [WidgetInstance],
        existingArchived: [WidgetInstance],
        sourceGrid: GridConfig,
        targetGrid: GridConfig,
        timestampMs: Int64,
        layoutSolver: LayoutSolver = LayoutSolver()
    ) -> PresetAdaptedLayoutPlan {
        var occupied = makeEmptyMatrix(grid: targetGrid)
        for widget in existingActive where widget.status == .active {
            markOccupied(widget.grid, on: &occupied, grid: targetGrid)
        }
        let preferences = LayoutSolver.makePreferenceMatrix(grid: targetGrid)
        let placement = placeImportedWidgets(
            importedWidgets,
            initialActive: existingActive,
            occupied: &occupied,
            sourceGrid: sourceGrid,
            targetGrid: targetGrid,
            preferences: preferences,
            timestampMs: timestampMs,
            layoutSolver: layoutSolver
        )
        let finalArchived = placement.overflowArchived + existingArchived
        return PresetAdaptedLayoutPlan(
            activeWidgets: placement.active,
            archivedWidgets: finalArchived,
            archivedPreviousCount: 0,
            overflowArchivedCount: placement.overflowCount
        )
    }

    /// 为导入组件签发绝不与现有活跃或归档组件冲突的全新本地唯一标识。
    public static func makeUniqueWidgetId(existingIds: inout Set<String>) -> String {
        while true {
            let shortId = UUID().uuidString
                .replacingOccurrences(of: "-", with: "")
                .lowercased()
                .prefix(CoreConstants.presetShortUUIDLength)
            let candidate = "\(CoreConstants.presetImportedWidgetIdPrefix)\(shortId)"
            if existingIds.insert(candidate).inserted {
                return candidate
            }
        }
    }

    /// 优先落位锁定导入卡再依次按适配坐标或最优空位排布其余导入活跃组件，放不下时平滑归档。
    private static func placeImportedWidgets(
        _ importedWidgets: [WidgetInstance],
        initialActive: [WidgetInstance],
        occupied: inout [[Bool]],
        sourceGrid: GridConfig,
        targetGrid: GridConfig,
        preferences: [[Double]],
        timestampMs: Int64,
        layoutSolver: LayoutSolver
    ) -> (active: [WidgetInstance], overflowArchived: [WidgetInstance], overflowCount: Int) {
        var active = initialActive
        var archived: [WidgetInstance] = []
        var overflowCount = 0
        let importedActive = importedWidgets
            .filter { $0.status == .active }
            .sorted { lhs, rhs in
                if lhs.locked != rhs.locked {
                    return lhs.locked && !rhs.locked
                }
                return lhs.priorityScore > rhs.priorityScore
            }
        for widget in importedActive {
            let adapted = adaptRect(widget.grid, from: sourceGrid, to: targetGrid)
            if let placedRect = findNonOverlappingRect(
                preferred: adapted,
                grid: targetGrid,
                occupied: occupied,
                preferences: preferences,
                existingRects: active.map(\.grid),
                layoutSolver: layoutSolver
            ) {
                var placed = widget
                placed.grid = placedRect
                placed.sizeHint = LayoutSolver.inferredSizeHint(for: placedRect)
                placed.status = .active
                placed.updatedAt = timestampMs
                placed.lastInteractedAt = timestampMs
                markOccupied(placedRect, on: &occupied, grid: targetGrid)
                active.append(placed)
            } else {
                archived.append(makeArchivedCopy(widget, timestampMs: timestampMs, incrementVersion: false))
                overflowCount += 1
            }
        }
        let preArchived = importedWidgets
            .filter { $0.status == .archived }
            .map { makeArchivedCopy($0, timestampMs: timestampMs, incrementVersion: false) }
        archived.append(contentsOf: preArchived)
        return (active, archived, overflowCount)
    }

    /// 优先尝试适配原位，不可用时借助 LayoutSolver 视觉偏好矩阵在未占用区域中选取最优空位。
    private static func findNonOverlappingRect(
        preferred: GridRect,
        grid: GridConfig,
        occupied: [[Bool]],
        preferences: [[Double]],
        existingRects: [GridRect],
        layoutSolver: LayoutSolver
    ) -> GridRect? {
        if let direct = layoutSolver.findDirectOrBestRect(
            w: preferred.w,
            h: preferred.h,
            preferredRect: preferred,
            grid: grid,
            occupied: occupied,
            preferences: preferences,
            existingRects: existingRects
        ) {
            return direct
        }
        return nil
    }

    /// 将矩形坐标与宽高安全钳制在目标网格合法闭区间内。
    private static func clampRect(_ rect: GridRect, columns: Int, rows: Int) -> GridRect {
        let clampedW = max(1, min(columns, rect.w))
        let clampedH = max(1, min(rows, rect.h))
        let clampedX = max(0, min(columns - clampedW, rect.x))
        let clampedY = max(0, min(rows - clampedH, rect.y))
        return GridRect(x: clampedX, y: clampedY, w: clampedW, h: clampedH)
    }

    /// 返回状态转为历史抽屉且解除锁定标志的组件副本。
    private static func makeArchivedCopy(
        _ widget: WidgetInstance,
        timestampMs: Int64,
        incrementVersion: Bool
    ) -> WidgetInstance {
        var copy = widget
        copy.status = .archived
        copy.locked = false
        copy.updatedAt = timestampMs
        if incrementVersion {
            copy.version += 1
        }
        return copy
    }

    /// 初始化目标网格的全空闲二维布尔占用矩阵。
    private static func makeEmptyMatrix(grid: GridConfig) -> [[Bool]] {
        Array(repeating: Array(repeating: false, count: max(1, grid.rows)), count: max(1, grid.columns))
    }

    /// 将有效网格矩形覆盖的全部单元标记为已占用状态。
    private static func markOccupied(_ rect: GridRect, on occupied: inout [[Bool]], grid: GridConfig) {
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
}

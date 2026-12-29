// 提供 AI 布局坐标变更的单一边界越界检查、零重叠验证与锁定契约执行逻辑。
import Foundation

/// 为 LayoutSolver 扩展面向 AI 桌面布局提交的单一边界坐标校验与原子更新辅助能力。
extension LayoutSolver {
    /// 按锁定权限与至少保留一张活跃组件底线筛选允许安全收纳进历史抽屉的组件标识列表。
    public static func resolveSafeArchiveIds(
        requestedIds: [String],
        activeWidgets: [WidgetInstance],
        allowMovingLocked: Bool
    ) -> [String] {
        let maxArchivable = max(0, activeWidgets.count - CoreConstants.layoutMinActiveWidgetsRetained)
        guard maxArchivable > 0, !requestedIds.isEmpty else {
            return []
        }
        let activeById = Dictionary(uniqueKeysWithValues: activeWidgets.map { ($0.id, $0) })
        var seen: Set<String> = []
        var selected: [String] = []
        for id in requestedIds {
            guard selected.count < maxArchivable, seen.insert(id).inserted else {
                continue
            }
            guard let widget = activeById[id] else {
                continue
            }
            if widget.locked && !allowMovingLocked {
                continue
            }
            selected.append(id)
        }
        return selected
    }

    /// 原子筛选安全收纳冗余组件并校验剩余活跃组件的网格边界、零重叠与锁定契约。
    public static func applyValidatedLayout(
        placements: [String: GridRect],
        archiveWidgetIds: [String],
        to activeWidgets: [WidgetInstance],
        grid: GridConfig,
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> (updated: [WidgetInstance], changed: [WidgetInstance], archived: [WidgetInstance]) {
        let safeArchiveIds = resolveSafeArchiveIds(
            requestedIds: archiveWidgetIds,
            activeWidgets: activeWidgets,
            allowMovingLocked: allowMovingLocked
        )
        let archiveIdSet = Set(safeArchiveIds)
        let remainingActive = activeWidgets.filter { !archiveIdSet.contains($0.id) }
        let remainingPlacements = archiveIdSet.isEmpty
            ? placements
            : placements.filter { !archiveIdSet.contains($0.key) }
        let placementResult = try applyValidatedPlacements(
            placements: remainingPlacements,
            to: remainingActive,
            grid: grid,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: updatedAtMs
        )
        let activeById = Dictionary(uniqueKeysWithValues: activeWidgets.map { ($0.id, $0) })
        let archived = safeArchiveIds.compactMap { id -> WidgetInstance? in
            guard var widget = activeById[id] else {
                return nil
            }
            widget.status = .archived
            widget.locked = false
            widget.updatedAt = updatedAtMs
            widget.version += 1
            return widget
        }
        return (placementResult.updated, placementResult.changed, archived)
    }

    /// 在唯一边界校验全部目标坐标合法且最终活跃组件零重叠，同时严守未授权锁定锚点保护规则。
    public static func applyValidatedPlacements(
        placements: [String: GridRect],
        to activeWidgets: [WidgetInstance],
        grid: GridConfig,
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> (updated: [WidgetInstance], changed: [WidgetInstance]) {
        for rect in placements.values {
            guard isRectWithinBounds(rect, grid: grid) else {
                throw SmartDesktopError.invalidParams("AI layout rect exceeds canvas grid boundaries")
            }
        }
        var updated: [WidgetInstance] = []
        var changed: [WidgetInstance] = []
        for widget in activeWidgets {
            let next = resolveUpdatedWidget(
                widget,
                placements: placements,
                allowMovingLocked: allowMovingLocked,
                updatedAtMs: updatedAtMs
            )
            updated.append(next)
            if next != widget {
                changed.append(next)
            }
        }
        try validateZeroOverlapAndBounds(widgets: updated, grid: grid)
        return (updated, changed)
    }

    /// 按锁定权限规则应用 AI 目标坐标，且凡由 AI 放置的组件统一置为未锁定状态。
    private static func resolveUpdatedWidget(
        _ widget: WidgetInstance,
        placements: [String: GridRect],
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) -> WidgetInstance {
        if widget.locked && !allowMovingLocked {
            return widget
        }
        guard let targetRect = placements[widget.id] else {
            return widget
        }
        let shouldUnlock = widget.locked
        guard targetRect != widget.grid || shouldUnlock else {
            return widget
        }
        var updated = widget
        updated.grid = targetRect
        updated.sizeHint = inferredSizeHint(for: targetRect)
        updated.locked = false
        updated.updatedAt = updatedAtMs
        updated.version += 1
        return updated
    }

    /// 校验全部最终活跃组件均位于网格边界内且彼此网格单元零重叠。
    private static func validateZeroOverlapAndBounds(
        widgets: [WidgetInstance],
        grid: GridConfig
    ) throws {
        var occupied = Array(
            repeating: Array(repeating: false, count: max(1, grid.rows)),
            count: max(1, grid.columns)
        )
        for widget in widgets {
            let rect = widget.grid
            guard isRectWithinBounds(rect, grid: grid) else {
                throw SmartDesktopError.invalidParams("Active widget '\(widget.id)' exceeds grid bounds")
            }
            for col in rect.x ..< (rect.x + rect.w) {
                for row in rect.y ..< (rect.y + rect.h) {
                    if occupied[col][row] {
                        throw SmartDesktopError.invalidParams("AI layout contains overlapping placements")
                    }
                    occupied[col][row] = true
                }
            }
        }
    }

    /// 判断目标网格矩形是否满足正尺寸且完整落在画布有效列行边界内。
    private static func isRectWithinBounds(_ rect: GridRect, grid: GridConfig) -> Bool {
        rect.x >= 0 && rect.y >= 0 && rect.w >= 1 && rect.h >= 1
            && rect.x + rect.w <= grid.columns && rect.y + rect.h <= grid.rows
    }
}

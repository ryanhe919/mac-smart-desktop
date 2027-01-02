// 扩展 DesktopStateService 支持 AI 生成组件首选网格局部重排落位、原地微调与规划状态同步。
import Foundation

/// 为 DesktopStateService 扩展生成式组件的创建落位、局部重排、原地微调与规划状态更新能力。
extension DesktopStateService {
    /// 更新权威状态快照中记录的规划器执行阶段负载并返回最新状态。
    @discardableResult
    public func updatePlannerStatus(_ status: PlannerStatusPayload) -> PlannerStatusPayload {
        snapshot.plannerStatus = status
        snapshot.generatedAt = clock.nowTimestampMs()
        return status
    }

    /// 将权威状态快照中的规划器状态重置为空闲以防后续快照复活已关闭的错误或评分横幅。
    @discardableResult
    public func clearPlannerStatus() -> PlannerStatusPayload {
        updatePlannerStatus(
            PlannerStatusPayload(
                state: .idle,
                requestId: nil,
                targetWidgetId: nil,
                message: nil,
                errorCode: nil
            )
        )
    }

    /// 新建生成组件时绕开锁定锚点落位并写库，微调已有组件时保持原坐标与锁态并递增版本。
    public func upsertGeneratedWidget(_ widget: WidgetInstance, isNew: Bool) throws -> StateSnapshot {
        try upsertGeneratedWidget(widget, isNew: isNew, preferredGrid: nil)
    }

    /// 按可选首选网格坐标落位新建生成组件，微调已有组件时保持原坐标与锁态并递增版本。
    public func upsertGeneratedWidget(
        _ widget: WidgetInstance,
        isNew: Bool,
        preferredGrid: GridRect?
    ) throws -> StateSnapshot {
        if isNew {
            return try insertNewGeneratedWidget(widget, preferredGrid: preferredGrid)
        }
        return try updateExistingGeneratedWidget(widget)
    }

    /// 按锚点安全局部重排策略提交目标坐标变更，自动轻推碰撞未锁定邻居并保留全部锁定标记。
    @discardableResult
    public func applyPlacementWithLocalReflow(
        placements: [String: GridRect],
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> StateSnapshot {
        let result = try layoutSolver.resolvePlacementWithLocalReflow(
            targetPlacements: placements,
            activeWidgets: snapshot.widgets,
            grid: snapshot.grid,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: updatedAtMs
        )
        if !result.changed.isEmpty {
            try widgetRepository.upsertBatch(result.changed)
        }
        snapshot.widgets = result.updated
        snapshot.generatedAt = max(snapshot.generatedAt, updatedAtMs)
        return snapshot
    }

    /// 原子恢复检查点中的全部活跃与历史抽屉组件并清除检查点之后新建的组件。
    @discardableResult
    public func restoreCheckpoint(_ checkpoint: DesktopCheckpoint, updatedAtMs: Int64) throws -> StateSnapshot {
        let allWidgets = checkpoint.activeWidgets + checkpoint.archivedWidgets
        try widgetRepository.replaceAll(with: allWidgets)
        snapshot.widgets = checkpoint.activeWidgets
        snapshot.archivedWidgets = checkpoint.archivedWidgets
        snapshot.generatedAt = max(snapshot.generatedAt, updatedAtMs)
        return snapshot
    }

    /// 为新建生成组件优先按首选网格局部重排无驱逐落位，冲突或无首选时回退绕锁空位求解。
    private func insertNewGeneratedWidget(
        _ widget: WidgetInstance,
        preferredGrid: GridRect?
    ) throws -> StateSnapshot {
        let timestampMs = clock.nowTimestampMs()
        if let preferredGrid,
           let placed = try tryInsertWithPreferredGrid(widget, preferredGrid: preferredGrid, timestampMs: timestampMs) {
            return placed
        }
        let dims = LayoutSolver.resolvedDimensions(for: widget, preferredGrid: preferredGrid, in: snapshot.grid)
        let resolution = try layoutSolver.findPlacement(
            w: dims.w,
            h: dims.h,
            grid: snapshot.grid,
            existingActive: snapshot.widgets,
            preferredRect: preferredGrid
        )
        let evicted = buildEvictedActiveWidgets(ids: resolution.evictedWidgetIds, timestampMs: timestampMs)
        var placed = makePlacedNewWidget(widget, rect: resolution.rect, timestampMs: timestampMs)
        placed.sizeHint = LayoutSolver.inferredSizeHint(for: resolution.rect)
        try widgetRepository.upsertBatch(evicted + [placed])
        applyInsertionToSnapshot(placed: placed, evicted: evicted, timestampMs: timestampMs)
        return snapshot
    }

    /// 当首选网格合法且不撞锁定锚点时直接借助局部重排落位并轻推未锁定邻居，实现零驱逐插入。
    private func tryInsertWithPreferredGrid(
        _ widget: WidgetInstance,
        preferredGrid: GridRect,
        timestampMs: Int64
    ) throws -> StateSnapshot? {
        let seed = makePlacedNewWidget(widget, rect: preferredGrid, timestampMs: timestampMs)
        let combined = snapshot.widgets + [seed]
        guard let reflow = try? layoutSolver.resolvePlacementWithLocalReflow(
            targetPlacements: [seed.id: preferredGrid],
            activeWidgets: combined,
            grid: snapshot.grid,
            allowMovingLocked: false,
            updatedAtMs: timestampMs
        ) else {
            return nil
        }
        let changed = collectChangedWidgets(before: snapshot.widgets, after: reflow.updated)
        try widgetRepository.upsertBatch(changed)
        snapshot.widgets = reflow.updated
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 构造新建组件落位后的标准活跃实例副本。
    private func makePlacedNewWidget(
        _ widget: WidgetInstance,
        rect: GridRect,
        timestampMs: Int64
    ) -> WidgetInstance {
        var placed = widget
        placed.grid = rect
        placed.sizeHint = LayoutSolver.inferredSizeHint(for: rect)
        placed.status = .active
        placed.locked = false
        if placed.appearance == nil {
            placed.appearance = preferences.defaultWidgetAppearance
        }
        placed.updatedAt = timestampMs
        placed.lastInteractedAt = timestampMs
        placed.version = max(CoreConstants.generatedWidgetInitialVersion, widget.version)
        return placed
    }

    /// 原地更新指定已有组件的内容与能力声明，严格保持原网格坐标与锁定状态不变。
    private func updateExistingGeneratedWidget(_ widget: WidgetInstance) throws -> StateSnapshot {
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widget.id }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widget.id)' not found")
        }
        let existing = snapshot.widgets[index]
        let timestampMs = clock.nowTimestampMs()
        let updated = WidgetInstance(
            id: existing.id,
            title: widget.title,
            source: existing.source,
            status: existing.status,
            locked: existing.locked,
            sizeHint: existing.sizeHint,
            grid: existing.grid,
            priorityScore: existing.priorityScore,
            userPrompt: widget.userPrompt ?? existing.userPrompt,
            pluginId: widget.pluginId ?? existing.pluginId,
            capabilities: widget.capabilities,
            state: existing.state,
            appearance: widget.appearance ?? existing.appearance,
            version: existing.version + 1,
            createdAt: existing.createdAt,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: widget.payload
        )
        try widgetRepository.upsert(updated)
        snapshot.widgets[index] = updated
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 构造被腾挪进入历史抽屉的未锁定组件更新副本列表。
    private func buildEvictedActiveWidgets(ids: [String], timestampMs: Int64) -> [WidgetInstance] {
        let idSet = Set(ids)
        return snapshot.widgets.compactMap { item in
            guard idSet.contains(item.id) else {
                return nil
            }
            var archived = item
            archived.status = .archived
            archived.locked = false
            archived.updatedAt = timestampMs
            archived.version += 1
            return archived
        }
    }

    /// 将新建落位与腾挪归档结果同步提交至内存桌面状态快照。
    private func applyInsertionToSnapshot(
        placed: WidgetInstance,
        evicted: [WidgetInstance],
        timestampMs: Int64
    ) {
        let evictedIds = Set(evicted.map(\.id))
        snapshot.widgets.removeAll { evictedIds.contains($0.id) }
        snapshot.widgets.append(placed)
        for item in evicted {
            snapshot.archivedWidgets.insert(item, at: 0)
        }
        snapshot.generatedAt = timestampMs
    }
}

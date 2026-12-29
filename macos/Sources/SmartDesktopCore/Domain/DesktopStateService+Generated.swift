// 扩展 DesktopStateService 支持 AI 生成组件绕锁落位、原地微调与规划状态同步。
import Foundation

/// 为 DesktopStateService 扩展生成式组件的创建落位、原地微调与规划状态更新能力。
extension DesktopStateService {
    /// 更新权威状态快照中记录的规划器执行阶段负载并返回最新状态。
    @discardableResult
    public func updatePlannerStatus(_ status: PlannerStatusPayload) -> PlannerStatusPayload {
        snapshot.plannerStatus = status
        snapshot.generatedAt = clock.nowTimestampMs()
        return status
    }

    /// 新建生成组件时绕开锁定锚点落位并写库，微调已有组件时保持原坐标与锁态并递增版本。
    public func upsertGeneratedWidget(_ widget: WidgetInstance, isNew: Bool) throws -> StateSnapshot {
        if isNew {
            return try insertNewGeneratedWidget(widget)
        }
        return try updateExistingGeneratedWidget(widget)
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

    /// 为新建生成组件求解绕开全部锁定锚点的网格空位并原子落盘 SQLite。
    private func insertNewGeneratedWidget(_ widget: WidgetInstance) throws -> StateSnapshot {
        let resolution = try layoutSolver.findPlacement(
            forSize: widget.sizeHint,
            grid: snapshot.grid,
            existingActive: snapshot.widgets
        )
        let timestampMs = clock.nowTimestampMs()
        let evicted = buildEvictedActiveWidgets(ids: resolution.evictedWidgetIds, timestampMs: timestampMs)
        var placed = widget
        placed.grid = resolution.rect
        placed.status = .active
        placed.locked = false
        placed.updatedAt = timestampMs
        placed.lastInteractedAt = timestampMs
        placed.version = max(CoreConstants.generatedWidgetInitialVersion, widget.version)
        try widgetRepository.upsertBatch(evicted + [placed])
        applyInsertionToSnapshot(placed: placed, evicted: evicted, timestampMs: timestampMs)
        return snapshot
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
            capabilities: widget.capabilities,
            state: existing.state,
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

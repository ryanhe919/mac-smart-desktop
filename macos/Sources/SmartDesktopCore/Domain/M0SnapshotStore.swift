// 维护桌面壳联调与验证使用的内存权威状态快照存储。
import Foundation

/// 管理桌面状态快照并支持锁定、位置调整、状态回写、归档恢复、删除与时间刷新。
@MainActor
public final class M0SnapshotStore: SnapshotStoring {
    private var snapshot: StateSnapshot
    private let nowProvider: @Sendable () -> Date
    private let timeZoneProvider: @Sendable () -> TimeZone

    /// 使用初始主题、窗口模式、可注入时钟与可选工作区目录初始化内存状态存储。
    public init(
        initialTheme: ThemeState = .defaultDark,
        initialWindowMode: WindowMode = .desktop,
        nowProvider: @escaping @Sendable () -> Date = Date.init,
        timeZoneProvider: @escaping @Sendable () -> TimeZone = { .current },
        workspaceRoot: URL? = nil
    ) {
        self.nowProvider = nowProvider
        self.timeZoneProvider = timeZoneProvider
        let nowDate = nowProvider()
        let timeZone = timeZoneProvider()
        snapshot = Self.makeInitialSnapshot(
            theme: initialTheme,
            windowMode: initialWindowMode,
            nowDate: nowDate,
            timeZone: timeZone,
            workspaceRoot: workspaceRoot
        )
    }

    /// 返回当前用户默认的本地项目根目录地址。
    public static func defaultWorkspaceRoot() -> URL {
        ProjectDiscovery.defaultWorkspaceRoot()
    }

    /// 扫描指定工作区目录生成初始项目列表，目录为空或不存在时回退至种子项目。
    public static func discoverInitialProjects(
        in workspaceRoot: URL?,
        fallbackTimestampMs: Int64 = 0
    ) -> [ProjectSignalItem] {
        ProjectDiscovery.discoverInitialProjects(in: workspaceRoot, fallbackTimestampMs: fallbackTimestampMs)
    }

    /// 返回当前内存持有的完整桌面状态快照。
    public func currentSnapshot() -> StateSnapshot {
        snapshot
    }

    /// 按唯一标识查找当前桌面活跃组件实例。
    public func widget(id: String) -> WidgetInstance? {
        snapshot.widgets.first { $0.id == id }
    }

    /// 按唯一标识查询活跃组件声明的能力白名单，组件不存在时抛出领域错误。
    public func capabilities(for widgetId: String) throws -> WidgetCapabilities {
        guard let widget = widget(id: widgetId) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        return widget.capabilities
    }

    /// 切换指定活跃小组件的锁定锚点状态并返回更新后的实例。
    public func setLocked(widgetId: String, locked: Bool) throws -> WidgetInstance {
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        let timestampMs = Self.timestampMs(from: nowProvider())
        snapshot.widgets[index].locked = locked
        snapshot.widgets[index].updatedAt = timestampMs
        snapshot.widgets[index].lastInteractedAt = timestampMs
        snapshot.widgets[index].version += 1
        snapshot.generatedAt = timestampMs
        return snapshot.widgets[index]
    }

    /// 更新指定活跃小组件的网格坐标与锁定状态并返回更新后的实例。
    public func updatePlacement(widgetId: String, grid: GridRect, locked: Bool) throws -> WidgetInstance {
        guard grid.x + grid.w <= snapshot.grid.columns,
              grid.y + grid.h <= snapshot.grid.rows else {
            throw SmartDesktopError.invalidParams("Grid placement exceeds canvas grid boundaries")
        }
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        let timestampMs = Self.timestampMs(from: nowProvider())
        snapshot.widgets[index].grid = grid
        snapshot.widgets[index].locked = locked
        snapshot.widgets[index].updatedAt = timestampMs
        snapshot.widgets[index].lastInteractedAt = timestampMs
        snapshot.widgets[index].version += 1
        snapshot.generatedAt = timestampMs
        return snapshot.widgets[index]
    }

    /// 校验存储权限后持久化指定活跃小组件的私有状态并返回更新时间戳结果。
    public func updateState(widgetId: String, state: JSONObject) throws -> WidgetUpdateStateResult {
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        guard snapshot.widgets[index].capabilities.storage else {
            throw SmartDesktopError.capabilityDenied("Widget '\(widgetId)' does not declare storage capability")
        }
        let timestampMs = Self.timestampMs(from: nowProvider())
        snapshot.widgets[index].state = state
        snapshot.widgets[index].updatedAt = timestampMs
        snapshot.widgets[index].lastInteractedAt = timestampMs
        snapshot.widgets[index].version += 1
        snapshot.generatedAt = timestampMs
        return WidgetUpdateStateResult(widgetId: widgetId, updatedAt: timestampMs)
    }

    /// 将指定活跃小组件收纳至历史抽屉并返回最新全量状态快照。
    public func archiveWidget(widgetId: String) throws -> StateSnapshot {
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        let timestampMs = Self.timestampMs(from: nowProvider())
        var widget = snapshot.widgets.remove(at: index)
        widget.status = .archived
        widget.locked = false
        widget.updatedAt = timestampMs
        widget.lastInteractedAt = timestampMs
        widget.version += 1
        snapshot.archivedWidgets.insert(widget, at: 0)
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 从历史抽屉恢复指定小组件至桌面活跃列表并返回最新全量状态快照。
    public func restoreWidget(widgetId: String, locked: Bool) throws -> StateSnapshot {
        guard let index = snapshot.archivedWidgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Archived widget '\(widgetId)' not found")
        }
        let timestampMs = Self.timestampMs(from: nowProvider())
        var widget = snapshot.archivedWidgets.remove(at: index)
        widget.status = .active
        widget.locked = locked
        widget.updatedAt = timestampMs
        widget.lastInteractedAt = timestampMs
        widget.version += 1
        snapshot.widgets.append(widget)
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 从活跃列表或历史抽屉永久删除指定小组件并返回最新全量状态快照。
    public func deleteWidget(widgetId: String) throws -> StateSnapshot {
        let timestampMs = Self.timestampMs(from: nowProvider())
        if let activeIndex = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) {
            snapshot.widgets.remove(at: activeIndex)
            snapshot.generatedAt = timestampMs
            return snapshot
        }
        if let archivedIndex = snapshot.archivedWidgets.firstIndex(where: { $0.id == widgetId }) {
            snapshot.archivedWidgets.remove(at: archivedIndex)
            snapshot.generatedAt = timestampMs
            return snapshot
        }
        throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
    }

    /// 新建生成组件时绕开锁定锚点落位，微调已有组件时保持原坐标与锁态并递增版本。
    public func upsertGeneratedWidget(_ widget: WidgetInstance, isNew: Bool) throws -> StateSnapshot {
        let timestampMs = Self.timestampMs(from: nowProvider())
        if isNew {
            return try insertNewGeneratedWidget(widget, timestampMs: timestampMs)
        }
        return try updateExistingGeneratedWidget(widget, timestampMs: timestampMs)
    }

    /// 原子校验并应用 AI 布局坐标变更与冗余组件收纳，保护未授权锁定锚点。
    @discardableResult
    public func applyAILayout(
        placements: [String: GridRect],
        archiveWidgetIds: [String],
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> StateSnapshot {
        let result = try LayoutSolver.applyValidatedLayout(
            placements: placements,
            archiveWidgetIds: archiveWidgetIds,
            to: snapshot.widgets,
            grid: snapshot.grid,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: updatedAtMs
        )
        snapshot.widgets = result.updated
        for item in result.archived.reversed() {
            snapshot.archivedWidgets.insert(item, at: 0)
        }
        snapshot.generatedAt = max(snapshot.generatedAt, updatedAtMs)
        return snapshot
    }

    /// 原子恢复检查点中的全部活跃与历史抽屉组件并更新内存快照。
    public func restoreCheckpoint(_ checkpoint: DesktopCheckpoint, updatedAtMs: Int64) throws -> StateSnapshot {
        snapshot.widgets = checkpoint.activeWidgets
        snapshot.archivedWidgets = checkpoint.archivedWidgets
        snapshot.generatedAt = max(snapshot.generatedAt, updatedAtMs)
        return snapshot
    }

    /// 为新建生成组件求解绕开锁定锚点的合法空位并写入内存快照。
    private func insertNewGeneratedWidget(_ widget: WidgetInstance, timestampMs: Int64) throws -> StateSnapshot {
        let resolution = try LayoutSolver().findPlacement(
            forSize: widget.sizeHint,
            grid: snapshot.grid,
            existingActive: snapshot.widgets
        )
        let evictedIds = Set(resolution.evictedWidgetIds)
        let evicted = snapshot.widgets.filter { evictedIds.contains($0.id) }.map { item -> WidgetInstance in
            var archived = item
            archived.status = .archived
            archived.locked = false
            archived.updatedAt = timestampMs
            archived.version += 1
            return archived
        }
        var placed = widget
        placed.grid = resolution.rect
        placed.status = .active
        placed.locked = false
        placed.updatedAt = timestampMs
        placed.lastInteractedAt = timestampMs
        placed.version = max(CoreConstants.generatedWidgetInitialVersion, widget.version)
        snapshot.widgets.removeAll { evictedIds.contains($0.id) }
        snapshot.widgets.append(placed)
        for item in evicted {
            snapshot.archivedWidgets.insert(item, at: 0)
        }
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 原地更新既有活跃组件内容与能力声明，严格保持原坐标与锁定状态不变。
    private func updateExistingGeneratedWidget(_ widget: WidgetInstance, timestampMs: Int64) throws -> StateSnapshot {
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widget.id }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widget.id)' not found")
        }
        let existing = snapshot.widgets[index]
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
        snapshot.widgets[index] = updated
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 更新快照中的主题与无障碍状态并返回生效的主题模型。
    @discardableResult
    public func updateTheme(_ theme: ThemeState) -> ThemeState {
        snapshot.theme = theme
        snapshot.generatedAt = Self.timestampMs(from: nowProvider())
        return theme
    }

    /// 更新快照中的窗口双态模式并返回生效的窗口模式。
    @discardableResult
    public func updateWindowMode(_ mode: WindowMode) -> WindowMode {
        snapshot.windowMode = mode
        snapshot.generatedAt = Self.timestampMs(from: nowProvider())
        return mode
    }

    /// 更新快照中的规划器执行进度状态并返回生效状态负载。
    @discardableResult
    public func updatePlannerStatus(_ status: PlannerStatusPayload) -> PlannerStatusPayload {
        snapshot.plannerStatus = status
        snapshot.generatedAt = Self.timestampMs(from: nowProvider())
        return status
    }

    /// 使用当前时钟重新生成并写入系统时间信号负载。
    @discardableResult
    public func refreshSystemTime() -> SystemTimeData {
        let systemTime = Self.makeSystemTimeData(nowDate: nowProvider(), timeZone: timeZoneProvider())
        snapshot.signals.systemTime = systemTime
        snapshot.generatedAt = systemTime.now
        return systemTime
    }
}

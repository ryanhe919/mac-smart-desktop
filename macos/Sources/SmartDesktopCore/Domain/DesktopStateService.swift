// 作为原生侧权威状态协调服务整合 SQLite 持久化、锚点排版求解器与组件生命周期管理。
import Foundation
import OSLog

/// 维护并持久化桌面组件、本地感知信号、规则上下文简报与用户偏好配置。
@MainActor
public final class DesktopStateService: SnapshotStoring {
    public let database: SQLiteDatabase
    public let widgetRepository: WidgetRepository
    public let projectRepository: ProjectRepository
    public let activityRepository: ActivityRepository
    public let preferencesRepository: PreferencesRepository
    public let userMemoryRepository: UserMemoryRepository
    public let layoutSolver: LayoutSolver
    public let briefBuilder: RuleContextBriefBuilder
    public let workContextTracker: WorkContextTracker

    let clock: any ClockProtocol
    let timeZoneProvider: @Sendable () -> TimeZone
    let logger = AppLogger.logger(for: .core)
    var snapshot: StateSnapshot
    var preferences: UserPreferences
    var userMemories: [UserMemoryItem] = []
    var activeITermPaths: Set<String> = []
    var linkedUrlsByProjectId: [String: [String]] = [:]
    var lastActivityPruneAtMs: Int64 = 0

    /// 从指定 SQLite 数据库加载或首次种入五个默认组件并初始化权威桌面状态服务。
    public init(
        database: SQLiteDatabase,
        initialTheme: ThemeState = .defaultDark,
        initialWindowMode: WindowMode = .desktop,
        clock: any ClockProtocol = SystemClock(),
        timeZoneProvider: @escaping @Sendable () -> TimeZone = { .current },
        defaultWorkspaceRoot: String? = nil,
        layoutSolver: LayoutSolver = LayoutSolver(),
        briefBuilder: RuleContextBriefBuilder = RuleContextBriefBuilder()
    ) throws {
        self.database = database
        widgetRepository = WidgetRepository(database: database)
        projectRepository = ProjectRepository(database: database)
        activityRepository = ActivityRepository(database: database)
        preferencesRepository = PreferencesRepository(database: database)
        userMemoryRepository = UserMemoryRepository(database: database)
        self.layoutSolver = layoutSolver
        self.briefBuilder = briefBuilder
        workContextTracker = WorkContextTracker()
        self.clock = clock
        self.timeZoneProvider = timeZoneProvider

        let nowDate = clock.now()
        let timestampMs = SystemClock.timestampMs(from: nowDate)
        let loadedPreferences = try preferencesRepository.load(defaultWorkspaceRoot: defaultWorkspaceRoot)
        try preferencesRepository.save(loadedPreferences, updatedAt: timestampMs)
        preferences = loadedPreferences
        userMemories = try userMemoryRepository.fetchAll()
        let initialSnapshot = try Self.bootstrapSnapshot(
            widgetRepository: widgetRepository,
            projectRepository: projectRepository,
            activityRepository: activityRepository,
            briefBuilder: briefBuilder,
            theme: initialTheme,
            windowMode: initialWindowMode,
            nowDate: nowDate,
            timeZone: timeZoneProvider(),
            timestampMs: timestampMs
        )
        snapshot = initialSnapshot
        linkedUrlsByProjectId = Dictionary(
            uniqueKeysWithValues: initialSnapshot.signals.projectsRecent.items
                .filter { !$0.linkedUrls.isEmpty }
                .map { ($0.id, Array($0.linkedUrls.prefix(CoreConstants.maxProjectLinkedUrls))) }
        )
        lastActivityPruneAtMs = timestampMs
        _ = pruneExpiredActivities()
    }

    /// 返回当前权威持有的完整桌面状态快照。
    public func currentSnapshot() -> StateSnapshot {
        snapshot
    }

    /// 返回当前已加载并落盘的强类型用户偏好配置。
    public func currentPreferences() -> UserPreferences {
        preferences
    }

    /// 持久化更新用户偏好配置并返回最新生效的配置值。
    @discardableResult
    public func updatePreferences(_ updated: UserPreferences) throws -> UserPreferences {
        let timestampMs = clock.nowTimestampMs()
        try preferencesRepository.save(updated, updatedAt: timestampMs)
        preferences = updated
        return updated
    }

    /// 按唯一标识查找当前桌面活跃组件实例。
    public func widget(id: String) -> WidgetInstance? {
        snapshot.widgets.first { $0.id == id }
    }

    /// 按唯一标识查询活跃组件声明的能力白名单。
    public func capabilities(for widgetId: String) throws -> WidgetCapabilities {
        guard let target = widget(id: widgetId) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        return target.capabilities
    }

    /// 切换指定活跃小组件的锁定锚点状态并立即持久化至 SQLite。
    public func setLocked(widgetId: String, locked: Bool) throws -> WidgetInstance {
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        let timestampMs = clock.nowTimestampMs()
        var updated = snapshot.widgets[index]
        updated.locked = locked
        updated.updatedAt = timestampMs
        updated.lastInteractedAt = timestampMs
        updated.version += 1
        try widgetRepository.upsert(updated)
        snapshot.widgets[index] = updated
        snapshot.generatedAt = timestampMs
        return updated
    }

    /// 借助锚点安全局部重排更新目标组件网格坐标与锁定状态，原子保存被轻推邻居并返回最新实例。
    public func updatePlacement(widgetId: String, grid: GridRect, locked: Bool) throws -> WidgetInstance {
        guard snapshot.widgets.contains(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        let timestampMs = clock.nowTimestampMs()
        let reflow = try layoutSolver.resolvePlacementWithLocalReflow(
            targetPlacements: [widgetId: grid],
            activeWidgets: snapshot.widgets,
            grid: snapshot.grid,
            allowMovingLocked: true,
            updatedAtMs: timestampMs,
            minDimension: 1
        )
        var updatedWidgets = reflow.updated
        guard let targetIndex = updatedWidgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        let original = snapshot.widgets.first { $0.id == widgetId }
        var target = updatedWidgets[targetIndex]
        if target.locked != locked || target.grid == original?.grid {
            target.locked = locked
            target.sizeHint = LayoutSolver.inferredSizeHint(for: target.grid)
            target.updatedAt = timestampMs
            target.lastInteractedAt = timestampMs
            if target.version == original?.version {
                target.version += 1
            }
            updatedWidgets[targetIndex] = target
        }
        let persistedChanges = collectChangedWidgets(before: snapshot.widgets, after: updatedWidgets)
        if !persistedChanges.isEmpty {
            try widgetRepository.upsertBatch(persistedChanges)
        }
        snapshot.widgets = updatedWidgets
        snapshot.generatedAt = timestampMs
        return target
    }

    /// 校验存储权限后更新指定小组件私有 JSON 状态并立即写库。
    public func updateState(widgetId: String, state: JSONObject) throws -> WidgetUpdateStateResult {
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        guard snapshot.widgets[index].capabilities.storage else {
            throw SmartDesktopError.capabilityDenied("Widget '\(widgetId)' does not declare storage capability")
        }
        let timestampMs = clock.nowTimestampMs()
        var updated = snapshot.widgets[index]
        updated.state = state
        updated.updatedAt = timestampMs
        updated.lastInteractedAt = timestampMs
        updated.version += 1
        try widgetRepository.upsert(updated)
        snapshot.widgets[index] = updated
        snapshot.generatedAt = timestampMs
        return WidgetUpdateStateResult(widgetId: widgetId, updatedAt: timestampMs)
    }

    /// 将指定活跃小组件收纳至历史抽屉并同步落盘 SQLite。
    public func archiveWidget(widgetId: String) throws -> StateSnapshot {
        guard let index = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        let timestampMs = clock.nowTimestampMs()
        var archived = snapshot.widgets[index]
        archived.status = .archived
        archived.locked = false
        archived.updatedAt = timestampMs
        archived.lastInteractedAt = timestampMs
        archived.version += 1
        try widgetRepository.upsert(archived)
        snapshot.widgets.remove(at: index)
        snapshot.archivedWidgets.insert(archived, at: 0)
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 借助锚点排版器寻找绕开锁定组件的合法空位并从抽屉恢复目标小组件。
    public func restoreWidget(widgetId: String, locked: Bool) throws -> StateSnapshot {
        guard let index = snapshot.archivedWidgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Archived widget '\(widgetId)' not found")
        }
        let candidate = snapshot.archivedWidgets[index]
        let resolution = try layoutSolver.findPlacement(
            w: candidate.grid.w,
            h: candidate.grid.h,
            grid: snapshot.grid,
            existingActive: snapshot.widgets,
            preferredRect: candidate.grid
        )
        let timestampMs = clock.nowTimestampMs()
        let evicted = buildEvictedWidgets(ids: resolution.evictedWidgetIds, timestampMs: timestampMs)
        var restored = candidate
        restored.grid = resolution.rect
        restored.status = .active
        restored.locked = locked
        restored.updatedAt = timestampMs
        restored.lastInteractedAt = timestampMs
        restored.version += 1
        try widgetRepository.upsertBatch(evicted + [restored])
        applyRestoreMutation(restored: restored, archivedIndex: index, evicted: evicted, timestampMs: timestampMs)
        return snapshot
    }

    /// 从活跃列表或历史抽屉永久删除指定小组件并移除 SQLite 记录。
    public func deleteWidget(widgetId: String) throws -> StateSnapshot {
        let timestampMs = clock.nowTimestampMs()
        if let activeIndex = snapshot.widgets.firstIndex(where: { $0.id == widgetId }) {
            try widgetRepository.delete(id: widgetId)
            snapshot.widgets.remove(at: activeIndex)
            snapshot.generatedAt = timestampMs
            return snapshot
        }
        if let archivedIndex = snapshot.archivedWidgets.firstIndex(where: { $0.id == widgetId }) {
            try widgetRepository.delete(id: widgetId)
            snapshot.archivedWidgets.remove(at: archivedIndex)
            snapshot.generatedAt = timestampMs
            return snapshot
        }
        throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
    }

    /// 使用锚点感知排版器重排全部未锁定活跃组件并将变更落盘 SQLite。
    @discardableResult
    public func applyAutoLayout(newlyRequestedIds: Set<String> = []) throws -> StateSnapshot {
        let previouslyActiveIds = Set(snapshot.widgets.map(\.id))
        let plan = layoutSolver.solve(
            grid: snapshot.grid,
            widgets: snapshot.widgets + snapshot.archivedWidgets,
            newlyRequestedIds: newlyRequestedIds,
            previouslyActiveIds: previouslyActiveIds
        )
        let timestampMs = clock.nowTimestampMs()
        try widgetRepository.upsertBatch(plan.activeWidgets + plan.archivedWidgets)
        snapshot.widgets = plan.activeWidgets
        snapshot.archivedWidgets = plan.archivedWidgets
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 构造被腾挪进入历史抽屉的未锁定组件更新副本列表。
    private func buildEvictedWidgets(ids: [String], timestampMs: Int64) -> [WidgetInstance] {
        let idSet = Set(ids)
        return snapshot.widgets.compactMap { widget in
            guard idSet.contains(widget.id) else {
                return nil
            }
            var archived = widget
            archived.status = .archived
            archived.locked = false
            archived.updatedAt = timestampMs
            archived.version += 1
            return archived
        }
    }

    /// 将恢复与腾挪结果同步提交至内存桌面快照。
    private func applyRestoreMutation(
        restored: WidgetInstance,
        archivedIndex: Int,
        evicted: [WidgetInstance],
        timestampMs: Int64
    ) {
        let evictedIds = Set(evicted.map(\.id))
        snapshot.archivedWidgets.remove(at: archivedIndex)
        snapshot.widgets.removeAll { evictedIds.contains($0.id) }
        snapshot.widgets.append(restored)
        for item in evicted {
            snapshot.archivedWidgets.insert(item, at: 0)
        }
        snapshot.generatedAt = timestampMs
    }

    /// 比较变更前后活跃组件列表并提取所有发生坐标、锁态或版本差异的待落盘实例。
    func collectChangedWidgets(before: [WidgetInstance], after: [WidgetInstance]) -> [WidgetInstance] {
        let beforeById = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
        return after.filter { beforeById[$0.id] != $0 }
    }
}

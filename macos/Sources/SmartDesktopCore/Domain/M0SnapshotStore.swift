// 维护桌面壳联调与验证使用的内存权威状态快照存储。
import Foundation

/// 管理桌面状态快照并支持锁定、位置调整、状态回写、归档恢复、删除与时间刷新。
@MainActor
public final class M0SnapshotStore: SnapshotStoring {
    var snapshot: StateSnapshot
    let nowProvider: @Sendable () -> Date
    private let timeZoneProvider: @Sendable () -> TimeZone
    var defaultWidgetAppearance: WidgetAppearance?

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

    /// 借助锚点安全局部重排更新目标活跃小组件坐标与锁定状态并同步轻推碰撞未锁定邻居。
    public func updatePlacement(widgetId: String, grid: GridRect, locked: Bool) throws -> WidgetInstance {
        guard snapshot.widgets.contains(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(widgetId)' not found")
        }
        let timestampMs = Self.timestampMs(from: nowProvider())
        let reflow = try LayoutSolver().resolvePlacementWithLocalReflow(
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
        snapshot.widgets = updatedWidgets
        snapshot.generatedAt = timestampMs
        return target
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

    /// 借助锚点排版器寻找绕开锁定与活跃组件的合法空位并从历史抽屉恢复目标小组件。
    public func restoreWidget(widgetId: String, locked: Bool) throws -> StateSnapshot {
        guard let index = snapshot.archivedWidgets.firstIndex(where: { $0.id == widgetId }) else {
            throw SmartDesktopError.widgetNotFound("Archived widget '\(widgetId)' not found")
        }
        let candidate = snapshot.archivedWidgets[index]
        let resolution = try LayoutSolver().findPlacement(
            w: candidate.grid.w,
            h: candidate.grid.h,
            grid: snapshot.grid,
            existingActive: snapshot.widgets,
            preferredRect: candidate.grid
        )
        let timestampMs = Self.timestampMs(from: nowProvider())
        let evictedIds = Set(resolution.evictedWidgetIds)
        let evicted = snapshot.widgets.filter { evictedIds.contains($0.id) }.map { item -> WidgetInstance in
            var archived = item
            archived.status = .archived
            archived.locked = false
            archived.updatedAt = timestampMs
            archived.version += 1
            return archived
        }
        var restored = snapshot.archivedWidgets.remove(at: index)
        restored.grid = resolution.rect
        restored.status = .active
        restored.locked = locked
        restored.updatedAt = timestampMs
        restored.lastInteractedAt = timestampMs
        restored.version += 1
        snapshot.widgets.removeAll { evictedIds.contains($0.id) }
        snapshot.widgets.append(restored)
        for item in evicted {
            snapshot.archivedWidgets.insert(item, at: 0)
        }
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
        try upsertGeneratedWidget(widget, isNew: isNew, preferredGrid: nil)
    }

    /// 按可选首选网格坐标落位新建生成组件，微调已有组件时保持原坐标与锁态并递增版本。
    public func upsertGeneratedWidget(
        _ widget: WidgetInstance,
        isNew: Bool,
        preferredGrid: GridRect?
    ) throws -> StateSnapshot {
        let timestampMs = Self.timestampMs(from: nowProvider())
        if isNew {
            return try insertNewGeneratedWidget(widget, preferredGrid: preferredGrid, timestampMs: timestampMs)
        }
        return try updateExistingGeneratedWidget(widget, timestampMs: timestampMs)
    }

    /// 按锚点安全局部重排策略提交目标坐标变更，自动轻推碰撞未锁定邻居并保留全部锁定标记。
    @discardableResult
    public func applyPlacementWithLocalReflow(
        placements: [String: GridRect],
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> StateSnapshot {
        let result = try LayoutSolver().resolvePlacementWithLocalReflow(
            targetPlacements: placements,
            activeWidgets: snapshot.widgets,
            grid: snapshot.grid,
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: updatedAtMs
        )
        snapshot.widgets = result.updated
        snapshot.generatedAt = max(snapshot.generatedAt, updatedAtMs)
        return snapshot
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

    /// 为新建生成组件优先按首选网格局部重排无驱逐落位，否则求解绕开锁定锚点的合法空位。
    private func insertNewGeneratedWidget(
        _ widget: WidgetInstance,
        preferredGrid: GridRect?,
        timestampMs: Int64
    ) throws -> StateSnapshot {
        let solver = LayoutSolver()
        if let preferredGrid {
            let seed = makePlacedWidget(widget, rect: preferredGrid, timestampMs: timestampMs)
            if let reflow = try? solver.resolvePlacementWithLocalReflow(
                targetPlacements: [seed.id: preferredGrid],
                activeWidgets: snapshot.widgets + [seed],
                grid: snapshot.grid,
                allowMovingLocked: false,
                updatedAtMs: timestampMs
            ) {
                snapshot.widgets = reflow.updated
                snapshot.generatedAt = timestampMs
                return snapshot
            }
        }
        let dims = LayoutSolver.resolvedDimensions(for: widget, preferredGrid: preferredGrid, in: snapshot.grid)
        let resolution = try solver.findPlacement(
            w: dims.w,
            h: dims.h,
            grid: snapshot.grid,
            existingActive: snapshot.widgets,
            preferredRect: preferredGrid
        )
        let evictedIds = Set(resolution.evictedWidgetIds)
        let evicted = buildArchivedEvictions(ids: evictedIds, timestampMs: timestampMs)
        let placed = makePlacedWidget(widget, rect: resolution.rect, timestampMs: timestampMs)
        snapshot.widgets.removeAll { evictedIds.contains($0.id) }
        snapshot.widgets.append(placed)
        for item in evicted {
            snapshot.archivedWidgets.insert(item, at: 0)
        }
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 构造落位至指定矩形的新建生成组件活跃副本。
    private func makePlacedWidget(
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
            placed.appearance = defaultWidgetAppearance
        }
        placed.updatedAt = timestampMs
        placed.lastInteractedAt = timestampMs
        placed.version = max(CoreConstants.generatedWidgetInitialVersion, widget.version)
        return placed
    }

    /// 将指定待腾挪组件标识集合转换为已归档历史抽屉组件副本列表。
    private func buildArchivedEvictions(ids: Set<String>, timestampMs: Int64) -> [WidgetInstance] {
        snapshot.widgets.filter { ids.contains($0.id) }.map { item in
            var archived = item
            archived.status = .archived
            archived.locked = false
            archived.updatedAt = timestampMs
            archived.version += 1
            return archived
        }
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

    /// 同步最新 Rust 插件摘要列表与工具链探测状态至内存快照。
    @discardableResult
    public func updatePluginState(
        plugins: [RustPluginSummary],
        rustToolchain: RustToolchainStatus
    ) -> PluginStateChangedPayload {
        snapshot.plugins = plugins
        snapshot.rustToolchain = rustToolchain
        let validTopics = Set(plugins.flatMap(\.topics))
        snapshot.pluginSignals = snapshot.pluginSignals.filter { validTopics.contains($0.key) }
        snapshot.generatedAt = Self.timestampMs(from: nowProvider())
        return PluginStateChangedPayload(plugins: plugins, rustToolchain: rustToolchain)
    }

    /// 缓存单条插件实时信号帧并刷新归属插件摘要的最近信号时间戳。
    @discardableResult
    public func updatePluginSignal(_ signal: PluginSignalData) -> PluginSignalData {
        snapshot.pluginSignals[signal.topic] = signal
        if let pluginId = PluginSignalTopicValidator.extractPluginId(from: signal.topic),
           let index = snapshot.plugins.firstIndex(where: { $0.id == pluginId }) {
            snapshot.plugins[index].lastSignalAt = signal.ts
        }
        snapshot.generatedAt = max(snapshot.generatedAt, signal.ts)
        return signal
    }

    /// 清理被移除插件关联的内存信号缓存、插件条目与绑定组件并返回权威快照。
    public func removePluginData(pluginId: String, removeBoundWidgets: Bool) throws -> StateSnapshot {
        snapshot.plugins.removeAll { $0.id == pluginId }
        let topicPrefix = "\(CoreConstants.pluginSignalTopicPrefix)\(pluginId)."
        snapshot.pluginSignals = snapshot.pluginSignals.filter { !$0.key.hasPrefix(topicPrefix) }
        if removeBoundWidgets {
            snapshot.widgets.removeAll { $0.pluginId == pluginId }
            snapshot.archivedWidgets.removeAll { $0.pluginId == pluginId }
        }
        snapshot.generatedAt = Self.timestampMs(from: nowProvider())
        return snapshot
    }
}

// 扩展 DesktopStateService 原子提交 AutoPlanner 排版决策与外部生成的上下文简报。
import Foundation
import OSLog

/// 为 DesktopStateService 扩展自动规划原子落库、上下文简报落库与活跃信号主题提取能力。
public extension DesktopStateService {
    /// 原子提交 AutoPlanner 求解结果至 SQLite，严格保证全部锁定组件零修改并持久化变动项。
    @discardableResult
    func applyAutoPlan(_ outcome: AutoPlanOutcome) throws -> StateSnapshot {
        let previousById = Dictionary(
            uniqueKeysWithValues: (snapshot.widgets + snapshot.archivedWidgets).map { ($0.id, $0) }
        )
        let timestampMs = outcome.decidedAtMs
        let finalizedActive = outcome.plan.activeWidgets.map { widget -> WidgetInstance in
            finalizePlannedWidget(widget, previous: previousById[widget.id], timestampMs: timestampMs)
        }
        let finalizedArchived = outcome.plan.archivedWidgets.map { widget -> WidgetInstance in
            finalizePlannedWidget(widget, previous: previousById[widget.id], timestampMs: timestampMs)
        }
        let changed = (finalizedActive + finalizedArchived).filter { current in
            previousById[current.id] != current
        }
        if !changed.isEmpty {
            try widgetRepository.upsertBatch(changed)
        }
        snapshot.widgets = finalizedActive
        snapshot.archivedWidgets = finalizedArchived
        snapshot.generatedAt = timestampMs
        return snapshot
    }

    /// 原子校验并持久化 AI 布局坐标变更与冗余组件收纳至 SQLite，保护未授权锁定锚点。
    @discardableResult
    func applyAILayout(
        placements: [String: GridRect],
        archiveWidgetIds: [String] = [],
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
        let persistedChanges = result.archived + result.changed
        if !persistedChanges.isEmpty {
            try widgetRepository.upsertBatch(persistedChanges)
        }
        snapshot.widgets = result.updated
        for item in result.archived.reversed() {
            snapshot.archivedWidgets.insert(item, at: 0)
        }
        snapshot.generatedAt = max(snapshot.generatedAt, updatedAtMs)
        return snapshot
    }

    /// 持久化并推送 AI 或规则引擎生成的最新上下文简报至 context_snapshots 表并滚动裁剪旧快照。
    @discardableResult
    func updateContextBrief(
        _ brief: ContextBriefData,
        modelUsed: String? = nil
    ) -> ContextBriefData {
        snapshot.signals.contextBrief = brief
        snapshot.generatedAt = max(snapshot.generatedAt, brief.generatedAt)
        let resolvedModel = modelUsed ?? Self.defaultModelId(for: brief.sourceMode)
        do {
            try activityRepository.saveContextSnapshot(brief, modelUsed: resolvedModel)
            _ = try activityRepository.pruneContextSnapshots(keepLatest: CoreConstants.contextSnapshotKeepLatestCount)
        } catch {
            logger.error("Failed persisting updated context brief: \(error.localizedDescription, privacy: .public)")
        }
        return brief
    }

    /// 按新鲜度与紧迫度窗口提取当前真实活跃信号主题集合供 AutoPlanner 计算组件加权。
    func activeSignalTopics() -> Set<SignalTopic> {
        let nowMs = clock.nowTimestampMs()
        let fresh = RuleContextBriefBuilder.filterFreshSignals(
            projects: snapshot.signals.projectsRecent.items,
            ports: snapshot.signals.portsListening.items,
            inbox: snapshot.signals.inboxRecent.items,
            chromeTabs: snapshot.signals.chromeRecent.items,
            nowMs: nowMs
        )
        var active: Set<SignalTopic> = [.systemTime]
        if !fresh.projects.isEmpty {
            active.insert(.projectsRecent)
        }
        if !fresh.ports.isEmpty {
            active.insert(.portsListening)
        }
        if !fresh.inbox.isEmpty {
            active.insert(.inboxRecent)
        }
        if !fresh.chromeTabs.isEmpty {
            active.insert(.chromeRecent)
        }
        if !snapshot.signals.contextBrief.workstreams.isEmpty {
            active.insert(.contextBrief)
        }
        return active
    }

    /// 对比旧状态并按需递增非锁定变更项的版本与更新时间，已锁定组件原样透传零改动。
    private func finalizePlannedWidget(
        _ planned: WidgetInstance,
        previous: WidgetInstance?,
        timestampMs: Int64
    ) -> WidgetInstance {
        if planned.locked, let previous {
            return previous
        }
        guard let previous else {
            return planned
        }
        let geometryOrStatusChanged = previous.grid != planned.grid || previous.status != planned.status
        guard geometryOrStatusChanged || previous.priorityScore != planned.priorityScore else {
            return previous
        }
        var updated = planned
        updated.updatedAt = timestampMs
        if geometryOrStatusChanged {
            updated.version = previous.version + 1
        }
        return updated
    }

    /// 根据上下文简报来源模式映射缺省的落库模型标识字符串。
    private static func defaultModelId(for sourceMode: ContextSourceMode) -> String {
        switch sourceMode {
        case .rule:
            CoreConstants.contextBriefRuleModelId
        case .localLLM:
            CoreConstants.contextBriefLocalModelId
        case .cloudLLM:
            CoreConstants.contextBriefCloudModelId
        }
    }
}

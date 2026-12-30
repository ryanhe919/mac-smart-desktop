// 实现桌面项目与组件综合热度评分、低打扰触发节律状态机与全自动绕锁排版规划器。
import Foundation

/// 标识触发全自动桌面排版规划的四类业务事件原因。
public enum AutoPlanTrigger: String, Codable, Sendable, Equatable {
    case startup
    case wakeAfterLongSleep = "wake_after_long_sleep"
    case topProjectChanged = "top_project_changed"
    case manual
}

/// 封装单次全自动桌面规划求解后的排版方案、统计指标与可读决策摘要。
public struct AutoPlanOutcome: Sendable, Equatable {
    public let trigger: AutoPlanTrigger
    public let plan: LayoutPlan
    public let activeCount: Int
    public let archivedCount: Int
    public let lockedCount: Int
    public let overflowCount: Int
    public let didChangeLayout: Bool
    public let summary: String
    public let decidedAtMs: Int64

    /// 使用触发原因、求解方案、变更标记、摘要与决策时间戳初始化自动规划输出。
    public init(
        trigger: AutoPlanTrigger,
        plan: LayoutPlan,
        activeCount: Int,
        archivedCount: Int,
        lockedCount: Int,
        overflowCount: Int,
        didChangeLayout: Bool,
        summary: String,
        decidedAtMs: Int64
    ) {
        self.trigger = trigger
        self.plan = plan
        self.activeCount = activeCount
        self.archivedCount = archivedCount
        self.lockedCount = lockedCount
        self.overflowCount = overflowCount
        self.didChangeLayout = didChangeLayout
        self.summary = summary
        self.decidedAtMs = decidedAtMs
    }
}

/// 纯领域全自动上下文规划调度器，负责热度评分、低打扰触发评估与锁定保护重排。
public final class AutoPlanner: @unchecked Sendable {
    private let layoutSolver: LayoutSolver
    private let diagnosticsRecorder: DiagnosticsRecorder?
    private let lock = NSLock()

    private var lastAutoPlanAtMs: Int64?
    private var committedTopProjectId: String?
    private var pendingTopProjectId: String?
    private var pendingTopSinceMs: Int64?

    /// 使用锚点感知排版求解器与可选诊断记录器初始化全自动规划调度器。
    public init(
        layoutSolver: LayoutSolver = LayoutSolver(),
        diagnosticsRecorder: DiagnosticsRecorder? = nil
    ) {
        self.layoutSolver = layoutSolver
        self.diagnosticsRecorder = diagnosticsRecorder
    }

    /// 结合时间指数衰减、带衰减未提交与待推送变更、活跃端口、终端、链接与近期交互计算归一化项目热度。
    public static func computeProjectHeat(
        lastActiveAt: Int64,
        nowMs: Int64,
        dirtyCount: Int,
        hasActivePort: Bool,
        hasITermSession: Bool,
        recentInteractionCount: Int,
        aheadCount: Int = 0,
        hasLinkedUrls: Bool = false
    ) -> Double {
        let ageHours = max(0.0, Double(max(0, nowMs - lastActiveAt)) / CoreConstants.millisecondsPerHour)
        let decay = pow(0.5, ageHours / CoreConstants.autoPlanProjectHalfLifeHours)
        let changeDecay = pow(0.5, ageHours / CoreConstants.autoPlanDirtyHalfLifeHours)
        var score = decay * CoreConstants.autoPlanHeatDecayWeight
        if dirtyCount > 0 {
            let dirtyBonus = CoreConstants.autoPlanHeatDirtyBaseBonus
                + Double(dirtyCount) * CoreConstants.autoPlanHeatDirtyStepBonus
            score += min(CoreConstants.autoPlanHeatDirtyMaxBonus, dirtyBonus) * changeDecay
        }
        if aheadCount > 0 {
            let aheadBonus = CoreConstants.autoPlanHeatAheadBaseBonus
                + Double(aheadCount) * CoreConstants.autoPlanHeatAheadStepBonus
            score += min(CoreConstants.autoPlanHeatAheadMaxBonus, aheadBonus) * changeDecay
        }
        if hasActivePort {
            score += CoreConstants.autoPlanHeatActivePortBonus
        }
        if hasITermSession {
            score += CoreConstants.autoPlanHeatITermBonus
        }
        if hasLinkedUrls {
            score += CoreConstants.autoPlanHeatLinkedUrlsBonus
        }
        if recentInteractionCount > 0 {
            let interactionBonus = Double(recentInteractionCount) * CoreConstants.autoPlanHeatInteractionStepBonus
            score += min(CoreConstants.autoPlanHeatInteractionMaxBonus, interactionBonus)
        }
        return clampScore(score)
    }

    /// 返回当前时刻距离自动重排冷却期结束的剩余毫秒数，冷却已满或无历史记录时返回零。
    public func remainingCooldownMs(nowMs: Int64) -> Int64 {
        lock.withLock {
            guard let lastPlan = lastAutoPlanAtMs else {
                return 0
            }
            return max(0, CoreConstants.autoPlanCooldownMs - max(0, nowMs - lastPlan))
        }
    }

    /// 结合点击交互时效指数衰减与订阅信号活跃度计算未锁定组件综合优先级。
    public static func computeWidgetPriority(
        widget: WidgetInstance,
        nowMs: Int64,
        hasActiveSignals: Bool
    ) -> Double {
        let ageHours = max(0.0, Double(max(0, nowMs - widget.lastInteractedAt)) / CoreConstants.millisecondsPerHour)
        let recencyDecay = pow(0.5, ageHours / CoreConstants.autoPlanWidgetHalfLifeHours)
        let clampedBase = clampScore(widget.priorityScore)
        var score = clampedBase * CoreConstants.autoPlanWidgetBaseWeight
            + recencyDecay * CoreConstants.autoPlanWidgetRecencyWeight
        if hasActiveSignals {
            score += CoreConstants.autoPlanWidgetActiveSignalBonus
        }
        return clampScore(score)
    }

    /// 按低打扰节律状态机评估当前触发原因是否满足立即执行桌面自动重排的条件。
    public func evaluateTrigger(
        reason: AutoPlanTrigger,
        nowMs: Int64,
        topProjectId: String? = nil,
        sleepDurationMs: Int64 = 0
    ) -> Bool {
        lock.withLock {
            switch reason {
            case .startup, .manual:
                commitImmediateTrigger(nowMs: nowMs, topProjectId: topProjectId)
                return true
            case .wakeAfterLongSleep:
                guard sleepDurationMs >= CoreConstants.longSleepThresholdMs else {
                    return false
                }
                commitImmediateTrigger(nowMs: nowMs, topProjectId: topProjectId)
                return true
            case .topProjectChanged:
                return evaluateTopProjectSwitch(nowMs: nowMs, topProjectId: topProjectId)
            }
        }
    }

    /// 重算全部未锁定活跃组件优先级并调用锚点感知求解器生成绝对保锁的自动排版方案。
    public func planDesktop(
        grid: GridConfig,
        widgets: [WidgetInstance],
        nowMs: Int64,
        activeSignalTopics: Set<SignalTopic>,
        trigger: AutoPlanTrigger
    ) -> AutoPlanOutcome {
        let previouslyActiveIds = Set(widgets.filter { $0.status == .active }.map(\.id))
        let scoredWidgets = widgets.map { widget -> WidgetInstance in
            guard widget.status == .active, !widget.locked else {
                return widget
            }
            let hasActive = widget.capabilities.subscriptions.contains { activeSignalTopics.contains($0) }
            var updated = widget
            updated.priorityScore = Self.computeWidgetPriority(
                widget: widget,
                nowMs: nowMs,
                hasActiveSignals: hasActive
            )
            return updated
        }
        let plan = layoutSolver.solve(
            grid: grid,
            widgets: scoredWidgets,
            newlyRequestedIds: [],
            previouslyActiveIds: previouslyActiveIds
        )
        return buildOutcome(
            trigger: trigger,
            originalWidgets: widgets,
            plan: plan,
            nowMs: nowMs
        )
    }

    /// 记录立即触发事件的最新执行时间与当前主活跃项目基线。
    private func commitImmediateTrigger(nowMs: Int64, topProjectId: String?) {
        lastAutoPlanAtMs = nowMs
        if let topProjectId, !topProjectId.isEmpty {
            committedTopProjectId = topProjectId
        }
        pendingTopProjectId = nil
        pendingTopSinceMs = nil
    }

    /// 评估新主项目是否持续稳定满五分钟且距上次自动规划已满三十分钟冷却窗。
    private func evaluateTopProjectSwitch(nowMs: Int64, topProjectId: String?) -> Bool {
        guard let candidate = topProjectId, !candidate.isEmpty else {
            return false
        }
        if candidate == committedTopProjectId {
            pendingTopProjectId = nil
            pendingTopSinceMs = nil
            return false
        }
        if pendingTopProjectId != candidate {
            pendingTopProjectId = candidate
            pendingTopSinceMs = nowMs
            return false
        }
        guard let sinceMs = pendingTopSinceMs,
              nowMs - sinceMs >= CoreConstants.topProjectStabilityMs else {
            return false
        }
        if let lastPlan = lastAutoPlanAtMs, nowMs - lastPlan < CoreConstants.autoPlanCooldownMs {
            return false
        }
        committedTopProjectId = candidate
        pendingTopProjectId = nil
        pendingTopSinceMs = nil
        lastAutoPlanAtMs = nowMs
        return true
    }

    /// 汇总规划前后布局变化、构建可读摘要并写入可选开发者诊断记录器。
    private func buildOutcome(
        trigger: AutoPlanTrigger,
        originalWidgets: [WidgetInstance],
        plan: LayoutPlan,
        nowMs: Int64
    ) -> AutoPlanOutcome {
        let lockedCount = plan.activeWidgets.filter(\.locked).count
        let didChange = Self.hasLayoutChanged(before: originalWidgets, plan: plan)
        let summary = "触发 \(trigger.rawValue)：活跃 \(plan.activeWidgets.count)（锁定 \(lockedCount)），"
            + "归档 \(plan.archivedWidgets.count)（溢出 \(plan.overflowCount)）"
        diagnosticsRecorder?.recordLayoutDecision(
            trigger: trigger.rawValue,
            activeCount: plan.activeWidgets.count,
            archivedCount: plan.archivedWidgets.count,
            lockedCount: lockedCount,
            summary: summary,
            timestampMs: nowMs
        )
        return AutoPlanOutcome(
            trigger: trigger,
            plan: plan,
            activeCount: plan.activeWidgets.count,
            archivedCount: plan.archivedWidgets.count,
            lockedCount: lockedCount,
            overflowCount: plan.overflowCount,
            didChangeLayout: didChange,
            summary: summary,
            decidedAtMs: nowMs
        )
    }

    /// 比较规划前后活跃与归档组件的归属及网格矩形是否发生实际布局变化。
    private static func hasLayoutChanged(before: [WidgetInstance], plan: LayoutPlan) -> Bool {
        let beforeActive = Dictionary(
            uniqueKeysWithValues: before.filter { $0.status == .active }.map { ($0.id, $0.grid) }
        )
        let afterActive = Dictionary(
            uniqueKeysWithValues: plan.activeWidgets.map { ($0.id, $0.grid) }
        )
        return beforeActive != afterActive
    }

    /// 将原始综合评分钳制在零到一的标准闭区间内。
    private static func clampScore(_ value: Double) -> Double {
        min(CoreConstants.autoPlanMaxScore, max(CoreConstants.autoPlanMinScore, value))
    }
}

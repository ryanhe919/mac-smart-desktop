// 扩展 AgentToolExecutor 实现归档、恢复、永久删除与锁定切换四个生命周期原子工具。
import Foundation
import SmartDesktopCore

/// 为 AgentToolExecutor 扩展生命周期管理与空间排布两类写操作工具分发逻辑。
extension AgentToolExecutor {
    /// 匹配并执行生命周期或空间排布类原子工具，未命中时返回 nil 交由设计工具分发。
    func executeLifecycleOrLayoutToolIfMatched(
        call: AgentPlannedToolCall,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput? {
        switch call.arguments {
        case let .archiveWidgets(widgetIds):
            await executeArchiveWidgets(call: call, widgetIds: widgetIds, context: &context)
        case let .restoreWidgets(widgetIds, locked):
            await executeRestoreWidgets(call: call, widgetIds: widgetIds, locked: locked, context: &context)
        case let .deleteWidgets(widgetIds):
            await executeDeleteWidgets(call: call, widgetIds: widgetIds, context: &context)
        case let .setWidgetLock(widgetIds, locked):
            await executeSetWidgetLock(call: call, widgetIds: widgetIds, locked: locked, context: &context)
        case let .moveResizeWidgets(placements):
            await executeMoveResizeWidgets(call: call, placements: placements, context: &context)
        case let .arrangeDesktopLayout(instruction, includeLocked):
            await executeArrangeDesktopLayout(
                call: call,
                instruction: instruction,
                includeLocked: includeLocked,
                context: &context
            )
        default:
            nil
        }
    }

    /// 工具 5：经锁定守卫拦截后将未锁定或已二次确认的活跃组件安全收起至历史抽屉。
    private func executeArchiveWidgets(
        call: AgentPlannedToolCall,
        widgetIds: [String],
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        let activeById = Dictionary(uniqueKeysWithValues: snapshot.widgets.map { ($0.id, $0) })
        let found = widgetIds.compactMap { activeById[$0] }
        guard !found.isEmpty else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "未在活跃桌面中找到目标组件"
            )
        }
        let decision = context.lockedGuard.evaluate(operation: .archive, targets: found)
        let relockedSnapshot = await restoreBypassedLocksIfNeeded(
            skippedIds: decision.skippedLockedIds,
            context: context
        )
        var latestSnapshot = relockedSnapshot
        if !decision.allowedIds.isEmpty {
            await ensureCheckpointSaved(context: &context)
            do {
                latestSnapshot = try await archiveWidgetsOnMain(ids: decision.allowedIds)
            } catch {
                return makeFailedOutput(
                    call: call,
                    errorKind: LLMConstants.agentErrorKindStoreFailed,
                    summary: "归档组件失败：\(error.localizedDescription)"
                )
            }
        }
        return buildLockedGuardedLifecycleOutput(
            call: call,
            verb: "收起",
            decision: decision,
            mutatedSnapshot: latestSnapshot
        )
    }

    /// 工具 6：从历史抽屉恢复指定组件至桌面活跃区并自动避锁落位。
    private func executeRestoreWidgets(
        call: AgentPlannedToolCall,
        widgetIds: [String],
        locked: Bool,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        let archivedIds = Set(snapshot.archivedWidgets.map(\.id))
        let foundIds = widgetIds.filter { archivedIds.contains($0) }
        guard !foundIds.isEmpty else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "未在历史抽屉中找到指定组件"
            )
        }
        await ensureCheckpointSaved(context: &context)
        return await commitRestoreWidgets(call: call, ids: foundIds, locked: locked)
    }

    /// 在主线程提交组件恢复操作并将空间不足或存储异常转换为标准化失败结果。
    private func commitRestoreWidgets(
        call: AgentPlannedToolCall,
        ids: [String],
        locked: Bool
    ) async -> AgentToolExecutionOutput {
        do {
            let updated = try await restoreWidgetsOnMain(ids: ids, locked: locked)
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .completed,
                    summary: "已从历史抽屉恢复 \(ids.count) 个组件",
                    affectedWidgetIds: ids
                ),
                observationForModel: "[\(call.callId) restore_widgets OK] restored=\(ids.joined(separator: ","))",
                mutatedSnapshot: updated
            )
        } catch let domainError as SmartDesktopError {
            let kind = domainError.code == .layoutNoSpace
                ? LLMConstants.agentErrorKindPlacementConflict
                : LLMConstants.agentErrorKindStoreFailed
            return makeFailedOutput(call: call, errorKind: kind, summary: domainError.userMessage)
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "恢复组件失败：\(error.localizedDescription)"
            )
        }
    }

    /// 工具 7：经锁定守卫拦截后永久删除未锁定或已二次确认的目标组件。
    private func executeDeleteWidgets(
        call: AgentPlannedToolCall,
        widgetIds: [String],
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        let allWidgets = snapshot.widgets + snapshot.archivedWidgets
        let allById = Dictionary(uniqueKeysWithValues: allWidgets.map { ($0.id, $0) })
        let found = widgetIds.compactMap { allById[$0] }
        guard !found.isEmpty else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "未找到待永久删除的目标组件"
            )
        }
        let decision = context.lockedGuard.evaluate(operation: .delete, targets: found)
        var latestSnapshot = await restoreBypassedLocksIfNeeded(
            skippedIds: decision.skippedLockedIds,
            context: context
        )
        if !decision.allowedIds.isEmpty {
            await ensureCheckpointSaved(context: &context)
            do {
                latestSnapshot = try await deleteWidgetsOnMain(ids: decision.allowedIds)
            } catch {
                return makeFailedOutput(
                    call: call,
                    errorKind: LLMConstants.agentErrorKindStoreFailed,
                    summary: "删除组件失败：\(error.localizedDescription)"
                )
            }
        }
        return buildLockedGuardedLifecycleOutput(
            call: call,
            verb: "永久删除",
            decision: decision,
            mutatedSnapshot: latestSnapshot
        )
    }

    /// 工具 8：显式锁定或解锁活跃桌面上的指定组件并记录可撤销检查点。
    private func executeSetWidgetLock(
        call: AgentPlannedToolCall,
        widgetIds: [String],
        locked: Bool,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        let activeById = Dictionary(uniqueKeysWithValues: snapshot.widgets.map { ($0.id, $0) })
        let foundIds = widgetIds.filter { activeById[$0] != nil }
        guard !foundIds.isEmpty else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "未在活跃桌面中找到待切换锁态的组件"
            )
        }
        await ensureCheckpointSaved(context: &context)
        do {
            let updated = try await setLockedOnMain(ids: foundIds, locked: locked)
            let verb = locked ? "锁定" : "解锁"
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .completed,
                    summary: "已\(verb) \(foundIds.count) 个组件",
                    affectedWidgetIds: foundIds
                ),
                observationForModel: "[\(call.callId) set_widget_lock OK] locked=\(locked) "
                    + "ids=\(foundIds.joined(separator: ","))",
                mutatedSnapshot: updated
            )
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "更新锁定状态失败：\(error.localizedDescription)"
            )
        }
    }

    /// 根据锁定守卫分流结果组装归档或删除工具的统一输出与挂起确认态。
    private func buildLockedGuardedLifecycleOutput(
        call: AgentPlannedToolCall,
        verb: String,
        decision: LockedGuardDecision,
        mutatedSnapshot: StateSnapshot?
    ) -> AgentToolExecutionOutput {
        guard let confirmation = decision.confirmation else {
            let summary = makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: "已\(verb) \(decision.allowedIds.count) 个组件",
                affectedWidgetIds: decision.allowedIds
            )
            let affectedText = decision.allowedIds.joined(separator: ",")
            let obs = "[\(call.callId) \(call.tool.rawValue) OK] affected=[\(affectedText)]"
            return AgentToolExecutionOutput(
                summary: summary,
                observationForModel: obs,
                mutatedSnapshot: mutatedSnapshot
            )
        }
        let pending = PendingLockedAction(confirmation: confirmation, createdAtMs: clock.nowTimestampMs())
        let summaryText = decision.allowedIds.isEmpty
            ? "已跳过 \(decision.skippedLockedIds.count) 个已锁定组件（需二次确认）"
            : "已\(verb) \(decision.allowedIds.count) 个未锁定组件，并跳过 \(decision.skippedLockedIds.count) 个已锁定组件待确认"
        let obs = "[\(call.callId) \(call.tool.rawValue) SKIPPED_LOCKED] "
            + "done=[\(decision.allowedIds.joined(separator: ","))] "
            + "skipped=[\(decision.skippedLockedIds.joined(separator: ","))] prompt=\"\(confirmation.promptText)\""
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .skippedLocked,
                summary: summaryText,
                affectedWidgetIds: decision.allowedIds
            ),
            observationForModel: obs,
            mutatedSnapshot: mutatedSnapshot,
            pendingLockedAction: pending
        )
    }

    /// 在主线程依次将指定组件归档至历史抽屉并返回最新权威快照。
    @MainActor
    private func archiveWidgetsOnMain(ids: [String]) throws -> StateSnapshot {
        var latest = store.currentSnapshot()
        for widgetId in ids {
            latest = try store.archiveWidget(widgetId: widgetId)
        }
        return latest
    }

    /// 在主线程依次从历史抽屉恢复指定组件并返回最新权威快照。
    @MainActor
    private func restoreWidgetsOnMain(ids: [String], locked: Bool) throws -> StateSnapshot {
        var latest = store.currentSnapshot()
        for widgetId in ids {
            latest = try store.restoreWidget(widgetId: widgetId, locked: locked)
        }
        return latest
    }

    /// 在主线程依次永久删除指定组件并返回最新权威快照。
    @MainActor
    private func deleteWidgetsOnMain(ids: [String]) throws -> StateSnapshot {
        var latest = store.currentSnapshot()
        for widgetId in ids {
            latest = try store.deleteWidget(widgetId: widgetId)
        }
        return latest
    }

    /// 在主线程批量更新活跃组件锁定锚点状态并返回最新权威快照。
    @MainActor
    private func setLockedOnMain(ids: [String], locked: Bool) throws -> StateSnapshot {
        for widgetId in ids {
            _ = try store.setLocked(widgetId: widgetId, locked: locked)
        }
        return store.currentSnapshot()
    }
}

// 扩展 AgentToolExecutor 实现委派专职服务基于既有源码原地增量修改与重编 Rust 插件的原子工具。
import Foundation
import SmartDesktopCore

/// 封装 edit_rust_plugin_widget 执行前对可选目标网格完成锁定守卫与边界校验后的解析结果。
private struct PluginEditGridPlan {
    let effectiveGrid: GridRect?
    let allowMovingLocked: Bool
    let lockedConfirmation: AssistantLockedConfirmation?
    let skippedGrid: GridRect?
    let boundsFailureReason: String?
}

/// 为 AgentToolExecutor 扩展第十七号原地增量修改并重编 Rust 插件小组件的委派式原子工具。
extension AgentToolExecutor {
    /// 工具 17：校验插件绑定关系与可选目标网格锁定守卫，保存检查点后委派原地增量重编 Rust 插件。
    func executeEditRustPluginWidget(
        call: AgentPlannedToolCall,
        widgetId: String,
        prompt: String,
        targetGrid: GridRect?,
        context: inout AgentTurnExecutionContext,
        onProgress: (@Sendable (String) async -> Void)?
    ) async throws -> AgentToolExecutionOutput {
        guard let rustService = rustPluginGenerationService else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindGenerationFailed,
                summary: "Rust 插件编译服务未启用，无法增量修改原生采集插件小组件"
            )
        }
        let snapshot = await loadSnapshot()
        guard let existing = snapshot.widgets.first(where: { $0.id == widgetId }) else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "未在活跃桌面中找到待修改组件 \(widgetId)"
            )
        }
        guard let pluginId = existing.pluginId, !pluginId.isEmpty else {
            return makeFailedOutput(
                call: call,
                errorKind: BridgeErrorCode.invalidParams.rawValue.lowercased(),
                summary: "组件「\(existing.title)」未绑定 Rust 插件，请改用 beautify_or_edit_widget 或 style_widget",
                affectedWidgetIds: [existing.id]
            )
        }
        let gridPlan = await resolvePluginEditGridPlan(
            existing: existing,
            targetGrid: targetGrid,
            grid: snapshot.grid,
            context: context
        )
        return try await runEditRustPluginAndBuildOutput(
            call: call,
            service: rustService,
            existing: existing,
            prompt: prompt,
            gridPlan: gridPlan,
            context: &context,
            onProgress: onProgress
        )
    }

    /// 评估增量编辑附带的可选目标网格是否触发锁定二次确认或越界约束。
    private func resolvePluginEditGridPlan(
        existing: WidgetInstance,
        targetGrid: GridRect?,
        grid: GridConfig,
        context: AgentTurnExecutionContext
    ) async -> PluginEditGridPlan {
        guard let targetGrid, targetGrid != existing.grid else {
            return PluginEditGridPlan(
                effectiveGrid: nil,
                allowMovingLocked: false,
                lockedConfirmation: nil,
                skippedGrid: nil,
                boundsFailureReason: nil
            )
        }
        let decision = context.lockedGuard.evaluate(operation: .moveResize, targets: [existing])
        if let confirmation = decision.confirmation {
            _ = await restoreBypassedLocksIfNeeded(skippedIds: decision.skippedLockedIds, context: context)
            return PluginEditGridPlan(
                effectiveGrid: nil,
                allowMovingLocked: false,
                lockedConfirmation: confirmation,
                skippedGrid: targetGrid,
                boundsFailureReason: nil
            )
        }
        let placement = AgentGridPlacement(widgetId: existing.id, rect: targetGrid)
        if let boundsError = validatePlacementBounds([placement], grid: grid) {
            return PluginEditGridPlan(
                effectiveGrid: nil,
                allowMovingLocked: false,
                lockedConfirmation: nil,
                skippedGrid: nil,
                boundsFailureReason: boundsError
            )
        }
        let allowLocked = context.lockedGuard.isConfirmed(widgetId: existing.id, for: .moveResize)
        return PluginEditGridPlan(
            effectiveGrid: targetGrid,
            allowMovingLocked: allowLocked,
            lockedConfirmation: nil,
            skippedGrid: nil,
            boundsFailureReason: nil
        )
    }

    /// 执行增量修改重编、在落盘前延迟写入检查点并依据最终落位与锁定守卫状态构造标准化工具输出。
    private func runEditRustPluginAndBuildOutput(
        call: AgentPlannedToolCall,
        service: RustPluginGenerationService,
        existing: WidgetInstance,
        prompt: String,
        gridPlan: PluginEditGridPlan,
        context: inout AgentTurnExecutionContext,
        onProgress: (@Sendable (String) async -> Void)?
    ) async throws -> AgentToolExecutionOutput {
        let deferred = makeDeferredCheckpointAction(for: context)
        defer {
            if deferred.claim.didSave {
                context.hasSavedCheckpoint = true
            }
        }
        do {
            let result = try await service.editExisting(
                widgetId: existing.id,
                prompt: prompt,
                requestId: context.turnId,
                targetGrid: gridPlan.effectiveGrid,
                allowMovingLocked: gridPlan.allowMovingLocked,
                deadlineMs: context.turnDeadlineMs,
                onStatus: nil,
                onProgress: onProgress,
                onBeforePersist: deferred.onBeforePersist
            )
            return makeRustPluginEditOutput(call: call, existing: existing, result: result, gridPlan: gridPlan)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as SmartDesktopError {
            return makeFailedOutput(
                call: call,
                errorKind: error.code.rawValue.lowercased(),
                summary: error.userMessage,
                affectedWidgetIds: [existing.id]
            )
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindGenerationFailed,
                summary: "增量修改 Rust 插件小组件失败：\(error.localizedDescription)",
                affectedWidgetIds: [existing.id]
            )
        }
    }

    /// 构造 Rust 插件原地增量重编成功或内容已更新但尺寸因锁跳过时的标准工具结果。
    private func makeRustPluginEditOutput(
        call: AgentPlannedToolCall,
        existing: WidgetInstance,
        result: RustPluginGenerationResult,
        gridPlan: PluginEditGridPlan
    ) -> AgentToolExecutionOutput {
        let stateText = result.autoApproved
            ? "已自动批准并重启运行"
            : "处于待批准状态，请在桌面卡片审查改动后点击「批准并运行」"
        let rect = result.widget.grid
        if let confirmation = gridPlan.lockedConfirmation, let skippedGrid = gridPlan.skippedGrid {
            let pending = PendingLockedAction(
                confirmation: confirmation,
                pendingPlacements: [existing.id: skippedGrid]
            )
            let summaryText = "已增量重编 Rust 插件「\(result.plugin.name)」（\(stateText)），但组件已锁定未调整尺寸（待确认）"
            let obs = "[\(call.callId) edit_rust_plugin_widget PARTIAL_LOCKED] pluginId=\(result.plugin.id) "
                + "widgetId=\(result.widget.id) status=\(result.plugin.status.rawValue) "
                + "grid=(\(rect.x),\(rect.y),\(rect.w),\(rect.h)); resize skipped: \(confirmation.promptText)"
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .skippedLocked,
                    summary: summaryText,
                    affectedWidgetIds: [result.widget.id]
                ),
                observationForModel: obs,
                mutatedSnapshot: result.snapshot,
                pendingLockedAction: pending
            )
        }
        let resizeSuffix = gridPlan.boundsFailureReason.map { "，但目标尺寸未生效：\($0)" } ?? ""
        let summaryText = "已基于现有源码增量重编 Rust 插件「\(result.plugin.name)」并更新组件「\(result.widget.title)」（\(stateText)）\(resizeSuffix)"
        let obsSuffix = gridPlan.boundsFailureReason.map { "; resize skipped: \($0)" } ?? ""
        let obs = "[\(call.callId) edit_rust_plugin_widget OK] pluginId=\(result.plugin.id) "
            + "widgetId=\(result.widget.id) status=\(result.plugin.status.rawValue) "
            + "grid=(\(rect.x),\(rect.y),\(rect.w),\(rect.h))\(obsSuffix)"
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: summaryText,
                affectedWidgetIds: [result.widget.id]
            ),
            observationForModel: obs,
            mutatedSnapshot: result.snapshot
        )
    }
}

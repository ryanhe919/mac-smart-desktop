// 扩展 AgentToolExecutor 实现委派专职生成与安全审计的新建及美化改造两个设计工具。
import Foundation
import SmartDesktopCore

/// 为 AgentToolExecutor 扩展新建小组件与原地美化改造两个委派式设计原子工具。
extension AgentToolExecutor {
    /// 分发执行 design_widget 与 beautify_or_edit_widget 两个专职生成委派工具。
    func executeDesignTool(
        call: AgentPlannedToolCall,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        switch call.arguments {
        case let .designWidget(prompt, preferredGrid):
            await executeDesignWidget(
                call: call,
                prompt: prompt,
                preferredGrid: preferredGrid,
                context: &context
            )
        case let .beautifyOrEditWidget(widgetId, prompt, targetGrid):
            await executeBeautifyOrEditWidget(
                call: call,
                widgetId: widgetId,
                prompt: prompt,
                targetGrid: targetGrid,
                context: &context
            )
        default:
            makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "未识别的设计工具调用"
            )
        }
    }

    /// 工具 11：委派专职生成管线与沙箱安全审计新建组件，并在合法空闲时顺带落至首选网格。
    private func executeDesignWidget(
        call: AgentPlannedToolCall,
        prompt: String,
        preferredGrid: GridRect?,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        let genContext = WidgetPromptContext(userPrompt: prompt, targetWidget: nil, snapshot: snapshot)
        guard let verified = await generateVerifiedDraftOrFail(context: genContext) else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindGenerationFailed,
                summary: "生成新组件未通过结构校验或沙箱安全审计"
            )
        }
        let newWidget = AgentWidgetAssembler.assemble(
            verified: verified,
            prompt: prompt,
            existing: nil,
            timestampMs: clock.nowTimestampMs()
        )
        await ensureCheckpointSaved(context: &context)
        return await persistNewDesignedWidget(call: call, widget: newWidget, preferredGrid: preferredGrid)
    }

    /// 工具 12：可携带刚捕获的单组件特写截图委派专职生成器原地升级样式并按需安全调尺寸。
    private func executeBeautifyOrEditWidget(
        call: AgentPlannedToolCall,
        widgetId: String,
        prompt: String,
        targetGrid: GridRect?,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        guard let existing = snapshot.widgets.first(where: { $0.id == widgetId }) else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "未在活跃桌面中找到待美化组件 \(widgetId)"
            )
        }
        let attachments = takeMatchingWidgetImage(for: widgetId, context: &context)
        let genContext = WidgetPromptContext(
            userPrompt: prompt,
            targetWidget: existing,
            snapshot: snapshot,
            attachments: attachments
        )
        guard let verified = await generateVerifiedDraftOrFail(context: genContext) else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindGenerationFailed,
                summary: "美化改造组件未通过结构校验或沙箱安全审计",
                affectedWidgetIds: [widgetId]
            )
        }
        let updated = AgentWidgetAssembler.assemble(
            verified: verified,
            prompt: prompt,
            existing: existing,
            timestampMs: clock.nowTimestampMs()
        )
        await ensureCheckpointSaved(context: &context)
        return await persistEditedWidgetAndOptionalResize(
            call: call, existing: existing, updatedWidget: updated, targetGrid: targetGrid, context: &context
        )
    }

    /// 调用大模型网关执行带沙箱安全审计与自修正重试的专职生成草稿管线。
    private func generateVerifiedDraftOrFail(context: WidgetPromptContext) async -> VerifiedWidgetDraft? {
        do {
            return try await gateway.generateVerifiedDraft(
                context: context,
                promptBuilder: promptBuilder,
                auditor: auditor,
                auditedAtProvider: { [clock] in clock.nowTimestampMs() }
            )
        } catch {
            logger.warning("Agent design delegation failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// 将新建生成组件落盘并尝试应用合法无冲突的首选网格坐标。
    private func persistNewDesignedWidget(
        call: AgentPlannedToolCall,
        widget: WidgetInstance,
        preferredGrid: GridRect?
    ) async -> AgentToolExecutionOutput {
        do {
            var latest = try await upsertWidgetOnMain(widget, isNew: true)
            if let preferredGrid,
               validatePlacementBounds(
                   [AgentGridPlacement(widgetId: widget.id, rect: preferredGrid)],
                   grid: latest.grid
               ) == nil,
               let repositioned = try? await applyLayoutOnMain(
                   placements: [widget.id: preferredGrid],
                   allowMovingLocked: false
               ) {
                latest = repositioned
            }
            let placedRect = latest.widgets.first { $0.id == widget.id }?.grid ?? widget.grid
            let obs = "[\(call.callId) design_widget OK] id=\(widget.id) title=\"\(widget.title)\" "
                + "mode=\(widget.renderMode.rawValue) "
                + "grid=(\(placedRect.x),\(placedRect.y),\(placedRect.w),\(placedRect.h))"
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .completed,
                    summary: "已新建桌面小组件「\(widget.title)」",
                    affectedWidgetIds: [widget.id]
                ),
                observationForModel: obs,
                mutatedSnapshot: latest
            )
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "新建组件落盘失败：\(error.localizedDescription)"
            )
        }
    }

    /// 持久化原地美化改造后的组件内容，并在额外请求尺寸调整时执行锁定守卫与安全缩放。
    private func persistEditedWidgetAndOptionalResize(
        call: AgentPlannedToolCall,
        existing: WidgetInstance,
        updatedWidget: WidgetInstance,
        targetGrid: GridRect?,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let latest: StateSnapshot
        do {
            latest = try await upsertWidgetOnMain(updatedWidget, isNew: false)
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "更新组件内容失败：\(error.localizedDescription)",
                affectedWidgetIds: [existing.id]
            )
        }
        guard let targetGrid, targetGrid != existing.grid else {
            return makeBeautifyCompletedOutput(call: call, widget: updatedWidget, snapshot: latest)
        }
        return await applyOptionalEditResize(
            call: call,
            existing: existing,
            updatedWidget: updatedWidget,
            targetGrid: targetGrid,
            currentSnapshot: latest,
            context: context
        )
    }

    /// 对美化改造附带的尺寸变更请求执行锁定守卫与零重叠校验，保持内容升级不丢失。
    private func applyOptionalEditResize(
        call: AgentPlannedToolCall,
        existing: WidgetInstance,
        updatedWidget: WidgetInstance,
        targetGrid: GridRect,
        currentSnapshot: StateSnapshot,
        context: AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let decision = context.lockedGuard.evaluate(operation: .moveResize, targets: [existing])
        if let confirmation = decision.confirmation {
            let pending = PendingLockedAction(
                confirmation: confirmation,
                pendingPlacements: [existing.id: targetGrid],
                createdAtMs: clock.nowTimestampMs()
            )
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .skippedLocked,
                    summary: "已升级「\(updatedWidget.title)」样式内容，但组件已锁定未调整尺寸（待确认）",
                    affectedWidgetIds: [existing.id]
                ),
                observationForModel: "[\(call.callId) beautify_or_edit_widget PARTIAL_LOCKED] "
                    + "content updated; resize skipped: \(confirmation.promptText)",
                mutatedSnapshot: currentSnapshot,
                pendingLockedAction: pending
            )
        }
        let placement = AgentGridPlacement(widgetId: existing.id, rect: targetGrid)
        if validatePlacementBounds([placement], grid: currentSnapshot.grid) == nil {
            let allowLocked = context.lockedGuard.isConfirmed(widgetId: existing.id, for: .moveResize)
            let preserveIds = (existing.locked && allowLocked) ? [existing.id] : []
            if let resized = try? await applyLayoutOnMain(
                placements: [existing.id: targetGrid],
                allowMovingLocked: allowLocked,
                preserveLockedIds: preserveIds
            ) {
                return makeBeautifyCompletedOutput(call: call, widget: updatedWidget, snapshot: resized)
            }
        }
        return makeBeautifyCompletedOutput(call: call, widget: updatedWidget, snapshot: currentSnapshot)
    }

    /// 构造美化改造组件顺利落盘后的标准化工具输出。
    private func makeBeautifyCompletedOutput(
        call: AgentPlannedToolCall,
        widget: WidgetInstance,
        snapshot: StateSnapshot
    ) -> AgentToolExecutionOutput {
        AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: "已美化升级组件「\(widget.title)」",
                affectedWidgetIds: [widget.id]
            ),
            observationForModel: "[\(call.callId) beautify_or_edit_widget OK] id=\(widget.id) "
                + "title=\"\(widget.title)\" mode=\(widget.renderMode.rawValue)",
            mutatedSnapshot: snapshot
        )
    }

    /// 消费并立即清空本轮刚为同一目标组件捕获的单组件特写截图附件。
    private func takeMatchingWidgetImage(
        for widgetId: String,
        context: inout AgentTurnExecutionContext
    ) -> [LLMImageAttachment] {
        guard let cached = context.lastCapturedWidgetImage, cached.widgetId == widgetId else {
            return []
        }
        context.lastCapturedWidgetImage = nil
        return [cached.image]
    }

    /// 在主线程提交新建或原地改造的小组件并持久化返回最新权威快照。
    @MainActor
    private func upsertWidgetOnMain(_ widget: WidgetInstance, isNew: Bool) throws -> StateSnapshot {
        try store.upsertGeneratedWidget(widget, isNew: isNew)
    }
}

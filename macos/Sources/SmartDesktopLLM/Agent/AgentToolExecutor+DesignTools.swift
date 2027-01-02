// 扩展 AgentToolExecutor 实现委派专职生成、自检自愈与安全审计的四个设计原子工具。
import Foundation
import SmartDesktopCore

/// 为 AgentToolExecutor 扩展新建、原地美化与 Rust 插件新建/增量编辑四个委派式设计原子工具。
extension AgentToolExecutor {
    /// 分发执行 design_widget、beautify_or_edit_widget、design_rust_plugin_widget 与 edit_rust_plugin_widget 工具。
    func executeDesignTool(
        call: AgentPlannedToolCall,
        context: inout AgentTurnExecutionContext,
        onProgress: (@Sendable (String) async -> Void)? = nil
    ) async throws -> AgentToolExecutionOutput {
        switch call.arguments {
        case let .designWidget(prompt, preferredGrid):
            try await executeDesignWidget(
                call: call,
                prompt: prompt,
                preferredGrid: preferredGrid,
                context: &context,
                onProgress: onProgress
            )
        case let .beautifyOrEditWidget(widgetId, prompt, targetGrid):
            try await executeBeautifyOrEditWidget(
                call: call,
                widgetId: widgetId,
                prompt: prompt,
                targetGrid: targetGrid,
                context: &context,
                onProgress: onProgress
            )
        case let .designRustPluginWidget(prompt, preferredGrid):
            try await executeDesignRustPluginWidget(
                call: call,
                prompt: prompt,
                preferredGrid: preferredGrid,
                context: &context,
                onProgress: onProgress
            )
        case let .editRustPluginWidget(widgetId, prompt, targetGrid):
            try await executeEditRustPluginWidget(
                call: call,
                widgetId: widgetId,
                prompt: prompt,
                targetGrid: targetGrid,
                context: &context,
                onProgress: onProgress
            )
        default:
            makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "未识别的设计工具调用"
            )
        }
    }

    /// 工具 11：委派专职生成管线、安全审计与三轮离屏自检自愈新建组件，通过准入门禁后落盘。
    private func executeDesignWidget(
        call: AgentPlannedToolCall,
        prompt: String,
        preferredGrid: GridRect?,
        context: inout AgentTurnExecutionContext,
        onProgress: (@Sendable (String) async -> Void)?
    ) async throws -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        let genContext = await makeDesignPromptContext(
            prompt: prompt,
            targetWidget: nil,
            snapshot: snapshot,
            attachments: [],
            workContextDescription: context.workContextDescription
        )
        switch try await generateAndReviewDesignCandidate(
            call: call,
            genContext: genContext,
            baseSnapshot: snapshot,
            existing: nil,
            preferredGrid: preferredGrid,
            allowMovingLocked: false,
            turnDeadlineMs: context.turnDeadlineMs,
            onProgress: onProgress
        ) {
        case let .failure(output):
            return output
        case let .success(checked):
            await ensureCheckpointSaved(context: &context)
            return await persistNewDesignedWidget(
                call: call,
                widget: checked.widget,
                preferredGrid: preferredGrid,
                visualScore: checked.visualScore
            )
        }
    }

    /// 工具 12：可携带单组件特写截图委派专职生成器原地升级、执行三轮自愈并在通过门禁后落盘。
    private func executeBeautifyOrEditWidget(
        call: AgentPlannedToolCall,
        widgetId: String,
        prompt: String,
        targetGrid: GridRect?,
        context: inout AgentTurnExecutionContext,
        onProgress: (@Sendable (String) async -> Void)?
    ) async throws -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        guard let existing = snapshot.widgets.first(where: { $0.id == widgetId }) else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "未在活跃桌面中找到待美化组件 \(widgetId)"
            )
        }
        let genContext = await makeDesignPromptContext(
            prompt: prompt,
            targetWidget: existing,
            snapshot: snapshot,
            attachments: takeMatchingWidgetImage(for: widgetId, context: &context),
            workContextDescription: context.workContextDescription
        )
        let allowMovingLocked = context.lockedGuard.isConfirmed(widgetId: existing.id, for: .moveResize)
        switch try await generateAndReviewDesignCandidate(
            call: call,
            genContext: genContext,
            baseSnapshot: snapshot,
            existing: existing,
            preferredGrid: targetGrid,
            allowMovingLocked: allowMovingLocked,
            turnDeadlineMs: context.turnDeadlineMs,
            onProgress: onProgress
        ) {
        case let .failure(output):
            return output
        case let .success(checked):
            await ensureCheckpointSaved(context: &context)
            return await persistEditedWidgetAndOptionalResize(
                call: call,
                existing: existing,
                updatedWidget: checked.widget,
                targetGrid: targetGrid,
                visualScore: checked.visualScore,
                context: &context
            )
        }
    }

    /// 组装包含当前快照、工作态、附件与本地用户偏好记忆的专职设计提示词上下文。
    private func makeDesignPromptContext(
        prompt: String,
        targetWidget: WidgetInstance?,
        snapshot: StateSnapshot,
        attachments: [LLMImageAttachment],
        workContextDescription: String?
    ) async -> WidgetPromptContext {
        let memories = await loadUserMemories()
        return WidgetPromptContext(
            userPrompt: prompt,
            targetWidget: targetWidget,
            snapshot: snapshot,
            attachments: attachments,
            workContextDescription: workContextDescription,
            userMemories: memories
        )
    }

    /// 执行初稿生成审计、三轮实图自愈与严格准入门禁检查，区分通道故障与审计不通过透传真实报错。
    private func generateAndReviewDesignCandidate(
        call: AgentPlannedToolCall,
        genContext: WidgetPromptContext,
        baseSnapshot: StateSnapshot,
        existing: WidgetInstance?,
        preferredGrid: GridRect?,
        allowMovingLocked: Bool,
        turnDeadlineMs: Int64?,
        onProgress: (@Sendable (String) async -> Void)?
    ) async throws -> DesignCandidateGateResult {
        let affectedIds = existing.map { [$0.id] } ?? []
        let draftDeadlineMs = await gateway.resolvedDeadlineMs(from: turnDeadlineMs, localClock: clock)
        let verified: VerifiedWidgetDraft
        switch try await generateVerifiedDraftOrFail(
            context: genContext,
            deadlineMs: draftDeadlineMs,
            onProgress: onProgress
        ) {
        case let .success(draft):
            verified = draft
        case let .failure(error):
            return .failure(makeDraftFailureOutput(
                call: call,
                error: error,
                isEdit: existing != nil,
                affectedWidgetIds: affectedIds
            ))
        }
        let initialWidget = AgentWidgetAssembler.assemble(
            verified: verified,
            prompt: genContext.userPrompt,
            existing: existing,
            grid: baseSnapshot.grid,
            timestampMs: clock.nowTimestampMs()
        )
        let checked = try await verifyAndSelfHealDesignedWidget(
            initialWidget: initialWidget,
            genContext: genContext,
            baseSnapshot: baseSnapshot,
            existing: existing,
            preferredGrid: preferredGrid,
            allowMovingLocked: allowMovingLocked,
            deadlineMs: turnDeadlineMs,
            onProgress: onProgress
        )
        try Task.checkCancellation()
        guard checked.accepted else {
            return .failure(makeQualityRejectedOutput(
                call: call,
                report: checked.report,
                affectedWidgetIds: affectedIds
            ))
        }
        return .success(checked)
    }

    /// 工具 14：委派专职 RustPluginGenerationService 编写、双审计、编译并落位 Rust 插件小组件。
    private func executeDesignRustPluginWidget(
        call: AgentPlannedToolCall,
        prompt: String,
        preferredGrid: GridRect?,
        context: inout AgentTurnExecutionContext,
        onProgress: (@Sendable (String) async -> Void)?
    ) async throws -> AgentToolExecutionOutput {
        guard let rustService = rustPluginGenerationService else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindGenerationFailed,
                summary: "Rust 插件编译服务未启用，无法生成原生采集插件小组件"
            )
        }
        let deferred = makeDeferredCheckpointAction(for: context)
        defer {
            if deferred.claim.didSave {
                context.hasSavedCheckpoint = true
            }
        }
        do {
            let result = try await rustService.generateAndInstall(
                prompt: prompt,
                requestId: context.turnId,
                preferredGrid: preferredGrid,
                deadlineMs: context.turnDeadlineMs,
                onStatus: nil,
                onProgress: onProgress,
                onBeforePersist: deferred.onBeforePersist
            )
            return makeRustPluginCompletedOutput(call: call, result: result)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as SmartDesktopError {
            return makeFailedOutput(
                call: call,
                errorKind: error.code.rawValue.lowercased(),
                summary: error.userMessage
            )
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindGenerationFailed,
                summary: "生成 Rust 插件小组件失败：\(error.localizedDescription)"
            )
        }
    }

    /// 组装 Rust 插件编译注册与小组件落位完成后的工具摘要与模型观测输出。
    private func makeRustPluginCompletedOutput(
        call: AgentPlannedToolCall,
        result: RustPluginGenerationResult
    ) -> AgentToolExecutionOutput {
        let stateText = result.autoApproved
            ? "已自动批准并启动运行"
            : "处于待批准状态，请在桌面卡片审查源码后点击「批准并运行」"
        let summaryText = "已编译 Rust 插件「\(result.plugin.name)」并创建小组件「\(result.widget.title)」（\(stateText)）"
        let rect = result.widget.grid
        let obs = "[\(call.callId) design_rust_plugin_widget OK] pluginId=\(result.plugin.id) "
            + "widgetId=\(result.widget.id) status=\(result.plugin.status.rawValue) "
            + "grid=(\(rect.x),\(rect.y),\(rect.w),\(rect.h))"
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

    /// 按实际错误码区分结构审计未通过与模型通道异常并向 UI 与模型观测透传脱敏后的真实原因。
    private func makeDraftFailureOutput(
        call: AgentPlannedToolCall,
        error: SmartDesktopError,
        isEdit: Bool,
        affectedWidgetIds: [String]
    ) -> AgentToolExecutionOutput {
        let detail = redactor.redactText(error.userMessage)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let auditPrefix = isEdit
            ? LLMConstants.agentDesignEditAuditFailedPrefix
            : LLMConstants.agentDesignCreateAuditFailedPrefix
        let providerPrefix = isEdit
            ? LLMConstants.agentDesignEditProviderFailedPrefix
            : LLMConstants.agentDesignCreateProviderFailedPrefix
        let isAuditFailure = error.code == .llmInvalidOutput
        let prefix = isAuditFailure ? auditPrefix : providerPrefix
        let errorKind = isAuditFailure
            ? LLMConstants.agentErrorKindGenerationFailed
            : LLMConstants.agentErrorKindProviderFailed
        let summary = detail.isEmpty ? prefix : "\(prefix)：\(detail)"
        return makeFailedOutput(
            call: call,
            errorKind: errorKind,
            summary: summary,
            affectedWidgetIds: affectedWidgetIds,
            observationDetail: nil
        )
    }

    /// 调用大模型网关执行带沙箱安全审计、可选截止时间约束与进度回调的自修正生成草稿管线并返回强类型结果。
    func generateVerifiedDraftOrFail(
        context: WidgetPromptContext,
        deadlineMs: Int64? = nil,
        onProgress: (@Sendable (String) async -> Void)? = nil
    ) async throws -> Result<VerifiedWidgetDraft, SmartDesktopError> {
        do {
            let verified = try await gateway.generateVerifiedDraft(
                context: context,
                promptBuilder: promptBuilder,
                auditor: auditor,
                auditedAtProvider: { [clock] in clock.nowTimestampMs() },
                deadlineMs: deadlineMs,
                onProgress: onProgress
            )
            return .success(verified)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as SmartDesktopError {
            logger.warning("Agent design delegation failed: \(error.userMessage, privacy: .public)")
            return .failure(error)
        } catch {
            logger.warning("Agent design delegation failed: \(error.localizedDescription, privacy: .public)")
            return .failure(.llmUnavailable(error.localizedDescription))
        }
    }

    /// 将新建生成组件优先按合法首选网格以局部重排无驱逐落盘并返回真实最终坐标与可选视觉分。
    private func persistNewDesignedWidget(
        call: AgentPlannedToolCall,
        widget: WidgetInstance,
        preferredGrid: GridRect?,
        visualScore: Int?
    ) async -> AgentToolExecutionOutput {
        do {
            let snapshot = await loadSnapshot()
            let validPreferred = validatePreferredGrid(preferredGrid, widgetId: widget.id, grid: snapshot.grid)
            let latest = try await upsertWidgetOnMain(widget, isNew: true, preferredGrid: validPreferred)
            let placedRect = latest.widgets.first { $0.id == widget.id }?.grid ?? widget.grid
            let scoreSuffix = visualScore.map { " visualScore=\($0)/100" } ?? ""
            let summaryText = visualScore.map {
                String(format: LLMConstants.agentDesignCompletedWithScoreFormat, widget.title, $0)
            } ?? "已新建桌面小组件「\(widget.title)」"
            let obs = "[\(call.callId) design_widget OK] id=\(widget.id) title=\"\(widget.title)\" "
                + "mode=\(widget.renderMode.rawValue) "
                + "grid=(\(placedRect.x),\(placedRect.y),\(placedRect.w),\(placedRect.h))\(scoreSuffix)"
            return AgentToolExecutionOutput(
                summary: makeSummary(
                    callId: call.callId,
                    tool: call.tool,
                    status: .completed,
                    summary: summaryText,
                    affectedWidgetIds: [widget.id]
                ),
                observationForModel: obs,
                mutatedSnapshot: latest,
                visualScore: visualScore
            )
        } catch {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindStoreFailed,
                summary: "新建组件落盘失败：\(error.localizedDescription)"
            )
        }
    }

    /// 校验可选首选网格坐标合法性，越界或小于最小尺寸时返回空值交由默认求解器处理。
    func validatePreferredGrid(
        _ preferredGrid: GridRect?,
        widgetId: String,
        grid: GridConfig
    ) -> GridRect? {
        guard let preferredGrid else {
            return nil
        }
        let check = validatePlacementBounds([AgentGridPlacement(widgetId: widgetId, rect: preferredGrid)], grid: grid)
        return check == nil ? preferredGrid : nil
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

    /// 在主线程提交新建或原地改造的小组件并按可选首选网格持久化返回最新权威快照。
    @MainActor
    func upsertWidgetOnMain(
        _ widget: WidgetInstance,
        isNew: Bool,
        preferredGrid: GridRect? = nil
    ) throws -> StateSnapshot {
        try store.upsertGeneratedWidget(widget, isNew: isNew, preferredGrid: preferredGrid)
    }
}

/// 封装设计候选组件经生成审计、三轮自愈与严格门禁检查后的通过或拒收结果。
private enum DesignCandidateGateResult {
    case success(AgentDesignSelfCheckOutcome)
    case failure(AgentToolExecutionOutput)
}

// 扩展 RustPluginGenerationService 实现基于既有磁盘源码的 Rust 插件原地增量修改、重编与落盘闭环。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 RustPluginGenerationService 扩展已有插件源码透视读取与原地增量编辑重编能力。
extension RustPluginGenerationService {
    /// 读取指定已安装 Rust 插件的磁盘清单与主入口源码包供对话助手只读检查。
    public func readPluginSourceForInspection(pluginId: String) async -> RustPluginSourceBundle? {
        await host.readPluginSourceBundle(id: pluginId)
    }

    /// 基于绑定插件既有磁盘源码执行锁定 pluginId 增量修改、三层守卫、编译修复、视觉门禁与原地重注册闭环。
    public func editExisting(
        widgetId: String,
        prompt: String,
        requestId: String? = nil,
        targetGrid: GridRect? = nil,
        allowMovingLocked: Bool = false,
        deadlineMs: Int64? = nil,
        onStatus: (@MainActor @Sendable (PlannerStatusPayload) -> Void)? = nil,
        onProgress: (@Sendable (String) async -> Void)? = nil,
        onBeforePersist: (@Sendable () async -> Void)? = nil
    ) async throws -> RustPluginGenerationResult {
        try Task.checkCancellation()
        let toolchain = await compiler.detectToolchain()
        try Task.checkCancellation()
        guard toolchain.available else {
            throw SmartDesktopError.rustToolchainMissing(
                "本机未安装 Rust 工具链，请先安装后再修改 Rust 插件：\(toolchain.installHint)"
            )
        }
        let (existingWidget, existingPluginId) = try await loadEditablePluginWidget(widgetId: widgetId)
        let sourceBundle = try await loadEditableSourceBundle(pluginId: existingPluginId)
        try Task.checkCancellation()
        let deadlines = await resolveEffectiveDeadlines(externalDeadlineMs: deadlineMs)
        let runContext = PluginGenerationRunContext(
            requestId: requestId, localDeadlineMs: deadlines.localMs, gatewayDeadlineMs: deadlines.gatewayMs,
            onStatus: onStatus, onProgress: onProgress, onBeforePersist: onBeforePersist
        )
        await emitProgress(
            state: .thinking, targetWidgetId: existingWidget.id,
            message: LLMConstants.rustPluginEditStatusThinking, runContext: runContext
        )
        let (verifiedWidget, compileOutput, resolvedTargetGrid) = try await compileAndVerifyEditedPlugin(
            existingWidget: existingWidget, sourceBundle: sourceBundle, prompt: prompt,
            targetGrid: targetGrid, allowMovingLocked: allowMovingLocked, runContext: runContext
        )
        try Task.checkCancellation()
        return try await registerAndPersistEditedResult(
            widget: verifiedWidget, existing: existingWidget, compileOutput: compileOutput,
            targetGrid: resolvedTargetGrid, allowMovingLocked: allowMovingLocked,
            toolchain: toolchain, runContext: runContext
        )
    }

    /// 串联增量编辑三层守卫、编译修复闭环、目标尺寸解析、原地组件组装与可选离屏实景视觉门禁。
    private func compileAndVerifyEditedPlugin(
        existingWidget: WidgetInstance,
        sourceBundle: RustPluginSourceBundle,
        prompt: String,
        targetGrid: GridRect?,
        allowMovingLocked: Bool,
        runContext: PluginGenerationRunContext
    ) async throws -> (WidgetInstance, RustPluginCompileOutput, GridRect?) {
        try Task.checkCancellation()
        let auditedInitial = try await generateAndAuditEditDraft(
            existingWidget: existingWidget, sourceBundle: sourceBundle, prompt: prompt, runContext: runContext
        )
        try Task.checkCancellation()
        let (audited, compileOutput) = try await compileWithRustRepairLoop(
            initial: auditedInitial, targetWidgetId: existingWidget.id, runContext: runContext
        )
        try Task.checkCancellation()
        let currentGrid = await MainActor.run { store.currentSnapshot().grid }
        let resolvedTargetGrid = resolveEffectiveEditTargetGrid(
            explicitTargetGrid: targetGrid, preferredSize: audited.draft.preferredSize,
            existing: existingWidget, grid: currentGrid
        )
        let canResize = !existingWidget.locked || allowMovingLocked
        let activeTargetGrid = canResize ? resolvedTargetGrid : nil
        let editedWidget = buildEditedSandboxWidget(
            existing: existingWidget, audited: audited, prompt: prompt,
            resolvedTargetGrid: activeTargetGrid, timestampMs: clock.nowTimestampMs()
        )
        let verifiedWidget = try await runVisualGateIfEnabled(
            initialWidget: editedWidget, audited: audited, compileOutput: compileOutput, prompt: prompt,
            preferredGrid: activeTargetGrid, existing: existingWidget,
            allowMovingLocked: allowMovingLocked, runContext: runContext
        )
        return (verifiedWidget, compileOutput, resolvedTargetGrid)
    }

    /// 优先采用调用方显式传入的目标网格，否则将增量草稿建议宽高按既有坐标锚点钳位至画布边界内。
    private func resolveEffectiveEditTargetGrid(
        explicitTargetGrid: GridRect?,
        preferredSize: WidgetGridSize?,
        existing: WidgetInstance,
        grid: GridConfig
    ) -> GridRect? {
        if let explicitTargetGrid {
            return PromptFormattingSupport.validatedGridRect(explicitTargetGrid, in: grid)
        }
        guard let dims = preferredSize?.clampedDimensions(in: grid),
              dims.w != existing.grid.w || dims.h != existing.grid.h else {
            return nil
        }
        let clampedX = min(max(0, existing.grid.x), max(0, grid.columns - dims.w))
        let clampedY = min(max(0, existing.grid.y), max(0, grid.rows - dims.h))
        let anchored = GridRect(x: clampedX, y: clampedY, w: dims.w, h: dims.h)
        return PromptFormattingSupport.validatedGridRect(anchored, in: grid)
    }

    /// 在主线程校验目标桌面组件存在且已绑定 Rust 插件，返回既有组件实例与锁定插件标识。
    @MainActor
    private func loadEditablePluginWidget(widgetId: String) throws -> (WidgetInstance, String) {
        guard let existingWidget = store.widget(id: widgetId) else {
            throw SmartDesktopError.widgetNotFound("未找到待修改的桌面小组件 '\(widgetId)'")
        }
        guard let pluginId = existingWidget.pluginId, !pluginId.isEmpty else {
            throw SmartDesktopError.invalidParams("组件「\(existingWidget.title)」未绑定 Rust 插件，请改用普通组件编辑工具")
        }
        return (existingWidget, pluginId)
    }

    /// 读取磁盘既有插件源码与清单并拦截暂不支持 AI 单文件重编的本地 Cargo 多文件项目。
    private func loadEditableSourceBundle(pluginId: String) async throws -> RustPluginSourceBundle {
        guard let bundle = await host.readPluginSourceBundle(id: pluginId) else {
            throw SmartDesktopError.pluginNotFound("未找到插件 '\(pluginId)' 的本地源码文件，无法执行原地增量修改")
        }
        guard bundle.manifest.buildKind != .cargo else {
            throw SmartDesktopError.invalidParams(
                "插件 '\(pluginId)' 为 Cargo 多文件本地插件，请在本地插件目录手动编辑源码后执行扫描重编"
            )
        }
        return bundle
    }

    /// 执行最多两轮带锁定 pluginId 校验与三层静态安全守卫的增量编辑草稿生成闭环。
    private func generateAndAuditEditDraft(
        existingWidget: WidgetInstance,
        sourceBundle: RustPluginSourceBundle,
        prompt: String,
        runContext: PluginGenerationRunContext
    ) async throws -> AuditedPluginDraft {
        var currentFeedback: String?
        var lastAuditReason = "增量修改后的 Rust 插件未通过静态安全审计"

        for auditAttempt in 0 ... maxAuditRetries {
            try Task.checkCancellation()
            if auditAttempt > 0 {
                try await prepareAuditRetry(
                    attempt: auditAttempt,
                    lastAuditReason: lastAuditReason,
                    runContext: runContext
                )
            }
            let request = buildEditGenerationRequest(
                existingWidget: existingWidget,
                sourceBundle: sourceBundle,
                prompt: prompt,
                retryFeedback: currentFeedback
            )
            let response = try await gateway.complete(request, deadlineMs: runContext.gatewayDeadlineMs)
            try Task.checkCancellation()
            await emitProgress(
                state: .generating,
                targetWidgetId: existingWidget.id,
                message: LLMConstants.rustPluginStatusAuditing,
                runContext: runContext
            )
            switch verifyAndAuditEditDraft(
                rawOutput: response.content,
                existingWidget: existingWidget,
                sourceBundle: sourceBundle
            ) {
            case let .success(audited):
                return audited
            case let .failure(failure):
                lastAuditReason = failure.message
                AppLogger.warning(category: .llm, "Rust plugin edit audit failed (attempt \(auditAttempt + 1))", detail: failure.message)
                if auditAttempt < maxAuditRetries {
                    currentFeedback = "Previous incremental edit failed validation or security audit. Fix ALL issues below:\n\(failure.message)"
                }
            }
        }
        throw SmartDesktopError.pluginAuditFailed(lastAuditReason)
    }

    /// 在单一信任边界解码允许单边置空的增量编辑草稿、回填既有源码或前端，并保留既有清单元数据执行三层静态守卫。
    private func verifyAndAuditEditDraft(
        rawOutput: String,
        existingWidget: WidgetInstance,
        sourceBundle: RustPluginSourceBundle
    ) -> Result<AuditedPluginDraft, AuditFailure> {
        let draft: RustPluginGenerationDraft
        do {
            draft = try RustPluginEditDraft.decodeAndValidate(
                from: rawOutput,
                existingRustSource: sourceBundle.rustSource,
                existingHTML: existingWidget.sandbox?.html ?? ""
            )
        } catch let error as SmartDesktopError {
            return .failure(AuditFailure(message: error.userMessage))
        } catch {
            return .failure(AuditFailure(message: error.localizedDescription))
        }
        return auditDecodedDraft(
            draft,
            lockedPluginId: sourceBundle.manifest.id,
            preserving: sourceBundle.manifest
        )
    }

    /// 构造注入锁定 pluginId、现有清单、带行号源码、现有脱敏卡片与用户增量指令的模型请求。
    private func buildEditGenerationRequest(
        existingWidget: WidgetInstance,
        sourceBundle: RustPluginSourceBundle,
        prompt: String,
        retryFeedback: String?
    ) -> LLMRequest {
        let manifestSection = formatExistingManifestSection(sourceBundle.manifest)
        let numberedSource = Self.formatNumberedRustSource(redactor.redactText(sourceBundle.rustSource))
        let widgetSection = formatExistingWidgetSection(existingWidget)
        let sanitizedPrompt = redactor.redactText(prompt)
        var sections = [
            "LOCKED pluginId (MUST remain unchanged): \(sourceBundle.manifest.id)",
            manifestSection,
            "Existing src/main.rs with 1-based line numbers (apply minimal surgical edits here):\n```rust\n\(numberedSource)\n```",
            widgetSection,
            "User incremental edit request:\n\(sanitizedPrompt)",
        ]
        if let retryFeedback, !retryFeedback.isEmpty {
            sections.append(retryFeedback)
        }
        return LLMRequest(
            taskKind: .rustPluginCodeGen,
            systemPrompt: LLMConstants.rustPluginEditSystemPrompt,
            userPrompt: sections.joined(separator: "\n\n"),
            jsonSchema: LLMConstants.rustPluginEditJSONSchema,
            timeoutSeconds: LLMConstants.rustPluginCodeGenTimeoutSeconds
        )
    }

    /// 将现有插件 manifest 脱敏格式化为结构化文本段落。
    private func formatExistingManifestSection(_ manifest: RustPluginManifest) -> String {
        let encoder = JSONEncoder()
        let permsJSON = PromptFormattingSupport.encodeCompactJSON(manifest.permissions, using: encoder)
        let commandsJSON = manifest.commands.map { PromptFormattingSupport.encodeCompactJSON($0, using: encoder) } ?? "[]"
        let samplesJSON = manifest.samplePayloads.map {
            redactor.redactText(PromptFormattingSupport.encodeCompactJSON($0, using: encoder))
        } ?? "{}"
        return """
        Existing manifest:
        - id: \(manifest.id)
        - name: \(redactor.redactText(manifest.name))
        - description: \(redactor.redactText(manifest.description))
        - intervalMs: \(manifest.intervalMs)
        - topics: [\(manifest.topics.joined(separator: ", "))]
        - permissions: \(permsJSON)
        - commands: \(commandsJSON)
        - samplePayloads: \(samplesJSON)
        """
    }

    /// 将现有绑定桌面卡片元信息与脱敏限长沙箱 HTML 格式化为提示词段落。
    private func formatExistingWidgetSection(_ widget: WidgetInstance) -> String {
        let encoder = JSONEncoder()
        let capsJSON = PromptFormattingSupport.encodeCompactJSON(widget.capabilities, using: encoder)
        let rawHTML = widget.sandbox?.html ?? ""
        let redactedHTML = redactor.redactText(rawHTML)
        let boundedHTML = redactedHTML.count > LLMConstants.maxTargetSandboxHTMLPromptChars
            ? String(redactedHTML.prefix(LLMConstants.maxTargetSandboxHTMLPromptChars))
            : redactedHTML
        let rect = widget.grid
        return """
        Existing bound widget:
        - id: \(widget.id)
        - title: \(redactor.redactText(widget.title))
        - sizeHint: \(widget.sizeHint.rawValue), grid: (\(rect.x),\(rect.y),\(rect.w),\(rect.h))
        - capabilities: \(capsJSON)
        - currentSandboxHtml:
        \(boundedHTML)
        """
    }

    /// 在严格保留既有标识、锁态、插件绑定、外观、私有状态与创建时间的前提下组装更新后组件，尺寸变化时同步推导语义档位。
    private func buildEditedSandboxWidget(
        existing: WidgetInstance,
        audited: AuditedPluginDraft,
        prompt: String,
        resolvedTargetGrid: GridRect?,
        timestampMs: Int64
    ) -> WidgetInstance {
        let trimmedTitle = audited.draft.widgetTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = trimmedTitle.isEmpty
            ? existing.title
            : String(trimmedTitle.prefix(LLMConstants.maxWidgetTitleLength))
        let resolvedSizeHint: SizeHint
        if let resizedGrid = resolvedTargetGrid, resizedGrid != existing.grid {
            resolvedSizeHint = LayoutSolver.inferredSizeHint(for: resizedGrid)
        } else {
            resolvedSizeHint = existing.sizeHint
        }
        return WidgetInstance(
            id: existing.id,
            title: resolvedTitle,
            source: existing.source,
            status: existing.status,
            locked: existing.locked,
            sizeHint: resolvedSizeHint,
            grid: existing.grid,
            priorityScore: existing.priorityScore,
            userPrompt: prompt,
            pluginId: existing.pluginId,
            capabilities: audited.capabilities,
            state: existing.state,
            appearance: existing.appearance,
            version: existing.version + 1,
            createdAt: existing.createdAt,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .sandbox(audited.sandboxMetadata)
        )
    }

    /// 注册重编完成的插件、触发落盘前钩子、原地持久化更新组件并按需执行安全局部重排后推送就绪事件。
    private func registerAndPersistEditedResult(
        widget: WidgetInstance,
        existing: WidgetInstance,
        compileOutput: RustPluginCompileOutput,
        targetGrid: GridRect?,
        allowMovingLocked: Bool,
        toolchain: RustToolchainStatus,
        runContext: PluginGenerationRunContext
    ) async throws -> RustPluginGenerationResult {
        try Task.checkCancellation()
        let autoApprove = await autoApproveEnabled()
        try Task.checkCancellation()
        let pluginSummary = try await host.registerCompiledPlugin(compileOutput, autoApprove: autoApprove)
        let allPlugins = await host.listPlugins()
        try Task.checkCancellation()
        await runContext.onBeforePersist?()
        let snapshot = try await persistEditedPluginAndWidget(
            widget: widget,
            existing: existing,
            targetGrid: targetGrid,
            allowMovingLocked: allowMovingLocked,
            plugins: allPlugins,
            toolchain: toolchain
        )
        let readyMessage = autoApprove
            ? LLMConstants.rustPluginEditStatusAutoApprovedReady
            : LLMConstants.rustPluginEditStatusPendingReady
        await emitProgress(state: .ready, targetWidgetId: widget.id, message: readyMessage, runContext: runContext)
        let finalWidget = snapshot.widgets.first { $0.id == widget.id } ?? widget
        return RustPluginGenerationResult(
            plugin: pluginSummary,
            widget: finalWidget,
            snapshot: snapshot,
            autoApproved: autoApprove
        )
    }

    /// 在主线程同步插件状态、原地提交更新组件并在传入合法目标网格且允许移动时执行局部重排。
    @MainActor
    private func persistEditedPluginAndWidget(
        widget: WidgetInstance,
        existing: WidgetInstance,
        targetGrid: GridRect?,
        allowMovingLocked: Bool,
        plugins: [RustPluginSummary],
        toolchain: RustToolchainStatus
    ) throws -> StateSnapshot {
        _ = store.updatePluginState(plugins: plugins, rustToolchain: toolchain)
        var snapshot = try store.upsertGeneratedWidget(widget, isNew: false)
        guard let validGrid = PromptFormattingSupport.validatedGridRect(targetGrid, in: snapshot.grid),
              validGrid != existing.grid,
              !existing.locked || allowMovingLocked else {
            return snapshot
        }
        do {
            snapshot = try store.applyPlacementWithLocalReflow(
                placements: [widget.id: validGrid],
                allowMovingLocked: allowMovingLocked,
                updatedAtMs: clock.nowTimestampMs()
            )
        } catch {
            logger.warning("Rust plugin edit local reflow skipped: \(error.localizedDescription, privacy: .public)")
        }
        return snapshot
    }
}

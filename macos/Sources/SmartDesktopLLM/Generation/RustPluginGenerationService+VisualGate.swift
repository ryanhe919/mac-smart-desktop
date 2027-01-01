// 扩展 RustPluginGenerationService 基于已验真样本数据执行不运行未授权二进制的实景离屏视觉门禁。
import Foundation
import SmartDesktopCore

/// 为 RustPluginGenerationService 扩展基于 samplePayloads 的内存仿真快照与仅改 HTML 视觉精修能力。
extension RustPluginGenerationService {
    /// 当注入视觉精修器时构造运行态仿真快照执行最多三轮仅改 HTML 的离屏审校并复检跨端契约。
    func runVisualGateIfEnabled(
        initialWidget: WidgetInstance,
        audited: AuditedPluginDraft,
        compileOutput: RustPluginCompileOutput,
        prompt: String,
        preferredGrid: GridRect?,
        existing: WidgetInstance? = nil,
        allowMovingLocked: Bool = false,
        runContext: PluginGenerationRunContext
    ) async throws -> WidgetInstance {
        guard let visualRefiner else {
            return initialWidget
        }
        let (simulatedSnapshot, memories) = await buildSimulatedVisualContext(
            audited: audited,
            compileOutput: compileOutput,
            timestampMs: clock.nowTimestampMs()
        )
        let refinementInput = buildVisualRefinementInput(
            initialWidget: initialWidget,
            audited: audited,
            prompt: prompt,
            simulatedSnapshot: simulatedSnapshot,
            memories: memories,
            preferredGrid: preferredGrid,
            existing: existing,
            allowMovingLocked: allowMovingLocked,
            runContext: runContext
        )
        let outcome = await visualRefiner.refine(refinementInput)
        guard outcome.accepted else {
            throw makePluginVisualGateRejectedError(for: outcome)
        }
        return outcome.widget
    }

    /// 组装绑定仅改 HTML 与跨端契约双复检回调的单组件实景离屏精修输入。
    private func buildVisualRefinementInput(
        initialWidget: WidgetInstance,
        audited: AuditedPluginDraft,
        prompt: String,
        simulatedSnapshot: StateSnapshot,
        memories: [UserMemoryItem],
        preferredGrid: GridRect?,
        existing: WidgetInstance?,
        allowMovingLocked: Bool,
        runContext: PluginGenerationRunContext
    ) -> SingleWidgetRefinementInput {
        let visualPrompt = "\(prompt)\n\n\(LLMConstants.rustPluginVisualGateRefiningDirective)"
        let genContext = WidgetPromptContext(
            userPrompt: visualPrompt,
            targetWidget: initialWidget,
            snapshot: simulatedSnapshot,
            userMemories: memories
        )
        return SingleWidgetRefinementInput(
            initialWidget: initialWidget,
            genContext: genContext,
            baseSnapshot: simulatedSnapshot,
            existing: existing,
            preferredGrid: preferredGrid,
            allowMovingLocked: allowMovingLocked,
            startedAtMs: runContext.startedAtMs,
            deadlineMs: runContext.localDeadlineMs,
            firstRoundVerifyingMessage: LLMConstants.rustPluginVisualGateVerifying,
            assembleWidget: { [clock] verifiedDraft in
                Self.applyRefinedHTMLOnly(
                    verifiedDraft: verifiedDraft,
                    baseWidget: initialWidget,
                    timestampMs: clock.nowTimestampMs()
                )
            },
            validateRefinedDraft: { [sandboxAuditor, crossContractVerifier, clock] verifiedDraft in
                Self.validateRefinedPluginHTML(
                    verifiedDraft: verifiedDraft,
                    baseWidget: initialWidget,
                    audited: audited,
                    sandboxAuditor: sandboxAuditor,
                    crossContractVerifier: crossContractVerifier,
                    timestampMs: clock.nowTimestampMs()
                )
            },
            onProgress: { [weak self] message in
                await self?.emitProgress(
                    state: .generating,
                    targetWidgetId: initialWidget.id,
                    message: message,
                    runContext: runContext
                )
            }
        )
    }

    /// 在主线程读取基线快照并在内存中临时置待审插件为 running 同时注入已验真 samplePayloads。
    @MainActor
    private func buildSimulatedVisualContext(
        audited: AuditedPluginDraft,
        compileOutput: RustPluginCompileOutput,
        timestampMs: Int64
    ) -> (snapshot: StateSnapshot, memories: [UserMemoryItem]) {
        var simulated = store.currentSnapshot()
        let memories = store.currentUserMemories()
        let manifest = audited.manifest
        let simulatedSummary = RustPluginSummary(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            source: manifest.source,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: compileOutput.sourceHash,
            sourcePreview: compileOutput.sourcePreview,
            lastError: nil,
            lastSignalAt: timestampMs,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            protocolVersion: CoreConstants.pluginProtocolVersionV2,
            commands: manifest.commands,
            configSchema: manifest.configSchema,
            samplePayloads: manifest.samplePayloads
        )
        simulated.plugins.removeAll { $0.id == manifest.id }
        simulated.plugins.append(simulatedSummary)
        for (topic, sampleObject) in audited.draft.samplePayloadsByTopic {
            simulated.pluginSignals[topic] = PluginSignalData(
                topic: topic,
                data: .object(sampleObject),
                ts: timestampMs
            )
        }
        return (simulated, memories)
    }

    /// 对视觉精修产出的新 HTML 强制复检 SandboxCodeAuditor 与 CrossContractVerifier 并锁定插件绑定与能力。
    private static func validateRefinedPluginHTML(
        verifiedDraft: VerifiedWidgetDraft,
        baseWidget: WidgetInstance,
        audited: AuditedPluginDraft,
        sandboxAuditor: SandboxCodeAuditor,
        crossContractVerifier: CrossContractVerifier,
        timestampMs: Int64
    ) -> RefinedWidgetValidationResult {
        guard case let .sandbox(refinedMeta) = verifiedDraft.payload else {
            return .invalid("Refined Rust plugin widget MUST keep renderMode='sandbox' and return sandboxHtml.")
        }
        let sandboxAudit = sandboxAuditor.audit(
            html: refinedMeta.html,
            capabilities: audited.capabilities,
            auditedAtMs: timestampMs
        )
        let updatedDraft = audited.draft.withRefinedHTML(refinedMeta.html)
        let contractCheck = crossContractVerifier.verify(
            draft: updatedDraft,
            manifest: audited.manifest,
            capabilities: audited.capabilities
        )
        var reasons: [String] = []
        if !sandboxAudit.passed {
            reasons.append("SandboxCodeAuditor violations:\n\(sandboxAudit.feedbackSummary)")
        }
        if !contractCheck.passed {
            reasons.append("CrossContractVerifier violations:\n\(contractCheck.feedbackSummary)")
        }
        guard reasons.isEmpty, let auditedMetadata = sandboxAudit.metadata else {
            return .invalid(reasons.joined(separator: "\n\n"))
        }
        return .valid(replaceWidgetHTML(baseWidget: baseWidget, metadata: auditedMetadata, timestampMs: timestampMs))
    }

    /// 仅替换组件沙箱 HTML 负载与更新时间戳，严格锁定标识、插件绑定、能力声明与尺寸网格。
    private static func applyRefinedHTMLOnly(
        verifiedDraft: VerifiedWidgetDraft,
        baseWidget: WidgetInstance,
        timestampMs: Int64
    ) -> WidgetInstance {
        guard case let .sandbox(metadata) = verifiedDraft.payload else {
            return baseWidget
        }
        return replaceWidgetHTML(baseWidget: baseWidget, metadata: metadata, timestampMs: timestampMs)
    }

    /// 构造保留全部锁定字段仅替换已过审沙箱元数据的新小组件实例。
    private static func replaceWidgetHTML(
        baseWidget: WidgetInstance,
        metadata: SandboxMetadata,
        timestampMs: Int64
    ) -> WidgetInstance {
        WidgetInstance(
            id: baseWidget.id,
            title: baseWidget.title,
            source: baseWidget.source,
            status: baseWidget.status,
            locked: baseWidget.locked,
            sizeHint: baseWidget.sizeHint,
            grid: baseWidget.grid,
            priorityScore: baseWidget.priorityScore,
            userPrompt: baseWidget.userPrompt,
            pluginId: baseWidget.pluginId,
            capabilities: baseWidget.capabilities,
            state: baseWidget.state,
            appearance: baseWidget.appearance,
            version: baseWidget.version,
            createdAt: baseWidget.createdAt,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .sandbox(metadata)
        )
    }

    /// 构造插件组件经多轮离屏视觉审校仍未满足严格准入底线时的领域拒收错误。
    private func makePluginVisualGateRejectedError(for outcome: SingleWidgetRefinementOutcome) -> SmartDesktopError {
        let score = outcome.report?.overallScore ?? 0
        let rounds = max(1, outcome.executedRounds)
        let summary = outcome.report?.summary ?? LLMConstants.visualCritiqueFallbackSummary
        let message = String(
            format: LLMConstants.widgetGenerationRejectedFormat,
            rounds,
            score,
            CoreConstants.widgetQualityMinAcceptScore,
            summary
        )
        return .llmInvalidOutput(message)
    }

    /// 校验可选首选网格边界与最小尺寸合法性，非法时返回空值交由默认求解器落位。
    static func validatedPreferredGrid(_ rect: GridRect?, in grid: GridConfig) -> GridRect? {
        guard let rect,
              rect.x >= 0,
              rect.y >= 0,
              rect.w >= CoreConstants.layoutMinWidgetDimension,
              rect.h >= CoreConstants.layoutMinWidgetDimension,
              rect.x + rect.w <= grid.columns,
              rect.y + rect.h <= grid.rows else {
            return nil
        }
        return rect
    }

    /// 统一向规划器状态回调与助手文本进度回调同步发送当前阶段进度心跳。
    func emitProgress(
        state: PlannerState,
        targetWidgetId: String? = nil,
        message: String,
        runContext: PluginGenerationRunContext
    ) async {
        await emitStatus(
            state: state,
            requestId: runContext.requestId,
            targetWidgetId: targetWidgetId,
            message: message,
            onStatus: runContext.onStatus
        )
        await runContext.onProgress?(message)
    }

    /// 在存在规划器状态回调时于主线程同步快照规划状态并推送进度事件。
    @MainActor
    private func emitStatus(
        state: PlannerState,
        requestId: String?,
        targetWidgetId: String? = nil,
        message: String,
        onStatus: (@MainActor @Sendable (PlannerStatusPayload) -> Void)?
    ) {
        guard let onStatus else {
            return
        }
        let payload = PlannerStatusPayload(
            state: state,
            requestId: requestId,
            targetWidgetId: targetWidgetId,
            message: message
        )
        _ = store.updatePlannerStatus(payload)
        onStatus(payload)
    }
}

// 串联脱敏上下文、网关推理、沙箱审计与权威状态落库的一句话组件生成服务。
import Foundation
import OSLog
import SmartDesktopCore

/// 实现异步 widget.submitPrompt 全链路编排并实时发射规划器各阶段进度状态。
public final class WidgetGenerationService: WidgetPromptHandling, Sendable {
    let store: any SnapshotStoring
    let gateway: LLMGateway
    let promptBuilder: PromptTemplateBuilder
    let auditor: SandboxCodeAuditor
    let clock: any ClockProtocol
    let visualVerifier: (any VisualVerifying)?
    let critiqueService: VisualCritiqueService
    let layoutDesignService: AILayoutDesignService
    let rustPluginGenerationService: RustPluginGenerationService?
    let diagnosticsRecorder: DiagnosticsRecorder?
    let logger = AppLogger.logger(for: .llm)

    /// 使用权威状态存储、大模型网关、提示词构建器、安全审计器及可选视觉审校与 Rust 插件生成依赖初始化生成服务。
    public init(
        store: any SnapshotStoring,
        gateway: LLMGateway,
        promptBuilder: PromptTemplateBuilder = PromptTemplateBuilder(),
        auditor: SandboxCodeAuditor = SandboxCodeAuditor(),
        clock: any ClockProtocol = SystemClock(),
        visualVerifier: (any VisualVerifying)? = nil,
        critiqueService: VisualCritiqueService? = nil,
        layoutDesignService: AILayoutDesignService? = nil,
        rustPluginGenerationService: RustPluginGenerationService? = nil,
        diagnosticsRecorder: DiagnosticsRecorder? = nil
    ) {
        self.store = store
        self.gateway = gateway
        self.promptBuilder = promptBuilder
        self.auditor = auditor
        self.clock = clock
        self.visualVerifier = visualVerifier
        let resolvedCritique = critiqueService ?? VisualCritiqueService(
            gateway: gateway,
            visualVerifier: visualVerifier
        )
        self.critiqueService = resolvedCritique
        self.layoutDesignService = layoutDesignService ?? AILayoutDesignService(
            store: store,
            gateway: gateway,
            critiqueService: resolvedCritique,
            diagnosticsRecorder: diagnosticsRecorder,
            clock: clock
        )
        self.rustPluginGenerationService = rustPluginGenerationService
        self.diagnosticsRecorder = diagnosticsRecorder
    }

    /// 判断自然语言提示词是否明确要求 Rust 插件或需要自定义底层系统监控采集能力。
    public static func isRustPluginIntent(_ prompt: String) -> Bool {
        let lowercased = prompt.lowercased()
        return LLMConstants.rustPluginIntentKeywords.contains { lowercased.contains($0) }
    }

    /// 判断针对插件绑定小组件的微调提示词是否需要修改 Rust 插件采集逻辑、数据源、采样间隔或契约。
    public static func isRustPluginEditIntent(_ prompt: String) -> Bool {
        let lowercased = prompt.lowercased()
        return LLMConstants.rustPluginEditIntentKeywords.contains { lowercased.contains($0) }
    }

    /// 异步执行布局重排路由、Rust 插件新建或增量编辑路由、新建或微调桌面小组件完整链路并返回权威状态快照。
    public func handlePrompt(
        requestId: String,
        params: WidgetSubmitPromptParams,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        if params.targetWidgetId == nil, Self.isLayoutDesignIntent(params.prompt) {
            return try await routeToLayoutDesign(requestId: requestId, prompt: params.prompt, onStatus: onStatus)
        }
        if params.targetWidgetId == nil,
           Self.isRustPluginIntent(params.prompt),
           let rustService = rustPluginGenerationService {
            return try await routeToRustPluginGeneration(
                service: rustService,
                requestId: requestId,
                prompt: params.prompt,
                onStatus: onStatus
            )
        }
        if let targetId = params.targetWidgetId,
           let rustService = rustPluginGenerationService,
           Self.isRustPluginEditIntent(params.prompt),
           await isPluginBoundWidget(id: targetId) {
            return try await routeToRustPluginEdit(
                service: rustService,
                requestId: requestId,
                widgetId: targetId,
                prompt: params.prompt,
                onStatus: onStatus
            )
        }
        await emitStatus(
            PlannerStatusPayload(
                state: .thinking,
                requestId: requestId,
                targetWidgetId: params.targetWidgetId,
                message: LLMConstants.statusMessageThinking
            ),
            onStatus: onStatus
        )
        do {
            return try await runGenerationPipeline(requestId: requestId, params: params, onStatus: onStatus)
        } catch {
            let domainError = (error as? SmartDesktopError) ?? .internalError(error.localizedDescription)
            logger.error("Widget prompt generation failed: \(domainError.userMessage, privacy: .public)")
            await emitStatus(
                PlannerStatusPayload(
                    state: .error,
                    requestId: requestId,
                    targetWidgetId: params.targetWidgetId,
                    message: domainError.userMessage,
                    errorCode: domainError.code
                ),
                onStatus: onStatus
            )
            throw domainError
        }
    }

    /// 将需要自定义系统采集能力的需求路由至专职 RustPluginGenerationService 并统一上报异常状态。
    private func routeToRustPluginGeneration(
        service: RustPluginGenerationService,
        requestId: String,
        prompt: String,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        do {
            let result = try await service.generateAndInstall(
                prompt: prompt,
                requestId: requestId,
                preferredGrid: nil,
                onStatus: onStatus
            )
            return WidgetSubmitPromptResult(widgetId: result.widget.id, snapshot: result.snapshot)
        } catch {
            let domainError = (error as? SmartDesktopError) ?? .internalError(error.localizedDescription)
            logger.error("Rust plugin widget generation failed: \(domainError.userMessage, privacy: .public)")
            await emitStatus(
                PlannerStatusPayload(
                    state: .error,
                    requestId: requestId,
                    targetWidgetId: nil,
                    message: domainError.userMessage,
                    errorCode: domainError.code
                ),
                onStatus: onStatus
            )
            throw domainError
        }
    }

    /// 将需要修改绑定 Rust 插件采集逻辑或契约的微调请求路由至专职增量编辑管线并统一上报异常状态。
    private func routeToRustPluginEdit(
        service: RustPluginGenerationService,
        requestId: String,
        widgetId: String,
        prompt: String,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        do {
            let result = try await service.editExisting(
                widgetId: widgetId,
                prompt: prompt,
                requestId: requestId,
                onStatus: onStatus
            )
            return WidgetSubmitPromptResult(widgetId: result.widget.id, snapshot: result.snapshot)
        } catch {
            let domainError = (error as? SmartDesktopError) ?? .internalError(error.localizedDescription)
            logger.error("Rust plugin widget edit failed: \(domainError.userMessage, privacy: .public)")
            await emitStatus(
                PlannerStatusPayload(
                    state: .error,
                    requestId: requestId,
                    targetWidgetId: widgetId,
                    message: domainError.userMessage,
                    errorCode: domainError.code
                ),
                onStatus: onStatus
            )
            throw domainError
        }
    }

    /// 在主线程检查指定目标桌面小组件是否存在且绑定了 Rust 原生插件。
    @MainActor
    private func isPluginBoundWidget(id: String) -> Bool {
        guard let pluginId = store.widget(id: id)?.pluginId else {
            return false
        }
        return !pluginId.isEmpty
    }

    /// 串联上下文读取、模型生成审计、可选视觉自检精修、组件落盘与就绪事件推送主流程。
    private func runGenerationPipeline(
        requestId: String,
        params: WidgetSubmitPromptParams,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        let pipelineStartMs = clock.nowTimestampMs()
        let (snapshot, targetWidget, memories) = try await loadPromptInputs(targetWidgetId: params.targetWidgetId)
        let context = WidgetPromptContext(
            userPrompt: params.prompt,
            targetWidget: targetWidget,
            snapshot: snapshot,
            userMemories: memories
        )
        let draftDeadlineMs = await resolveInitialDraftDeadlineMs(startedAtMs: pipelineStartMs)
        let verified = try await gateway.generateVerifiedDraft(
            context: context,
            promptBuilder: promptBuilder,
            auditor: auditor,
            auditedAtProvider: { [clock] in clock.nowTimestampMs() },
            onValidating: { [weak self] in
                await self?.emitGenerating(requestId: requestId, targetId: params.targetWidgetId, onStatus: onStatus)
            },
            deadlineMs: draftDeadlineMs,
            onProgress: { [weak self] message in
                await self?.emitGenerating(
                    requestId: requestId,
                    targetId: params.targetWidgetId,
                    message: message,
                    onStatus: onStatus
                )
            }
        )
        let initialWidget = assembleWidgetInstance(
            verified: verified,
            prompt: params.prompt,
            existing: targetWidget,
            grid: snapshot.grid,
            timestampMs: clock.nowTimestampMs()
        )
        let resizeTarget = resolveTweakResizeGrid(
            for: targetWidget,
            preferredSize: verified.draft.preferredSize,
            in: snapshot
        )
        let outcome = await verifyAndRefineWidgetIfEnabled(
            requestId: requestId,
            initialWidget: initialWidget,
            context: context,
            snapshot: snapshot,
            targetWidget: targetWidget,
            preferredGrid: resizeTarget,
            pipelineStartMs: pipelineStartMs,
            onStatus: onStatus
        )
        guard outcome.accepted else {
            throw makeVisualQualityRejectedError(for: outcome)
        }
        _ = try await persistGeneratedWidget(
            outcome.widget,
            isNew: targetWidget == nil,
            tweakResizeGrid: resizeTarget,
            allowMovingLocked: targetWidget?.locked ?? false
        )
        return await finishWidgetGeneration(requestId: requestId, outcome: outcome, onStatus: onStatus)
    }

    /// 发射单组件生成就绪状态并根据审校通过状态区分提示文案后返回最新权威状态快照。
    private func finishWidgetGeneration(
        requestId: String,
        outcome: WidgetVisualCheckOutcome,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> WidgetSubmitPromptResult {
        let readyMessage: String
        if let report = outcome.report {
            let format = report.passed
                ? LLMConstants.widgetStatusReadyWithScoreFormat
                : LLMConstants.widgetStatusReadyUnpassedFormat
            readyMessage = String(format: format, report.overallScore)
        } else {
            readyMessage = LLMConstants.statusMessageReady
        }
        await emitStatus(
            PlannerStatusPayload(
                state: .ready,
                requestId: requestId,
                targetWidgetId: outcome.widget.id,
                message: readyMessage
            ),
            onStatus: onStatus
        )
        return await WidgetSubmitPromptResult(widgetId: outcome.widget.id, snapshot: currentAuthoritativeSnapshot())
    }

    /// 发射进入生成、安全审计或重试阶段的规划器状态事件。
    private func emitGenerating(
        requestId: String,
        targetId: String?,
        message: String = LLMConstants.statusMessageGenerating,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async {
        let payload = PlannerStatusPayload(
            state: .generating,
            requestId: requestId,
            targetWidgetId: targetId,
            message: message
        )
        await emitStatus(payload, onStatus: onStatus)
    }

    /// 计算初稿生成在组件总预算内为后续视觉审校预留余量后的网关截止时间戳。
    private func resolveInitialDraftDeadlineMs(startedAtMs: Int64) async -> Int64? {
        let reserveSeconds = visualVerifier != nil ? LLMConstants.widgetDraftReserveForCritiqueSeconds : 0
        let draftBudgetSeconds = max(
            LLMConstants.minProviderFallbackRemainingSeconds,
            LLMConstants.widgetVisualRefineBudgetSeconds - reserveSeconds
        )
        let localDeadlineMs = startedAtMs + Int64((draftBudgetSeconds * CoreConstants.millisecondsPerSecond).rounded())
        return await gateway.resolvedDeadlineMs(from: localDeadlineMs, localClock: clock)
    }

    /// 在主线程读取当前桌面权威快照、用户偏好记忆并校验可选微调目标组件存在性。
    @MainActor
    private func loadPromptInputs(targetWidgetId: String?) throws -> (StateSnapshot, WidgetInstance?, [UserMemoryItem]) {
        let snapshot = store.currentSnapshot()
        let memories = store.currentUserMemories()
        guard let targetWidgetId else {
            return (snapshot, nil, memories)
        }
        guard let target = store.widget(id: targetWidgetId) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(targetWidgetId)' not found")
        }
        return (snapshot, target, memories)
    }

    /// 在主线程同步规划器最新状态至权威快照并回调外部事件推送器。
    @MainActor
    func emitStatus(
        _ payload: PlannerStatusPayload,
        onStatus: @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) {
        _ = store.updatePlannerStatus(payload)
        onStatus(payload)
    }

    /// 读取最新包含就绪规划状态的权威桌面快照。
    @MainActor
    private func currentAuthoritativeSnapshot() -> StateSnapshot {
        store.currentSnapshot()
    }

    /// 将验证通过的结构化草稿与互斥负载组装为新建或微调强类型小组件实例。
    func assembleWidgetInstance(
        verified: VerifiedWidgetDraft,
        prompt: String,
        existing: WidgetInstance?,
        grid: GridConfig = .defaultConfig,
        timestampMs: Int64,
        forcedId: String? = nil
    ) -> WidgetInstance {
        if let existing {
            return assembleTweakedWidget(
                verified: verified,
                prompt: prompt,
                existing: existing,
                timestampMs: timestampMs
            )
        }
        return assembleNewWidget(
            verified: verified,
            prompt: prompt,
            grid: grid,
            timestampMs: timestampMs,
            forcedId: forcedId
        )
    }

    /// 原地微调已有组件时保留其原坐标、锁态、插件绑定能力、创建时间与私有持久化状态。
    private func assembleTweakedWidget(
        verified: VerifiedWidgetDraft,
        prompt: String,
        existing: WidgetInstance,
        timestampMs: Int64
    ) -> WidgetInstance {
        let capabilities = AgentWidgetAssembler.mergedCapabilities(
            draft: verified.draft.capabilities,
            existing: existing
        )
        return WidgetInstance(
            id: existing.id,
            title: verified.draft.title,
            source: existing.source,
            status: existing.status,
            locked: existing.locked,
            sizeHint: existing.sizeHint,
            grid: existing.grid,
            priorityScore: existing.priorityScore,
            userPrompt: prompt,
            pluginId: existing.pluginId,
            capabilities: capabilities,
            state: existing.state,
            appearance: existing.appearance,
            version: existing.version + 1,
            createdAt: existing.createdAt,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: verified.payload
        )
    }

    /// 基于验证草稿建议尺寸或语义尺寸档位组装新建桌面小组件初始实例。
    private func assembleNewWidget(
        verified: VerifiedWidgetDraft,
        prompt: String,
        grid: GridConfig,
        timestampMs: Int64,
        forcedId: String?
    ) -> WidgetInstance {
        let dims = WidgetGridSize.resolveDimensions(
            preferredSize: verified.draft.preferredSize,
            sizeHint: verified.draft.sizeHint,
            in: grid
        )
        let gridRect = GridRect(x: 0, y: 0, w: dims.w, h: dims.h)
        let suffix = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
            .prefix(LLMConstants.generatedWidgetIdHexLength)
        let resolvedId = forcedId ?? "\(CoreConstants.generatedWidgetIdPrefix)\(suffix)"
        return WidgetInstance(
            id: resolvedId,
            title: verified.draft.title,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: LayoutSolver.inferredSizeHint(for: gridRect),
            grid: gridRect,
            priorityScore: CoreConstants.generatedWidgetDefaultPriority,
            userPrompt: prompt,
            capabilities: verified.draft.capabilities,
            state: [:],
            version: CoreConstants.generatedWidgetInitialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: verified.payload
        )
    }
}

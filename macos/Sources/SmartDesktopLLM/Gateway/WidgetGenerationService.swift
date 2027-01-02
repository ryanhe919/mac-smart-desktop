// 串联脱敏上下文、网关推理、沙箱审计与权威状态落库的一句话组件生成服务。
import Foundation
import OSLog
import SmartDesktopCore

/// 实现异步 widget.submitPrompt 全链路编排并实时发射规划器各阶段进度状态。
public final class WidgetGenerationService: WidgetPromptHandling, Sendable {
    let store: DesktopStateService
    let gateway: LLMGateway
    let promptBuilder: PromptTemplateBuilder
    let auditor: SandboxCodeAuditor
    let layoutSolver: LayoutSolver
    let clock: any ClockProtocol
    let visualVerifier: (any VisualVerifying)?
    let critiqueService: VisualCritiqueService
    let singleWidgetRefiner: SingleWidgetVisualRefiner
    let layoutDesignService: AILayoutDesignService
    let rustPluginGenerationService: RustPluginGenerationService?
    let diagnosticsRecorder: DiagnosticsRecorder?
    let logger = AppLogger.logger(for: .llm)

    /// 使用权威状态存储、大模型网关、提示词构建器、安全审计器及可选视觉审校与 Rust 插件生成依赖初始化生成服务。
    public init(
        store: DesktopStateService,
        gateway: LLMGateway,
        promptBuilder: PromptTemplateBuilder = PromptTemplateBuilder(),
        auditor: SandboxCodeAuditor = SandboxCodeAuditor(),
        clock: any ClockProtocol = SystemClock(),
        visualVerifier: (any VisualVerifying)? = nil,
        critiqueService: VisualCritiqueService? = nil,
        singleWidgetRefiner: SingleWidgetVisualRefiner? = nil,
        layoutDesignService: AILayoutDesignService? = nil,
        rustPluginGenerationService: RustPluginGenerationService? = nil,
        diagnosticsRecorder: DiagnosticsRecorder? = nil
    ) {
        self.store = store
        self.gateway = gateway
        self.promptBuilder = promptBuilder
        self.auditor = auditor
        let resolvedSolver = LayoutSolver()
        layoutSolver = resolvedSolver
        self.clock = clock
        self.visualVerifier = visualVerifier
        let resolvedCritique = critiqueService ?? VisualCritiqueService(
            gateway: gateway,
            visualVerifier: visualVerifier
        )
        self.critiqueService = resolvedCritique
        self.singleWidgetRefiner = singleWidgetRefiner ?? SingleWidgetVisualRefiner(
            gateway: gateway,
            visualVerifier: visualVerifier,
            critiqueService: resolvedCritique,
            promptBuilder: promptBuilder,
            auditor: auditor,
            layoutSolver: resolvedSolver,
            diagnosticsRecorder: diagnosticsRecorder,
            clock: clock
        )
        self.layoutDesignService = layoutDesignService ?? AILayoutDesignService(
            store: store,
            gateway: gateway,
            critiqueService: resolvedCritique,
            solver: resolvedSolver,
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
        if let routed = try await routeSpecializedIntentIfMatched(
            requestId: requestId,
            params: params,
            onStatus: onStatus
        ) {
            return routed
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
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw await reportPromptFailure(
                error,
                logPrefix: "Widget prompt generation failed",
                requestId: requestId,
                targetWidgetId: params.targetWidgetId,
                onStatus: onStatus
            )
        }
    }

    /// 识别并分流桌面整体排版、新建 Rust 插件与既有 Rust 插件增量编辑三类专职管线意图。
    private func routeSpecializedIntentIfMatched(
        requestId: String,
        params: WidgetSubmitPromptParams,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult? {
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
        return nil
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
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw await reportPromptFailure(
                error,
                logPrefix: "Rust plugin widget generation failed",
                requestId: requestId,
                targetWidgetId: nil,
                onStatus: onStatus
            )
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
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw await reportPromptFailure(
                error,
                logPrefix: "Rust plugin widget edit failed",
                requestId: requestId,
                targetWidgetId: widgetId,
                onStatus: onStatus
            )
        }
    }

    /// 将非取消异常规范化为领域错误、记录日志并向规划器广播错误状态后返回待抛出错误。
    func reportPromptFailure(
        _ error: any Error,
        logPrefix: String,
        requestId: String,
        targetWidgetId: String?,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async -> SmartDesktopError {
        let domainError = (error as? SmartDesktopError) ?? .internalError(error.localizedDescription)
        logger.error("\(logPrefix, privacy: .public): \(domainError.userMessage, privacy: .public)")
        await emitStatus(
            PlannerStatusPayload(
                state: .error,
                requestId: requestId,
                targetWidgetId: targetWidgetId,
                message: domainError.userMessage,
                errorCode: domainError.code
            ),
            onStatus: onStatus
        )
        return domainError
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
        let (snapshot, targetWidget, memories) = try await loadPromptInputs(targetWidgetId: params.targetWidgetId)
        try Task.checkCancellation()
        let context = WidgetPromptContext(
            userPrompt: params.prompt,
            targetWidget: targetWidget,
            snapshot: snapshot,
            userMemories: memories
        )
        let verified = try await generateInitialVerifiedDraft(
            requestId: requestId,
            targetWidgetId: params.targetWidgetId,
            context: context,
            onStatus: onStatus
        )
        let initialWidget = AgentWidgetAssembler.assemble(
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
        let outcome = try await verifyAndRefineWidgetIfEnabled(
            requestId: requestId,
            initialWidget: initialWidget,
            context: context,
            snapshot: snapshot,
            targetWidget: targetWidget,
            preferredGrid: resizeTarget,
            onStatus: onStatus
        )
        try Task.checkCancellation()
        guard outcome.accepted else {
            throw SingleWidgetVisualRefiner.makeVisualQualityRejectedError(for: outcome)
        }
        _ = try await persistGeneratedWidget(
            outcome.widget,
            isNew: targetWidget == nil,
            tweakResizeGrid: resizeTarget,
            allowMovingLocked: targetWidget?.locked ?? false
        )
        return await finishWidgetGeneration(requestId: requestId, outcome: outcome, onStatus: onStatus)
    }

    /// 调用大模型网关执行首轮组件草稿生成、静态安全审计并转发实时规划器进度事件。
    private func generateInitialVerifiedDraft(
        requestId: String,
        targetWidgetId: String?,
        context: WidgetPromptContext,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> VerifiedWidgetDraft {
        try await gateway.generateVerifiedDraft(
            context: context,
            promptBuilder: promptBuilder,
            auditor: auditor,
            auditedAtProvider: { [clock] in clock.nowTimestampMs() },
            onValidating: { [weak self] in
                await self?.emitGenerating(requestId: requestId, targetId: targetWidgetId, onStatus: onStatus)
            },
            deadlineMs: nil,
            onProgress: { [weak self] message in
                await self?.emitGenerating(
                    requestId: requestId,
                    targetId: targetWidgetId,
                    message: message,
                    onStatus: onStatus
                )
            }
        )
    }

    /// 发射单组件生成就绪状态并根据审校通过状态区分提示文案后返回最新权威状态快照。
    private func finishWidgetGeneration(
        requestId: String,
        outcome: SingleWidgetRefinementOutcome,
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
}

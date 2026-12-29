// 串联脱敏上下文、网关推理、沙箱审计与权威状态落库的一句话组件生成服务。
import Foundation
import OSLog
import SmartDesktopCore

/// 实现异步 widget.submitPrompt 全链路编排并实时发射规划器各阶段进度状态。
public final class WidgetGenerationService: WidgetPromptHandling, Sendable {
    private let store: any SnapshotStoring
    private let gateway: LLMGateway
    private let promptBuilder: PromptTemplateBuilder
    private let auditor: SandboxCodeAuditor
    private let clock: any ClockProtocol
    private let logger = AppLogger.logger(for: .llm)

    /// 使用权威状态存储、大模型网关、提示词构建器、安全审计器与时钟初始化生成服务。
    public init(
        store: any SnapshotStoring,
        gateway: LLMGateway,
        promptBuilder: PromptTemplateBuilder = PromptTemplateBuilder(),
        auditor: SandboxCodeAuditor = SandboxCodeAuditor(),
        clock: any ClockProtocol = SystemClock()
    ) {
        self.store = store
        self.gateway = gateway
        self.promptBuilder = promptBuilder
        self.auditor = auditor
        self.clock = clock
    }

    /// 异步执行新建或微调桌面小组件完整链路并返回更新后的权威状态快照。
    public func handlePrompt(
        requestId: String,
        params: WidgetSubmitPromptParams,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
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

    /// 串联上下文读取、模型生成审计、组件落位落盘与就绪事件推送主流程。
    private func runGenerationPipeline(
        requestId: String,
        params: WidgetSubmitPromptParams,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        let (snapshot, targetWidget) = try await loadPromptInputs(targetWidgetId: params.targetWidgetId)
        let context = WidgetPromptContext(userPrompt: params.prompt, targetWidget: targetWidget, snapshot: snapshot)
        let verified = try await gateway.generateVerifiedDraft(
            context: context,
            promptBuilder: promptBuilder,
            auditor: auditor,
            auditedAtProvider: { [clock] in clock.nowTimestampMs() },
            onValidating: { [weak self] in
                await self?.emitGenerating(requestId: requestId, targetId: params.targetWidgetId, onStatus: onStatus)
            }
        )
        let widget = assembleWidgetInstance(
            verified: verified,
            prompt: params.prompt,
            existing: targetWidget,
            timestampMs: clock.nowTimestampMs()
        )
        _ = try await persistGeneratedWidget(widget, isNew: targetWidget == nil)
        await emitStatus(
            PlannerStatusPayload(
                state: .ready,
                requestId: requestId,
                targetWidgetId: widget.id,
                message: LLMConstants.statusMessageReady
            ),
            onStatus: onStatus
        )
        return WidgetSubmitPromptResult(widgetId: widget.id, snapshot: await currentAuthoritativeSnapshot())
    }

    /// 发射进入生成与静态安全审计阶段的规划器状态事件。
    private func emitGenerating(
        requestId: String,
        targetId: String?,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async {
        let payload = PlannerStatusPayload(
            state: .generating,
            requestId: requestId,
            targetWidgetId: targetId,
            message: LLMConstants.statusMessageGenerating
        )
        await emitStatus(payload, onStatus: onStatus)
    }

    /// 在主线程读取当前桌面权威快照并校验可选微调目标组件存在性。
    @MainActor
    private func loadPromptInputs(targetWidgetId: String?) throws -> (StateSnapshot, WidgetInstance?) {
        let snapshot = store.currentSnapshot()
        guard let targetWidgetId else {
            return (snapshot, nil)
        }
        guard let target = store.widget(id: targetWidgetId) else {
            throw SmartDesktopError.widgetNotFound("Widget '\(targetWidgetId)' not found")
        }
        return (snapshot, target)
    }

    /// 在主线程提交新组件绕锁落位或既有组件原地微调并返回更新后的快照。
    @MainActor
    private func persistGeneratedWidget(_ widget: WidgetInstance, isNew: Bool) throws -> StateSnapshot {
        try store.upsertGeneratedWidget(widget, isNew: isNew)
    }

    /// 在主线程同步规划器最新状态至权威快照并回调外部事件推送器。
    @MainActor
    private func emitStatus(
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
    private func assembleWidgetInstance(
        verified: VerifiedWidgetDraft,
        prompt: String,
        existing: WidgetInstance?,
        timestampMs: Int64
    ) -> WidgetInstance {
        if let existing {
            return assembleTweakedWidget(
                verified: verified,
                prompt: prompt,
                existing: existing,
                timestampMs: timestampMs
            )
        }
        return assembleNewWidget(verified: verified, prompt: prompt, timestampMs: timestampMs)
    }

    /// 原地微调已有组件时保留其原坐标、锁态、创建时间与私有持久化状态。
    private func assembleTweakedWidget(
        verified: VerifiedWidgetDraft,
        prompt: String,
        existing: WidgetInstance,
        timestampMs: Int64
    ) -> WidgetInstance {
        WidgetInstance(
            id: existing.id,
            title: verified.draft.title,
            source: existing.source,
            status: existing.status,
            locked: existing.locked,
            sizeHint: existing.sizeHint,
            grid: existing.grid,
            priorityScore: existing.priorityScore,
            userPrompt: prompt,
            capabilities: verified.draft.capabilities,
            state: existing.state,
            version: existing.version + 1,
            createdAt: existing.createdAt,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: verified.payload
        )
    }

    /// 基于验证草稿与语义尺寸档位组装新建桌面小组件初始实例。
    private func assembleNewWidget(
        verified: VerifiedWidgetDraft,
        prompt: String,
        timestampMs: Int64
    ) -> WidgetInstance {
        let dims = LayoutSolver.dimensions(for: verified.draft.sizeHint)
        let suffix = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
            .prefix(LLMConstants.generatedWidgetIdHexLength)
        return WidgetInstance(
            id: "\(CoreConstants.generatedWidgetIdPrefix)\(suffix)",
            title: verified.draft.title,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: verified.draft.sizeHint,
            grid: GridRect(x: 0, y: 0, w: dims.w, h: dims.h),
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

// 统一承载 Smart Prompt Bar 与对话 Agent 的 AI 自动编写、双审计、编译与落位 Rust 插件小组件服务。
import Foundation
import OSLog
import SmartDesktopCore

/// 封装通过双层静态审计的草稿、沙箱元数据与规范清单。
private struct AuditedPluginDraft {
    let draft: RustPluginGenerationDraft
    let manifest: RustPluginManifest
    let capabilities: WidgetCapabilities
    let sandboxMetadata: SandboxMetadata
}

/// 封装单次 Rust 插件生成闭环共享的请求标识、预算截止时间与双通道进度回调。
private struct PluginGenerationRunContext: Sendable {
    let requestId: String?
    let localDeadlineMs: Int64
    let gatewayDeadlineMs: Int64?
    let onStatus: (@MainActor @Sendable (PlannerStatusPayload) -> Void)?
    let onProgress: (@Sendable (String) async -> Void)?
}

/// 统一执行工具链探测、AI 双端代码生成、双静态审计自修正、rustc 编译自修正与桌面落位的专职服务。
public final class RustPluginGenerationService: Sendable {
    private let store: any SnapshotStoring
    private let gateway: LLMGateway
    private let compiler: any RustPluginCompiling
    private let host: any RustPluginHosting
    private let rustAuditor: RustCodeAuditor
    private let sandboxAuditor: SandboxCodeAuditor
    private let redactor: PrivacyRedactor
    private let autoApproveEnabled: @Sendable () async -> Bool
    private let clock: any ClockProtocol
    private let maxAuditRetries: Int
    private let maxCompileRetries: Int
    private let logger = AppLogger.logger(for: .llm)

    /// 使用权威存储、大模型网关、可注入编译器与插件宿主、双审计器及自动批准策略初始化服务。
    public init(
        store: any SnapshotStoring,
        gateway: LLMGateway,
        compiler: any RustPluginCompiling,
        host: any RustPluginHosting,
        rustAuditor: RustCodeAuditor = RustCodeAuditor(),
        sandboxAuditor: SandboxCodeAuditor = SandboxCodeAuditor(),
        redactor: PrivacyRedactor = PrivacyRedactor(),
        autoApproveEnabled: @escaping @Sendable () async -> Bool = { false },
        clock: any ClockProtocol = SystemClock(),
        maxAuditRetries: Int = LLMConstants.rustPluginMaxAuditRetryCount,
        maxCompileRetries: Int = LLMConstants.rustPluginMaxCompileRetryCount
    ) {
        self.store = store
        self.gateway = gateway
        self.compiler = compiler
        self.host = host
        self.rustAuditor = rustAuditor
        self.sandboxAuditor = sandboxAuditor
        self.redactor = redactor
        self.autoApproveEnabled = autoApproveEnabled
        self.clock = clock
        self.maxAuditRetries = max(0, maxAuditRetries)
        self.maxCompileRetries = max(0, maxCompileRetries)
    }

    /// 执行完整 AI 编写、双层审计自修正、本机编译自修正、按配置注册与避锁桌面落位闭环。
    public func generateAndInstall(
        prompt: String,
        requestId: String? = nil,
        preferredGrid: GridRect? = nil,
        deadlineMs: Int64? = nil,
        onStatus: (@MainActor @Sendable (PlannerStatusPayload) -> Void)? = nil,
        onProgress: (@Sendable (String) async -> Void)? = nil
    ) async throws -> RustPluginGenerationResult {
        let toolchain = await compiler.detectToolchain()
        guard toolchain.available else {
            throw SmartDesktopError.rustToolchainMissing(
                "本机未安装 Rust 工具链，请先安装后再生成 Rust 插件：\(toolchain.installHint)"
            )
        }
        let deadlines = await resolveEffectiveDeadlines(externalDeadlineMs: deadlineMs)
        let runContext = PluginGenerationRunContext(
            requestId: requestId,
            localDeadlineMs: deadlines.localMs,
            gatewayDeadlineMs: deadlines.gatewayMs,
            onStatus: onStatus,
            onProgress: onProgress
        )
        await emitProgress(
            state: .thinking,
            message: LLMConstants.rustPluginStatusThinking,
            runContext: runContext
        )
        let (audited, compileOutput) = try await generateAuditAndCompile(prompt: prompt, runContext: runContext)
        let autoApprove = await autoApproveEnabled()
        let pluginSummary = try await host.registerCompiledPlugin(compileOutput, autoApprove: autoApprove)
        let allPlugins = await host.listPlugins()
        let widget = buildSandboxWidget(audited: audited, prompt: prompt, timestampMs: clock.nowTimestampMs())
        let snapshot = try await persistPluginAndWidget(
            widget: widget,
            preferredGrid: preferredGrid,
            plugins: allPlugins,
            toolchain: toolchain
        )
        let readyMessage = autoApprove
            ? LLMConstants.rustPluginStatusAutoApprovedReady
            : LLMConstants.rustPluginStatusPendingReady
        await emitProgress(
            state: .ready,
            targetWidgetId: widget.id,
            message: readyMessage,
            runContext: runContext
        )
        let finalWidget = snapshot.widgets.first { $0.id == widget.id } ?? widget
        return RustPluginGenerationResult(
            plugin: pluginSummary,
            widget: finalWidget,
            snapshot: snapshot,
            autoApproved: autoApprove
        )
    }

    /// 执行「双静态审计自修正 + 编译 stderr 反馈自修正」闭环并在预算不足时提前收敛。
    private func generateAuditAndCompile(
        prompt: String,
        runContext: PluginGenerationRunContext
    ) async throws -> (AuditedPluginDraft, RustPluginCompileOutput) {
        var feedback: String?
        var lastCompileError = "Rust 插件编译失败"

        for compileAttempt in 0 ... maxCompileRetries {
            if compileAttempt > 0 {
                try await prepareCompileRetry(
                    attempt: compileAttempt,
                    lastCompileError: lastCompileError,
                    runContext: runContext
                )
            }
            let audited = try await generateAndAuditDraft(
                prompt: prompt,
                initialFeedback: feedback,
                runContext: runContext
            )
            guard await hasRemainingBudget(runContext: runContext) else {
                throw SmartDesktopError.llmUnavailable(LLMConstants.rustPluginStatusBudgetExceeded)
            }
            await emitProgress(
                state: .generating,
                message: LLMConstants.rustPluginStatusCompiling,
                runContext: runContext
            )
            let compileRequest = RustPluginCompileRequest(
                manifest: audited.manifest,
                rustSource: audited.draft.rustSource
            )
            do {
                let output = try await compiler.compile(compileRequest)
                return (audited, output)
            } catch let error as SmartDesktopError where error.code == .pluginCompileFailed {
                lastCompileError = error.userMessage
                logger.warning("Rust plugin compile failed (attempt \(compileAttempt + 1)): \(lastCompileError, privacy: .public)")
                if compileAttempt < maxCompileRetries {
                    feedback = "Previous rustc compilation failed. Fix ALL compiler errors in rustSource while keeping the code std-only and safe:\n\(lastCompileError)"
                }
            }
        }
        throw SmartDesktopError.pluginCompileFailed(lastCompileError)
    }

    /// 最多执行两轮带违规反馈自修正的 Rust + 沙箱双层静态安全审计并在预算不足时提前收敛。
    private func generateAndAuditDraft(
        prompt: String,
        initialFeedback: String?,
        runContext: PluginGenerationRunContext
    ) async throws -> AuditedPluginDraft {
        var currentFeedback = initialFeedback
        var lastAuditReason = "Rust 插件未通过静态安全审计"

        for auditAttempt in 0 ... maxAuditRetries {
            if auditAttempt > 0 {
                try await prepareAuditRetry(
                    attempt: auditAttempt,
                    lastAuditReason: lastAuditReason,
                    runContext: runContext
                )
            }
            let request = buildGenerationRequest(prompt: prompt, retryFeedback: currentFeedback)
            let response = try await gateway.complete(request, deadlineMs: runContext.gatewayDeadlineMs)
            await emitProgress(
                state: .generating,
                message: LLMConstants.rustPluginStatusAuditing,
                runContext: runContext
            )
            switch verifyAndAuditDraft(rawOutput: response.content) {
            case let .success(audited):
                return audited
            case let .failure(failure):
                lastAuditReason = failure.message
                logger.warning("Rust plugin audit failed (attempt \(auditAttempt + 1)): \(failure.message, privacy: .public)")
                if auditAttempt < maxAuditRetries {
                    currentFeedback = "Previous output failed JSON validation or static security audit. Fix ALL issues below:\n\(failure.message)"
                }
            }
        }
        throw SmartDesktopError.pluginAuditFailed(lastAuditReason)
    }

    /// 在进入审计自修正重试前核查剩余预算并推送重试进度心跳。
    private func prepareAuditRetry(
        attempt: Int,
        lastAuditReason: String,
        runContext: PluginGenerationRunContext
    ) async throws {
        guard await hasRemainingBudget(runContext: runContext) else {
            throw SmartDesktopError.pluginAuditFailed(
                "\(lastAuditReason)（\(LLMConstants.rustPluginStatusBudgetExceeded)）"
            )
        }
        let message = String(format: LLMConstants.rustPluginStatusAuditRetryingFormat, attempt, maxAuditRetries)
        await emitProgress(state: .generating, message: message, runContext: runContext)
    }

    /// 在进入编译失败自修正重试前核查剩余预算并推送修复进度心跳。
    private func prepareCompileRetry(
        attempt: Int,
        lastCompileError: String,
        runContext: PluginGenerationRunContext
    ) async throws {
        guard await hasRemainingBudget(runContext: runContext) else {
            throw SmartDesktopError.pluginCompileFailed(
                "\(lastCompileError)（\(LLMConstants.rustPluginStatusBudgetExceeded)）"
            )
        }
        let message = String(format: LLMConstants.rustPluginStatusCompileRetryingFormat, attempt, maxCompileRetries)
        await emitProgress(state: .generating, message: message, runContext: runContext)
    }

    /// 取服务自身总预算与可选外部截止时间的较早者并换算至网关时钟坐标系。
    private func resolveEffectiveDeadlines(externalDeadlineMs: Int64?) async -> (localMs: Int64, gatewayMs: Int64?) {
        let budgetMs = Int64(
            (LLMConstants.rustPluginGenerationBudgetSeconds * CoreConstants.millisecondsPerSecond).rounded()
        )
        let serviceDeadlineMs = clock.nowTimestampMs() + budgetMs
        let localDeadlineMs = externalDeadlineMs.map { min(serviceDeadlineMs, $0) } ?? serviceDeadlineMs
        let gatewayDeadlineMs = await gateway.resolvedDeadlineMs(from: localDeadlineMs, localClock: clock)
        return (localDeadlineMs, gatewayDeadlineMs)
    }

    /// 核查服务本地时钟与网关时钟是否均保留足够的继续执行预算秒数。
    private func hasRemainingBudget(runContext: PluginGenerationRunContext) async -> Bool {
        let remainingMs = runContext.localDeadlineMs - clock.nowTimestampMs()
        let remainingSeconds = TimeInterval(remainingMs) / CoreConstants.millisecondsPerSecond
        guard remainingSeconds >= LLMConstants.minProviderFallbackRemainingSeconds else {
            return false
        }
        return await gateway.hasRemainingBudget(until: runContext.gatewayDeadlineMs)
    }

    /// 在单一边界解码模型草稿并同步执行 RustCodeAuditor 与 SandboxCodeAuditor 双审计。
    private func verifyAndAuditDraft(rawOutput: String) -> Result<AuditedPluginDraft, AuditFailure> {
        let draft: RustPluginGenerationDraft
        do {
            draft = try RustPluginGenerationDraft.decodeAndValidate(from: rawOutput)
        } catch let error as SmartDesktopError {
            return .failure(AuditFailure(message: error.userMessage))
        } catch {
            return .failure(AuditFailure(message: error.localizedDescription))
        }
        let manifest = draft.makeManifest()
        let rustAudit = rustAuditor.audit(source: draft.rustSource, permissions: manifest.permissions)
        let capabilities = buildWidgetCapabilities(from: draft, manifest: manifest)
        let sandboxAudit = sandboxAuditor.audit(
            html: draft.html,
            capabilities: capabilities,
            auditedAtMs: clock.nowTimestampMs()
        )
        var feedbackParts: [String] = []
        if !rustAudit.passed {
            feedbackParts.append("RustCodeAuditor violations:\n\(rustAudit.feedbackSummary)")
        }
        if !sandboxAudit.passed {
            feedbackParts.append("SandboxCodeAuditor violations:\n\(sandboxAudit.feedbackSummary)")
        }
        guard feedbackParts.isEmpty, let metadata = sandboxAudit.metadata else {
            return .failure(AuditFailure(message: feedbackParts.joined(separator: "\n\n")))
        }
        return .success(AuditedPluginDraft(
            draft: draft,
            manifest: manifest,
            capabilities: capabilities,
            sandboxMetadata: metadata
        ))
    }

    /// 构造发往 LLMGateway(.rustPluginCodeGen) 的脱敏结构化生成请求。
    private func buildGenerationRequest(prompt: String, retryFeedback: String?) -> LLMRequest {
        let sanitizedPrompt = redactor.redactText(prompt)
        var sections = ["User request for a custom Rust telemetry plugin + Liquid Glass widget:\n\(sanitizedPrompt)"]
        if let retryFeedback, !retryFeedback.isEmpty {
            sections.append(retryFeedback)
        }
        return LLMRequest(
            taskKind: .rustPluginCodeGen,
            systemPrompt: LLMConstants.rustPluginSystemPrompt,
            userPrompt: sections.joined(separator: "\n\n"),
            jsonSchema: LLMConstants.rustPluginGenerationJSONSchema,
            timeoutSeconds: LLMConstants.rustPluginCodeGenTimeoutSeconds
        )
    }

    /// 组装绑定 pluginId 与 pluginSubscriptions 的沙箱桌面小组件实例。
    private func buildSandboxWidget(
        audited: AuditedPluginDraft,
        prompt: String,
        timestampMs: Int64
    ) -> WidgetInstance {
        let dims = LayoutSolver.dimensions(for: audited.draft.sizeHint)
        let suffix = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
            .prefix(LLMConstants.generatedWidgetIdHexLength)
        let widgetId = "\(CoreConstants.generatedWidgetIdPrefix)\(suffix)"
        let title = String(
            audited.draft.widgetTitle
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(LLMConstants.maxWidgetTitleLength)
        )
        return WidgetInstance(
            id: widgetId,
            title: title,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: audited.draft.sizeHint,
            grid: GridRect(x: 0, y: 0, w: dims.w, h: dims.h),
            priorityScore: CoreConstants.generatedWidgetDefaultPriority,
            userPrompt: prompt,
            pluginId: audited.manifest.id,
            capabilities: audited.capabilities,
            state: [:],
            version: CoreConstants.generatedWidgetInitialVersion,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .sandbox(audited.sandboxMetadata)
        )
    }

    /// 按序去重构建允许组合内置信号、安全动作与组件私有存储的复合能力声明。
    private func buildWidgetCapabilities(
        from draft: RustPluginGenerationDraft,
        manifest: RustPluginManifest
    ) -> WidgetCapabilities {
        var seenTopics: Set<SignalTopic> = []
        let uniqueSubs = (draft.subscriptions ?? []).filter { seenTopics.insert($0).inserted }
        var seenActions: Set<ActionType> = []
        let uniqueActions = (draft.actions ?? []).filter { seenActions.insert($0).inserted }
        return WidgetCapabilities(
            subscriptions: uniqueSubs,
            pluginSubscriptions: manifest.topics,
            actions: uniqueActions,
            storage: draft.storage ?? false
        )
    }

    /// 在主线程同步插件列表并以首选网格直接局部重排落位新组件避免多余驱逐。
    @MainActor
    private func persistPluginAndWidget(
        widget: WidgetInstance,
        preferredGrid: GridRect?,
        plugins: [RustPluginSummary],
        toolchain: RustToolchainStatus
    ) throws -> StateSnapshot {
        _ = store.updatePluginState(plugins: plugins, rustToolchain: toolchain)
        let grid = store.currentSnapshot().grid
        let validPreferred = Self.validatedPreferredGrid(preferredGrid, in: grid)
        return try store.upsertGeneratedWidget(widget, isNew: true, preferredGrid: validPreferred)
    }

    /// 校验可选首选网格边界与最小尺寸合法性，非法时返回空值交由默认求解器落位。
    private static func validatedPreferredGrid(_ rect: GridRect?, in grid: GridConfig) -> GridRect? {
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
    private func emitProgress(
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

/// 封装双层静态审计失败原因的内部轻量错误载体。
private struct AuditFailure: Error {
    let message: String
}

// 统一承载 Smart Prompt Bar 与对话 Agent 的契约先行 Rust 插件 AI 编写、三层守卫、编译修复与实景视觉门禁服务。
import Foundation
import OSLog
import SmartDesktopCore

/// 封装通过跨端契约校验与双层静态安全审计的草稿、沙箱元数据与规范清单。
struct AuditedPluginDraft: Sendable {
    let draft: RustPluginGenerationDraft
    let manifest: RustPluginManifest
    let capabilities: WidgetCapabilities
    let sandboxMetadata: SandboxMetadata
}

/// 封装单次 Rust 插件生成闭环共享的请求标识、起始时刻、预算截止时间与双通道进度回调。
struct PluginGenerationRunContext: Sendable {
    let requestId: String?
    let startedAtMs: Int64
    let localDeadlineMs: Int64
    let gatewayDeadlineMs: Int64?
    let onStatus: (@MainActor @Sendable (PlannerStatusPayload) -> Void)?
    let onProgress: (@Sendable (String) async -> Void)?
}

/// 封装跨端契约或静态安全审计失败原因的内部轻量错误载体。
struct AuditFailure: Error {
    let message: String
}

/// 统一执行工具链探测、蓝图注入、契约先行生成、三层静态守卫、锁 HTML 仅修 Rust 编译修复与可选实景视觉门禁的服务。
public final class RustPluginGenerationService: Sendable {
    let store: any SnapshotStoring
    let gateway: LLMGateway
    let compiler: any RustPluginCompiling
    let host: any RustPluginHosting
    let rustAuditor: RustCodeAuditor
    let sandboxAuditor: SandboxCodeAuditor
    let crossContractVerifier: CrossContractVerifier
    let redactor: PrivacyRedactor
    let autoApproveEnabled: @Sendable () async -> Bool
    let clock: any ClockProtocol
    let maxAuditRetries: Int
    let maxCompileRetries: Int
    let visualRefiner: SingleWidgetVisualRefiner?
    let logger = AppLogger.logger(for: .llm)

    /// 使用权威存储、大模型网关、可注入编译器与宿主、三层守卫及可选实景视觉精修引擎初始化服务。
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
        maxCompileRetries: Int = LLMConstants.rustPluginMaxCompileRetryCount,
        crossContractVerifier: CrossContractVerifier = CrossContractVerifier(),
        visualRefiner: SingleWidgetVisualRefiner? = nil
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
        self.crossContractVerifier = crossContractVerifier
        self.visualRefiner = visualRefiner
    }

    /// 执行工具链探测、契约先行生成、静态三层守卫、增量编译修复、可选实景视觉门禁、注册与落位闭环。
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
            startedAtMs: clock.nowTimestampMs(),
            localDeadlineMs: deadlines.localMs,
            gatewayDeadlineMs: deadlines.gatewayMs,
            onStatus: onStatus,
            onProgress: onProgress
        )
        await emitProgress(state: .thinking, message: LLMConstants.rustPluginStatusThinking, runContext: runContext)
        let (audited, compileOutput) = try await generateAuditAndCompile(prompt: prompt, runContext: runContext)
        let initialWidget = buildSandboxWidget(audited: audited, prompt: prompt, timestampMs: clock.nowTimestampMs())
        let verifiedWidget = try await runVisualGateIfEnabled(
            initialWidget: initialWidget,
            audited: audited,
            compileOutput: compileOutput,
            prompt: prompt,
            preferredGrid: preferredGrid,
            runContext: runContext
        )
        return try await registerAndPersistResult(
            widget: verifiedWidget,
            compileOutput: compileOutput,
            preferredGrid: preferredGrid,
            toolchain: toolchain,
            runContext: runContext
        )
    }

    /// 在通过编译与视觉门禁后注册插件、写入桌面权威状态并推送就绪进度事件。
    private func registerAndPersistResult(
        widget: WidgetInstance,
        compileOutput: RustPluginCompileOutput,
        preferredGrid: GridRect?,
        toolchain: RustToolchainStatus,
        runContext: PluginGenerationRunContext
    ) async throws -> RustPluginGenerationResult {
        let autoApprove = await autoApproveEnabled()
        let pluginSummary = try await host.registerCompiledPlugin(compileOutput, autoApprove: autoApprove)
        let allPlugins = await host.listPlugins()
        let snapshot = try await persistPluginAndWidget(
            widget: widget,
            preferredGrid: preferredGrid,
            plugins: allPlugins,
            toolchain: toolchain
        )
        let readyMessage = autoApprove
            ? LLMConstants.rustPluginStatusAutoApprovedReady
            : LLMConstants.rustPluginStatusPendingReady
        await emitProgress(state: .ready, targetWidgetId: widget.id, message: readyMessage, runContext: runContext)
        let finalWidget = snapshot.widgets.first { $0.id == widget.id } ?? widget
        return RustPluginGenerationResult(
            plugin: pluginSummary,
            widget: finalWidget,
            snapshot: snapshot,
            autoApproved: autoApprove
        )
    }

    /// 最多执行两轮带精准反馈自修正的跨端契约、词法 Rust 与升级沙箱三层静态守卫。
    func generateAndAuditDraft(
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
                AppLogger.warning(category: .llm, "Rust plugin audit failed (attempt \(auditAttempt + 1))", detail: failure.message)
                if auditAttempt < maxAuditRetries {
                    currentFeedback = "Previous output failed contract validation or static security audit. Fix ALL issues below:\n\(failure.message)"
                }
            }
        }
        throw SmartDesktopError.pluginAuditFailed(lastAuditReason)
    }

    /// 在进入审计自修正重试前核查剩余预算并推送重试进度心跳。
    func prepareAuditRetry(
        attempt: Int,
        lastAuditReason: String,
        runContext: PluginGenerationRunContext
    ) async throws {
        guard await hasRemainingBudget(runContext: runContext) else {
            AppLogger.warning(category: .llm, "Rust plugin audit retry skipped due to low time budget", detail: "attempt=\(attempt) \(lastAuditReason)")
            throw SmartDesktopError.pluginAuditFailed(
                "\(lastAuditReason)（\(LLMConstants.rustPluginStatusBudgetExceeded)）"
            )
        }
        let message = String(format: LLMConstants.rustPluginStatusAuditRetryingFormat, attempt, maxAuditRetries)
        await emitProgress(state: .generating, message: message, runContext: runContext)
    }

    /// 在进入编译失败自修正重试前核查剩余预算并推送修复进度心跳。
    func prepareCompileRetry(
        attempt: Int,
        lastCompileError: String,
        runContext: PluginGenerationRunContext
    ) async throws {
        guard await hasRemainingBudget(runContext: runContext) else {
            AppLogger.warning(category: .llm, "Rust plugin compile retry skipped due to low time budget", detail: "attempt=\(attempt) \(lastCompileError)")
            throw SmartDesktopError.pluginCompileFailed(
                "\(lastCompileError)（\(LLMConstants.rustPluginStatusBudgetExceeded)）"
            )
        }
        let message = String(format: LLMConstants.rustPluginStatusCompileRetryingFormat, attempt, maxCompileRetries)
        await emitProgress(state: .generating, message: message, runContext: runContext)
    }

    /// 取服务自身总预算与可选外部截止时间的较早者并换算至网关时钟坐标系。
    func resolveEffectiveDeadlines(externalDeadlineMs: Int64?) async -> (localMs: Int64, gatewayMs: Int64?) {
        let budgetMs = Int64(
            (LLMConstants.rustPluginGenerationBudgetSeconds * CoreConstants.millisecondsPerSecond).rounded()
        )
        let serviceDeadlineMs = clock.nowTimestampMs() + budgetMs
        let localDeadlineMs = externalDeadlineMs.map { min(serviceDeadlineMs, $0) } ?? serviceDeadlineMs
        let gatewayDeadlineMs = await gateway.resolvedDeadlineMs(from: localDeadlineMs, localClock: clock)
        return (localDeadlineMs, gatewayDeadlineMs)
    }

    /// 核查服务本地时钟与网关时钟是否均保留足够的继续执行预算秒数。
    func hasRemainingBudget(runContext: PluginGenerationRunContext) async -> Bool {
        let remainingMs = runContext.localDeadlineMs - clock.nowTimestampMs()
        let remainingSeconds = TimeInterval(remainingMs) / CoreConstants.millisecondsPerSecond
        guard remainingSeconds >= LLMConstants.minProviderFallbackRemainingSeconds else {
            return false
        }
        return await gateway.hasRemainingBudget(until: runContext.gatewayDeadlineMs)
    }

    /// 核查服务本地时钟是否仍保留足够执行单次本机 rustc 编译的最小剩余预算秒数。
    func hasRemainingLocalCompileBudget(runContext: PluginGenerationRunContext) -> Bool {
        let remainingMs = runContext.localDeadlineMs - clock.nowTimestampMs()
        let remainingSeconds = TimeInterval(remainingMs) / CoreConstants.millisecondsPerSecond
        return remainingSeconds >= LLMConstants.rustPluginMinLocalCompileRemainingSeconds
    }

    /// 在单一边界解码模型草稿并转交三层静态守卫核验。
    func verifyAndAuditDraft(
        rawOutput: String,
        lockedPluginId: String? = nil
    ) -> Result<AuditedPluginDraft, AuditFailure> {
        let draft: RustPluginGenerationDraft
        do {
            draft = try RustPluginGenerationDraft.decodeAndValidate(from: rawOutput)
        } catch let error as SmartDesktopError {
            return .failure(AuditFailure(message: error.userMessage))
        } catch {
            return .failure(AuditFailure(message: error.localizedDescription))
        }
        return auditDecodedDraft(draft, lockedPluginId: lockedPluginId)
    }

    /// 对已解码草稿执行锁定标识核查、既有清单元数据保留与跨端契约、词法 Rust、沙箱三层静态守卫。
    func auditDecodedDraft(
        _ draft: RustPluginGenerationDraft,
        lockedPluginId: String? = nil,
        preserving existingManifest: RustPluginManifest? = nil
    ) -> Result<AuditedPluginDraft, AuditFailure> {
        let manifest = draft.makeManifest(preserving: existingManifest)
        let capabilities = buildWidgetCapabilities(from: draft, manifest: manifest)
        let contractResult = crossContractVerifier.verify(draft: draft, manifest: manifest, capabilities: capabilities)
        let rustAudit = rustAuditor.audit(source: draft.rustSource, permissions: manifest.permissions)
        let sandboxAudit = sandboxAuditor.audit(html: draft.html, capabilities: capabilities, auditedAtMs: clock.nowTimestampMs())
        var feedbackParts: [String] = []
        if let lockedPluginId, draft.pluginId != lockedPluginId {
            feedbackParts.append(
                "Locked pluginId violation: pluginId MUST remain '\(lockedPluginId)' for in-place editing "
                    + "(got '\(draft.pluginId)'); keep all topics under 'plugin.\(lockedPluginId).<metric>'."
            )
        }
        if !contractResult.passed {
            feedbackParts.append("CrossContractVerifier violations:\n\(contractResult.feedbackSummary)")
        }
        if !rustAudit.passed {
            feedbackParts.append("RustCodeAuditor violations:\n\(rustAudit.feedbackSummary)")
        }
        if !sandboxAudit.passed {
            feedbackParts.append("SandboxCodeAuditor violations:\n\(sandboxAudit.feedbackSummary)")
        }
        guard feedbackParts.isEmpty, let metadata = sandboxAudit.metadata else {
            return .failure(AuditFailure(message: feedbackParts.joined(separator: "\n\n")))
        }
        return .success(AuditedPluginDraft(draft: draft, manifest: manifest, capabilities: capabilities, sandboxMetadata: metadata))
    }

    /// 构造注入单一命中 1-Shot 黄金蓝图的脱敏结构化生成请求。
    private func buildGenerationRequest(prompt: String, retryFeedback: String?) -> LLMRequest {
        let sanitizedPrompt = redactor.redactText(prompt)
        let archetype = RustPluginArchetypes.select(for: sanitizedPrompt)
        var sections = [
            "User request for a custom Rust telemetry plugin + Liquid Glass widget:\n\(sanitizedPrompt)",
            RustPluginArchetypes.formatPromptSection(for: archetype),
        ]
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

    /// 按序去重构建允许组合内置信号、插件主题、双向指令白名单、安全动作与组件私有存储的复合能力声明。
    private func buildWidgetCapabilities(
        from draft: RustPluginGenerationDraft,
        manifest: RustPluginManifest
    ) -> WidgetCapabilities {
        var seenTopics: Set<SignalTopic> = []
        let uniqueSubs = (draft.subscriptions ?? []).filter { seenTopics.insert($0).inserted }
        var seenActions: Set<ActionType> = []
        let uniqueActions = (draft.actions ?? []).filter { seenActions.insert($0).inserted }
        var seenCommands: Set<String> = []
        let uniqueCommands = (manifest.commands ?? [])
            .map(\.name)
            .filter { seenCommands.insert($0).inserted }
        return WidgetCapabilities(
            subscriptions: uniqueSubs,
            pluginSubscriptions: manifest.topics,
            pluginCommands: uniqueCommands,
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

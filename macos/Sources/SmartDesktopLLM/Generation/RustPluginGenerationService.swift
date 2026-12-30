// 统一承载 Smart Prompt Bar 与对话 Agent 的 AI 自动编写、双审计、编译与落位 Rust 插件小组件服务。
import Foundation
import OSLog
import SmartDesktopCore

/// 映射大模型生成的 Rust 采集源码与配套液态玻璃沙箱组件结构化草稿模型。
public struct RustPluginGenerationDraft: Codable, Sendable, Equatable {
    public let pluginId: String
    public let name: String
    public let description: String
    public let topics: [String]
    public let permissions: PluginPermissions
    public let intervalMs: Int
    public let rustSource: String
    public let widgetTitle: String
    public let sizeHint: SizeHint
    public let html: String

    /// 在单一信任边界剥离代码围栏、解码并校验全部必填字段与主题命名空间合法性。
    public static func decodeAndValidate(from rawOutput: String) throws -> RustPluginGenerationDraft {
        let jsonText = LLMProviderSupport.extractJSONObject(from: rawOutput)
        let decoded: RustPluginGenerationDraft
        do {
            decoded = try JSONDecoder().decode(RustPluginGenerationDraft.self, from: Data(jsonText.utf8))
        } catch {
            throw SmartDesktopError.llmInvalidOutput("Invalid Rust plugin draft JSON: \(error.localizedDescription)")
        }
        try validate(decoded)
        return decoded
    }

    /// 校验插件标识、名称、简介、归属主题列表、采样间隔与非空源码及前端 HTML。
    private static func validate(_ draft: RustPluginGenerationDraft) throws {
        guard PluginSignalTopicValidator.isValidPluginId(draft.pluginId) else {
            throw SmartDesktopError.llmInvalidOutput("Invalid pluginId '\(draft.pluginId)'")
        }
        guard !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !draft.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !draft.widgetTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Rust plugin draft requires non-empty name, description, and widgetTitle")
        }
        guard !draft.topics.isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Rust plugin draft requires at least one topic")
        }
        for topic in draft.topics {
            guard PluginSignalTopicValidator.isTopic(topic, ownedBy: draft.pluginId) else {
                throw SmartDesktopError.llmInvalidOutput(
                    "Topic '\(topic)' must match 'plugin.\(draft.pluginId).<metric>'"
                )
            }
        }
        guard !draft.rustSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !draft.html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Rust plugin draft requires non-empty rustSource and html")
        }
    }

    /// 转换为标准化 RustPluginManifest 静态元数据清单模型。
    public func makeManifest() -> RustPluginManifest {
        let clampedInterval = min(
            CoreConstants.pluginMaxIntervalMs,
            max(CoreConstants.pluginMinIntervalMs, intervalMs)
        )
        let boundedName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CoreConstants.pluginMaxNameLength))
        let boundedDesc = String(description.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CoreConstants.pluginMaxDescriptionLength))
        var seen: Set<String> = []
        let uniqueTopics = topics.filter { seen.insert($0).inserted }
        return RustPluginManifest(
            id: pluginId,
            name: boundedName,
            description: boundedDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: uniqueTopics,
            permissions: permissions,
            intervalMs: clampedInterval
        )
    }
}

/// 封装 AI 编写编译 Rust 插件并落位桌面小组件后的完整交付结果。
public struct RustPluginGenerationResult: Sendable, Equatable {
    public let plugin: RustPluginSummary
    public let widget: WidgetInstance
    public let snapshot: StateSnapshot
    public let autoApproved: Bool

    /// 使用注册插件摘要、落位组件、最新权威快照与自动批准标志初始化生成结果。
    public init(
        plugin: RustPluginSummary,
        widget: WidgetInstance,
        snapshot: StateSnapshot,
        autoApproved: Bool
    ) {
        self.plugin = plugin
        self.widget = widget
        self.snapshot = snapshot
        self.autoApproved = autoApproved
    }
}

/// 封装通过双层静态审计的草稿、沙箱元数据与规范清单。
private struct AuditedPluginDraft {
    let draft: RustPluginGenerationDraft
    let manifest: RustPluginManifest
    let capabilities: WidgetCapabilities
    let sandboxMetadata: SandboxMetadata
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
        onStatus: (@MainActor @Sendable (PlannerStatusPayload) -> Void)? = nil
    ) async throws -> RustPluginGenerationResult {
        let toolchain = await compiler.detectToolchain()
        guard toolchain.available else {
            throw SmartDesktopError.rustToolchainMissing(
                "本机未安装 Rust 工具链，请先安装后再生成 Rust 插件：\(toolchain.installHint)"
            )
        }
        await emitStatus(
            state: .thinking,
            requestId: requestId,
            message: LLMConstants.rustPluginStatusThinking,
            onStatus: onStatus
        )
        let (audited, compileOutput) = try await generateAuditAndCompile(
            prompt: prompt,
            requestId: requestId,
            onStatus: onStatus
        )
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
        await emitStatus(
            state: .ready,
            requestId: requestId,
            targetWidgetId: widget.id,
            message: readyMessage,
            onStatus: onStatus
        )
        let finalWidget = snapshot.widgets.first { $0.id == widget.id } ?? widget
        return RustPluginGenerationResult(
            plugin: pluginSummary,
            widget: finalWidget,
            snapshot: snapshot,
            autoApproved: autoApprove
        )
    }

    /// 执行「双静态审计自修正 + 编译 stderr 反馈自修正」闭环并产出可注册编译产物。
    private func generateAuditAndCompile(
        prompt: String,
        requestId: String?,
        onStatus: (@MainActor @Sendable (PlannerStatusPayload) -> Void)?
    ) async throws -> (AuditedPluginDraft, RustPluginCompileOutput) {
        var feedback: String?
        var lastCompileError = "Rust 插件编译失败"

        for compileAttempt in 0 ... maxCompileRetries {
            let audited = try await generateAndAuditDraft(
                prompt: prompt,
                initialFeedback: feedback,
                requestId: requestId,
                onStatus: onStatus
            )
            await emitStatus(
                state: .generating,
                requestId: requestId,
                message: LLMConstants.rustPluginStatusCompiling,
                onStatus: onStatus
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

    /// 最多执行两轮带违规反馈自修正的 Rust + 沙箱双层静态安全审计。
    private func generateAndAuditDraft(
        prompt: String,
        initialFeedback: String?,
        requestId: String?,
        onStatus: (@MainActor @Sendable (PlannerStatusPayload) -> Void)?
    ) async throws -> AuditedPluginDraft {
        var currentFeedback = initialFeedback
        var lastAuditReason = "Rust 插件未通过静态安全审计"

        for auditAttempt in 0 ... maxAuditRetries {
            let request = buildGenerationRequest(prompt: prompt, retryFeedback: currentFeedback)
            let response = try await gateway.complete(request)
            await emitStatus(
                state: .generating,
                requestId: requestId,
                message: LLMConstants.rustPluginStatusAuditing,
                onStatus: onStatus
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
        let capabilities = WidgetCapabilities(
            subscriptions: [],
            pluginSubscriptions: manifest.topics,
            actions: [],
            storage: false
        )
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

    /// 在主线程提交插件列表同步、避锁新建组件及可选首选坐标落位并返回最新快照。
    @MainActor
    private func persistPluginAndWidget(
        widget: WidgetInstance,
        preferredGrid: GridRect?,
        plugins: [RustPluginSummary],
        toolchain: RustToolchainStatus
    ) throws -> StateSnapshot {
        _ = store.updatePluginState(plugins: plugins, rustToolchain: toolchain)
        var snapshot = try store.upsertGeneratedWidget(widget, isNew: true)
        if let preferredGrid,
           preferredGrid.x >= 0,
           preferredGrid.y >= 0,
           preferredGrid.w >= CoreConstants.layoutMinWidgetDimension,
           preferredGrid.h >= CoreConstants.layoutMinWidgetDimension,
           preferredGrid.x + preferredGrid.w <= snapshot.grid.columns,
           preferredGrid.y + preferredGrid.h <= snapshot.grid.rows,
           let repositioned = try? store.applyAILayout(
               placements: [widget.id: preferredGrid],
               allowMovingLocked: false,
               updatedAtMs: clock.nowTimestampMs()
           ) {
            snapshot = repositioned
        }
        return snapshot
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

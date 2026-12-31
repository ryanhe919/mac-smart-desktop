// 实现四通道 LLMGateway 路由表、故障自动降级、自修正重试与全通道健康检查。
import Foundation
import OSLog
import SmartDesktopCore

/// 统一调度 Antigravity、Codex、本地模型与 Gemini 四通道并执行降级与自修正重试的网关。
public actor LLMGateway {
    var preferences: AIProviderPreferences
    private let credentialStore: any CredentialStoring
    private let processRunner: any ProcessRunnerProtocol
    private let httpTransport: any HTTPTransportProtocol
    private let binaryLocator: CLIBinaryLocator
    let clock: any ClockProtocol
    let diagnosticsRecorder: DiagnosticsRecorder?
    private let maxSelfCorrectionRetries: Int
    private let usesCustomProviders: Bool
    var providers: GatewayProviderSet
    let logger = AppLogger.logger(for: .llm)

    /// 使用持久化 AI 偏好、外部依赖与可选诊断记录器初始化四通道大模型网关。
    public init(
        preferences: AIProviderPreferences = .defaultPreferences,
        credentialStore: any CredentialStoring = KeychainCredentialStore(),
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        httpTransport: any HTTPTransportProtocol = URLSessionHTTPTransport(),
        binaryLocator: CLIBinaryLocator = CLIBinaryLocator(),
        clock: any ClockProtocol = SystemClock(),
        maxSelfCorrectionRetries: Int = LLMConstants.maxSandboxAuditRetryCount,
        diagnosticsRecorder: DiagnosticsRecorder? = nil
    ) {
        self.preferences = preferences
        self.credentialStore = credentialStore
        self.processRunner = processRunner
        self.httpTransport = httpTransport
        self.binaryLocator = binaryLocator
        self.clock = clock
        self.diagnosticsRecorder = diagnosticsRecorder
        self.maxSelfCorrectionRetries = max(0, maxSelfCorrectionRetries)
        usesCustomProviders = false
        providers = Self.buildProviders(
            preferences: preferences,
            credentialStore: credentialStore,
            processRunner: processRunner,
            httpTransport: httpTransport,
            binaryLocator: binaryLocator,
            clock: clock
        )
    }

    /// 使用显式注入的四类 LLMProvider 实例、可选诊断记录器与时钟初始化网关以支持确定性测试。
    public init(
        preferences: AIProviderPreferences = .defaultPreferences,
        antigravityProvider: any LLMProvider,
        codexProvider: any LLMProvider,
        localProvider: any LLMProvider,
        geminiProvider: any LLMProvider,
        maxSelfCorrectionRetries: Int = LLMConstants.maxSandboxAuditRetryCount,
        diagnosticsRecorder: DiagnosticsRecorder? = nil,
        clock: any ClockProtocol = SystemClock()
    ) {
        self.preferences = preferences
        credentialStore = KeychainCredentialStore()
        processRunner = LocalProcessRunner()
        httpTransport = URLSessionHTTPTransport()
        binaryLocator = CLIBinaryLocator()
        self.clock = clock
        self.diagnosticsRecorder = diagnosticsRecorder
        self.maxSelfCorrectionRetries = max(0, maxSelfCorrectionRetries)
        usesCustomProviders = true
        providers = GatewayProviderSet(
            antigravity: antigravityProvider,
            codex: codexProvider,
            local: localProvider,
            gemini: geminiProvider
        )
    }

    /// 返回当前生效的 AI 通道与路由偏好配置。
    public func currentPreferences() -> AIProviderPreferences {
        preferences
    }

    /// 热更新网关路由偏好并在非测试注入模式下重建四个通道实例。
    public func updatePreferences(_ updated: AIProviderPreferences) {
        preferences = updated
        guard !usesCustomProviders else {
            return
        }
        providers = Self.buildProviders(
            preferences: updated,
            credentialStore: credentialStore,
            processRunner: processRunner,
            httpTransport: httpTransport,
            binaryLocator: binaryLocator,
            clock: clock
        )
    }

    /// 按当前路由模式与任务类型返回有序的候选提供者降级链。
    public func orderedProviders(for taskKind: LLMTaskKind) -> [any LLMProvider] {
        let cliPair: [any LLMProvider] = preferences.primaryCLI == .antigravity
            ? [providers.antigravity, providers.codex]
            : [providers.codex, providers.antigravity]
        switch preferences.routeMode {
        case .cliOnly:
            return cliPair
        case .localOnly:
            return [providers.local]
        case .cloudOnly:
            return [providers.gemini]
        case .hybrid:
            switch taskKind {
            case .contextSummarize:
                return [providers.local] + cliPair + [providers.gemini]
            case .layoutPlan:
                return cliPair + [providers.local, providers.gemini]
            case .widgetSchemaGen, .widgetSandboxCodeGen, .rustPluginCodeGen, .visualReview, .agentStep:
                return cliPair + [providers.gemini, providers.local]
            case .wallpaperImageGen:
                return cliPair + [providers.gemini]
            }
        }
    }

    /// 按路由降级链依次尝试可用通道执行单次补全，支持可选截止时间戳约束降级与单次超时。
    public func complete(_ request: LLMRequest, deadlineMs: Int64? = nil) async throws -> LLMResponse {
        let candidates = orderedProviders(for: request.taskKind)
        var failureReasons: [String] = []
        for (index, provider) in candidates.enumerated() {
            guard let boundedRequest = clampedRequest(request, deadlineMs: deadlineMs) else {
                let minSec = Int(LLMConstants.minProviderFallbackRemainingSeconds)
                failureReasons.append("Remaining time budget below \(minSec)s")
                break
            }
            let startMs = clock.nowTimestampMs()
            do {
                let response = try await provider.complete(boundedRequest)
                recordRouteSuccess(request: boundedRequest, response: response, startMs: startMs, usedFallback: index > 0)
                return response
            } catch let error as SmartDesktopError {
                recordRouteFailure(
                    request: boundedRequest,
                    provider: provider,
                    error: error,
                    startMs: startMs,
                    usedFallback: index > 0
                )
                if error.code == .llmUnavailable {
                    let pid = provider.id
                    let reason = error.userMessage
                    logger.warning("Provider '\(pid, privacy: .public)' unavailable: \(reason, privacy: .public)")
                    failureReasons.append("\(provider.displayName): \(reason)")
                    continue
                }
                throw error
            }
        }
        let summary = failureReasons.isEmpty
            ? "No LLM providers configured for route mode '\(preferences.routeMode.rawValue)'"
            : failureReasons.joined(separator: "; ")
        throw SmartDesktopError.llmUnavailable(summary)
    }

    /// 执行结构化组件生成、单边界 Schema 校验、沙箱静态审计及受可选截止时间约束的自修正重试。
    public func generateVerifiedDraft(
        context: WidgetPromptContext,
        promptBuilder: PromptTemplateBuilder = PromptTemplateBuilder(),
        auditor: SandboxCodeAuditor = SandboxCodeAuditor(),
        auditedAtProvider: @Sendable () -> Int64 = { SystemClock().nowTimestampMs() },
        onValidating: (@Sendable () async -> Void)? = nil,
        deadlineMs: Int64? = nil
    ) async throws -> VerifiedWidgetDraft {
        var currentContext = context
        var lastErrorMessage = "Model returned invalid widget output"
        var notifiedValidating = false

        for attempt in 0 ... maxSelfCorrectionRetries {
            if attempt > 0, !hasRemainingBudget(until: deadlineMs) {
                break
            }
            let request = promptBuilder.buildWidgetGenerationRequest(context: currentContext)
            let response = try await complete(request, deadlineMs: deadlineMs)
            if !notifiedValidating {
                notifiedValidating = true
                await onValidating?()
            }
            switch verifyResponse(response, auditor: auditor, auditedAtMs: auditedAtProvider()) {
            case let .success(verified):
                return verified
            case let .failure(feedback):
                lastErrorMessage = feedback
                logger.warning("Draft validation failed (attempt \(attempt + 1)): \(feedback, privacy: .public)")
                if attempt < maxSelfCorrectionRetries {
                    currentContext = context.withRetryFeedback(feedback)
                }
            }
        }
        throw SmartDesktopError.llmInvalidOutput(lastErrorMessage)
    }

    /// 将调用方本地时钟的截止时间戳按剩余毫秒换算到网关时钟坐标系，避免独立测试时钟偏差。
    func resolvedDeadlineMs(from localDeadlineMs: Int64?, localClock: any ClockProtocol) -> Int64? {
        guard let localDeadlineMs else {
            return nil
        }
        let remainingMs = localDeadlineMs - localClock.nowTimestampMs()
        return clock.nowTimestampMs() + remainingMs
    }

    /// 按可选截止时间戳钳制单次请求超时秒数，剩余预算低于降级下限时返回空值。
    private func clampedRequest(_ request: LLMRequest, deadlineMs: Int64?) -> LLMRequest? {
        guard let deadlineMs else {
            return request
        }
        let remaining = remainingSeconds(until: deadlineMs)
        guard remaining >= LLMConstants.minProviderFallbackRemainingSeconds else {
            return nil
        }
        let clampedTimeout = min(request.timeoutSeconds, remaining)
        guard clampedTimeout < request.timeoutSeconds else {
            return request
        }
        return LLMRequest(
            taskKind: request.taskKind,
            systemPrompt: request.systemPrompt,
            userPrompt: request.userPrompt,
            jsonSchema: request.jsonSchema,
            timeoutSeconds: clampedTimeout,
            preferredModel: request.preferredModel,
            attachments: request.attachments
        )
    }

    /// 判断可选截止时间是否仍保留足够的降级或自修正重试预算秒数。
    private func hasRemainingBudget(until deadlineMs: Int64?) -> Bool {
        guard let deadlineMs else {
            return true
        }
        return remainingSeconds(until: deadlineMs) >= LLMConstants.minProviderFallbackRemainingSeconds
    }

    /// 计算网关时钟当前时刻距离目标截止时间戳的剩余秒数。
    private func remainingSeconds(until deadlineMs: Int64) -> TimeInterval {
        TimeInterval(deadlineMs - clock.nowTimestampMs()) / CoreConstants.millisecondsPerSecond
    }

    /// 并发探测全部四个通道的实时就绪状态与诊断详情。
    public func healthCheckAll() async -> [ProviderHealth] {
        let snapshot = providers
        async let agyHealth = snapshot.antigravity.healthCheck()
        async let codexHealth = snapshot.codex.healthCheck()
        async let localHealth = snapshot.local.healthCheck()
        async let geminiHealth = snapshot.gemini.healthCheck()
        return await [agyHealth, codexHealth, localHealth, geminiHealth]
    }

    /// 拉取本机 Ollama 或 OpenAI 兼容端点当前已安装的可用模型名称列表。
    public func listLocalModels(using override: AIProviderPreferences? = nil) async throws -> [String] {
        let targetPrefs = override ?? preferences
        let provider = Self.makeLocalProvider(preferences: targetPrefs, transport: httpTransport, clock: clock)
        return try await provider.listModels()
    }

    /// 对单次模型响应执行一次性 Schema 解码校验与沙箱静态安全审计。
    private func verifyResponse(
        _ response: LLMResponse,
        auditor: SandboxCodeAuditor,
        auditedAtMs: Int64
    ) -> DraftVerificationResult {
        do {
            let draft = try GeneratedWidgetDraft.decodeAndValidate(from: response.content)
            return buildVerifiedPayload(draft: draft, response: response, auditor: auditor, auditedAtMs: auditedAtMs)
        } catch let error as SmartDesktopError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    /// 按渲染模式完成 Schema 规格提取或沙箱代码安全审计并封装强类型产物。
    private func buildVerifiedPayload(
        draft: GeneratedWidgetDraft,
        response: LLMResponse,
        auditor: SandboxCodeAuditor,
        auditedAtMs: Int64
    ) -> DraftVerificationResult {
        switch draft.renderMode {
        case .schema:
            guard let spec = draft.spec else {
                return .failure("Schema widget missing spec object")
            }
            return .success(VerifiedWidgetDraft(
                draft: draft,
                payload: .schema(spec),
                providerId: response.providerId,
                modelName: response.modelName
            ))
        case .sandbox:
            let audit = auditor.audit(
                html: draft.sandboxHtml ?? "",
                capabilities: draft.capabilities,
                auditedAtMs: auditedAtMs
            )
            guard audit.passed, let metadata = audit.metadata else {
                return .failure(audit.feedbackSummary)
            }
            return .success(VerifiedWidgetDraft(
                draft: draft,
                payload: .sandbox(metadata),
                providerId: response.providerId,
                modelName: response.modelName
            ))
        }
    }
}

/// 表示单次草稿结构校验与沙箱审计的结果分支。
private enum DraftVerificationResult {
    case success(VerifiedWidgetDraft)
    case failure(String)
}

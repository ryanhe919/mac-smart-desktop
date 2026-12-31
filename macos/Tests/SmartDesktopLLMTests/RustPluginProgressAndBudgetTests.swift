// 验证 RustPluginGenerationService 超时常量契约、双通道全阶段心跳转发、预算收敛与 Agent 进度透传。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 在主线程安全记录规划器状态事件序列的轻量收集器。
@MainActor
private final class RustPlannerStatusCollector {
    private(set) var events: [PlannerStatusPayload] = []

    /// 追加一条规划器状态更新载荷。
    func record(_ payload: PlannerStatusPayload) {
        events.append(payload)
    }
}

/// 线程安全记录助手文本进度心跳回调序列的轻量收集器。
private final class RustProgressTextCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var messages: [String] = []

    /// 追加一条助手阶段进度文本。
    func record(_ message: String) {
        lock.withLock { messages.append(message) }
    }

    /// 返回迄今记录的全部阶段进度文本快照。
    func snapshot() -> [String] {
        lock.withLock { messages }
    }
}

/// 支持按任务与调用序号推进时钟并记录完整请求的脚本化大模型提供者桩。
private final class RustClockSteppingProvider: LLMProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let lock = NSLock()
    private var captured: [LLMRequest] = []
    private let handler: @Sendable (LLMRequest, Int) throws -> String

    /// 使用通道标识与响应生成闭包初始化可控时钟测试提供者。
    init(id: String, handler: @escaping @Sendable (LLMRequest, Int) throws -> String) {
        self.id = id
        displayName = id
        self.handler = handler
    }

    /// 记录请求并按当前调用序号执行回调返回模拟模型输出。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        let index = lock.withLock { () -> Int in
            let current = captured.count
            captured.append(request)
            return current
        }
        let content = try handler(request, index)
        return LLMResponse(
            providerId: id,
            modelName: "\(id)-model",
            content: content,
            latencyMs: LLMTestConstants.scriptedLatencyMs
        )
    }

    /// 返回固定就绪的测试健康状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }

    /// 返回迄今收到的全部推理请求快照。
    func requests() -> [LLMRequest] {
        lock.withLock { captured }
    }
}

/// 按脚本序列模拟 rustc 编译成功或失败并记录编译次数的编译器测试桩。
private final class ProgressMockCompiler: RustPluginCompiling, @unchecked Sendable {
    private let lock = NSLock()
    private let toolchain: RustToolchainStatus
    private var outcomes: [Result<Void, SmartDesktopError>]
    private var recordedCount = 0

    /// 使用预设工具链与编译结果队列初始化模拟编译器。
    init(toolchain: RustToolchainStatus, outcomes: [Result<Void, SmartDesktopError>] = [.success(())]) {
        self.toolchain = toolchain
        self.outcomes = outcomes
    }

    /// 返回预设的可用 Rust 工具链探测结果。
    func detectToolchain() async -> RustToolchainStatus {
        toolchain
    }

    /// 递增编译调用计数并按预设序列返回编译产物或抛出编译失败错误。
    func compile(_ request: RustPluginCompileRequest) async throws -> RustPluginCompileOutput {
        let outcome = lock.withLock { () -> Result<Void, SmartDesktopError> in
            recordedCount += 1
            if outcomes.count > 1 {
                return outcomes.removeFirst()
            }
            return outcomes.first ?? .success(())
        }
        try outcome.get()
        return RustPluginCompileOutput(
            manifest: request.manifest,
            sourceHash: LLMTestConstants.rustPluginHash,
            binaryURL: URL(fileURLWithPath: "\(LLMTestConstants.rustMockBinaryPathPrefix)\(request.manifest.id)"),
            sourcePreview: request.rustSource
        )
    }

    /// 返回迄今执行过的编译次数。
    func compileCount() -> Int {
        lock.withLock { recordedCount }
    }
}

/// 在内存中维护已注册 Rust 插件摘要的轻量测试宿主桩。
private actor ProgressMockHost: RustPluginHosting {
    nonisolated let pluginsDirectoryURL = URL(
        fileURLWithPath: LLMTestConstants.rustMockPluginsDirPath,
        isDirectory: true
    )
    private let toolchain: RustToolchainStatus
    private var plugins: [RustPluginSummary] = []

    /// 使用预设工具链状态初始化内存插件宿主桩。
    init(toolchain: RustToolchainStatus) {
        self.toolchain = toolchain
    }

    /// 返回当前预设工具链状态。
    func currentToolchainStatus() async -> RustToolchainStatus {
        toolchain
    }

    /// 返回当前内存插件摘要列表。
    func listPlugins() async -> [RustPluginSummary] {
        plugins
    }

    /// 返回当前插件与工具链状态模拟本地扫描。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        (plugins, toolchain)
    }

    /// 注册编译产物并返回待批准或已运行插件摘要。
    func registerCompiledPlugin(_ output: RustPluginCompileOutput, autoApprove: Bool) async throws -> RustPluginSummary {
        let summary = RustPluginSummary(
            id: output.manifest.id,
            name: output.manifest.name,
            description: output.manifest.description,
            version: output.manifest.version,
            buildKind: output.manifest.buildKind,
            source: output.manifest.source,
            topics: output.manifest.topics,
            permissions: output.manifest.permissions,
            intervalMs: output.manifest.intervalMs,
            approvalState: autoApprove ? .approved : .pending,
            enabled: autoApprove,
            status: autoApprove ? .running : .pendingApproval,
            sourceHash: output.sourceHash,
            sourcePreview: output.sourcePreview,
            lastError: nil,
            lastSignalAt: nil,
            createdAt: LLMTestConstants.rustPluginClockMs,
            updatedAt: LLMTestConstants.rustPluginClockMs
        )
        plugins.removeAll { $0.id == summary.id }
        plugins.append(summary)
        return summary
    }

    /// 标记指定插件为已批准状态。
    func approvePlugin(id: String) async throws -> RustPluginSummary {
        guard let index = plugins.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins[index].approvalState = .approved
        return plugins[index]
    }

    /// 切换指定插件启停状态。
    func setPluginEnabled(id: String, enabled: Bool) async throws -> RustPluginSummary {
        guard let index = plugins.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins[index].enabled = enabled
        return plugins[index]
    }

    /// 从内存列表移除指定插件。
    func removePlugin(id: String) async throws {
        plugins.removeAll { $0.id == id }
    }

    /// 模拟响应系统休眠暂停回调。
    func setPaused(_ paused: Bool) async {}

    /// 模拟应用退出回收回调。
    func stopAll() async {}
}

/// 覆盖 Rust 插件 135s/240s 常量契约、双通道进度心跳、预算收敛与 Agent 透传的测试套件。
@Suite
@MainActor
struct RustPluginProgressAndBudgetTests {
    /// 验证 Rust 插件单次生成 135s 与总预算 240s 常量契约及实际发往网关的超时配置。
    @Test
    func rustPluginConstantsAndRequestTimeoutMatchContract() async throws {
        #expect(LLMConstants.rustPluginCodeGenTimeoutSeconds == LLMTestConstants.expectedRustCodeGenTimeoutSeconds)
        #expect(LLMConstants.rustPluginGenerationBudgetSeconds == LLMTestConstants.expectedRustGenerationBudgetSeconds)

        let store = try makeAgentDesktopService(includeExistingClock: false)
        let validDraft = try makeRustDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let provider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in validDraft }
        let service = makeRustService(store: store, provider: provider, clock: MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds))

        _ = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
        let sent = try #require(provider.requests().first)
        #expect(sent.taskKind == .rustPluginCodeGen)
        #expect(sent.timeoutSeconds == LLMConstants.rustPluginCodeGenTimeoutSeconds)
    }

    /// 验证 generateAndInstall 在审计自修正与编译自修正全阶段同步驱动 planner.status 与 assistant.progress 心跳。
    @Test
    func generateAndInstallEmitsDualChannelHeartbeatsAcrossAuditAndCompileRetries() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let unsafeDraft = try makeRustDraftJSON(rustSource: LLMTestConstants.rustPluginUnsafeSource)
        let safeDraft = try makeRustDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let provider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, index in
            index == 0 ? unsafeDraft : safeDraft
        }
        let compiler = ProgressMockCompiler(
            toolchain: makeToolchain(),
            outcomes: [
                .failure(.pluginCompileFailed(LLMTestConstants.rustProgressCompileError)),
                .success(()),
            ]
        )
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let service = makeRustService(store: store, provider: provider, compiler: compiler, clock: clock)
        let statusCollector = RustPlannerStatusCollector()
        let progressCollector = RustProgressTextCollector()

        let result = try await service.generateAndInstall(
            prompt: LLMTestConstants.rustPluginPrompt,
            requestId: LLMTestConstants.rustProgressRequestId,
            onStatus: { statusCollector.record($0) },
            onProgress: { message in progressCollector.record(message) }
        )

        let expectedMessages = [
            LLMConstants.rustPluginStatusThinking,
            LLMConstants.rustPluginStatusAuditing,
            String(format: LLMConstants.rustPluginStatusAuditRetryingFormat, 1, LLMConstants.rustPluginMaxAuditRetryCount),
            LLMConstants.rustPluginStatusAuditing,
            LLMConstants.rustPluginStatusCompiling,
            String(format: LLMConstants.rustPluginStatusCompileRetryingFormat, 1, LLMConstants.rustPluginMaxCompileRetryCount),
            LLMConstants.rustPluginStatusAuditing,
            LLMConstants.rustPluginStatusCompiling,
            LLMConstants.rustPluginStatusPendingReady,
        ]
        #expect(result.widget.pluginId == LLMTestConstants.rustPluginId)
        #expect(progressCollector.snapshot() == expectedMessages)
        #expect(statusCollector.events.compactMap(\.message) == expectedMessages)
        #expect(statusCollector.events.first?.state == .thinking)
        #expect(statusCollector.events.last?.state == .ready)
        #expect(compiler.compileCount() == 2)
    }

    /// 验证外部 deadlineMs 剩余预算不足时提前停止审计重试，以及逼近 240s 总预算时跳过编译提前收敛。
    @Test
    func generateAndInstallConvergesEarlyWhenAuditOrCompileBudgetIsExhausted() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let unsafeDraft = try makeRustDraftJSON(rustSource: LLMTestConstants.rustPluginUnsafeSource)
        let auditProvider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in
            clock.advance(by: LLMTestConstants.rustBudgetConsumedBeforeRetrySeconds)
            return unsafeDraft
        }
        let auditCompiler = ProgressMockCompiler(toolchain: makeToolchain())
        let auditService = makeRustService(store: store, provider: auditProvider, compiler: auditCompiler, clock: clock)
        let tightDeadlineMs = clock.nowTimestampMs()
            + Int64((LLMTestConstants.rustBudgetTightExternalSeconds * CoreConstants.millisecondsPerSecond).rounded())

        do {
            _ = try await auditService.generateAndInstall(
                prompt: LLMTestConstants.rustPluginPrompt,
                deadlineMs: tightDeadlineMs
            )
            Issue.record("Expected pluginAuditFailed due to exhausted external deadline")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginAuditFailed)
            #expect(error.userMessage.contains(LLMConstants.rustPluginStatusBudgetExceeded))
        }
        #expect(auditProvider.requests().count == 1)
        #expect(auditCompiler.compileCount() == 0)

        let compileClock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let safeDraft = try makeRustDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let compileProvider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in
            compileClock.advance(by: LLMTestConstants.rustBudgetConsumedBeforeCompileSeconds)
            return safeDraft
        }
        let compileSkippedCompiler = ProgressMockCompiler(toolchain: makeToolchain())
        let compileService = makeRustService(
            store: store,
            provider: compileProvider,
            compiler: compileSkippedCompiler,
            clock: compileClock
        )
        do {
            _ = try await compileService.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
            Issue.record("Expected llmUnavailable when remaining budget before compile drops below 15s")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmUnavailable)
            #expect(error.userMessage == LLMConstants.rustPluginStatusBudgetExceeded)
        }
        #expect(compileSkippedCompiler.compileCount() == 0)
    }

    /// 验证 DesktopAgentService 执行 design_rust_plugin_widget 时将插件各阶段心跳实时透传至 assistant.progress。
    @Test
    func desktopAgentForwardsRustPluginGenerationHeartbeatsToAssistantProgress() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let toolCall = makeAgentToolCallDict(
            callId: LLMTestConstants.rustProgressAgentCallId,
            tool: .designRustPluginWidget,
            arguments: ["prompt": LLMTestConstants.rustPluginPrompt]
        )
        let stepJSON = try encodeAgentStepJSON(
            toolCalls: [toolCall],
            finishAfterTools: true,
            finalReply: LLMTestConstants.rustProgressAgentReply
        )
        let safeDraft = try makeRustDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let provider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { request, _ in
            request.taskKind == .agentStep ? stepJSON : safeDraft
        }
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let gateway = makeFixedGateway(provider: provider, clock: clock)
        let rustService = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: ProgressMockCompiler(toolchain: makeToolchain()),
            host: ProgressMockHost(toolchain: makeToolchain()),
            autoApproveEnabled: { false },
            clock: clock
        )
        let agent = DesktopAgentService(
            store: store,
            gateway: gateway,
            clock: clock,
            rustPluginGenerationService: rustService
        )

        let (result, collector) = try await sendAgentTurn(service: agent, message: LLMTestConstants.rustPluginPrompt)
        let progressMessages = collector.progressEvents.compactMap(\.message)
        #expect(result.toolCalls.first?.tool == .designRustPluginWidget)
        #expect(result.toolCalls.first?.status == .completed)
        #expect(progressMessages.contains(LLMConstants.rustPluginStatusThinking))
        #expect(progressMessages.contains(LLMConstants.rustPluginStatusAuditing))
        #expect(progressMessages.contains(LLMConstants.rustPluginStatusCompiling))
        #expect(progressMessages.contains(LLMConstants.rustPluginStatusPendingReady))
    }

    /// 使用可控时钟、固定单选网关与可选模拟编译器构造 RustPluginGenerationService 测试实例。
    private func makeRustService(
        store: DesktopStateService,
        provider: RustClockSteppingProvider,
        compiler: ProgressMockCompiler? = nil,
        clock: MutableTestClock
    ) -> RustPluginGenerationService {
        let toolchain = makeToolchain()
        return RustPluginGenerationService(
            store: store,
            gateway: makeFixedGateway(provider: provider, clock: clock),
            compiler: compiler ?? ProgressMockCompiler(toolchain: toolchain),
            host: ProgressMockHost(toolchain: toolchain),
            autoApproveEnabled: { false },
            clock: clock
        )
    }

    /// 构造固定选用 Antigravity 通道并挂载可控时钟的隔离 LLMGateway 实例。
    private func makeFixedGateway(provider: RustClockSteppingProvider, clock: MutableTestClock) -> LLMGateway {
        let unused = RustClockSteppingProvider(id: LLMTestConstants.unusedProviderId) { _, _ in
            throw SmartDesktopError.llmUnavailable(LLMTestConstants.fixedProviderFailureMessage)
        }
        return LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused,
            clock: clock
        )
    }

    /// 构造可用本机 Rust 工具链状态测试样本。
    private func makeToolchain() -> RustToolchainStatus {
        RustToolchainStatus(
            available: true,
            rustcPath: LLMTestConstants.rustPluginRustcPath,
            rustcVersion: LLMTestConstants.rustPluginRustcVersion,
            cargoPath: nil,
            cargoVersion: nil,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: LLMTestConstants.rustPluginClockMs
        )
    }

    /// 将指定 Rust 源码组装为合规的 RustPluginGenerationDraft JSON 字符串。
    private func makeRustDraftJSON(rustSource: String) throws -> String {
        let payload: [String: Any] = [
            "pluginId": LLMTestConstants.rustPluginId,
            "name": LLMTestConstants.rustPluginName,
            "description": LLMTestConstants.rustPluginDesc,
            "topics": [LLMTestConstants.rustPluginTopic],
            "permissions": [
                "readSystemMetrics": true,
                "readFilesystemPaths": [String](),
                "networkLocalhost": false,
                "spawnSubprocess": false,
            ],
            "intervalMs": LLMTestConstants.rustPluginIntervalMs,
            "rustSource": rustSource,
            "widgetTitle": LLMTestConstants.rustPluginWidgetTitle,
            "sizeHint": SizeHint.medium.rawValue,
            "html": LLMTestConstants.rustPluginSafeHTML,
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        return String(data: data, encoding: .utf8) ?? ""
    }
}

// 验证对话批量工具、设计生成中段、CLI 通道超时与 HTTP 通道取消全链路的协作任务取消传播契约。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖批量工具中段取消、design_widget 飞行中取消与四通道取消错误区分映射的回归测试套件。
@Suite
struct NoTimeoutAndDesignErrorPassthroughCancellationTests {
    /// 验证在单步两条工具调用之间取消任务时抛出 CancellationError 且零半轮持久化与零终态进度广播。
    @Test
    @MainActor
    func cancellingMidBatchBetweenToolsThrowsCancellationWithoutPersistingOrEmittingTerminalPhase() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let sessionStore = AgentSessionStore()
        let step1 = try makeMidBatchCancelStepJSON()
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1)])
        let agent = DesktopAgentService(store: store, gateway: gateway, sessionStore: sessionStore)
        let collector = AgentEventCollector()
        let taskBox = AgentCancelTaskBox()
        let task = launchCancelTestTurn(
            agent: agent,
            sessionId: LLMTestConstants.cancelBatchSessionId,
            message: LLMTestConstants.cancelBatchPrompt,
            collector: collector
        ) { payload in
            if payload.phase == .toolDone, payload.callId == LLMTestConstants.cancelBatchFirstCallId {
                taskBox.cancel()
            }
        }
        taskBox.set(task)

        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
        await assertNoTerminalPhaseAndNoPersistedTurn(
            sessionStore: sessionStore,
            sessionId: LLMTestConstants.cancelBatchSessionId,
            collector: collector
        )
        #expect(!collector.progressEvents.contains { $0.callId == LLMTestConstants.cancelBatchSecondCallId })
        #expect(store.widget(id: M1SeedConstants.inboxDockId)?.status == .active)
    }

    /// 验证在 design_widget 执行中段取消任务时抛出 CancellationError 且零半轮持久化、零终态广播与零组件落盘。
    @Test
    @MainActor
    func cancellingMidFlightInsideDesignWidgetThrowsCancellationWithoutPersistingOrEmittingTerminalPhase() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let initialWidgetCount = store.currentSnapshot().widgets.count
        let sessionStore = AgentSessionStore()
        let (startedStream, startedContinuation) = AsyncStream<Void>.makeStream()
        let step1 = try makeDesignCancelStepJSON()
        let provider = SuspendingDesignCancelProvider(
            id: LLMConstants.providerIdAntigravity,
            stepJSON: step1
        ) {
            startedContinuation.yield()
            startedContinuation.finish()
        }
        let agent = DesktopAgentService(
            store: store,
            gateway: makeSingleAntigravityGateway(provider),
            sessionStore: sessionStore
        )
        let collector = AgentEventCollector()
        let task = launchCancelTestTurn(
            agent: agent,
            sessionId: LLMTestConstants.cancelDesignSessionId,
            message: LLMTestConstants.cancelDesignPrompt,
            collector: collector
        )
        var iterator = startedStream.makeAsyncIterator()
        _ = await iterator.next()
        task.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
        await assertNoTerminalPhaseAndNoPersistedTurn(
            sessionStore: sessionStore,
            sessionId: LLMTestConstants.cancelDesignSessionId,
            collector: collector
        )
        #expect(store.currentSnapshot().widgets.count == initialWidgetCount)
    }

    /// 验证 Antigravity 与 Codex CLI 在已取消任务中收到 timedOut=true 时均抛出 CancellationError。
    @Test
    func cliProvidersTreatTimedOutUnderCancelledTaskAsCancellationError() async {
        let agyLocator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) {
            $0 == LLMTestConstants.fakeAgyBinaryPath
        }
        let codexLocator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) {
            $0 == LLMTestConstants.fakeCodexBinaryPath
        }
        await assertCLICancellationOnTimedOut(streaming: false) { runner in
            AntigravityCLIProvider(processRunner: runner, binaryLocator: agyLocator)
        }
        await assertCLICancellationOnTimedOut(streaming: true) { runner in
            AntigravityCLIProvider(processRunner: runner, binaryLocator: agyLocator)
        }
        await assertCLICancellationOnTimedOut(streaming: false) { runner in
            CodexCLIProvider(processRunner: runner, binaryLocator: codexLocator)
        }
        await assertCLICancellationOnTimedOut(streaming: true) { runner in
            CodexCLIProvider(processRunner: runner, binaryLocator: codexLocator)
        }
    }

    /// 验证 LocalLLM 与 Gemini 在已取消任务收到 URLError.cancelled 时抛 CancellationError，未取消时仍映射 llmUnavailable。
    @Test
    func httpProvidersDistinguishCancelledTaskURLErrorFromUncancelledURLError() async {
        await assertHTTPCancellationBehavior(streaming: false) { transport in
            LocalLLMProvider(
                protocolKind: .ollama,
                baseURL: LLMTestConstants.ollamaBaseURL,
                modelName: LLMTestConstants.ollamaModelName,
                transport: transport
            )
        }
        await assertHTTPCancellationBehavior(streaming: true) { transport in
            LocalLLMProvider(
                protocolKind: .ollama,
                baseURL: LLMTestConstants.ollamaBaseURL,
                modelName: LLMTestConstants.ollamaModelName,
                transport: transport
            )
        }
        await assertHTTPCancellationBehavior(streaming: false) { transport in
            GeminiAPIProvider(
                credentialStore: StaticCredentialStore(key: LLMTestConstants.sampleGeminiKey),
                transport: transport
            )
        }
        await assertHTTPCancellationBehavior(streaming: true) { transport in
            GeminiAPIProvider(
                credentialStore: StaticCredentialStore(key: LLMTestConstants.sampleGeminiKey),
                transport: transport
            )
        }
    }

    /// 启动单个 CLI 通道调用、在子进程运行中取消任务并断言 timedOut=true 转换为 CancellationError。
    private func assertCLICancellationOnTimedOut(
        streaming: Bool,
        makeProvider: (any ProcessRunnerProtocol) -> any LLMProvider
    ) async {
        let (startedStream, continuation) = AsyncStream<Void>.makeStream()
        let runner = CancelledTimedOutProcessRunner {
            continuation.yield()
            continuation.finish()
        }
        let provider = makeProvider(runner)
        await assertTaskCancelsToCancellationError(provider: provider, streaming: streaming, startedStream: startedStream)
    }

    /// 分别验证单个 HTTP 通道在已取消与未取消任务下遇到 URLError.cancelled 时的精确错误映射。
    private func assertHTTPCancellationBehavior(
        streaming: Bool,
        makeProvider: (any HTTPTransportProtocol) -> any LLMProvider
    ) async {
        let (startedStream, continuation) = AsyncStream<Void>.makeStream()
        let cancellingTransport = CancelledURLErrorHTTPTransport {
            continuation.yield()
            continuation.finish()
        }
        let cancelledProvider = makeProvider(cancellingTransport)
        await assertTaskCancelsToCancellationError(
            provider: cancelledProvider,
            streaming: streaming,
            startedStream: startedStream
        )

        let uncancelledTransport = MultimodalHTTPTransport { _ in
            throw URLError(.cancelled)
        }
        let uncancelledProvider = makeProvider(uncancelledTransport)
        let request = makeCancelTestRequest()
        await #expect {
            if streaming {
                _ = try await uncancelledProvider.complete(request) { _ in }
            } else {
                _ = try await uncancelledProvider.complete(request)
            }
        } throws: { error in
            (error as? SmartDesktopError)?.code == .llmUnavailable
        }
    }

    /// 等待通道外部 I/O 启动后取消任务并断言结果严格抛出 CancellationError。
    private func assertTaskCancelsToCancellationError(
        provider: any LLMProvider,
        streaming: Bool,
        startedStream: AsyncStream<Void>
    ) async {
        let request = makeCancelTestRequest()
        let task = Task<LLMResponse, Error> {
            if streaming {
                return try await provider.complete(request) { _ in }
            }
            return try await provider.complete(request)
        }
        var iterator = startedStream.makeAsyncIterator()
        _ = await iterator.next()
        task.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
    }

    /// 断言被取消的对话轮次未持久化任何会话记录且未发射 ready 或 error 终态事件。
    @MainActor
    private func assertNoTerminalPhaseAndNoPersistedTurn(
        sessionStore: AgentSessionStore,
        sessionId: String,
        collector: AgentEventCollector
    ) async {
        #expect(await sessionStore.history(for: sessionId).isEmpty)
        #expect(!collector.progressEvents.contains { $0.phase == .ready || $0.phase == .error })
    }

    /// 构造用于通道协作取消回归测试的无超时标准大模型请求样本。
    private func makeCancelTestRequest() -> LLMRequest {
        LLMRequest(
            taskKind: .widgetSandboxCodeGen,
            systemPrompt: LLMTestConstants.sampleSystemPrompt,
            userPrompt: LLMTestConstants.sampleUserPrompt,
            jsonSchema: LLMTestConstants.sampleJSONSchema,
            timeoutSeconds: LLMConstants.noTimeoutSeconds
        )
    }

    /// 构造包含两条顺序工具调用的单步决策 JSON 用于中段取消回归测试。
    private func makeMidBatchCancelStepJSON() throws -> String {
        try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: LLMTestConstants.cancelBatchFirstCallId,
                    tool: .listWidgets,
                    arguments: ["includeArchived": false]
                ),
                makeAgentToolCallDict(
                    callId: LLMTestConstants.cancelBatchSecondCallId,
                    tool: .archiveWidgets,
                    arguments: ["widgetIds": [M1SeedConstants.inboxDockId]]
                ),
            ],
            finishAfterTools: true,
            finalReply: LLMTestConstants.agentUnboundedConvergedReply
        )
    }

    /// 构造包含单条 design_widget 调用的单步决策 JSON 用于飞行中取消回归测试。
    private func makeDesignCancelStepJSON() throws -> String {
        try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: LLMTestConstants.cancelDesignCallId,
                    tool: .designWidget,
                    arguments: ["prompt": LLMTestConstants.cancelDesignPrompt]
                ),
            ],
            finishAfterTools: true,
            finalReply: LLMTestConstants.agentUnboundedConvergedReply
        )
    }

    /// 构造仅注入单个自定义 Antigravity 提供者的隔离大模型网关。
    private func makeSingleAntigravityGateway(_ provider: any LLMProvider) -> LLMGateway {
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        return LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
    }

    /// 启动单个主线程对话轮次任务并将进度与快照回调接入指定事件收集器。
    @MainActor
    private func launchCancelTestTurn(
        agent: DesktopAgentService,
        sessionId: String,
        message: String,
        collector: AgentEventCollector,
        onProgressExtra: (@MainActor @Sendable (AssistantProgressPayload) -> Void)? = nil
    ) -> Task<AssistantSendMessageResult, Error> {
        Task<AssistantSendMessageResult, Error> { @MainActor in
            let params = AssistantSendMessageParams(sessionId: sessionId, message: message)
            return try await agent.handleMessage(
                requestId: LLMTestConstants.agentRequestId,
                params: params,
                onProgress: { payload in
                    collector.recordProgress(payload)
                    onProgressExtra?(payload)
                },
                onSnapshotChanged: { snapshot in collector.recordSnapshot(snapshot) }
            )
        }
    }
}

/// 在主线程安全持有并触发外部协作取消信号的任务容器。
@MainActor
private final class AgentCancelTaskBox {
    private var task: Task<AssistantSendMessageResult, Error>?
    private var pendingCancel = false

    /// 绑定当前对话任务句柄并在已提前收到取消信号时立即转发取消。
    func set(_ task: Task<AssistantSendMessageResult, Error>) {
        self.task = task
        if pendingCancel {
            task.cancel()
        }
    }

    /// 触发任务取消或在句柄尚未绑定时记录挂起取消标记。
    func cancel() {
        pendingCancel = true
        task?.cancel()
    }
}

/// 返回首步设计决策并在进入设计生成请求后挂起直至收到任务取消的提供者桩。
private final class SuspendingDesignCancelProvider: LLMProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let stepJSON: String
    private let onDesignStarted: @Sendable () -> Void

    /// 使用通道标识、首步决策 JSON 与设计生成启动回调初始化挂起测试桩。
    init(id: String, stepJSON: String, onDesignStarted: @escaping @Sendable () -> Void) {
        self.id = id
        displayName = id
        self.stepJSON = stepJSON
        self.onDesignStarted = onDesignStarted
    }

    /// 对 agentStep 返回设计工具规划，对生成任务发出启动信号并可取消挂起。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        if request.taskKind == .agentStep {
            return LLMResponse(
                providerId: id,
                modelName: "\(id)-model",
                content: stepJSON,
                latencyMs: LLMTestConstants.scriptedLatencyMs
            )
        }
        onDesignStarted()
        try await Task.sleep(nanoseconds: LLMTestConstants.cancelMidFlightSuspendNanoseconds)
        return LLMResponse(
            providerId: id,
            modelName: "\(id)-model",
            content: LLMTestConstants.validSandboxDraftJSON,
            latencyMs: LLMTestConstants.scriptedLatencyMs
        )
    }

    /// 返回固定就绪的通道健康状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }
}

/// 在外部任务取消后模拟子进程被终止并返回 timedOut=true 的进程执行器桩。
private final class CancelledTimedOutProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let onStarted: @Sendable () -> Void

    /// 使用子进程启动信号回调初始化超时取消测试桩。
    init(onStarted: @escaping @Sendable () -> Void) {
        self.onStarted = onStarted
    }

    /// 转发四参数接口至完整子进程执行方法。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        try await run(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: currentDirectoryURL,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: timeoutSeconds
        )
    }

    /// 发射启动信号、等待任务取消落地后返回 timedOut=true 的进程输出。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        onStarted()
        do {
            try await Task.sleep(nanoseconds: LLMTestConstants.cancelMidFlightSuspendNanoseconds)
        } catch {}
        return ProcessOutput(
            exitCode: LLMTestConstants.cancelledCLIExitCode,
            stdout: "",
            stderr: "",
            timedOut: true
        )
    }
}

/// 在外部任务取消后抛出 URLError.cancelled 的异步 HTTP 传输测试桩。
private final class CancelledURLErrorHTTPTransport: HTTPTransportProtocol, @unchecked Sendable {
    private let onStarted: @Sendable () -> Void

    /// 使用 HTTP 请求启动信号回调初始化取消异常传输桩。
    init(onStarted: @escaping @Sendable () -> Void) {
        self.onStarted = onStarted
    }

    /// 发射启动信号、等待任务取消落地后抛出 URLError.cancelled。
    func send(_ request: URLRequest) async throws -> HTTPResponsePayload {
        onStarted()
        do {
            try await Task.sleep(nanoseconds: LLMTestConstants.cancelMidFlightSuspendNanoseconds)
        } catch {}
        throw URLError(.cancelled)
    }
}

// 回归验证 DF-03 协作取消传播至五大生成/审校/布局/插件服务及 Rust 延迟撤销检查点。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopLLM

/// 在收到大模型请求时发出启动信号并可取消挂起以验证取消传播的测试提供者桩。
private final class Phase2SuspendingProvider: LLMProvider, @unchecked Sendable {
    let id: String
    let displayName: String
    private let onStarted: @Sendable () -> Void

    /// 使用提供者标识与请求开始回调初始化可取消挂起桩。
    init(id: String = LLMConstants.providerIdAntigravity, onStarted: @escaping @Sendable () -> Void) {
        self.id = id
        displayName = id
        self.onStarted = onStarted
    }

    /// 触发启动信号并进入可协作取消的长时间休眠。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        _ = request
        onStarted()
        try await Task.sleep(nanoseconds: LLMTestConstants.phase2CancelSleepNanos)
        return LLMResponse(
            providerId: id,
            modelName: "\(id)-model",
            content: LLMTestConstants.validSandboxDraftJSON,
            latencyMs: LLMTestConstants.scriptedLatencyMs
        )
    }

    /// 返回固定就绪的健康状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }
}

/// 在主线程安全记录规划器状态事件的轻量收集器。
@MainActor
private final class Phase2PlannerStatusCollector {
    private(set) var statuses: [PlannerStatusPayload] = []

    /// 追加单条规划器状态事件。
    func record(_ status: PlannerStatusPayload) {
        statuses.append(status)
    }
}

/// 覆盖 DF-03 协作取消传播与 design_rust_plugin_widget 延迟检查点的回归测试套件。
@Suite
struct Phase2LLMCancellationTests {
    /// 验证 WidgetGenerationService 在推理中段被取消时抛出 CancellationError，不落盘草稿且不发 .error 状态。
    @Test
    @MainActor
    func widgetGenerationServicePropagatesCancellationWithoutPersistingOrErrorStatus() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let initialCount = store.currentSnapshot().widgets.count
        let (startedStream, continuation) = AsyncStream<Void>.makeStream()
        let gateway = makeGateway(with: Phase2SuspendingProvider {
            continuation.yield()
            continuation.finish()
        })
        let service = WidgetGenerationService(store: store, gateway: gateway)
        let collector = Phase2PlannerStatusCollector()

        let task = Task<WidgetSubmitPromptResult, Error> {
            try await service.handlePrompt(
                requestId: LLMTestConstants.phase2CancelRequestId,
                params: WidgetSubmitPromptParams(prompt: LLMTestConstants.phase2CancelPrompt),
                onStatus: { status in collector.record(status) }
            )
        }
        var iterator = startedStream.makeAsyncIterator()
        _ = await iterator.next()
        task.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
        #expect(store.currentSnapshot().widgets.count == initialCount)
        #expect(!collector.statuses.contains { $0.state == .error || $0.state == .ready })
    }

    /// 验证 VisualCritiqueService.critiqueCancellable 与 SingleWidgetVisualRefiner.refineCancellable 正确传播取消。
    @Test
    @MainActor
    func visualCritiqueAndRefinerPropagateCancellationCleanly() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let snapshot = store.currentSnapshot()
        let focusWidget = try #require(store.widget(id: LLMTestConstants.agentClockWidgetId))
        let verifier = RecordingAgentVisualVerifier()

        let (critiqueStarted, critiqueCont) = AsyncStream<Void>.makeStream()
        let critiqueService = VisualCritiqueService(
            gateway: makeGateway(with: Phase2SuspendingProvider {
                critiqueCont.yield()
                critiqueCont.finish()
            }),
            visualVerifier: verifier
        )
        let critiqueTask = Task<VisualCritiqueReport, Error> {
            try await critiqueService.critiqueCancellable(snapshot: snapshot, focusWidgetId: focusWidget.id)
        }
        var critiqueIter = critiqueStarted.makeAsyncIterator()
        _ = await critiqueIter.next()
        critiqueTask.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await critiqueTask.value
        }

        let (refinerStarted, refinerCont) = AsyncStream<Void>.makeStream()
        let refinerGateway = makeGateway(with: Phase2SuspendingProvider {
            refinerCont.yield()
            refinerCont.finish()
        })
        let refiner = SingleWidgetVisualRefiner(gateway: refinerGateway, visualVerifier: verifier)
        let input = SingleWidgetRefinementInput(
            initialWidget: focusWidget,
            genContext: WidgetPromptContext(userPrompt: LLMTestConstants.phase2CancelPrompt, targetWidget: nil, snapshot: snapshot),
            baseSnapshot: snapshot,
            existing: nil,
            preferredGrid: nil,
            allowMovingLocked: false,
            deadlineMs: nil,
            firstRoundVerifyingMessage: nil,
            assembleWidget: { _ in focusWidget },
            onProgress: nil
        )
        let refinerTask = Task<SingleWidgetRefinementOutcome, Error> {
            try await refiner.refineCancellable(input)
        }
        var refinerIter = refinerStarted.makeAsyncIterator()
        _ = await refinerIter.next()
        refinerTask.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await refinerTask.value
        }
    }

    /// 验证 AILayoutDesignService 与 RustPluginGenerationService 在执行中段取消时不落盘、不注册插件且不发 .error。
    @Test
    @MainActor
    func aiLayoutDesignAndRustPluginServicesPropagateCancellationWithoutSideEffects() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let originalGrids = Dictionary(uniqueKeysWithValues: store.currentSnapshot().widgets.map { ($0.id, $0.grid) })
        let (layoutStarted, layoutCont) = AsyncStream<Void>.makeStream()
        let layoutGateway = makeGateway(with: Phase2SuspendingProvider {
            layoutCont.yield()
            layoutCont.finish()
        })
        let layoutService = AILayoutDesignService(
            store: store,
            gateway: layoutGateway,
            critiqueService: VisualCritiqueService(gateway: layoutGateway)
        )
        let layoutCollector = Phase2PlannerStatusCollector()
        let layoutTask = Task<WidgetSubmitPromptResult, Error> {
            try await layoutService.designLayout(
                requestId: LLMTestConstants.phase2CancelRequestId,
                prompt: LLMTestConstants.phase2CancelLayoutPrompt,
                onStatus: { status in layoutCollector.record(status) }
            )
        }
        var layoutIter = layoutStarted.makeAsyncIterator()
        _ = await layoutIter.next()
        layoutTask.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await layoutTask.value
        }
        let gridsAfterCancel = Dictionary(uniqueKeysWithValues: store.currentSnapshot().widgets.map { ($0.id, $0.grid) })
        #expect(gridsAfterCancel == originalGrids)
        #expect(!layoutCollector.statuses.contains { $0.state == .error || $0.state == .ready })

        let (rustStarted, rustCont) = AsyncStream<Void>.makeStream()
        let rustGateway = makeGateway(with: Phase2SuspendingProvider {
            rustCont.yield()
            rustCont.finish()
        })
        let toolchain = makeAvailableStage1Toolchain()
        let compiler = Stage1MockCompiler(toolchain: toolchain)
        let host = Stage1TrackingPluginHost(toolchain: toolchain)
        let rustService = RustPluginGenerationService(
            store: store,
            gateway: rustGateway,
            compiler: compiler,
            host: host,
            maxAuditRetries: 0,
            maxCompileRetries: 0
        )
        let rustCollector = Phase2PlannerStatusCollector()
        let initialCount = store.currentSnapshot().widgets.count
        let rustTask = Task<RustPluginGenerationResult, Error> {
            try await rustService.generateAndInstall(
                prompt: LLMTestConstants.phase2CancelRustPrompt,
                requestId: LLMTestConstants.phase2CancelRequestId,
                onStatus: { status in rustCollector.record(status) }
            )
        }
        var rustIter = rustStarted.makeAsyncIterator()
        _ = await rustIter.next()
        rustTask.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await rustTask.value
        }
        #expect(await host.registerCallCount == 0)
        #expect(store.currentSnapshot().widgets.count == initialCount)
        #expect(!rustCollector.statuses.contains { $0.state == .error || $0.state == .ready })
    }

    /// 验证 design_rust_plugin_widget 的延迟撤销检查点在编译失败时压入 0 条、成功落盘前精准压入 1 条。
    @Test
    @MainActor
    func designRustPluginWidgetDeferredCheckpointPushesZeroOnFailureAndOneOnSuccess() async throws {
        let draftJSON = try makeStage1FullContractDraftJSON(rustSource: LLMTestConstants.stage1ContractRustSource)
        let call = AgentPlannedToolCall(
            callId: LLMTestConstants.phase2CheckpointCallId,
            tool: .designRustPluginWidget,
            arguments: .designRustPluginWidget(prompt: LLMTestConstants.phase2CancelRustPrompt, preferredGrid: nil)
        )
        let toolchain = makeAvailableStage1Toolchain()

        let failStore = try makeAgentDesktopService(includeExistingClock: false)
        let failSessions = AgentSessionStore()
        let failGateway = makeScriptedRustGateway(draftJSON: draftJSON)
        let failRustService = RustPluginGenerationService(
            store: failStore,
            gateway: failGateway,
            compiler: Stage1MockCompiler(
                toolchain: toolchain,
                outcomes: [.failure(.pluginCompileFailed("rustc failed"))]
            ),
            host: Stage1TrackingPluginHost(toolchain: toolchain),
            maxAuditRetries: 0,
            maxCompileRetries: 0
        )
        let failExecutor = AgentToolExecutor(
            store: failStore,
            gateway: failGateway,
            sessionStore: failSessions,
            rustPluginGenerationService: failRustService
        )
        var failContext = makeTurnContext(
            store: failStore,
            sessionId: LLMTestConstants.phase2CheckpointSessionFail,
            turnId: LLMTestConstants.phase2CheckpointTurnFail,
            message: LLMTestConstants.phase2CancelRustPrompt
        )
        let failOutput = await failExecutor.execute(call: call, context: &failContext)
        #expect(failOutput.summary.status == .failed)
        #expect(!failContext.hasSavedCheckpoint)
        #expect(await failSessions.checkpointCount(for: LLMTestConstants.phase2CheckpointSessionFail) == 0)

        let okStore = try makeAgentDesktopService(includeExistingClock: false)
        let okSessions = AgentSessionStore()
        let okGateway = makeScriptedRustGateway(draftJSON: draftJSON)
        let okRustService = RustPluginGenerationService(
            store: okStore,
            gateway: okGateway,
            compiler: Stage1MockCompiler(toolchain: toolchain, outcomes: [.success(())]),
            host: Stage1TrackingPluginHost(toolchain: toolchain),
            maxAuditRetries: 0,
            maxCompileRetries: 0
        )
        let okExecutor = AgentToolExecutor(
            store: okStore,
            gateway: okGateway,
            sessionStore: okSessions,
            rustPluginGenerationService: okRustService
        )
        var okContext = makeTurnContext(
            store: okStore,
            sessionId: LLMTestConstants.phase2CheckpointSessionOk,
            turnId: LLMTestConstants.phase2CheckpointTurnOk,
            message: LLMTestConstants.phase2CancelRustPrompt
        )
        let okOutput = await okExecutor.execute(call: call, context: &okContext)
        #expect(okOutput.summary.status == .completed)
        #expect(okContext.hasSavedCheckpoint)
        #expect(await okSessions.checkpointCount(for: LLMTestConstants.phase2CheckpointSessionOk) == 1)
    }

    /// 构造仅路由至单个自定义 Antigravity 测试提供者的大模型网关。
    private func makeGateway(with provider: any LLMProvider) -> LLMGateway {
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        return LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
    }

    /// 构造针对 rustPluginCodeGen 固定返回指定草稿 JSON 的隔离大模型网关。
    private func makeScriptedRustGateway(draftJSON: String) -> LLMGateway {
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.rustPluginCodeGen: [.success(draftJSON)]]
        )
        return makeGateway(with: provider)
    }

    /// 构造带空待确认锁定守卫的单轮工具执行上下文。
    @MainActor
    private func makeTurnContext(
        store: DesktopStateService,
        sessionId: String,
        turnId: String,
        message: String
    ) -> AgentTurnExecutionContext {
        let guardChecker = LockedWidgetGuard(
            initialSnapshot: store.currentSnapshot(),
            previousPending: nil,
            params: AssistantSendMessageParams(sessionId: sessionId, message: message)
        )
        return AgentTurnExecutionContext(
            sessionId: sessionId,
            turnId: turnId,
            userMessage: message,
            lockedGuard: guardChecker
        )
    }
}

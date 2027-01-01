// 验证 RustPluginGenerationService 无默认超时契约、双通道全阶段心跳转发、显式截止分级收敛与 Agent 进度透传。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 Rust 插件无硬超时常量契约、双通道进度心跳、显式截止分级收敛与 Agent 透传的测试套件。
@Suite
@MainActor
struct RustPluginProgressAndBudgetTests {
    /// 验证 Rust 插件单次生成默认无硬超时（0s）与显式截止下 2s 编译最小剩余契约。
    @Test
    func rustPluginConstantsAndRequestTimeoutMatchContract() async throws {
        #expect(LLMConstants.rustPluginCodeGenTimeoutSeconds == LLMTestConstants.expectedRustCodeGenTimeoutSeconds)
        #expect(
            LLMConstants.rustPluginMinLocalCompileRemainingSeconds
                == LLMTestConstants.expectedRustMinLocalCompileRemainingSeconds
        )

        let store = try makeAgentDesktopService(includeExistingClock: false)
        let validDraft = try makeRustProgressDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let provider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in validDraft }
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let service = makeRustProgressService(store: store, provider: provider, clock: clock)

        _ = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
        let sent = try #require(provider.requests().first)
        #expect(sent.taskKind == .rustPluginCodeGen)
        #expect(sent.timeoutSeconds == LLMConstants.noTimeoutSeconds)
    }

    /// 验证 generateAndInstall 在审计自修正与编译自修正全阶段同步驱动 planner.status 与 assistant.progress 心跳。
    @Test
    func generateAndInstallEmitsDualChannelHeartbeatsAcrossAuditAndCompileRetries() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let unsafeDraft = try makeRustProgressDraftJSON(rustSource: LLMTestConstants.rustPluginUnsafeSource)
        let safeDraft = try makeRustProgressDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let provider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, index in
            index == 0 ? unsafeDraft : safeDraft
        }
        let compiler = ProgressMockCompiler(
            toolchain: makeRustProgressToolchain(),
            outcomes: [
                .failure(.pluginCompileFailed(LLMTestConstants.rustProgressCompileError)),
                .success(()),
            ]
        )
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let service = makeRustProgressService(store: store, provider: provider, compiler: compiler, clock: clock)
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

    /// 验证外部 deadlineMs 剩余不足 15s 时提前停止审计自修正重试且不调用编译器。
    @Test
    func generateAndInstallStopsAuditRetryWhenExternalDeadlineIsTight() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let unsafeDraft = try makeRustProgressDraftJSON(rustSource: LLMTestConstants.rustPluginUnsafeSource)
        let provider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in
            clock.advance(by: LLMTestConstants.rustBudgetConsumedBeforeRetrySeconds)
            return unsafeDraft
        }
        let compiler = ProgressMockCompiler(toolchain: makeRustProgressToolchain())
        let service = makeRustProgressService(store: store, provider: provider, compiler: compiler, clock: clock)
        let tightDeadlineMs = clock.nowTimestampMs()
            + Int64((LLMTestConstants.rustBudgetTightExternalSeconds * CoreConstants.millisecondsPerSecond).rounded())

        do {
            _ = try await service.generateAndInstall(
                prompt: LLMTestConstants.rustPluginPrompt,
                deadlineMs: tightDeadlineMs
            )
            Issue.record("Expected pluginAuditFailed due to exhausted external deadline")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginAuditFailed)
            #expect(error.userMessage.contains(LLMConstants.rustPluginStatusBudgetExceeded))
        }
        #expect(provider.requests().count == 1)
        #expect(compiler.compileCount() == 0)
    }

    /// 验证显式 240s 外部截止下剩余 10s（介于 2s 与 15s 之间）仍放行本机 rustc 编译并顺利完成落位。
    @Test
    func generateAndInstallProceedsLocalCompileWithTenSecondsRemaining() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let safeDraft = try makeRustProgressDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let provider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in
            clock.advance(by: LLMTestConstants.rustBudgetConsumedBeforeCompileSeconds)
            return safeDraft
        }
        let compiler = ProgressMockCompiler(toolchain: makeRustProgressToolchain())
        let service = makeRustProgressService(store: store, provider: provider, compiler: compiler, clock: clock)
        let deadlineMs = clock.nowTimestampMs()
            + Int64((LLMTestConstants.rustExplicitDeadlineWindowSeconds * CoreConstants.millisecondsPerSecond).rounded())

        let result = try await service.generateAndInstall(
            prompt: LLMTestConstants.rustPluginPrompt,
            deadlineMs: deadlineMs
        )
        #expect(result.widget.pluginId == LLMTestConstants.rustPluginId)
        #expect(provider.requests().count == 1)
        #expect(compiler.compileCount() == 1)
    }

    /// 验证显式外部截止仅剩 10s 且首次编译失败时按 15s 门槛停止重试并抛出 pluginCompileFailed。
    @Test
    func generateAndInstallStopsCompileRepairRetryWhenTenSecondsRemain() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let safeDraft = try makeRustProgressDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let provider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in
            clock.advance(by: LLMTestConstants.rustBudgetConsumedBeforeCompileSeconds)
            return safeDraft
        }
        let compiler = ProgressMockCompiler(
            toolchain: makeRustProgressToolchain(),
            outcomes: [.failure(.pluginCompileFailed(LLMTestConstants.rustProgressCompileError))]
        )
        let service = makeRustProgressService(store: store, provider: provider, compiler: compiler, clock: clock)
        let deadlineMs = clock.nowTimestampMs()
            + Int64((LLMTestConstants.rustExplicitDeadlineWindowSeconds * CoreConstants.millisecondsPerSecond).rounded())

        do {
            _ = try await service.generateAndInstall(
                prompt: LLMTestConstants.rustPluginPrompt,
                deadlineMs: deadlineMs
            )
            Issue.record("Expected pluginCompileFailed when compile retry budget is below 15s")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginCompileFailed)
            #expect(error.userMessage.contains(LLMConstants.rustPluginStatusBudgetExceeded))
        }
        #expect(provider.requests().count == 1)
        #expect(compiler.compileCount() == 1)
    }

    /// 验证显式外部截止本机编译前剩余不足 2s 时跳过编译，而无外部截止时长耗时仍正常编译修复并落位。
    @Test
    func generateAndInstallSkipsLocalCompileWhenBelowTwoSecondsRemaining() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let safeDraft = try makeRustProgressDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let provider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { _, _ in
            clock.advance(by: LLMTestConstants.rustBudgetConsumedBelowLocalCompileSeconds)
            return safeDraft
        }
        let compiler = ProgressMockCompiler(toolchain: makeRustProgressToolchain())
        let service = makeRustProgressService(store: store, provider: provider, compiler: compiler, clock: clock)
        let deadlineMs = clock.nowTimestampMs()
            + Int64((LLMTestConstants.rustExplicitDeadlineWindowSeconds * CoreConstants.millisecondsPerSecond).rounded())

        do {
            _ = try await service.generateAndInstall(
                prompt: LLMTestConstants.rustPluginPrompt,
                deadlineMs: deadlineMs
            )
            Issue.record("Expected pluginCompileFailed when remaining local compile budget drops below 2s")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginCompileFailed)
            #expect(error.code != .llmUnavailable)
            #expect(error.userMessage == LLMConstants.rustPluginStatusBudgetExceeded)
        }
        #expect(provider.requests().count == 1)
        #expect(compiler.compileCount() == 0)

        let noDeadlineResult = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
        #expect(noDeadlineResult.widget.pluginId == LLMTestConstants.rustPluginId)
        #expect(compiler.compileCount() == 1)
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
        let safeDraft = try makeRustProgressDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let provider = RustClockSteppingProvider(id: LLMConstants.providerIdAntigravity) { request, _ in
            request.taskKind == .agentStep ? stepJSON : safeDraft
        }
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let gateway = makeRustProgressFixedGateway(provider: provider, clock: clock)
        let rustService = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: ProgressMockCompiler(toolchain: makeRustProgressToolchain()),
            host: ProgressMockHost(toolchain: makeRustProgressToolchain()),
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
}

// 验证四通道无硬超时语义、网关零超时截止钳制与设计工具真实错误透传回归契约。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖设计工具通道异常与审计违规真实透传、四通道无超时映射及网关零超时截止钳制的测试套件。
@Suite
struct NoTimeoutAndDesignErrorPassthroughTests {
    /// 验证 design_widget 与 beautify_or_edit_widget 遇 llmUnavailable 时透传通道错误且绝不误报审计失败。
    @Test
    @MainActor
    func designToolsPassthroughProviderFailureWithoutMisreportingAuditError() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let providerError = SmartDesktopError.llmUnavailable(LLMTestConstants.designProviderChannelFailureDetail)
        let (gateway, _) = makeAgentGateway(stepOutputs: [], generationOutputs: [.failure(providerError), .failure(providerError)])
        let executor = AgentToolExecutor(store: store, gateway: gateway, sessionStore: AgentSessionStore())
        var context = makeDesignErrorTurnContext(store: store)

        let createOutput = await executor.execute(
            call: AgentPlannedToolCall(
                callId: LLMTestConstants.designErrorCallIdCreate,
                tool: .designWidget,
                arguments: .designWidget(prompt: LLMTestConstants.agentDesignPrompt, preferredGrid: nil)
            ),
            context: &context
        )
        assertProviderFailureOutput(createOutput, expectedPrefix: LLMConstants.agentDesignCreateProviderFailedPrefix)

        let editOutput = await executor.execute(
            call: AgentPlannedToolCall(
                callId: LLMTestConstants.designErrorCallIdEdit,
                tool: .beautifyOrEditWidget,
                arguments: .beautifyOrEditWidget(
                    widgetId: LLMTestConstants.agentClockWidgetId,
                    prompt: LLMTestConstants.agentBeautifyPrompt,
                    targetGrid: nil
                )
            ),
            context: &context
        )
        assertProviderFailureOutput(editOutput, expectedPrefix: LLMConstants.agentDesignEditProviderFailedPrefix)
    }

    /// 验证 design_widget 与 beautify_or_edit_widget 遇沙箱违规 llmInvalidOutput 时完整透传具体违规明细。
    @Test
    @MainActor
    func designToolsPassthroughSandboxAuditViolationDetailsToModelObservation() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let repeatedUnsafe = Array(
            repeating: Result<String, SmartDesktopError>.success(LLMTestConstants.unsafeSandboxDraftJSON),
            count: (LLMConstants.maxSandboxAuditRetryCount + 1) * 2
        )
        let (gateway, _) = makeAgentGateway(stepOutputs: [], generationOutputs: repeatedUnsafe)
        let executor = AgentToolExecutor(store: store, gateway: gateway, sessionStore: AgentSessionStore())
        var context = makeDesignErrorTurnContext(store: store)

        let createOutput = await executor.execute(
            call: AgentPlannedToolCall(
                callId: LLMTestConstants.designErrorCallIdCreate,
                tool: .designWidget,
                arguments: .designWidget(prompt: LLMTestConstants.sandboxPromptText, preferredGrid: nil)
            ),
            context: &context
        )
        assertAuditFailureOutput(createOutput, expectedPrefix: LLMConstants.agentDesignCreateAuditFailedPrefix)

        let editOutput = await executor.execute(
            call: AgentPlannedToolCall(
                callId: LLMTestConstants.designErrorCallIdEdit,
                tool: .beautifyOrEditWidget,
                arguments: .beautifyOrEditWidget(
                    widgetId: LLMTestConstants.agentClockWidgetId,
                    prompt: LLMTestConstants.agentBeautifyPrompt,
                    targetGrid: nil
                )
            ),
            context: &context
        )
        assertAuditFailureOutput(editOutput, expectedPrefix: LLMConstants.agentDesignEditAuditFailedPrefix)
    }

    /// 验证 AntigravityCLIProvider 零超时传 0s 与零进程超时，显式正数超时与健康检查均正确钳制。
    @Test
    func antigravityCLIProviderResolvesZeroExplicitAndHealthCheckTimeouts() async throws {
        let runner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: LLMTestConstants.agyStructuredEnvelopeStdout, stderr: "")
        }
        let locator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) {
            $0 == LLMTestConstants.fakeAgyBinaryPath
        }
        let provider = AntigravityCLIProvider(processRunner: runner, binaryLocator: locator)

        _ = try await provider.complete(makeSampleRequest(timeoutSeconds: LLMConstants.noTimeoutSeconds))
        _ = try await provider.complete(makeSampleRequest(timeoutSeconds: LLMTestConstants.explicitPositiveTimeoutSeconds))
        _ = await provider.healthCheck()

        let calls = runner.calls()
        #expect(calls.count == 3)

        let zeroTimeoutIdx = try #require(calls[0].arguments.firstIndex(of: LLMConstants.agyFlagPrintTimeout))
        #expect(calls[0].arguments[zeroTimeoutIdx + 1] == LLMConstants.agyNoPrintTimeoutValue)
        #expect(calls[0].timeoutSeconds == LLMConstants.noTimeoutSeconds)

        let positiveTimeoutIdx = try #require(calls[1].arguments.firstIndex(of: LLMConstants.agyFlagPrintTimeout))
        #expect(calls[1].arguments[positiveTimeoutIdx + 1] == LLMTestConstants.expectedExplicitTwentyFivePrintArg)
        #expect(calls[1].timeoutSeconds == LLMTestConstants.explicitPositiveTimeoutSeconds + LLMConstants.cliProcessGraceSeconds)

        #expect(calls[2].timeoutSeconds == LLMConstants.healthCheckTimeoutSeconds)
    }

    /// 验证 CodexCLIProvider 零超时传入零秒子进程超时（绝非 10s），显式正数超时正常叠加宽限秒数。
    @Test
    func codexCLIProviderResolvesZeroTimeoutWithoutGraceAndAddsGraceForPositiveTimeout() async throws {
        let runner = MultimodalProcessRunner { args, _ in
            if let outIdx = args.firstIndex(of: LLMConstants.codexFlagOutputFile),
               args.indices.contains(outIdx + 1) {
                try Data(LLMTestConstants.codexOutputFilePayload.utf8).write(
                    to: URL(fileURLWithPath: args[outIdx + 1])
                )
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let locator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) {
            $0 == LLMTestConstants.fakeCodexBinaryPath
        }
        let provider = CodexCLIProvider(processRunner: runner, binaryLocator: locator)

        _ = try await provider.complete(makeSampleRequest(timeoutSeconds: LLMConstants.noTimeoutSeconds))
        _ = try await provider.complete(makeSampleRequest(timeoutSeconds: LLMTestConstants.explicitPositiveTimeoutSeconds))

        let calls = runner.calls()
        #expect(calls.count == 2)
        #expect(calls[0].timeoutSeconds == LLMConstants.noTimeoutSeconds)
        #expect(calls[0].timeoutSeconds != LLMTestConstants.unexpectedCodexGraceTimeoutSeconds)
        #expect(calls[1].timeoutSeconds == LLMTestConstants.explicitPositiveTimeoutSeconds + LLMConstants.cliProcessGraceSeconds)
    }

    /// 验证 LocalLLMProvider 与 GeminiAPIProvider 对非正超时映射 86400s 并对正数超时原样透传。
    @Test
    func httpProvidersMapNonPositiveTimeoutsToUnlimitedIntervalAndPreservePositiveTimeout() async throws {
        let localTransport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMTestConstants.httpStatusOK,
                data: Data(LLMTestConstants.ollamaChatResponseJSON.utf8)
            )
        }
        let localProvider = LocalLLMProvider(
            protocolKind: .ollama,
            baseURL: LLMTestConstants.ollamaBaseURL,
            modelName: LLMTestConstants.ollamaModelName,
            transport: localTransport
        )
        _ = try await localProvider.complete(makeSampleRequest(timeoutSeconds: LLMConstants.noTimeoutSeconds))
        _ = try await localProvider.complete(makeSampleRequest(timeoutSeconds: LLMTestConstants.negativeTimeoutSentinelSeconds))
        _ = try await localProvider.complete(makeSampleRequest(timeoutSeconds: LLMTestConstants.explicitPositiveTimeoutSeconds))

        let localRequests = localTransport.requests()
        #expect(localRequests.count == 3)
        #expect(localRequests[0].timeoutInterval == LLMTestConstants.expectedUnlimitedHTTPSeconds)
        #expect(localRequests[1].timeoutInterval == LLMTestConstants.expectedUnlimitedHTTPSeconds)
        #expect(localRequests[2].timeoutInterval == LLMTestConstants.explicitPositiveTimeoutSeconds)

        let geminiTransport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMTestConstants.httpStatusOK,
                data: Data(LLMTestConstants.geminiResponseJSON.utf8)
            )
        }
        let geminiProvider = GeminiAPIProvider(
            credentialStore: StaticCredentialStore(key: LLMTestConstants.sampleGeminiKey),
            transport: geminiTransport
        )
        _ = try await geminiProvider.complete(makeSampleRequest(timeoutSeconds: LLMConstants.noTimeoutSeconds))
        _ = try await geminiProvider.complete(makeSampleRequest(timeoutSeconds: LLMTestConstants.negativeTimeoutSentinelSeconds))
        _ = try await geminiProvider.complete(makeSampleRequest(timeoutSeconds: LLMTestConstants.explicitPositiveTimeoutSeconds))

        let geminiRequests = geminiTransport.requests()
        #expect(geminiRequests.count == 3)
        #expect(geminiRequests[0].timeoutInterval == LLMTestConstants.expectedUnlimitedHTTPSeconds)
        #expect(geminiRequests[1].timeoutInterval == LLMTestConstants.expectedUnlimitedHTTPSeconds)
        #expect(geminiRequests[2].timeoutInterval == LLMTestConstants.explicitPositiveTimeoutSeconds)
    }

    /// 验证 LLMGateway 生图请求在无截止时保留零超时，在显式截止时将零超时钳制为剩余秒数而非零。
    @Test
    @MainActor
    func llmGatewayClampsZeroTimeoutImageRequestsWhenExplicitDeadlineProvided() async throws {
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let imageProvider = RecordingImageTimeoutProvider(id: LLMConstants.providerIdGemini)
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .gemini),
            antigravityProvider: unused,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: imageProvider,
            clock: clock
        )
        let zeroTimeoutImageRequest = LLMImageGenerationRequest(
            prompt: LLMTestConstants.wallpaperPromptSample,
            aspectRatio: CoreConstants.wallpaperDefaultAspectRatio,
            appearance: .dark,
            timeoutSeconds: LLMConstants.noTimeoutSeconds
        )
        let deadlineMs = clock.nowTimestampMs()
            + Int64((LLMTestConstants.gatewayImageClampRemainingSeconds * CoreConstants.millisecondsPerSecond).rounded())

        _ = try await gateway.generateImage(zeroTimeoutImageRequest, deadlineMs: nil)
        _ = try await gateway.generateImage(zeroTimeoutImageRequest, deadlineMs: deadlineMs)

        let captured = imageProvider.capturedTimeouts()
        #expect(captured.count == 2)
        #expect(captured[0] == LLMConstants.noTimeoutSeconds)
        #expect(captured[1] == LLMTestConstants.gatewayImageClampRemainingSeconds)
    }

    /// 验证默认生产 HTTP 传输会话配置无硬限请求超时且资源超时不低于二十四小时。
    @Test
    func defaultHTTPTransportSessionConfiguresUnlimitedRequestAndResourceTimeouts() {
        let config = URLSessionHTTPTransport.defaultSession.configuration
        #expect(config.timeoutIntervalForRequest == LLMConstants.unlimitedHTTPTimeoutSeconds)
        #expect(config.timeoutIntervalForRequest == LLMTestConstants.expectedUnlimitedHTTPSeconds)
        #expect(config.timeoutIntervalForResource >= LLMConstants.unlimitedHTTPTimeoutSeconds)
    }

    /// 验证设计工具失败输出对密钥、主目录路径与隐私域名执行脱敏且模型观测绝不重复拼接明细。
    @Test
    @MainActor
    func makeDraftFailureOutputRedactsSecretsAndAvoidsDetailDuplication() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let providerError = SmartDesktopError.llmUnavailable(LLMTestConstants.designFailureSecretRawDetail)
        let auditError = SmartDesktopError.llmInvalidOutput(LLMTestConstants.designFailureSecretRawDetail)
        let (gateway, _) = makeAgentGateway(
            stepOutputs: [],
            generationOutputs: [.failure(providerError), .failure(auditError)]
        )
        let executor = AgentToolExecutor(
            store: store,
            gateway: gateway,
            sessionStore: AgentSessionStore(),
            redactor: PrivacyRedactor(homeDirectoryPath: LLMTestConstants.fakeHomeDir)
        )
        var context = makeDesignErrorTurnContext(store: store)

        let createOutput = await executor.execute(
            call: AgentPlannedToolCall(
                callId: LLMTestConstants.designErrorCallIdCreate,
                tool: .designWidget,
                arguments: .designWidget(prompt: LLMTestConstants.agentDesignPrompt, preferredGrid: nil)
            ),
            context: &context
        )
        assertRedactedWithoutDuplication(createOutput)

        let editOutput = await executor.execute(
            call: AgentPlannedToolCall(
                callId: LLMTestConstants.designErrorCallIdEdit,
                tool: .beautifyOrEditWidget,
                arguments: .beautifyOrEditWidget(
                    widgetId: LLMTestConstants.agentClockWidgetId,
                    prompt: LLMTestConstants.agentBeautifyPrompt,
                    targetGrid: nil
                )
            ),
            context: &context
        )
        assertRedactedWithoutDuplication(editOutput)
    }

    /// 断言设计工具失败摘要与模型观测均完成三类敏感信息脱敏且模型观测仅包含单次明细。
    private func assertRedactedWithoutDuplication(_ output: AgentToolExecutionOutput) {
        let texts = [output.summary.summary, output.observationForModel]
        for text in texts {
            #expect(!text.contains(LLMTestConstants.sampleOpenAIKey))
            #expect(!text.contains(LLMTestConstants.fakeHomeDir))
            #expect(!text.contains(LLMTestConstants.leakedBlockedDomainSnippet))
            #expect(text.contains(LLMConstants.redactedAPIKeyToken))
            #expect(text.contains(LLMTestConstants.expectedRedactedPath))
            #expect(text.contains(LLMConstants.redactedPrivateURLToken))
            #expect(text.contains(LLMTestConstants.designRedactionMarker))
        }
        #expect(!output.observationForModel.contains(LLMTestConstants.designRedactionPipeSeparator))
        let parts = output.observationForModel.components(separatedBy: LLMTestConstants.designRedactionMarker)
        #expect(parts.count == LLMTestConstants.expectedSingleOccurrencePartsCount)
    }

    /// 断言通道异常失败输出明确汇报 provider_failed 与真实明细且不含审计失败误报文本。
    private func assertProviderFailureOutput(_ output: AgentToolExecutionOutput, expectedPrefix: String) {
        #expect(output.summary.status == .failed)
        #expect(output.errorKind == LLMConstants.agentErrorKindProviderFailed)
        #expect(output.summary.summary.contains(expectedPrefix))
        #expect(output.summary.summary.contains(LLMTestConstants.designProviderChannelFailureDetail))
        #expect(!output.summary.summary.contains(LLMTestConstants.forbiddenAuditErrorFragment))
        #expect(output.observationForModel.contains(LLMConstants.agentErrorKindProviderFailed))
        #expect(output.observationForModel.contains(LLMTestConstants.designProviderChannelFailureDetail))
        #expect(!output.observationForModel.contains(LLMTestConstants.forbiddenAuditErrorFragment))
        #expect(!output.observationForModel.contains(LLMTestConstants.designRedactionPipeSeparator))
    }

    /// 断言沙箱审计违规失败输出明确汇报 generation_failed 并在模型观测中包含具体违规明细。
    private func assertAuditFailureOutput(_ output: AgentToolExecutionOutput, expectedPrefix: String) {
        #expect(output.summary.status == .failed)
        #expect(output.errorKind == LLMConstants.agentErrorKindGenerationFailed)
        #expect(output.summary.summary.contains(expectedPrefix))
        #expect(output.summary.summary.contains(LLMTestConstants.ruleNetworkFetch))
        #expect(output.observationForModel.contains(LLMConstants.agentErrorKindGenerationFailed))
        #expect(output.observationForModel.contains(LLMTestConstants.ruleNetworkFetch))
        #expect(!output.observationForModel.contains(LLMTestConstants.designRedactionPipeSeparator))
    }

    /// 构造用于设计工具错误透传测试的单轮工具执行上下文。
    @MainActor
    private func makeDesignErrorTurnContext(store: DesktopStateService) -> AgentTurnExecutionContext {
        let snapshot = store.currentSnapshot()
        let params = AssistantSendMessageParams(
            sessionId: LLMTestConstants.agentSessionPrimary,
            message: LLMTestConstants.agentBeautifyPrompt
        )
        return AgentTurnExecutionContext(
            sessionId: LLMTestConstants.agentSessionPrimary,
            turnId: LLMTestConstants.designErrorTurnId,
            userMessage: LLMTestConstants.agentBeautifyPrompt,
            lockedGuard: LockedWidgetGuard(initialSnapshot: snapshot, previousPending: nil, params: params)
        )
    }

    /// 构造携带指定超时秒数的标准大模型补全请求样本。
    private func makeSampleRequest(timeoutSeconds: TimeInterval) -> LLMRequest {
        LLMRequest(
            taskKind: .widgetSandboxCodeGen,
            systemPrompt: LLMTestConstants.sampleSystemPrompt,
            userPrompt: LLMTestConstants.sampleUserPrompt,
            jsonSchema: LLMTestConstants.sampleJSONSchema,
            timeoutSeconds: timeoutSeconds
        )
    }
}

/// 记录生图请求实际收到超时秒数并返回最小合法图像载荷的线程安全提供者桩。
private final class RecordingImageTimeoutProvider: LLMProvider, ImageGeneratingProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let lock = NSLock()
    private var timeouts: [TimeInterval] = []

    /// 使用指定通道标识初始化生图超时记录测试桩。
    init(id: String) {
        self.id = id
        displayName = id
    }

    /// 文本补全分支直接返回标准 Schema 草稿样本。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        LLMResponse(
            providerId: id,
            modelName: "\(id)-model",
            content: LLMTestConstants.validSchemaDraftJSON,
            latencyMs: LLMTestConstants.scriptedLatencyMs
        )
    }

    /// 记录入站生图请求的超时秒数并返回模拟 PNG 载荷。
    func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse {
        lock.withLock { timeouts.append(request.timeoutSeconds) }
        return try makeSampleImageResponse(providerId: id)
    }

    /// 返回固定就绪的通道健康状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }

    /// 返回迄今捕获的全部生图请求超时秒数列表。
    func capturedTimeouts() -> [TimeInterval] {
        lock.withLock { timeouts }
    }
}

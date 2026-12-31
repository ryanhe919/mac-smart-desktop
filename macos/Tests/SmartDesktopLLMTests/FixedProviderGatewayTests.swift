// 验证 LLMGateway 严格固定单通道调度、预算钳制、本地生图阻断与自修正重试进度回调。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 线程安全收集网关自修正重试进度文本的轻量记录器。
private final class ProgressTextCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var messages: [String] = []

    /// 追加一条异步推送的进度提示文案。
    func append(_ message: String) {
        lock.withLock { messages.append(message) }
    }

    /// 返回迄今收集的全部进度文本快照。
    func snapshot() -> [String] {
        lock.withLock { messages }
    }
}

/// 记录文本与生图请求、支持按次推进时钟并按脚本队列返回或抛错的多功能提供者桩。
private final class FixedChannelTestProvider: LLMProvider, ImageGeneratingProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let lock = NSLock()
    private var textOutcomes: [Result<String, SmartDesktopError>]
    private var imageOutcomes: [Result<LLMImageGenerationResponse, SmartDesktopError>]
    private var capturedTextRequests: [LLMRequest] = []
    private var capturedImageRequests: [LLMImageGenerationRequest] = []

    /// 使用通道标识与文本/生图脚本结果队列初始化固定通道测试桩。
    init(
        id: String,
        textOutcomes: [Result<String, SmartDesktopError>] = [],
        imageOutcomes: [Result<LLMImageGenerationResponse, SmartDesktopError>] = []
    ) {
        self.id = id
        displayName = id
        self.textOutcomes = textOutcomes
        self.imageOutcomes = imageOutcomes
    }

    /// 记录文本请求并弹出下一条预设结果或抛出不可用错误。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        let outcome = lock.withLock { () -> Result<String, SmartDesktopError> in
            capturedTextRequests.append(request)
            if textOutcomes.isEmpty {
                return .failure(.llmUnavailable(LLMTestConstants.fixedProviderFailureMessage))
            }
            return textOutcomes.removeFirst()
        }
        let content = try outcome.get()
        return LLMResponse(
            providerId: id,
            modelName: "\(id)-model",
            content: content,
            latencyMs: LLMTestConstants.scriptedLatencyMs
        )
    }

    /// 记录生图请求并弹出下一条预设响应或抛出不可用错误。
    func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse {
        let outcome = lock.withLock { () -> Result<LLMImageGenerationResponse, SmartDesktopError> in
            capturedImageRequests.append(request)
            if imageOutcomes.isEmpty {
                return .failure(.llmUnavailable(LLMTestConstants.fixedProviderFailureMessage))
            }
            return imageOutcomes.removeFirst()
        }
        return try outcome.get()
    }

    /// 返回固定就绪的测试通道健康状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }

    /// 返回迄今收到的全部文本请求快照。
    func textRequests() -> [LLMRequest] {
        lock.withLock { capturedTextRequests }
    }

    /// 返回迄今收到的全部生图请求快照。
    func imageRequests() -> [LLMImageGenerationRequest] {
        lock.withLock { capturedImageRequests }
    }
}

/// 覆盖 LLMGateway 严格固定单通道、生图预算钳制与审计自修正进度推送的测试套件。
@Suite
@MainActor
struct FixedProviderGatewayTests {
    /// 验证四个固定单选通道对所有任务类型均只返回唯一提供者、失败绝不切换且诊断恒为 usedFallback == false。
    @Test
    func strictFixedProviderNeverFallsBackAcrossAllChoicesAndTaskKinds() async throws {
        let agy = FixedChannelTestProvider(
            id: LLMConstants.providerIdAntigravity,
            textOutcomes: [.failure(.llmUnavailable(LLMTestConstants.fixedProviderFailureMessage))]
        )
        let codex = FixedChannelTestProvider(
            id: LLMConstants.providerIdCodex,
            textOutcomes: [.success(LLMTestConstants.validSchemaDraftJSON)]
        )
        let local = FixedChannelTestProvider(
            id: LLMConstants.providerIdLocal,
            textOutcomes: [.failure(.llmUnavailable(LLMTestConstants.fixedProviderFailureMessage))]
        )
        let gemini = FixedChannelTestProvider(
            id: LLMConstants.providerIdGemini,
            textOutcomes: [.success(LLMTestConstants.validSchemaDraftJSON)]
        )
        let recorder = DiagnosticsRecorder()
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: agy,
            codexProvider: codex,
            localProvider: local,
            geminiProvider: gemini,
            diagnosticsRecorder: recorder
        )

        try await assertOrderedSingleProvider(gateway: gateway, choice: .antigravity, expectedId: LLMConstants.providerIdAntigravity)
        await assertThrowsCode(.llmUnavailable) { _ = try await gateway.complete(makeRequest()) }
        #expect(agy.textRequests().count == 1)
        #expect(codex.textRequests().isEmpty && local.textRequests().isEmpty && gemini.textRequests().isEmpty)

        try await assertOrderedSingleProvider(gateway: gateway, choice: .codex, expectedId: LLMConstants.providerIdCodex)
        #expect(try await gateway.complete(makeRequest()).providerId == LLMConstants.providerIdCodex)

        try await assertOrderedSingleProvider(gateway: gateway, choice: .local, expectedId: LLMConstants.providerIdLocal)
        await assertThrowsCode(.llmUnavailable) { _ = try await gateway.complete(makeRequest()) }

        try await assertOrderedSingleProvider(gateway: gateway, choice: .gemini, expectedId: LLMConstants.providerIdGemini)
        #expect(try await gateway.complete(makeRequest()).providerId == LLMConstants.providerIdGemini)

        let routes = recorder.snapshot().llmRoutes
        #expect(routes.count == 4)
        #expect(routes.allSatisfy { !$0.usedFallback })
    }

    /// 验证 generateImage 支持截止时间钳制超时、剩余不足十五秒直接拦截及 local 通道零调用直抛错误。
    @Test
    func generateImageClampsDeadlineBlocksLowBudgetAndRejectsLocalChoice() async throws {
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.deadlineInitialSeconds)
        let sampleImg = try makeSampleImageResponse(providerId: LLMConstants.providerIdGemini)
        let gemini = FixedChannelTestProvider(
            id: LLMConstants.providerIdGemini,
            imageOutcomes: [.success(sampleImg)]
        )
        let agy = FixedChannelTestProvider(id: LLMConstants.providerIdAntigravity)
        let codex = FixedChannelTestProvider(id: LLMConstants.providerIdCodex)
        let local = FixedChannelTestProvider(id: LLMConstants.providerIdLocal)
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .gemini),
            antigravityProvider: agy,
            codexProvider: codex,
            localProvider: local,
            geminiProvider: gemini,
            clock: clock
        )

        let clampDeadlineMs = makeDeadlineMs(clock: clock, seconds: LLMTestConstants.imageClampRemainingSeconds)
        let request = LLMImageGenerationRequest(
            prompt: LLMTestConstants.wallpaperPromptSample,
            aspectRatio: CoreConstants.wallpaperDefaultAspectRatio,
            appearance: .dark,
            timeoutSeconds: LLMTestConstants.imageClampOriginalTimeoutSeconds
        )
        _ = try await gateway.generateImage(request, deadlineMs: clampDeadlineMs)
        #expect(gemini.imageRequests().first?.timeoutSeconds == LLMTestConstants.imageClampRemainingSeconds)

        let tightDeadlineMs = makeDeadlineMs(clock: clock, seconds: LLMTestConstants.imageBelowBudgetRemainingSeconds)
        await assertThrowsCode(.llmUnavailable) {
            _ = try await gateway.generateImage(request, deadlineMs: tightDeadlineMs)
        }
        #expect(gemini.imageRequests().count == 1)

        await gateway.updatePreferences(AIProviderPreferences(selectedProvider: .local))
        #expect(await gateway.orderedImageProviders().isEmpty)
        await assertThrowsCode(.llmUnavailable) {
            _ = try await gateway.generateImage(request)
        }
        #expect(agy.imageRequests().isEmpty && codex.imageRequests().isEmpty && local.imageRequests().isEmpty)
    }

    /// 验证 generateVerifiedDraft 在审计失败触发自修正重试时按轮次准确推送 onProgress 提示文案。
    @Test
    func generateVerifiedDraftEmitsOnProgressForEachSelfCorrectionRetry() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let provider = FixedChannelTestProvider(
            id: LLMConstants.providerIdAntigravity,
            textOutcomes: [
                .success(LLMTestConstants.malformedDraftJSON),
                .success(LLMTestConstants.unsafeSandboxDraftJSON),
                .success(LLMTestConstants.validSandboxDraftJSON),
            ]
        )
        let unused = FixedChannelTestProvider(id: LLMTestConstants.unusedProviderId)
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
        let collector = ProgressTextCollector()
        let context = WidgetPromptContext(
            userPrompt: LLMTestConstants.sandboxPromptText,
            snapshot: store.currentSnapshot()
        )

        let verified = try await gateway.generateVerifiedDraft(
            context: context,
            onProgress: { message in collector.append(message) }
        )
        #expect(verified.draft.renderMode == .sandbox)
        #expect(collector.snapshot() == [
            String(format: LLMConstants.gatewayDraftAuditRetryProgressFormat, 1, LLMConstants.maxSandboxAuditRetryCount),
            String(format: LLMConstants.gatewayDraftAuditRetryProgressFormat, 2, LLMConstants.maxSandboxAuditRetryCount),
        ])
    }

    /// 切换固定通道并校验全部任务类型下 orderedProviders 均只返回该唯一通道。
    private func assertOrderedSingleProvider(
        gateway: LLMGateway,
        choice: AIProviderChoice,
        expectedId: String
    ) async throws {
        await gateway.updatePreferences(AIProviderPreferences(selectedProvider: choice))
        for kind in [
            LLMTaskKind.contextSummarize,
            .widgetSchemaGen,
            .widgetSandboxCodeGen,
            .agentStep,
            .rustPluginCodeGen,
        ] {
            #expect(await gateway.orderedProviders(for: kind).map(\.id) == [expectedId])
        }
    }

    /// 构造标准文本补全测试请求。
    private func makeRequest() -> LLMRequest {
        LLMRequest(
            taskKind: .widgetSchemaGen,
            systemPrompt: LLMTestConstants.sampleSystemPrompt,
            userPrompt: LLMTestConstants.sampleUserPrompt
        )
    }

    /// 按测试时钟当前时刻与给定剩余秒数计算毫秒截止时间戳。
    private func makeDeadlineMs(clock: MutableTestClock, seconds: TimeInterval) -> Int64 {
        clock.nowTimestampMs() + Int64((seconds * CoreConstants.millisecondsPerSecond).rounded())
    }

    /// 断言异步操作抛出匹配指定错误码的 SmartDesktopError。
    private func assertThrowsCode(
        _ expected: BridgeErrorCode,
        operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            Issue.record("Expected SmartDesktopError.\(expected.rawValue)")
        } catch let error as SmartDesktopError {
            #expect(error.code == expected)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}

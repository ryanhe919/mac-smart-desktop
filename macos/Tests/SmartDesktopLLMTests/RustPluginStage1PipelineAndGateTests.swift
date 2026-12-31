// 验证 B1 微调保留 pluginId、锁 HTML 仅修 Rust 编译修复与 samplePayloads 实景离屏视觉门禁。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 B1 微调保绑定、锁 HTML 仅修 Rust 编译修复与 samplePayloads 实景离屏视觉门禁的测试套件。
@Suite
@MainActor
struct RustPluginStage1PipelineAndGateTests {
    /// 验证 B1：WidgetGenerationService.handlePrompt 微调已有 pluginId 非空沙箱小组件后完整保留 pluginId。
    @Test
    func widgetGenerationServicePreservesPluginIdWhenTweakingPluginSandboxWidget() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let existing = makeBoundSandboxWidgetForTweak()
        _ = try store.upsertGeneratedWidget(existing, isNew: true)
        _ = try store.setLocked(widgetId: existing.id, locked: true)

        let tweakedDraftJSON = try makeStage1SandboxWidgetDraftJSON(
            title: LLMTestConstants.stage1TweakUpdatedTitle,
            html: LLMTestConstants.stage1TweakUpdatedHTML,
            storage: true
        )
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.widgetSandboxCodeGen: [.success(tweakedDraftJSON)]]
        )
        let service = WidgetGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            visualVerifier: nil
        )
        let collector = ReviewStatusCollector()
        let result = try await service.handlePrompt(
            requestId: LLMTestConstants.stage1TweakRequestId,
            params: WidgetSubmitPromptParams(
                prompt: LLMTestConstants.stage1TweakPrompt,
                targetWidgetId: existing.id
            ),
            onStatus: { collector.append($0) }
        )

        let persisted = try #require(store.widget(id: existing.id))
        #expect(result.widgetId == existing.id)
        #expect(persisted.pluginId == LLMTestConstants.stage1ContractPluginId)
        #expect(persisted.locked)
        #expect(persisted.title == LLMTestConstants.stage1TweakUpdatedTitle)
        #expect(persisted.version == existing.version + 2)
        #expect(persisted.state == existing.state)
        if case let .sandbox(meta) = persisted.payload {
            #expect(meta.html == LLMTestConstants.stage1TweakUpdatedHTML)
        } else {
            Issue.record("Expected sandbox payload after tweaking plugin widget")
        }
    }

    /// 验证编译报错仅用 RustSourceRepairDraft 修复 Rust 源码并完整锁定原 html、manifest 与 dataContract。
    @Test
    func compileRepairUsesLightweightDraftAndLocksHTMLManifestAndContract() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let toolchain = makeAvailableStage1Toolchain()
        let initialDraftJSON = try makeStage1FullContractDraftJSON(rustSource: LLMTestConstants.stage1ContractRustSource)
        let repairDraftJSON = try makeStage1RustRepairDraftJSON(rustSource: LLMTestConstants.stage1ContractRepairedRustSource)

        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.rustPluginCodeGen: [.success(initialDraftJSON), .success(repairDraftJSON)]]
        )
        let compiler = Stage1MockCompiler(
            toolchain: toolchain,
            outcomes: [
                .failure(.pluginCompileFailed(LLMTestConstants.stage1RustcJSONCompileError)),
                .success(()),
            ]
        )
        let host = Stage1TrackingPluginHost(toolchain: toolchain)
        let service = RustPluginGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            compiler: compiler,
            host: host,
            autoApproveEnabled: { false }
        )

        let result = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
        let llmRequests = provider.requests()
        #expect(llmRequests.count == 2)
        #expect(llmRequests[1].systemPrompt == LLMConstants.rustSourceRepairSystemPrompt)
        #expect(llmRequests[1].jsonSchema == LLMConstants.rustSourceRepairJSONSchema)
        #expect(llmRequests[1].userPrompt.contains("E0425"))
        #expect(llmRequests[1].userPrompt.contains("1 | "))

        let compileRequests = compiler.requests()
        #expect(compileRequests.count == 2)
        #expect(compileRequests[1].rustSource == LLMTestConstants.stage1ContractRepairedRustSource)
        #expect(compileRequests[1].manifest == compileRequests[0].manifest)
        #expect(result.plugin.id == LLMTestConstants.stage1ContractPluginId)
        if case let .sandbox(meta) = result.widget.payload {
            #expect(meta.html == LLMTestConstants.stage1ContractHTML)
        } else {
            Issue.record("Expected locked sandbox HTML after Rust-only compile repair")
        }
    }

    /// 验证实景视觉门禁不提前批准执行待审二进制，而在仿真快照内置插件为 running 并注入 samplePayloads。
    @Test
    func visualGateSimulatesRunningPluginAndSamplePayloadsWithoutApproving() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let toolchain = makeAvailableStage1Toolchain()
        let draftJSON = try makeStage1FullContractDraftJSON(rustSource: LLMTestConstants.stage1ContractRustSource)
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .rustPluginCodeGen: [.success(draftJSON)],
                .visualReview: [.success(LLMTestConstants.visionScore86JSON)],
            ]
        )
        let gateway = makeSingleCLIProviderGateway(provider)
        let verifier = InspectingVisualVerifier { _, _, _ in
            VisualCaptureResult(
                pngData: Data(LLMTestConstants.round1CapturedPNGBytes),
                domIssues: [],
                captureLatencyMs: LLMTestConstants.scriptedLatencyMs
            )
        }
        let host = Stage1TrackingPluginHost(toolchain: toolchain)
        let service = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: Stage1MockCompiler(toolchain: toolchain),
            host: host,
            autoApproveEnabled: { false },
            visualRefiner: SingleWidgetVisualRefiner(gateway: gateway, visualVerifier: verifier)
        )

        let result = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
        let approveCount = await host.approveCallCount
        let registerCount = await host.registerCallCount
        #expect(approveCount == 0 && registerCount == 1)
        #expect(result.plugin.approvalState == .pending && result.plugin.status == .pendingApproval)
        #expect(verifier.callCount() == 1)
        try assertSimulatedSnapshotHasRunningPluginAndSamples(#require(verifier.snapshots().first))
    }

    /// 断言离屏仿真快照将待审插件置为 running 并准确注入 dataContract 声明的 samplePayloads。
    private func assertSimulatedSnapshotHasRunningPluginAndSamples(_ simulated: StateSnapshot) throws {
        let simulatedPlugin = try #require(simulated.plugins.first { $0.id == LLMTestConstants.stage1ContractPluginId })
        #expect(simulatedPlugin.status == .running && simulatedPlugin.approvalState == .approved && simulatedPlugin.enabled)
        let injectedSignal = try #require(simulated.pluginSignals[LLMTestConstants.stage1ContractTopic])
        if case let .object(payloadObj) = injectedSignal.data {
            #expect(payloadObj["tempC"] == .double(LLMTestConstants.stage1ContractSampleTemp))
            #expect(payloadObj["gpuLoad"] == .int(LLMTestConstants.stage1ContractSampleLoad))
        } else {
            Issue.record("Expected samplePayloads injected into simulated snapshot pluginSignals")
        }
    }

    /// 验证实景视觉门禁评分低于 80 或含 P0 缺陷时均拒绝落盘且不调用 registerCompiledPlugin 或 approvePlugin。
    @Test
    func visualGateRejectsBelowEightyAndP0WithoutPersistingOrRegistering() async throws {
        try await assertVisualGateRejects(visionJSON: LLMTestConstants.visionScore74JSON)
        try await assertVisualGateRejects(visionJSON: LLMTestConstants.visionScore85WithP0JSON)
    }

    /// 执行单次不达标视觉门禁场景并断言抛出 llmInvalidOutput、不注册插件且不污染存储。
    private func assertVisualGateRejects(visionJSON: String) async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let initialWidgetCount = store.currentSnapshot().widgets.count
        let toolchain = makeAvailableStage1Toolchain()
        let draftJSON = try makeStage1FullContractDraftJSON(rustSource: LLMTestConstants.stage1ContractRustSource)
        let refinedHTMLDraft = try makeStage1SandboxWidgetDraftJSON(
            title: LLMTestConstants.rustPluginWidgetTitle,
            html: LLMTestConstants.stage1ContractHTML,
            storage: false
        )
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .rustPluginCodeGen: [.success(draftJSON)],
                .widgetSandboxCodeGen: [.success(refinedHTMLDraft), .success(refinedHTMLDraft)],
                .visualReview: [.success(visionJSON), .success(visionJSON), .success(visionJSON)],
            ]
        )
        let gateway = makeSingleCLIProviderGateway(provider)
        let verifier = InspectingVisualVerifier { _, _, _ in
            VisualCaptureResult(
                pngData: Data(LLMTestConstants.round1CapturedPNGBytes),
                domIssues: [],
                captureLatencyMs: LLMTestConstants.scriptedLatencyMs
            )
        }
        let refiner = SingleWidgetVisualRefiner(gateway: gateway, visualVerifier: verifier)
        let host = Stage1TrackingPluginHost(toolchain: toolchain)
        let service = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: Stage1MockCompiler(toolchain: toolchain),
            host: host,
            autoApproveEnabled: { false },
            visualRefiner: refiner
        )

        do {
            _ = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
            Issue.record("Expected visual gate rejection with llmInvalidOutput")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmInvalidOutput)
        }
        #expect(await host.approveCallCount == 0)
        #expect(await host.registerCallCount == 0)
        #expect(store.currentSnapshot().widgets.count == initialWidgetCount)
    }

    /// 构造带 pluginId 与自定义私有状态的待微调沙箱小组件样本。
    private func makeBoundSandboxWidgetForTweak() -> WidgetInstance {
        let meta = SandboxMetadata(
            bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
            html: LLMTestConstants.rustPluginSafeHTML,
            cspProfile: CoreConstants.sandboxStrictCSPProfile,
            auditedAt: LLMTestConstants.rustPluginClockMs,
            contentHash: SandboxCodeAuditor.sha256Hex(of: LLMTestConstants.rustPluginSafeHTML)
        )
        return WidgetInstance(
            id: LLMTestConstants.stage1TweakWidgetId,
            title: LLMTestConstants.rustPluginWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 4, y: 0, w: 4, h: 2),
            priorityScore: CoreConstants.generatedWidgetDefaultPriority,
            userPrompt: LLMTestConstants.rustPluginPrompt,
            pluginId: LLMTestConstants.stage1ContractPluginId,
            capabilities: WidgetCapabilities(
                subscriptions: [],
                pluginSubscriptions: [LLMTestConstants.stage1ContractTopic],
                actions: [],
                storage: true
            ),
            state: ["unit": .string("C")],
            version: 1,
            createdAt: LLMTestConstants.rustPluginClockMs,
            updatedAt: LLMTestConstants.rustPluginClockMs,
            lastInteractedAt: LLMTestConstants.rustPluginClockMs,
            payload: .sandbox(meta)
        )
    }
}

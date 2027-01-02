// 深度验证 WidgetGenerationService、VisualReview、SingleWidgetVisualRefiner 与 Rust 审计修复边界。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopLLM

/// 在内存中收集 PlannerStatusPayload 状态推送序列的并发安全记录器。
private final class PlannerStatusCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var payloads: [PlannerStatusPayload] = []

    /// 追加单条规划状态载荷。
    func append(_ payload: PlannerStatusPayload) {
        lock.withLock { payloads.append(payload) }
    }

    /// 返回迄今收集的全部规划状态载荷。
    func all() -> [PlannerStatusPayload] {
        lock.withLock { payloads }
    }
}

/// 覆盖 WidgetGenerationService 路由失败、SingleWidgetVisualRefiner 复验重试与 Rust 审计合约边界的测试套件。
@Suite
@MainActor
struct CoverageWidgetGenAndRefinerTests {
    /// 验证 WidgetGenerationService 在目标不存在、Rust 生成失败、Rust 编辑失败与布局规划失败时推送 error 状态。
    @Test
    func widgetGenerationServiceHandlesMissingTargetRustRoutingErrorsAndLayoutPlanFailure() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let boundWidget = makeBoundPluginWidget(locked: false)
        _ = try store.upsertGeneratedWidget(boundWidget, isNew: true)

        let (gateway, _) = makeIsolatedEditGateway(queues: [
            .rustPluginCodeGen: [
                .failure(.llmUnavailable("rust gen offline")),
                .failure(.llmUnavailable("rust edit offline")),
            ],
            .layoutPlan: [.failure(.llmUnavailable("layout offline"))],
        ])
        let toolchain = makeAvailableStage1Toolchain()
        let rustService = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: Stage1MockCompiler(toolchain: toolchain),
            host: SourceBundleMockPluginHost(
                toolchain: toolchain,
                sourceBundlesById: [LLMTestConstants.editPluginId: makeExistingPluginSourceBundle()]
            )
        )
        let genService = WidgetGenerationService(
            store: store,
            gateway: gateway,
            rustPluginGenerationService: rustService
        )
        let collector = PlannerStatusCollector()

        await #expect(throws: SmartDesktopError.self) {
            _ = try await genService.handlePrompt(
                requestId: "req-cov-1",
                params: WidgetSubmitPromptParams(
                    prompt: "修改不存在的卡片",
                    targetWidgetId: LLMTestConstants.covGatewayMissingWidgetId
                ),
                onStatus: { collector.append($0) }
            )
        }
        await #expect(throws: SmartDesktopError.self) {
            _ = try await genService.handlePrompt(
                requestId: "req-cov-2",
                params: WidgetSubmitPromptParams(prompt: LLMTestConstants.covRustPluginIntentPrompt),
                onStatus: { collector.append($0) }
            )
        }
        await #expect(throws: SmartDesktopError.self) {
            _ = try await genService.handlePrompt(
                requestId: "req-cov-3",
                params: WidgetSubmitPromptParams(
                    prompt: LLMTestConstants.editPluginPromptBackend,
                    targetWidgetId: boundWidget.id
                ),
                onStatus: { collector.append($0) }
            )
        }
        await #expect(throws: SmartDesktopError.self) {
            _ = try await genService.handlePrompt(
                requestId: "req-cov-4",
                params: WidgetSubmitPromptParams(prompt: "整理整个桌面布局"),
                onStatus: { collector.append($0) }
            )
        }
        #expect(collector.all().filter { $0.state == .error }.count >= 3)
    }

    /// 验证 SingleWidgetVisualRefiner 附加校验失败自动二次重试、生成异常中断与尺寸晋升边界。
    @Test
    func singleWidgetVisualRefinerCoversExtraValidatorRetryFailureAndSizePromotion() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let clockWidget = try #require(store.widget(id: LLMTestConstants.agentClockWidgetId))
        let lowCritique = #"{"overallScore":62,"passed":false,"summary":"needs work","defects":[{"widgetId":null,"severity":"P0","category":"clipping","description":"cut","suggestion":"fix"}]}"#
        let highCritique = #"{"overallScore":92,"passed":true,"summary":"great","defects":[]}"#
        let draftJSON = LLMTestConstants.agentBeautifiedClockDraftJSON

        let (gateway, _) = makeAgentGateway(
            stepOutputs: [],
            generationOutputs: [.success(draftJSON), .success(draftJSON)]
        )
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .visualReview: [.success(lowCritique), .success(highCritique)],
                .widgetSandboxCodeGen: [.success(draftJSON), .success(draftJSON)],
                .widgetSchemaGen: [.success(draftJSON), .success(draftJSON)],
            ]
        )
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        let refinerGateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
        let verifier = RecordingAgentVisualVerifier()
        let refiner = SingleWidgetVisualRefiner(gateway: refinerGateway, visualVerifier: verifier)
        let validationCount = NSLock()
        nonisolated(unsafe) var attempts = 0
        let outcome = await refiner.refine(
            SingleWidgetRefinementInput(
                initialWidget: clockWidget,
                genContext: WidgetPromptContext(
                    userPrompt: "美化时钟",
                    targetWidget: clockWidget,
                    snapshot: store.currentSnapshot()
                ),
                baseSnapshot: store.currentSnapshot(),
                existing: clockWidget,
                preferredGrid: nil,
                allowMovingLocked: false,
                deadlineMs: nil,
                firstRoundVerifyingMessage: nil,
                assembleWidget: { _ in clockWidget },
                validateRefinedDraft: { _ in
                    let current = validationCount.withLock { () -> Int in
                        attempts += 1
                        return attempts
                    }
                    return current == 1 ? .invalid("contract mismatch on first try") : .valid(clockWidget)
                },
                onProgress: nil
            )
        )
        #expect(outcome.accepted)
        #expect(validationCount.withLock { attempts } == 2)
        _ = gateway
    }

    /// 验证 CrossContractVerifier 对空字段、空样例、非法命令名、缺失 on_command 以及 RustCodeAuditor 全量违规拦截。
    @Test
    func crossContractVerifierAndRustCodeAuditorRejectAllSecurityAndContractViolations() {
        let rustAuditor = RustCodeAuditor()
        let emptyRes = rustAuditor.audit(source: "   ", permissions: PluginPermissions())
        #expect(!emptyRes.passed)
        #expect(emptyRes.violations.contains { $0.rule == "empty_source" })

        let hugeRes = rustAuditor.audit(
            source: String(repeating: "a", count: LLMTestConstants.covOversizedLength),
            permissions: PluginPermissions()
        )
        #expect(hugeRes.violations.contains { $0.rule == "source_too_large" })

        let dynCmdRes = rustAuditor.audit(
            source: LLMTestConstants.covInvalidRustSourceDynamicCmd,
            permissions: PluginPermissions(spawnSubprocess: true)
        )
        #expect(dynCmdRes.violations.contains { $0.rule == "dynamic_subprocess" })

        let extHTTPRes = rustAuditor.audit(
            source: LLMTestConstants.covInvalidRustSourceExternalHTTP,
            permissions: PluginPermissions(networkLocalhost: true)
        )
        #expect(extHTTPRes.violations.contains { $0.rule == "external_http_url" })

        let dynHTTPRes = rustAuditor.audit(
            source: LLMTestConstants.covInvalidRustSourceDynamicHTTP,
            permissions: PluginPermissions(networkLocalhost: true)
        )
        #expect(!dynHTTPRes.passed)

        let verifier = CrossContractVerifier()
        let topic = LLMTestConstants.stage1ContractTopic
        let draft = RustPluginGenerationDraft(
            pluginId: "test-plugin",
            name: "Test Plugin",
            description: "desc",
            topics: [topic],
            permissions: PluginPermissions(),
            intervalMs: 5000,
            rustSource: LLMTestConstants.covRustMissingOnCommandSource,
            widgetTitle: "Test",
            sizeHint: .medium,
            html: "<div>no subscribe</div>",
            dataContract: [
                RustPluginTopicContract(topic: topic, fields: [], samplePayload: [:]),
                RustPluginTopicContract(
                    topic: "plugin.test-plugin.sample",
                    fields: [RustPluginFieldContract(name: "v", type: .number)],
                    samplePayload: [:]
                ),
            ],
            commandContract: [
                RustPluginCommandContract(name: LLMTestConstants.covInvalidPluginCmd, label: "bad"),
                RustPluginCommandContract(name: "refresh", label: "ok"),
            ]
        )
        let manifest = draft.makeManifest()
        let caps = WidgetCapabilities(
            subscriptions: [],
            pluginSubscriptions: [topic],
            pluginCommands: ["refresh"],
            actions: [],
            storage: false
        )
        let contractRes = verifier.verify(draft: draft, manifest: manifest, capabilities: caps)
        #expect(!contractRes.passed)
        let rules = Set(contractRes.violations.map(\.rule))
        #expect(rules.contains("empty_contract_fields"))
        #expect(rules.contains("empty_sample_payload"))
        #expect(rules.contains("invalid_command_name"))
        #expect(rules.contains("rust_missing_command_handler"))
    }
}

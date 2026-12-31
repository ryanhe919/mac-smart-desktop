// 验证 PromptTemplateBuilder 分档超时、旧版沙箱去壳截断脱敏以及单组件视觉精修预算守卫。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 封装视觉精修预算守卫测试场景执行后的结果与观测句柄。
private struct BudgetGuardOutcome {
    let result: WidgetSubmitPromptResult
    let verifierCalls: Int
    let sandboxGenCalls: Int
    let lastReviewRounds: Int?
}

/// 封装超硬预算且未达准入底线被拒收场景的错误、存储与调用观测句柄。
private struct HardBudgetRejectionOutcome {
    let error: SmartDesktopError?
    let verifierCalls: Int
    let sandboxGenCalls: Int
    let lastReviewRounds: Int?
    let persistedWidget: WidgetInstance?
    let emittedErrorEvent: PlannerStatusPayload?
}

/// 覆盖提示词超时路由、旧壳脱敏截断与单组件视觉精修耗时预算守卫的测试套件。
@Suite
struct WidgetTweakPromptAndBudgetTests {
    /// 验证 PromptTemplateBuilder 在缺省与显式超时参数下按沙箱与 Schema 档位解析超时秒数。
    @Test
    @MainActor
    func promptTemplateBuilderResolvesTimeoutsByTaskAndExplicitOverride() throws {
        let snapshot = try makeStateService().currentSnapshot()
        let builder = PromptTemplateBuilder()
        let existingSandbox = makeSandboxWidget(html: LLMTestConstants.validSandboxHTML)

        let newSandboxReq = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(userPrompt: LLMTestConstants.sandboxPromptText, snapshot: snapshot)
        )
        let tweakSandboxReq = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(
                userPrompt: LLMTestConstants.tweakSandboxPromptText,
                targetWidget: existingSandbox,
                snapshot: snapshot
            )
        )
        let schemaReq = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(userPrompt: LLMTestConstants.schemaPromptText, snapshot: snapshot)
        )
        let explicitSandboxReq = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(userPrompt: LLMTestConstants.sandboxPromptText, snapshot: snapshot),
            timeoutSeconds: LLMTestConstants.explicitOverrideTimeoutSeconds
        )
        let explicitSchemaReq = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(userPrompt: LLMTestConstants.schemaPromptText, snapshot: snapshot),
            timeoutSeconds: LLMTestConstants.explicitOverrideTimeoutSeconds
        )

        #expect(LLMConstants.sandboxWidgetTimeoutSeconds == LLMTestConstants.expectedSandboxTimeoutSeconds)
        #expect(LLMConstants.widgetVisualSoftBudgetSeconds == LLMTestConstants.expectedVisualSoftBudgetSeconds)
        #expect(LLMConstants.widgetVisualRefineBudgetSeconds == LLMTestConstants.expectedVisualHardBudgetSeconds)
        #expect(newSandboxReq.taskKind == .widgetSandboxCodeGen)
        #expect(newSandboxReq.timeoutSeconds == LLMConstants.sandboxWidgetTimeoutSeconds)
        #expect(tweakSandboxReq.taskKind == .widgetSandboxCodeGen)
        #expect(tweakSandboxReq.timeoutSeconds == LLMConstants.sandboxWidgetTimeoutSeconds)
        #expect(schemaReq.taskKind == .widgetSchemaGen)
        #expect(schemaReq.timeoutSeconds == LLMConstants.defaultRequestTimeoutSeconds)
        #expect(explicitSandboxReq.timeoutSeconds == LLMTestConstants.explicitOverrideTimeoutSeconds)
        #expect(explicitSchemaReq.timeoutSeconds == LLMTestConstants.explicitOverrideTimeoutSeconds)
    }

    /// 验证微调超长旧版文档壳沙箱组件时脱敏截断并附加去壳指引，普通片段不附加去壳提示。
    @Test
    @MainActor
    func promptTemplateBuilderRedactsTruncatesAndAddsDeShellNoteForLegacySandbox() throws {
        let snapshot = try makeStateService().currentSnapshot()
        let redactor = PrivacyRedactor(homeDirectoryPath: LLMTestConstants.fakeHomeDir)
        let builder = PromptTemplateBuilder(redactor: redactor)
        let padding = String(
            repeating: LLMTestConstants.legacySandboxPadChar,
            count: LLMTestConstants.legacySandboxPaddingCount
        )
        let legacyHTML = LLMTestConstants.legacySandboxPrefixPrefix
            + LLMTestConstants.sampleProjectPath
            + LLMTestConstants.legacySandboxPrefixSuffix
            + padding
            + LLMTestConstants.legacySandboxTailSentinel
            + LLMTestConstants.legacySandboxClosingShell

        let legacyReq = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(
                userPrompt: LLMTestConstants.tweakSandboxPromptText,
                targetWidget: makeSandboxWidget(html: legacyHTML),
                snapshot: snapshot
            )
        )
        let plainReq = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(
                userPrompt: LLMTestConstants.tweakSandboxPromptText,
                targetWidget: makeSandboxWidget(html: LLMTestConstants.validSandboxHTML),
                snapshot: snapshot
            )
        )

        #expect(!legacyReq.userPrompt.contains(LLMTestConstants.fakeHomeDir))
        #expect(legacyReq.userPrompt.contains(LLMTestConstants.expectedRedactedPath))
        #expect(!legacyReq.userPrompt.contains(LLMTestConstants.legacySandboxTailSentinel))
        #expect(legacyReq.userPrompt.count < legacyHTML.count)
        #expect(legacyReq.userPrompt.contains(LLMTestConstants.legacyWrapperNoteMarker))
        #expect(legacyReq.systemPrompt.contains(LLMTestConstants.compactOutputPromptMarker))
        #expect(legacyReq.systemPrompt.contains(LLMTestConstants.singleHeadingBentoPromptMarker))
        #expect(legacyReq.systemPrompt.contains(LLMTestConstants.autoHideDuplicateEyebrowMarker))
        #expect(LLMConstants.widgetGeneratorSystemPrompt.contains(LLMTestConstants.singleHeadingBentoPromptMarker))
        #expect(!plainReq.userPrompt.contains(LLMTestConstants.legacyWrapperNoteMarker))
        #expect(plainReq.userPrompt.contains(LLMTestConstants.validSandboxHTML))
    }

    /// 验证 120s 软预算遇 P0 绝不提前跳过，触及 240s 硬上限且未达准入底线时严禁落盘并抛出 llmInvalidOutput。
    @Test
    @MainActor
    func widgetGenerationServiceSkipsRoundTwoWhenVisualRefineBudgetReached() async throws {
        let softContinue = try await runBudgetGuardScenario(advanceSeconds: LLMTestConstants.softBudgetAdvanceSeconds)
        let refined = try #require(
            softContinue.result.snapshot.widgets.first { $0.id == LLMTestConstants.tweakSandboxWidgetId }
        )
        #expect(softContinue.verifierCalls == 2)
        #expect(softContinue.lastReviewRounds == 2)
        #expect(softContinue.sandboxGenCalls == 2)
        #expect(refined.title == LLMTestConstants.refinedSandboxExpectedTitle)
        #expect(refined.version == LLMTestConstants.initialWidgetVersion + 1)

        let hardRejected = try await runHardBudgetRejectionScenario(
            advanceSeconds: LLMTestConstants.hardBudgetAdvanceSeconds
        )
        #expect(hardRejected.verifierCalls == 1)
        #expect(hardRejected.lastReviewRounds == 1)
        #expect(hardRejected.sandboxGenCalls == 1)
        #expect(hardRejected.error?.code == .llmInvalidOutput)
        #expect(hardRejected.emittedErrorEvent?.state == .error)
        #expect(hardRejected.emittedErrorEvent?.errorCode == .llmInvalidOutput)
        let untouched = try #require(hardRejected.persistedWidget)
        #expect(untouched.title == LLMTestConstants.tweakSandboxWidgetTitle)
        #expect(untouched.version == LLMTestConstants.initialWidgetVersion)
    }

    /// 验证累计耗时低于 120 秒预算上限时正常触发二轮视觉精修并提交精修后组件。
    @Test
    @MainActor
    func widgetGenerationServiceRunsRoundTwoWhenWithinVisualRefineBudget() async throws {
        let outcome = try await runBudgetGuardScenario(advanceSeconds: LLMTestConstants.budgetWithinAdvanceSeconds)
        let persisted = try #require(
            outcome.result.snapshot.widgets.first { $0.id == LLMTestConstants.tweakSandboxWidgetId }
        )

        #expect(outcome.verifierCalls == 2)
        #expect(outcome.lastReviewRounds == 2)
        #expect(outcome.sandboxGenCalls == 2)
        #expect(outcome.result.widgetId == LLMTestConstants.tweakSandboxWidgetId)
        #expect(persisted.title == LLMTestConstants.refinedSandboxExpectedTitle)
        #expect(persisted.sandbox?.cspProfile == CoreConstants.sandboxStrictCSPProfile)
    }

    /// 运行带可控时钟推进的既有沙箱组件微调视觉审校预算场景并返回关键观测指标。
    @MainActor
    private func runBudgetGuardScenario(advanceSeconds: TimeInterval) async throws -> BudgetGuardOutcome {
        let stateService = try makeStateService()
        _ = try stateService.upsertGeneratedWidget(makeSandboxWidget(html: LLMTestConstants.validSandboxHTML), isNew: true)
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.fixedStartEpochSeconds)
        let diagnostics = DiagnosticsRecorder()
        let provider = makeBudgetGuardProvider()
        let verifier = makeBudgetGuardVerifier()
        let generation = WidgetGenerationService(
            store: stateService,
            gateway: makeCLIOnlyGateway(primary: provider),
            clock: clock,
            visualVerifier: verifier,
            diagnosticsRecorder: diagnostics
        )
        let result = try await generation.handlePrompt(
            requestId: LLMTestConstants.budgetTweakRequestId,
            params: WidgetSubmitPromptParams(
                prompt: LLMTestConstants.tweakSandboxPromptText,
                targetWidgetId: LLMTestConstants.tweakSandboxWidgetId
            ),
            onStatus: { status in
                if status.message == LLMConstants.widgetStatusVisualVerifying {
                    clock.advance(by: advanceSeconds)
                }
            }
        )
        return BudgetGuardOutcome(
            result: result,
            verifierCalls: verifier.callCount(),
            sandboxGenCalls: provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }.count,
            lastReviewRounds: diagnostics.snapshot().visualReviews.last?.rounds
        )
    }

    /// 运行触及 240s 硬上限且首轮含 P0 缺陷被门禁拒收落盘的预算守卫场景。
    @MainActor
    private func runHardBudgetRejectionScenario(
        advanceSeconds: TimeInterval
    ) async throws -> HardBudgetRejectionOutcome {
        let stateService = try makeStateService()
        _ = try stateService.upsertGeneratedWidget(makeSandboxWidget(html: LLMTestConstants.validSandboxHTML), isNew: true)
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.fixedStartEpochSeconds)
        let diagnostics = DiagnosticsRecorder()
        let collector = ReviewStatusCollector()
        let provider = makeBudgetGuardProvider()
        let verifier = makeBudgetGuardVerifier()
        let generation = WidgetGenerationService(
            store: stateService,
            gateway: makeCLIOnlyGateway(primary: provider),
            clock: clock,
            visualVerifier: verifier,
            diagnosticsRecorder: diagnostics
        )
        var capturedError: SmartDesktopError?
        do {
            _ = try await generation.handlePrompt(
                requestId: LLMTestConstants.budgetTweakRequestId,
                params: WidgetSubmitPromptParams(
                    prompt: LLMTestConstants.tweakSandboxPromptText,
                    targetWidgetId: LLMTestConstants.tweakSandboxWidgetId
                ),
                onStatus: { status in
                    collector.append(status)
                    if status.message == LLMConstants.widgetStatusVisualVerifying {
                        clock.advance(by: advanceSeconds)
                    }
                }
            )
        } catch let error as SmartDesktopError {
            capturedError = error
        }
        return HardBudgetRejectionOutcome(
            error: capturedError,
            verifierCalls: verifier.callCount(),
            sandboxGenCalls: provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }.count,
            lastReviewRounds: diagnostics.snapshot().visualReviews.last?.rounds,
            persistedWidget: stateService.widget(id: LLMTestConstants.tweakSandboxWidgetId),
            emittedErrorEvent: collector.events.last
        )
    }

    /// 构造视觉精修预算场景所需的双轮沙箱草稿与低高分视觉评审提供者桩。
    private func makeBudgetGuardProvider() -> TaskScriptedProvider {
        TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.validSandboxDraftJSON),
                    .success(LLMTestConstants.refinedSafeSandboxDraftJSON),
                ],
                .visualReview: [
                    .success(LLMTestConstants.visionLowJSON),
                    .success(LLMTestConstants.visionHighJSON),
                ],
            ]
        )
    }

    /// 构造首轮检出裁切缺陷、次轮清零通过的离屏渲染验证器测试桩。
    private func makeBudgetGuardVerifier() -> ScriptedVisualVerifier {
        let png = Data(LLMTestConstants.samplePNGBytes)
        let round1Issue = DOMVisualIssue(
            widgetId: LLMTestConstants.tweakSandboxWidgetId,
            kind: .overflowClipping,
            detail: LLMTestConstants.budgetDOMOverlapDetail
        )
        return ScriptedVisualVerifier(results: [
            VisualCaptureResult(
                pngData: png,
                domIssues: [round1Issue],
                captureLatencyMs: LLMTestConstants.budgetCaptureLatencyMs
            ),
            VisualCaptureResult(
                pngData: png,
                domIssues: [],
                captureLatencyMs: LLMTestConstants.budgetCaptureLatencyMs
            ),
        ])
    }

    /// 构造指定沙箱 HTML 内容的既有沙箱桌面小组件实例夹具。
    private func makeSandboxWidget(html: String) -> WidgetInstance {
        let hash = String(repeating: LLMTestConstants.oversizedFillChar, count: LLMTestConstants.expectedSHA256Length)
        return WidgetInstance(
            id: LLMTestConstants.tweakSandboxWidgetId,
            title: LLMTestConstants.tweakSandboxWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: GridRect(x: 4, y: 0, w: 2, h: 2),
            priorityScore: CoreConstants.generatedWidgetDefaultPriority,
            userPrompt: LLMTestConstants.sandboxPromptText,
            capabilities: WidgetCapabilities(subscriptions: [.systemTime], actions: [.copyText], storage: false),
            state: [:],
            version: LLMTestConstants.initialWidgetVersion,
            createdAt: LLMTestConstants.auditTimestampMs,
            updatedAt: LLMTestConstants.auditTimestampMs,
            lastInteractedAt: LLMTestConstants.auditTimestampMs,
            payload: .sandbox(
                SandboxMetadata(
                    html: html,
                    auditedAt: LLMTestConstants.auditTimestampMs,
                    contentHash: hash
                )
            )
        )
    }

    /// 构造内存 SQLite 权威桌面状态服务测试实例。
    @MainActor
    private func makeStateService() throws -> DesktopStateService {
        let tz = try #require(TimeZone(identifier: LLMTestConstants.utcTimeZoneIdentifier))
        return try DesktopStateService(database: SQLiteDatabase.inMemory(), timeZoneProvider: { tz })
    }

    /// 构造以指定脚本化提供者为主通道的 cli_only 测试网关。
    private func makeCLIOnlyGateway(primary: TaskScriptedProvider) -> LLMGateway {
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        return LLMGateway(
            preferences: AIProviderPreferences(routeMode: .cliOnly, primaryCLI: .antigravity),
            antigravityProvider: primary,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
    }
}

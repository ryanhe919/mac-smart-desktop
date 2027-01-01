// 验证 PromptTemplateBuilder 无默认超时与显式覆写、旧版沙箱去壳截断脱敏以及单组件无耗时截断视觉精修。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 封装视觉精修回归测试场景执行后的结果与观测句柄。
private struct BudgetGuardOutcome {
    let result: WidgetSubmitPromptResult
    let verifierCalls: Int
    let sandboxGenCalls: Int
    let lastReviewRounds: Int?
}

/// 覆盖提示词超时路由、旧壳脱敏截断与单组件无耗时预算截断视觉精修的测试套件。
@Suite
struct WidgetTweakPromptAndBudgetTests {
    /// 验证 PromptTemplateBuilder 默认使用无硬超时（0s）且显式超时参数仍按预期覆盖默认值。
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

        #expect(LLMConstants.sandboxWidgetTimeoutSeconds == LLMTestConstants.expectedNoTimeoutSeconds)
        #expect(LLMConstants.defaultRequestTimeoutSeconds == LLMTestConstants.expectedNoTimeoutSeconds)
        #expect(newSandboxReq.taskKind == .widgetSandboxCodeGen)
        #expect(newSandboxReq.timeoutSeconds == LLMConstants.noTimeoutSeconds)
        #expect(tweakSandboxReq.taskKind == .widgetSandboxCodeGen)
        #expect(tweakSandboxReq.timeoutSeconds == LLMConstants.noTimeoutSeconds)
        #expect(schemaReq.taskKind == .widgetSchemaGen)
        #expect(schemaReq.timeoutSeconds == LLMConstants.noTimeoutSeconds)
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

    /// 验证单组件视觉精修不再因耗时超过 120s 或 240s 提前中断，持续完成二轮精修并升级版本号。
    @Test
    @MainActor
    func widgetGenerationServiceContinuesRoundTwoRegardlessOfLongElapsedDuration() async throws {
        let afterSoft = try await runBudgetGuardScenario(advanceSeconds: LLMTestConstants.softBudgetAdvanceSeconds)
        let refinedAfterSoft = try #require(
            afterSoft.result.snapshot.widgets.first { $0.id == LLMTestConstants.tweakSandboxWidgetId }
        )
        #expect(afterSoft.verifierCalls == 2)
        #expect(afterSoft.lastReviewRounds == 2)
        #expect(afterSoft.sandboxGenCalls == 2)
        #expect(refinedAfterSoft.title == LLMTestConstants.refinedSandboxExpectedTitle)
        #expect(refinedAfterSoft.version == LLMTestConstants.initialWidgetVersion + 1)

        let afterHard = try await runBudgetGuardScenario(advanceSeconds: LLMTestConstants.hardBudgetAdvanceSeconds)
        let refinedAfterHard = try #require(
            afterHard.result.snapshot.widgets.first { $0.id == LLMTestConstants.tweakSandboxWidgetId }
        )
        #expect(afterHard.verifierCalls == 2)
        #expect(afterHard.lastReviewRounds == 2)
        #expect(afterHard.sandboxGenCalls == 2)
        #expect(refinedAfterHard.title == LLMTestConstants.refinedSandboxExpectedTitle)
        #expect(refinedAfterHard.sandbox?.cspProfile == CoreConstants.sandboxStrictCSPProfile)
    }

    /// 验证累计耗时正常时触发二轮视觉精修并提交保留严格 CSP 策略的精修后组件。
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

    /// 构造视觉精修场景所需的双轮沙箱草稿与低高分视觉评审提供者桩。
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
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: primary,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
    }
}

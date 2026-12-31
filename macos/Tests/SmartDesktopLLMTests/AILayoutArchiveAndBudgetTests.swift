// 验证 AI 清理归档冗余组件意图路由、70s 耗时熔断守卫与 Antigravity CLI 统一低延迟推理力度参数。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖冗余组件收纳、70s 精修熔断与 Antigravity CLI 统一低延迟推理力度的回归测试套件。
@Suite
struct AILayoutArchiveAndBudgetTests {
    /// 验证清理多余小组件意图准确命中布局路由并归档重复组件进历史抽屉而非新建组件。
    @Test
    @MainActor
    func pruneRedundantPromptRoutesToLayoutDesignAndArchivesDuplicateWithoutCreatingWidget() async throws {
        #expect(WidgetGenerationService.isLayoutDesignIntent(LLMTestConstants.pruneRedundantPrompt))
        #expect(!WidgetGenerationService.isLayoutDesignIntent(LLMTestConstants.countdownCreatePrompt))

        let stateService = try makeStateServiceWithDuplicateNote()
        #expect(stateService.currentSnapshot().widgets.count == LLMTestConstants.expectedPrunedActiveCount + 1)

        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .layoutPlan: [.success(LLMTestConstants.layoutPruneArchiveJSON)],
                .visualReview: [.success(LLMTestConstants.visionHighJSON)],
            ]
        )
        let verifier = ScriptedVisualVerifier(results: [
            VisualCaptureResult(pngData: Data(LLMTestConstants.samplePNGBytes), domIssues: [], captureLatencyMs: 12),
        ])
        let generation = WidgetGenerationService(
            store: stateService,
            gateway: makeCLIOnlyGateway(primary: provider),
            visualVerifier: verifier
        )

        let result = try await generation.handlePrompt(
            requestId: LLMTestConstants.pruneArchiveRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.pruneRedundantPrompt),
            onStatus: { _ in }
        )

        #expect(result.widgetId == CoreConstants.layoutPlanTargetWidgetId)
        #expect(result.snapshot.widgets.count == LLMTestConstants.expectedPrunedActiveCount)
        #expect(!result.snapshot.widgets.contains { $0.id == LLMTestConstants.duplicateNoteWidgetId })
        let archived = try #require(
            result.snapshot.archivedWidgets.first { $0.id == LLMTestConstants.duplicateNoteWidgetId }
        )
        #expect(archived.status == .archived && !archived.locked)
        let requests = provider.requests()
        #expect(requests.filter { $0.taskKind == .widgetSchemaGen || $0.taskKind == .widgetSandboxCodeGen }.isEmpty)
        let layoutPrompt = try #require(requests.first { $0.taskKind == .layoutPlan }?.userPrompt)
        #expect(layoutPrompt.contains(LLMTestConstants.expectedPromptTemplateSnippet))
        #expect(layoutPrompt.contains(LLMTestConstants.expectedPromptModeSnippet))
        #expect(layoutPrompt.contains(LLMTestConstants.duplicateNoteUserPrompt))
    }

    /// 验证 VisualCritiqueService 70s 耗时熔断守卫对边界值、普通缺陷与 P0 DOM 硬缺陷的判定。
    @Test
    func visualCritiqueElapsedBudgetGuardRespectsBoundaryAndP0DOMHardDefects() {
        let p1Report = makeCritiqueReport(
            passed: false,
            defects: [makeDefect(widgetId: M1SeedConstants.devPortsId, severity: CoreConstants.visualDefectSeverityP1, category: "alignment")]
        )
        let p0GeometryReport = makeCritiqueReport(
            passed: false,
            defects: [makeDefect(widgetId: nil, severity: CoreConstants.visualDefectSeverityP0, category: LLMConstants.visualDefectCategoryGeometry)]
        )
        let p0ClippingReport = makeCritiqueReport(
            passed: false,
            defects: [makeDefect(widgetId: M1SeedConstants.inboxDockId, severity: CoreConstants.visualDefectSeverityP0, category: DOMVisualIssueKind.overflowClipping.rawValue)]
        )

        #expect(!VisualCritiqueService.hasDOMHardDefect(in: p1Report))
        #expect(!VisualCritiqueService.hasDOMHardDefect(in: p0GeometryReport))
        #expect(VisualCritiqueService.hasDOMHardDefect(in: p0ClippingReport))
        #expect(!VisualCritiqueService.shouldSkipRefinementForElapsedBudget(
            elapsedMs: LLMTestConstants.budgetAtBoundaryMs,
            report: p1Report
        ))
        #expect(VisualCritiqueService.shouldSkipRefinementForElapsedBudget(
            elapsedMs: LLMTestConstants.budgetOverThresholdMs,
            report: p1Report
        ))
        #expect(VisualCritiqueService.shouldSkipRefinementForElapsedBudget(
            elapsedMs: LLMTestConstants.budgetOverThresholdMs,
            report: p0GeometryReport
        ))
        #expect(!VisualCritiqueService.shouldSkipRefinementForElapsedBudget(
            elapsedMs: LLMTestConstants.budgetOverThresholdMs,
            report: p0ClippingReport
        ))
    }

    /// 验证 AILayoutDesignService 超过 70s 无 P0 DOM 缺陷时跳过次轮，存在 P0 裁切缺陷时坚持执行次轮精修。
    @Test
    @MainActor
    func aiLayoutDesignServiceSkipsRoundTwoWhenOverBudgetWithoutP0DOMAndRefinesWithP0DOM() async throws {
        let png = Data(LLMTestConstants.samplePNGBytes)

        let skipOutcome = try await runTimedLayoutLoop(
            requestId: LLMTestConstants.budgetSkipRequestId,
            verifierResults: [VisualCaptureResult(pngData: png, domIssues: [], captureLatencyMs: 12)]
        )
        #expect(skipOutcome.layoutCalls == 1)
        #expect(skipOutcome.rounds == 1)

        let p0Issue = DOMVisualIssue(
            widgetId: M1SeedConstants.inboxDockId,
            kind: .overflowClipping,
            detail: "Widget content overflows clipped area"
        )
        let keepOutcome = try await runTimedLayoutLoop(
            requestId: LLMTestConstants.budgetP0KeepRequestId,
            verifierResults: [
                VisualCaptureResult(pngData: png, domIssues: [p0Issue], captureLatencyMs: 12),
                VisualCaptureResult(pngData: png, domIssues: [], captureLatencyMs: 12),
            ]
        )
        #expect(keepOutcome.layoutCalls == 2)
        #expect(keepOutcome.rounds == 2)
    }

    /// 验证单组件视觉审校遵守 120s 条件软预算收口、遇 P0 裁切继续精修与 240s 硬上限拒收契约。
    @Test
    @MainActor
    func singleWidgetVisualReviewEnforcesElapsedBudgetAndRefinesOnP0DOMClipping() async throws {
        let png = Data(LLMTestConstants.samplePNGBytes)

        let softConvergeRun = try await runClockedWidgetGeneration(
            requestId: LLMTestConstants.widgetBudgetSkipRequestId,
            advanceSeconds: LLMTestConstants.softBudgetAdvanceSeconds,
            visionOutputs: [.success(LLMTestConstants.visionScore78JSON)],
            verifier: ScriptedVisualVerifier(results: [
                VisualCaptureResult(pngData: png, domIssues: [], captureLatencyMs: 10),
            ])
        )
        #expect(softConvergeRun.verifierCalls == 1)
        #expect(softConvergeRun.rounds == 1)

        let p0ContinueRun = try await runClockedWidgetGeneration(
            requestId: LLMTestConstants.widgetBudgetP0RequestId,
            advanceSeconds: LLMTestConstants.softBudgetAdvanceSeconds,
            visionOutputs: [
                .success(LLMTestConstants.visionLowJSON),
                .success(LLMTestConstants.visionHighJSON),
            ],
            verifier: makeOverflowFirstRoundVerifier(png: png)
        )
        #expect(p0ContinueRun.verifierCalls == 2)
        #expect(p0ContinueRun.rounds == 2)

        let hardBudgetRun = try await runClockedWidgetGenerationExpectingReject(
            requestId: LLMTestConstants.budgetP0KeepRequestId,
            advanceSeconds: LLMTestConstants.hardBudgetAdvanceSeconds,
            verifier: makeOverflowFirstRoundVerifier(png: png)
        )
        #expect(hardBudgetRun.verifierCalls == 1)
        #expect(hardBudgetRun.rounds == 1)
        #expect(hardBudgetRun.errorCode == .llmInvalidOutput)
        #expect(hardBudgetRun.activeCountUnchanged)
    }

    /// 验证 AntigravityCLIProvider 对高创意任务传 medium、对轻量确定性任务传 low 推理力度档位。
    @Test
    func antigravityCLIProviderSelectsTieredEffortByTaskKind() async throws {
        let taskCases: [(kind: LLMTaskKind, expectedEffort: String)] = [
            (.visualReview, LLMConstants.agyEffortLow),
            (.widgetSchemaGen, LLMConstants.agyEffortLow),
            (.layoutPlan, LLMConstants.agyEffortLow),
            (.contextSummarize, LLMConstants.agyEffortLow),
            (.wallpaperImageGen, LLMConstants.agyEffortLow),
            (.widgetSandboxCodeGen, LLMConstants.agyEffortMedium),
            (.rustPluginCodeGen, LLMConstants.agyEffortMedium),
            (.agentStep, LLMConstants.agyEffortMedium),
        ]

        let runner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: LLMTestConstants.agyStructuredEnvelopeStdout, stderr: "")
        }
        let locator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) {
            $0 == LLMTestConstants.fakeAgyBinaryPath
        }
        let provider = AntigravityCLIProvider(processRunner: runner, binaryLocator: locator)

        for entry in taskCases {
            let request = LLMRequest(
                taskKind: entry.kind,
                systemPrompt: LLMTestConstants.sampleSystemPrompt,
                userPrompt: LLMTestConstants.sampleUserPrompt,
                jsonSchema: LLMTestConstants.sampleJSONSchema,
                timeoutSeconds: LLMTestConstants.sampleTimeoutSeconds
            )
            _ = try await provider.complete(request)
            let call = try #require(runner.calls().last)
            let effortIndex = try #require(call.arguments.firstIndex(of: LLMConstants.agyFlagEffort))
            #expect(call.arguments.indices.contains(effortIndex + 1))
            #expect(call.arguments[effortIndex + 1] == entry.expectedEffort)
        }
    }

    /// 在步进超时时钟下运行一轮 AI 布局设计闭环并返回布局请求次数与记录轮次。
    @MainActor
    private func runTimedLayoutLoop(
        requestId: String,
        verifierResults: [VisualCaptureResult]
    ) async throws -> (layoutCalls: Int, rounds: Int) {
        let stateService = try makeStateService()
        let diagnostics = DiagnosticsRecorder()
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .layoutPlan: [
                    .success(LLMTestConstants.layoutSawtoothJSON),
                    .success(LLMTestConstants.layoutMirroredBentoJSON),
                ],
                .visualReview: [
                    .success(LLMTestConstants.visionLowJSON),
                    .success(LLMTestConstants.visionHighJSON),
                ],
            ]
        )
        let gateway = makeCLIOnlyGateway(primary: provider)
        let critique = VisualCritiqueService(
            gateway: gateway,
            visualVerifier: ScriptedVisualVerifier(results: verifierResults)
        )
        let clock = IncrementingTestClock(
            startSeconds: LLMTestConstants.fixedStartEpochSeconds,
            stepSeconds: LLMTestConstants.budgetClockStepSeconds
        )
        let service = AILayoutDesignService(
            store: stateService,
            gateway: gateway,
            critiqueService: critique,
            diagnosticsRecorder: diagnostics,
            clock: clock
        )
        _ = try await service.designLayout(
            requestId: requestId,
            prompt: LLMTestConstants.layoutFullRearrangePrompt,
            onStatus: { _ in }
        )
        let layoutCalls = provider.requests().filter { $0.taskKind == .layoutPlan }.count
        let rounds = try #require(diagnostics.snapshot().visualReviews.last?.rounds)
        return (layoutCalls, rounds)
    }

    /// 在可控推进时钟下运行单组件新建视觉审校并返回离屏验证次数与记录轮次。
    @MainActor
    private func runClockedWidgetGeneration(
        requestId: String,
        advanceSeconds: TimeInterval,
        visionOutputs: [Result<String, SmartDesktopError>],
        verifier: ScriptedVisualVerifier
    ) async throws -> (verifierCalls: Int, rounds: Int) {
        let stateService = try makeStateService()
        let diagnostics = DiagnosticsRecorder()
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.validSandboxDraftJSON),
                    .success(LLMTestConstants.refinedSafeSandboxDraftJSON),
                ],
                .visualReview: visionOutputs,
            ]
        )
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.fixedStartEpochSeconds)
        let generation = WidgetGenerationService(
            store: stateService,
            gateway: makeCLIOnlyGateway(primary: provider),
            clock: clock,
            visualVerifier: verifier,
            diagnosticsRecorder: diagnostics
        )
        _ = try await generation.handlePrompt(
            requestId: requestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.countdownCreatePrompt),
            onStatus: { status in
                if status.message == LLMConstants.widgetStatusVisualVerifying {
                    clock.advance(by: advanceSeconds)
                }
            }
        )
        let rounds = try #require(diagnostics.snapshot().visualReviews.last?.rounds)
        return (verifier.callCount(), rounds)
    }

    /// 在触及 240s 硬上限且首轮命中 P0 裁切时验证单组件严禁落盘并抛出 llmInvalidOutput。
    @MainActor
    private func runClockedWidgetGenerationExpectingReject(
        requestId: String,
        advanceSeconds: TimeInterval,
        verifier: ScriptedVisualVerifier
    ) async throws -> (verifierCalls: Int, rounds: Int, errorCode: BridgeErrorCode?, activeCountUnchanged: Bool) {
        let stateService = try makeStateService()
        let initialCount = stateService.currentSnapshot().widgets.count
        let diagnostics = DiagnosticsRecorder()
        let provider = TaskScriptedProvider(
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
        let clock = MutableTestClock(initialSeconds: LLMTestConstants.fixedStartEpochSeconds)
        let generation = WidgetGenerationService(
            store: stateService,
            gateway: makeCLIOnlyGateway(primary: provider),
            clock: clock,
            visualVerifier: verifier,
            diagnosticsRecorder: diagnostics
        )
        var errorCode: BridgeErrorCode?
        do {
            _ = try await generation.handlePrompt(
                requestId: requestId,
                params: WidgetSubmitPromptParams(prompt: LLMTestConstants.countdownCreatePrompt),
                onStatus: { status in
                    if status.message == LLMConstants.widgetStatusVisualVerifying {
                        clock.advance(by: advanceSeconds)
                    }
                }
            )
        } catch let error as SmartDesktopError {
            errorCode = error.code
        }
        let rounds = try #require(diagnostics.snapshot().visualReviews.last?.rounds)
        return (
            verifier.callCount(),
            rounds,
            errorCode,
            stateService.currentSnapshot().widgets.count == initialCount
        )
    }

    /// 构造首轮注入单组件内容裁切 P0 缺陷、次轮清零通过的离屏验证器桩。
    private func makeOverflowFirstRoundVerifier(png: Data) -> ScriptedVisualVerifier {
        ScriptedVisualVerifier { snapshot, callIndex in
            guard callIndex == 0, let targetId = snapshot.widgets.last?.id else {
                return VisualCaptureResult(pngData: png, domIssues: [], captureLatencyMs: 10)
            }
            let clipping = DOMVisualIssue(
                widgetId: targetId,
                kind: .overflowClipping,
                detail: LLMTestConstants.overflowClippingDetail
            )
            return VisualCaptureResult(pngData: png, domIssues: [clipping], captureLatencyMs: 10)
        }
    }

    /// 构造默认五组件加一张额外重复未锁定便签的权威状态服务实例。
    @MainActor
    private func makeStateServiceWithDuplicateNote() throws -> DesktopStateService {
        let service = try makeStateService()
        let duplicate = WidgetInstance(
            id: LLMTestConstants.duplicateNoteWidgetId,
            title: LLMTestConstants.duplicateNoteWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: GridRect(x: 4, y: 0, w: 2, h: 2),
            priorityScore: 0.4,
            userPrompt: LLMTestConstants.duplicateNoteUserPrompt,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [.copyText], storage: true),
            state: [:],
            version: LLMTestConstants.initialWidgetVersion,
            createdAt: LLMTestConstants.auditTimestampMs,
            updatedAt: LLMTestConstants.auditTimestampMs,
            lastInteractedAt: LLMTestConstants.auditTimestampMs,
            payload: .schema(.quickNote(QuickNoteConfig(placeholder: "dup", monospace: true, copyable: true)))
        )
        _ = try service.upsertGeneratedWidget(duplicate, isNew: true)
        return service
    }

    /// 构造仅用于耗时熔断守卫单元测试的单条视觉缺陷样本。
    private func makeDefect(widgetId: String?, severity: String, category: String) -> VisualCritiqueDefect {
        VisualCritiqueDefect(
            widgetId: widgetId,
            severity: severity,
            category: category,
            description: category,
            suggestion: category
        )
    }

    /// 构造仅用于耗时熔断守卫单元测试的轻量视觉审校报告样本。
    private func makeCritiqueReport(passed: Bool, defects: [VisualCritiqueDefect]) -> VisualCritiqueReport {
        VisualCritiqueReport(
            overallScore: LLMTestConstants.visionScoreLow,
            geometryScore: LLMTestConstants.visionScoreMid,
            visionScore: LLMTestConstants.visionScoreLow,
            passed: passed,
            summary: "budget guard unit sample",
            defects: defects,
            rounds: 1,
            providerUsed: LLMConstants.providerIdAntigravity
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

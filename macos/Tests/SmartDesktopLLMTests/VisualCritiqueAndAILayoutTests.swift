// 验证四通道多模态图像附件、双层视觉审校融合与 AI 桌面布局自精修闭环。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖四通道多模态附件、VisualCritiqueService、AILayoutDesignService 与单组件视觉精修的套件。
@Suite
struct VisualCritiqueAndAILayoutTests {
    /// 验证 Antigravity 与 Codex CLI 通道写入临时 PNG、附带 --add-dir / -i 参数且 defer 彻底清理。
    @Test
    func cliProvidersAttachMultimodalPNGAndCleanTempDirectories() async throws {
        let request = makeVisualReviewRequest()
        let agyRunner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: LLMTestConstants.agyStructuredEnvelopeStdout, stderr: "")
        }
        let agyLocator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) { $0 == LLMTestConstants.fakeAgyBinaryPath }
        _ = try await AntigravityCLIProvider(processRunner: agyRunner, binaryLocator: agyLocator).complete(request)
        let agyCall = try #require(agyRunner.calls().first)
        let agyDir = try #require(agyCall.workingDirectory)
        let agyAddDirIdx = try #require(agyCall.arguments.firstIndex(of: LLMConstants.agyFlagAddDir))
        #expect(agyCall.arguments[agyAddDirIdx + 1] == agyDir.path)
        #expect(agyCall.imageFilesDuringRun == [LLMTestConstants.sampleAttachmentName])
        #expect(agyCall.arguments.last?.contains(LLMTestConstants.sampleAttachmentName) == true)
        #expect(!FileManager.default.fileExists(atPath: agyDir.path))

        let codexRunner = MultimodalProcessRunner { args, _ in
            if let outIdx = args.firstIndex(of: LLMConstants.codexFlagOutputFile), args.indices.contains(outIdx + 1) {
                try Data(LLMTestConstants.codexOutputFilePayload.utf8).write(to: URL(fileURLWithPath: args[outIdx + 1]))
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let codexLocator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) { $0 == LLMTestConstants.fakeCodexBinaryPath }
        _ = try await CodexCLIProvider(processRunner: codexRunner, binaryLocator: codexLocator).complete(request)
        let codexCall = try #require(codexRunner.calls().first)
        let codexDir = try #require(codexCall.workingDirectory)
        let imgIdx = try #require(codexCall.arguments.firstIndex(of: LLMConstants.codexFlagImage))
        #expect(codexCall.arguments[imgIdx + 1] == codexDir.appendingPathComponent(LLMTestConstants.sampleAttachmentName).path)
        #expect(codexCall.imageFilesDuringRun == [LLMTestConstants.sampleAttachmentName])
        #expect(!FileManager.default.fileExists(atPath: codexDir.path))
    }

    /// 验证 Gemini inlineData 与 LocalLLM Ollama images / OpenAI image_url 编码及纯文本报错降级。
    @Test
    @MainActor
    func httpProvidersEncodeMultimodalPayloadsAndDegradeGracefullyOnPlainTextLocalModel() async throws {
        let pngData = Data(LLMTestConstants.samplePNGBytes)
        let expectedB64 = pngData.base64EncodedString()
        let request = makeVisualReviewRequest()

        let geminiTransport = makeOKTransport(body: LLMTestConstants.geminiResponseJSON)
        let gemini = GeminiAPIProvider(credentialStore: StaticCredentialStore(key: LLMTestConstants.sampleGeminiKey), transport: geminiTransport)
        let geminiResp = try await gemini.complete(request)
        let geminiBody = try extractRequestBody(from: geminiTransport)
        #expect(geminiResp.modelName == CoreConstants.aiDefaultGeminiFastModel)
        #expect(geminiBody.contains("\"inlineData\"") && geminiBody.contains(expectedB64))

        let ollamaTransport = makeOKTransport(body: LLMTestConstants.ollamaChatResponseJSON)
        _ = try await LocalLLMProvider(protocolKind: .ollama, transport: ollamaTransport).complete(request)
        let ollamaBody = try extractRequestBody(from: ollamaTransport)
        #expect(ollamaBody.contains("\"images\"") && ollamaBody.contains(expectedB64))

        let openAITransport = makeOKTransport(body: LLMTestConstants.openAIChatResponseJSON)
        _ = try await LocalLLMProvider(protocolKind: .openAICompatible, baseURL: LLMTestConstants.openAIBaseURL, transport: openAITransport).complete(request)
        let openAIImageURL = try extractOpenAIImageURL(from: openAITransport)
        #expect(openAIImageURL == "data:image/png;base64,\(expectedB64)")

        let rejectTransport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(statusCode: LLMTestConstants.httpStatusBadRequest, data: Data(LLMTestConstants.plainTextModelRejectBody.utf8))
        }
        let plainLocal = LocalLLMProvider(protocolKind: .ollama, transport: rejectTransport)
        let localGateway = LLMGateway(
            preferences: AIProviderPreferences(routeMode: .localOnly),
            antigravityProvider: plainLocal,
            codexProvider: plainLocal,
            localProvider: plainLocal,
            geminiProvider: plainLocal
        )
        let verifier = ScriptedVisualVerifier(results: [VisualCaptureResult(pngData: pngData, domIssues: [], captureLatencyMs: 25)])
        let degraded = try await VisualCritiqueService(gateway: localGateway, visualVerifier: verifier).critique(snapshot: makeStateService().currentSnapshot())
        #expect(degraded.visionScore == nil)
        #expect(degraded.providerUsed == LLMConstants.visualProviderDeterministicDOM)
        #expect(degraded.overallScore == degraded.geometryScore)
    }

    /// 验证 VisualCritiqueService 的 0.45/0.55 融合权重、P0 DOM 硬缺陷封顶与无图离线降级。
    @Test
    @MainActor
    func visualCritiqueServiceFusesWeightsCapsP0DOMDefectsAndDegradesOffline() async throws {
        let snapshot = try makeStateService().currentSnapshot()
        let pngData = Data(LLMTestConstants.samplePNGBytes)
        let visionProvider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.visualReview: [.success(LLMTestConstants.visionHighJSON), .success(LLMTestConstants.visionHighJSON)]]
        )
        let gateway = makeCLIOnlyGateway(primary: visionProvider)

        let cleanVerifier = ScriptedVisualVerifier(results: [VisualCaptureResult(pngData: pngData, domIssues: [], captureLatencyMs: 20)])
        let fused = await VisualCritiqueService(gateway: gateway, visualVerifier: cleanVerifier).critique(snapshot: snapshot)
        let expectedFused = Int((Double(fused.geometryScore) * LLMConstants.visualCritiqueGeometryWeight + Double(LLMTestConstants.visionScoreHigh) * LLMConstants.visualCritiqueVisionWeight).rounded())
        #expect(fused.visionScore == LLMTestConstants.visionScoreHigh)
        #expect(fused.overallScore == expectedFused)
        #expect(fused.passed)
        #expect(fused.providerUsed == LLMConstants.providerIdAntigravity)

        let domIssue = DOMVisualIssue(widgetId: M1SeedConstants.inboxDockId, kind: .overflowClipping, detail: "Text clipped")
        let domFailVerifier = ScriptedVisualVerifier(results: [VisualCaptureResult(pngData: pngData, domIssues: [domIssue], captureLatencyMs: 20)])
        let capped = await VisualCritiqueService(gateway: gateway, visualVerifier: domFailVerifier).critique(snapshot: snapshot)
        #expect(!capped.passed)
        #expect(capped.overallScore <= LLMConstants.visualCritiqueP0ScoreCap)
        #expect(capped.defects.contains { $0.severity == CoreConstants.visualDefectSeverityP0 && $0.widgetId == M1SeedConstants.inboxDockId })

        let offlineReport = await VisualCritiqueService(gateway: gateway, visualVerifier: nil).critique(snapshot: snapshot)
        #expect(offlineReport.visionScore == nil)
        #expect(offlineReport.providerUsed == LLMConstants.visualProviderDeterministic)
        #expect(offlineReport.overallScore == offlineReport.geometryScore)
    }

    /// 验证 WidgetGenerationService 准确区分整桌重排 layout-plan 与单组件倒计时新建意图。
    @Test
    @MainActor
    func widgetGenerationServiceRoutesLayoutDesignVsSingleWidgetCreationAccurately() async throws {
        #expect(WidgetGenerationService.isLayoutDesignIntent(LLMTestConstants.layoutFullRearrangePrompt))
        #expect(!WidgetGenerationService.isLayoutDesignIntent(LLMTestConstants.countdownCreatePrompt))

        let stateService = try makeStateService()
        let initialCount = stateService.currentSnapshot().widgets.count
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .layoutPlan: [.success(LLMTestConstants.layoutMirroredBentoJSON)],
                .visualReview: [.success(LLMTestConstants.visionHighJSON)],
                .widgetSandboxCodeGen: [.success(LLMTestConstants.validSandboxDraftJSON)],
            ]
        )
        let gateway = makeCLIOnlyGateway(primary: provider)
        let verifier = ScriptedVisualVerifier(results: [VisualCaptureResult(pngData: Data(LLMTestConstants.samplePNGBytes), domIssues: [], captureLatencyMs: 15)])
        let generation = WidgetGenerationService(store: stateService, gateway: gateway, visualVerifier: verifier)
        let collector = ReviewStatusCollector()

        let layoutRes = try await generation.handlePrompt(
            requestId: LLMTestConstants.promptRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.layoutFullRearrangePrompt),
            onStatus: { collector.append($0) }
        )
        #expect(layoutRes.widgetId == CoreConstants.layoutPlanTargetWidgetId)
        #expect(layoutRes.snapshot.widgets.count == initialCount)
        #expect(collector.events.allSatisfy { $0.targetWidgetId == CoreConstants.layoutPlanTargetWidgetId })
        #expect(collector.events.last?.state == .ready)

        let createRes = try await generation.handlePrompt(
            requestId: LLMTestConstants.promptRequestId,
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.countdownCreatePrompt),
            onStatus: { _ in }
        )
        #expect(createRes.widgetId != CoreConstants.layoutPlanTargetWidgetId)
        #expect(createRes.widgetId.hasPrefix(CoreConstants.generatedWidgetIdPrefix))
        #expect(createRes.snapshot.widgets.count == initialCount + 1)
    }

    /// 验证 AILayoutDesignService 两轮精修择优提交高分方案、拒绝次轮劣化且全桌重排后解锁保留内容。
    @Test
    @MainActor
    func aiLayoutDesignServiceRefinesTwoRoundsMonotonicallyCommitsBestAndPreservesLocks() async throws {
        let stateImproved = try makeStateService()
        _ = try stateImproved.setLocked(widgetId: M1SeedConstants.projectPodsId, locked: true)
        _ = try stateImproved.setLocked(widgetId: M1SeedConstants.quickNoteId, locked: true)
        let lockedBefore = captureLockedMeta(in: stateImproved)
        let diagnostics = DiagnosticsRecorder()
        let png = Data(LLMTestConstants.samplePNGBytes)
        let improveProvider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .layoutPlan: [.success(LLMTestConstants.layoutSawtoothJSON), .success(LLMTestConstants.layoutMirroredBentoJSON)],
                .visualReview: [.success(LLMTestConstants.visionLowJSON), .success(LLMTestConstants.visionHighJSON)],
            ]
        )
        let improveGateway = makeCLIOnlyGateway(primary: improveProvider)
        let improveSvc = AILayoutDesignService(
            store: stateImproved,
            gateway: improveGateway,
            critiqueService: VisualCritiqueService(gateway: improveGateway, visualVerifier: ScriptedVisualVerifier(results: [VisualCaptureResult(pngData: png, domIssues: [], captureLatencyMs: 10)])),
            diagnosticsRecorder: diagnostics
        )
        let res1 = try await improveSvc.designLayout(requestId: "r-improve", prompt: LLMTestConstants.layoutFullRearrangePrompt, onStatus: { _ in })
        #expect(res1.snapshot.widgets.first { $0.id == M1SeedConstants.projectPodsId }?.grid == GridRect(x: 8, y: 0, w: 4, h: 3))
        #expect(res1.snapshot.widgets.allSatisfy { !$0.locked })
        #expect(diagnostics.snapshot().visualReviews.last?.rounds == 2)
        try assertUnlockedAndContentPreserved(lockedBefore, in: stateImproved)

        let stateMonotonic = try makeStateService()
        let regressProvider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .layoutPlan: [.success(LLMTestConstants.layoutSawtoothJSON), .success(LLMTestConstants.layoutMirroredBentoJSON)],
                .visualReview: [.success(LLMTestConstants.visionMidJSON), .success(LLMTestConstants.visionRegressedJSON)],
            ]
        )
        let regressGateway = makeCLIOnlyGateway(primary: regressProvider)
        let regressSvc = AILayoutDesignService(
            store: stateMonotonic,
            gateway: regressGateway,
            critiqueService: VisualCritiqueService(gateway: regressGateway, visualVerifier: ScriptedVisualVerifier(results: [VisualCaptureResult(pngData: png, domIssues: [], captureLatencyMs: 10)]))
        )
        let res2 = try await regressSvc.designLayout(requestId: "r-regress", prompt: LLMTestConstants.layoutFullRearrangePrompt, onStatus: { _ in })
        #expect(res2.snapshot.widgets.first { $0.id == M1SeedConstants.inboxDockId }?.grid == GridRect(x: 9, y: 2, w: 2, h: 2))
    }

    /// 验证模型失败自动回退确定性 Bento 重排以及默认局部整理绝对保护已锁定锚点坐标与锁态。
    @Test
    @MainActor
    func aiLayoutDesignServiceFallsBackToDeterministicBentoAndProtectsLockedAnchors() async throws {
        let stateFallback = try makeStateService()
        _ = try stateFallback.setLocked(widgetId: M1SeedConstants.projectPodsId, locked: true)
        let fallbackAnchorBefore = try #require(stateFallback.widget(id: M1SeedConstants.projectPodsId))
        let offlineGateway = makeCLIOnlyGateway(primary: TaskScriptedProvider(id: LLMConstants.providerIdAntigravity, queues: [:]))
        let fallbackSvc = AILayoutDesignService(
            store: stateFallback,
            gateway: offlineGateway,
            critiqueService: VisualCritiqueService(gateway: offlineGateway, visualVerifier: nil)
        )
        let collector = ReviewStatusCollector()
        let fallbackRes = try await fallbackSvc.designLayout(
            requestId: "r-fallback",
            prompt: LLMTestConstants.layoutGentleTidyPrompt,
            onStatus: { collector.append($0) }
        )
        #expect(fallbackRes.widgetId == CoreConstants.layoutPlanTargetWidgetId)
        #expect(collector.events.last?.state == .ready)
        let fallbackAnchorAfter = try #require(fallbackRes.snapshot.widgets.first { $0.id == M1SeedConstants.projectPodsId })
        #expect(fallbackAnchorAfter.grid == fallbackAnchorBefore.grid && fallbackAnchorAfter.locked)
        #expect(LayoutAestheticEvaluator.evaluate(grid: fallbackRes.snapshot.grid, widgets: fallbackRes.snapshot.widgets).overallScore >= CoreConstants.aestheticPassThreshold)

        let stateProtected = try makeStateService()
        _ = try stateProtected.setLocked(widgetId: M1SeedConstants.projectPodsId, locked: true)
        _ = try stateProtected.setLocked(widgetId: M1SeedConstants.quickNoteId, locked: true)
        let podsBefore = try #require(stateProtected.widget(id: M1SeedConstants.projectPodsId))
        let noteBefore = try #require(stateProtected.widget(id: M1SeedConstants.quickNoteId))
        let greedyGateway = makeCLIOnlyGateway(primary: TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.layoutPlan: [.success(LLMTestConstants.layoutLockedPreserveAttemptJSON)]]
        ))
        let protectedSvc = AILayoutDesignService(
            store: stateProtected,
            gateway: greedyGateway,
            critiqueService: VisualCritiqueService(gateway: greedyGateway, visualVerifier: nil)
        )
        let protectedRes = try await protectedSvc.designLayout(
            requestId: "r-lock",
            prompt: LLMTestConstants.layoutGentleTidyPrompt,
            onStatus: { _ in }
        )
        let podsAfter = try #require(protectedRes.snapshot.widgets.first { $0.id == M1SeedConstants.projectPodsId })
        let noteAfter = try #require(protectedRes.snapshot.widgets.first { $0.id == M1SeedConstants.quickNoteId })
        #expect(podsAfter.grid == podsBefore.grid && podsAfter.locked)
        #expect(noteAfter.grid == noteBefore.grid && noteAfter.locked)
    }

    /// 验证七组件五十八格全锁桌面重排时突破六十五分限制并在首轮达标收敛同时统一置为未锁定。
    @Test
    @MainActor
    func aiLayoutDesignServiceBreaksSixtyFiveCapAndConvergesRoundOneOnSevenLockedDesktop() async throws {
        let stateService = try makeSevenLockedLegacyStateService()
        let initial = stateService.currentSnapshot().widgets
        #expect(initial.count == LLMTestConstants.sevenLockedWidgetCount)
        let allInitiallyLocked = initial.allSatisfy(\.locked)
        #expect(allInitiallyLocked)
        #expect(initial.reduce(0) { $0 + $1.grid.w * $1.grid.h } == LLMTestConstants.sevenLockedLegacyCells)

        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.layoutPlan: [.success(LLMTestConstants.sevenLockedTidyJSON)]]
        )
        let gateway = makeCLIOnlyGateway(primary: provider)
        let diagnostics = DiagnosticsRecorder()
        let service = AILayoutDesignService(
            store: stateService,
            gateway: gateway,
            critiqueService: VisualCritiqueService(gateway: gateway, visualVerifier: nil),
            diagnosticsRecorder: diagnostics
        )
        let collector = ReviewStatusCollector()
        let result = try await service.designLayout(
            requestId: LLMTestConstants.sevenLockedRequestId,
            prompt: LLMTestConstants.layoutGentleTidyPrompt,
            onStatus: { collector.append($0) }
        )

        let review = try #require(diagnostics.snapshot().visualReviews.last)
        #expect(review.rounds == 1)
        #expect(review.passed)
        #expect(review.geometryScore > CoreConstants.aestheticHardBlockerScoreCap)
        #expect(review.overallScore >= CoreConstants.aestheticPassThreshold)
        #expect(provider.requests().filter { $0.taskKind == .layoutPlan }.count == 1)
        #expect(result.snapshot.widgets.count == LLMTestConstants.sevenLockedWidgetCount)
        #expect(result.snapshot.widgets.allSatisfy { !$0.locked })
        #expect(result.snapshot.widgets.first { $0.id == LLMTestConstants.sevenLockedSecondLeftId }?.grid == GridRect(x: 0, y: 3, w: 4, h: 2))
        #expect(result.snapshot.widgets.first { $0.id == LLMTestConstants.sevenLockedSecondRightId }?.grid == GridRect(x: 8, y: 3, w: 4, h: 2))
        #expect(collector.events.last?.state == .ready)
    }

    /// 验证单组件新建检出裁切缺陷时触发一轮视觉自精修并强制二次 SandboxCodeAuditor 审计。
    @Test
    @MainActor
    func singleWidgetCreationRefinesOnClippingDefectAndReAuditsSandboxCode() async throws {
        let stateService = try makeStateService()
        let diagnostics = DiagnosticsRecorder()
        let png = Data(LLMTestConstants.samplePNGBytes)
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.validSandboxDraftJSON),
                    .success(LLMTestConstants.unsafeSandboxDraftJSON),
                    .success(LLMTestConstants.refinedSafeSandboxDraftJSON),
                ],
                .visualReview: [
                    .success(LLMTestConstants.visionLowJSON),
                    .success(LLMTestConstants.visionHighJSON),
                ],
            ]
        )
        let verifier = ScriptedVisualVerifier(results: [
            VisualCaptureResult(
                pngData: png,
                domIssues: [DOMVisualIssue(widgetId: "any", kind: .domOverlap, detail: "Card clipped or overlapping")],
                captureLatencyMs: 12
            ),
            VisualCaptureResult(pngData: png, domIssues: [], captureLatencyMs: 12),
        ])
        let generation = WidgetGenerationService(
            store: stateService,
            gateway: makeCLIOnlyGateway(primary: provider),
            visualVerifier: verifier,
            diagnosticsRecorder: diagnostics
        )
        let result = try await generation.handlePrompt(
            requestId: "r-widget-refine",
            params: WidgetSubmitPromptParams(prompt: LLMTestConstants.countdownCreatePrompt),
            onStatus: { _ in }
        )
        let created = try #require(result.snapshot.widgets.first { $0.id == result.widgetId })
        let sandboxRequests = provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }
        #expect(created.title == LLMTestConstants.refinedSandboxExpectedTitle)
        #expect(created.sandbox?.cspProfile == CoreConstants.sandboxStrictCSPProfile)
        #expect(sandboxRequests.count == LLMTestConstants.expectedMaxAttempts)
        #expect(sandboxRequests[2].userPrompt.contains(LLMTestConstants.ruleNetworkFetch))
        #expect(verifier.callCount() == 2)
        #expect(diagnostics.snapshot().visualReviews.last?.rounds == 2)
        #expect(diagnostics.snapshot().visualReviews.last?.passed == true)
    }

    /// 构造附带标准 PNG 图像附件的视觉审校推理请求样本。
    private func makeVisualReviewRequest() -> LLMRequest {
        LLMRequest(
            taskKind: .visualReview,
            systemPrompt: LLMTestConstants.sampleSystemPrompt,
            userPrompt: LLMTestConstants.sampleUserPrompt,
            jsonSchema: LLMConstants.visualCritiqueJSONSchema,
            attachments: [LLMImageAttachment(data: Data(LLMTestConstants.samplePNGBytes), filename: LLMTestConstants.sampleAttachmentName)]
        )
    }

    /// 构造返回 HTTP 200 与指定 JSON 正文的确定性 HTTP 传输桩。
    private func makeOKTransport(body: String) -> MultimodalHTTPTransport {
        MultimodalHTTPTransport { _ in
            HTTPResponsePayload(statusCode: LLMTestConstants.httpStatusOK, data: Data(body.utf8))
        }
    }

    /// 从传输桩首条请求提取 UTF-8 编码的 HTTP 请求体字符串。
    private func extractRequestBody(from transport: MultimodalHTTPTransport) throws -> String {
        try #require(transport.requests().first?.httpBody.flatMap { String(data: $0, encoding: .utf8) })
    }

    /// 解析 OpenAI 多模态请求 JSON 中 user 消息内嵌的 image_url 地址字符串。
    private func extractOpenAIImageURL(from transport: MultimodalHTTPTransport) throws -> String {
        let data = try #require(transport.requests().first?.httpBody)
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let messages = try #require(root["messages"] as? [[String: Any]])
        let contentParts = try #require(messages.last?["content"] as? [[String: Any]])
        let imagePart = try #require(contentParts.first { ($0["type"] as? String) == LLMConstants.openAIContentTypeImageURL })
        let imageObj = try #require(imagePart["image_url"] as? [String: Any])
        return try #require(imageObj["url"] as? String)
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

    /// 捕获全部已锁定组件的锁态、私有状态与用户提示词供全桌重排后核对。
    @MainActor
    private func captureLockedMeta(in service: DesktopStateService) -> [String: (Bool, [String: JSONValue], String?)] {
        Dictionary(
            uniqueKeysWithValues: service.currentSnapshot().widgets
                .filter(\.locked)
                .map { ($0.id, ($0.locked, $0.state, $0.userPrompt)) }
        )
    }

    /// 断言全桌重排后所有原锁定组件均解除锁定且私有状态与用户提示词保持完整不变。
    @MainActor
    private func assertUnlockedAndContentPreserved(
        _ expected: [String: (Bool, [String: JSONValue], String?)],
        in service: DesktopStateService
    ) throws {
        #expect(!expected.isEmpty)
        for (id, meta) in expected {
            let current = try #require(service.widget(id: id))
            #expect(current.locked == false)
            #expect(current.state == meta.1)
            #expect(current.userPrompt == meta.2)
        }
    }
}

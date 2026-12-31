// 验证 VisualCritiqueService 壁纸搭配解析钳制、AILayoutDesignService 零阻断换壁纸及 Agent 回滚。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖整桌壁纸搭配评审、直接美化终检自动换壁纸优雅降级及对话第十三工具原子撤销的测试套件。
@MainActor
struct WallpaperBeautifyAndAgentTests {
    /// 验证整桌审校解析并钳制越界壁纸分至 0...100、兼容缺字段旧 JSON 且单组件审校不产出壁纸评估。
    @Test
    func visualCritiqueParsesClampsAndScopesWallpaperHarmony() async throws {
        let snapshot = try makeAgentDesktopService(includeExistingClock: false).currentSnapshot()
        let provider = ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [
                .visualReview: [
                    .success(LLMTestConstants.wallpaperVisionClampedHighJSON),
                    .success(LLMTestConstants.wallpaperVisionClampedLowJSON),
                    .success(LLMTestConstants.visionHighJSON),
                    .success(LLMTestConstants.wallpaperVisionClampedHighJSON),
                ],
            ]
        )
        let service = VisualCritiqueService(
            gateway: makeSingleCLIWallpaperGateway(provider: provider),
            visualVerifier: makeSinglePNGVerifier()
        )

        let highHarmony = try #require(await service.critique(snapshot: snapshot).wallpaperHarmony)
        #expect(highHarmony.score == LLMTestConstants.wallpaperExpectedClampedMaxScore)
        #expect(highHarmony.mismatch)
        #expect(highHarmony.reason == "背景过于杂乱")
        #expect(highHarmony.recommendedPrompt == "Calm dark sapphire backdrop")

        let lowHarmony = await service.critique(snapshot: snapshot).wallpaperHarmony
        #expect(lowHarmony?.score == LLMTestConstants.wallpaperExpectedClampedMinScore)
        #expect(await service.critique(snapshot: snapshot).wallpaperHarmony == nil)

        let singleReport = await service.critique(snapshot: snapshot, focusWidgetId: M1SeedConstants.projectPodsId)
        #expect(singleReport.wallpaperHarmony == nil)
    }

    /// 验证终检命中 mismatch 或低分且开关开启时先落盘布局、再生图换壁纸并广播含换壁纸提示的 ready。
    @Test
    func aiLayoutDesignReplacesWallpaperOnMismatchAndLowScore() async throws {
        try await assertAutoWallpaperTriggered(visionJSON: LLMTestConstants.wallpaperVisionMismatchJSON)
        try await assertAutoWallpaperTriggered(visionJSON: LLMTestConstants.wallpaperVisionLowScoreNoFlagJSON)
    }

    /// 验证生图失败或系统应用壁纸抛错时绝不抛出异常且绝不回滚已提交布局。
    @Test
    func aiLayoutDesignDegradesGracefullyWithoutRollingBackOnFailures() async throws {
        let imgFail = try await runBeautifyScenario(
            visionJSON: LLMTestConstants.wallpaperVisionMismatchJSON,
            imageResult: .failure(.llmUnavailable("all image providers offline")),
            throwOnApply: false,
            autoEnabled: true
        )
        #expect(imgFail.appliedCount == 0)
        #expect(imgFail.projectPodsGridX == LLMTestConstants.wallpaperMirroredRightRailX)
        #expect(!imgFail.readyMessage.contains(LLMConstants.wallpaperStatusAppliedSuffix))

        let applyFail = try await runBeautifyScenario(
            visionJSON: LLMTestConstants.wallpaperVisionMismatchJSON,
            imageResult: .success(makeSampleImageResponse(providerId: LLMConstants.providerIdAntigravity)),
            throwOnApply: true,
            autoEnabled: true
        )
        #expect(applyFail.appliedCount == 1)
        #expect(applyFail.projectPodsGridX == LLMTestConstants.wallpaperMirroredRightRailX)
        #expect(!applyFail.readyMessage.contains(LLMConstants.wallpaperStatusAppliedSuffix))
    }

    /// 验证 autoReplaceWallpaperEnabled 关闭时不触发壁纸生图也不调用壁纸管理器。
    @Test
    func aiLayoutDesignSkipsWallpaperWhenAutoReplaceDisabled() async throws {
        let outcome = try await runBeautifyScenario(
            visionJSON: LLMTestConstants.wallpaperVisionMismatchJSON,
            imageResult: .success(makeSampleImageResponse(providerId: LLMConstants.providerIdAntigravity)),
            throwOnApply: false,
            autoEnabled: false
        )
        #expect(outcome.imageRequestCount == 0)
        #expect(outcome.appliedCount == 0)
        #expect(outcome.projectPodsGridX == LLMTestConstants.wallpaperMirroredRightRailX)
        #expect(!outcome.readyMessage.contains(LLMConstants.wallpaperStatusAppliedSuffix))
    }

    /// 验证对话 Agent 调用第十三工具换壁纸记录检查点且 undoTurn 原子恢复组件与原桌面壁纸。
    @Test
    func desktopAgentAppliesWallpaperRecordsCheckpointAndRestoresOnUndo() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let sessionStore = AgentSessionStore()
        let wallpaperManager = MockWallpaperManager(initialPath: LLMTestConstants.wallpaperOriginalPath)
        let provider = try ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [.agentStep: [.success(makeAgentWallpaperAndArchiveStepJSON())]],
            imageQueue: [.success(makeSampleImageResponse(providerId: LLMConstants.providerIdAntigravity))]
        )
        let agent = DesktopAgentService(
            store: store,
            gateway: makeSingleCLIWallpaperGateway(provider: provider),
            sessionStore: sessionStore,
            wallpaperManager: wallpaperManager
        )

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.wallpaperAgentTurnMessage)
        #expect(turn.result.canUndo)
        #expect(wallpaperManager.recordedAppliedImages().count == 1)
        #expect(store.currentSnapshot().archivedWidgets.contains { $0.id == M1SeedConstants.inboxDockId })
        #expect(turn.collector.progressEvents.contains {
            $0.phase == .toolRunning && $0.tool == .generateAndApplyWallpaper
        })
        #expect(turn.collector.progressEvents.contains {
            $0.phase == .toolDone && $0.tool == .generateAndApplyWallpaper
        })

        let undone = try await agent.undoTurn(
            params: AssistantUndoTurnParams(sessionId: LLMTestConstants.agentSessionPrimary)
        )
        #expect(undone.undoneTurnId == turn.result.turnId)
        #expect(store.widget(id: M1SeedConstants.inboxDockId)?.status == .active)
        #expect(wallpaperManager.recordedAppliedPaths() == [LLMTestConstants.wallpaperOriginalPath])
    }

    /// 验证 AgentStepCodec 对 generate_and_apply_wallpaper 空 prompt 抛出 llmInvalidOutput 并放行合法参数。
    @Test
    func agentStepCodecRejectsEmptyWallpaperPromptAndDecodesValidArguments() throws {
        let codec = AgentStepCodec()
        let emptyJSON = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(callId: "c-bad", tool: .generateAndApplyWallpaper, arguments: ["prompt": "   "]),
            ]
        )
        do {
            _ = try codec.decodeDecision(from: emptyJSON)
            Issue.record("Expected llmInvalidOutput for empty wallpaper prompt")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmInvalidOutput)
        }

        let validJSON = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "c-ok",
                    tool: .generateAndApplyWallpaper,
                    arguments: [
                        "prompt": LLMTestConstants.wallpaperPromptSample,
                        "styleHint": LLMTestConstants.wallpaperStyleHintSample,
                        "aspectRatio": CoreConstants.wallpaperDefaultAspectRatio,
                    ]
                ),
            ]
        )
        let call = try #require(try codec.decodeDecision(from: validJSON).toolCalls.first)
        #expect(call.tool == .generateAndApplyWallpaper)
        #expect(
            call.arguments == .generateAndApplyWallpaper(
                prompt: LLMTestConstants.wallpaperPromptSample,
                styleHint: LLMTestConstants.wallpaperStyleHintSample,
                aspectRatio: CoreConstants.wallpaperDefaultAspectRatio
            )
        )
    }

    /// 构造仅挂载单个 Antigravity 双能桩的隔离 CLI 网关。
    private func makeSingleCLIWallpaperGateway(provider: any LLMProvider) -> LLMGateway {
        let unused = ScriptedImageAndLLMProvider(id: LLMTestConstants.unusedProviderId)
        return makeWallpaperGateway(selectedProvider: .antigravity, agy: provider, codex: unused, gemini: unused)
    }

    /// 构造先归档一个未锁定组件并调用第十三工具换壁纸的对话 Agent 单步决策 JSON。
    private func makeAgentWallpaperAndArchiveStepJSON() throws -> String {
        let archiveCall = makeAgentToolCallDict(
            callId: "c-arch",
            tool: .archiveWidgets,
            arguments: ["widgetIds": [M1SeedConstants.inboxDockId]]
        )
        let wallpaperCall = makeAgentToolCallDict(
            callId: "c-wall",
            tool: .generateAndApplyWallpaper,
            arguments: [
                "prompt": LLMTestConstants.wallpaperPromptSample,
                "styleHint": LLMTestConstants.wallpaperStyleHintSample,
                "aspectRatio": CoreConstants.wallpaperDefaultAspectRatio,
            ]
        )
        return try encodeAgentStepJSON(
            toolCalls: [archiveCall, wallpaperCall],
            finishAfterTools: true,
            finalReply: LLMTestConstants.wallpaperAgentReplyDone
        )
    }

    /// 断言给定不搭配终检输出能触发先落盘布局、再生图换壁纸与终态提示广播闭环。
    private func assertAutoWallpaperTriggered(visionJSON: String) async throws {
        let outcome = try await runBeautifyScenario(
            visionJSON: visionJSON,
            imageResult: .success(makeSampleImageResponse(providerId: LLMConstants.providerIdAntigravity)),
            throwOnApply: false,
            autoEnabled: true
        )
        #expect(outcome.immediateGridX == LLMTestConstants.wallpaperMirroredRightRailX)
        #expect(outcome.immediatePlannerState == .generating)
        #expect(outcome.projectPodsGridX == LLMTestConstants.wallpaperMirroredRightRailX)
        #expect(outcome.imageRequestCount == 1)
        #expect(outcome.appliedCount == 1)
        #expect(outcome.sawWallpaperGeneratingStatus)
        #expect(outcome.finalPlannerState == .ready)
        #expect(outcome.readyMessage.contains(LLMConstants.wallpaperStatusAppliedSuffix))
    }

    /// 运行单次直接美化布局终检场景，先断言非阻断即时返回已落盘布局与 generating 态，再等待后台换壁纸收尾。
    private func runBeautifyScenario(
        visionJSON: String,
        imageResult: Result<LLMImageGenerationResponse, SmartDesktopError>,
        throwOnApply: Bool,
        autoEnabled: Bool
    ) async throws -> BeautifyWallpaperOutcome {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let releaseGate = autoEnabled ? AsyncTestGate() : nil
        defer { releaseGate?.release() }
        let (service, provider, wallpaperManager) = makeBeautifyHarness(
            store: store, visionJSON: visionJSON, imageResult: imageResult,
            releaseGate: releaseGate, throwOnApply: throwOnApply, autoEnabled: autoEnabled
        )
        let collector = ReviewStatusCollector()
        let returned = try await service.designLayout(
            requestId: LLMTestConstants.wallpaperBeautifyRequestId,
            prompt: LLMTestConstants.layoutFullRearrangePrompt,
            onStatus: { status in collector.append(status) }
        )
        let immediateGridX = returned.snapshot.widgets.first { $0.id == M1SeedConstants.projectPodsId }?.grid.x ?? -1
        let immediateState = returned.snapshot.plannerStatus.state
        releaseGate?.release()
        await service.waitForPendingWallpaperTask()
        let sawGen = collector.events.contains {
            $0.state == .generating && $0.message == LLMConstants.wallpaperStatusGenerating
        }
        return BeautifyWallpaperOutcome(
            immediateGridX: immediateGridX, immediatePlannerState: immediateState,
            projectPodsGridX: store.widget(id: M1SeedConstants.projectPodsId)?.grid.x ?? -1,
            imageRequestCount: provider.imageRequests().count,
            appliedCount: wallpaperManager.recordedAppliedImages().count,
            sawWallpaperGeneratingStatus: sawGen, finalPlannerState: collector.events.last?.state,
            readyMessage: collector.events.last?.message ?? ""
        )
    }

    /// 构造带门控双能桩与隔离壁纸管理器的 AILayoutDesignService 测试依赖组合。
    private func makeBeautifyHarness(
        store: DesktopStateService,
        visionJSON: String,
        imageResult: Result<LLMImageGenerationResponse, SmartDesktopError>,
        releaseGate: AsyncTestGate?,
        throwOnApply: Bool,
        autoEnabled: Bool
    ) -> (AILayoutDesignService, GatedImageAndLLMProvider, MockWallpaperManager) {
        let provider = GatedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [
                .layoutPlan: [.success(LLMTestConstants.layoutMirroredBentoJSON)],
                .visualReview: [.success(visionJSON)],
            ],
            imageSteps: [ScriptedImageStep(result: imageResult, releaseGate: releaseGate)]
        )
        let gateway = makeSingleCLIWallpaperGateway(provider: provider)
        let wallpaperManager = MockWallpaperManager(shouldThrowOnApply: throwOnApply)
        let service = AILayoutDesignService(
            store: store, gateway: gateway,
            critiqueService: VisualCritiqueService(gateway: gateway, visualVerifier: makeSinglePNGVerifier()),
            wallpaperManager: wallpaperManager, autoReplaceWallpaperEnabled: { autoEnabled }
        )
        return (service, provider, wallpaperManager)
    }
}

/// 封装直接美化终检换壁纸测试辅助方法的即时与最终观测结果摘要。
private struct BeautifyWallpaperOutcome {
    let immediateGridX: Int
    let immediatePlannerState: PlannerState
    let projectPodsGridX: Int
    let imageRequestCount: Int
    let appliedCount: Int
    let sawWallpaperGeneratingStatus: Bool
    let finalPlannerState: PlannerState?
    let readyMessage: String
}

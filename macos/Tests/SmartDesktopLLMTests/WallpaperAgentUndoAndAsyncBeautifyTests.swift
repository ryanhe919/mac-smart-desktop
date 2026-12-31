// 验证对话式 Agent 精准壁纸撤销边界与直接美化非阻断异步换壁纸及旧轮次取消回归用例。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖纯组件撤销零误覆壁纸、生图失败零伪撤销、同轮多换精准恢复 W0 及非阻断取消旧后台任务的测试套件。
@MainActor
struct WallpaperAgentUndoAndAsyncBeautifyTests {
    /// 验证纯小组件改动后执行 undoTurn 恢复组件状态且绝不调用 wallpaperManager.applyWallpaper(atPath:)。
    @Test
    func pureWidgetChangeUndoNeverOverwritesWallpaper() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let wallpaperManager = MockWallpaperManager(initialPath: LLMTestConstants.wallpaperOriginalPath)
        let archiveStep = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "c-arch-only",
                    tool: .archiveWidgets,
                    arguments: ["widgetIds": [M1SeedConstants.inboxDockId]]
                ),
            ],
            finishAfterTools: true,
            finalReply: LLMTestConstants.wallpaperArchiveOnlyReply
        )
        let provider = ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [.agentStep: [.success(archiveStep)]]
        )
        let agent = makeAgent(store: store, provider: provider, wallpaperManager: wallpaperManager)

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.wallpaperArchiveOnlyMessage)
        #expect(turn.result.canUndo)
        #expect(store.currentSnapshot().archivedWidgets.contains { $0.id == M1SeedConstants.inboxDockId })

        _ = try await agent.undoTurn(params: AssistantUndoTurnParams(sessionId: LLMTestConstants.agentSessionPrimary))
        #expect(store.widget(id: M1SeedConstants.inboxDockId)?.status == .active)
        #expect(wallpaperManager.recordedAppliedPaths().isEmpty)
    }

    /// 验证 local_only 生图失败的 generate_and_apply_wallpaper 轮次返回 canUndo == false 且不压入空检查点。
    @Test
    func failedWallpaperGenerationDoesNotPushEmptyCheckpoint() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let sessionStore = AgentSessionStore()
        let wallpaperManager = MockWallpaperManager(initialPath: LLMTestConstants.wallpaperOriginalPath)
        let step1 = try encodeAgentStepJSON(
            toolCalls: [makeWallpaperCallDict(callId: "c-wall-local")],
            finishAfterTools: false
        )
        let step2 = try encodeAgentStepJSON(
            toolCalls: [],
            finishAfterTools: true,
            finalReply: LLMTestConstants.wallpaperLocalOnlyReply
        )
        let localProvider = ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdLocal,
            textQueues: [.agentStep: [.success(step1), .success(step2)]]
        )
        let unused = ScriptedImageAndLLMProvider(id: LLMTestConstants.unusedProviderId)
        let gateway = makeWallpaperGateway(
            selectedProvider: .local,
            agy: unused,
            codex: unused,
            local: localProvider,
            gemini: unused
        )
        let agent = DesktopAgentService(
            store: store,
            gateway: gateway,
            sessionStore: sessionStore,
            wallpaperManager: wallpaperManager
        )

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.wallpaperAgentTurnMessage)
        #expect(turn.result.canUndo == false)
        #expect(await sessionStore.hasCheckpoint(for: LLMTestConstants.agentSessionPrimary) == false)
        #expect(wallpaperManager.recordedAppliedImages().isEmpty)
    }

    /// 验证同轮先改组件再连续两次换壁纸（W0->W1->W2）后 undoTurn 回滚组件并精准恢复原始 W0。
    @Test
    func multiWallpaperTurnUndoRestoresWidgetsAndOriginalW0() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let wallpaperManager = MockWallpaperManager(initialPath: LLMTestConstants.wallpaperOriginalPath)
        let stepJSON = try encodeAgentStepJSON(
            toolCalls: [
                makeArchiveInboxCallDict(callId: "c-arch-multi"),
                makeWallpaperCallDict(callId: "c-wall-1"),
                makeWallpaperCallDict(callId: "c-wall-2"),
            ],
            finishAfterTools: true,
            finalReply: LLMTestConstants.wallpaperDoubleApplyReply
        )
        let provider = try ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [.agentStep: [.success(stepJSON)]],
            imageQueue: [
                .success(makeSampleImageResponse(providerId: LLMConstants.providerIdAntigravity)),
                .success(makeSampleImageResponse(
                    providerId: LLMConstants.providerIdAntigravity,
                    marker: LLMTestConstants.wallpaperSecondMarkerByte
                )),
            ]
        )
        let agent = makeAgent(store: store, provider: provider, wallpaperManager: wallpaperManager)

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.wallpaperAgentTurnMessage)
        #expect(turn.result.canUndo)
        #expect(wallpaperManager.recordedAppliedImages().count == 2)
        #expect(store.currentSnapshot().archivedWidgets.contains { $0.id == M1SeedConstants.inboxDockId })

        _ = try await agent.undoTurn(params: AssistantUndoTurnParams(sessionId: LLMTestConstants.agentSessionPrimary))
        #expect(store.widget(id: M1SeedConstants.inboxDockId)?.status == .active)
        #expect(wallpaperManager.recordedAppliedPaths() == [LLMTestConstants.wallpaperOriginalPath])
        #expect(await wallpaperManager.currentWallpaperPath() == LLMTestConstants.wallpaperOriginalPath)
    }

    /// 验证 undoTurn 时 applyWallpaper(atPath:) 抛错不阻断组件状态恢复且不崩溃。
    @Test
    func undoRestoresWidgetsEvenWhenWallpaperRestoreThrows() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let wallpaperManager = MockWallpaperManager(
            initialPath: LLMTestConstants.wallpaperOriginalPath,
            shouldThrowOnApplyPath: true
        )
        let stepJSON = try encodeAgentStepJSON(
            toolCalls: [makeArchiveInboxCallDict(callId: "c-arch-err"), makeWallpaperCallDict(callId: "c-wall-err")],
            finishAfterTools: true,
            finalReply: LLMTestConstants.wallpaperAgentReplyDone
        )
        let provider = try ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [.agentStep: [.success(stepJSON)]],
            imageQueue: [.success(makeSampleImageResponse(providerId: LLMConstants.providerIdAntigravity))]
        )
        let agent = makeAgent(store: store, provider: provider, wallpaperManager: wallpaperManager)

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.wallpaperAgentTurnMessage)
        let undone = try await agent.undoTurn(
            params: AssistantUndoTurnParams(sessionId: LLMTestConstants.agentSessionPrimary)
        )
        #expect(undone.undoneTurnId == turn.result.turnId)
        #expect(store.widget(id: M1SeedConstants.inboxDockId)?.status == .active)
        #expect(wallpaperManager.recordedAppliedPaths() == [LLMTestConstants.wallpaperOriginalPath])
    }

    /// 验证 designLayout 面对慢速生图通道立即返回已落盘布局，且连续两次发起时取消旧后台任务绝不覆写新一轮。
    @Test
    func designLayoutIsNonBlockingAndCancelsPreviousBackgroundWallpaperTask() async throws {
        let env = try makeTwoRoundAsyncBeautifyFixture()
        defer { env.r1Release.release() }

        let firstReturned = try await env.service.designLayout(
            requestId: LLMTestConstants.wallpaperRound1RequestId,
            prompt: LLMTestConstants.layoutFullRearrangePrompt,
            onStatus: { status in env.collector.append(status) }
        )
        #expect(firstReturned.snapshot.widgets.first { $0.id == M1SeedConstants.projectPodsId }?.grid.x
            == LLMTestConstants.wallpaperMirroredRightRailX)
        #expect(firstReturned.snapshot.plannerStatus.state == .generating)
        #expect(env.wallpaperManager.recordedAppliedImages().isEmpty)

        await env.r1Entered.wait()
        _ = try await env.service.designLayout(
            requestId: LLMTestConstants.wallpaperRound2RequestId,
            prompt: LLMTestConstants.layoutFullRearrangePrompt,
            onStatus: { status in env.collector.append(status) }
        )
        await env.r1Exited.wait()
        await env.service.waitForPendingWallpaperTask()

        #expect(env.wallpaperManager.recordedAppliedImages().map(\.data) == [env.round2Image.imageData])
        let readyEvents = env.collector.events.filter { $0.state == .ready }
        #expect(readyEvents.count == 1)
        #expect(readyEvents.first?.requestId == LLMTestConstants.wallpaperRound2RequestId)
        #expect(env.store.currentSnapshot().plannerStatus.requestId == LLMTestConstants.wallpaperRound2RequestId)
        #expect(env.store.currentSnapshot().plannerStatus.state == .ready)
    }

    /// 构造挂载单 Antigravity 通道的隔离 DesktopAgentService 实例。
    private func makeAgent(
        store: DesktopStateService,
        provider: any LLMProvider,
        wallpaperManager: MockWallpaperManager
    ) -> DesktopAgentService {
        let unused = ScriptedImageAndLLMProvider(id: LLMTestConstants.unusedProviderId)
        let gateway = makeWallpaperGateway(selectedProvider: .antigravity, agy: provider, codex: unused, gemini: unused)
        return DesktopAgentService(
            store: store,
            gateway: gateway,
            sessionStore: AgentSessionStore(),
            wallpaperManager: wallpaperManager
        )
    }

    /// 构造收纳默认收件箱小组件的原子工具调用字典。
    private func makeArchiveInboxCallDict(callId: String) -> [String: Any] {
        makeAgentToolCallDict(
            callId: callId,
            tool: .archiveWidgets,
            arguments: ["widgetIds": [M1SeedConstants.inboxDockId]]
        )
    }

    /// 构造标准 generate_and_apply_wallpaper 原子工具调用字典。
    private func makeWallpaperCallDict(callId: String) -> [String: Any] {
        makeAgentToolCallDict(
            callId: callId,
            tool: .generateAndApplyWallpaper,
            arguments: [
                "prompt": LLMTestConstants.wallpaperPromptSample,
                "styleHint": LLMTestConstants.wallpaperStyleHintSample,
                "aspectRatio": CoreConstants.wallpaperDefaultAspectRatio,
            ]
        )
    }
}

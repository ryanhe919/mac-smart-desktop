// 验证核心「仅保留模拟时钟清理多余组件」回归场景、锁定二次确认双通道与反同轮解锁绕过铁律。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖锁定组件严格二次确认、快路径/自然语言确认、否定词拒绝与反同轮绕过复锁的测试套件。
@Suite
@MainActor
struct DesktopAgentLockGuardTests {
    /// 验证「移除多余的组件只保留带表盘的时钟」首轮不重造时钟、未锁收纳、锁定跳过并次轮快路径确认放行。
    @Test
    func keepOnlyClockArchivesUnlockedSkipsLockedAndConfirmsViaQuickPath() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        #expect(store.currentSnapshot().widgets.count == LLMTestConstants.agentSeedActiveCountWithClock)
        let (agent, provider) = try makeKeepOnlyClockAgent(store: store)

        let turn1 = try await sendAgentTurn(service: agent, message: LLMTestConstants.agentKeepClockPrompt)
        let pending = try assertFirstCleanupTurnResult(turn1.result)

        let turn2 = try await sendAgentTurn(
            service: agent,
            message: LLMTestConstants.agentQuickConfirmPrompt,
            confirmLockedIds: pending.widgetIds
        )
        #expect(provider.requests().count == LLMTestConstants.agentExpectedTwoStepCallCount)
        #expect(turn2.result.pendingConfirmation == nil)
        #expect(turn2.result.snapshot.widgets.map(\.id) == [LLMTestConstants.agentClockWidgetId])
        #expect(turn2.result.snapshot.archivedWidgets.count == 5)
    }

    /// 验证次轮自然语言肯定回复放行锁定项，而含否定词「不要/保持锁定」的回复严守拦截。
    @Test
    func naturalLanguageConfirmAllowsLockedWhileNegationRefuses() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let agent = try makeNLConfirmAgent(store: store)

        let turn1 = try await sendAgentTurn(service: agent, message: LLMTestConstants.agentKeepClockPrompt)
        #expect(turn1.result.pendingConfirmation?.widgetIds.count == LLMTestConstants.agentSeedLockedCount)

        let denied = try await sendAgentTurn(service: agent, message: LLMTestConstants.agentNLNegationPrompt)
        #expect(denied.result.toolCalls.first?.status == .skippedLocked)
        #expect(store.widget(id: M1SeedConstants.projectPodsId) != nil)
        #expect(store.widget(id: M1SeedConstants.quickNoteId) != nil)
        #expect(denied.result.pendingConfirmation != nil)

        let confirmed = try await sendAgentTurn(service: agent, message: LLMTestConstants.agentNLConfirmPrompt)
        #expect(confirmed.result.toolCalls.first?.status == .completed)
        #expect(confirmed.result.pendingConfirmation == nil)
        #expect(store.widget(id: M1SeedConstants.projectPodsId) == nil)
        #expect(store.widget(id: M1SeedConstants.quickNoteId) == nil)
    }

    /// 验证模型在同轮内先 set_widget_lock(false) 再 archive_widgets 被硬拦截并自动复锁。
    @Test
    func blocksSameTurnUnlockBypassBeforeArchiveAndRelocks() async throws {
        try await verifySameTurnUnlockBypassBlocked(
            targetTool: .archiveWidgets,
            targetArgs: ["widgetIds": [M1SeedConstants.projectPodsId]],
            expectedOperation: .archive
        )
    }

    /// 验证模型在同轮内先 set_widget_lock(false) 再 delete_widgets 被硬拦截并自动复锁。
    @Test
    func blocksSameTurnUnlockBypassBeforeDeleteAndRelocks() async throws {
        try await verifySameTurnUnlockBypassBlocked(
            targetTool: .deleteWidgets,
            targetArgs: ["widgetIds": [M1SeedConstants.projectPodsId]],
            expectedOperation: .delete
        )
    }

    /// 验证模型在同轮内先 set_widget_lock(false) 再 move_resize_widgets 被硬拦截并自动复锁。
    @Test
    func blocksSameTurnUnlockBypassBeforeMoveResizeAndRelocks() async throws {
        let placements: [[String: Any]] = [[
            "widgetId": M1SeedConstants.projectPodsId,
            "x": LLMTestConstants.agentMovedRectX,
            "y": LLMTestConstants.agentMovedRectY,
            "w": LLMTestConstants.agentMovedRectW,
            "h": LLMTestConstants.agentMovedRectH,
        ]]
        try await verifySameTurnUnlockBypassBlocked(
            targetTool: .moveResizeWidgets,
            targetArgs: ["placements": placements],
            expectedOperation: .moveResize
        )
    }

    /// 构造「仅保留模拟时钟清理多余组件」回归场景所需的脚本化 Agent 实例。
    private func makeKeepOnlyClockAgent(
        store: DesktopStateService
    ) throws -> (DesktopAgentService, TaskScriptedProvider) {
        let extraIds = [
            M1SeedConstants.projectPodsId,
            M1SeedConstants.devPortsId,
            M1SeedConstants.contextBriefId,
            M1SeedConstants.inboxDockId,
            M1SeedConstants.quickNoteId,
        ]
        let call = makeAgentToolCallDict(callId: "c1", tool: .archiveWidgets, arguments: ["widgetIds": extraIds])
        let step1 = try encodeAgentStepJSON(toolCalls: [call], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: "已保留现有模拟时钟并收纳未锁定组件，两个已锁定组件需确认。")
        let (gateway, provider) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        return (DesktopAgentService(store: store, gateway: gateway), provider)
    }

    /// 核验首轮清理不重造时钟、立即收纳未锁定项并返回含双锁定项的待确认对象。
    private func assertFirstCleanupTurnResult(
        _ result: AssistantSendMessageResult
    ) throws -> AssistantLockedConfirmation {
        #expect(result.toolCalls.first?.status == .skippedLocked)
        let clocks = result.snapshot.widgets.filter { $0.id == LLMTestConstants.agentClockWidgetId }
        #expect(clocks.count == 1)
        #expect(result.snapshot.widgets.count == 3)
        let pending = try #require(result.pendingConfirmation)
        #expect(pending.operation == .archive)
        #expect(Set(pending.widgetIds) == [M1SeedConstants.projectPodsId, M1SeedConstants.quickNoteId])
        return pending
    }

    /// 构造自然语言肯定与否定二次确认测试使用的脚本化 Agent 实例。
    private func makeNLConfirmAgent(store: DesktopStateService) throws -> DesktopAgentService {
        let lockedIds = [M1SeedConstants.projectPodsId, M1SeedConstants.quickNoteId]
        let call = makeAgentToolCallDict(callId: "c1", tool: .archiveWidgets, arguments: ["widgetIds": lockedIds])
        let finalStep = try encodeAgentStepJSON(
            toolCalls: [call],
            finishAfterTools: true,
            finalReply: "已按确认收纳。"
        )
        let outputs: [Result<String, SmartDesktopError>] = [
            .success(try encodeAgentStepJSON(toolCalls: [call])),
            .success(try encodeAgentStepJSON(finalReply: "已跳过锁定组件，请确认。")),
            .success(try encodeAgentStepJSON(toolCalls: [call])),
            .success(try encodeAgentStepJSON(finalReply: "仍保持锁定未收纳。")),
            .success(finalStep),
        ]
        let (gateway, _) = makeAgentGateway(stepOutputs: outputs)
        return DesktopAgentService(store: store, gateway: gateway)
    }

    /// 执行同轮先解锁再对初始锁定组件发起受保护写操作的公共反绕过断言流程。
    private func verifySameTurnUnlockBypassBlocked(
        targetTool: AssistantToolName,
        targetArgs: [String: Any],
        expectedOperation: AssistantLockedOperation
    ) async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let originalRect = try #require(store.widget(id: M1SeedConstants.projectPodsId)?.grid)
        let unlockCall = makeAgentToolCallDict(
            callId: "c1",
            tool: .setWidgetLock,
            arguments: ["widgetIds": [M1SeedConstants.projectPodsId], "locked": false]
        )
        let bypassCall = makeAgentToolCallDict(callId: "c2", tool: targetTool, arguments: targetArgs)
        let step1 = try encodeAgentStepJSON(toolCalls: [unlockCall, bypassCall], finishAfterTools: true)
        let step2 = try encodeAgentStepJSON(finalReply: "已锁定保护该组件，请确认后再执行。")
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.agentBypassPrompt)
        #expect(turn.result.toolCalls.count == 2)
        #expect(turn.result.toolCalls[1].tool == targetTool)
        #expect(turn.result.toolCalls[1].status == .skippedLocked)
        #expect(turn.result.pendingConfirmation?.operation == expectedOperation)
        #expect(turn.result.pendingConfirmation?.widgetIds == [M1SeedConstants.projectPodsId])

        let protected = try #require(store.widget(id: M1SeedConstants.projectPodsId))
        #expect(protected.locked == true)
        #expect(protected.grid == originalRect)
    }
}

// 验证对话式桌面 Agent 单步快路径、无步数与熔断硬限自主决策、取消中止、十轮 FIFO 撤销栈与会话重置闭环。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 ReAct 自由迭代、取消安全中止、连续失败自主决策、快路径条件判定、十轮撤销栈与会话重置的测试套件。
@Suite
@MainActor
struct DesktopAgentLimitsAndUndoTests {
    /// 验证批量 toolCalls 且 finishAfterTools 为 true 且全成功无截图时单次调用即收敛。
    @Test
    func fastPathFinishesInSingleLLMCallWhenAllToolsSucceedWithoutCapture() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let archiveCall = makeAgentToolCallDict(
            callId: "c2",
            tool: .archiveWidgets,
            arguments: ["widgetIds": [M1SeedConstants.inboxDockId]]
        )
        let step1 = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(callId: "c1", tool: .listWidgets, arguments: ["includeArchived": false]),
                archiveCall,
            ],
            finishAfterTools: true,
            finalReply: "已单步完成清理。"
        )
        let (gateway, provider) = makeAgentGateway(stepOutputs: [.success(step1)])
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let turn = try await sendAgentTurn(service: agent, message: "收起最近文件")
        #expect(provider.requests().count == LLMTestConstants.agentExpectedSingleCallCount)
        #expect(turn.result.reply == "已单步完成清理。")
        #expect(turn.result.canUndo == true)
        #expect(turn.collector.progressEvents.last?.phase == .ready)
    }

    /// 验证遇 skipped_locked、工具失败或视觉截图时自动忽略 finishAfterTools 快路径并进入下一步。
    @Test
    func bypassesFastPathOnSkippedLockedFailureAndSnapshot() async throws {
        try await assertFastPathBypassed(
            firstCall: makeAgentToolCallDict(
                callId: "c1",
                tool: .archiveWidgets,
                arguments: ["widgetIds": [M1SeedConstants.projectPodsId]]
            ),
            verifier: nil
        )
        try await assertFastPathBypassed(
            firstCall: makeAgentToolCallDict(
                callId: "c1",
                tool: .getWidgetDetail,
                arguments: ["widgetId": LLMTestConstants.agentMissingWidgetId]
            ),
            verifier: nil
        )
        try await assertFastPathBypassed(
            firstCall: makeAgentToolCallDict(callId: "c1", tool: .captureDesktopSnapshot),
            verifier: RecordingAgentVisualVerifier()
        )
    }

    /// 验证超过八步（连续十步工具调用）不强制中断直至 AI 自主收口，且外部任务取消时安全中止。
    @Test
    func runsBeyondEightStepsUntilAutonomousCompletionAndStopsCleanlyOnTaskCancellation() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let listStep = try encodeAgentStepJSON(
            toolCalls: [makeAgentToolCallDict(callId: "c1", tool: .listWidgets, arguments: ["includeArchived": false])],
            finishAfterTools: false
        )
        let finalStep = try encodeAgentStepJSON(finalReply: LLMTestConstants.agentUnboundedConvergedReply)
        let outputs = Array(
            repeating: Result<String, SmartDesktopError>.success(listStep),
            count: LLMTestConstants.agentTenToolStepsCount
        ) + [.success(finalStep)]
        let (gateway, provider) = makeAgentGateway(stepOutputs: outputs)
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let turn = try await sendAgentTurn(service: agent, message: "持续检查桌面")
        #expect(provider.requests().count == LLMTestConstants.agentElevenTotalCallsCount)
        #expect(turn.result.toolCalls.count == LLMTestConstants.agentTenToolStepsCount)
        #expect(turn.result.reply == LLMTestConstants.agentUnboundedConvergedReply)

        try await assertLoopAbortsCleanlyWhenTaskCancelled(listStep: listStep)
    }

    /// 验证同一工具连续失败三次不触发熔断，真实报错持续回传模型并支持自主修复成功或自主收口。
    @Test
    func consecutiveFailuresNeverTripCircuitBreakerAndAllowAutonomousRecoveryOrStop() async throws {
        let failingStep = try encodeAgentStepJSON(
            toolCalls: [makeAgentToolCallDict(
                callId: "c1",
                tool: .getWidgetDetail,
                arguments: ["widgetId": LLMTestConstants.agentMissingWidgetId]
            )],
            finishAfterTools: false
        )
        try await assertRecoveryAfterThreeConsecutiveFailures(failingStep: failingStep)
        try await assertAutonomousStopAfterThreeConsecutiveFailures(failingStep: failingStep)
    }

    /// 验证十一轮写操作触发十轮 FIFO 撤销栈淘汰最早项，并覆盖最新与指定 turnId 撤回行为。
    @Test
    func undoStackEnforcesTenTurnFIFOLimitAndSupportsLatestAndSpecificTurnUndo() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let sessionStore = AgentSessionStore()
        let agent = try makeElevenMutationAgent(store: store, sessionStore: sessionStore)
        let turnIds = try await runElevenMutationTurns(agent: agent)

        let count = await sessionStore.checkpointCount(for: LLMTestConstants.agentSessionPrimary)
        #expect(count == LLMTestConstants.agentExpectedUndoCap)

        let latestUndo = try await agent.undoTurn(
            params: AssistantUndoTurnParams(sessionId: LLMTestConstants.agentSessionPrimary)
        )
        #expect(latestUndo.undoneTurnId == turnIds.last)
        #expect(latestUndo.canUndo == true)

        let specificUndo = try await agent.undoTurn(
            params: AssistantUndoTurnParams(sessionId: LLMTestConstants.agentSessionPrimary, turnId: turnIds[5])
        )
        #expect(specificUndo.undoneTurnId == turnIds[5])
        #expect(await sessionStore.checkpointCount(for: LLMTestConstants.agentSessionPrimary) == 4)

        await #expect {
            _ = try await agent.undoTurn(
                params: AssistantUndoTurnParams(sessionId: LLMTestConstants.agentSessionPrimary, turnId: turnIds[0])
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .invalidParams
        }
    }

    /// 验证 resetSession 彻底清空会话历史、挂起锁定确认态与内存撤销检查点栈。
    @Test
    func resetSessionClearsHistoryPendingConfirmationAndUndoStack() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let sessionStore = AgentSessionStore()
        let call = makeAgentToolCallDict(
            callId: "c1",
            tool: .archiveWidgets,
            arguments: ["widgetIds": [M1SeedConstants.inboxDockId, M1SeedConstants.projectPodsId]]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [call], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: "已收起未锁定组件，项目舱需确认。")
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let agent = DesktopAgentService(store: store, gateway: gateway, sessionStore: sessionStore)

        let turn1 = try await sendAgentTurn(service: agent, message: "收起组件")
        #expect(turn1.result.canUndo == true)
        #expect(turn1.result.pendingConfirmation != nil)

        let reset = try await agent.resetSession(
            params: AssistantResetSessionParams(sessionId: LLMTestConstants.agentSessionPrimary)
        )
        #expect(reset.cleared == true)
        #expect(await sessionStore.history(for: LLMTestConstants.agentSessionPrimary).isEmpty)
        #expect(await sessionStore.awaitingConfirmation(for: LLMTestConstants.agentSessionPrimary) == nil)
        #expect(await sessionStore.hasCheckpoint(for: LLMTestConstants.agentSessionPrimary) == false)

        await #expect {
            _ = try await agent.undoTurn(
                params: AssistantUndoTurnParams(sessionId: LLMTestConstants.agentSessionPrimary)
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .invalidParams
        }
    }

    /// 在无上限 ReAct 循环执行期间触发外部任务取消并验证安全抛出 CancellationError。
    private func assertLoopAbortsCleanlyWhenTaskCancelled(listStep: String) async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let outputs = Array(
            repeating: Result<String, SmartDesktopError>.success(listStep),
            count: LLMTestConstants.agentTenToolStepsCount
        )
        let (gateway, provider) = makeAgentGateway(stepOutputs: outputs)
        let agent = DesktopAgentService(store: store, gateway: gateway)
        let taskHolder = CancellableTaskBox()
        let task = Task<AssistantSendMessageResult, Error> { @MainActor in
            let params = AssistantSendMessageParams(
                sessionId: LLMTestConstants.agentSessionSecondary,
                message: "无限轮询直到外部取消"
            )
            return try await agent.handleMessage(
                requestId: LLMTestConstants.agentRequestId,
                params: params,
                onProgress: { payload in
                    if payload.stepIndex >= LLMTestConstants.agentCancelStepTriggerIndex {
                        taskHolder.cancel()
                    }
                },
                onSnapshotChanged: { _ in }
            )
        }
        taskHolder.set(task)

        var caughtCancellation = false
        do {
            _ = try await task.value
        } catch is CancellationError {
            caughtCancellation = true
        }
        #expect(caughtCancellation)
        #expect(provider.requests().count < LLMTestConstants.agentTenToolStepsCount)
    }

    /// 构造用于连续十一轮写操作撤销栈测试的脚本化 Agent 实例。
    private func makeElevenMutationAgent(
        store: DesktopStateService,
        sessionStore: AgentSessionStore
    ) throws -> DesktopAgentService {
        var steps: [Result<String, SmartDesktopError>] = []
        for idx in 0 ..< LLMTestConstants.agentElevenMutationsCount {
            let call = makeAgentToolCallDict(
                callId: "c\(idx)",
                tool: .setWidgetLock,
                arguments: ["widgetIds": [M1SeedConstants.devPortsId], "locked": idx.isMultiple(of: 2)]
            )
            let json = try encodeAgentStepJSON(toolCalls: [call], finishAfterTools: true, finalReply: "ok-\(idx)")
            steps.append(.success(json))
        }
        let (gateway, _) = makeAgentGateway(stepOutputs: steps)
        return DesktopAgentService(store: store, gateway: gateway, sessionStore: sessionStore)
    }

    /// 顺序执行十一轮锁态切换对话并返回全部轮次标识数组。
    private func runElevenMutationTurns(agent: DesktopAgentService) async throws -> [String] {
        var turnIds: [String] = []
        for idx in 0 ..< LLMTestConstants.agentElevenMutationsCount {
            let turn = try await sendAgentTurn(service: agent, message: "切换锁态 \(idx)")
            turnIds.append(turn.result.turnId)
        }
        return turnIds
    }

    /// 核验存在跳锁、失败或截图产出的步骤在标记 finishAfterTools 为 true 时仍会进入第二步推理。
    private func assertFastPathBypassed(
        firstCall: [String: Any],
        verifier: (any VisualVerifying)?
    ) async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let step1 = try encodeAgentStepJSON(toolCalls: [firstCall], finishAfterTools: true, finalReply: "premature")
        let step2 = try encodeAgentStepJSON(finalReply: "second-step-converged")
        let (gateway, provider) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let agent = DesktopAgentService(store: store, gateway: gateway, visualVerifier: verifier)

        let turn = try await sendAgentTurn(service: agent, message: "测试快路径跳过条件")
        #expect(provider.requests().count == LLMTestConstants.agentExpectedTwoStepCallCount)
        #expect(turn.result.reply.contains("second-step-converged"))
    }

    /// 核验连续三次工具失败后模型收到真实错误并在第四步调整合法参数成功收口。
    private func assertRecoveryAfterThreeConsecutiveFailures(failingStep: String) async throws {
        let recoverStep = try encodeAgentStepJSON(
            toolCalls: [makeAgentToolCallDict(
                callId: "c4",
                tool: .getWidgetDetail,
                arguments: ["widgetId": M1SeedConstants.devPortsId]
            )],
            finishAfterTools: true,
            finalReply: LLMTestConstants.agentAutonomousRecoveredReply
        )
        let outputs = Array(
            repeating: Result<String, SmartDesktopError>.success(failingStep),
            count: LLMTestConstants.agentThreeConsecutiveFailureCount
        ) + [.success(recoverStep)]
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let (gateway, provider) = makeAgentGateway(stepOutputs: outputs)
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let turn = try await sendAgentTurn(service: agent, message: "读取组件详情并重试")
        #expect(provider.requests().count == LLMTestConstants.agentExpectedFourStepRecoveryCount)
        #expect(turn.result.toolCalls.count == LLMTestConstants.agentExpectedFourStepRecoveryCount)
        #expect(turn.result.toolCalls.last?.status == .completed)
        #expect(turn.result.reply == LLMTestConstants.agentAutonomousRecoveredReply)
        let fourthPrompt = try #require(provider.requests().last?.userPrompt)
        #expect(fourthPrompt.contains(LLMConstants.agentErrorKindNotFound))
    }

    /// 核验连续三次工具失败后模型收到真实错误并可在第四步以空 toolCalls 自主汇报收口。
    private func assertAutonomousStopAfterThreeConsecutiveFailures(failingStep: String) async throws {
        let giveUpStep = try encodeAgentStepJSON(finalReply: LLMTestConstants.agentAutonomousGiveUpReply)
        let outputs = Array(
            repeating: Result<String, SmartDesktopError>.success(failingStep),
            count: LLMTestConstants.agentThreeConsecutiveFailureCount
        ) + [.success(giveUpStep)]
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let (gateway, provider) = makeAgentGateway(stepOutputs: outputs)
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let turn = try await sendAgentTurn(service: agent, message: "读取缺失组件详情")
        #expect(provider.requests().count == LLMTestConstants.agentExpectedFourStepRecoveryCount)
        #expect(turn.result.toolCalls.count == LLMTestConstants.agentThreeConsecutiveFailureCount)
        #expect(turn.result.reply == LLMTestConstants.agentAutonomousGiveUpReply)
    }
}

/// 在异步进度回调中安全持有并触发外部取消信号的任务句柄容器。
@MainActor
private final class CancellableTaskBox {
    private var task: Task<AssistantSendMessageResult, Error>?

    /// 绑定当前正在执行的对话轮次任务句柄。
    func set(_ task: Task<AssistantSendMessageResult, Error>) {
        self.task = task
    }

    /// 取消已绑定的对话轮次任务。
    func cancel() {
        task?.cancel()
    }
}

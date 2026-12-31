// 全量覆盖对话式桌面 Agent 十二个正交原子工具、单组件瞬时截图生命周期与确认移动保锁契约。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖感知取图、生命周期、空间排布与专职设计美化全部十二个原子工具的集成测试套件。
@Suite
@MainActor
struct DesktopAgentToolsTests {
    /// 验证 list_widgets、get_widget_detail 与 capture_desktop_snapshot 正确填充视觉分并释放整桌图。
    @Test
    func readAndDesktopSnapshotToolsPopulateVisualScoreAndReleaseAttachment() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let verifier = RecordingAgentVisualVerifier()
        let detailCall = makeAgentToolCallDict(
            callId: "c2",
            tool: .getWidgetDetail,
            arguments: ["widgetId": M1SeedConstants.quickNoteId]
        )
        let step1 = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(callId: "c1", tool: .listWidgets, arguments: ["includeArchived": true]),
                detailCall,
                makeAgentToolCallDict(callId: "c3", tool: .captureDesktopSnapshot),
            ],
            finishAfterTools: true
        )
        let step2 = try encodeAgentStepJSON(
            toolCalls: [makeAgentToolCallDict(callId: "c4", tool: .listWidgets, arguments: ["includeArchived": false])]
        )
        let step3 = try encodeAgentStepJSON(finalReply: "桌面巡检完成。")
        let (gateway, provider) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2), .success(step3)])
        let agent = DesktopAgentService(store: store, gateway: gateway, visualVerifier: verifier)

        let turn = try await sendAgentTurn(service: agent, message: "巡检桌面与详情")
        #expect(turn.result.visualScore != nil)
        #expect(verifier.targets() == [nil])
        let stepRequests = provider.requests().filter { $0.taskKind == .agentStep }
        #expect(stepRequests.count == 3)
        #expect(stepRequests[0].attachments.isEmpty)
        #expect(stepRequests[1].attachments.map(\.filename) == [LLMConstants.agentDesktopSnapshotFilename])
        #expect(stepRequests[2].attachments.isEmpty)
    }

    /// 验证 capture_widget_snapshot 仅将单组件 PNG 附着至紧邻下一步与同轮美化调用并触发美化后离屏自检。
    @Test
    func captureWidgetSnapshotAttachesOnlyToNextStepAndBeautifyThenReleases() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let verifier = RecordingAgentVisualVerifier()
        let originalClock = try #require(store.widget(id: LLMTestConstants.agentClockWidgetId))
        let (gateway, provider) = try makeCaptureAndBeautifyGateway()
        let agent = DesktopAgentService(store: store, gateway: gateway, visualVerifier: verifier)

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.agentBeautifyPrompt)
        #expect(verifier.targets() == [LLMTestConstants.agentClockWidgetId, LLMTestConstants.agentClockWidgetId])
        #expect(turn.result.visualScore != nil)
        assertEphemeralWidgetAttachmentLifecycle(provider: provider)

        let edited = try #require(turn.result.snapshot.widgets.first { $0.id == LLMTestConstants.agentClockWidgetId })
        #expect(edited.title == LLMTestConstants.agentBeautifiedClockTitle)
        #expect(edited.grid == originalClock.grid)
        #expect(edited.locked == originalClock.locked)
        #expect(edited.state == originalClock.state)
    }

    /// 验证 archive_widgets、restore_widgets、delete_widgets 与 set_widget_lock 四个生命周期工具全闭环。
    @Test
    func lifecycleToolsArchiveRestoreSetLockAndDelete() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let calls: [[String: Any]] = [
            makeAgentToolCallDict(
                callId: "c1",
                tool: .archiveWidgets,
                arguments: ["widgetIds": [M1SeedConstants.devPortsId]]
            ),
            makeAgentToolCallDict(
                callId: "c2",
                tool: .restoreWidgets,
                arguments: ["widgetIds": [M1SeedConstants.devPortsId], "locked": false]
            ),
            makeAgentToolCallDict(
                callId: "c3",
                tool: .setWidgetLock,
                arguments: ["widgetIds": [M1SeedConstants.devPortsId], "locked": true]
            ),
            makeAgentToolCallDict(
                callId: "c4",
                tool: .deleteWidgets,
                arguments: ["widgetIds": [M1SeedConstants.inboxDockId]]
            ),
        ]
        let step1 = try encodeAgentStepJSON(toolCalls: calls, finishAfterTools: true, finalReply: "已完成生命周期变更。")
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1)])
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let turn = try await sendAgentTurn(service: agent, message: "整理生命周期")
        #expect(turn.result.toolCalls.map(\.tool) == [.archiveWidgets, .restoreWidgets, .setWidgetLock, .deleteWidgets])
        #expect(turn.result.toolCalls.allSatisfy { $0.status == .completed })
        #expect(store.widget(id: M1SeedConstants.devPortsId)?.locked == true)
        #expect(store.widget(id: M1SeedConstants.inboxDockId) == nil)
        #expect(!turn.result.snapshot.archivedWidgets.contains { $0.id == M1SeedConstants.inboxDockId })
    }

    /// 验证 move_resize_widgets 对已锁定项首轮拦截，次轮确认移动至目标坐标后仍严格保留 locked == true。
    @Test
    func moveResizeWidgetsKeepsLockedFlagTrueAfterConfirmedMove() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let targetRect = GridRect(
            x: LLMTestConstants.agentMovedRectX,
            y: LLMTestConstants.agentMovedRectY,
            w: LLMTestConstants.agentMovedRectW,
            h: LLMTestConstants.agentMovedRectH
        )
        let agent = try makeMoveLockedAgent(store: store, targetRect: targetRect)

        let turn1 = try await sendAgentTurn(service: agent, message: "移动项目舱到顶部中央")
        let pending = try #require(turn1.result.pendingConfirmation)
        #expect(pending.operation == .moveResize)
        #expect(pending.widgetIds == [M1SeedConstants.projectPodsId])

        let turn2 = try await sendAgentTurn(
            service: agent,
            message: LLMTestConstants.agentQuickConfirmPrompt,
            confirmLockedIds: pending.widgetIds
        )
        #expect(turn2.result.toolCalls.first?.status == .completed)
        let moved = try #require(store.widget(id: M1SeedConstants.projectPodsId))
        #expect(moved.grid == targetRect)
        #expect(moved.locked == true)
    }

    /// 验证 arrange_desktop_layout 绕锁重排填充 visualScore 且 design_widget 经专职生成器落位首选空位。
    @Test
    func arrangeDesktopLayoutAndDesignWidgetExecuteEndToEnd() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let preferredRect = GridRect(
            x: LLMTestConstants.agentPreferredDesignX,
            y: LLMTestConstants.agentPreferredDesignY,
            w: LLMTestConstants.agentPreferredDesignW,
            h: LLMTestConstants.agentPreferredDesignH
        )
        let agent = try makeArrangeAndDesignAgent(store: store, preferredRect: preferredRect)

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.agentDesignPrompt)
        #expect(turn.result.toolCalls.map(\.tool) == [.arrangeDesktopLayout, .designWidget])
        #expect(turn.result.toolCalls.allSatisfy { $0.status == .completed })
        #expect(turn.result.visualScore != nil)
        let createdId = try #require(turn.result.toolCalls[1].affectedWidgetIds.first)
        let created = try #require(store.widget(id: createdId))
        #expect(created.grid == preferredRect)
        #expect(created.locked == false)
    }

    /// 构造单组件截图随后原地美化的三步决策与专职生成网关。
    private func makeCaptureAndBeautifyGateway() throws -> (LLMGateway, TaskScriptedProvider) {
        let captureCall = makeAgentToolCallDict(
            callId: "c1",
            tool: .captureWidgetSnapshot,
            arguments: ["widgetId": LLMTestConstants.agentClockWidgetId]
        )
        let beautifyCall = makeAgentToolCallDict(
            callId: "c2",
            tool: .beautifyOrEditWidget,
            arguments: [
                "widgetId": LLMTestConstants.agentClockWidgetId,
                "prompt": LLMTestConstants.agentBeautifyPrompt,
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [captureCall], finishAfterTools: true)
        let step2 = try encodeAgentStepJSON(toolCalls: [beautifyCall], finishAfterTools: false)
        let step3 = try encodeAgentStepJSON(finalReply: "已结合特写截图完成美化。")
        return makeAgentGateway(
            stepOutputs: [.success(step1), .success(step2), .success(step3)],
            generationOutputs: [.success(LLMTestConstants.agentBeautifiedClockDraftJSON)]
        )
    }

    /// 构造移动锁定项目舱测试使用的脚本化 Agent 实例。
    private func makeMoveLockedAgent(
        store: DesktopStateService,
        targetRect: GridRect
    ) throws -> DesktopAgentService {
        let moveCall = makeAgentToolCallDict(
            callId: "c1",
            tool: .moveResizeWidgets,
            arguments: [
                "placements": [[
                    "widgetId": M1SeedConstants.projectPodsId,
                    "x": targetRect.x,
                    "y": targetRect.y,
                    "w": targetRect.w,
                    "h": targetRect.h,
                ]],
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [moveCall])
        let step2 = try encodeAgentStepJSON(finalReply: "项目舱已锁定，请确认后再移动。")
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        return DesktopAgentService(store: store, gateway: gateway)
    }

    /// 构造同批执行重排与新建小组件测试使用的脚本化 Agent 实例。
    private func makeArrangeAndDesignAgent(
        store: DesktopStateService,
        preferredRect: GridRect
    ) throws -> DesktopAgentService {
        let arrangeCall = makeAgentToolCallDict(
            callId: "c1",
            tool: .arrangeDesktopLayout,
            arguments: ["instruction": LLMTestConstants.agentArrangePrompt, "includeLocked": false]
        )
        let designCall = makeAgentToolCallDict(
            callId: "c2",
            tool: .designWidget,
            arguments: [
                "prompt": LLMTestConstants.agentDesignPrompt,
                "preferredGrid": [
                    "x": preferredRect.x,
                    "y": preferredRect.y,
                    "w": preferredRect.w,
                    "h": preferredRect.h,
                ],
            ]
        )
        let step1 = try encodeAgentStepJSON(
            toolCalls: [arrangeCall, designCall],
            finishAfterTools: true,
            finalReply: "已重排桌面并新建便签。"
        )
        let (gateway, _) = makeAgentGateway(
            stepOutputs: [.success(step1)],
            generationOutputs: [.success(LLMTestConstants.validSchemaDraftJSON)]
        )
        return DesktopAgentService(store: store, gateway: gateway)
    }

    /// 核验单组件特写 PNG 仅附着于紧邻的下一步 agentStep 与同轮美化生成调用，其余步骤均为空。
    private func assertEphemeralWidgetAttachmentLifecycle(provider: TaskScriptedProvider) {
        let allRequests = provider.requests()
        let stepRequests = allRequests.filter { $0.taskKind == .agentStep }
        let genRequests = allRequests.filter {
            $0.taskKind == .widgetSandboxCodeGen || $0.taskKind == .widgetSchemaGen
        }
        #expect(stepRequests.count == 3)
        #expect(stepRequests[0].attachments.isEmpty)
        #expect(stepRequests[1].attachments.map(\.filename) == [LLMConstants.agentWidgetSnapshotFilename])
        #expect(stepRequests[2].attachments.isEmpty)
        #expect(genRequests.count == 1)
        #expect(genRequests[0].attachments.map(\.filename) == [LLMConstants.agentWidgetSnapshotFilename])
    }
}

// 深度验证生命周期、移动缩放、只读感知、壁纸工具与快速确认的全部错误与边界分支。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖生命周期、布局、只读、壁纸与快速确认全部未命中、越界、冲突与失败降级路径的测试套件。
@Suite
@MainActor
struct CoverageAgentLifecycleAndEdgeTests {
    /// 验证归档、恢复、删除、锁态切换工具在目标组件均不存在时准确返回 not_found 失败状态。
    @Test
    func lifecycleToolsReturnNotFoundForMissingTargets() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let missing = [LLMTestConstants.covMissingWidgetId]
        let calls: [[String: Any]] = [
            makeAgentToolCallDict(callId: "c-arch", tool: .archiveWidgets, arguments: ["widgetIds": missing]),
            makeAgentToolCallDict(callId: "c-rest", tool: .restoreWidgets, arguments: ["widgetIds": missing]),
            makeAgentToolCallDict(callId: "c-del", tool: .deleteWidgets, arguments: ["widgetIds": missing]),
            makeAgentToolCallDict(
                callId: "c-lock",
                tool: .setWidgetLock,
                arguments: ["widgetIds": missing, "locked": true]
            ),
        ]
        let step1 = try encodeAgentStepJSON(toolCalls: calls, finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: "已检查全部不存在的目标。")
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let (result, _) = try await sendAgentTurn(service: agent, message: "处理不存在的组件")
        #expect(result.toolCalls.count == 4)
        #expect(result.toolCalls.allSatisfy { $0.status == AssistantToolCallStatus.failed })
    }

    /// 验证 move_resize_widgets 对小于 2x2、越界坐标、不存在目标与锁定位置冲突返回准确失败状态。
    @Test
    func moveResizeWidgetsRejectsTooSmallOutOfBoundsMissingAndLockedConflict() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let lockedWidget = try #require(store.widget(id: M1SeedConstants.projectPodsId))
        let clockId = LLMTestConstants.agentClockWidgetId
        let calls: [[String: Any]] = [
            makeAgentToolCallDict(
                callId: "c-small",
                tool: .moveResizeWidgets,
                arguments: ["placements": [["widgetId": clockId, "x": 0, "y": 0, "w": 1, "h": 2]]]
            ),
            makeAgentToolCallDict(
                callId: "c-oob",
                tool: .moveResizeWidgets,
                arguments: ["placements": [["widgetId": clockId, "x": 99, "y": 0, "w": 2, "h": 2]]]
            ),
            makeAgentToolCallDict(
                callId: "c-miss",
                tool: .moveResizeWidgets,
                arguments: ["placements": [["widgetId": LLMTestConstants.covMissingWidgetId, "x": 0, "y": 0, "w": 2, "h": 2]]]
            ),
            makeAgentToolCallDict(
                callId: "c-conflict",
                tool: .moveResizeWidgets,
                arguments: ["placements": [[
                    "widgetId": clockId,
                    "x": lockedWidget.grid.x,
                    "y": lockedWidget.grid.y,
                    "w": lockedWidget.grid.w,
                    "h": lockedWidget.grid.h,
                ]]]
            ),
        ]
        let step1 = try encodeAgentStepJSON(toolCalls: calls, finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: "已反馈全部非法坐标。")
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let (result, _) = try await sendAgentTurn(service: agent, message: "测试非法移动缩放")
        #expect(result.toolCalls.count == 4)
        #expect(result.toolCalls.allSatisfy { $0.status == AssistantToolCallStatus.failed })
    }

    /// 验证只读工具在含归档列表、目标不存在及无离屏截图但含 DOM 缺陷场景下的降级与输出。
    @Test
    func readToolsHandleArchivedListingMissingCaptureTargetAndDOMIssues() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        _ = try store.archiveWidget(widgetId: LLMTestConstants.agentClockWidgetId)
        let activeId = try #require(store.currentSnapshot().widgets.first?.id)
        let domIssue = DOMVisualIssue(widgetId: activeId, kind: .overflowClipping, detail: "clipped text")
        let verifier = RecordingAgentVisualVerifier(
            widgetResult: VisualCaptureResult(pngData: nil, domIssues: [domIssue], captureLatencyMs: 5),
            desktopResult: VisualCaptureResult(pngData: nil, domIssues: [domIssue], captureLatencyMs: 5)
        )
        let calls: [[String: Any]] = [
            makeAgentToolCallDict(callId: "c-list", tool: .listWidgets, arguments: ["includeArchived": true]),
            makeAgentToolCallDict(
                callId: "c-detail-miss",
                tool: .getWidgetDetail,
                arguments: ["widgetId": LLMTestConstants.covMissingWidgetId]
            ),
            makeAgentToolCallDict(
                callId: "c-cap-miss",
                tool: .captureWidgetSnapshot,
                arguments: ["widgetId": LLMTestConstants.covMissingWidgetId]
            ),
            makeAgentToolCallDict(callId: "c-cap-ok", tool: .captureWidgetSnapshot, arguments: ["widgetId": activeId]),
            makeAgentToolCallDict(callId: "c-desk", tool: .captureDesktopSnapshot, arguments: [:]),
        ]
        let step1 = try encodeAgentStepJSON(toolCalls: calls, finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: "只读体检完成。")
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let agent = DesktopAgentService(store: store, gateway: gateway, visualVerifier: verifier)

        let (result, _) = try await sendAgentTurn(service: agent, message: "检查桌面与归档组件")
        #expect(result.toolCalls.map(\.status) == [.completed, .failed, .failed, .completed, .completed])
    }

    /// 验证壁纸工具在缺少壁纸管理器时报错，且替换壁纸抛出异常时记录检查点并返回失败状态。
    @Test
    func wallpaperToolHandlesMissingManagerAndApplyFailure() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let wallCall = makeAgentToolCallDict(
            callId: "c-wall",
            tool: .generateAndApplyWallpaper,
            arguments: ["prompt": "calm mist mountains", "styleHint": "nordic minimal", "aspectRatio": "16:9"]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [wallCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: "壁纸处理结束。")
        let (noMgrGateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let agentNoMgr = DesktopAgentService(store: store, gateway: noMgrGateway, wallpaperManager: nil)

        let (noMgrRes, _) = try await sendAgentTurn(service: agentNoMgr, sessionId: "s-w1", message: "换壁纸")
        #expect(noMgrRes.toolCalls[0].status == AssistantToolCallStatus.failed)

        let imageResp = try makeSampleImageResponse(providerId: LLMConstants.providerIdAntigravity)
        let imgProvider = ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            textQueues: [.agentStep: [.success(step1), .success(step2)]],
            imageQueue: [.success(imageResp)]
        )
        let imgGateway = makeWallpaperGateway(agy: imgProvider, codex: imgProvider, gemini: imgProvider)
        let failingManager = MockWallpaperManager(shouldThrowOnApply: true)
        let agentFailApply = DesktopAgentService(store: store, gateway: imgGateway, wallpaperManager: failingManager)

        let (applyFailRes, _) = try await sendAgentTurn(service: agentFailApply, sessionId: "s-w2", message: "换壁纸")
        #expect(applyFailRes.toolCalls[0].status == AssistantToolCallStatus.failed)
    }

    /// 验证 delete_widgets 与 arrange_desktop_layout 触发锁定拦截后经快路径二次确认直接放行执行。
    @Test
    func quickConfirmFastPathExecutesDeleteAndArrangeLockedWidgets() async throws {
        let deleteStore = try makeAgentDesktopService(includeExistingClock: false)
        let lockedId = M1SeedConstants.projectPodsId
        let delCall = makeAgentToolCallDict(callId: "c-del-l", tool: .deleteWidgets, arguments: ["widgetIds": [lockedId]])
        let delStep1 = try encodeAgentStepJSON(toolCalls: [delCall], finishAfterTools: false)
        let delStep2 = try encodeAgentStepJSON(finalReply: "请确认删除锁定项。")
        let (delGateway, _) = makeAgentGateway(stepOutputs: [.success(delStep1), .success(delStep2)])
        let delAgent = DesktopAgentService(store: deleteStore, gateway: delGateway)

        let delTurn1 = try await sendAgentTurn(service: delAgent, sessionId: "s-qc-del", message: "永久删除项目舱")
        let delPending = try #require(delTurn1.result.pendingConfirmation)
        let delTurn2 = try await sendAgentTurn(
            service: delAgent,
            sessionId: "s-qc-del",
            message: LLMTestConstants.agentQuickConfirmPrompt,
            confirmLockedIds: delPending.widgetIds
        )
        #expect(delTurn2.result.pendingConfirmation == nil)
        #expect(deleteStore.widget(id: lockedId) == nil)

        let arrStore = try makeAgentDesktopService(includeExistingClock: false)
        for widget in arrStore.currentSnapshot().widgets {
            _ = try arrStore.setLocked(widgetId: widget.id, locked: true)
        }
        let arrCall = makeAgentToolCallDict(
            callId: "c-arr-l",
            tool: .arrangeDesktopLayout,
            arguments: ["instruction": LLMTestConstants.covArrangeAllPrompt, "includeLocked": true]
        )
        let arrStep1 = try encodeAgentStepJSON(toolCalls: [arrCall], finishAfterTools: false)
        let arrStep2 = try encodeAgentStepJSON(finalReply: "请确认重排全部锁定项。")
        let (arrGateway, _) = makeAgentGateway(stepOutputs: [.success(arrStep1), .success(arrStep2)])
        let arrAgent = DesktopAgentService(store: arrStore, gateway: arrGateway)

        let arrTurn1 = try await sendAgentTurn(service: arrAgent, sessionId: "s-qc-arr", message: "重排桌面")
        let arrPending = try #require(arrTurn1.result.pendingConfirmation)
        let arrTurn2 = try await sendAgentTurn(
            service: arrAgent,
            sessionId: "s-qc-arr",
            message: LLMTestConstants.agentQuickConfirmPrompt,
            confirmLockedIds: arrPending.widgetIds
        )
        #expect(arrTurn2.result.pendingConfirmation == nil)
        #expect(arrTurn2.result.toolCalls.first?.status == .completed)
    }
}

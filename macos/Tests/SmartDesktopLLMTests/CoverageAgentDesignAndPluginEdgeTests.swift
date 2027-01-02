// 深度验证设计、美化锁保护缩放、Rust 插件生成与增量编辑工具的边界及错误路径。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 design_widget、beautify_or_edit_widget 与 Rust 插件工具异常及涉锁分支的测试套件。
@Suite
@MainActor
struct CoverageAgentDesignAndPluginEdgeTests {
    /// 验证美化不存在组件返回 failed，且美化锁定组件并改尺寸时更新内容但跳过缩放挂起确认。
    @Test
    func beautifyHandlesMissingTargetLockedResizeAndOutOfBoundsResize() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let clockId = LLMTestConstants.agentClockWidgetId
        _ = try store.setLocked(widgetId: clockId, locked: true)
        let validDraft = LLMTestConstants.agentBeautifiedClockDraftJSON
        let missCall = makeAgentToolCallDict(
            callId: "c-b-miss",
            tool: .beautifyOrEditWidget,
            arguments: ["widgetId": LLMTestConstants.covMissingWidgetId, "prompt": "美化"]
        )
        let lockedResizeCall = makeAgentToolCallDict(
            callId: "c-b-locked",
            tool: .beautifyOrEditWidget,
            arguments: [
                "widgetId": clockId,
                "prompt": "美化并放大时钟",
                "targetGrid": ["x": 0, "y": 0, "w": 4, "h": 4],
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [missCall, lockedResizeCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: "已处理美化请求。")
        let (gateway, _) = makeAgentGateway(
            stepOutputs: [.success(step1), .success(step2)],
            generationOutputs: [.success(validDraft)]
        )
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let (result, _) = try await sendAgentTurn(service: agent, sessionId: "s-b-1", message: "美化组件")
        #expect(result.toolCalls.map(\.status) == [.failed, .skippedLocked])
        #expect(result.pendingConfirmation?.operation == .moveResize)

        _ = try store.setLocked(widgetId: clockId, locked: false)
        let oobResizeCall = makeAgentToolCallDict(
            callId: "c-b-oob",
            tool: .beautifyOrEditWidget,
            arguments: [
                "widgetId": clockId,
                "prompt": "美化并缩至非法尺寸",
                "targetGrid": ["x": 0, "y": 0, "w": 1, "h": 1],
            ]
        )
        let (oobGateway, _) = try makeAgentGateway(
            stepOutputs: [
                .success(encodeAgentStepJSON(toolCalls: [oobResizeCall], finishAfterTools: false)),
                .success(step2),
            ],
            generationOutputs: [.success(validDraft)]
        )
        let oobAgent = DesktopAgentService(store: store, gateway: oobGateway)
        let (oobResult, _) = try await sendAgentTurn(service: oobAgent, sessionId: "s-b-2", message: "美化非法尺寸")
        #expect(oobResult.toolCalls[0].status == .completed)
        #expect(oobResult.toolCalls[0].summary.contains("未生效"))
    }

    /// 验证未注入 Rust 插件编译服务时 design_rust_plugin_widget 与 edit_rust_plugin_widget 均报错。
    @Test
    func rustPluginToolsFailCleanlyWhenRustServiceIsNotInjected() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let designCall = makeAgentToolCallDict(
            callId: "c-rd-nil",
            tool: .designRustPluginWidget,
            arguments: ["prompt": "监控磁盘 IO"]
        )
        let editCall = makeAgentToolCallDict(
            callId: "c-re-nil",
            tool: .editRustPluginWidget,
            arguments: ["widgetId": LLMTestConstants.editPluginWidgetId, "prompt": "改为华氏度"]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [designCall, editCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: "未启用插件编译服务。")
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let agent = DesktopAgentService(store: store, gateway: gateway, rustPluginGenerationService: nil)

        let (result, _) = try await sendAgentTurn(service: agent, sessionId: "s-rust-nil", message: "创建与修改插件")
        #expect(result.toolCalls.map(\.status) == [.failed, .failed])
    }

    /// 验证 edit_rust_plugin_widget 对不存在目标、越界目标网格、合法缩放与编译错误返回准确结果。
    @Test
    func editRustPluginWidgetCoversMissingTargetOutOfBoundsGridValidResizeAndError() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let boundWidget = makeBoundPluginWidget(locked: false)
        _ = try store.upsertGeneratedWidget(boundWidget, isNew: true)
        let missCall = makeAgentToolCallDict(
            callId: "c-re-miss",
            tool: .editRustPluginWidget,
            arguments: ["widgetId": LLMTestConstants.covMissingWidgetId, "prompt": "修改"]
        )
        let oobCall = makeAgentToolCallDict(
            callId: "c-re-oob",
            tool: .editRustPluginWidget,
            arguments: [
                "widgetId": boundWidget.id,
                "prompt": LLMTestConstants.editPluginPromptBackend,
                "targetGrid": ["x": 50, "y": 0, "w": 2, "h": 2],
            ]
        )
        let validResizeCall = makeAgentToolCallDict(
            callId: "c-re-ok",
            tool: .editRustPluginWidget,
            arguments: [
                "widgetId": boundWidget.id,
                "prompt": LLMTestConstants.editPluginPromptBackend,
                "targetGrid": ["x": 4, "y": 0, "w": 4, "h": 2],
            ]
        )
        let failCall = makeAgentToolCallDict(
            callId: "c-re-fail",
            tool: .editRustPluginWidget,
            arguments: ["widgetId": boundWidget.id, "prompt": "触发生成异常"]
        )
        let step1 = try encodeAgentStepJSON(
            toolCalls: [missCall, oobCall, validResizeCall, failCall],
            finishAfterTools: false
        )
        let step2 = try encodeAgentStepJSON(finalReply: "插件增量编辑测试完成。")
        let editedDraft = try makeEditedPluginDraftJSON()
        let (agent, _) = makeCoveragePluginAgent(
            store: store,
            queues: [
                .agentStep: [.success(step1), .success(step2)],
                .rustPluginCodeGen: [
                    .success(editedDraft),
                    .success(editedDraft),
                    .failure(.llmUnavailable("provider offline")),
                ],
            ]
        )

        let (result, _) = try await sendAgentTurn(service: agent, sessionId: "s-rust-edge", message: "插件边界测试")
        #expect(result.toolCalls.map(\.status) == [.failed, .completed, .completed, .failed])
        #expect(result.toolCalls[1].summary.contains("未生效"))
    }

    /// 构造挂载隔离 RustPluginGenerationService 的对话 Agent 测试实例。
    private func makeCoveragePluginAgent(
        store: DesktopStateService,
        queues: [LLMTaskKind: [Result<String, SmartDesktopError>]]
    ) -> (agent: DesktopAgentService, provider: TaskScriptedProvider) {
        let (gateway, provider) = makeIsolatedEditGateway(queues: queues)
        let toolchain = makeAvailableStage1Toolchain()
        let rustService = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: Stage1MockCompiler(toolchain: toolchain),
            host: SourceBundleMockPluginHost(
                toolchain: toolchain,
                sourceBundlesById: [LLMTestConstants.editPluginId: makeExistingPluginSourceBundle()]
            )
        )
        let agent = DesktopAgentService(store: store, gateway: gateway, rustPluginGenerationService: rustService)
        return (agent, provider)
    }
}

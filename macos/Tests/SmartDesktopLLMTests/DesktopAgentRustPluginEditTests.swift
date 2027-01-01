// 验证对话 Agent 的 edit_rust_plugin_widget 编解码、pluginId 索引注入、源码透视与锁守卫执行闭环。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 AgentStepCodec、AgentPromptBuilder、get_widget_detail 源码透视与 edit_rust_plugin_widget 工具的测试套件。
@Suite
@MainActor
struct DesktopAgentRustPluginEditTests {
    /// 验证 AgentStepCodec 解码 edit_rust_plugin_widget 的 targetGrid 与 preferredGrid 兜底字段。
    @Test
    func agentStepCodecDecodesEditRustPluginWidgetWithTargetAndPreferredGrid() throws {
        let codec = AgentStepCodec()
        let expectedRect = GridRect(
            x: LLMTestConstants.editPluginTargetGridX,
            y: LLMTestConstants.editPluginTargetGridY,
            w: LLMTestConstants.editPluginTargetGridW,
            h: LLMTestConstants.editPluginTargetGridH
        )
        let gridDict: [String: Any] = [
            "x": expectedRect.x,
            "y": expectedRect.y,
            "w": expectedRect.w,
            "h": expectedRect.h,
        ]
        for gridKey in ["targetGrid", "preferredGrid"] {
            let raw = try encodeAgentStepJSON(
                toolCalls: [
                    makeAgentToolCallDict(
                        callId: LLMTestConstants.editPluginAgentCallId,
                        tool: .editRustPluginWidget,
                        arguments: [
                            "widgetId": LLMTestConstants.editPluginWidgetId,
                            "prompt": LLMTestConstants.editPluginPromptBackend,
                            gridKey: gridDict,
                        ]
                    ),
                ]
            )
            let decoded = try codec.decodeDecision(from: raw)
            #expect(
                decoded.toolCalls.first?.arguments == .editRustPluginWidget(
                    widgetId: LLMTestConstants.editPluginWidgetId,
                    prompt: LLMTestConstants.editPluginPromptBackend,
                    targetGrid: expectedRect
                )
            )
        }
    }

    /// 验证 AgentStepCodec 对缺少 widgetId 或 prompt 的 edit_rust_plugin_widget 调用报错。
    @Test
    func agentStepCodecRejectsEditRustPluginWidgetWithMissingRequiredArgs() throws {
        let codec = AgentStepCodec()
        let invalidArgsList: [[String: Any]] = [
            ["prompt": LLMTestConstants.editPluginPromptBackend],
            ["widgetId": LLMTestConstants.editPluginWidgetId],
        ]
        for badArgs in invalidArgsList {
            let raw = try encodeAgentStepJSON(
                toolCalls: [
                    makeAgentToolCallDict(
                        callId: LLMTestConstants.editPluginAgentCallId,
                        tool: .editRustPluginWidget,
                        arguments: badArgs
                    ),
                ]
            )
            #expect(throws: SmartDesktopError.self) {
                _ = try codec.decodeDecision(from: raw)
            }
        }
    }

    /// 验证 AgentPromptBuilder 在活跃组件行输出 pluginId= 且普通组件不输出该标签。
    @Test
    func agentPromptBuilderIncludesPluginIdOnBoundActiveWidgetLine() throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let boundWidget = makeBoundPluginWidget()
        _ = try store.upsertGeneratedWidget(boundWidget, isNew: true)
        let snapshot = store.currentSnapshot()
        let builder = AgentPromptBuilder()
        let params = AssistantSendMessageParams(
            sessionId: LLMTestConstants.agentSessionPrimary,
            message: LLMTestConstants.editPluginPromptBackend
        )
        let guardEngine = LockedWidgetGuard(initialSnapshot: snapshot, previousPending: nil, params: params)

        let request = builder.buildStepRequest(
            snapshot: snapshot,
            params: params,
            history: [],
            previousPending: nil,
            lockedGuard: guardEngine,
            stepObservations: [],
            stepIndex: 0,
            attachments: []
        )
        let lines = request.userPrompt.components(separatedBy: "\n")
        let pluginLine = try #require(lines.first { $0.contains("id=\(boundWidget.id)") })
        let clockLine = try #require(lines.first { $0.contains("id=\(LLMTestConstants.agentClockWidgetId)") })
        #expect(pluginLine.contains("pluginId=\(LLMTestConstants.editPluginId)"))
        #expect(!clockLine.contains("pluginId="))
    }

    /// 验证 get_widget_detail 对插件绑定组件返回脱敏后的 pluginManifest 与 pluginRustSource。
    @Test
    func getWidgetDetailReturnsRedactedPluginManifestAndRustSource() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let boundWidget = makeBoundPluginWidget()
        _ = try store.upsertGeneratedWidget(boundWidget, isNew: true)

        let step1 = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: LLMTestConstants.editPluginDetailCallId,
                    tool: .getWidgetDetail,
                    arguments: ["widgetId": boundWidget.id]
                ),
            ],
            finishAfterTools: false
        )
        let step2 = try encodeAgentStepJSON(finalReply: "已查看插件源码。")
        let (agent, provider) = makeAgentWithPluginService(
            store: store,
            queues: [.agentStep: [.success(step1), .success(step2)]]
        )

        let turn = try await sendAgentTurn(service: agent, message: "检查温度插件源码")
        #expect(turn.result.toolCalls.first?.status == .completed)
        let stepRequests = provider.requests().filter { $0.taskKind == .agentStep }
        #expect(stepRequests.count == 2)
        let secondPrompt = stepRequests[1].userPrompt
        #expect(secondPrompt.contains("pluginManifest=id:\(LLMTestConstants.editPluginId)"))
        #expect(secondPrompt.contains("pluginRustSource="))
        #expect(secondPrompt.contains("struct ThermalSensor"))
        #expect(!secondPrompt.contains(LLMTestConstants.editPluginSecretToken))
    }

    /// 验证 edit_rust_plugin_widget 正常执行返回 mutatedSnapshot、记录检查点支持撤销，非插件卡返回失败。
    @Test
    func editRustPluginWidgetMutatesRecordsCheckpointAndFailsForNonPluginWidget() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let boundWidget = makeBoundPluginWidget()
        _ = try store.upsertGeneratedWidget(boundWidget, isNew: true)

        let step1 = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: LLMTestConstants.editPluginAgentCallId,
                    tool: .editRustPluginWidget,
                    arguments: [
                        "widgetId": boundWidget.id,
                        "prompt": LLMTestConstants.editPluginPromptBackend,
                    ]
                ),
                makeAgentToolCallDict(
                    callId: "call-edit-non-plugin",
                    tool: .editRustPluginWidget,
                    arguments: [
                        "widgetId": LLMTestConstants.agentClockWidgetId,
                        "prompt": LLMTestConstants.editPluginPromptBackend,
                    ]
                ),
            ],
            finishAfterTools: false
        )
        let step2 = try encodeAgentStepJSON(finalReply: "已增量修改温度插件并拒绝非插件卡。")
        let editedDraft = try makeEditedPluginDraftJSON()
        let (agent, _) = makeAgentWithPluginService(
            store: store,
            queues: [
                .agentStep: [.success(step1), .success(step2)],
                .rustPluginCodeGen: [.success(editedDraft)],
            ]
        )

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.editPluginPromptBackend)
        #expect(turn.result.toolCalls.map(\.status) == [.completed, .failed])
        #expect(turn.result.canUndo)
        #expect(!turn.collector.snapshots.isEmpty)
        let updated = try #require(turn.result.snapshot.widgets.first { $0.id == boundWidget.id })
        #expect(updated.title == LLMTestConstants.editPluginUpdatedWidgetTitle)
        #expect(updated.version == boundWidget.version + 1)

        let undone = try await agent.undoTurn(
            params: AssistantUndoTurnParams(
                sessionId: LLMTestConstants.agentSessionPrimary,
                turnId: turn.result.turnId
            )
        )
        let restored = try #require(undone.snapshot.widgets.first { $0.id == boundWidget.id })
        #expect(restored.title == boundWidget.title)
        #expect(restored.version == boundWidget.version)
    }

    /// 验证锁定插件卡片携带 targetGrid 时更新插件与内容、跳过移动并返回 skipped_locked 与待确认动作。
    @Test
    func editRustPluginWidgetUpdatesLockedCardContentButSkipsMoveWithPendingConfirmation() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let seededLocked = makeBoundPluginWidget(locked: false)
        _ = try store.upsertGeneratedWidget(seededLocked, isNew: true)
        _ = try store.setLocked(widgetId: seededLocked.id, locked: true)
        let lockedWidget = try #require(store.widget(id: seededLocked.id))
        #expect(lockedWidget.locked == true)

        let step1 = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: LLMTestConstants.editPluginAgentCallId,
                    tool: .editRustPluginWidget,
                    arguments: [
                        "widgetId": lockedWidget.id,
                        "prompt": LLMTestConstants.editPluginPromptBackend,
                        "targetGrid": [
                            "x": LLMTestConstants.editPluginTargetGridX,
                            "y": LLMTestConstants.editPluginTargetGridY,
                            "w": LLMTestConstants.editPluginTargetGridW,
                            "h": LLMTestConstants.editPluginTargetGridH,
                        ],
                    ]
                ),
            ],
            finishAfterTools: false
        )
        let step2 = try encodeAgentStepJSON(finalReply: "已更新插件，但卡片已锁定未调整尺寸。")
        let editedDraft = try makeEditedPluginDraftJSON()
        let (agent, _) = makeAgentWithPluginService(
            store: store,
            queues: [
                .agentStep: [.success(step1), .success(step2)],
                .rustPluginCodeGen: [.success(editedDraft)],
            ]
        )

        let turn = try await sendAgentTurn(service: agent, message: "更新插件并放大尺寸")
        #expect(turn.result.toolCalls.first?.status == .skippedLocked)
        let pending = try #require(turn.result.pendingConfirmation)
        #expect(pending.operation == .moveResize)
        #expect(pending.widgetIds == [lockedWidget.id])
        let updated = try #require(turn.result.snapshot.widgets.first { $0.id == lockedWidget.id })
        #expect(updated.title == LLMTestConstants.editPluginUpdatedWidgetTitle)
        #expect(updated.version == lockedWidget.version + 1)
        #expect(updated.grid == lockedWidget.grid)
        #expect(updated.locked == true)
    }

    /// 构造挂载模拟 RustPluginGenerationService 与预设源码包的 DesktopAgentService 测试夹具。
    private func makeAgentWithPluginService(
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
        let agent = DesktopAgentService(
            store: store,
            gateway: gateway,
            rustPluginGenerationService: rustService
        )
        return (agent, provider)
    }
}

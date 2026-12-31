// 验证第 15 号偏好记忆工具、创意提案裁剪透传、全视野 Agent 提示词注入与创建美化后运行期异常自愈闭环。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 AgentStepCodec 提案裁剪、AgentPromptBuilder 全局视野、偏好记忆工具与 P0 运行期自愈精修的测试套件。
@Suite
@MainActor
struct CreativeAgentMemoryAndSelfHealTests {
    /// 验证 AgentStepCodec 对 suggestions 执行去重、长度裁剪、三条截断与旧版缺省 JSON 向后兼容。
    @Test
    func agentStepCodecSanitizesDeduplicatesClampsSuggestionsAndRemainsBackwardCompatible() throws {
        let codec = AgentStepCodec()
        let longLabel = String(repeating: "标", count: LLMTestConstants.suggestionOverlongLabelLength)
        let longPrompt = String(repeating: "令", count: LLMTestConstants.suggestionOverlongPromptLength)
        let rawWithOverflow = try encodeAgentStepJSON(
            toolCalls: [],
            finishAfterTools: true,
            finalReply: "为你推荐下一步方案。",
            suggestions: [
                ["label": "   ", "prompt": "empty label skipped"],
                ["label": LLMTestConstants.suggestionLabelA, "prompt": LLMTestConstants.suggestionDuplicatePrompt],
                ["label": LLMTestConstants.suggestionLabelADup, "prompt": LLMTestConstants.suggestionDuplicatePrompt],
                ["label": LLMTestConstants.suggestionLabelB, "prompt": LLMTestConstants.suggestionPromptB],
                ["label": longLabel, "prompt": longPrompt],
                ["label": LLMTestConstants.suggestionLabelC, "prompt": LLMTestConstants.suggestionPromptC],
            ]
        )
        let decoded = try codec.decodeDecision(from: rawWithOverflow)
        #expect(decoded.suggestions.count == CoreConstants.assistantMaxSuggestions)
        #expect(decoded.suggestions[0].label == LLMTestConstants.suggestionLabelA)
        #expect(decoded.suggestions[0].prompt == LLMTestConstants.suggestionDuplicatePrompt)
        #expect(decoded.suggestions[1].label == LLMTestConstants.suggestionLabelB)
        #expect(decoded.suggestions[2].label.count == CoreConstants.assistantMaxSuggestionLabelLength)
        #expect(decoded.suggestions[2].prompt.count == CoreConstants.assistantMaxSuggestionPromptLength)

        let legacyJSON = try encodeAgentStepJSON(finalReply: "旧格式纯文本回复。")
        let legacyDecoded = try codec.decodeDecision(from: legacyJSON)
        #expect(legacyDecoded.suggestions.isEmpty)

        let invalidMemoryAction = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "m1",
                    tool: .saveUserPreference,
                    arguments: ["preferenceAction": "invalid_op", "preferenceKey": "k", "preferenceValue": "v"]
                ),
            ]
        )
        #expect {
            _ = try codec.decodeDecision(from: invalidMemoryAction)
        } throws: { error in
            (error as? SmartDesktopError)?.code == .llmInvalidOutput
        }
    }

    /// 验证 AgentPromptBuilder 完整注入过滤后的 chrome.recent、rustToolchain、plugins 与脱敏 userMemories。
    @Test
    func agentPromptBuilderInjectsChromeRustToolchainPluginsAndRedactedMemories() throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let baseTs = LLMTestConstants.auditTimestampMs
        let freshTs = store.currentSnapshot().signals.systemTime.now
        _ = store.updateChromeSignal([
            ChromeTabSignalItem(
                id: "c1",
                title: LLMTestConstants.promptAllowedChromeTitle,
                url: LLMTestConstants.promptAllowedChromeURL,
                domain: LLMTestConstants.promptAllowedChromeDomain,
                projectId: nil,
                lastVisitedAt: freshTs
            ),
            ChromeTabSignalItem(
                id: "c2",
                title: LLMTestConstants.promptBlockedChromeTitle,
                url: LLMTestConstants.promptBlockedChromeURL,
                domain: LLMTestConstants.promptBlockedChromeDomain,
                projectId: nil,
                lastVisitedAt: freshTs
            ),
        ])
        let toolchain = RustToolchainStatus(
            available: true,
            rustcPath: LLMTestConstants.rustPluginRustcPath,
            rustcVersion: LLMTestConstants.rustPluginRustcVersion,
            cargoPath: nil,
            cargoVersion: nil,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: baseTs
        )
        let plugin = RustPluginSummary(
            id: LLMTestConstants.rustPluginId,
            name: LLMTestConstants.rustPluginName,
            description: LLMTestConstants.rustPluginDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [LLMTestConstants.rustPluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: LLMTestConstants.rustPluginIntervalMs,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: LLMTestConstants.rustPluginHash,
            sourcePreview: nil,
            lastError: nil,
            lastSignalAt: nil,
            createdAt: baseTs,
            updatedAt: baseTs
        )
        _ = store.updatePluginState(plugins: [plugin], rustToolchain: toolchain)

        let redactor = PrivacyRedactor(homeDirectoryPath: LLMTestConstants.fakeHomeDir)
        let builder = AgentPromptBuilder(redactor: redactor)
        let snapshot = store.currentSnapshot()
        let params = AssistantSendMessageParams(sessionId: LLMTestConstants.agentSessionPrimary, message: "帮我规划工作台")
        let lockedGuard = LockedWidgetGuard(initialSnapshot: snapshot, previousPending: nil, params: params)
        let memories = [
            UserMemoryItem(
                key: LLMTestConstants.promptMemorySecretKey,
                value: LLMTestConstants.promptMemorySecretValue,
                updatedAt: baseTs
            ),
        ]
        let req = builder.buildStepRequest(
            snapshot: snapshot,
            params: params,
            history: [],
            previousPending: nil,
            lockedGuard: lockedGuard,
            stepObservations: [],
            stepIndex: 0,
            attachments: [],
            userMemories: memories
        )

        #expect(req.userPrompt.contains(LLMTestConstants.promptAllowedChromeTitle))
        #expect(!req.userPrompt.contains(LLMTestConstants.promptBlockedChromeTitle))
        #expect(req.userPrompt.contains("Rust toolchain: available=true"))
        #expect(req.userPrompt.contains(LLMTestConstants.rustPluginRustcVersion))
        #expect(req.userPrompt.contains("Installed Rust plugins:"))
        #expect(req.userPrompt.contains(LLMTestConstants.rustPluginId))
        #expect(req.userPrompt.contains("User preferences & memory (local, redacted):"))
        #expect(req.userPrompt.contains(LLMTestConstants.promptMemoryExpectedRedacted))
        #expect(!req.userPrompt.contains(LLMTestConstants.fakeHomeDir))
        #expect(!req.userPrompt.contains(LLMTestConstants.sampleOpenAIKey))
    }

    /// 验证第 15 号工具 save_user_preference 脱敏 upsert、delete、clear、不污染撤销栈且透传 suggestions。
    @Test
    func saveUserPreferenceRedactsPersistsDeletesClearsWithoutUndoAndPassesSuggestions() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let realHome = NSHomeDirectory()
        let rawPrefWithHomeAndKey = "偏爱极简深色布局，目录在 \(realHome)/Work，密钥 \(LLMTestConstants.sampleGeminiKey)"
        let upsertStep = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "m1",
                    tool: .saveUserPreference,
                    arguments: [
                        "preferenceAction": "upsert",
                        "preferenceKey": LLMTestConstants.memoryToolPrefKey,
                        "preferenceValue": rawPrefWithHomeAndKey,
                    ]
                ),
                makeAgentToolCallDict(
                    callId: "m2",
                    tool: .saveUserPreference,
                    arguments: [
                        "preferenceAction": "upsert",
                        "preferenceKey": LLMTestConstants.memoryToolSecondKey,
                        "preferenceValue": LLMTestConstants.memoryToolSecondValue,
                    ]
                ),
            ],
            finishAfterTools: true,
            finalReply: "已记住你的长期偏好。",
            suggestions: [
                ["label": LLMTestConstants.suggestionLabelA, "prompt": LLMTestConstants.suggestionDuplicatePrompt],
                ["label": LLMTestConstants.suggestionLabelB, "prompt": LLMTestConstants.suggestionPromptB],
            ]
        )
        let deleteStep = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "m3",
                    tool: .saveUserPreference,
                    arguments: [
                        "preferenceAction": "delete",
                        "preferenceKey": LLMTestConstants.memoryToolSecondKey,
                    ]
                ),
            ],
            finishAfterTools: true,
            finalReply: "已删除番茄钟时长偏好。"
        )
        let clearStep = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "m4",
                    tool: .saveUserPreference,
                    arguments: ["preferenceAction": "clear"]
                ),
            ],
            finishAfterTools: true,
            finalReply: "已清空全部本地偏好记忆。"
        )

        let (gateway, provider) = makeAgentGateway(
            stepOutputs: [.success(upsertStep), .success(deleteStep), .success(clearStep)]
        )
        let sessionStore = AgentSessionStore()
        let agent = DesktopAgentService(
            store: store,
            gateway: gateway,
            sessionStore: sessionStore
        )

        let turn1 = try await sendAgentTurn(service: agent, message: "记住我偏爱极简深色布局")
        #expect(turn1.result.toolCalls.map(\.tool) == [.saveUserPreference, .saveUserPreference])
        #expect(turn1.result.toolCalls.allSatisfy { $0.status == .completed })
        #expect(turn1.result.canUndo == false)
        #expect(await sessionStore.checkpointCount(for: LLMTestConstants.agentSessionPrimary) == 0)
        #expect(turn1.result.suggestions?.count == 2)
        #expect(turn1.result.suggestions?.first?.label == LLMTestConstants.suggestionLabelA)

        let savedStyle = try #require(
            store.currentUserMemories().first { $0.key == LLMTestConstants.memoryToolPrefKey }
        )
        #expect(!savedStyle.value.contains(realHome))
        #expect(savedStyle.value.contains("~/Work"))
        #expect(!savedStyle.value.contains(LLMTestConstants.sampleGeminiKey))
        #expect(savedStyle.value.contains(LLMConstants.redactedAPIKeyToken))
        #expect(store.currentUserMemories().count == 2)

        let turn2 = try await sendAgentTurn(service: agent, message: "忘掉番茄钟偏好")
        #expect(turn2.result.canUndo == false)
        #expect(turn2.result.suggestions == nil)
        #expect(provider.requests()[1].userPrompt.contains(LLMTestConstants.memoryToolPrefKey))
        #expect(store.currentUserMemories().map(\.key) == [LLMTestConstants.memoryToolPrefKey])

        let turn3 = try await sendAgentTurn(service: agent, message: "清空我的所有偏好记忆")
        #expect(turn3.result.canUndo == false)
        #expect(store.currentUserMemories().isEmpty)
    }

    /// 验证 design_widget 与 beautify_or_edit_widget 检出 sandbox_runtime_error P0 缺陷后自动精修一轮并回写视觉分。
    @Test
    func designAndBeautifyToolsSelfHealOnSandboxRuntimeErrorAndWriteBackVisualScore() async throws {
        try await assertDesignWidgetSelfHealsSandboxRuntimeError()
        try await assertBeautifyWidgetSelfHealsSandboxRuntimeError()
    }

    /// 验证 design_widget 创建后检出 sandbox_runtime_error 自动带错精修 1 轮并落盘修复版。
    private func assertDesignWidgetSelfHealsSandboxRuntimeError() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let png = Data(LLMTestConstants.samplePNGBytes)
        let verifier = ScriptedVisualVerifier { snapshot, callIndex in
            guard callIndex == 0, let newestId = snapshot.widgets.last?.id else {
                return VisualCaptureResult(pngData: png, domIssues: [], captureLatencyMs: 12)
            }
            let runtimeErr = DOMVisualIssue(
                widgetId: newestId,
                kind: .sandboxRuntimeError,
                detail: LLMTestConstants.selfHealRuntimeErrorDetail
            )
            return VisualCaptureResult(pngData: png, domIssues: [runtimeErr], captureLatencyMs: 12)
        }
        let step1 = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "d1",
                    tool: .designWidget,
                    arguments: ["prompt": LLMTestConstants.inferCustomDashboardPrompt]
                ),
            ],
            finishAfterTools: true,
            finalReply: "已为你创建冲刺监视器。"
        )
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .agentStep: [.success(step1)],
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.selfHealBrokenDraftJSON),
                    .success(LLMTestConstants.selfHealFixedDraftJSON),
                ],
                .visualReview: [
                    .success(LLMTestConstants.visionLowJSON),
                    .success(LLMTestConstants.visionHighJSON),
                ],
            ]
        )
        let agent = DesktopAgentService(
            store: store,
            gateway: makeCLIOnlyGateway(provider: provider),
            visualVerifier: verifier
        )

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.inferCustomDashboardPrompt)
        #expect(verifier.callCount() == 2)
        let genRequests = provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }
        #expect(genRequests.count == 2)
        #expect(genRequests[1].userPrompt.contains(LLMTestConstants.selfHealRuntimeErrorDetail))
        #expect(turn.result.visualScore != nil)
        let createdId = try #require(turn.result.toolCalls.first?.affectedWidgetIds.first)
        let created = try #require(store.widget(id: createdId))
        #expect(created.title == LLMTestConstants.selfHealFixedWidgetTitle)
    }

    /// 验证 beautify_or_edit_widget 改造后检出 sandbox_runtime_error 自动带错精修 1 轮并回写视觉分。
    private func assertBeautifyWidgetSelfHealsSandboxRuntimeError() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let png = Data(LLMTestConstants.samplePNGBytes)
        let verifier = ScriptedVisualVerifier { _, callIndex in
            guard callIndex == 0 else {
                return VisualCaptureResult(pngData: png, domIssues: [], captureLatencyMs: 12)
            }
            let runtimeErr = DOMVisualIssue(
                widgetId: LLMTestConstants.agentClockWidgetId,
                kind: .sandboxRuntimeError,
                detail: LLMTestConstants.selfHealRuntimeErrorDetail
            )
            return VisualCaptureResult(pngData: png, domIssues: [runtimeErr], captureLatencyMs: 12)
        }
        let step1 = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "b1",
                    tool: .beautifyOrEditWidget,
                    arguments: [
                        "widgetId": LLMTestConstants.agentClockWidgetId,
                        "prompt": LLMTestConstants.agentBeautifyPrompt,
                    ]
                ),
            ],
            finishAfterTools: true,
            finalReply: "已升级并修复时钟组件。"
        )
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .agentStep: [.success(step1)],
                .widgetSandboxCodeGen: [
                    .success(LLMTestConstants.selfHealBrokenDraftJSON),
                    .success(LLMTestConstants.selfHealFixedDraftJSON),
                ],
                .visualReview: [
                    .success(LLMTestConstants.visionLowJSON),
                    .success(LLMTestConstants.visionHighJSON),
                ],
            ]
        )
        let agent = DesktopAgentService(
            store: store,
            gateway: makeCLIOnlyGateway(provider: provider),
            visualVerifier: verifier
        )

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.agentBeautifyPrompt)
        #expect(verifier.callCount() == 2)
        let genRequests = provider.requests().filter { $0.taskKind == .widgetSandboxCodeGen }
        #expect(genRequests.count == 2)
        #expect(genRequests[1].userPrompt.contains(LLMTestConstants.selfHealRuntimeErrorDetail))
        #expect(turn.result.visualScore != nil)
        let edited = try #require(store.widget(id: LLMTestConstants.agentClockWidgetId))
        #expect(edited.title == LLMTestConstants.selfHealFixedWidgetTitle)
    }

    /// 构造单通道脚本化 CLI 测试网关。
    private func makeCLIOnlyGateway(provider: TaskScriptedProvider) -> LLMGateway {
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        return LLMGateway(
            preferences: AIProviderPreferences(routeMode: .cliOnly, primaryCLI: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
    }
}

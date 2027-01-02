// 验证 Rust 插件草稿全量多违例收集反馈与 DesktopAgentService 单步解码自愈闭环。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 RustPluginGenerationDraft 多违例收集、审计重试反馈以及 Agent 单步解码自愈的测试套件。
@Suite
@MainActor
struct ValidationSelfHealFeedbackTests {
    /// 验证单份草稿同时违反多项契约时一次性返回全部字段级违例明细。
    @Test
    func draftValidateCollectsAllFieldViolationsInSinglePass() throws {
        let invalidJSON = try makeMultiViolationDraftJSON(
            intervalMs: LLMTestConstants.selfHealIntervalTooLow,
            includeEmptySources: true
        )
        do {
            _ = try RustPluginGenerationDraft.decodeAndValidate(from: invalidJSON)
            Issue.record("Expected decodeAndValidate to throw llmInvalidOutput")
        } catch let SmartDesktopError.llmInvalidOutput(message) {
            assertAllExpectedDraftViolations(in: message)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    /// 验证 RustPluginGenerationService 审计重试将全量多违例反馈喂给模型并在自主修正后编译通过。
    @Test
    func rustPluginGenerationAuditLoopFeedsMultiViolationFeedbackAndRecovers() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let invalidJSON = try makeMultiViolationDraftJSON(
            intervalMs: LLMTestConstants.selfHealIntervalTooHigh,
            includeEmptySources: false
        )
        let repairedJSON = try makeStage1FullContractDraftJSON(rustSource: LLMTestConstants.stage1ContractRustSource)
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.rustPluginCodeGen: [.success(invalidJSON), .success(repairedJSON)]]
        )
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
        let toolchain = makeAvailableStage1Toolchain()
        let compiler = Stage1MockCompiler(toolchain: toolchain)
        let host = Stage1TrackingPluginHost(toolchain: toolchain)
        let service = RustPluginGenerationService(store: store, gateway: gateway, compiler: compiler, host: host)

        let result = try await service.generateAndInstall(prompt: LLMTestConstants.selfHealPromptGeneratePlugin)
        #expect(result.plugin.id == LLMTestConstants.stage1ContractPluginId)
        #expect(compiler.requests().count == 1)
        let genRequests = provider.requests().filter { $0.taskKind == .rustPluginCodeGen }
        #expect(genRequests.count == 2)
        assertMultiViolationFeedbackInjected(into: genRequests[1].userPrompt)
    }

    /// 验证 Agent 第 1 步返回非法 JSON 触发自愈重试、向第 2 步注入校验错误反馈并推送中文进度后收敛。
    @Test
    func agentStepDecodeSelfHealRecoversFromMalformedJSON() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let validReplyStep = try encodeAgentStepJSON(finalReply: LLMTestConstants.selfHealRecoveredReply)
        let (gateway, provider) = makeAgentGateway(
            stepOutputs: [.success(LLMTestConstants.selfHealMalformedStepJSON), .success(validReplyStep)]
        )
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.selfHealUserMessage)
        #expect(turn.result.reply == LLMTestConstants.selfHealRecoveredReply)
        let stepRequests = provider.requests().filter { $0.taskKind == .agentStep }
        #expect(stepRequests.count == 2)
        #expect(stepRequests[1].userPrompt.contains(LLMTestConstants.selfHealStepValidationMarker))
        #expect(stepRequests[1].userPrompt.contains(LLMTestConstants.selfHealInvalidJSONReasonPrefix))
        let expectedRetryMessage = expectedDecodeRetryMessage(attempt: 1)
        #expect(
            turn.collector.progressEvents.contains {
                $0.phase == .thinking && $0.message == expectedRetryMessage
            }
        )
    }

    /// 验证 Agent 第 1 步返回缺失参数工具调用时将原字段错误原因注入第 2 步观测区并成功收敛。
    @Test
    func agentStepDecodeSelfHealRecoversFromMissingToolArgument() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let missingLockedStep = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "c1",
                    tool: .setWidgetLock,
                    arguments: ["widgetIds": [M1SeedConstants.quickNoteId]]
                ),
            ]
        )
        let validReplyStep = try encodeAgentStepJSON(finalReply: LLMTestConstants.selfHealRecoveredReply)
        let (gateway, provider) = makeAgentGateway(
            stepOutputs: [.success(missingLockedStep), .success(validReplyStep)]
        )
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.selfHealUserMessage)
        #expect(turn.result.reply == LLMTestConstants.selfHealRecoveredReply)
        let stepRequests = provider.requests().filter { $0.taskKind == .agentStep }
        #expect(stepRequests.count == 2)
        #expect(stepRequests[1].userPrompt.contains(LLMTestConstants.selfHealStepValidationMarker))
        #expect(stepRequests[1].userPrompt.contains(LLMTestConstants.selfHealMissingLockedFieldReason))
        let expectedRetryMessage = expectedDecodeRetryMessage(attempt: 1)
        #expect(
            turn.collector.progressEvents.contains {
                $0.phase == .thinking && $0.message == expectedRetryMessage
            }
        )
    }

    /// 验证连续 2 次解码失败后第 3 次成功命中自愈上限并将失败计数清零，后续再次连败 2 次仍可自愈收敛。
    @Test
    func agentStepDecodeSucceedsOnThirdAttemptAndResetsFailureCounter() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let missingArgStep = try makeMissingLockedArgStepJSON()
        let intermediateToolStep = try encodeAgentStepJSON(
            toolCalls: [makeAgentToolCallDict(callId: "c1", tool: .listWidgets, arguments: ["includeArchived": false])],
            finishAfterTools: false
        )
        let finalStep = try encodeAgentStepJSON(finalReply: LLMTestConstants.selfHealMultiCycleReply)
        let (gateway, provider) = makeAgentGateway(
            stepOutputs: [
                .success(LLMTestConstants.selfHealMalformedStepJSON),
                .success(missingArgStep),
                .success(intermediateToolStep),
                .success(LLMTestConstants.selfHealMalformedStepJSON),
                .success(missingArgStep),
                .success(finalStep),
            ]
        )
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.selfHealUserMessage)
        #expect(turn.result.reply == LLMTestConstants.selfHealMultiCycleReply)
        let stepRequests = provider.requests().filter { $0.taskKind == .agentStep }
        #expect(stepRequests.count == LLMTestConstants.selfHealExpectedTotalCallsOnReset)
        let retry1Count = turn.collector.progressEvents.filter {
            $0.phase == .thinking && $0.message == expectedDecodeRetryMessage(attempt: 1)
        }.count
        let retry2Count = turn.collector.progressEvents.filter {
            $0.phase == .thinking && $0.message == expectedDecodeRetryMessage(attempt: 2)
        }.count
        #expect(retry1Count == LLMTestConstants.selfHealExpectedRetryCountPerCycle)
        #expect(retry2Count == LLMTestConstants.selfHealExpectedRetryCountPerCycle)
    }

    /// 验证连续 3 次非法输出超过自愈重试上限后抛出包含具体字段级原因的 llmInvalidOutput 错误。
    @Test
    func agentStepDecodeExceedingRetryBudgetThrowsFieldLevelInvalidOutput() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let missingArgStep = try makeMissingLockedArgStepJSON()
        let (gateway, provider) = makeAgentGateway(
            stepOutputs: [
                .success(LLMTestConstants.selfHealMalformedStepJSON),
                .success(LLMTestConstants.selfHealMalformedStepJSON),
                .success(missingArgStep),
            ]
        )
        let agent = DesktopAgentService(store: store, gateway: gateway)
        let collector = AgentEventCollector()
        let params = AssistantSendMessageParams(
            sessionId: LLMTestConstants.agentSessionPrimary,
            message: LLMTestConstants.selfHealUserMessage
        )

        do {
            _ = try await agent.handleMessage(
                requestId: LLMTestConstants.agentRequestId,
                params: params,
                onProgress: { payload in collector.recordProgress(payload) },
                onSnapshotChanged: { snapshot in collector.recordSnapshot(snapshot) }
            )
            Issue.record("Expected handleMessage to throw llmInvalidOutput after exhausting retries")
        } catch let SmartDesktopError.llmInvalidOutput(reason) {
            #expect(reason.contains(LLMTestConstants.selfHealMissingLockedFieldReason))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(provider.requests().filter { $0.taskKind == .agentStep }.count == LLMTestConstants.selfHealExpectedTotalCallsOnExhaust)
        #expect(collector.progressEvents.contains { $0.message == expectedDecodeRetryMessage(attempt: 1) })
        #expect(collector.progressEvents.contains { $0.message == expectedDecodeRetryMessage(attempt: 2) })
        #expect(collector.progressEvents.contains { $0.phase == .error && $0.errorCode == .llmInvalidOutput })
    }

    /// 验证首步解码失败进入重试后下次网关抛出非 llmInvalidOutput 错误时直接向上透传不继续自愈。
    @Test
    func agentStepDecodePassesThroughNonInvalidOutputErrorAfterFirstFailure() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let (gateway, provider) = makeAgentGateway(
            stepOutputs: [
                .success(LLMTestConstants.selfHealMalformedStepJSON),
                .failure(.llmUnavailable(LLMTestConstants.selfHealUpstreamUnavailableReason)),
            ]
        )
        let agent = DesktopAgentService(store: store, gateway: gateway)
        let collector = AgentEventCollector()
        let params = AssistantSendMessageParams(
            sessionId: LLMTestConstants.agentSessionPrimary,
            message: LLMTestConstants.selfHealUserMessage
        )

        do {
            _ = try await agent.handleMessage(
                requestId: LLMTestConstants.agentRequestId,
                params: params,
                onProgress: { payload in collector.recordProgress(payload) },
                onSnapshotChanged: { snapshot in collector.recordSnapshot(snapshot) }
            )
            Issue.record("Expected handleMessage to pass through llmUnavailable")
        } catch let SmartDesktopError.llmUnavailable(reason) {
            #expect(reason.contains(LLMTestConstants.selfHealUpstreamUnavailableReason))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(provider.requests().filter { $0.taskKind == .agentStep }.count == LLMTestConstants.selfHealExpectedTotalCallsOnPassthrough)
        #expect(collector.progressEvents.contains { $0.message == expectedDecodeRetryMessage(attempt: 1) })
        #expect(!collector.progressEvents.contains { $0.message == expectedDecodeRetryMessage(attempt: 2) })
        #expect(collector.progressEvents.contains { $0.phase == .error && $0.errorCode == .llmUnavailable })
    }

    /// 构造同时违反标识、文本长度、主题、间隔、权限路径与指令契约的多违例草稿 JSON 字符串。
    private func makeMultiViolationDraftJSON(intervalMs: Int, includeEmptySources: Bool) throws -> String {
        var paths = [
            "",
            String(repeating: LLMTestConstants.selfHealFillCharP, count: LLMTestConstants.selfHealOverlongPathLength),
            LLMTestConstants.selfHealDuplicatePath,
            LLMTestConstants.selfHealDuplicatePath,
        ]
        for idx in 0 ..< LLMTestConstants.selfHealExtraPathCount {
            paths.append("\(LLMTestConstants.selfHealPathPrefix)\(idx)")
        }
        let draft = RustPluginGenerationDraft(
            pluginId: LLMTestConstants.selfHealInvalidPluginId,
            name: String(repeating: LLMTestConstants.selfHealFillCharN, count: LLMTestConstants.selfHealOverlongNameLength),
            description: String(repeating: LLMTestConstants.selfHealFillCharD, count: LLMTestConstants.selfHealOverlongDescriptionLength),
            topics: [LLMTestConstants.selfHealForeignTopic, LLMTestConstants.selfHealForeignTopic],
            permissions: PluginPermissions(readSystemMetrics: true, readFilesystemPaths: paths),
            intervalMs: intervalMs,
            rustSource: includeEmptySources ? "   " : LLMTestConstants.stage1ContractRustSource,
            widgetTitle: includeEmptySources ? "" : LLMTestConstants.rustPluginWidgetTitle,
            sizeHint: .medium,
            html: includeEmptySources ? "  " : LLMTestConstants.stage1ContractHTML,
            commandContract: makeMultiViolationCommandContracts()
        )
        let data = try JSONEncoder().encode(draft)
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// 构造含非法命令名、重复命令名、空或超长标签与超长说明的违例指令契约列表。
    private func makeMultiViolationCommandContracts() -> [RustPluginCommandContract] {
        [
            RustPluginCommandContract(
                name: LLMTestConstants.selfHealInvalidCommandName,
                label: "",
                mutating: false,
                description: String(
                    repeating: LLMTestConstants.selfHealFillCharD,
                    count: LLMTestConstants.selfHealOverlongCommandDescLength
                )
            ),
            RustPluginCommandContract(
                name: LLMTestConstants.selfHealValidCommandName,
                label: LLMTestConstants.stage1ContractCommandLabel,
                mutating: false
            ),
            RustPluginCommandContract(
                name: LLMTestConstants.selfHealValidCommandName,
                label: String(
                    repeating: LLMTestConstants.selfHealFillCharL,
                    count: LLMTestConstants.selfHealOverlongCommandLabelLength
                ),
                mutating: true
            ),
        ]
    }

    /// 构造缺失必填布尔参数 locked 的 set_widget_lock 单步决策 JSON 字符串。
    private func makeMissingLockedArgStepJSON() throws -> String {
        try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: "c-bad",
                    tool: .setWidgetLock,
                    arguments: ["widgetIds": [M1SeedConstants.quickNoteId]]
                ),
            ]
        )
    }

    /// 格式化指定重试序号对应的中文单步自愈重试进度文案。
    private func expectedDecodeRetryMessage(attempt: Int) -> String {
        String(
            format: LLMConstants.agentProgressStepDecodeRetryFormat,
            attempt,
            LLMConstants.agentMaxStepDecodeRetries
        )
    }

    /// 断言单次校验抛出的错误明细一次性包含全部违例字段路径与诊断片段。
    private func assertAllExpectedDraftViolations(in message: String) {
        let expectedFragments = [
            LLMConstants.rustPluginDraftValidationErrorPrefix,
            "pluginId:",
            "name:",
            "description: length \(LLMTestConstants.selfHealOverlongDescriptionLength)",
            "widgetTitle:",
            "topics[0]:",
            "topics[1]: duplicate topic",
            "intervalMs:",
            "permissions.readFilesystemPaths: count",
            "permissions.readFilesystemPaths[0]: must not be empty",
            "permissions.readFilesystemPaths[1]: length \(LLMTestConstants.selfHealOverlongPathLength)",
            "permissions.readFilesystemPaths[3]: duplicate path",
            "commandContract[0].name: invalid command name",
            "commandContract[0].label: must not be empty",
            "commandContract[0].description: length \(LLMTestConstants.selfHealOverlongCommandDescLength)",
            "commandContract[2].name: duplicate command name",
            "commandContract[2].label: length \(LLMTestConstants.selfHealOverlongCommandLabelLength)",
            "rustSource: must not be empty",
            "html: must not be empty",
        ]
        for fragment in expectedFragments {
            #expect(message.contains(fragment))
        }
    }

    /// 断言审计重试发送给模型的 userPrompt 包含完整的多字段违例校验反馈明细。
    private func assertMultiViolationFeedbackInjected(into prompt: String) {
        let expectedFragments = [
            LLMConstants.rustPluginDraftValidationErrorPrefix,
            "pluginId:",
            "description: length \(LLMTestConstants.selfHealOverlongDescriptionLength)",
            "topics[1]: duplicate topic",
            "intervalMs: value \(LLMTestConstants.selfHealIntervalTooHigh)",
            "permissions.readFilesystemPaths: count",
            "commandContract[0].name: invalid command name",
            "commandContract[2].name: duplicate command name",
        ]
        for fragment in expectedFragments {
            #expect(prompt.contains(fragment))
        }
    }
}

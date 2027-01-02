// 回归验证 DF-05 详情 3900 字符保留、Anthropic 动态 max_tokens 与简报散文前缀解析。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 返回固定毫秒时间戳以保证简报新鲜度过滤确定性的测试时钟。
private struct Phase2BriefFixedClock: ClockProtocol {
    let timestampMs: Int64

    /// 返回固定时间戳对应的 Date 值。
    func now() -> Date {
        Date(timeIntervalSince1970: Double(timestampMs) / CoreConstants.millisecondsPerSecond)
    }

    /// 返回预设的固定毫秒时间戳。
    func nowTimestampMs() -> Int64 {
        timestampMs
    }
}

/// 覆盖 DF-05 沙箱详情长度上限、Anthropic 令牌上限与简报 JSON 容错提取的回归测试套件。
@Suite
struct Phase2LLMTruncationAndBriefTests {
    /// 验证 get_widget_detail 完整保留 3900 字符非插件沙箱 HTML，不再在 3500 字符处过早截断。
    @Test
    @MainActor
    func getWidgetDetailPreserves3900CharNonPluginSandboxHTMLWithout3500Truncation() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let fillerCount = LLMTestConstants.phase2DetailTargetLength
            - LLMTestConstants.phase2DetailHTMLPrefix.count
            - LLMTestConstants.phase2DetailHTMLSuffix.count
        let html = LLMTestConstants.phase2DetailHTMLPrefix
            + String(repeating: "x", count: fillerCount)
            + LLMTestConstants.phase2DetailHTMLSuffix
        #expect(html.count == LLMTestConstants.phase2DetailTargetLength)

        let widget = WidgetInstance(
            id: LLMTestConstants.phase2DetailWidgetId,
            title: LLMTestConstants.phase2DetailWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 4, y: 0, w: 4, h: 2),
            priorityScore: 0.8,
            userPrompt: LLMTestConstants.phase2CancelPrompt,
            pluginId: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            version: LLMTestConstants.initialWidgetVersion,
            createdAt: LLMTestConstants.auditTimestampMs,
            updatedAt: LLMTestConstants.auditTimestampMs,
            lastInteractedAt: LLMTestConstants.auditTimestampMs,
            payload: .sandbox(
                SandboxMetadata(
                    bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
                    html: html,
                    cspProfile: CoreConstants.sandboxStrictCSPProfile,
                    auditedAt: LLMTestConstants.auditTimestampMs,
                    contentHash: SandboxCodeAuditor.sha256Hex(of: html)
                )
            )
        )
        _ = try store.upsertGeneratedWidget(widget, isNew: true)

        let (gateway, _) = makeAgentGateway(stepOutputs: [])
        let executor = AgentToolExecutor(store: store, gateway: gateway, sessionStore: AgentSessionStore())
        let guardChecker = LockedWidgetGuard(
            initialSnapshot: store.currentSnapshot(),
            previousPending: nil,
            params: AssistantSendMessageParams(
                sessionId: LLMTestConstants.phase2CheckpointSessionOk,
                message: LLMTestConstants.phase2DetailWidgetTitle
            )
        )
        var context = AgentTurnExecutionContext(
            sessionId: LLMTestConstants.phase2CheckpointSessionOk,
            turnId: LLMTestConstants.phase2CheckpointTurnOk,
            userMessage: LLMTestConstants.phase2DetailWidgetTitle,
            lockedGuard: guardChecker
        )
        let call = AgentPlannedToolCall(
            callId: LLMTestConstants.phase2DetailCallId,
            tool: .getWidgetDetail,
            arguments: .getWidgetDetail(widgetId: LLMTestConstants.phase2DetailWidgetId)
        )
        let output = await executor.execute(call: call, context: &context)
        #expect(output.summary.status == .completed)
        #expect(output.observationForModel.contains(LLMTestConstants.phase2DetailHTMLSuffix))
        #expect(output.observationForModel.contains("sandboxHtml=\(html)"))
    }

    /// 验证 Anthropic 兼容协议对代码生成任务发送 16384 max_tokens、对轻量任务发送 4096 max_tokens。
    @Test
    func anthropicMaxTokensMatchesCodeGenAndLightweightTasks() async throws {
        let codeGenTasks: [LLMTaskKind] = [.widgetSandboxCodeGen, .rustPluginCodeGen]
        let lightTasks: [LLMTaskKind] = [
            .contextSummarize, .layoutPlan, .widgetSchemaGen, .visualReview, .agentStep, .wallpaperImageGen,
        ]
        for taskKind in codeGenTasks {
            #expect(LLMConstants.anthropicMaxTokens(for: taskKind) == LLMTestConstants.phase2AnthropicExpectedCodeGenTokens)
        }
        for taskKind in lightTasks {
            #expect(LLMConstants.anthropicMaxTokens(for: taskKind) == LLMTestConstants.phase2AnthropicExpectedLightTokens)
        }

        let transport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMConstants.httpSuccessMinStatus,
                data: Data(LLMTestConstants.phase2AnthropicResponseJSON.utf8)
            )
        }
        let provider = LocalLLMProvider(
            protocolKind: .anthropicCompatible,
            baseURL: LLMTestConstants.phase2AnthropicBaseURL,
            modelName: LLMTestConstants.phase2AnthropicModel,
            transport: transport
        )
        _ = try await provider.complete(
            LLMRequest(
                taskKind: .widgetSandboxCodeGen,
                systemPrompt: LLMTestConstants.sampleSystemPrompt,
                userPrompt: LLMTestConstants.sampleUserPrompt
            )
        )
        _ = try await provider.complete(
            LLMRequest(
                taskKind: .contextSummarize,
                systemPrompt: LLMTestConstants.sampleSystemPrompt,
                userPrompt: LLMTestConstants.sampleUserPrompt
            )
        )
        let captured = transport.requests()
        try #require(captured.count == 2)
        let codeGenBody = try parseJSONObject(from: captured[0].httpBody)
        let lightBody = try parseJSONObject(from: captured[1].httpBody)
        #expect(codeGenBody["max_tokens"] as? Int == LLMTestConstants.phase2AnthropicExpectedCodeGenTokens)
        #expect(lightBody["max_tokens"] as? Int == LLMTestConstants.phase2AnthropicExpectedLightTokens)
    }

    /// 验证 ContextBriefService 可容忍自然语言散文前后缀并正确提取结构化上下文简报 JSON。
    @Test
    func contextBriefServiceParsesJSONWithProsePreamble() async {
        let clock = Phase2BriefFixedClock(timestampMs: LLMTestConstants.phase2BriefClockMs)
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.contextSummarize: [.success(LLMTestConstants.phase2BriefProseResponse)]]
        )
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
        let service = ContextBriefService(gateway: gateway, clock: clock)
        let freshTs = LLMTestConstants.phase2BriefClockMs - LLMTestConstants.phase2BriefProjectFreshOffsetMs
        let project = ProjectSignalItem(
            id: LLMTestConstants.phase2BriefProjectId,
            name: LLMTestConstants.phase2BriefProjectName,
            rootPath: LLMTestConstants.phase2BriefProjectPath,
            gitBranch: "main",
            dirtyCount: 1,
            aheadCount: 0,
            lastCommitMsg: "phase2",
            lastCommitAt: freshTs,
            lastActiveAt: freshTs,
            heatScore: 0.9,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
        let brief = await service.generateBrief(projects: [project], ports: [], inbox: [])
        #expect(brief.sourceMode == .cloudLLM)
        #expect(brief.summary == LLMTestConstants.phase2BriefExpectedSummary)
        #expect(brief.workstreams.count == 1)
        #expect(brief.workstreams.first?.projectId == LLMTestConstants.phase2BriefProjectId)
    }

    /// 将 HTTP 请求体字节解码为顶层字典以便断言请求 JSON 字段。
    private func parseJSONObject(from body: Data?) throws -> [String: Any] {
        let data = try #require(body)
        let object = try JSONSerialization.jsonObject(with: data)
        return try #require(object as? [String: Any])
    }
}

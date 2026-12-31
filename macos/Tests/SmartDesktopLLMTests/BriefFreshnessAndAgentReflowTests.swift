// 验证简报新鲜度过滤、对话助手上下文注入、局部重排工具与微调提示词网格尺寸。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 按固定响应返回并捕获提示词列表的轻量简报测试桩。
private final class FreshnessBriefMockProvider: LLMProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let lock = NSLock()
    private let responseText: String
    private var capturedPrompts: [String] = []

    /// 使用通道标识与固定返回文本初始化测试桩。
    init(id: String, responseText: String) {
        self.id = id
        displayName = id
        self.responseText = responseText
    }

    /// 记录外发用户提示词并返回预置响应内容。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        lock.withLock { capturedPrompts.append(request.userPrompt) }
        return LLMResponse(
            providerId: id,
            modelName: "\(id)-model",
            content: responseText,
            latencyMs: LLMTestConstants.briefExpectedLatencyMs
        )
    }

    /// 返回固定健康状态供网关构造使用。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }

    /// 返回捕获到的全部外发用户提示词。
    func prompts() -> [String] {
        lock.withLock { capturedPrompts }
    }
}

/// 覆盖简报防过期、工作区上下文注入、三大设计移动工具局部重排与微调提示词网格维度的测试套件。
@Suite
struct BriefFreshnessAndAgentReflowTests {
    /// 验证全沉睡项目与过期收件直接回退清爽空闲简报且不浪费任何大模型调用。
    @Test
    func contextBriefSkipsLLMCallWhenAllSignalsDormant() async {
        let nowMs = Int64(LLMTestConstants.briefFreshClockSeconds * 1000.0)
        let clock = IncrementingTestClock(
            startSeconds: LLMTestConstants.briefFreshClockSeconds,
            stepSeconds: LLMTestConstants.briefClockStepZeroSeconds
        )
        let dormantProject = makeProject(
            id: LLMTestConstants.briefStaleProjectId,
            name: LLMTestConstants.briefStaleProjectName,
            root: LLMTestConstants.briefStaleProjectRoot,
            lastActiveAt: nowMs - LLMTestConstants.briefStaleProjectAgeMs,
            activePorts: [],
            hasITerm: false
        )
        let staleInbox = makeInbox(
            id: LLMTestConstants.briefStaleInboxId,
            name: LLMTestConstants.briefStaleInboxName,
            path: LLMTestConstants.briefStaleInboxPath,
            addedAt: nowMs - LLMTestConstants.briefStaleInboxAgeMs
        )
        let provider = FreshnessBriefMockProvider(id: LLMConstants.providerIdLocal, responseText: LLMTestConstants.briefValidJSON)
        let service = ContextBriefService(gateway: makeLocalGateway(provider: provider), clock: clock)

        let idleBrief = await service.generateBrief(
            projects: [dormantProject],
            ports: [],
            inbox: [staleInbox]
        )
        #expect(idleBrief.sourceMode == .rule)
        #expect(idleBrief.summary == CoreConstants.idleBriefSummary)
        #expect(provider.prompts().isEmpty)
    }

    /// 验证外发简报提示词过滤沉睡项并注入当前日期时间、工作态与中文相对时间年龄。
    @Test
    func contextBriefPromptIncludesDateTimeWorkModeAndRelativeAge() async throws {
        let nowMs = Int64(LLMTestConstants.briefFreshClockSeconds * 1000.0)
        let clock = IncrementingTestClock(
            startSeconds: LLMTestConstants.briefFreshClockSeconds,
            stepSeconds: LLMTestConstants.briefClockStepZeroSeconds
        )
        let dormantProject = makeProject(
            id: LLMTestConstants.briefStaleProjectId,
            name: LLMTestConstants.briefStaleProjectName,
            root: LLMTestConstants.briefStaleProjectRoot,
            lastActiveAt: nowMs - LLMTestConstants.briefStaleProjectAgeMs,
            activePorts: [],
            hasITerm: false
        )
        let freshProject = makeProject(
            id: LLMTestConstants.briefProjectId,
            name: LLMTestConstants.briefProjectName,
            root: LLMTestConstants.briefProjectRoot,
            lastActiveAt: nowMs - LLMTestConstants.briefFreshProjectAgeMs,
            activePorts: [5173],
            hasITerm: true
        )
        let staleInbox = makeInbox(
            id: LLMTestConstants.briefStaleInboxId,
            name: LLMTestConstants.briefStaleInboxName,
            path: LLMTestConstants.briefStaleInboxPath,
            addedAt: nowMs - LLMTestConstants.briefStaleInboxAgeMs
        )
        let freshInbox = makeInbox(
            id: "inbox-fresh-1",
            name: "release-notes.pdf",
            path: LLMTestConstants.briefInboxFilePath,
            addedAt: nowMs - LLMTestConstants.briefFreshInboxAgeMs
        )
        let provider = FreshnessBriefMockProvider(id: LLMConstants.providerIdLocal, responseText: LLMTestConstants.briefValidJSON)
        let service = ContextBriefService(gateway: makeLocalGateway(provider: provider), clock: clock)
        let utcTime = SystemTimeData(now: nowMs, timezone: LLMTestConstants.utcTimeZoneIdentifier, isoDate: "2026-12-29")

        _ = await service.generateBrief(
            projects: [dormantProject, freshProject],
            ports: [],
            inbox: [staleInbox, freshInbox],
            workContextDescription: LLMTestConstants.briefWorkContextText,
            systemTime: utcTime
        )
        let prompt = try #require(provider.prompts().first)
        #expect(prompt.contains(LLMTestConstants.briefExpectedDateTimePrefix))
        #expect(prompt.contains("Current work mode: \(LLMTestConstants.briefWorkContextText)"))
        #expect(prompt.contains(LLMTestConstants.briefExpectedRelativeHoursLabel))
        #expect(prompt.contains(LLMTestConstants.briefExpectedRelativeMinutesLabel))
        #expect(!prompt.contains(LLMTestConstants.briefStaleProjectName))
        #expect(!prompt.contains(LLMTestConstants.briefStaleInboxName))
    }

    /// 验证 AgentPromptBuilder 将脱敏后的工作态、简报、活跃项目、端口与 24h 收件注入对话概览。
    @Test
    @MainActor
    func agentPromptBuilderInjectsRedactedWorkspaceContextIntoOverview() throws {
        let nowMs = Int64(LLMTestConstants.briefFreshClockSeconds * 1000.0)
        let store = try makeAgentDesktopService(includeExistingClock: false)
        var snapshot = store.currentSnapshot()
        let freshProject = makeProject(
            id: LLMTestConstants.agentContextProjectId,
            name: LLMTestConstants.agentContextProjectName,
            root: LLMTestConstants.agentContextProjectRoot,
            lastActiveAt: nowMs - LLMTestConstants.briefFreshProjectAgeMs,
            activePorts: [LLMTestConstants.agentContextPortNumber],
            hasITerm: true
        )
        let port = DevPortSignalItem(
            port: LLMTestConstants.agentContextPortNumber,
            pid: 2048,
            processName: "node",
            framework: "Vite",
            url: "http://localhost:\(LLMTestConstants.agentContextPortNumber)",
            cwd: LLMTestConstants.agentContextProjectRoot,
            projectId: freshProject.id,
            projectName: freshProject.name
        )
        let inboxItem = makeInbox(
            id: "inbox-agent-fresh",
            name: LLMTestConstants.agentContextInboxName,
            path: LLMTestConstants.agentContextInboxPath,
            addedAt: nowMs - LLMTestConstants.briefFreshInboxAgeMs
        )
        snapshot.signals.systemTime = SystemTimeData(now: nowMs, timezone: LLMTestConstants.utcTimeZoneIdentifier, isoDate: "2026-12-29")
        snapshot.signals.projectsRecent = ProjectsRecentData(items: [freshProject], updatedAt: nowMs)
        snapshot.signals.portsListening = PortsListeningData(items: [port], updatedAt: nowMs)
        snapshot.signals.inboxRecent = InboxRecentData(items: [inboxItem], updatedAt: nowMs)
        snapshot.signals.contextBrief = ContextBriefData(
            summary: LLMTestConstants.agentContextBriefSummary,
            workstreams: [],
            sourceMode: .localLLM,
            generatedAt: nowMs
        )

        let builder = AgentPromptBuilder(redactor: PrivacyRedactor(homeDirectoryPath: LLMTestConstants.fakeHomeDir))
        let params = AssistantSendMessageParams(sessionId: LLMTestConstants.agentSessionPrimary, message: "帮我看下当前状态")
        let request = builder.buildStepRequest(
            snapshot: snapshot,
            params: params,
            history: [],
            previousPending: nil,
            lockedGuard: LockedWidgetGuard(initialSnapshot: snapshot, previousPending: nil, params: params),
            stepObservations: [],
            stepIndex: 1,
            attachments: [],
            workContextDescription: LLMTestConstants.agentContextWorkMode
        )
        #expect(request.userPrompt.contains("Work mode: \(LLMTestConstants.agentContextWorkMode)"))
        #expect(request.userPrompt.contains("Context brief: \(LLMTestConstants.agentContextBriefSummary)"))
        #expect(request.userPrompt.contains("Active fresh projects: \(LLMTestConstants.agentContextProjectName)"))
        #expect(request.userPrompt.contains("Active dev ports: :\(LLMTestConstants.agentContextPortNumber)"))
        #expect(request.userPrompt.contains("Recent 24h inbox: download:\(LLMTestConstants.agentContextInboxName)"))
        #expect(!request.userPrompt.contains(LLMTestConstants.fakeHomeDir))
    }

    /// 验证 beautify_or_edit_widget 目标坐标撞锁定组件时诚实报告冲突不吞错且锁卡零位移。
    @Test
    @MainActor
    func beautifyOrEditWidgetHonestlyReportsResizeConflictAgainstLockedAnchor() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let lockedNote = try #require(store.widget(id: M1SeedConstants.quickNoteId))
        let devPortsBefore = try #require(store.widget(id: M1SeedConstants.devPortsId))
        let call = makeAgentToolCallDict(
            callId: LLMTestConstants.reflowConflictCallId,
            tool: .beautifyOrEditWidget,
            arguments: [
                "widgetId": M1SeedConstants.devPortsId,
                "prompt": LLMTestConstants.reflowBeautifyPrompt,
                "targetGrid": ["x": lockedNote.grid.x, "y": lockedNote.grid.y, "w": 2, "h": 2],
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [call], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: "内容已更新但目标位置与锁定组件冲突。")
        let (gateway, provider) = makeAgentGateway(
            stepOutputs: [.success(step1), .success(step2)],
            generationOutputs: [.success(LLMTestConstants.validSandboxDraftJSON)]
        )
        let agent = DesktopAgentService(store: store, gateway: gateway, visualVerifier: RecordingAgentVisualVerifier())

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.reflowBeautifyPrompt)
        let secondPrompt = try #require(provider.requests().filter { $0.taskKind == .agentStep }.dropFirst().first?.userPrompt)
        #expect(secondPrompt.contains(LLMTestConstants.reflowLockedConflictMarker))
        let lockedAfter = try #require(turn.result.snapshot.widgets.first { $0.id == M1SeedConstants.quickNoteId })
        let devPortsAfter = try #require(turn.result.snapshot.widgets.first { $0.id == M1SeedConstants.devPortsId })
        #expect(lockedAfter.grid == lockedNote.grid && lockedAfter.locked)
        #expect(devPortsAfter.grid == devPortsBefore.grid)
    }

    /// 验证 move_resize_widgets 自动轻推碰撞未锁定邻居且 design_widget 按首选坐标无驱逐落位。
    @Test
    @MainActor
    func moveResizeNudgesUnlockedNeighborAndDesignWidgetPlacesPreferredGridWithoutEviction() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        _ = try store.setLocked(widgetId: M1SeedConstants.quickNoteId, locked: false)
        let inboxBefore = try #require(store.widget(id: M1SeedConstants.inboxDockId))
        let moveCall = makeAgentToolCallDict(
            callId: LLMTestConstants.reflowNudgeCallId,
            tool: .moveResizeWidgets,
            arguments: [
                "placements": [
                    ["widgetId": M1SeedConstants.devPortsId, "x": 8, "y": 0, "w": 4, "h": 3],
                ],
            ]
        )
        let designCall = makeAgentToolCallDict(
            callId: LLMTestConstants.reflowDesignCallId,
            tool: .designWidget,
            arguments: [
                "prompt": LLMTestConstants.reflowDesignPrompt,
                "preferredGrid": ["x": 4, "y": 0, "w": 2, "h": 2],
            ]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [moveCall, designCall], finishAfterTools: true, finalReply: "已局部让位并落位新组件。")
        let (gateway, _) = makeAgentGateway(
            stepOutputs: [.success(step1)],
            generationOutputs: [.success(LLMTestConstants.validSandboxDraftJSON)]
        )
        let agent = DesktopAgentService(store: store, gateway: gateway, visualVerifier: RecordingAgentVisualVerifier())

        let turn = try await sendAgentTurn(service: agent, message: "扩容端口并新增便签")
        let active = turn.result.snapshot.widgets
        #expect(active.count == 6)
        #expect(turn.result.snapshot.archivedWidgets.isEmpty)
        let devPorts = try #require(active.first { $0.id == M1SeedConstants.devPortsId })
        let inboxAfter = try #require(active.first { $0.id == M1SeedConstants.inboxDockId })
        let created = try #require(active.first { $0.grid == GridRect(x: 4, y: 0, w: 2, h: 2) })
        #expect(devPorts.grid == GridRect(x: 8, y: 0, w: 4, h: 3))
        #expect(inboxAfter.grid != inboxBefore.grid)
        #expect(!rectsOverlap(devPorts.grid, inboxAfter.grid))
        #expect(created.status == .active)
    }

    /// 验证 PromptTemplateBuilder 单组件微调提示词准确包含目标组件的真实网格宽高标记。
    @Test
    @MainActor
    func promptTemplateBuilderIncludesActualGridDimensionsForWidgetTweak() throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let snapshot = store.currentSnapshot()
        let projectPods = try #require(snapshot.widgets.first { $0.id == M1SeedConstants.projectPodsId })
        let builder = PromptTemplateBuilder()
        let prompt = builder.buildUserPrompt(
            context: WidgetPromptContext(
                userPrompt: "优化项目舱细节",
                targetWidget: projectPods,
                snapshot: snapshot
            )
        )
        #expect(prompt.contains(LLMTestConstants.promptExpectedGridToken))
    }

    /// 构造仅路由至本地测试桩的大模型网关实例。
    private func makeLocalGateway(provider: FreshnessBriefMockProvider) -> LLMGateway {
        let offline = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        return LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .local),
            antigravityProvider: offline,
            codexProvider: offline,
            localProvider: provider,
            geminiProvider: offline
        )
    }

    /// 构造带指定活跃时间的项目信号测试样本。
    private func makeProject(
        id: String,
        name: String,
        root: String,
        lastActiveAt: Int64,
        activePorts: [Int],
        hasITerm: Bool
    ) -> ProjectSignalItem {
        ProjectSignalItem(
            id: id,
            name: name,
            rootPath: root,
            gitBranch: "main",
            dirtyCount: 1,
            aheadCount: 0,
            lastCommitMsg: "feat: sample",
            lastCommitAt: lastActiveAt,
            lastActiveAt: lastActiveAt,
            heatScore: 0.9,
            activePorts: activePorts,
            hasITermSession: hasITerm,
            linkedUrls: [],
            preferredIde: nil
        )
    }

    /// 构造带指定添加时间的收件箱文件测试样本。
    private func makeInbox(id: String, name: String, path: String, addedAt: Int64) -> InboxSignalItem {
        InboxSignalItem(
            id: id,
            name: name,
            path: path,
            kind: .download,
            sizeBytes: 2048,
            fileExtension: "pdf",
            thumbnailUrl: nil,
            addedAt: addedAt
        )
    }

    /// 判断两个网格矩形是否存在单元格重叠。
    private func rectsOverlap(_ lhs: GridRect, _ rhs: GridRect) -> Bool {
        lhs.x < rhs.x + rhs.w && rhs.x < lhs.x + lhs.w && lhs.y < rhs.y + rhs.h && rhs.y < lhs.y + lhs.h
    }
}

// 验证 ContextBriefService 的提示词隐私脱敏、本地/云端来源标注及离线/坏 JSON 无阻塞规则回退。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 按预设响应结果返回并捕获入站提示词的上下文简报提供者测试桩。
private final class BriefMockProvider: LLMProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let lock = NSLock()
    private let outcome: Result<String, SmartDesktopError>
    private var capturedPrompts: [String] = []

    /// 使用通道标识与固定预设结果初始化测试提供者。
    init(id: String, outcome: Result<String, SmartDesktopError>) {
        self.id = id
        displayName = id
        self.outcome = outcome
    }

    /// 记录收到的用户提示词并返回预置成功内容或抛出预设错误。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        lock.withLock { capturedPrompts.append(request.userPrompt) }
        switch outcome {
        case let .success(content):
            return LLMResponse(
                providerId: id,
                modelName: "\(id)-model",
                content: content,
                latencyMs: LLMTestConstants.briefExpectedLatencyMs
            )
        case let .failure(error):
            throw error
        }
    }

    /// 返回固定就绪状态供网关测试复用。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }

    /// 返回迄今捕获的全部外发用户提示词列表。
    func prompts() -> [String] {
        lock.withLock { capturedPrompts }
    }
}

/// 覆盖 ContextBriefService 隐私脱敏、来源模式映射、主线白名单校验与规则回退的测试套件。
@Suite
struct ContextBriefServiceTests {
    /// 验证 buildRedactedContextPrompt 与外发模型请求彻底脱敏密钥、密码与隐私黑名单链接。
    @Test
    func contextBriefRedactsSecretsHomePathsAndPrivacyDomainsBeforeSending() async throws {
        let localProvider = BriefMockProvider(
            id: LLMConstants.providerIdLocal,
            outcome: .success(LLMTestConstants.briefValidJSON)
        )
        let gateway = makeGateway(selectedProvider: .local, local: localProvider)
        let redactor = PrivacyRedactor(homeDirectoryPath: LLMTestConstants.fakeHomeDir)
        let service = ContextBriefService(
            gateway: gateway,
            redactor: redactor,
            clock: makeFreshBriefClock()
        )

        let sensitiveProject = makeSampleProject(
            commitMsg: "chore: fix \(LLMTestConstants.sampleGeminiKey) and \(LLMTestConstants.samplePasswordAssignment)",
            linkedUrls: [LLMTestConstants.sampleBlockedURL, LLMTestConstants.sampleSafeURLWithQuery]
        )
        let chromeTabs = [
            ChromeTabSignalItem(
                id: "tab-priv",
                title: "Vault Login \(LLMTestConstants.sampleBearerToken)",
                url: LLMTestConstants.sampleBlockedURL,
                domain: "vault.1password.com",
                projectId: nil,
                lastVisitedAt: LLMTestConstants.auditTimestampMs
            ),
            ChromeTabSignalItem(
                id: "tab-safe",
                title: "Swift Guide \(LLMTestConstants.sampleProjectPath)",
                url: LLMTestConstants.sampleSafeURLWithQuery,
                domain: "docs.swift.org",
                projectId: sensitiveProject.id,
                lastVisitedAt: LLMTestConstants.auditTimestampMs
            ),
        ]

        _ = await service.generateBrief(
            projects: [sensitiveProject],
            ports: makeSamplePorts(),
            inbox: makeSampleInbox(),
            chromeTabs: chromeTabs
        )
        let sentPrompt = try #require(localProvider.prompts().first)

        #expect(!sentPrompt.contains(LLMTestConstants.sampleGeminiKey))
        #expect(!sentPrompt.contains(LLMTestConstants.leakedPasswordSnippet))
        #expect(!sentPrompt.contains(LLMTestConstants.leakedBearerSnippet))
        #expect(!sentPrompt.contains(LLMTestConstants.leakedBlockedDomainSnippet))
        #expect(!sentPrompt.contains(LLMTestConstants.fakeHomeDir))
        #expect(sentPrompt.contains(LLMConstants.redactedAPIKeyToken))
        #expect(sentPrompt.contains(LLMConstants.redactedValueToken))
        #expect(sentPrompt.contains(LLMTestConstants.expectedSanitizedSafeURL))
        #expect(sentPrompt.contains(LLMTestConstants.expectedRedactedPath))
    }

    /// 验证本地模型响应标注为 localLLM、云端与 CLI 响应标注为 cloudLLM 且严格清洗主线路径。
    @Test
    func contextBriefLabelsLocalVsCloudSourceModeAndSanitizesWorkstreams() async {
        let localProvider = BriefMockProvider(
            id: LLMConstants.providerIdLocal,
            outcome: .success(LLMTestConstants.briefValidJSON)
        )
        let localService = ContextBriefService(
            gateway: makeGateway(selectedProvider: .local, local: localProvider),
            clock: makeFreshBriefClock()
        )
        let localBrief = await localService.generateBrief(
            projects: [makeSampleProject()],
            ports: makeSamplePorts(),
            inbox: makeSampleInbox()
        )

        #expect(localBrief.sourceMode == .localLLM)
        #expect(localBrief.summary == LLMTestConstants.briefExpectedSummary)
        #expect(localBrief.workstreams.count == CoreConstants.maxBriefWorkstreams)
        #expect(localBrief.workstreams[0].projectId == LLMTestConstants.briefProjectId)
        #expect(localBrief.workstreams[0].filePath == LLMTestConstants.briefProjectRoot)
        #expect(localBrief.workstreams[1].projectId == nil)
        #expect(localBrief.workstreams[1].filePath == LLMTestConstants.briefInboxFilePath)

        let cloudProvider = BriefMockProvider(
            id: LLMConstants.providerIdGemini,
            outcome: .success(LLMTestConstants.briefValidJSON)
        )
        let cloudService = ContextBriefService(
            gateway: makeGateway(selectedProvider: .gemini, gemini: cloudProvider),
            clock: makeFreshBriefClock()
        )
        let cloudBrief = await cloudService.generateBrief(
            projects: [makeSampleProject()],
            ports: makeSamplePorts(),
            inbox: makeSampleInbox()
        )
        #expect(cloudBrief.sourceMode == .cloudLLM)
    }

    /// 验证离线错误、畸形 JSON、空摘要与空信号均零阻塞自动回退至 rule 规则引擎简报。
    @Test
    func contextBriefFallsBackToRuleBuilderOnOfflineBadJSONBlankSummaryAndEmptySignals() async {
        let offlineProvider = BriefMockProvider(
            id: LLMConstants.providerIdLocal,
            outcome: .failure(.llmUnavailable(LLMTestConstants.offlineLocalReason))
        )
        let offlineService = ContextBriefService(
            gateway: makeGateway(selectedProvider: .local, local: offlineProvider),
            clock: makeFreshBriefClock()
        )
        let offlineBrief = await offlineService.generateBrief(
            projects: [makeSampleProject()],
            ports: makeSamplePorts(),
            inbox: makeSampleInbox()
        )
        #expect(offlineBrief.sourceMode == .rule)
        #expect(!offlineBrief.summary.isEmpty)
        #expect(!offlineBrief.workstreams.isEmpty)

        let badJSONProvider = BriefMockProvider(
            id: LLMConstants.providerIdLocal,
            outcome: .success(LLMTestConstants.malformedDraftJSON)
        )
        let badJSONService = ContextBriefService(
            gateway: makeGateway(selectedProvider: .local, local: badJSONProvider),
            clock: makeFreshBriefClock()
        )
        let badJSONBrief = await badJSONService.generateBrief(
            projects: [makeSampleProject()],
            ports: makeSamplePorts(),
            inbox: []
        )
        #expect(badJSONBrief.sourceMode == .rule)
        #expect(!badJSONBrief.summary.isEmpty)

        let blankProvider = BriefMockProvider(
            id: LLMConstants.providerIdLocal,
            outcome: .success(LLMTestConstants.briefBlankSummaryJSON)
        )
        let blankService = ContextBriefService(
            gateway: makeGateway(selectedProvider: .local, local: blankProvider),
            clock: makeFreshBriefClock()
        )
        let blankBrief = await blankService.generateBrief(
            projects: [makeSampleProject()],
            ports: [],
            inbox: []
        )
        #expect(blankBrief.sourceMode == .rule)

        let emptyBrief = await offlineService.generateBrief(projects: [], ports: [], inbox: [], chromeTabs: [])
        #expect(emptyBrief.sourceMode == .rule)
        #expect(offlineProvider.prompts().count == 1)
    }

    /// 构造带指定固定单选通道和可控桩提供者的 LLMGateway 实例。
    private func makeGateway(
        selectedProvider: AIProviderChoice,
        local: BriefMockProvider? = nil,
        gemini: BriefMockProvider? = nil
    ) -> LLMGateway {
        let fallbackFailure = Result<String, SmartDesktopError>.failure(
            .llmUnavailable(LLMTestConstants.offlineAgyReason)
        )
        return LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: selectedProvider),
            antigravityProvider: BriefMockProvider(id: LLMConstants.providerIdAntigravity, outcome: fallbackFailure),
            codexProvider: BriefMockProvider(id: LLMConstants.providerIdCodex, outcome: fallbackFailure),
            localProvider: local ?? BriefMockProvider(id: LLMConstants.providerIdLocal, outcome: fallbackFailure),
            geminiProvider: gemini ?? BriefMockProvider(id: LLMConstants.providerIdGemini, outcome: fallbackFailure)
        )
    }

    /// 构造与样本信号时间对齐的确定性测试时钟以确保样本位于新鲜度窗口内。
    private func makeFreshBriefClock() -> IncrementingTestClock {
        IncrementingTestClock(
            startSeconds: LLMTestConstants.briefFreshClockSeconds,
            stepSeconds: LLMTestConstants.briefClockStepZeroSeconds
        )
    }

    /// 构造用于上下文简报生成的标准活跃项目信号条目。
    private func makeSampleProject(
        commitMsg: String = "feat(m3): context brief",
        linkedUrls: [String] = []
    ) -> ProjectSignalItem {
        ProjectSignalItem(
            id: LLMTestConstants.briefProjectId,
            name: LLMTestConstants.briefProjectName,
            rootPath: LLMTestConstants.briefProjectRoot,
            gitBranch: "main",
            dirtyCount: 2,
            aheadCount: 1,
            lastCommitMsg: commitMsg,
            lastCommitAt: LLMTestConstants.auditTimestampMs,
            lastActiveAt: LLMTestConstants.auditTimestampMs,
            heatScore: 0.95,
            activePorts: [5173],
            hasITermSession: true,
            linkedUrls: linkedUrls,
            preferredIde: nil
        )
    }

    /// 构造用于上下文简报生成的标准监听端口列表。
    private func makeSamplePorts() -> [DevPortSignalItem] {
        [
            DevPortSignalItem(
                port: 5173,
                pid: 1024,
                processName: "node",
                framework: "Vite",
                url: "http://localhost:5173",
                cwd: LLMTestConstants.briefProjectRoot,
                projectId: LLMTestConstants.briefProjectId,
                projectName: LLMTestConstants.briefProjectName
            ),
        ]
    }

    /// 构造用于上下文简报生成的标准收件箱文件列表。
    private func makeSampleInbox() -> [InboxSignalItem] {
        [
            InboxSignalItem(
                id: "inbox-brief-1",
                name: "release-notes.pdf",
                path: LLMTestConstants.briefInboxFilePath,
                kind: .download,
                sizeBytes: 2048,
                fileExtension: "pdf",
                thumbnailUrl: nil,
                addedAt: LLMTestConstants.auditTimestampMs
            ),
        ]
    }
}

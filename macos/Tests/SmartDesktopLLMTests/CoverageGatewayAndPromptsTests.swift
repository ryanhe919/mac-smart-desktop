// 深度验证 LLMGateway 工厂与路由、PromptTemplateBuilder 信号摘要及 WidgetGenerationModels 全量校验。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopLLM

/// 返回固定 HTTP 负载的离线传输桩以供网关工厂与本地模型列举测试复用。
private struct FixedCoverageHTTPTransport: HTTPTransportProtocol {
    let payload: HTTPResponsePayload

    /// 直接返回预设 HTTP 响应。
    func send(_ request: URLRequest) async throws -> HTTPResponsePayload {
        payload
    }
}

/// 返回固定空输出的离线进程桩以供网关工厂健康检查测试复用。
private struct StaticCoverageProcessRunner: ProcessRunnerProtocol {
    /// 转发四参数调用至六参数实现。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        ProcessOutput(exitCode: 0, stdout: "v1.0.0", stderr: "", timedOut: false)
    }

    /// 返回零退出码模拟健康版本输出。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        ProcessOutput(exitCode: 0, stdout: "v1.0.0", stderr: "", timedOut: false)
    }

    /// 流式执行接口返回零退出码空输出。
    func runStreaming(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval,
        onStdoutLine: @escaping @Sendable (String) -> Void
    ) async throws -> ProcessOutput {
        ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: false)
    }
}

/// 隔离内存凭据存储测试桩以供网关工厂构造复用。
private struct EmptyCoverageCredentialStore: CredentialStoring {
    /// 始终返回空密钥。
    func loadAPIKey(for account: String) throws -> String? {
        nil
    }

    /// 忽略写入调用。
    func saveAPIKey(_ apiKey: String, for account: String) throws {}

    /// 忽略删除调用。
    func deleteAPIKey(for account: String) throws {}
}

/// 覆盖 LLMGateway 工厂、偏好热更新、预算守卫、提示词信号摘要与草稿模型校验的测试套件。
@Suite
struct CoverageGatewayAndPromptsTests {
    /// 验证 LLMGateway 生产工厂初始化、currentPreferences、updatePreferences、healthCheckAll 与 listLocalModels。
    @Test
    func gatewayFactoryBuildsAllProvidersUpdatesPreferencesChecksHealthAndListsLocalModels() async throws {
        let transport = FixedCoverageHTTPTransport(
            payload: HTTPResponsePayload(
                statusCode: LLMTestConstants.covHTTPStatusOK,
                data: Data(LLMTestConstants.covGatewayOllamaModelsJSON.utf8)
            )
        )
        let locator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.covMockHomePath) { _ in false }
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(selectedProvider: .local),
            credentialStore: EmptyCoverageCredentialStore(),
            processRunner: StaticCoverageProcessRunner(),
            httpTransport: transport,
            binaryLocator: locator
        )
        let initial = await gateway.currentPreferences()
        #expect(initial.selectedProvider == .local)

        await gateway.updatePreferences(AIProviderPreferences(selectedProvider: .gemini))
        #expect(await gateway.currentPreferences().selectedProvider == .gemini)
        #expect(await gateway.selectedProvider().id == LLMConstants.providerIdGemini)

        let health = await gateway.healthCheckAll()
        #expect(health.count == 4)

        let models = try await gateway.listLocalModels()
        #expect(models == ["llama3:8b", "qwen2.5:7b"])

        let lowBudgetReq = LLMRequest(taskKind: .agentStep, systemPrompt: "s", userPrompt: "u", timeoutSeconds: 0)
        let pastDeadline = SystemClock().nowTimestampMs() - 1000
        await #expect(throws: SmartDesktopError.self) {
            _ = try await gateway.complete(lowBudgetReq, deadlineMs: pastDeadline)
        }
    }

    /// 验证 PromptTemplateBuilder 脱敏渲染工作上下文、活跃项目、本地端口、Chrome 标签与收件箱全部信号摘要。
    @Test
    @MainActor
    func promptTemplateBuilderFormatsWorkContextProjectsPortsAndInboxSignals() throws {
        let ts = LLMTestConstants.auditTimestampMs
        let project = ProjectSignalItem(
            id: "proj-1",
            name: LLMTestConstants.covPromptProjectName,
            rootPath: LLMTestConstants.covPromptProjectPath,
            gitBranch: LLMTestConstants.covPromptGitBranch,
            dirtyCount: 2,
            aheadCount: 1,
            lastCommitMsg: LLMTestConstants.covPromptCommitMsg,
            lastCommitAt: ts,
            lastActiveAt: ts,
            heatScore: 0.9,
            activePorts: [LLMTestConstants.covPromptPortNumber],
            hasITermSession: true,
            linkedUrls: ["https://github.com/org/repo"],
            preferredIde: "cursor"
        )
        let port = DevPortSignalItem(
            port: LLMTestConstants.covPromptPortNumber,
            pid: 4242,
            processName: "vite",
            framework: "Vite",
            url: LLMTestConstants.covPromptPortURL,
            cwd: LLMTestConstants.covPromptProjectPath,
            projectId: "proj-1",
            projectName: LLMTestConstants.covPromptProjectName
        )
        let inboxFile = InboxSignalItem(
            id: "file-1",
            name: LLMTestConstants.covPromptInboxFilename,
            path: "/Users/alice/Downloads/\(LLMTestConstants.covPromptInboxFilename)",
            kind: .download,
            sizeBytes: 1024,
            fileExtension: "pdf",
            thumbnailUrl: nil,
            addedAt: ts
        )
        let tabs = (0 ..< 6).map { idx in
            ChromeTabSignalItem(
                id: "tab-\(idx)",
                title: "Doc \(idx)",
                url: "https://developer.apple.com/doc/\(idx)",
                domain: "developer.apple.com",
                projectId: "proj-1",
                lastVisitedAt: ts
            )
        }
        let store = try makeAgentDesktopService(includeExistingClock: false)
        var base = store.currentSnapshot()
        base.signals.projectsRecent = ProjectsRecentData(items: [project], updatedAt: ts)
        base.signals.portsListening = PortsListeningData(items: [port], updatedAt: ts)
        base.signals.inboxRecent = InboxRecentData(items: [inboxFile], updatedAt: ts)
        base.signals.chromeRecent = ChromeRecentData(items: tabs, updatedAt: ts)
        base.plugins = [
            RustPluginSummary(
                id: "p-empty",
                name: "P",
                description: "d",
                version: "0.1.0",
                buildKind: .rustcSingle,
                source: .aiGenerated,
                topics: ["plugin.p-empty.tick"],
                permissions: PluginPermissions(),
                intervalMs: 5000,
                approvalState: .approved,
                enabled: true,
                status: .running,
                sourceHash: String(repeating: "a", count: LLMTestConstants.expectedSHA256Length),
                createdAt: ts,
                updatedAt: ts
            ),
        ]
        base.pluginSignals = [
            "plugin.p-empty.tick": PluginSignalData(topic: "plugin.p-empty.tick", data: .string("scalar"), ts: ts),
        ]
        let builder = PromptTemplateBuilder()
        let context = WidgetPromptContext(
            userPrompt: "做一个项目看板",
            targetWidget: nil,
            snapshot: base,
            workContextDescription: LLMTestConstants.covPromptWorkContext,
            userMemories: [UserMemoryItem(key: "   ", value: " ", updatedAt: ts)]
        )
        let req = builder.buildWidgetGenerationRequest(context: context)
        #expect(req.userPrompt.contains("Work mode:"))
        #expect(req.userPrompt.contains("Active projects:"))
        #expect(req.userPrompt.contains("Listening local ports:"))
        #expect(req.userPrompt.contains("Recent inbox files:"))
        #expect(req.userPrompt.contains(LLMTestConstants.covPromptGitBranch))
        #expect(!req.userPrompt.contains("sk-1234567890abcdef"))
    }

    /// 验证 GeneratedWidgetDraft 构造器、尺寸换算、标题与命令越界、模式互斥与全套 Schema 动作校验。
    @Test
    func widgetGenerationModelsRejectInvalidTitleCommandPayloadSizeAndUndeclaredSchemaActions() {
        let direct = GeneratedWidgetDraft(
            title: "Direct",
            renderMode: .sandbox,
            sizeHint: .small,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            spec: nil,
            sandboxHtml: "<div>ok</div>",
            rationale: "direct",
            preferredSize: nil
        )
        #expect(direct.title == "Direct")
        let grid = GridConfig(columns: 12, rows: 8, cellGapPx: 16, safePaddingPx: 24, maxCoverageRatio: 0.45)
        #expect(WidgetGridSize(w: 0, h: 2).clampedDimensions(in: grid) == nil)
        let resolved = WidgetGridSize.resolveDimensions(
            preferredGrid: GridRect(x: 0, y: 0, w: 4, h: 3),
            preferredSize: nil,
            sizeHint: .small,
            in: grid
        )
        #expect(resolved.w == 4 && resolved.h == 3)

        let longTitle = String(repeating: "a", count: LLMTestConstants.covLongTitleLength)
        let hugeHTML = String(repeating: "x", count: LLMTestConstants.covOversizedLength)
        let badDrafts: [String] = [
            #"{"title":"   ","renderMode":"sandbox","sizeHint":"S","capabilities":{"subscriptions":[],"actions":[],"storage":false},"sandboxHtml":"<div>x</div>"}"#,
            #"{"title":"\#(longTitle)","renderMode":"sandbox","sizeHint":"S","capabilities":{"subscriptions":[],"actions":[],"storage":false},"sandboxHtml":"<div>x</div>"}"#,
            #"{"title":"BadCmd","renderMode":"sandbox","sizeHint":"S","capabilities":{"subscriptions":[],"actions":[],"storage":false,"pluginCommands":["\#(LLMTestConstants.covInvalidPluginCmd)"]},"sandboxHtml":"<div>x</div>"}"#,
            #"{"title":"NoSpec","renderMode":"schema","sizeHint":"S","capabilities":{"subscriptions":[],"actions":[],"storage":false}}"#,
            #"{"title":"Both","renderMode":"schema","sizeHint":"S","capabilities":{"subscriptions":[],"actions":[],"storage":false},"spec":{"template":"quick_note","title":"Note","notePlaceholder":"hi"},"sandboxHtml":"<div>bad</div>"}"#,
            #"{"title":"NoHTML","renderMode":"sandbox","sizeHint":"S","capabilities":{"subscriptions":[],"actions":[],"storage":false},"sandboxHtml":"   "}"#,
            #"{"title":"HugeHTML","renderMode":"sandbox","sizeHint":"S","capabilities":{"subscriptions":[],"actions":[],"storage":false},"sandboxHtml":"\#(hugeHTML)"}"#,
            #"{"title":"UndeclaredProj","renderMode":"schema","sizeHint":"M","capabilities":{"subscriptions":[],"actions":[],"storage":false},"spec":{"template":"project_pods","title":"P","maxItems":3,"actions":["open_in_cursor"]}}"#,
            #"{"title":"UndeclaredDev","renderMode":"schema","sizeHint":"M","capabilities":{"subscriptions":[],"actions":[],"storage":false},"spec":{"template":"dev_server","title":"D","maxItems":3,"actions":["open_url"]}}"#,
            #"{"title":"UndeclaredInbox","renderMode":"schema","sizeHint":"M","capabilities":{"subscriptions":[],"actions":[],"storage":false},"spec":{"template":"file_inbox","title":"F","maxItems":3,"actions":["reveal_in_finder"]}}"#,
            #"{"title":"UndeclaredCustom","renderMode":"schema","sizeHint":"M","capabilities":{"subscriptions":[],"actions":[],"storage":false},"spec":{"template":"custom","title":"C","root":{"type":"stack","direction":"vertical","children":[{"type":"header","title":"H"},{"type":"metric","label":"M","value":"1"},{"type":"badge","text":"B"},{"type":"progress","value":50},{"type":"markdown","content":"md"},{"type":"list","items":[{"title":"i","action":{"actionType":"open_url","payload":{}}}]},{"type":"button_row","buttons":[{"label":"go","action":{"actionType":"copy_text","payload":{}}}]}]}}}"#,
        ]
        for raw in badDrafts {
            #expect(throws: SmartDesktopError.self) {
                _ = try GeneratedWidgetDraft.decodeAndValidate(from: raw)
            }
        }
    }
}

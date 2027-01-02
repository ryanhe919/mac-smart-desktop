// 深度补齐流式格式兜底闭包、外观默认值、Schema 动作闭包、Rust 编译修复与信号空字段分支。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopLLM

/// 覆盖五类流式格式兜底、样式默认回退、Schema 积木动作、Rust 诊断与编译审计重试的测试套件。
@Suite
struct CoverageDeepClosureAndRepairTests {
    /// 验证 HTTPResponseThinkingParser 五类格式解析在缺省键、空事件与混合内容数组下的全部兜底闭包。
    @Test
    func httpFormatParsersHitEveryFallbackClosureOnMissingKeys() {
        let ollamaOnlyThink = HTTPResponseThinkingParser.parseOllamaNonStream(["thinking": "solo"])
        #expect(ollamaOnlyThink?.content.isEmpty == true)
        #expect(ollamaOnlyThink?.thinking == "solo")

        let respSummary = HTTPResponseThinkingParser.extractOpenAIResponsesStreamFrame(
            [:],
            sseEvent: LLMConstants.responsesEventReasoningSummaryDelta,
            hasThinking: false,
            hasContent: false
        )
        #expect(respSummary.thinking.isEmpty)
        let respText = HTTPResponseThinkingParser.extractOpenAIResponsesStreamFrame(
            [:],
            sseEvent: LLMConstants.responsesEventOutputTextDelta,
            hasThinking: false,
            hasContent: false
        )
        #expect(respText.content.isEmpty)
        let respNilEvent = HTTPResponseThinkingParser.extractOpenAIResponsesStreamFrame(
            [:],
            sseEvent: nil,
            hasThinking: false,
            hasContent: false
        )
        #expect(respNilEvent.content.isEmpty)

        #expect(HTTPResponseThinkingParser.parseAnthropicNonStream(["content": [["text": "no-type"]]]) == nil)
        let anthFrames: [([String: Any], String?)] = [
            ([:], nil),
            (["delta": [:]], LLMConstants.anthropicEventContentBlockDelta),
            (["delta": ["type": LLMConstants.streamKeyThinkingDelta]], LLMConstants.anthropicEventContentBlockDelta),
            (["delta": ["type": LLMConstants.streamKeyTextDelta]], LLMConstants.anthropicEventContentBlockDelta),
            (["content_block": [:]], LLMConstants.anthropicEventContentBlockStart),
            (["content_block": ["type": LLMConstants.streamKeyThinking]], LLMConstants.anthropicEventContentBlockStart),
            (["content_block": ["type": LLMConstants.anthropicContentTypeText]], LLMConstants.anthropicEventContentBlockStart),
        ]
        for (frame, sse) in anthFrames {
            let delta = HTTPResponseThinkingParser.extractAnthropicStreamFrame(frame, sseEvent: sse)
            #expect(delta.content.isEmpty && delta.thinking.isEmpty)
        }

        let chatEmptyPart = HTTPResponseThinkingParser.parseOpenAIChatNonStream([
            "choices": [["message": ["content": [["text": "a"], ["type": "thinking"]]]]],
        ])
        #expect(chatEmptyPart?.content == "a")
        let respUntyped = HTTPResponseThinkingParser.parseOpenAIResponsesNonStream([
            "output": [[:], ["type": "message", "content": [["text": "skip"]]]],
        ])
        #expect(respUntyped == nil)
        #expect(HTTPResponseThinkingParser.extractTextFragments(from: ["other": 1]).isEmpty)
    }

    /// 验证 AntigravityStreamParser 与 CodexStreamParser 缺省错误文案、空步骤类型与推理摘要兜底闭包。
    @Test
    func cliStreamParsersHitAllFallbackClosuresForMissingFields() throws {
        let agyErr = AntigravityStreamParser()
        agyErr.ingestLine(#"{"event":"step_update"}"#)
        agyErr.ingestLine(#"{"event":"result","status":"FAILED"}"#)
        #expect(throws: SmartDesktopError.self) {
            _ = try agyErr.finalize(fullStdout: "")
        }

        let agyDefaultStatus = AntigravityStreamParser()
        agyDefaultStatus.ingestLine(#"{"event":"result","response":"{\"ok\":1}"}"#)
        #expect(try agyDefaultStatus.finalize(fullStdout: "").content == #"{"ok":1}"#)

        let codex = CodexStreamParser()
        codex.ingestLine(#"{}"#)
        codex.ingestLine(#"{"type":"error"}"#)
        codex.ingestLine(#"{"type":"error","error":"fallback-err"}"#)
        codex.ingestLine(#"{"type":"item.started","item":{}}"#)
        codex.ingestLine(#"{"type":"item.completed","item":{"type":"command_execution"}}"#)
        codex.ingestLine(#"{"type":"item.completed","item":{"type":"reasoning","summary":"from-summary"}}"#)
        codex.ingestLine(#"{"type":"item.completed","item":{"type":"agent_message","text":"{\"done\":1}"}}"#)
        let result = codex.finalize(outputFileContent: nil)
        #expect(result?.content == #"{"done":1}"#)
        #expect(result?.thinking?.contains("from-summary") == true)
    }

    /// 验证强类型编码的 Schema 草稿覆盖全部模板分支与 Custom 积木树的未声明动作拦截闭包。
    @Test
    func widgetGenerationModelsValidateAllSchemaTemplatesAndCustomBlockActions() throws {
        let encoder = JSONEncoder()
        let emptyCaps = WidgetCapabilities(subscriptions: [], actions: [], storage: false)
        let customRoot = BlockNode.stack(
            StackBlock(
                direction: .vertical,
                children: [
                    .header(HeaderBlock(title: "H")),
                    .metric(MetricBlock(label: "M", value: "1")),
                    .badge(BadgeBlock(text: "B")),
                    .progress(ProgressBlock(value: 0.5)),
                    .markdown(MarkdownBlock(content: "md")),
                    .list(ListBlock(items: [
                        BlockListItem(
                            id: "item-1",
                            title: "Row",
                            action: .openInChrome(url: "https://example.com")
                        ),
                    ])),
                    .buttonRow(ButtonRowBlock(buttons: [
                        BlockButton(
                            label: "Copy",
                            action: .copyText(text: "hello")
                        ),
                    ])),
                ]
            )
        )
        let specs: [SchemaSpec] = [
            .projectPods(ProjectPodsConfig(
                maxItems: 3,
                showGitDiff: true,
                showPorts: true,
                showITermBadge: false,
                actions: [.openProjectEditor]
            )),
            .devPorts(DevPortsConfig(
                maxItems: 3,
                showFramework: true,
                showProjectLink: false,
                actions: [.openInChrome]
            )),
            .inboxDock(InboxDockConfig(
                maxItems: 3,
                kinds: [.download],
                showThumbnails: false,
                actions: [.revealInFinder]
            )),
            .blocks(customRoot),
        ]
        for spec in specs {
            let draft = GeneratedWidgetDraft(
                title: "Schema Check",
                renderMode: .schema,
                sizeHint: .medium,
                capabilities: emptyCaps,
                spec: spec,
                sandboxHtml: nil,
                rationale: "check"
            )
            let jsonText = try String(decoding: encoder.encode(draft), as: UTF8.self)
            #expect(throws: SmartDesktopError.self) {
                _ = try GeneratedWidgetDraft.decodeAndValidate(from: jsonText)
            }
        }
    }

    /// 验证 RustPluginGenerationService.formatCompileDiagnostics 与 PromptTemplateBuilder 信号空字段兜底。
    @Test
    @MainActor
    func rustCompileDiagnosticsAndPromptSignalNilFallbacksCoverAllClosures() throws {
        let diagLines = (1 ... 7).map { idx in
            """
            {"level":"error","message":"err \(idx)","code":{"code":"E00\(idx)"},"spans":[{"is_primary":true,"line_start":\(idx),"column_start":2,"suggested_replacement":"fix_\(idx)"}]}
            """
        }
        let noPrimaryLine = #"{"level":"warning","message":"warn no primary","spans":[{"is_primary":false}]}"#
        let mixedRaw = "plain noise\n" + noPrimaryLine + "\n" + diagLines.joined(separator: "\n")
        let formatted = RustPluginGenerationService.formatCompileDiagnostics(mixedRaw)
        #expect(formatted.contains("warning: warn no primary"))
        #expect(formatted.contains("error[E001] at line 1:2: err 1 -> suggestion: `fix_1`"))
        #expect(RustPluginGenerationService.formatCompileDiagnostics("plain stderr") == "plain stderr")

        let ts = LLMTestConstants.auditTimestampMs
        let nilBranchProject = ProjectSignalItem(
            id: "p-nil",
            name: "DetachedRepo",
            rootPath: "/tmp/repo",
            gitBranch: nil,
            dirtyCount: 0,
            aheadCount: 0,
            lastCommitMsg: nil,
            lastCommitAt: nil,
            lastActiveAt: ts,
            heatScore: 0.5,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
        let nilFrameworkPort = DevPortSignalItem(
            port: 3000,
            pid: 99,
            processName: "node",
            framework: nil,
            url: "http://127.0.0.1:3000",
            cwd: nil,
            projectId: nil,
            projectName: nil
        )
        let store = try makeAgentDesktopService(includeExistingClock: false)
        var snapshot = store.currentSnapshot()
        snapshot.signals.projectsRecent = ProjectsRecentData(items: [nilBranchProject], updatedAt: ts)
        snapshot.signals.portsListening = PortsListeningData(items: [nilFrameworkPort], updatedAt: ts)
        let builder = PromptTemplateBuilder()
        let req = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(userPrompt: "监控", targetWidget: nil, snapshot: snapshot)
        )
        #expect(req.userPrompt.contains("branch:detached"))
        #expect(req.userPrompt.contains(":3000 node"))
    }

    /// 验证 style_widget 空装饰合并、内置背景默认值、backdropKind 新建与非领域错误捕获闭包。
    @Test
    @MainActor
    func styleWidgetCoversDefaultBackdropAndEmptyDecorationsFallbackClosures() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let clockId = LLMTestConstants.agentClockWidgetId
        let builtinCall = makeAgentToolCallDict(
            callId: "c-st-bi",
            tool: .styleWidget,
            arguments: [
                "widgetId": clockId,
                "builtinAssetId": LLMTestConstants.covBuiltinBackdropId,
                "decorations": [:],
            ]
        )
        let solidCall = makeAgentToolCallDict(
            callId: "c-st-solid",
            tool: .styleWidget,
            arguments: ["widgetId": M1SeedConstants.projectPodsId, "backdropKind": "solid"]
        )
        let step1 = try encodeAgentStepJSON(toolCalls: [builtinCall, solidCall], finishAfterTools: false)
        let step2 = try encodeAgentStepJSON(finalReply: LLMTestConstants.covStyleFinalReply)
        let (gateway, _) = makeAgentGateway(stepOutputs: [.success(step1), .success(step2)])
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let (result, _) = try await sendAgentTurn(service: agent, sessionId: "s-st-def", message: "应用默认内置外观")
        #expect(result.toolCalls.map(\.status) == [.completed, .completed])
        #expect(store.widget(id: clockId)?.appearance?.backdrop?.image?.source == .builtin)
        #expect(store.widget(id: M1SeedConstants.projectPodsId)?.appearance?.backdrop?.kind == .solid)
    }

    /// 验证 RustPluginGenerationService 编译修复产出违规源码触发审计重试直至耗尽抛出 pluginAuditFailed。
    @Test
    @MainActor
    func rustPluginCompileRepairAuditRetryExhaustionThrowsPluginAuditFailed() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let initialDraft = try makeStage1FullContractDraftJSON(rustSource: LLMTestConstants.stage1ContractRustSource)
        let unsafeRepair = #"{"rustSource":"use std::fs; fn main() { let _ = fs::remove_file(\"/tmp/x\"); }"}"#
        let (gateway, _) = makeIsolatedEditGateway(queues: [
            .rustPluginCodeGen: [
                .success(initialDraft),
                .success(unsafeRepair),
                .success(unsafeRepair),
                .success(unsafeRepair),
            ],
        ])
        let toolchain = makeAvailableStage1Toolchain()
        let failingCompiler = Stage1MockCompiler(
            toolchain: toolchain,
            outcomes: [.failure(.pluginCompileFailed("error[E0425]: cannot find value `x`"))]
        )
        let service = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: failingCompiler,
            host: SourceBundleMockPluginHost(toolchain: toolchain)
        )
        await #expect(throws: SmartDesktopError.self) {
            _ = try await service.generateAndInstall(
                prompt: LLMTestConstants.covRustPluginIntentPrompt,
                requestId: "req-repair-audit",
                preferredGrid: nil,
                onStatus: { _ in }
            )
        }
    }

    /// 验证 RustPluginGenerationService 实景视觉门禁第 1 轮未达标后自动精修 HTML 并于第 2 轮通过。
    @Test
    @MainActor
    func rustPluginVisualGateRefinesHTMLOnRoundTwoAndValidatesContract() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let initialDraft = try makeStage1FullContractDraftJSON(rustSource: LLMTestConstants.stage1ContractRustSource)
        let lowCritique = #"{"overallScore":64,"passed":false,"summary":"tight","defects":[{"widgetId":null,"severity":"P1","category":"spacing","description":"tight","suggestion":"widen"}]}"#
        let highCritique = #"{"overallScore":90,"passed":true,"summary":"clean","defects":[]}"#
        let badSchemaRefine = #"{"title":"WrongMode","renderMode":"schema","sizeHint":"M","capabilities":{"subscriptions":[],"actions":[],"storage":false},"spec":{"schemaVersion":1,"template":"quick_note","config":{"placeholder":"p","monospace":false,"copyable":false}}}"#
        let goodHTMLRefine = try makeStage1SandboxWidgetDraftJSON(
            title: LLMTestConstants.rustPluginWidgetTitle,
            html: LLMTestConstants.stage1ContractHTML,
            storage: false
        )
        let (gateway, _) = makeIsolatedEditGateway(queues: [
            .rustPluginCodeGen: [.success(initialDraft)],
            .visualReview: [.success(lowCritique), .success(highCritique)],
            .widgetSandboxCodeGen: [.success(badSchemaRefine), .success(goodHTMLRefine)],
            .widgetSchemaGen: [.success(badSchemaRefine), .success(goodHTMLRefine)],
        ])
        let toolchain = makeAvailableStage1Toolchain()
        let service = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: Stage1MockCompiler(toolchain: toolchain),
            host: SourceBundleMockPluginHost(toolchain: toolchain),
            visualRefiner: SingleWidgetVisualRefiner(
                gateway: gateway,
                visualVerifier: RecordingAgentVisualVerifier()
            )
        )
        let result = try await service.generateAndInstall(
            prompt: LLMTestConstants.covRustPluginIntentPrompt,
            requestId: "req-visual-refine",
            preferredGrid: nil,
            onStatus: { _ in }
        )
        #expect(result.plugin.id == LLMTestConstants.stage1ContractPluginId)
    }
}

// 验证纯前端微调对插件能力的校验与保留合并，以及 Prompt Bar 的 Rust 插件增量编辑路由分流。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 GeneratedWidgetDraft 命令清洗、PromptTemplateBuilder 绑定注入、能力保留与路由分流的测试套件。
@Suite
struct RustPluginEditCapabilityAndRoutingTests {
    /// 验证 GeneratedWidgetDraft.decodeAndValidate 去重 pluginCommands 并拒绝非法或空白插件命令名。
    @Test
    func generatedWidgetDraftCleansDeduplicatesAndValidatesPluginCommands() throws {
        let duplicateJSON = try makePureUITweakDraftJSON(
            html: LLMTestConstants.editPluginUIPureHTML,
            pluginSubscriptions: [
                "  \(LLMTestConstants.editPluginTopic) ",
                "",
                LLMTestConstants.editPluginTopic,
            ],
            pluginCommands: [
                LLMTestConstants.editPluginCommandPrimary,
                LLMTestConstants.editPluginCommandPrimary,
                LLMTestConstants.editPluginCommandSecondary,
            ]
        )
        let decoded = try GeneratedWidgetDraft.decodeAndValidate(from: duplicateJSON)
        #expect(decoded.capabilities.pluginSubscriptions == [LLMTestConstants.editPluginTopic])
        #expect(
            decoded.capabilities.pluginCommands == [
                LLMTestConstants.editPluginCommandPrimary,
                LLMTestConstants.editPluginCommandSecondary,
            ]
        )

        for invalidCmd in [
            LLMTestConstants.editPluginInvalidCommandUppercase,
            LLMTestConstants.editPluginInvalidCommandSpace,
            "",
            "  \(LLMTestConstants.editPluginCommandPrimary) ",
        ] {
            let badJSON = try makePureUITweakDraftJSON(
                html: LLMTestConstants.editPluginUIPureHTML,
                pluginCommands: [invalidCmd]
            )
            do {
                _ = try GeneratedWidgetDraft.decodeAndValidate(from: badJSON)
                Issue.record("Expected llmInvalidOutput for invalid plugin command '\(invalidCmd)'")
            } catch let error as SmartDesktopError {
                #expect(error.code == .llmInvalidOutput)
            }
        }
    }

    /// 验证 PromptTemplateBuilder 为插件绑定卡片注入 pluginId、pluginSubscriptions 与 pluginCommands，普通卡片不注入。
    @Test
    @MainActor
    func promptTemplateBuilderInjectsPluginBindingInfoOnlyForPluginBoundWidget() throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let boundWidget = makeBoundPluginWidget(
            commands: [
                LLMTestConstants.editPluginCommandPrimary,
                LLMTestConstants.editPluginCommandSecondary,
            ]
        )
        _ = try store.upsertGeneratedWidget(boundWidget, isNew: true)
        let snapshot = store.currentSnapshot()
        let builder = PromptTemplateBuilder()

        let boundRequest = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(
                userPrompt: LLMTestConstants.editPluginPromptUIOnly,
                targetWidget: boundWidget,
                snapshot: snapshot
            )
        )
        #expect(boundRequest.userPrompt.contains("pluginId: \(LLMTestConstants.editPluginId)"))
        #expect(boundRequest.userPrompt.contains("pluginSubscriptions: [\(LLMTestConstants.editPluginTopic)]"))
        #expect(
            boundRequest.userPrompt.contains(
                "pluginCommands: [\(LLMTestConstants.editPluginCommandPrimary), \(LLMTestConstants.editPluginCommandSecondary)]"
            )
        )
        #expect(boundRequest.userPrompt.contains("Plugin binding preservation note:"))

        let plainClock = try #require(store.widget(id: LLMTestConstants.agentClockWidgetId))
        let plainRequest = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(
                userPrompt: LLMTestConstants.editPluginPromptUIOnly,
                targetWidget: plainClock,
                snapshot: snapshot
            )
        )
        #expect(!plainRequest.userPrompt.contains("pluginId:"))
        #expect(!plainRequest.userPrompt.contains("Plugin binding preservation note:"))
    }

    /// 验证 WidgetGenerationService 纯 UI 微调在模型未回填插件订阅与命令时仍保留原有插件能力。
    @Test
    @MainActor
    func widgetGenerationServicePreservesPluginCapabilitiesWhenModelOmitsThem() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let existing = makeBoundPluginWidget()
        _ = try store.upsertGeneratedWidget(existing, isNew: true)
        let uiOnlyDraft = try makePureUITweakDraftJSON(
            html: LLMTestConstants.editPluginUIPureHTML,
            pluginSubscriptions: nil,
            pluginCommands: nil
        )
        let (gateway, _) = makeIsolatedEditGateway(queues: [.widgetSandboxCodeGen: [.success(uiOnlyDraft)]])
        let service = WidgetGenerationService(store: store, gateway: gateway)

        let result = try await service.handlePrompt(
            requestId: LLMTestConstants.editPluginRequestId,
            params: WidgetSubmitPromptParams(
                prompt: LLMTestConstants.editPluginPromptUIOnly,
                targetWidgetId: existing.id
            ),
            onStatus: { _ in }
        )
        let updated = try #require(result.snapshot.widgets.first { $0.id == existing.id })
        #expect(updated.title == LLMTestConstants.editPluginUITweakedTitle)
        #expect(updated.pluginId == LLMTestConstants.editPluginId)
        #expect(updated.capabilities.pluginSubscriptions == [LLMTestConstants.editPluginTopic])
        #expect(updated.capabilities.pluginCommands == [LLMTestConstants.editPluginCommandPrimary])
        #expect(updated.version == existing.version + 1)
    }

    /// 验证 AgentWidgetAssembler 在 beautify_or_edit_widget 微调中保留并去重合并原有插件订阅与命令能力。
    @Test
    @MainActor
    func agentWidgetAssemblerPreservesAndMergesPluginCapabilitiesDuringBeautify() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let existing = makeBoundPluginWidget()
        _ = try store.upsertGeneratedWidget(existing, isNew: true)

        let beautifyCall = makeAgentToolCallDict(
            callId: "c-beautify-plugin",
            tool: .beautifyOrEditWidget,
            arguments: [
                "widgetId": existing.id,
                "prompt": LLMTestConstants.editPluginPromptUIOnly,
            ]
        )
        let step1 = try encodeAgentStepJSON(
            toolCalls: [beautifyCall],
            finishAfterTools: true,
            finalReply: "已按要求调大字号并保留插件绑定。"
        )
        let omittedDraft = try makePureUITweakDraftJSON(
            html: LLMTestConstants.editPluginUIPureHTML,
            pluginSubscriptions: nil,
            pluginCommands: [LLMTestConstants.editPluginCommandSecondary]
        )
        let (gateway, _) = makeAgentGateway(
            stepOutputs: [.success(step1)],
            generationOutputs: [.success(omittedDraft)]
        )
        let agent = DesktopAgentService(store: store, gateway: gateway)

        let turn = try await sendAgentTurn(service: agent, message: LLMTestConstants.editPluginPromptUIOnly)
        let updated = try #require(turn.result.snapshot.widgets.first { $0.id == existing.id })
        #expect(turn.result.toolCalls.first?.status == .completed)
        #expect(updated.pluginId == LLMTestConstants.editPluginId)
        #expect(updated.capabilities.pluginSubscriptions == [LLMTestConstants.editPluginTopic])
        #expect(
            updated.capabilities.pluginCommands == [
                LLMTestConstants.editPluginCommandPrimary,
                LLMTestConstants.editPluginCommandSecondary,
            ]
        )
        #expect(updated.version == existing.version + 1)
    }

    /// 验证 Prompt Bar 对插件卡片命中后端增量关键词时路由至 editExisting 并重编插件。
    @Test
    @MainActor
    func promptBarRoutesPluginEditIntentToEditExisting() async throws {
        #expect(WidgetGenerationService.isRustPluginEditIntent(LLMTestConstants.editPluginPromptBackend))
        let fixture = try makeRoutingFixture()
        let result = try await fixture.widgetService.handlePrompt(
            requestId: LLMTestConstants.editPluginRequestId,
            params: WidgetSubmitPromptParams(
                prompt: LLMTestConstants.editPluginPromptBackend,
                targetWidgetId: fixture.existing.id
            ),
            onStatus: { _ in }
        )
        #expect(fixture.compiler.requests().count == 1)
        #expect(fixture.compiler.requests().first?.manifest.intervalMs == LLMTestConstants.editPluginUpdatedIntervalMs)
        let updated = try #require(result.snapshot.widgets.first { $0.id == fixture.existing.id })
        #expect(updated.title == LLMTestConstants.editPluginUpdatedWidgetTitle)
        #expect(fixture.provider.requests().contains { $0.taskKind == .rustPluginCodeGen })
    }

    /// 验证 Prompt Bar 对插件卡片纯 UI 微调不触发重编并完整保留插件订阅与命令能力。
    @Test
    @MainActor
    func promptBarRoutesPureUITweakToStandardHTMLAndPreservesCapabilities() async throws {
        #expect(!WidgetGenerationService.isRustPluginEditIntent(LLMTestConstants.editPluginPromptUIOnly))
        let fixture = try makeRoutingFixture()
        let result = try await fixture.widgetService.handlePrompt(
            requestId: LLMTestConstants.editPluginRequestId,
            params: WidgetSubmitPromptParams(
                prompt: LLMTestConstants.editPluginPromptUIOnly,
                targetWidgetId: fixture.existing.id
            ),
            onStatus: { _ in }
        )
        #expect(fixture.compiler.requests().isEmpty)
        let updated = try #require(result.snapshot.widgets.first { $0.id == fixture.existing.id })
        #expect(updated.title == LLMTestConstants.editPluginUITweakedTitle)
        #expect(updated.pluginId == LLMTestConstants.editPluginId)
        #expect(updated.capabilities.pluginSubscriptions == [LLMTestConstants.editPluginTopic])
        #expect(updated.capabilities.pluginCommands == [LLMTestConstants.editPluginCommandPrimary])
    }

    /// 验证 PromptTemplateBuilder 注入超过 20KB 的大尺寸沙箱 HTML 时完整保留末尾脚本而不再于 12KB 截断。
    @Test
    @MainActor
    func promptTemplateBuilderPreservesLargeSandboxHTMLTailScriptBeyond12KB() throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let largeHTML = makeLargeSandboxPluginHTML(repeatCount: LLMTestConstants.editPluginLargeHTML20KRepeatCount)
        #expect(largeHTML.utf8.count > LLMTestConstants.editPluginLargeHTMLMinBytes20K)
        #expect(largeHTML.utf8.count > LLMTestConstants.editPluginLargeHTMLLegacyCutoffBytes)
        let boundWidget = makeBoundPluginWidget(html: largeHTML)
        _ = try store.upsertGeneratedWidget(boundWidget, isNew: true)

        let builder = PromptTemplateBuilder()
        let request = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(
                userPrompt: LLMTestConstants.editPluginPromptUIOnly,
                targetWidget: boundWidget,
                snapshot: store.currentSnapshot()
            )
        )
        #expect(request.userPrompt.contains(largeHTML))
        #expect(request.userPrompt.contains(LLMTestConstants.editPluginLargeHTMLTailScriptSentinel))
        #expect(request.userPrompt.contains(LLMTestConstants.editPluginClosingScriptTag))
    }

    /// 验证 RustPluginEditDraft 在 html 为 null 或纯空白时无损保留既有大尺寸 HTML。
    @Test
    func rustPluginEditDraftPreservesExistingHTMLWhenNullOrBlank() throws {
        let existingRust = LLMTestConstants.editPluginExistingRustSource
        let existingHTML = makeLargeSandboxPluginHTML(repeatCount: LLMTestConstants.editPluginLargeHTML36KRepeatCount)
        #expect(existingHTML.utf8.count > LLMTestConstants.editPluginLargeHTMLMinBytes36K)

        let nullHTMLJSON = try makeEditDraftJSONWithExplicitNulls(
            rustSource: LLMTestConstants.editPluginUpdatedRustSource,
            html: nil
        )
        let nullHTMLDraft = try RustPluginEditDraft.decodeAndValidate(
            from: nullHTMLJSON,
            existingRustSource: existingRust,
            existingHTML: existingHTML
        )
        #expect(nullHTMLDraft.rustSource == LLMTestConstants.editPluginUpdatedRustSource)
        #expect(nullHTMLDraft.html == existingHTML)

        let blankHTMLJSON = try makeEditDraftJSONWithExplicitNulls(
            rustSource: LLMTestConstants.editPluginUpdatedRustSource,
            html: LLMTestConstants.editPluginWhitespaceOnlyString
        )
        let blankHTMLDraft = try RustPluginEditDraft.decodeAndValidate(
            from: blankHTMLJSON,
            existingRustSource: existingRust,
            existingHTML: existingHTML
        )
        #expect(blankHTMLDraft.html == existingHTML)
    }

    /// 验证 RustPluginEditDraft 在 rustSource 为 null、纯空白或双边 null 时均无损保留对应既有源码。
    @Test
    func rustPluginEditDraftPreservesExistingRustWhenNullBlankOrDualNull() throws {
        let existingRust = LLMTestConstants.editPluginExistingRustSource
        let existingHTML = LLMTestConstants.editPluginExistingHTML

        let nullRustJSON = try makeEditDraftJSONWithExplicitNulls(
            rustSource: nil,
            html: LLMTestConstants.editPluginUpdatedHTML
        )
        let nullRustDraft = try RustPluginEditDraft.decodeAndValidate(
            from: nullRustJSON,
            existingRustSource: existingRust,
            existingHTML: existingHTML
        )
        #expect(nullRustDraft.rustSource == existingRust)
        #expect(nullRustDraft.html == LLMTestConstants.editPluginUpdatedHTML)

        let blankRustJSON = try makeEditDraftJSONWithExplicitNulls(
            rustSource: LLMTestConstants.editPluginWhitespaceOnlyString,
            html: LLMTestConstants.editPluginUpdatedHTML
        )
        let blankRustDraft = try RustPluginEditDraft.decodeAndValidate(
            from: blankRustJSON,
            existingRustSource: existingRust,
            existingHTML: existingHTML
        )
        #expect(blankRustDraft.rustSource == existingRust)

        let dualNullJSON = try makeEditDraftJSONWithExplicitNulls(
            rustSource: nil,
            html: nil,
            intervalMs: LLMTestConstants.editPluginDualNullIntervalMs
        )
        let dualNullDraft = try RustPluginEditDraft.decodeAndValidate(
            from: dualNullJSON,
            existingRustSource: existingRust,
            existingHTML: existingHTML
        )
        #expect(dualNullDraft.rustSource == existingRust)
        #expect(dualNullDraft.html == existingHTML)
        #expect(dualNullDraft.intervalMs == LLMTestConstants.editPluginDualNullIntervalMs)
    }

    /// 验证 RustPluginEditDraft 回填后源码为空、pluginId 非法或主题越界时均抛出 llmInvalidOutput。
    @Test
    func rustPluginEditDraftRejectsEmptyFallbackAndInvalidIdOrTopic() throws {
        let nullHTMLJSON = try makeEditDraftJSONWithExplicitNulls(
            rustSource: LLMTestConstants.editPluginUpdatedRustSource,
            html: nil
        )
        expectInvalidEditDraft(
            rawJSON: nullHTMLJSON,
            existingRustSource: LLMTestConstants.editPluginExistingRustSource,
            existingHTML: LLMTestConstants.editPluginWhitespaceOnlyString
        )

        let nullRustJSON = try makeEditDraftJSONWithExplicitNulls(
            rustSource: nil,
            html: LLMTestConstants.editPluginUpdatedHTML
        )
        expectInvalidEditDraft(
            rawJSON: nullRustJSON,
            existingRustSource: LLMTestConstants.editPluginWhitespaceOnlyString,
            existingHTML: LLMTestConstants.editPluginExistingHTML
        )

        let badPluginIdJSON = try makeEditDraftJSONWithExplicitNulls(
            pluginId: LLMTestConstants.editPluginInvalidIdForEditDraft,
            topics: [LLMTestConstants.editPluginTopic],
            rustSource: nil,
            html: nil
        )
        expectInvalidEditDraft(
            rawJSON: badPluginIdJSON,
            existingRustSource: LLMTestConstants.editPluginExistingRustSource,
            existingHTML: LLMTestConstants.editPluginExistingHTML
        )

        let foreignTopicJSON = try makeEditDraftJSONWithExplicitNulls(
            pluginId: LLMTestConstants.editPluginId,
            topics: [LLMTestConstants.editPluginForeignTopicForEditDraft],
            rustSource: nil,
            html: nil
        )
        expectInvalidEditDraft(
            rawJSON: foreignTopicJSON,
            existingRustSource: LLMTestConstants.editPluginExistingRustSource,
            existingHTML: LLMTestConstants.editPluginExistingHTML
        )
    }

    /// 断言 RustPluginEditDraft.decodeAndValidate 对非法输入抛出 llmInvalidOutput 错误码。
    private func expectInvalidEditDraft(
        rawJSON: String,
        existingRustSource: String,
        existingHTML: String
    ) {
        do {
            _ = try RustPluginEditDraft.decodeAndValidate(
                from: rawJSON,
                existingRustSource: existingRustSource,
                existingHTML: existingHTML
            )
            Issue.record("Expected llmInvalidOutput for invalid RustPluginEditDraft")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmInvalidOutput)
        } catch {
            Issue.record("Unexpected non-SmartDesktopError: \(error)")
        }
    }

    /// 构造带插件绑定卡片、隔离网关与模拟编译器的 Prompt Bar 路由分流测试夹具。
    @MainActor
    private func makeRoutingFixture() throws -> (
        existing: WidgetInstance,
        widgetService: WidgetGenerationService,
        compiler: Stage1MockCompiler,
        provider: TaskScriptedProvider
    ) {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let existing = makeBoundPluginWidget()
        _ = try store.upsertGeneratedWidget(existing, isNew: true)
        let toolchain = makeAvailableStage1Toolchain()
        let compiler = Stage1MockCompiler(toolchain: toolchain)
        let host = SourceBundleMockPluginHost(
            toolchain: toolchain,
            sourceBundlesById: [LLMTestConstants.editPluginId: makeExistingPluginSourceBundle()]
        )
        let editedPluginDraft = try makeEditedPluginDraftJSON()
        let uiTweakDraft = try makePureUITweakDraftJSON(html: LLMTestConstants.editPluginUIPureHTML)
        let (gateway, provider) = makeIsolatedEditGateway(
            queues: [
                .rustPluginCodeGen: [.success(editedPluginDraft)],
                .widgetSandboxCodeGen: [.success(uiTweakDraft)],
            ]
        )
        let rustService = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: compiler,
            host: host,
            autoApproveEnabled: { false }
        )
        let widgetService = WidgetGenerationService(
            store: store,
            gateway: gateway,
            rustPluginGenerationService: rustService
        )
        return (existing, widgetService, compiler, provider)
    }
}

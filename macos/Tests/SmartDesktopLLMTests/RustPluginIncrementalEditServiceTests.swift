// 验证 RustPluginGenerationService.editExisting 提示词注入、锁 ID 审计纠错、编译修复、原地保留与异常边界。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 RustPluginGenerationService.editExisting 增量编辑全链路与五类异常边界的测试套件。
@Suite
struct RustPluginIncrementalEditServiceTests {
    /// 验证 editExisting 注入锁定 pluginId、带行号既有 main.rs、manifest 与 sandboxHtml，且原地更新完整保留既有字段。
    @Test
    @MainActor
    func editExistingInjectsExistingContextAndPreservesWidgetIdentityAndState() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let seededWidget = makeBoundPluginWidget(locked: false)
        _ = try store.upsertGeneratedWidget(seededWidget, isNew: true)
        _ = try store.setLocked(widgetId: seededWidget.id, locked: true)
        let original = try #require(store.widget(id: seededWidget.id))
        #expect(original.locked == true)

        let toolchain = makeAvailableStage1Toolchain()
        let compiler = Stage1MockCompiler(toolchain: toolchain)
        let host = SourceBundleMockPluginHost(
            toolchain: toolchain,
            sourceBundlesById: [LLMTestConstants.editPluginId: makeExistingPluginSourceBundle()]
        )
        let editedDraft = try makeEditedPluginDraftJSON()
        let (gateway, provider) = makeIsolatedEditGateway(
            queues: [.rustPluginCodeGen: [.success(editedDraft)]]
        )
        let service = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: compiler,
            host: host,
            redactor: PrivacyRedactor(homeDirectoryPath: LLMTestConstants.editPluginSensitiveHomeDir),
            autoApproveEnabled: { false }
        )

        let result = try await service.editExisting(
            widgetId: original.id,
            prompt: LLMTestConstants.editPluginPromptBackend
        )
        let sentRequest = try #require(provider.requests().first)
        #expect(sentRequest.systemPrompt == LLMConstants.rustPluginEditSystemPrompt)
        #expect(sentRequest.userPrompt.contains("LOCKED pluginId (MUST remain unchanged): \(LLMTestConstants.editPluginId)"))
        #expect(sentRequest.userPrompt.contains("1 | use sd_plugin_sdk"))
        #expect(sentRequest.userPrompt.contains("- intervalMs: \(LLMTestConstants.editPluginIntervalMs)"))
        #expect(sentRequest.userPrompt.contains(LLMTestConstants.editPluginExistingHTML))
        #expect(!sentRequest.userPrompt.contains(LLMTestConstants.editPluginSensitiveHomeDir))

        #expect(result.widget.id == original.id)
        #expect(result.widget.grid == original.grid)
        #expect(result.widget.locked == original.locked)
        #expect(result.widget.appearance == original.appearance)
        #expect(result.widget.state == original.state)
        #expect(result.widget.createdAt == original.createdAt)
        #expect(result.widget.pluginId == original.pluginId)
        #expect(result.widget.version == original.version + 1)
        #expect(result.widget.title == LLMTestConstants.editPluginUpdatedWidgetTitle)
    }

    /// 验证模型擅自篡改 pluginId 时首轮触发审计纠错并在次轮成功，超限重试抛出 pluginAuditFailed。
    @Test
    @MainActor
    func editExistingRejectsTamperedPluginIdRecoversOnRetryAndThrowsWhenExhausted() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let original = makeBoundPluginWidget()
        _ = try store.upsertGeneratedWidget(original, isNew: true)

        let tamperedDraft = try makeEditedPluginDraftJSON(pluginId: LLMTestConstants.editPluginTamperedId)
        let validDraft = try makeEditedPluginDraftJSON(pluginId: LLMTestConstants.editPluginId)
        let toolchain = makeAvailableStage1Toolchain()
        let host = SourceBundleMockPluginHost(
            toolchain: toolchain,
            sourceBundlesById: [LLMTestConstants.editPluginId: makeExistingPluginSourceBundle()]
        )

        let (retryGateway, retryProvider) = makeIsolatedEditGateway(
            queues: [.rustPluginCodeGen: [.success(tamperedDraft), .success(validDraft)]]
        )
        let retryService = RustPluginGenerationService(
            store: store,
            gateway: retryGateway,
            compiler: Stage1MockCompiler(toolchain: toolchain),
            host: host,
            maxAuditRetries: 1
        )
        let recovered = try await retryService.editExisting(
            widgetId: original.id,
            prompt: LLMTestConstants.editPluginPromptBackend
        )
        #expect(recovered.plugin.id == LLMTestConstants.editPluginId)
        #expect(retryProvider.requests().count == 2)
        #expect(retryProvider.requests()[1].userPrompt.contains("Locked pluginId violation"))

        let (failGateway, _) = makeIsolatedEditGateway(
            queues: [.rustPluginCodeGen: [.success(tamperedDraft), .success(tamperedDraft)]]
        )
        let failService = RustPluginGenerationService(
            store: store,
            gateway: failGateway,
            compiler: Stage1MockCompiler(toolchain: toolchain),
            host: host,
            maxAuditRetries: 1
        )
        await expectEditErrorCode(
            service: failService,
            widgetId: original.id,
            expectedCode: .pluginAuditFailed
        )
    }

    /// 验证增量修改首次编译失败触发仅修 Rust 源码的 repairRustSourceOnly 闭环并在次轮编译通过。
    @Test
    @MainActor
    func editExistingTriggersRustOnlyCompileRepairLoopOnCompileFailure() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let original = makeBoundPluginWidget()
        _ = try store.upsertGeneratedWidget(original, isNew: true)

        let toolchain = makeAvailableStage1Toolchain()
        let compiler = Stage1MockCompiler(
            toolchain: toolchain,
            outcomes: [
                .failure(.pluginCompileFailed(LLMTestConstants.stage1RustcJSONCompileError)),
                .success(()),
            ]
        )
        let host = SourceBundleMockPluginHost(
            toolchain: toolchain,
            sourceBundlesById: [LLMTestConstants.editPluginId: makeExistingPluginSourceBundle()]
        )
        let initialDraft = try makeEditedPluginDraftJSON()
        let repairDraft = try makeStage1RustRepairDraftJSON(rustSource: LLMTestConstants.editPluginRepairedRustSource)
        let (gateway, provider) = makeIsolatedEditGateway(
            queues: [.rustPluginCodeGen: [.success(initialDraft), .success(repairDraft)]]
        )
        let service = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: compiler,
            host: host,
            autoApproveEnabled: { true }
        )

        let result = try await service.editExisting(
            widgetId: original.id,
            prompt: LLMTestConstants.editPluginPromptBackend
        )
        #expect(compiler.requests().count == 2)
        #expect(compiler.requests()[1].rustSource == LLMTestConstants.editPluginRepairedRustSource)
        #expect(provider.requests().count == 2)
        #expect(provider.requests()[1].systemPrompt == LLMConstants.rustSourceRepairSystemPrompt)
        #expect(result.widget.sandbox?.html == LLMTestConstants.editPluginUpdatedHTML)
        #expect(result.autoApproved)
    }

    /// 验证 editExisting 注入 36KB 大尺寸沙箱 HTML 时完整保留末尾脚本而不再于 12KB 截断且携带增量编辑 Schema。
    @Test
    @MainActor
    func editExistingPreservesLarge36KBHTMLTailScriptInPrompt() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let largeHTML = makeLargeSandboxPluginHTML(repeatCount: LLMTestConstants.editPluginLargeHTML36KRepeatCount)
        #expect(largeHTML.utf8.count > LLMTestConstants.editPluginLargeHTMLMinBytes36K)
        #expect(largeHTML.utf8.count > LLMTestConstants.editPluginLargeHTMLLegacyCutoffBytes)
        let original = makeBoundPluginWidget(html: largeHTML)
        _ = try store.upsertGeneratedWidget(original, isNew: true)

        let toolchain = makeAvailableStage1Toolchain()
        let compiler = Stage1MockCompiler(toolchain: toolchain)
        let host = SourceBundleMockPluginHost(
            toolchain: toolchain,
            sourceBundlesById: [LLMTestConstants.editPluginId: makeExistingPluginSourceBundle()]
        )
        let unilateralDraft = try makeEditDraftJSONWithExplicitNulls(
            rustSource: LLMTestConstants.editPluginUpdatedRustSource,
            html: nil,
            intervalMs: LLMTestConstants.editPluginUnilateralRustOnlyIntervalMs
        )
        let (gateway, provider) = makeIsolatedEditGateway(
            queues: [.rustPluginCodeGen: [.success(unilateralDraft)]]
        )
        let service = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: compiler,
            host: host,
            autoApproveEnabled: { false }
        )

        let result = try await service.editExisting(
            widgetId: original.id,
            prompt: LLMTestConstants.editPluginPromptBackend
        )
        let sentRequest = try #require(provider.requests().first)
        #expect(sentRequest.jsonSchema == LLMConstants.rustPluginEditJSONSchema)
        #expect(sentRequest.userPrompt.contains(largeHTML))
        #expect(sentRequest.userPrompt.contains(LLMTestConstants.editPluginLargeHTMLTailScriptSentinel))
        #expect(sentRequest.userPrompt.contains(LLMTestConstants.editPluginClosingScriptTag))
        #expect(result.widget.sandbox?.html == largeHTML)
    }

    /// 验证本地自定义元数据插件经 html 为 null 单边编辑及首次编译失败自愈后完整保留清单元数据与 36KB 原样 HTML。
    @Test
    @MainActor
    func editExistingPreservesCustomManifestMetadataAnd36KBHTMLAcrossRepairLoop() async throws {
        let fixture = try makeCustomMetadataRepairEditFixture()
        let result = try await fixture.service.editExisting(
            widgetId: fixture.widgetId,
            prompt: LLMTestConstants.editPluginPromptBackend
        )
        #expect(fixture.provider.requests().count == 2)
        #expect(fixture.provider.requests()[1].systemPrompt == LLMConstants.rustSourceRepairSystemPrompt)
        #expect(fixture.compiler.requests().count == 2)
        for request in fixture.compiler.requests() {
            assertPreservedCustomManifest(request.manifest, expectedConfigSchema: fixture.configSchema)
        }
        let registeredManifest = try #require(await fixture.host.registeredManifests.last)
        assertPreservedCustomManifest(registeredManifest, expectedConfigSchema: fixture.configSchema)
        #expect(result.plugin.source == .local)
        #expect(result.plugin.version == LLMTestConstants.editPluginCustomVersion)
        #expect(result.widget.sandbox?.html == fixture.largeHTML)
    }

    /// 构造携带本地来源、原生引擎、自定义版本、非空配置规格、36KB HTML 与首轮编译失败自愈队列的测试夹具。
    @MainActor
    private func makeCustomMetadataRepairEditFixture() throws -> (
        widgetId: String,
        largeHTML: String,
        configSchema: [PluginFieldSpec],
        compiler: Stage1MockCompiler,
        host: SourceBundleMockPluginHost,
        provider: TaskScriptedProvider,
        service: RustPluginGenerationService
    ) {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let largeHTML = makeLargeSandboxPluginHTML(repeatCount: LLMTestConstants.editPluginLargeHTML36KRepeatCount)
        let configSchema = makeCustomPluginConfigSchema()
        let original = makeBoundPluginWidget(html: largeHTML)
        _ = try store.upsertGeneratedWidget(original, isNew: true)

        let toolchain = makeAvailableStage1Toolchain()
        let compiler = Stage1MockCompiler(
            toolchain: toolchain,
            outcomes: [.failure(.pluginCompileFailed(LLMTestConstants.stage1RustcJSONCompileError)), .success(())]
        )
        let customBundle = makeExistingPluginSourceBundle(
            source: .local,
            version: LLMTestConstants.editPluginCustomVersion,
            configSchema: configSchema,
            executionEngine: .native
        )
        let host = SourceBundleMockPluginHost(
            toolchain: toolchain,
            sourceBundlesById: [LLMTestConstants.editPluginId: customBundle]
        )
        let unilateralDraft = try makeEditDraftJSONWithExplicitNulls(
            rustSource: LLMTestConstants.editPluginUpdatedRustSource,
            html: nil,
            intervalMs: LLMTestConstants.editPluginUnilateralRustOnlyIntervalMs
        )
        let repairDraft = try makeStage1RustRepairDraftJSON(rustSource: LLMTestConstants.editPluginRepairedRustSource)
        let (gateway, provider) = makeIsolatedEditGateway(
            queues: [.rustPluginCodeGen: [.success(unilateralDraft), .success(repairDraft)]]
        )
        let service = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: compiler,
            host: host,
            autoApproveEnabled: { true }
        )
        return (original.id, largeHTML, configSchema, compiler, host, provider, service)
    }

    /// 断言增量编辑与编译自愈产出的插件清单完整保留本地来源、原生引擎、自定义版本、配置规格与更新后采样周期。
    private func assertPreservedCustomManifest(
        _ manifest: RustPluginManifest,
        expectedConfigSchema: [PluginFieldSpec]
    ) {
        #expect(manifest.source == .local)
        #expect(manifest.executionEngine == .native)
        #expect(manifest.version == LLMTestConstants.editPluginCustomVersion)
        #expect(manifest.configSchema == expectedConfigSchema)
        #expect(manifest.intervalMs == LLMTestConstants.editPluginUnilateralRustOnlyIntervalMs)
    }

    /// 验证工具链缺失时立即抛出 rustToolchainMissing 且不触发模型调用。
    @Test
    @MainActor
    func editExistingFailsFastWhenToolchainMissing() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let boundWidget = makeBoundPluginWidget()
        _ = try store.upsertGeneratedWidget(boundWidget, isNew: true)

        let missingToolchain = RustToolchainStatus.unavailable(checkedAt: LLMTestConstants.rustPluginClockMs)
        let (emptyGateway, emptyProvider) = makeIsolatedEditGateway(queues: [:])
        let missingToolService = RustPluginGenerationService(
            store: store,
            gateway: emptyGateway,
            compiler: Stage1MockCompiler(toolchain: missingToolchain),
            host: SourceBundleMockPluginHost(toolchain: missingToolchain)
        )
        await expectEditErrorCode(
            service: missingToolService,
            widgetId: boundWidget.id,
            expectedCode: .rustToolchainMissing
        )
        #expect(emptyProvider.requests().isEmpty)
    }

    /// 验证组件不存在、非插件组件、磁盘源码缺失与 Cargo 多文件插件四类前置校验异常边界。
    @Test
    @MainActor
    func editExistingEnforcesWidgetPluginSourceAndCargoBoundaries() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: true)
        let boundWidget = makeBoundPluginWidget()
        let cargoWidget = makeBoundPluginWidget(
            id: LLMTestConstants.editPluginCargoWidgetId,
            pluginId: LLMTestConstants.editPluginCargoId
        )
        _ = try store.upsertGeneratedWidget(boundWidget, isNew: true)
        _ = try store.upsertGeneratedWidget(cargoWidget, isNew: true)

        let availToolchain = makeAvailableStage1Toolchain()
        let (emptyGateway, _) = makeIsolatedEditGateway(queues: [:])
        let cargoBundle = makeExistingPluginSourceBundle(
            pluginId: LLMTestConstants.editPluginCargoId,
            buildKind: .cargo
        )
        let boundaryService = RustPluginGenerationService(
            store: store,
            gateway: emptyGateway,
            compiler: Stage1MockCompiler(toolchain: availToolchain),
            host: SourceBundleMockPluginHost(
                toolchain: availToolchain,
                sourceBundlesById: [LLMTestConstants.editPluginCargoId: cargoBundle]
            )
        )
        await expectEditErrorCode(
            service: boundaryService,
            widgetId: LLMTestConstants.editPluginMissingWidgetId,
            expectedCode: .widgetNotFound
        )
        await expectEditErrorCode(
            service: boundaryService,
            widgetId: LLMTestConstants.agentClockWidgetId,
            expectedCode: .invalidParams
        )
        await expectEditErrorCode(
            service: boundaryService,
            widgetId: boundWidget.id,
            expectedCode: .pluginNotFound
        )
        await expectEditErrorCode(
            service: boundaryService,
            widgetId: cargoWidget.id,
            expectedCode: .invalidParams
        )
    }

    /// 断言 editExisting 对指定组件抛出目标领域错误码。
    private func expectEditErrorCode(
        service: RustPluginGenerationService,
        widgetId: String,
        expectedCode: BridgeErrorCode
    ) async {
        do {
            _ = try await service.editExisting(
                widgetId: widgetId,
                prompt: LLMTestConstants.editPluginPromptBackend
            )
            Issue.record("Expected error code \(expectedCode.rawValue) for widget \(widgetId)")
        } catch let error as SmartDesktopError {
            #expect(error.code == expectedCode)
        } catch {
            Issue.record("Unexpected non-SmartDesktopError: \(error)")
        }
    }
}

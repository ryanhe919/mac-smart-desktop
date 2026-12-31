// 验证 L1 分任务推理力度、四通道分档温度、pluginSubscriptions 保真去重与沙箱优先全视野提示词。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 记录发送给凭据存储的模拟 Gemini 密钥实现。
private struct StaticGeminiKeyStore: CredentialStoring {
    let apiKey: String

    /// 返回测试注入的固定模拟 API Key。
    func loadAPIKey(for _: String) throws -> String? {
        apiKey
    }

    /// 单元测试桩忽略密钥写入操作。
    func saveAPIKey(_: String, for _: String) throws {}

    /// 单元测试桩忽略密钥删除操作。
    func deleteAPIKey(for _: String) throws {}
}

/// 覆盖 CLI 分档推理力度、HTTP 通道分档温度、草稿插件订阅保真与 PromptTemplateBuilder 升级的测试套件。
@Suite
struct CreativeRoutingAndPromptUpgradeTests {
    /// 验证 CodexCLIProvider 对高创意任务传 medium、对轻量确定性任务传 low 推理力度档位。
    @Test
    func codexCLIProviderSelectsTieredEffortAcrossAllTaskKinds() async throws {
        let taskCases: [(kind: LLMTaskKind, expectedEffort: String)] = [
            (.widgetSandboxCodeGen, LLMConstants.codexEffortMedium),
            (.rustPluginCodeGen, LLMConstants.codexEffortMedium),
            (.agentStep, LLMConstants.codexEffortMedium),
            (.contextSummarize, LLMConstants.codexEffortLow),
            (.layoutPlan, LLMConstants.codexEffortLow),
            (.widgetSchemaGen, LLMConstants.codexEffortLow),
            (.visualReview, LLMConstants.codexEffortLow),
            (.wallpaperImageGen, LLMConstants.codexEffortLow),
        ]
        let runner = MultimodalProcessRunner { args, _ in
            if let outIdx = args.firstIndex(of: LLMConstants.codexFlagOutputFile),
               args.indices.contains(outIdx + 1) {
                try Data(LLMTestConstants.codexOutputFilePayload.utf8).write(
                    to: URL(fileURLWithPath: args[outIdx + 1])
                )
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let locator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) {
            $0 == LLMTestConstants.fakeCodexBinaryPath
        }
        let provider = CodexCLIProvider(processRunner: runner, binaryLocator: locator)

        for entry in taskCases {
            let req = makeRequest(taskKind: entry.kind)
            _ = try await provider.complete(req)
            let args = try #require(runner.calls().last?.arguments)
            let effortIdx = try #require(args.firstIndex(of: LLMConstants.codexFlagEffort))
            #expect(args[effortIdx + 1] == entry.expectedEffort)
        }
    }

    /// 验证 GeminiAPIProvider 与 LocalLLMProvider（Ollama 与 OpenAI 兼容）均按任务分档注入 0.55/0.35/0.20 温度。
    @Test
    func httpProvidersSendTieredTemperaturesByTaskKind() async throws {
        let cases: [(kind: LLMTaskKind, expectedTemp: Double)] = [
            (.widgetSandboxCodeGen, LLMTestConstants.creativeTempSandbox),
            (.rustPluginCodeGen, LLMTestConstants.creativeTempSandbox),
            (.agentStep, LLMTestConstants.creativeTempAgent),
            (.contextSummarize, LLMTestConstants.creativeTempAgent),
            (.layoutPlan, LLMTestConstants.creativeTempDeterministic),
            (.widgetSchemaGen, LLMTestConstants.creativeTempDeterministic),
            (.visualReview, LLMTestConstants.creativeTempDeterministic),
        ]

        try await assertGeminiTemperatures(cases: cases)
        try await assertOllamaTemperatures(cases: cases)
        try await assertOpenAITemperatures(cases: cases)
    }

    /// 验证 GeneratedWidgetDraft.decodeAndValidate 保留按序去重后的 pluginSubscriptions 并拦截非法插件主题。
    @Test
    func generatedWidgetDraftPreservesDeduplicatedPluginSubscriptionsAndRejectsInvalidTopics() throws {
        let validJSON = """
        {
          "title": "GPU 与容器监控",
          "renderMode": "sandbox",
          "sizeHint": "M",
          "capabilities": {
            "subscriptions": ["system.time", "system.time"],
            "pluginSubscriptions": [
              " \(LLMTestConstants.pluginSubValidTopicA) ",
              "\(LLMTestConstants.pluginSubValidTopicB)",
              "\(LLMTestConstants.pluginSubValidTopicA)"
            ],
            "actions": ["copy_text", "copy_text"],
            "storage": true
          },
          "spec": null,
          "sandboxHtml": "<div class=\\"sd-bento-tile\\">ok</div>",
          "rationale": "Combines plugin telemetry with time."
        }
        """
        let draft = try GeneratedWidgetDraft.decodeAndValidate(from: validJSON)
        #expect(draft.capabilities.subscriptions == [.systemTime])
        #expect(
            draft.capabilities.pluginSubscriptions == [
                LLMTestConstants.pluginSubValidTopicA,
                LLMTestConstants.pluginSubValidTopicB,
            ]
        )
        #expect(draft.capabilities.actions == [.copyText])
        #expect(draft.capabilities.storage == true)

        let invalidTopics = [
            LLMTestConstants.pluginSubInvalidPrefix,
            LLMTestConstants.pluginSubInvalidUppercase,
            LLMTestConstants.pluginSubInvalidTwoSegments,
        ]
        for badTopic in invalidTopics {
            let badJSON = """
            {
              "title": "非法插件订阅",
              "renderMode": "sandbox",
              "sizeHint": "S",
              "capabilities": {
                "subscriptions": [],
                "pluginSubscriptions": ["\(badTopic)"],
                "actions": [],
                "storage": false
              },
              "spec": null,
              "sandboxHtml": "<div>bad</div>",
              "rationale": "bad topic"
            }
            """
            #expect {
                _ = try GeneratedWidgetDraft.decodeAndValidate(from: badJSON)
            } throws: { error in
                (error as? SmartDesktopError)?.code == .llmInvalidOutput
            }
        }
    }

    /// 验证反转后的 inferTaskKind 默认走沙箱生成、显式模板/静态走 Schema、微调沙箱始终保持沙箱。
    @Test
    func promptTemplateBuilderInvertsTaskRoutingToPreferSandbox() {
        let builder = PromptTemplateBuilder()
        let existingSandbox = makeAgentClockWidget()

        #expect(builder.inferTaskKind(for: LLMTestConstants.inferCustomDashboardPrompt, targetWidget: nil) == .widgetSandboxCodeGen)
        #expect(builder.inferTaskKind(for: LLMTestConstants.inferTodoCheckinPrompt, targetWidget: nil) == .widgetSandboxCodeGen)
        #expect(builder.inferTaskKind(for: LLMTestConstants.inferExplicitBuiltinPrompt, targetWidget: nil) == .widgetSchemaGen)
        #expect(builder.inferTaskKind(for: LLMTestConstants.inferExplicitStaticBlocksPrompt, targetWidget: nil) == .widgetSchemaGen)
        #expect(builder.inferTaskKind(for: LLMTestConstants.schemaPromptText, targetWidget: nil) == .widgetSchemaGen)
        #expect(
            builder.inferTaskKind(
                for: LLMTestConstants.inferTweakSandboxWithStaticWord,
                targetWidget: existingSandbox
            ) == .widgetSandboxCodeGen
        )
        #expect(
            builder.inferTaskKind(
                for: LLMTestConstants.schemaPromptText,
                targetWidget: existingSandbox
            ) == .widgetSandboxCodeGen
        )
    }

    /// 验证 PromptTemplateBuilder 完整注入 SDK、6 信号契约、Chrome 标签、Rust 插件字段键、主题与脱敏记忆。
    @Test
    @MainActor
    func promptTemplateBuilderInjectsFullSDKSignalsChromePluginKeysThemeAndRedactedMemories() throws {
        let tz = try #require(TimeZone(identifier: LLMTestConstants.utcTimeZoneIdentifier))
        let service = try DesktopStateService(database: SQLiteDatabase.inMemory(), timeZoneProvider: { tz })
        let baseTs = LLMTestConstants.auditTimestampMs
        _ = service.updateChromeSignal([
            ChromeTabSignalItem(
                id: "tab-ok",
                title: LLMTestConstants.promptAllowedChromeTitle,
                url: LLMTestConstants.promptAllowedChromeURL,
                domain: LLMTestConstants.promptAllowedChromeDomain,
                projectId: nil,
                lastVisitedAt: baseTs
            ),
            ChromeTabSignalItem(
                id: "tab-blocked",
                title: LLMTestConstants.promptBlockedChromeTitle,
                url: LLMTestConstants.promptBlockedChromeURL,
                domain: LLMTestConstants.promptBlockedChromeDomain,
                projectId: nil,
                lastVisitedAt: baseTs
            ),
        ])
        let pluginSummary = makeSamplePluginSummary(timestampMs: baseTs)
        _ = service.updatePluginState(
            plugins: [pluginSummary],
            rustToolchain: RustToolchainStatus.unavailable(checkedAt: baseTs)
        )
        _ = service.updatePluginSignal(PluginSignalData(
            topic: LLMTestConstants.pluginSubValidTopicA,
            data: .object(["gpuWatts": .double(18.5), "tempC": .double(54.0)]),
            ts: baseTs
        ))

        let redactor = PrivacyRedactor(homeDirectoryPath: LLMTestConstants.fakeHomeDir)
        let builder = PromptTemplateBuilder(redactor: redactor)
        let memories = [
            UserMemoryItem(
                key: LLMTestConstants.promptMemorySecretKey,
                value: LLMTestConstants.promptMemorySecretValue,
                updatedAt: baseTs
            ),
        ]
        let req = builder.buildWidgetGenerationRequest(
            context: WidgetPromptContext(
                userPrompt: LLMTestConstants.inferCustomDashboardPrompt,
                snapshot: service.currentSnapshot(),
                userMemories: memories
            )
        )

        let requiredSystemMarkers = [
            "window.SmartDesktop.subscribe",
            "window.SmartDesktop.storage.get()",
            "window.SmartDesktop.storage.set",
            "window.SmartDesktop.action",
            "projects.recent",
            "ports.listening",
            "context.brief",
            "inbox.recent",
            "chrome.recent",
            "system.time",
            ".sd-btn-primary",
            ".sd-segmented",
            "sandboxHtml <= 16KB",
        ]
        for marker in requiredSystemMarkers {
            #expect(req.systemPrompt.contains(marker))
        }

        #expect(req.userPrompt.contains("Theme: appearance="))
        #expect(req.userPrompt.contains(LLMTestConstants.promptAllowedChromeTitle))
        #expect(!req.userPrompt.contains(LLMTestConstants.promptBlockedChromeTitle))
        #expect(req.userPrompt.contains("\(LLMTestConstants.pluginSubValidTopicA){gpuWatts,tempC}"))
        #expect(req.userPrompt.contains(LLMTestConstants.promptMemorySecretKey))
        #expect(req.userPrompt.contains(LLMTestConstants.promptMemoryExpectedRedacted))
        #expect(!req.userPrompt.contains(LLMTestConstants.fakeHomeDir))
        #expect(!req.userPrompt.contains(LLMTestConstants.sampleOpenAIKey))
    }

    /// 校验 GeminiAPIProvider 在不同任务档位请求体 generationConfig.temperature 数值精确匹配。
    private func assertGeminiTemperatures(cases: [(kind: LLMTaskKind, expectedTemp: Double)]) async throws {
        let transport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMTestConstants.httpStatusOK,
                data: Data(LLMTestConstants.geminiResponseJSON.utf8)
            )
        }
        let provider = GeminiAPIProvider(
            credentialStore: StaticGeminiKeyStore(apiKey: LLMTestConstants.sampleGeminiKey),
            transport: transport
        )
        for entry in cases {
            _ = try await provider.complete(makeRequest(taskKind: entry.kind))
            let body = try #require(transport.requests().last?.httpBody)
            let obj = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
            let genCfg = try #require(obj["generationConfig"] as? [String: Any])
            let temp = try #require(genCfg["temperature"] as? Double)
            #expect(abs(temp - entry.expectedTemp) < LLMTestConstants.creativeTempTolerance)
        }
    }

    /// 校验 LocalLLMProvider(.ollama) 在不同任务档位请求体 options.temperature 数值精确匹配。
    private func assertOllamaTemperatures(cases: [(kind: LLMTaskKind, expectedTemp: Double)]) async throws {
        let transport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMTestConstants.httpStatusOK,
                data: Data(LLMTestConstants.ollamaChatResponseJSON.utf8)
            )
        }
        let provider = LocalLLMProvider(
            protocolKind: .ollama,
            baseURL: LLMTestConstants.ollamaBaseURL,
            modelName: LLMTestConstants.ollamaModelName,
            transport: transport
        )
        for entry in cases {
            _ = try await provider.complete(makeRequest(taskKind: entry.kind))
            let body = try #require(transport.requests().last?.httpBody)
            let obj = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
            let options = try #require(obj["options"] as? [String: Any])
            let temp = try #require(options["temperature"] as? Double)
            #expect(abs(temp - entry.expectedTemp) < LLMTestConstants.creativeTempTolerance)
        }
    }

    /// 校验 LocalLLMProvider(.openAICompatible) 在不同任务档位请求体 temperature 数值精确匹配。
    private func assertOpenAITemperatures(cases: [(kind: LLMTaskKind, expectedTemp: Double)]) async throws {
        let transport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMTestConstants.httpStatusOK,
                data: Data(LLMTestConstants.openAIChatResponseJSON.utf8)
            )
        }
        let provider = LocalLLMProvider(
            protocolKind: .openAICompatible,
            baseURL: LLMTestConstants.openAIBaseURL,
            modelName: LLMTestConstants.openAIModelName,
            transport: transport
        )
        for entry in cases {
            _ = try await provider.complete(makeRequest(taskKind: entry.kind))
            let body = try #require(transport.requests().last?.httpBody)
            let obj = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
            let temp = try #require(obj["temperature"] as? Double)
            #expect(abs(temp - entry.expectedTemp) < LLMTestConstants.creativeTempTolerance)
        }
    }

    /// 构造标准测试 LLMRequest 对象。
    private func makeRequest(taskKind: LLMTaskKind) -> LLMRequest {
        LLMRequest(
            taskKind: taskKind,
            systemPrompt: LLMTestConstants.sampleSystemPrompt,
            userPrompt: LLMTestConstants.sampleUserPrompt,
            jsonSchema: LLMTestConstants.sampleJSONSchema,
            timeoutSeconds: LLMTestConstants.sampleTimeoutSeconds
        )
    }

    /// 构造用于上下文注入验证的已安装 Rust 插件摘要样本。
    private func makeSamplePluginSummary(timestampMs: Int64) -> RustPluginSummary {
        RustPluginSummary(
            id: LLMTestConstants.rustPluginId,
            name: LLMTestConstants.rustPluginName,
            description: LLMTestConstants.rustPluginDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [LLMTestConstants.pluginSubValidTopicA],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: LLMTestConstants.rustPluginIntervalMs,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: LLMTestConstants.rustPluginHash,
            sourcePreview: nil,
            lastError: nil,
            lastSignalAt: timestampMs,
            createdAt: timestampMs,
            updatedAt: timestampMs
        )
    }
}

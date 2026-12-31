// 验证 RustPluginGenerationService 正确映射 commandContract 与 samplePayloadsByTopic 至 manifest 及 widget capabilities。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 Stage 4 RustPluginGenerationService 映射指令契约与样本载荷闭环的测试套件。
@Suite
@MainActor
struct RustPluginStage4MappingTests {
    /// 验证 RustPluginGenerationDraft.makeManifest 去重过滤 commandContract 并保留 samplePayloads。
    @Test
    func draftMakeManifestDeduplicatesCommandsFiltersInvalidAndPreservesSamplePayloads() {
        let draft = makeStage4MappingDraft(includeDuplicateAndInvalidCommand: true)
        let manifest = draft.makeManifest()

        let commands = manifest.commands ?? []
        #expect(commands.count == 2)
        #expect(commands[0].name == LLMTestConstants.stage4MapCmdRefresh)
        #expect(commands[0].label == LLMTestConstants.stage4MapRefreshLabel)
        #expect(commands[0].mutating == false)
        #expect(commands[1].name == LLMTestConstants.stage4MapCmdReset)
        #expect(commands[1].label == LLMTestConstants.stage4MapResetLabel)
        #expect(commands[1].description == LLMTestConstants.stage4MapResetDesc)
        #expect(commands[1].mutating == true)

        let sample = manifest.samplePayloads?[LLMTestConstants.stage4MapTopic]
        #expect(sample?["tempC"] == .double(LLMTestConstants.stage4MapSampleTemp))
        #expect(sample?["peakC"] == .int(LLMTestConstants.stage4MapSamplePeak))
    }

    /// 验证 RustPluginGenerationService 端到端将 commandContract 写入 manifest.commands 与 capabilities.pluginCommands 并写入 samplePayloads。
    @Test
    func generationServicePropagatesCommandsAndSamplePayloadsToManifestAndWidgetCapabilities() async throws {
        let draft = makeStage4MappingDraft(includeDuplicateAndInvalidCommand: false)
        let draftData = try JSONEncoder().encode(draft)
        let draftJSON = try #require(String(data: draftData, encoding: .utf8))

        let store = try makeAgentDesktopService(includeExistingClock: false)
        let toolchain = makeAvailableStage1Toolchain()
        let compiler = Stage1MockCompiler(toolchain: toolchain)
        let host = Stage1TrackingPluginHost(toolchain: toolchain)
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.rustPluginCodeGen: [.success(draftJSON)]]
        )
        let service = RustPluginGenerationService(
            store: store,
            gateway: makeSingleCLIProviderGateway(provider),
            compiler: compiler,
            host: host,
            autoApproveEnabled: { false }
        )

        let result = try await service.generateAndInstall(prompt: "做一张带刷新和重置按钮的 GPU 温度插件")
        let compileReq = try #require(compiler.requests().first)
        let manifestCmdNames = (compileReq.manifest.commands ?? []).map(\.name)
        #expect(manifestCmdNames == [LLMTestConstants.stage4MapCmdRefresh, LLMTestConstants.stage4MapCmdReset])
        #expect(compileReq.manifest.samplePayloads == draft.samplePayloadsByTopic)
        #expect(
            result.widget.capabilities.pluginCommands
                == [LLMTestConstants.stage4MapCmdRefresh, LLMTestConstants.stage4MapCmdReset]
        )
        #expect(result.widget.capabilities.pluginSubscriptions == [LLMTestConstants.stage4MapTopic])
        #expect(result.widget.pluginId == LLMTestConstants.stage4MapPluginId)
    }

    /// 构造包含双指令契约与完整 samplePayloads 的 RustPluginGenerationDraft 测试样本。
    private func makeStage4MappingDraft(includeDuplicateAndInvalidCommand: Bool) -> RustPluginGenerationDraft {
        var commands = [
            RustPluginCommandContract(
                name: LLMTestConstants.stage4MapCmdRefresh,
                label: LLMTestConstants.stage4MapRefreshLabel,
                mutating: false
            ),
            RustPluginCommandContract(
                name: LLMTestConstants.stage4MapCmdReset,
                label: LLMTestConstants.stage4MapResetLabel,
                mutating: true,
                description: LLMTestConstants.stage4MapResetDesc
            ),
        ]
        if includeDuplicateAndInvalidCommand {
            commands.append(
                RustPluginCommandContract(
                    name: LLMTestConstants.stage4MapCmdRefresh,
                    label: "重复指令",
                    mutating: false
                )
            )
            commands.append(
                RustPluginCommandContract(
                    name: LLMTestConstants.stage4MapCmdInvalid,
                    label: "非法指令",
                    mutating: false
                )
            )
        }
        return RustPluginGenerationDraft(
            pluginId: LLMTestConstants.stage4MapPluginId,
            name: "GPU Thermal",
            description: "GPU temperature monitor",
            topics: [LLMTestConstants.stage4MapTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: LLMTestConstants.rustPluginIntervalMs,
            rustSource: LLMTestConstants.stage4MapRustSource,
            widgetTitle: "GPU 温度",
            sizeHint: .medium,
            html: LLMTestConstants.stage4MapHTML,
            subscriptions: [],
            actions: [],
            storage: false,
            dataContract: [
                RustPluginTopicContract(
                    topic: LLMTestConstants.stage4MapTopic,
                    fields: [
                        RustPluginFieldContract(name: "tempC", type: .number),
                        RustPluginFieldContract(name: "peakC", type: .number),
                    ],
                    samplePayload: [
                        "tempC": .double(LLMTestConstants.stage4MapSampleTemp),
                        "peakC": .int(LLMTestConstants.stage4MapSamplePeak),
                    ]
                ),
            ],
            commandContract: commands
        )
    }
}

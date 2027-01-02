// 验证 AI Agent 监控中英文提示词意图路由与 examples/plugins/agent-office 全三项安全契约审计通过。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 agent-office 意图关键词命中、readonlyCLI 蓝图路由与三项静态审计器全通校验的测试套件。
@Suite
struct AgentOfficePluginAuditAndIntentTests {
    /// 验证中英文 AI Agent 会话监控提示词均命中 Rust 插件意图关键词并路由至 readonlyCLI 蓝图。
    @Test
    func agentMonitoringPromptsMatchRustPluginIntentAndReadonlyCLIArchetype() {
        let prompts = [
            LLMTestConstants.agentOfficePromptZh,
            LLMTestConstants.agentOfficePromptEn,
        ]
        for prompt in prompts {
            let lowercased = prompt.lowercased()
            let matchesIntent = LLMConstants.rustPluginIntentKeywords.contains { lowercased.contains($0) }
            #expect(matchesIntent)
            let archetype = RustPluginArchetypes.select(for: prompt)
            #expect(archetype.kind == .readonlyCLI)
        }
    }

    /// 验证仓库内 examples/plugins/agent-office 示例通过 Rust、Sandbox 与 CrossContract 全部三项审计器零违规。
    @Test
    func agentOfficeExamplePassesRustSandboxAndCrossContractAuditors() throws {
        let exampleDir = resolveRepoRootURL().appendingPathComponent(
            LLMTestConstants.agentOfficeExampleRelPath,
            isDirectory: true
        )
        let manifestData = try Data(
            contentsOf: exampleDir.appendingPathComponent(LLMTestConstants.agentOfficeManifestFileName)
        )
        let manifest = try JSONDecoder().decode(RustPluginManifest.self, from: manifestData)
        let rustSource = try String(
            contentsOf: exampleDir.appendingPathComponent(LLMTestConstants.agentOfficeRustSourceRelPath),
            encoding: .utf8
        )
        let html = try String(
            contentsOf: exampleDir.appendingPathComponent(LLMTestConstants.agentOfficeWidgetHTMLFileName),
            encoding: .utf8
        )
        let samplePayload = try #require(manifest.samplePayloads?[LLMTestConstants.agentOfficeTopic])
        let capabilities = WidgetCapabilities(
            subscriptions: [],
            pluginSubscriptions: manifest.topics,
            pluginCommands: manifest.commands?.map(\.name) ?? [],
            actions: [.copyText],
            storage: false
        )
        let draft = makeAgentOfficeDraft(
            manifest: manifest,
            rustSource: rustSource,
            html: html,
            samplePayload: samplePayload
        )

        let rustAudit = RustCodeAuditor().audit(source: rustSource, permissions: manifest.permissions)
        #expect(rustAudit.passed)
        #expect(rustAudit.violations.isEmpty)

        let sandboxAudit = SandboxCodeAuditor().audit(
            html: html,
            capabilities: capabilities,
            auditedAtMs: LLMTestConstants.rustPluginClockMs
        )
        #expect(sandboxAudit.passed)
        #expect(sandboxAudit.violations.isEmpty)

        let crossContract = CrossContractVerifier().verify(
            draft: draft,
            manifest: manifest,
            capabilities: capabilities
        )
        #expect(crossContract.passed)
        #expect(crossContract.violations.isEmpty)
    }

    /// 构造包含全部七个 rooms 顶层数据字段与两条双向指令契约的 agent-office 联合草稿夹具。
    private func makeAgentOfficeDraft(
        manifest: RustPluginManifest,
        rustSource: String,
        html: String,
        samplePayload: JSONObject
    ) -> RustPluginGenerationDraft {
        let dataContract = [
            RustPluginTopicContract(
                topic: LLMTestConstants.agentOfficeTopic,
                fields: [
                    RustPluginFieldContract(name: "rooms", type: .array),
                    RustPluginFieldContract(name: "totalRooms", type: .number),
                    RustPluginFieldContract(name: "activeRooms", type: .number),
                    RustPluginFieldContract(name: "totalAgents", type: .number),
                    RustPluginFieldContract(name: "workingAgents", type: .number),
                    RustPluginFieldContract(name: "sources", type: .object),
                    RustPluginFieldContract(name: "scannedAtMs", type: .number),
                ],
                samplePayload: samplePayload
            ),
        ]
        let commandContract = [
            RustPluginCommandContract(
                name: LLMTestConstants.agentOfficeCmdRefresh,
                label: LLMTestConstants.agentOfficeCmdRefreshLabel,
                mutating: false
            ),
            RustPluginCommandContract(
                name: LLMTestConstants.agentOfficeCmdInspect,
                label: LLMTestConstants.agentOfficeCmdInspectLabel,
                mutating: false
            ),
        ]
        return RustPluginGenerationDraft(
            pluginId: manifest.id,
            name: manifest.name,
            description: manifest.description,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            rustSource: rustSource,
            widgetTitle: LLMTestConstants.agentOfficeWidgetTitle,
            sizeHint: .large,
            html: html,
            subscriptions: [],
            actions: [.copyText],
            storage: false,
            dataContract: dataContract,
            commandContract: commandContract
        )
    }

    /// 根据当前测试源码路径向上解析 SmartDesktop 仓库根目录路径。
    private func resolveRepoRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}

// 验证 ADR-0014 脚手架下的沙箱审计、跨端契约识别、四套黄金蓝图与系统提示词契约闭环。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopLLM

/// 覆盖 ADR-0014 defineWidget 静态审计、跨端指令契约、蓝图基线与提示词断言的测试套件。
@Suite
struct WidgetScaffoldContractTests {
    /// 验证 SandboxCodeAuditor 精准识别 defineWidget.topics 并放行合法订阅且拦截未声明内置与插件主题。
    @Test
    func sandboxAuditorValidatesDefineWidgetTopicSubscriptions() {
        let auditor = SandboxCodeAuditor()
        let fullCaps = WidgetCapabilities(
            subscriptions: [.systemTime],
            pluginSubscriptions: [LLMTestConstants.scaffoldPluginTopic],
            pluginCommands: [LLMTestConstants.scaffoldRefreshCommand],
            actions: [.copyText],
            storage: true
        )
        let passResult = auditor.audit(
            html: LLMTestConstants.scaffoldValidDefineWidgetHTML,
            capabilities: fullCaps,
            auditedAtMs: LLMTestConstants.scaffoldAuditTimestampMs
        )
        #expect(passResult.passed)
        #expect(passResult.violations.isEmpty)

        let builtInBlocked = auditor.audit(
            html: LLMTestConstants.scaffoldUndeclaredBuiltInTopicHTML,
            capabilities: fullCaps,
            auditedAtMs: LLMTestConstants.scaffoldAuditTimestampMs
        )
        #expect(!builtInBlocked.passed)
        #expect(builtInBlocked.violations.contains { $0.rule == "undeclared_subscription" })

        let pluginBlocked = auditor.audit(
            html: LLMTestConstants.scaffoldUndeclaredPluginTopicHTML,
            capabilities: fullCaps,
            auditedAtMs: LLMTestConstants.scaffoldAuditTimestampMs
        )
        #expect(!pluginBlocked.passed)
        #expect(pluginBlocked.violations.contains { $0.rule == "undeclared_plugin_subscription" })
    }

    /// 验证 SandboxCodeAuditor 精准识别 ctx.action 与 data-sd-action 的越权调用及禁用 run_shell 拦截。
    @Test
    func sandboxAuditorValidatesContextAndDeclarativeActionsAndBlocksRunShell() {
        let auditor = SandboxCodeAuditor()
        let caps = WidgetCapabilities(
            subscriptions: [.systemTime],
            pluginSubscriptions: [],
            actions: [.copyText],
            storage: false
        )

        let undeclaredCases = [
            LLMTestConstants.scaffoldUndeclaredCtxActionHTML,
            LLMTestConstants.scaffoldUndeclaredDataActionHTML,
        ]
        for html in undeclaredCases {
            let result = auditor.audit(
                html: html,
                capabilities: caps,
                auditedAtMs: LLMTestConstants.scaffoldAuditTimestampMs
            )
            #expect(!result.passed)
            #expect(result.violations.contains { $0.rule == "undeclared_action" })
        }

        let runShellCases = [
            LLMTestConstants.scaffoldForbiddenCtxRunShellHTML,
            LLMTestConstants.scaffoldForbiddenDataRunShellHTML,
        ]
        for html in runShellCases {
            let result = auditor.audit(
                html: html,
                capabilities: caps,
                auditedAtMs: LLMTestConstants.scaffoldAuditTimestampMs
            )
            #expect(!result.passed)
            #expect(result.violations.contains { $0.rule == "unknown_action" || $0.rule == "forbidden_run_shell" })
        }
    }

    /// 验证 CrossContractVerifier 识别 defineWidget.topics、ctx.invoke 与 data-sd-command 并拦截越权指令。
    @Test
    func crossContractVerifierRecognizesDefineWidgetTopicsAndDeclarativeOrContextCommands() {
        let verifier = CrossContractVerifier()
        let draft = makeScaffoldCrossContractDraft(html: LLMTestConstants.scaffoldCrossContractHTML)
        let manifest = draft.makeManifest()
        let caps = WidgetCapabilities(
            subscriptions: [],
            pluginSubscriptions: [LLMTestConstants.scaffoldPluginTopic],
            pluginCommands: [LLMTestConstants.scaffoldRefreshCommand, LLMTestConstants.scaffoldToggleCommand],
            actions: [],
            storage: true
        )

        let validResult = verifier.verify(draft: draft, manifest: manifest, capabilities: caps)
        #expect(validResult.passed)
        #expect(validResult.violations.isEmpty)

        let badCtxInvokeHTML = LLMTestConstants.scaffoldCrossContractHTML.replacingOccurrences(
            of: #"ctx.invoke("toggle""#,
            with: #"ctx.invoke("\#(LLMTestConstants.scaffoldUndeclaredCommand)""#
        )
        let ctxResult = verifier.verify(
            draft: makeScaffoldCrossContractDraft(html: badCtxInvokeHTML),
            manifest: manifest,
            capabilities: caps
        )
        #expect(!ctxResult.passed)
        #expect(ctxResult.violations.contains { $0.rule == "html_undeclared_plugin_command" })

        let badAttrHTML = LLMTestConstants.scaffoldCrossContractHTML.replacingOccurrences(
            of: #"data-sd-command="refresh""#,
            with: #"data-sd-command="\#(LLMTestConstants.scaffoldUndeclaredCommand)""#
        )
        let attrResult = verifier.verify(
            draft: makeScaffoldCrossContractDraft(html: badAttrHTML),
            manifest: manifest,
            capabilities: caps
        )
        #expect(!attrResult.passed)
        #expect(attrResult.violations.contains { $0.rule == "html_undeclared_plugin_command" })
    }

    /// 验证全部 4 套 RustPluginArchetypes 黄金蓝图均遵循 ADR-0014 标准且通过 RustCodeAuditor 零违规。
    @Test
    func allFourRustPluginArchetypesConformToScaffoldStandardAndPassAudit() {
        let auditor = RustCodeAuditor()
        let permissionsByKind: [RustPluginArchetypeKind: PluginPermissions] = [
            .systemMetrics: PluginPermissions(readSystemMetrics: true, spawnSubprocess: true),
            .localhostHTTP: PluginPermissions(networkLocalhost: true),
            .readonlyCLI: PluginPermissions(spawnSubprocess: true),
            .interactiveTimer: PluginPermissions(),
        ]
        #expect(RustPluginArchetypeKind.allCases.count == 4)

        for kind in RustPluginArchetypeKind.allCases {
            let archetype = RustPluginArchetypes.archetype(for: kind)
            for token in LLMTestConstants.scaffoldArchetypeRequiredTokens {
                #expect(archetype.rustExample.contains(token))
            }
            let perms = permissionsByKind[kind] ?? PluginPermissions()
            let auditResult = auditor.audit(source: archetype.rustExample, permissions: perms)
            #expect(auditResult.passed)
            #expect(auditResult.violations.isEmpty)
        }
    }

    /// 验证三大 LLM 生成与编辑系统提示词均准确嵌入 ADR-0014 统一脚手架关键标记。
    @Test
    func llmSystemPromptsEmbedUnifiedWidgetScaffoldDirectives() {
        for token in LLMTestConstants.scaffoldWidgetPromptRequiredTokens {
            #expect(LLMConstants.widgetGeneratorSystemPrompt.contains(token))
        }
        for token in LLMTestConstants.scaffoldRustPromptRequiredTokens {
            #expect(LLMConstants.rustPluginSystemPrompt.contains(token))
            #expect(LLMConstants.rustPluginEditSystemPrompt.contains(token))
        }
    }

    /// 构造用于校验 defineWidget、ctx.invoke 与 data-sd-command 对齐的跨端契约草稿样本。
    private func makeScaffoldCrossContractDraft(html: String) -> RustPluginGenerationDraft {
        RustPluginGenerationDraft(
            pluginId: LLMTestConstants.scaffoldPluginId,
            name: LLMTestConstants.scaffoldPluginName,
            description: LLMTestConstants.scaffoldPluginDesc,
            topics: [LLMTestConstants.scaffoldPluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: LLMTestConstants.scaffoldIntervalMs,
            rustSource: LLMTestConstants.scaffoldCrossContractRustSource,
            widgetTitle: LLMTestConstants.scaffoldPluginName,
            sizeHint: .medium,
            html: html,
            dataContract: [
                RustPluginTopicContract(
                    topic: LLMTestConstants.scaffoldPluginTopic,
                    fields: [
                        RustPluginFieldContract(name: "activeMinutes", type: .number),
                        RustPluginFieldContract(name: "updatedAt", type: .number),
                    ],
                    samplePayload: [
                        "activeMinutes": .int(LLMTestConstants.scaffoldSampleMinutes),
                        "updatedAt": .int(LLMTestConstants.scaffoldAuditTimestampMs),
                    ]
                ),
            ],
            commandContract: [
                RustPluginCommandContract(
                    name: LLMTestConstants.scaffoldRefreshCommand,
                    label: "Refresh",
                    mutating: false
                ),
                RustPluginCommandContract(
                    name: LLMTestConstants.scaffoldToggleCommand,
                    label: "Toggle",
                    mutating: true
                ),
            ]
        )
    }
}

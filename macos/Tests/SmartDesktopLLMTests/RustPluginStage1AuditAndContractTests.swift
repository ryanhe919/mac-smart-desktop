// 验证 B4 词法审计攻防正负例、Sandbox 嵌套模糊拦截、四套黄金蓝图与 CrossContractVerifier 六项校验。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖 Track 1B 词法安全审计、嵌套模糊拦截、1-Shot 黄金蓝图与跨端契约六项校验的测试套件。
@Suite
struct RustPluginStage1AuditAndContractTests {
    /// 验证 B4 防误杀：单行与嵌套块注释含敏感词、offset 标识符、SDK 循环与回环元组均放行。
    @Test
    func rustCodeAuditorPreventsFalsePositivesOnCommentsIdentifiersSDKAndLoopbackTuples() {
        let auditor = RustCodeAuditor()
        let subprocessPerms = PluginPermissions(readSystemMetrics: true, spawnSubprocess: true)
        let commentResult = auditor.audit(
            source: LLMTestConstants.stage1CommentFalsePositiveSource,
            permissions: subprocessPerms
        )
        #expect(commentResult.passed)

        let loopbackSources = [
            #"use std::net::TcpStream; fn main() { let _ = TcpStream::connect(("127.0.0.1", 11434)); }"#,
            #"use std::net::{Ipv4Addr, TcpStream}; fn main() { let _ = TcpStream::connect((Ipv4Addr::LOCALHOST, 8080)); }"#,
            #"use std::net::TcpStream; fn main() { let _ = TcpStream::connect(([127, 0, 0, 1], 8080)); }"#,
            #"use std::io::Write; fn main() { loop { println!("ok"); let _ = std::io::stdout().flush(); break; } }"#,
        ]
        let netPerms = PluginPermissions(networkLocalhost: true)
        for src in loopbackSources {
            #expect(auditor.audit(source: src, permissions: netPerms).passed)
        }
    }

    /// 验证 B4 防逃逸：别名导入、动态命令变量、非回环元组、osascript 写参数与非 SDK 循环缺 flush 均拦截。
    @Test
    func rustCodeAuditorBlocksAliasesDynamicCommandsExternalTuplesOsascriptWriteAndMissingFlush() {
        let auditor = RustCodeAuditor()
        let subPerms = PluginPermissions(spawnSubprocess: true)
        let netPerms = PluginPermissions(networkLocalhost: true)
        let basePerms = PluginPermissions()

        let cases: [(source: String, perms: PluginPermissions, expectedRule: String)] = [
            (#"use std::process::Command as C; fn main() { let _ = C::new("rm"); }"#, subPerms, "dangerous_subprocess"),
            (#"use std::process::Command as C; fn main() { let _ = C::new("vm_stat"); }"#, basePerms, "undeclared_subprocess"),
            (#"use std::fs as f; fn main() { let _ = f::write("/tmp/a", "x"); }"#, basePerms, "forbidden_fs_write"),
            (#"use std::process::Command; fn main() { let bin = "rm"; let _ = Command::new(bin); }"#, subPerms, "dynamic_subprocess"),
            (#"fn f(ctx: &Ctx) { let b = "ls"; let _ = ctx.run_cmd_readonly(b, &[]); }"#, subPerms, "dynamic_subprocess"),
            (#"use std::net::TcpStream; fn main() { let _ = TcpStream::connect(("1.2.3.4", 80)); }"#, netPerms, "non_loopback_network"),
            (#"use std::net::TcpStream; fn main() { let addr = "127.0.0.1:80"; let _ = TcpStream::connect(addr); }"#, netPerms, "non_loopback_network"),
            (#"use std::process::Command; fn main() { let _ = Command::new("osascript").args(["-e", "set volume 0"]); }"#, subPerms, "dangerous_osascript"),
            (#"fn f(ctx: &Ctx) { let _ = ctx.run_cmd_readonly("osascript", &["-e", "do shell script \"id\""]); }"#, subPerms, "dangerous_osascript"),
            (#"fn main() { loop { println!("{\"ok\":1}"); break; } }"#, basePerms, "missing_stdout_flush"),
        ]
        for sample in cases {
            let result = auditor.audit(source: sample.source, permissions: sample.perms)
            #expect(!result.passed)
            #expect(result.violations.contains { $0.rule == sample.expectedRule })
        }
    }

    /// 验证 SandboxCodeAuditor 拦截 style 块与内联非 none backdrop-filter 并放行 none 与 CSS 注释。
    @Test
    func sandboxAuditorBlocksNestedBackdropFilterAndAllowsNoneOrCommentedDeclarations() {
        let auditor = SandboxCodeAuditor()
        let caps = WidgetCapabilities(subscriptions: [], actions: [], storage: false)

        let blockedSamples = [
            "<style>.c { backdrop-filter: blur(12px); }</style><div>ok</div>",
            "<style>.c { -webkit-backdrop-filter: blur(8px) !important; }</style><div>ok</div>",
            #"<div style="backdrop-filter: blur(10px)">ok</div>"#,
            "<div style='-webkit-backdrop-filter: saturate(180%) blur(6px)'>ok</div>",
        ]
        for html in blockedSamples {
            let res = auditor.audit(html: html, capabilities: caps, auditedAtMs: LLMTestConstants.rustPluginClockMs)
            #expect(!res.passed)
            #expect(res.violations.contains { $0.rule == "nested_backdrop_filter" })
        }

        let allowedSamples = [
            "<style>.c { backdrop-filter: none; -webkit-backdrop-filter: none !important; }</style><div>ok</div>",
            #"<div style="backdrop-filter: none;">ok</div>"#,
            "<style>/* backdrop-filter: blur(20px); -webkit-backdrop-filter: blur(16px); */ .c { color: inherit; }</style><div>ok</div>",
        ]
        for html in allowedSamples {
            let res = auditor.audit(html: html, capabilities: caps, auditedAtMs: LLMTestConstants.rustPluginClockMs)
            #expect(res.passed)
        }
    }

    /// 验证 RustPluginArchetypes 四类提示词各命中唯一 ≤35 行蓝图且全部通过词法 RustCodeAuditor。
    @Test
    func rustPluginArchetypesSelectUniqueCompactBlueprintsPassingLexicalAudit() {
        let selections: [(prompt: String, expected: RustPluginArchetypeKind, perms: PluginPermissions)] = [
            (
                LLMTestConstants.stage1PromptSystemMetrics,
                .systemMetrics,
                PluginPermissions(readSystemMetrics: true, spawnSubprocess: true)
            ),
            (
                LLMTestConstants.stage1PromptLocalhostHTTP,
                .localhostHTTP,
                PluginPermissions(networkLocalhost: true)
            ),
            (
                LLMTestConstants.stage1PromptReadonlyCLI,
                .readonlyCLI,
                PluginPermissions(spawnSubprocess: true)
            ),
            (
                LLMTestConstants.stage1PromptInteractiveTimer,
                .interactiveTimer,
                PluginPermissions()
            ),
        ]
        let auditor = RustCodeAuditor()
        var matchedKinds: Set<RustPluginArchetypeKind> = []

        for item in selections {
            let chosen = RustPluginArchetypes.select(for: item.prompt)
            #expect(chosen.kind == item.expected)
            matchedKinds.insert(chosen.kind)
            let lines = chosen.rustExample.split(separator: "\n", omittingEmptySubsequences: false)
            #expect(lines.count <= LLMTestConstants.stage1MaxArchetypeLines)
            let auditResult = auditor.audit(source: chosen.rustExample, permissions: item.perms)
            #expect(auditResult.passed)
        }
        #expect(matchedKinds.count == RustPluginArchetypeKind.allCases.count)
    }

    /// 验证 CrossContractVerifier 全通正例、无 dataContract 遗留兼容路径以及六类定向负例。
    @Test
    func crossContractVerifierPassesValidAndLegacyDraftsAndCatchesAllSixFailureModes() {
        let verifier = CrossContractVerifier()
        let baseDraft = makeValidContractDraft()
        let manifest = baseDraft.makeManifest()
        let caps = makeContractCapabilities(topics: manifest.topics)

        #expect(verifier.verify(draft: baseDraft, manifest: manifest, capabilities: caps).passed)

        let legacyDraft = RustPluginGenerationDraft(
            pluginId: LLMTestConstants.rustPluginId,
            name: LLMTestConstants.rustPluginName,
            description: LLMTestConstants.rustPluginDesc,
            topics: [LLMTestConstants.rustPluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: LLMTestConstants.rustPluginIntervalMs,
            rustSource: LLMTestConstants.rustPluginSafeSource,
            widgetTitle: LLMTestConstants.rustPluginWidgetTitle,
            sizeHint: .medium,
            html: LLMTestConstants.rustPluginSafeHTML
        )
        #expect(verifier.verify(draft: legacyDraft, manifest: legacyDraft.makeManifest(), capabilities: caps).passed)

        assertTopicClosureFailures(verifier: verifier, baseDraft: baseDraft, manifest: manifest, caps: caps)
        assertSamplePayloadAndFieldFailures(verifier: verifier, manifest: manifest, caps: caps)
        assertCommandAlignmentFailures(verifier: verifier, manifest: manifest, caps: caps)
    }

    /// 断言校验项 1：manifest、capabilities、Rust、HTML 与 dataContract 主题失配全部被拦截。
    private func assertTopicClosureFailures(
        verifier: CrossContractVerifier,
        baseDraft: RustPluginGenerationDraft,
        manifest: RustPluginManifest,
        caps: WidgetCapabilities
    ) {
        let badCaps = makeContractCapabilities(topics: [LLMTestConstants.rustPluginUndeclaredTopic])
        let capRes = verifier.verify(draft: baseDraft, manifest: manifest, capabilities: badCaps)
        #expect(capRes.violations.contains { $0.rule == "topic_capabilities_mismatch" })

        let wrongRustDraft = baseDraft.withRepairedRust(
            source: LLMTestConstants.stage1ContractRustSource.replacingOccurrences(
                of: LLMTestConstants.stage1ContractTopic,
                with: LLMTestConstants.rustPluginUndeclaredTopic
            )
        )
        #expect(verifier.verify(draft: wrongRustDraft, manifest: manifest, capabilities: caps).violations.contains { $0.rule == "topic_rust_mismatch" })

        let wrongHTMLDraft = baseDraft.withRefinedHTML(
            LLMTestConstants.stage1ContractHTML.replacingOccurrences(
                of: LLMTestConstants.stage1ContractTopic,
                with: LLMTestConstants.rustPluginUndeclaredTopic
            )
        )
        #expect(verifier.verify(draft: wrongHTMLDraft, manifest: manifest, capabilities: caps).violations.contains { $0.rule == "topic_html_mismatch" })

        let mismatchedContractDraft = makeValidContractDraft(
            dataContract: [
                RustPluginTopicContract(
                    topic: LLMTestConstants.rustPluginUndeclaredTopic,
                    fields: [RustPluginFieldContract(name: "tempC", type: .number)],
                    samplePayload: ["tempC": .double(LLMTestConstants.stage1ContractSampleTemp)]
                ),
            ]
        )
        #expect(verifier.verify(draft: mismatchedContractDraft, manifest: manifest, capabilities: caps).violations.contains { $0.rule == "topic_contract_mismatch" })
    }

    /// 断言校验项 2/3/4：样本载荷命名与类型错误、Rust 缺字段与 HTML 缺消费字段全部被拦截。
    private func assertSamplePayloadAndFieldFailures(
        verifier: CrossContractVerifier,
        manifest: RustPluginManifest,
        caps: WidgetCapabilities
    ) {
        let badSampleContract = [
            RustPluginTopicContract(
                topic: LLMTestConstants.stage1ContractTopic,
                fields: [
                    RustPluginFieldContract(name: "bad_snake", type: .number),
                    RustPluginFieldContract(name: "tempC", type: .number),
                    RustPluginFieldContract(name: "gpuLoad", type: .number),
                ],
                samplePayload: ["bad_snake": .string("wrong"), "tempC": .string("not-a-num")]
            ),
        ]
        let badSampleDraft = makeValidContractDraft(dataContract: badSampleContract)
        let sampleRes = verifier.verify(draft: badSampleDraft, manifest: manifest, capabilities: caps)
        #expect(sampleRes.violations.contains { $0.rule == "invalid_field_name_case" })
        #expect(sampleRes.violations.contains { $0.rule == "sample_payload_type_mismatch" })
        #expect(sampleRes.violations.contains { $0.rule == "sample_payload_missing_field" })

        let missingRustField = makeValidContractDraft().withRepairedRust(
            source: LLMTestConstants.stage1ContractRustSource.replacingOccurrences(of: "gpuLoad", with: "otherKey")
        )
        #expect(verifier.verify(draft: missingRustField, manifest: manifest, capabilities: caps).violations.contains { $0.rule == "rust_missing_contract_field" })

        let missingHTMLField = makeValidContractDraft().withRefinedHTML(
            LLMTestConstants.stage1ContractHTML.replacingOccurrences(of: "d.gpuLoad", with: "d.otherKey")
        )
        #expect(verifier.verify(draft: missingHTMLField, manifest: manifest, capabilities: caps).violations.contains { $0.rule == "html_missing_contract_field" })
    }

    /// 断言校验项 5/6：Rust 缺少 on_command 分支与 HTML 调用未声明插件指令均被拦截。
    private func assertCommandAlignmentFailures(
        verifier: CrossContractVerifier,
        manifest: RustPluginManifest,
        caps: WidgetCapabilities
    ) {
        let extraCmdDraft = makeValidContractDraft(
            commandContract: [
                RustPluginCommandContract(
                    name: LLMTestConstants.stage1ContractCommandName,
                    label: LLMTestConstants.stage1ContractCommandLabel
                ),
                RustPluginCommandContract(name: "reset", label: "重置"),
            ]
        )
        let rustCmdRes = verifier.verify(draft: extraCmdDraft, manifest: manifest, capabilities: caps)
        #expect(rustCmdRes.violations.contains { $0.rule == "rust_missing_command_handler" })

        let undeclaredInvokeHTML = LLMTestConstants.stage1ContractHTML.replacingOccurrences(
            of: "invoke('refresh'",
            with: "invoke('unregistered_cmd'"
        )
        let htmlCmdDraft = makeValidContractDraft().withRefinedHTML(undeclaredInvokeHTML)
        let htmlCmdRes = verifier.verify(draft: htmlCmdDraft, manifest: manifest, capabilities: caps)
        #expect(htmlCmdRes.violations.contains { $0.rule == "html_undeclared_plugin_command" })
    }

    /// 构造带完整数据与指令契约的标准跨端契约草稿夹具。
    private func makeValidContractDraft(
        dataContract: [RustPluginTopicContract]? = [
            RustPluginTopicContract(
                topic: LLMTestConstants.stage1ContractTopic,
                fields: [
                    RustPluginFieldContract(name: "tempC", type: .number),
                    RustPluginFieldContract(name: "gpuLoad", type: .number),
                ],
                samplePayload: [
                    "tempC": .double(LLMTestConstants.stage1ContractSampleTemp),
                    "gpuLoad": .int(LLMTestConstants.stage1ContractSampleLoad),
                ]
            ),
        ],
        commandContract: [RustPluginCommandContract]? = [
            RustPluginCommandContract(
                name: LLMTestConstants.stage1ContractCommandName,
                label: LLMTestConstants.stage1ContractCommandLabel,
                mutating: false
            ),
        ]
    ) -> RustPluginGenerationDraft {
        RustPluginGenerationDraft(
            pluginId: LLMTestConstants.stage1ContractPluginId,
            name: LLMTestConstants.rustPluginName,
            description: LLMTestConstants.rustPluginDesc,
            topics: [LLMTestConstants.stage1ContractTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: LLMTestConstants.rustPluginIntervalMs,
            rustSource: LLMTestConstants.stage1ContractRustSource,
            widgetTitle: LLMTestConstants.rustPluginWidgetTitle,
            sizeHint: .medium,
            html: LLMTestConstants.stage1ContractHTML,
            dataContract: dataContract,
            commandContract: commandContract
        )
    }

    /// 构造仅订阅指定插件主题列表的小组件能力模型。
    private func makeContractCapabilities(topics: [String]) -> WidgetCapabilities {
        WidgetCapabilities(subscriptions: [], pluginSubscriptions: topics, actions: [], storage: false)
    }
}

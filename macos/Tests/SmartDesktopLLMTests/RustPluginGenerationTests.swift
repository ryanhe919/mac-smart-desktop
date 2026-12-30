// 验证 RustCodeAuditor、SandboxCodeAuditor、RustPluginGenerationService 与 Agent 第 14 工具闭环。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 提供可配置工具链可用性与脚本化编译成功/失败序列的编译器测试桩。
private final class MockRustPluginCompiler: RustPluginCompiling, @unchecked Sendable {
    private let lock = NSLock()
    private let toolchain: RustToolchainStatus
    private var outcomes: [Result<Void, SmartDesktopError>]
    private var recordedRequests: [RustPluginCompileRequest] = []

    /// 使用预设工具链状态与每次 compile 调用结果序列初始化模拟编译器。
    init(toolchain: RustToolchainStatus, outcomes: [Result<Void, SmartDesktopError>] = [.success(())]) {
        self.toolchain = toolchain
        self.outcomes = outcomes
    }

    /// 返回预设的本机 Rust 工具链探测状态。
    func detectToolchain() async -> RustToolchainStatus {
        toolchain
    }

    /// 记录编译请求并按脚本队列返回模拟编译产物或抛出编译失败错误。
    func compile(_ request: RustPluginCompileRequest) async throws -> RustPluginCompileOutput {
        let nextOutcome: Result<Void, SmartDesktopError> = lock.withLock {
            recordedRequests.append(request)
            if outcomes.count > 1 {
                return outcomes.removeFirst()
            }
            return outcomes.first ?? .success(())
        }
        try nextOutcome.get()
        return RustPluginCompileOutput(
            manifest: request.manifest,
            sourceHash: LLMTestConstants.rustPluginHash,
            binaryURL: URL(fileURLWithPath: "/tmp/mock-bin/\(request.manifest.id)"),
            sourcePreview: request.rustSource
        )
    }

    /// 返回迄今收到的全部编译请求记录。
    func requests() -> [RustPluginCompileRequest] {
        lock.withLock { recordedRequests }
    }
}

/// 在内存中维护注册插件摘要并记录 autoApprove 策略的插件宿主测试桩。
private actor MockRustPluginHost: RustPluginHosting {
    nonisolated let pluginsDirectoryURL = URL(fileURLWithPath: "/tmp/mock-plugins", isDirectory: true)
    private let toolchain: RustToolchainStatus
    private var plugins: [RustPluginSummary] = []
    private(set) var recordedAutoApproves: [Bool] = []

    /// 使用预设工具链状态初始化内存插件宿主桩。
    init(toolchain: RustToolchainStatus) {
        self.toolchain = toolchain
    }

    /// 返回当前预设工具链状态。
    func currentToolchainStatus() async -> RustToolchainStatus {
        toolchain
    }

    /// 返回当前已注册的插件摘要列表。
    func listPlugins() async -> [RustPluginSummary] {
        plugins
    }

    /// 返回当前内存列表与工具链状态模拟本地扫描。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        (plugins, toolchain)
    }

    /// 注册编译完成的插件并根据 autoApprove 置为待批准或直接运行态。
    func registerCompiledPlugin(_ output: RustPluginCompileOutput, autoApprove: Bool) async throws -> RustPluginSummary {
        recordedAutoApproves.append(autoApprove)
        let summary = RustPluginSummary(
            id: output.manifest.id,
            name: output.manifest.name,
            description: output.manifest.description,
            version: output.manifest.version,
            buildKind: output.manifest.buildKind,
            source: output.manifest.source,
            topics: output.manifest.topics,
            permissions: output.manifest.permissions,
            intervalMs: output.manifest.intervalMs,
            approvalState: autoApprove ? .approved : .pending,
            enabled: autoApprove,
            status: autoApprove ? .running : .pendingApproval,
            sourceHash: output.sourceHash,
            sourcePreview: output.sourcePreview,
            lastError: nil,
            lastSignalAt: nil,
            createdAt: LLMTestConstants.rustPluginClockMs,
            updatedAt: LLMTestConstants.rustPluginClockMs
        )
        plugins.removeAll { $0.id == summary.id }
        plugins.append(summary)
        return summary
    }

    /// 将指定内存插件标记为已批准并切换至运行态。
    func approvePlugin(id: String) async throws -> RustPluginSummary {
        guard let index = plugins.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins[index].approvalState = .approved
        plugins[index].enabled = true
        plugins[index].status = .running
        return plugins[index]
    }

    /// 切换指定内存插件启停状态。
    func setPluginEnabled(id: String, enabled: Bool) async throws -> RustPluginSummary {
        guard let index = plugins.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins[index].enabled = enabled
        plugins[index].status = enabled ? .running : .stopped
        return plugins[index]
    }

    /// 从内存列表中移除指定插件。
    func removePlugin(id: String) async throws {
        plugins.removeAll { $0.id == id }
    }

    /// 模拟响应系统休眠暂停回调。
    func setPaused(_ paused: Bool) async {}

    /// 模拟应用退出回收回调。
    func stopAll() async {}
}

/// 覆盖 Rust 静态安全审计、沙箱插件主题审计、AI 生成编译自修正与 Agent 第 14 工具闭环的测试套件。
@Suite
struct RustPluginGenerationTests {
    /// 验证 RustCodeAuditor 放行合规 std-only 源码并拦截 unsafe、FFI、敏感路径、写删文件、危险命令与越权能力。
    @Test
    func rustCodeAuditorAllowsSafeSourceAndBlocksForbiddenPatterns() {
        let auditor = RustCodeAuditor()
        let basePerms = PluginPermissions(readSystemMetrics: true)
        #expect(auditor.audit(source: LLMTestConstants.rustPluginSafeSource, permissions: basePerms).passed)

        let loopbackOK = auditor.audit(
            source: #"use std::net::TcpStream; fn main() { let _ = TcpStream::connect("127.0.0.1:8080"); }"#,
            permissions: PluginPermissions(networkLocalhost: true)
        )
        #expect(loopbackOK.passed)

        let forbiddenSamples: [(source: String, perms: PluginPermissions, expectedRule: String)] = [
            (LLMTestConstants.rustPluginUnsafeSource, basePerms, "forbidden_unsafe"),
            (#"extern "C" { fn abort(); } fn main() {}"#, basePerms, "forbidden_extern_c"),
            ("#[link(name = \"c\")] fn main() {}", basePerms, "forbidden_link_attr"),
            ("fn main() { let _ = \"~/.ssh/id_rsa\"; }", basePerms, "sensitive_path"),
            ("fn main() { let _ = \"/Library/Keychains/login.keychain\"; }", basePerms, "sensitive_path"),
            ("fn main() { let _ = \".env\"; }", basePerms, "sensitive_path"),
            ("fn main() { let _ = std::fs::write(\"/tmp/a\", \"x\"); }", basePerms, "forbidden_fs_write"),
            ("fn main() { let _ = std::fs::remove_file(\"/tmp/a\"); }", basePerms, "forbidden_fs_remove_file"),
            ("use std::process::Command; fn main() { let _ = Command::new(\"rm\"); }", PluginPermissions(spawnSubprocess: true), "dangerous_subprocess"),
            ("use std::process::Command; fn main() { let _ = Command::new(\"curl\"); }", PluginPermissions(spawnSubprocess: true), "dangerous_subprocess"),
            ("use std::process::Command; fn main() { let _ = Command::new(\"sh\"); }", PluginPermissions(spawnSubprocess: true), "dangerous_subprocess"),
            (#"use std::net::TcpStream; fn main() { let _ = TcpStream::connect("8.8.8.8:80"); }"#, PluginPermissions(networkLocalhost: true), "non_loopback_network"),
            ("use std::process::Command; fn main() { let _ = Command::new(\"vm_stat\"); }", basePerms, "undeclared_subprocess"),
            (#"use std::net::TcpStream; fn main() { let _ = TcpStream::connect("127.0.0.1:8080"); }"#, basePerms, "undeclared_network"),
            (LLMTestConstants.rustPluginSafeSource, PluginPermissions(readFilesystemPaths: ["~/.ssh"]), "sensitive_declared_path"),
        ]
        for sample in forbiddenSamples {
            let result = auditor.audit(source: sample.source, permissions: sample.perms)
            #expect(!result.passed)
            #expect(result.violations.contains { $0.rule == sample.expectedRule })
        }
    }

    /// 验证 SandboxCodeAuditor 放行已声明含连字符的插件信号主题并拦截未声明插件主题。
    @Test
    func sandboxAuditorAllowsDeclaredPluginTopicAndBlocksUndeclared() {
        let auditor = SandboxCodeAuditor()
        let caps = WidgetCapabilities(
            subscriptions: [],
            pluginSubscriptions: [LLMTestConstants.rustPluginTopic],
            actions: [],
            storage: false
        )
        let ok = auditor.audit(
            html: LLMTestConstants.rustPluginSafeHTML,
            capabilities: caps,
            auditedAtMs: LLMTestConstants.rustPluginClockMs
        )
        #expect(ok.passed)
        #expect(ok.metadata != nil)

        let denied = auditor.audit(
            html: LLMTestConstants.rustPluginUndeclaredHTML,
            capabilities: caps,
            auditedAtMs: LLMTestConstants.rustPluginClockMs
        )
        #expect(!denied.passed)
        #expect(denied.violations.contains { $0.rule == "undeclared_plugin_subscription" })
    }

    /// 验证工具链缺失立即抛出 rustToolchainMissing 且不触发任何模型调用。
    @Test
    @MainActor
    func generationServiceFailsFastWhenToolchainMissing() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let provider = TaskScriptedProvider(id: LLMConstants.providerIdAntigravity, queues: [:])
        let gateway = makePluginGateway(provider: provider)
        let missing = RustToolchainStatus.unavailable(checkedAt: LLMTestConstants.rustPluginClockMs)
        let service = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: MockRustPluginCompiler(toolchain: missing),
            host: MockRustPluginHost(toolchain: missing)
        )
        do {
            _ = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
            Issue.record("Expected rustToolchainMissing")
        } catch let error as SmartDesktopError {
            #expect(error.code == .rustToolchainMissing)
            #expect(error.userMessage.contains("rustup"))
        }
        #expect(provider.requests().isEmpty)
    }

    /// 验证审计失败自修正成功与超过重试上限抛出 pluginAuditFailed 两条路径。
    @Test
    @MainActor
    func generationServiceSelfCorrectsAuditAndThrowsOnAuditExhaustion() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let badDraft = try makeDraftJSON(rustSource: LLMTestConstants.rustPluginUnsafeSource)
        let goodDraft = try makeDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let toolchain = makeAvailableToolchain()

        let retryProvider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.rustPluginCodeGen: [.success(badDraft), .success(goodDraft)]]
        )
        let host = MockRustPluginHost(toolchain: toolchain)
        let service = RustPluginGenerationService(
            store: store,
            gateway: makePluginGateway(provider: retryProvider),
            compiler: MockRustPluginCompiler(toolchain: toolchain),
            host: host,
            autoApproveEnabled: { false }
        )
        let result = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
        #expect(retryProvider.requests().count == 2)
        #expect(retryProvider.requests()[1].userPrompt.contains("forbidden_unsafe"))
        #expect(!result.autoApproved)
        #expect(result.plugin.approvalState == .pending)
        #expect(result.plugin.status == .pendingApproval)
        #expect(result.widget.pluginId == LLMTestConstants.rustPluginId)

        let exhaustedProvider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.rustPluginCodeGen: [.success(badDraft), .success(badDraft), .success(badDraft)]]
        )
        let exhaustedService = RustPluginGenerationService(
            store: store,
            gateway: makePluginGateway(provider: exhaustedProvider),
            compiler: MockRustPluginCompiler(toolchain: toolchain),
            host: host
        )
        do {
            _ = try await exhaustedService.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
            Issue.record("Expected pluginAuditFailed")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginAuditFailed)
        }
    }

    /// 验证编译失败携带 stderr 自修正成功、超上限抛 pluginCompileFailed 与 autoApprove=true 自动批准启动。
    @Test
    @MainActor
    func generationServiceSelfCorrectsCompileSupportsAutoApproveAndExhausts() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let goodDraft = try makeDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let toolchain = makeAvailableToolchain()

        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.rustPluginCodeGen: [.success(goodDraft), .success(goodDraft)]]
        )
        let compiler = MockRustPluginCompiler(
            toolchain: toolchain,
            outcomes: [
                .failure(.pluginCompileFailed(LLMTestConstants.rustPluginCompileErrorMsg)),
                .success(()),
            ]
        )
        let host = MockRustPluginHost(toolchain: toolchain)
        let service = RustPluginGenerationService(
            store: store,
            gateway: makePluginGateway(provider: provider),
            compiler: compiler,
            host: host,
            autoApproveEnabled: { true }
        )
        let result = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
        #expect(compiler.requests().count == 2)
        #expect(provider.requests()[1].userPrompt.contains(LLMTestConstants.rustPluginCompileErrorMsg))
        #expect(result.autoApproved)
        #expect(result.plugin.approvalState == .approved)
        #expect(result.plugin.enabled)
        #expect(result.plugin.status == .running)

        let failProvider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.rustPluginCodeGen: [.success(goodDraft), .success(goodDraft), .success(goodDraft)]]
        )
        let alwaysFailCompiler = MockRustPluginCompiler(
            toolchain: toolchain,
            outcomes: [.failure(.pluginCompileFailed(LLMTestConstants.rustPluginCompileErrorMsg))]
        )
        let failService = RustPluginGenerationService(
            store: store,
            gateway: makePluginGateway(provider: failProvider),
            compiler: alwaysFailCompiler,
            host: host
        )
        do {
            _ = try await failService.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
            Issue.record("Expected pluginCompileFailed")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginCompileFailed)
        }
    }

    /// 验证 DesktopAgentService 调用第 14 工具 design_rust_plugin_widget 完成生成与组件落位闭环。
    @Test
    @MainActor
    func desktopAgentExecutesDesignRustPluginWidgetToolEndToEnd() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let toolchain = makeAvailableToolchain()
        let draftJSON = try makeDraftJSON(rustSource: LLMTestConstants.rustPluginSafeSource)
        let step1 = try encodeAgentStepJSON(
            toolCalls: [
                makeAgentToolCallDict(
                    callId: LLMTestConstants.rustPluginAgentCallId,
                    tool: .designRustPluginWidget,
                    arguments: ["prompt": LLMTestConstants.rustPluginPrompt]
                ),
            ],
            finishAfterTools: true,
            finalReply: LLMTestConstants.rustPluginAgentFinalReply
        )
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [
                .agentStep: [.success(step1)],
                .rustPluginCodeGen: [.success(draftJSON)],
            ]
        )
        let gateway = makePluginGateway(provider: provider)
        let rustService = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: MockRustPluginCompiler(toolchain: toolchain),
            host: MockRustPluginHost(toolchain: toolchain),
            autoApproveEnabled: { false }
        )
        let agent = DesktopAgentService(
            store: store,
            gateway: gateway,
            rustPluginGenerationService: rustService
        )
        let (result, _) = try await sendAgentTurn(service: agent, message: LLMTestConstants.rustPluginPrompt)
        #expect(result.toolCalls.count == 1)
        #expect(result.toolCalls[0].tool == .designRustPluginWidget)
        #expect(result.toolCalls[0].status == .completed)
        #expect(result.snapshot.plugins.contains { $0.id == LLMTestConstants.rustPluginId })
        #expect(result.snapshot.widgets.contains { $0.pluginId == LLMTestConstants.rustPluginId })
    }

    /// 构造可用本机 Rust 工具链状态测试样本。
    private func makeAvailableToolchain() -> RustToolchainStatus {
        RustToolchainStatus(
            available: true,
            rustcPath: LLMTestConstants.rustPluginRustcPath,
            rustcVersion: LLMTestConstants.rustPluginRustcVersion,
            cargoPath: nil,
            cargoVersion: nil,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: LLMTestConstants.rustPluginClockMs
        )
    }

    /// 使用脚本化提供者构造单通道 CLI 网关。
    private func makePluginGateway(provider: TaskScriptedProvider) -> LLMGateway {
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        return LLMGateway(
            preferences: AIProviderPreferences(routeMode: .cliOnly, primaryCLI: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
    }

    /// 将给定 Rust 源码与默认合规前端 HTML 编码为 RustPluginGenerationDraft JSON。
    private func makeDraftJSON(rustSource: String) throws -> String {
        let payload: [String: Any] = [
            "pluginId": LLMTestConstants.rustPluginId,
            "name": LLMTestConstants.rustPluginName,
            "description": LLMTestConstants.rustPluginDesc,
            "topics": [LLMTestConstants.rustPluginTopic],
            "permissions": [
                "readSystemMetrics": true,
                "readFilesystemPaths": [String](),
                "networkLocalhost": false,
                "spawnSubprocess": false,
            ],
            "intervalMs": LLMTestConstants.rustPluginIntervalMs,
            "rustSource": rustSource,
            "widgetTitle": LLMTestConstants.rustPluginWidgetTitle,
            "sizeHint": SizeHint.medium.rawValue,
            "html": LLMTestConstants.rustPluginSafeHTML,
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        return String(data: data, encoding: .utf8) ?? ""
    }
}

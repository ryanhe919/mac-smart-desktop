// 验证 RustPluginGenerationService 复合能力声明（subscriptions/actions/storage）、越权审计拦截与旧草稿兼容。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 提供固定可用工具链与恒定成功编译结果的轻量模拟 Rust 编译器桩。
private struct CompositeMockCompiler: RustPluginCompiling {
    let toolchain: RustToolchainStatus

    /// 返回预设的可用本机 Rust 工具链状态。
    func detectToolchain() async -> RustToolchainStatus {
        toolchain
    }

    /// 返回对应清单与源码哈希的模拟编译产物。
    func compile(_ request: RustPluginCompileRequest) async throws -> RustPluginCompileOutput {
        RustPluginCompileOutput(
            manifest: request.manifest,
            sourceHash: LLMTestConstants.rustPluginHash,
            binaryURL: URL(fileURLWithPath: "/tmp/mock-composite-bin/\(request.manifest.id)"),
            sourcePreview: request.rustSource
        )
    }
}

/// 在内存中记录注册 Rust 插件摘要的轻量宿主测试桩。
private actor CompositeMockHost: RustPluginHosting {
    nonisolated let pluginsDirectoryURL = URL(fileURLWithPath: "/tmp/mock-composite-plugins", isDirectory: true)
    let toolchain: RustToolchainStatus
    private var plugins: [RustPluginSummary] = []

    /// 使用预设工具链状态初始化轻量宿主桩。
    init(toolchain: RustToolchainStatus) {
        self.toolchain = toolchain
    }

    /// 返回预设工具链状态。
    func currentToolchainStatus() async -> RustToolchainStatus {
        toolchain
    }

    /// 返回当前已注册的全部插件摘要。
    func listPlugins() async -> [RustPluginSummary] {
        plugins
    }

    /// 返回当前插件列表与工具链状态。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        (plugins, toolchain)
    }

    /// 注册编译完成的插件并返回摘要模型。
    func registerCompiledPlugin(_ output: RustPluginCompileOutput, autoApprove: Bool) async throws -> RustPluginSummary {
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

    /// 模拟批准插件运行。
    func approvePlugin(id: String) async throws -> RustPluginSummary {
        guard let first = plugins.first(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        return first
    }

    /// 模拟启停插件。
    func setPluginEnabled(id: String, enabled _: Bool) async throws -> RustPluginSummary {
        guard let first = plugins.first(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        return first
    }

    /// 模拟移除插件。
    func removePlugin(id: String) async throws {
        plugins.removeAll { $0.id == id }
    }

    /// 模拟休眠暂停回调。
    func setPaused(_: Bool) async {}

    /// 模拟退出停止回调。
    func stopAll() async {}
}

/// 覆盖 Rust 插件复合能力解放、沙箱安全越权拦截与旧版缺省字段草稿兼容性的测试套件。
@Suite
@MainActor
struct RustPluginCompositeCapabilitiesTests {
    /// 验证 RustPluginGenerationService 正确保留并去重 subscriptions、actions 与 storage 复合能力。
    @Test
    func rustPluginGenerationSupportsCompositeSubscriptionsActionsAndStorage() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let draftJSON = try makeCompositeDraftJSON(
            html: LLMTestConstants.rustCompositeHTML,
            subscriptions: [SignalTopic.projectsRecent.rawValue, SignalTopic.projectsRecent.rawValue],
            actions: [ActionType.copyText.rawValue, ActionType.copyText.rawValue],
            storage: true
        )
        let service = makeService(store: store, outputs: [.success(draftJSON)])
        let result = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)

        #expect(result.widget.pluginId == LLMTestConstants.rustPluginId)
        #expect(result.widget.capabilities.pluginSubscriptions == [LLMTestConstants.rustPluginTopic])
        #expect(result.widget.capabilities.subscriptions == [.projectsRecent])
        #expect(result.widget.capabilities.actions == [.copyText])
        #expect(result.widget.capabilities.storage == true)
    }

    /// 验证 SandboxCodeAuditor 拦截 Rust 插件前端越权订阅内置信号或调用 run_shell 并驱动自修正。
    @Test
    func rustPluginGenerationBlocksUndeclaredBuiltinSubAndRunShellViaSandboxAuditor() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let runShellDraft = try makeCompositeDraftJSON(
            html: LLMTestConstants.rustRunShellHTML,
            subscriptions: [],
            actions: [ActionType.copyText.rawValue],
            storage: false
        )
        let undeclaredSubDraft = try makeCompositeDraftJSON(
            html: LLMTestConstants.rustUndeclaredBuiltinSubHTML,
            subscriptions: [SignalTopic.projectsRecent.rawValue],
            actions: [],
            storage: false
        )
        let goodDraft = try makeCompositeDraftJSON(
            html: LLMTestConstants.rustCompositeHTML,
            subscriptions: [SignalTopic.projectsRecent.rawValue],
            actions: [ActionType.copyText.rawValue],
            storage: true
        )

        let (service, provider) = makeServiceWithProvider(
            store: store,
            outputs: [.success(runShellDraft), .success(undeclaredSubDraft), .success(goodDraft)]
        )
        let result = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
        #expect(provider.requests().count == 3)
        #expect(provider.requests()[1].userPrompt.contains("forbidden_run_shell"))
        #expect(provider.requests()[2].userPrompt.contains("undeclared_subscription"))
        #expect(result.widget.capabilities.storage == true)

        let exhaustedService = makeService(
            store: store,
            outputs: [.success(runShellDraft), .success(runShellDraft), .success(runShellDraft)]
        )
        do {
            _ = try await exhaustedService.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
            Issue.record("Expected pluginAuditFailed on persistent run_shell violation")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginAuditFailed)
        }
    }

    /// 验证省略 subscriptions、actions 与 storage 的旧格式草稿 JSON 仍 100% 向后兼容回退为空与 false。
    @Test
    func rustPluginGenerationRemainsBackwardCompatibleWithLegacyOmittedCapabilitiesDraft() async throws {
        let store = try makeAgentDesktopService(includeExistingClock: false)
        let legacyDraftJSON = try makeCompositeDraftJSON(
            html: LLMTestConstants.rustPluginSafeHTML,
            subscriptions: nil,
            actions: nil,
            storage: nil
        )
        let decoded = try RustPluginGenerationDraft.decodeAndValidate(from: legacyDraftJSON)
        #expect(decoded.subscriptions == nil)
        #expect(decoded.actions == nil)
        #expect(decoded.storage == nil)

        let service = makeService(store: store, outputs: [.success(legacyDraftJSON)])
        let result = try await service.generateAndInstall(prompt: LLMTestConstants.rustPluginPrompt)
        #expect(result.widget.capabilities.pluginSubscriptions == [LLMTestConstants.rustPluginTopic])
        #expect(result.widget.capabilities.subscriptions.isEmpty)
        #expect(result.widget.capabilities.actions.isEmpty)
        #expect(result.widget.capabilities.storage == false)
    }

    /// 构造带脚本化响应队列的 RustPluginGenerationService 测试实例。
    private func makeService(
        store: DesktopStateService,
        outputs: [Result<String, SmartDesktopError>]
    ) -> RustPluginGenerationService {
        makeServiceWithProvider(store: store, outputs: outputs).service
    }

    /// 构造带脚本化响应队列并返回底层提供者句柄的 RustPluginGenerationService 测试实例。
    private func makeServiceWithProvider(
        store: DesktopStateService,
        outputs: [Result<String, SmartDesktopError>]
    ) -> (service: RustPluginGenerationService, provider: TaskScriptedProvider) {
        let toolchain = RustToolchainStatus(
            available: true,
            rustcPath: LLMTestConstants.rustPluginRustcPath,
            rustcVersion: LLMTestConstants.rustPluginRustcVersion,
            cargoPath: nil,
            cargoVersion: nil,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: LLMTestConstants.rustPluginClockMs
        )
        let provider = TaskScriptedProvider(
            id: LLMConstants.providerIdAntigravity,
            queues: [.rustPluginCodeGen: outputs]
        )
        let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
        let gateway = LLMGateway(
            preferences: AIProviderPreferences(routeMode: .cliOnly, primaryCLI: .antigravity),
            antigravityProvider: provider,
            codexProvider: unused,
            localProvider: unused,
            geminiProvider: unused
        )
        let service = RustPluginGenerationService(
            store: store,
            gateway: gateway,
            compiler: CompositeMockCompiler(toolchain: toolchain),
            host: CompositeMockHost(toolchain: toolchain)
        )
        return (service, provider)
    }

    /// 编码携带可选复合能力字段的 RustPluginGenerationDraft 测试 JSON。
    private func makeCompositeDraftJSON(
        html: String,
        subscriptions: [String]?,
        actions: [String]?,
        storage: Bool?
    ) throws -> String {
        var payload: [String: Any] = [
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
            "rustSource": LLMTestConstants.rustPluginSafeSource,
            "widgetTitle": LLMTestConstants.rustPluginWidgetTitle,
            "sizeHint": SizeHint.medium.rawValue,
            "html": html,
        ]
        if let subscriptions {
            payload["subscriptions"] = subscriptions
        }
        if let actions {
            payload["actions"] = actions
        }
        if let storage {
            payload["storage"] = storage
        }
        let data = try JSONSerialization.data(withJSONObject: payload)
        return String(data: data, encoding: .utf8) ?? ""
    }
}

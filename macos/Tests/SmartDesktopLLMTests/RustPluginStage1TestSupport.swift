// 提供 Stage 1 编译修复与实景视觉门禁测试共用的编译器桩、追踪宿主桩及草稿构造辅助函数。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM

/// 记录编译请求并按序模拟失败与成功的 Stage 1 测试编译器桩。
final class Stage1MockCompiler: RustPluginCompiling, @unchecked Sendable {
    private let lock = NSLock()
    private let toolchain: RustToolchainStatus
    private var outcomes: [Result<Void, SmartDesktopError>]
    private var recorded: [RustPluginCompileRequest] = []

    /// 使用工具链状态与脚本化编译结果队列初始化测试编译器桩。
    init(toolchain: RustToolchainStatus, outcomes: [Result<Void, SmartDesktopError>] = [.success(())]) {
        self.toolchain = toolchain
        self.outcomes = outcomes
    }

    /// 返回预设的 Rust 工具链状态。
    func detectToolchain() async -> RustToolchainStatus {
        toolchain
    }

    /// 记录编译请求并按队列返回模拟产物或抛出编译失败错误。
    func compile(_ request: RustPluginCompileRequest) async throws -> RustPluginCompileOutput {
        let nextOutcome: Result<Void, SmartDesktopError> = lock.withLock {
            recorded.append(request)
            if outcomes.count > 1 {
                return outcomes.removeFirst()
            }
            return outcomes.first ?? .success(())
        }
        try nextOutcome.get()
        return RustPluginCompileOutput(
            manifest: request.manifest,
            sourceHash: LLMTestConstants.rustPluginHash,
            binaryURL: URL(fileURLWithPath: "/tmp/stage1-mock-bin/\(request.manifest.id)"),
            sourcePreview: request.rustSource
        )
    }

    /// 返回迄今捕获的全部编译请求列表。
    func requests() -> [RustPluginCompileRequest] {
        lock.withLock { recorded }
    }
}

/// 严格追踪注册与批准调用次数以验证待审插件在视觉门禁期间绝不提前执行的宿主桩。
actor Stage1TrackingPluginHost: RustPluginHosting {
    nonisolated let pluginsDirectoryURL = URL(fileURLWithPath: "/tmp/stage1-mock-plugins", isDirectory: true)
    private let toolchain: RustToolchainStatus
    private var plugins: [RustPluginSummary] = []
    private(set) var registerCallCount: Int = 0
    private(set) var approveCallCount: Int = 0

    /// 使用预设工具链状态初始化追踪宿主桩。
    init(toolchain: RustToolchainStatus) {
        self.toolchain = toolchain
    }

    /// 返回预设工具链状态。
    func currentToolchainStatus() async -> RustToolchainStatus {
        toolchain
    }

    /// 返回当前已注册的插件摘要数组。
    func listPlugins() async -> [RustPluginSummary] {
        plugins
    }

    /// 模拟本地目录扫描。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        (plugins, toolchain)
    }

    /// 记录注册调用次数并保存插件摘要。
    func registerCompiledPlugin(_ output: RustPluginCompileOutput, autoApprove: Bool) async throws -> RustPluginSummary {
        registerCallCount += 1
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

    /// 记录批准调用次数并更新插件状态。
    func approvePlugin(id: String) async throws -> RustPluginSummary {
        approveCallCount += 1
        guard let idx = plugins.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins[idx].approvalState = .approved
        plugins[idx].enabled = true
        plugins[idx].status = .running
        return plugins[idx]
    }

    /// 切换插件启停状态。
    func setPluginEnabled(id: String, enabled: Bool) async throws -> RustPluginSummary {
        guard let idx = plugins.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins[idx].enabled = enabled
        plugins[idx].status = enabled ? .running : .stopped
        return plugins[idx]
    }

    /// 移除内存插件摘要。
    func removePlugin(id: String) async throws {
        plugins.removeAll { $0.id == id }
    }

    /// 模拟休眠暂停回调。
    func setPaused(_ paused: Bool) async {}

    /// 模拟退出回收回调。
    func stopAll() async {}
}

/// 构造可用本机 Rust 工具链状态夹具。
func makeAvailableStage1Toolchain() -> RustToolchainStatus {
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

/// 构造包含完整 dataContract 与 commandContract 的联合生成草稿 JSON 字符串。
func makeStage1FullContractDraftJSON(rustSource: String) throws -> String {
    let draft = RustPluginGenerationDraft(
        pluginId: LLMTestConstants.stage1ContractPluginId,
        name: LLMTestConstants.rustPluginName,
        description: LLMTestConstants.rustPluginDesc,
        topics: [LLMTestConstants.stage1ContractTopic],
        permissions: PluginPermissions(readSystemMetrics: true),
        intervalMs: LLMTestConstants.rustPluginIntervalMs,
        rustSource: rustSource,
        widgetTitle: LLMTestConstants.rustPluginWidgetTitle,
        sizeHint: .medium,
        html: LLMTestConstants.stage1ContractHTML,
        subscriptions: [],
        actions: [],
        storage: false,
        dataContract: [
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
        commandContract: [
            RustPluginCommandContract(
                name: LLMTestConstants.stage1ContractCommandName,
                label: LLMTestConstants.stage1ContractCommandLabel,
                mutating: false
            ),
        ]
    )
    let data = try JSONEncoder().encode(draft)
    return String(data: data, encoding: .utf8) ?? ""
}

/// 构造轻量编译修复草稿 RustSourceRepairDraft JSON 字符串。
func makeStage1RustRepairDraftJSON(rustSource: String) throws -> String {
    let repair = RustSourceRepairDraft(rustSource: rustSource, permissions: nil)
    let data = try JSONEncoder().encode(repair)
    return String(data: data, encoding: .utf8) ?? ""
}

/// 构造指定标题、HTML 与存储标志的插件沙箱 WidgetDraft JSON 字符串。
func makeStage1SandboxWidgetDraftJSON(title: String, html: String, storage: Bool) throws -> String {
    let payload: [String: Any] = [
        "title": title,
        "renderMode": "sandbox",
        "sizeHint": SizeHint.medium.rawValue,
        "capabilities": [
            "subscriptions": [String](),
            "pluginSubscriptions": [LLMTestConstants.stage1ContractTopic],
            "actions": [String](),
            "storage": storage,
        ],
        "sandboxHtml": html,
    ]
    let data = try JSONSerialization.data(withJSONObject: payload)
    return String(data: data, encoding: .utf8) ?? ""
}

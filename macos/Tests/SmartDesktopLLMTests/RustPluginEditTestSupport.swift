// 提供 Rust 插件原地增量编辑与 Agent 工具测试共用的带源码读取能力的宿主桩与夹具构造器。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM

/// 支持配置本地源码包并记录注册调用的测试插件宿主桩。
actor SourceBundleMockPluginHost: RustPluginHosting {
    nonisolated let pluginsDirectoryURL = URL(fileURLWithPath: "/tmp/edit-mock-plugins", isDirectory: true)
    private let toolchain: RustToolchainStatus
    private var sourceBundlesById: [String: RustPluginSourceBundle]
    private var plugins: [RustPluginSummary] = []
    private(set) var registerCallCount: Int = 0
    private(set) var registeredManifests: [RustPluginManifest] = []

    /// 使用预设工具链状态与磁盘源码包映射初始化测试宿主桩。
    init(
        toolchain: RustToolchainStatus,
        sourceBundlesById: [String: RustPluginSourceBundle] = [:]
    ) {
        self.toolchain = toolchain
        self.sourceBundlesById = sourceBundlesById
    }

    /// 返回预设工具链状态。
    func currentToolchainStatus() async -> RustToolchainStatus {
        toolchain
    }

    /// 返回当前已注册的插件摘要列表。
    func listPlugins() async -> [RustPluginSummary] {
        plugins
    }

    /// 返回内存摘要列表与工具链状态模拟本地扫描。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        (plugins, toolchain)
    }

    /// 按插件标识返回预设源码包供增量编辑与详情透视消费。
    func readPluginSourceBundle(id: String) async -> RustPluginSourceBundle? {
        sourceBundlesById[id]
    }

    /// 记录注册次数、保存注册清单并原地更新插件摘要列表。
    func registerCompiledPlugin(_ output: RustPluginCompileOutput, autoApprove: Bool) async throws -> RustPluginSummary {
        registerCallCount += 1
        registeredManifests.append(output.manifest)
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
            createdAt: LLMTestConstants.editPluginCreatedAtMs,
            updatedAt: LLMTestConstants.rustPluginClockMs
        )
        plugins.removeAll { $0.id == summary.id }
        plugins.append(summary)
        return summary
    }

    /// 模拟批准插件进入运行态。
    func approvePlugin(id: String) async throws -> RustPluginSummary {
        guard let idx = plugins.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins[idx].approvalState = .approved
        plugins[idx].enabled = true
        plugins[idx].status = .running
        return plugins[idx]
    }

    /// 模拟切换插件启停状态。
    func setPluginEnabled(id: String, enabled: Bool) async throws -> RustPluginSummary {
        guard let idx = plugins.firstIndex(where: { $0.id == id }) else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        plugins[idx].enabled = enabled
        plugins[idx].status = enabled ? .running : .stopped
        return plugins[idx]
    }

    /// 移除指定插件内存摘要。
    func removePlugin(id: String) async throws {
        plugins.removeAll { $0.id == id }
    }

    /// 模拟系统休眠暂停回调。
    func setPaused(_ paused: Bool) async {}

    /// 模拟应用退出停机回调。
    func stopAll() async {}
}

/// 构造包含自定义外观、私有状态、绑定插件标识、可选自定义 HTML 与命令白名单的沙箱组件夹具。
func makeBoundPluginWidget(
    id: String = LLMTestConstants.editPluginWidgetId,
    pluginId: String? = LLMTestConstants.editPluginId,
    locked: Bool = false,
    commands: [String] = [LLMTestConstants.editPluginCommandPrimary],
    html: String = LLMTestConstants.editPluginExistingHTML
) -> WidgetInstance {
    let bundle = SandboxMetadata(
        bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
        html: html,
        cspProfile: CoreConstants.sandboxStrictCSPProfile,
        auditedAt: LLMTestConstants.editPluginCreatedAtMs,
        contentHash: LLMTestConstants.rustPluginHash
    )
    let appearance = WidgetAppearance(
        preset: .tintedFrost,
        accentOverride: LLMTestConstants.editPluginAccentHex
    )
    return WidgetInstance(
        id: id,
        title: LLMTestConstants.editPluginWidgetTitle,
        source: .userPrompt,
        status: .active,
        locked: locked,
        sizeHint: .medium,
        grid: GridRect(
            x: LLMTestConstants.editPluginOriginalGridX,
            y: LLMTestConstants.editPluginOriginalGridY,
            w: LLMTestConstants.editPluginOriginalGridW,
            h: LLMTestConstants.editPluginOriginalGridH
        ),
        priorityScore: 0.9,
        userPrompt: LLMTestConstants.rustPluginPrompt,
        pluginId: pluginId,
        capabilities: WidgetCapabilities(
            subscriptions: [],
            pluginSubscriptions: [LLMTestConstants.editPluginTopic],
            pluginCommands: commands,
            actions: [],
            storage: false
        ),
        state: ["unit": .string("celsius"), "alertThreshold": .int(80)],
        appearance: appearance,
        version: LLMTestConstants.editPluginInitialVersion,
        createdAt: LLMTestConstants.editPluginCreatedAtMs,
        updatedAt: LLMTestConstants.editPluginCreatedAtMs,
        lastInteractedAt: LLMTestConstants.editPluginCreatedAtMs,
        payload: .sandbox(bundle)
    )
}

/// 构造默认单文件或 Cargo 多文件既有插件的磁盘源码包夹具，支持注入来源、版本、配置规格与执行引擎。
func makeExistingPluginSourceBundle(
    pluginId: String = LLMTestConstants.editPluginId,
    buildKind: PluginBuildKind = .rustcSingle,
    source: PluginSource = .aiGenerated,
    version: String = CoreConstants.pluginDefaultVersion,
    configSchema: [PluginFieldSpec]? = nil,
    executionEngine: PluginExecutionEngine? = nil,
    rustSource: String = LLMTestConstants.editPluginExistingRustSource
) -> RustPluginSourceBundle {
    let manifest = RustPluginManifest(
        id: pluginId,
        name: LLMTestConstants.rustPluginName,
        description: LLMTestConstants.rustPluginDesc,
        version: version,
        buildKind: buildKind,
        source: source,
        topics: [LLMTestConstants.editPluginTopic],
        permissions: PluginPermissions(readSystemMetrics: true),
        intervalMs: LLMTestConstants.editPluginIntervalMs,
        commands: [
            PluginCommandSpec(
                name: LLMTestConstants.editPluginCommandPrimary,
                label: LLMTestConstants.stage1ContractCommandLabel,
                mutating: false
            ),
        ],
        configSchema: configSchema,
        samplePayloads: [
            LLMTestConstants.editPluginTopic: [
                "tempC": .double(LLMTestConstants.editPluginSampleTempC),
                "gpuLoad": .int(LLMTestConstants.editPluginSampleGpuLoad),
            ],
        ],
        executionEngine: executionEngine
    )
    return RustPluginSourceBundle(
        manifest: manifest,
        rustSource: rustSource
    )
}

/// 构造包含大量合规液态玻璃结构与末尾完整订阅脚本及哨兵标记的大尺寸沙箱 HTML 夹具。
func makeLargeSandboxPluginHTML(repeatCount: Int) -> String {
    let padding = String(repeating: LLMTestConstants.editPluginLargeHTMLPaddingChunk, count: repeatCount)
    let topic = LLMTestConstants.editPluginTopic
    let command = LLMTestConstants.editPluginCommandPrimary
    let sentinel = LLMTestConstants.editPluginLargeHTMLTailScriptSentinel
    return """
    <div class="sd-widget-root"><div class="sd-hero-value" id="t">--</div><div class="sd-sub-label" id="m">--</div><button class="sd-btn" id="b">Refresh</button>\(padding)</div><script>const sdSentinel='\(sentinel)'; window.SmartDesktop.subscribe('\(topic)', function(d){ document.getElementById('t').textContent = String(d.tempC); document.getElementById('m').textContent = String(d.memPercent) + '% ' + String(d.gpuLoad); }); document.getElementById('b').addEventListener('click', function(){ window.SmartDesktop.plugin.invoke('\(command)', {}); });</script>
    """
}

/// 构造用于验证元数据跨编辑与自愈保留的非空插件配置表单规格列表。
func makeCustomPluginConfigSchema() -> [PluginFieldSpec] {
    [
        PluginFieldSpec(
            key: LLMTestConstants.editPluginConfigFieldKey,
            label: LLMTestConstants.editPluginConfigFieldLabel,
            type: .enum,
            required: true,
            defaultValue: .string(LLMTestConstants.editPluginConfigFieldDefault),
            options: LLMTestConstants.editPluginConfigFieldOptions,
            description: LLMTestConstants.editPluginConfigFieldDescription
        ),
    ]
}

/// 构造增量编辑草稿共用的标准数据契约与双向指令契约对。
func makeEditPluginContracts(
    for topic: String
) -> (dataContract: [RustPluginTopicContract], commandContract: [RustPluginCommandContract]) {
    let dataContract = [
        RustPluginTopicContract(
            topic: topic,
            fields: [
                RustPluginFieldContract(name: "tempC", type: .number),
                RustPluginFieldContract(name: "gpuLoad", type: .number),
                RustPluginFieldContract(name: "memPercent", type: .number),
            ],
            samplePayload: [
                "tempC": .double(LLMTestConstants.editPluginSampleTempC),
                "gpuLoad": .int(LLMTestConstants.editPluginSampleGpuLoad),
                "memPercent": .int(LLMTestConstants.editPluginSampleMemPercent),
            ]
        ),
    ]
    let commandContract = [
        RustPluginCommandContract(
            name: LLMTestConstants.editPluginCommandPrimary,
            label: LLMTestConstants.stage1ContractCommandLabel,
            mutating: false
        ),
    ]
    return (dataContract, commandContract)
}

/// 构造显式保留 null 键值的 RustPluginEditDraft JSON 字符串以验证严格模式单边与双边透传。
func makeEditDraftJSONWithExplicitNulls(
    pluginId: String = LLMTestConstants.editPluginId,
    topics: [String]? = nil,
    rustSource: String?,
    html: String?,
    intervalMs: Int = LLMTestConstants.editPluginUpdatedIntervalMs
) throws -> String {
    let resolvedTopics = topics ?? ["plugin.\(pluginId).cpu-temp"]
    let contracts = makeEditPluginContracts(for: resolvedTopics.first ?? LLMTestConstants.editPluginTopic)
    let draft = RustPluginEditDraft(
        pluginId: pluginId,
        name: LLMTestConstants.rustPluginName,
        description: LLMTestConstants.rustPluginDesc,
        topics: resolvedTopics,
        permissions: PluginPermissions(readSystemMetrics: true),
        intervalMs: intervalMs,
        rustSource: rustSource,
        widgetTitle: LLMTestConstants.editPluginUpdatedWidgetTitle,
        sizeHint: .medium,
        html: html,
        subscriptions: [],
        actions: [],
        storage: false,
        dataContract: contracts.dataContract,
        commandContract: contracts.commandContract
    )
    let encoded = try JSONEncoder().encode(draft)
    guard var object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] else {
        return ""
    }
    if rustSource == nil {
        object[LLMTestConstants.editPluginJSONKeyRustSource] = NSNull()
    }
    if html == nil {
        object[LLMTestConstants.editPluginJSONKeyHTML] = NSNull()
    }
    let finalData = try JSONSerialization.data(withJSONObject: object)
    return String(data: finalData, encoding: .utf8) ?? ""
}

/// 构造增量修改后的 RustPluginGenerationDraft JSON 字符串（支持篡改 pluginId 负例）。
func makeEditedPluginDraftJSON(
    pluginId: String = LLMTestConstants.editPluginId,
    rustSource: String = LLMTestConstants.editPluginUpdatedRustSource,
    html: String = LLMTestConstants.editPluginUpdatedHTML,
    intervalMs: Int = LLMTestConstants.editPluginUpdatedIntervalMs
) throws -> String {
    let topic = "plugin.\(pluginId).cpu-temp"
    let effectiveRust = pluginId == LLMTestConstants.editPluginId
        ? rustSource
        : rustSource.replacingOccurrences(of: LLMTestConstants.editPluginTopic, with: topic)
    let effectiveHTML = pluginId == LLMTestConstants.editPluginId
        ? html
        : html.replacingOccurrences(of: LLMTestConstants.editPluginTopic, with: topic)
    let draft = RustPluginGenerationDraft(
        pluginId: pluginId,
        name: LLMTestConstants.rustPluginName,
        description: LLMTestConstants.rustPluginDesc,
        topics: [topic],
        permissions: PluginPermissions(readSystemMetrics: true),
        intervalMs: intervalMs,
        rustSource: effectiveRust,
        widgetTitle: LLMTestConstants.editPluginUpdatedWidgetTitle,
        sizeHint: .medium,
        html: effectiveHTML,
        subscriptions: [],
        actions: [],
        storage: false,
        dataContract: [
            RustPluginTopicContract(
                topic: topic,
                fields: [
                    RustPluginFieldContract(name: "tempC", type: .number),
                    RustPluginFieldContract(name: "gpuLoad", type: .number),
                    RustPluginFieldContract(name: "memPercent", type: .number),
                ],
                samplePayload: [
                    "tempC": .double(LLMTestConstants.editPluginSampleTempC),
                    "gpuLoad": .int(LLMTestConstants.editPluginSampleGpuLoad),
                    "memPercent": .int(LLMTestConstants.editPluginSampleMemPercent),
                ]
            ),
        ],
        commandContract: [
            RustPluginCommandContract(
                name: LLMTestConstants.editPluginCommandPrimary,
                label: LLMTestConstants.stage1ContractCommandLabel,
                mutating: false
            ),
        ]
    )
    let data = try JSONEncoder().encode(draft)
    return String(data: data, encoding: .utf8) ?? ""
}

/// 构造指定插件订阅与插件命令字段（可缺省模拟模型漏填）的纯前端微调草稿 JSON 字符串。
func makePureUITweakDraftJSON(
    title: String = LLMTestConstants.editPluginUITweakedTitle,
    html: String = LLMTestConstants.editPluginUITweakedHTML,
    pluginSubscriptions: [String]? = nil,
    pluginCommands: [String]? = nil
) throws -> String {
    var caps: [String: Any] = [
        "subscriptions": [String](),
        "actions": [String](),
        "storage": false,
    ]
    if let pluginSubscriptions {
        caps["pluginSubscriptions"] = pluginSubscriptions
    }
    if let pluginCommands {
        caps["pluginCommands"] = pluginCommands
    }
    let payload: [String: Any] = [
        "title": title,
        "renderMode": "sandbox",
        "sizeHint": SizeHint.medium.rawValue,
        "capabilities": caps,
        "sandboxHtml": html,
    ]
    let data = try JSONSerialization.data(withJSONObject: payload)
    return String(data: data, encoding: .utf8) ?? ""
}

/// 使用任意任务队列构造离线隔离的大模型网关与可检查请求历史的提供者桩。
func makeIsolatedEditGateway(
    queues: [LLMTaskKind: [Result<String, SmartDesktopError>]]
) -> (gateway: LLMGateway, provider: TaskScriptedProvider) {
    let provider = TaskScriptedProvider(id: LLMConstants.providerIdAntigravity, queues: queues)
    let unused = TaskScriptedProvider(id: LLMTestConstants.unusedProviderId, queues: [:])
    let gateway = LLMGateway(
        preferences: AIProviderPreferences(selectedProvider: .antigravity),
        antigravityProvider: provider,
        codexProvider: unused,
        localProvider: unused,
        geminiProvider: unused
    )
    return (gateway, provider)
}

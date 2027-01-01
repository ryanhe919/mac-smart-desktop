// 提供大型组件草稿构造、离屏审校快照捕获桩及 Rust 插件大尺寸编辑夹具辅助函数。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 记录离屏验证器每轮收到的模拟快照以便断言聚焦组件的仿真尺寸与档位演进。
final class RecordedSnapshotBox: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [StateSnapshot] = []

    /// 追加单轮离屏审校接收到的模拟状态快照。
    func append(_ snapshot: StateSnapshot) {
        lock.withLock { items.append(snapshot) }
    }

    /// 读取迄今捕获的全部模拟状态快照列表。
    func all() -> [StateSnapshot] {
        lock.withLock { items }
    }
}

/// 构造无预锁种子组件干扰的纯净内存 SQLite 桌面状态服务供大型组件落位与仿真测试使用。
@MainActor
func makeUnlockedDesktopService() throws -> DesktopStateService {
    try DesktopStateService(database: SQLiteDatabase.inMemory())
}

/// 将测试字典稳定编码为 UTF-8 JSON 字符串。
func encodeLargeWidgetJSONObject(_ object: [String: Any]) throws -> String {
    let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    return try #require(String(data: data, encoding: .utf8))
}

/// 构造指定标题、档位与可选建议尺寸的合法沙箱小组件草稿 JSON 文本。
func makeLargeSandboxDraftJSON(
    title: String,
    sizeHint: String,
    preferredSize: WidgetGridSize?
) throws -> String {
    var payload: [String: Any] = [
        "title": title,
        "renderMode": "sandbox",
        "sizeHint": sizeHint,
        "capabilities": [
            "subscriptions": ["system.time"],
            "actions": [],
            "storage": false,
        ],
        "sandboxHtml": LLMTestConstants.largeCleanSandboxHTML,
        "rationale": title,
    ]
    if let preferredSize {
        payload["preferredSize"] = ["w": preferredSize.w, "h": preferredSize.h]
    }
    return try encodeLargeWidgetJSONObject(payload)
}

/// 构造携带或省略 preferredSize 的合法 Rust 插件新建草稿 JSON 文本。
func makeLargeRustPluginDraftJSON(title: String, preferredSize: WidgetGridSize?) throws -> String {
    var payload: [String: Any] = [
        "pluginId": LLMTestConstants.rustPluginId,
        "name": title,
        "description": LLMTestConstants.largePluginDescription,
        "topics": [LLMTestConstants.rustPluginTopic],
        "intervalMs": LLMTestConstants.largePluginSampleIntervalMs,
        "permissions": [
            "readSystemMetrics": true,
            "readFilesystemPaths": [],
            "networkLocalhost": false,
            "spawnSubprocess": false,
        ],
        "rustSource": LLMTestConstants.editPluginExistingRustSource,
        "widgetTitle": title,
        "sizeHint": LLMTestConstants.largePluginSizeHintXL,
        "html": LLMTestConstants.editPluginExistingHTML,
    ]
    if let preferredSize {
        payload["preferredSize"] = ["w": preferredSize.w, "h": preferredSize.h]
    }
    return try encodeLargeWidgetJSONObject(payload)
}

/// 构造用于解码兼容性测试的轻量 Rust 插件增量编辑草稿 JSON 文本。
func makeLargeRustPluginEditJSON(title: String, preferredSize: WidgetGridSize?) throws -> String {
    var payload: [String: Any] = [
        "pluginId": LLMTestConstants.rustPluginId,
        "name": title,
        "description": LLMTestConstants.largePluginDescription,
        "topics": [LLMTestConstants.rustPluginTopic],
        "intervalMs": LLMTestConstants.largePluginSampleIntervalMs,
        "permissions": [
            "readSystemMetrics": true,
            "readFilesystemPaths": [],
            "networkLocalhost": false,
            "spawnSubprocess": false,
        ],
        "rustSource": NSNull(),
        "widgetTitle": title,
        "sizeHint": LLMTestConstants.largePluginSizeHintXL,
        "html": NSNull(),
    ]
    if let preferredSize {
        payload["preferredSize"] = ["w": preferredSize.w, "h": preferredSize.h]
    }
    return try encodeLargeWidgetJSONObject(payload)
}

/// 构造带完整数据与指令契约及可选 preferredSize 的绑定插件增量编辑草稿 JSON 文本。
func makeBoundRustEditDraftWithPreferredSize(_ preferredSize: WidgetGridSize?) throws -> String {
    let contracts = makeEditPluginContracts(for: LLMTestConstants.editPluginTopic)
    let draft = RustPluginEditDraft(
        pluginId: LLMTestConstants.editPluginId,
        name: LLMTestConstants.rustPluginName,
        description: LLMTestConstants.rustPluginDesc,
        topics: [LLMTestConstants.editPluginTopic],
        permissions: PluginPermissions(readSystemMetrics: true),
        intervalMs: LLMTestConstants.editPluginUpdatedIntervalMs,
        rustSource: LLMTestConstants.editPluginUpdatedRustSource,
        widgetTitle: LLMTestConstants.editPluginUpdatedWidgetTitle,
        sizeHint: .medium,
        html: LLMTestConstants.editPluginUpdatedHTML,
        subscriptions: [],
        actions: [],
        storage: false,
        dataContract: contracts.dataContract,
        commandContract: contracts.commandContract,
        preferredSize: preferredSize
    )
    let data = try JSONEncoder().encode(draft)
    return try #require(String(data: data, encoding: .utf8))
}

/// 构造绑定本地模拟编译器、源码宿主桩与隔离网关的 Rust 插件增量编辑服务实例。
@MainActor
func makeRustEditLargeService(
    store: DesktopStateService,
    draftJSON: String
) -> RustPluginGenerationService {
    let toolchain = makeAvailableStage1Toolchain()
    let compiler = Stage1MockCompiler(toolchain: toolchain)
    let host = SourceBundleMockPluginHost(
        toolchain: toolchain,
        sourceBundlesById: [LLMTestConstants.editPluginId: makeExistingPluginSourceBundle()]
    )
    let (gateway, _) = makeIsolatedEditGateway(
        queues: [.rustPluginCodeGen: [.success(draftJSON)]]
    )
    return RustPluginGenerationService(
        store: store,
        gateway: gateway,
        compiler: compiler,
        host: host,
        autoApproveEnabled: { false }
    )
}

/// 构造指定标识、标题、网格与锁态的轻量沙箱小组件测试夹具。
func makeLargeSandboxWidget(
    id: String,
    title: String,
    rect: GridRect,
    locked: Bool
) -> WidgetInstance {
    WidgetInstance(
        id: id,
        title: title,
        source: .userPrompt,
        status: .active,
        locked: locked,
        sizeHint: LayoutSolver.inferredSizeHint(for: rect),
        grid: rect,
        priorityScore: LLMTestConstants.largeTweakPriority,
        userPrompt: LLMTestConstants.largeCreatePrompt,
        capabilities: WidgetCapabilities(subscriptions: [.systemTime], actions: [], storage: false),
        state: [:],
        version: LLMTestConstants.initialWidgetVersion,
        createdAt: LLMTestConstants.auditTimestampMs,
        updatedAt: LLMTestConstants.auditTimestampMs,
        lastInteractedAt: LLMTestConstants.auditTimestampMs,
        payload: .sandbox(
            SandboxMetadata(
                html: LLMTestConstants.largeCleanSandboxHTML,
                auditedAt: LLMTestConstants.auditTimestampMs,
                contentHash: String(
                    repeating: LLMTestConstants.oversizedFillChar,
                    count: LLMTestConstants.expectedSHA256Length
                )
            )
        )
    )
}

/// 构造前两轮上报 overflowClipping 缺陷、第三轮干净通过的离屏验证器桩。
func makeOverflowThenCleanVerifier(captured: RecordedSnapshotBox) -> ScriptedVisualVerifier {
    ScriptedVisualVerifier { snapshot, index in
        captured.append(snapshot)
        let focusId = snapshot.widgets.last?.id ?? LLMTestConstants.largeTweakWidgetId
        let pngs = [
            Data(LLMTestConstants.round1CapturedPNGBytes),
            Data(LLMTestConstants.round2CapturedPNGBytes),
            Data(LLMTestConstants.round3CapturedPNGBytes),
        ]
        let png = pngs[min(index, pngs.count - 1)]
        let issues: [DOMVisualIssue] = index < LLMTestConstants.largeOverflowTriggerRounds
            ? [DOMVisualIssue(widgetId: focusId, kind: .overflowClipping, detail: LLMTestConstants.largeOverflowDetail)]
            : []
        return VisualCaptureResult(
            pngData: png,
            domIssues: issues,
            captureLatencyMs: LLMTestConstants.scriptedLatencyMs
        )
    }
}

/// 构造两轮无 DOM 硬缺陷且逐轮记录仿真快照的离屏验证器桩。
func makeTwoRoundRefinerVerifier(captured: RecordedSnapshotBox) -> ScriptedVisualVerifier {
    ScriptedVisualVerifier { snapshot, index in
        captured.append(snapshot)
        let pngs = [
            Data(LLMTestConstants.round1CapturedPNGBytes),
            Data(LLMTestConstants.round2CapturedPNGBytes),
        ]
        return VisualCaptureResult(
            pngData: pngs[min(index, pngs.count - 1)],
            domIssues: [],
            captureLatencyMs: LLMTestConstants.scriptedLatencyMs
        )
    }
}

/// 构造三轮均返回 L 档沙箱草稿及对应低-低-高视觉评审结果的提供者桩。
func makeOverflowPromotionProvider() throws -> TaskScriptedProvider {
    let r1 = try makeLargeSandboxDraftJSON(
        title: LLMTestConstants.largePromoteRound1Title,
        sizeHint: LLMTestConstants.largePluginSizeHintL,
        preferredSize: nil
    )
    let r2 = try makeLargeSandboxDraftJSON(
        title: LLMTestConstants.largePromoteRound2Title,
        sizeHint: LLMTestConstants.largePluginSizeHintL,
        preferredSize: nil
    )
    let r3 = try makeLargeSandboxDraftJSON(
        title: LLMTestConstants.largePromoteRound3Title,
        sizeHint: LLMTestConstants.largePluginSizeHintL,
        preferredSize: nil
    )
    return TaskScriptedProvider(
        id: LLMConstants.providerIdAntigravity,
        queues: [
            .widgetSandboxCodeGen: [.success(r1), .success(r2), .success(r3)],
            .visualReview: [
                .success(LLMTestConstants.visionScore68JSON),
                .success(LLMTestConstants.visionScore68JSON),
                .success(LLMTestConstants.visionScore86JSON),
            ],
        ]
    )
}

/// 构造首轮输出 8×6 建议尺寸、次轮省略 preferredSize 且视觉分数先 68 后 86 的双轮精修提供者桩。
func makeTwoRoundCustom8x6Provider() throws -> TaskScriptedProvider {
    let round1JSON = try makeLargeSandboxDraftJSON(
        title: LLMTestConstants.largeDraftTitle,
        sizeHint: LLMTestConstants.largePluginSizeHintXL,
        preferredSize: WidgetGridSize(w: LLMTestConstants.largeDraftCustomW, h: LLMTestConstants.largeDraftCustomH)
    )
    let round2JSON = try makeLargeSandboxDraftJSON(
        title: LLMTestConstants.largeRefineRound2Title,
        sizeHint: LLMTestConstants.largePluginSizeHintXL,
        preferredSize: nil
    )
    return TaskScriptedProvider(
        id: LLMConstants.providerIdAntigravity,
        queues: [
            .widgetSandboxCodeGen: [.success(round1JSON), .success(round2JSON)],
            .visualReview: [
                .success(LLMTestConstants.visionScore68JSON),
                .success(LLMTestConstants.visionScore86JSON),
            ],
        ]
    )
}

/// 在纯净内存桌面铺满目标 4×2 组件与四枚未锁邻居共 96 格以构造任意扩容均需驱逐邻居的拥挤测试夹具。
@MainActor
func seedCrowdedDesktopForTweak(
    in store: DesktopStateService
) throws -> (targetId: String, initialRect: GridRect, neighborRects: [String: GridRect]) {
    let initialRect = GridRect(
        x: 0,
        y: 0,
        w: LLMTestConstants.largeTweakInitialW,
        h: LLMTestConstants.largeTweakInitialH
    )
    let target = makeLargeSandboxWidget(
        id: LLMTestConstants.largeCrowdedTweakWidgetId,
        title: LLMTestConstants.largeTweakInitialTitle,
        rect: initialRect,
        locked: false
    )
    var widgets = [target]
    var neighborRects: [String: GridRect] = [:]
    for (index, rect) in LLMTestConstants.largeCrowdedNeighborRects.enumerated() {
        let neighborId = "\(LLMTestConstants.largeCrowdedNeighborPrefix)\(index)"
        let neighbor = makeLargeSandboxWidget(id: neighborId, title: neighborId, rect: rect, locked: false)
        widgets.append(neighbor)
        neighborRects[neighborId] = rect
    }
    let checkpoint = DesktopCheckpoint(
        activeWidgets: widgets,
        archivedWidgets: [],
        capturedAtMs: LLMTestConstants.auditTimestampMs
    )
    _ = try store.restoreCheckpoint(checkpoint, updatedAtMs: LLMTestConstants.auditTimestampMs)
    return (target.id, initialRect, neighborRects)
}

/// 使用单通道沙箱草稿响应列表构造关闭离屏验证的轻量 WidgetGenerationService 实例。
func makeOfflineSandboxGenerationService(
    store: DesktopStateService,
    sandboxDrafts: [String]
) -> WidgetGenerationService {
    let provider = TaskScriptedProvider(
        id: LLMConstants.providerIdAntigravity,
        queues: [.widgetSandboxCodeGen: sandboxDrafts.map { .success($0) }]
    )
    return WidgetGenerationService(
        store: store,
        gateway: makeSingleCLIProviderGateway(provider),
        visualVerifier: nil
    )
}

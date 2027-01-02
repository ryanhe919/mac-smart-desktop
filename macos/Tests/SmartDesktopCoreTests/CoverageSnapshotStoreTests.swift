// 覆盖 M0SnapshotStore 全生命周期、外观更新与 SnapshotStoring 协议默认实现及错误边界。
import Foundation
import SmartDesktopCore
import Testing

/// 定义 SnapshotStore 覆盖率补齐测试使用的集中常量。
private enum CoverageSnapshotConstants {
    static let fixedTimestampSeconds: TimeInterval = 1_700_000_000 // 固定测试时钟基准秒数
    static let fixedTimestampMs: Int64 = 1_700_000_000_000 // 固定测试时钟基准毫秒时间戳
    static let missingWidgetId: String = "widget-does-not-exist" // 验证 widgetNotFound 的缺失组件标识
    static let generatedWidgetId: String = "widget-generated-cov" // 新建与更新生成组件的测试标识
    static let generatedTitleInitial: String = "Coverage Card" // 新建生成组件初始标题
    static let generatedTitleUpdated: String = "Coverage Card Updated" // 更新后生成组件标题
    static let pluginId: String = "cov-plugin" // 插件状态与信号测试插件标识
    static let pluginTopic: String = "plugin.cov-plugin.metrics" // 合法插件遥测主题
    static let stalePluginTopic: String = "plugin.stale-plugin.metrics" // 待被过滤的过期插件主题
    static let activeAssetRef: String = "asset-active-01" // 活跃组件引用的背景图资产标识
    static let archivedAssetRef: String = "asset-archived-02" // 归档组件引用的背景图资产标识
    static let defaultAssetRef: String = "asset-default-03" // 默认外观引用的背景图资产标识
    static let invalidHexColor: String = "not-a-hex" // 触发外观校验失败的非法色值
    static let validHexColor: String = "#1A2B3C" // 合法六位十六进制色值
    static let memoryKey: String = "focus_style" // 测试记忆键名
    static let memoryValue: String = "compact" // 测试记忆内容
    static let pluginSignalTsMs: Int64 = 1_700_000_050_000 // 插件信号测试时间戳
    static let preferredGridRect: GridRect = .init(x: 0, y: 0, w: 4, h: 3) // 首选落位测试矩形
    static let sandboxHtml: String = "<div>cov</div>" // 生成组件最小沙箱 HTML 样本
    static let sandboxHash: String = "cov-hash" // 生成组件最小沙箱哈希样本
}

/// 仅实现 SnapshotStoring 必要成员以验证协议扩展全部默认降级行为的最小测试替身。
@MainActor
private final class MinimalSnapshotStoreStub: SnapshotStoring {
    var snapshot: StateSnapshot
    private(set) var lastUpsertedIsNew: Bool?
    private(set) var lastAppliedPlacements: [String: GridRect] = [:]
    private(set) var lastAppliedArchivedIds: [String] = []

    /// 使用初始状态快照初始化最小测试替身。
    init(snapshot: StateSnapshot) { self.snapshot = snapshot }
    /// 返回当前持有的状态快照。
    func currentSnapshot() -> StateSnapshot { snapshot }
    /// 按标识查找活跃组件。
    func widget(id: String) -> WidgetInstance? { snapshot.widgets.first { $0.id == id } }
    /// 返回目标组件能力声明或在缺失时抛错。
    func capabilities(for widgetId: String) throws -> WidgetCapabilities {
        guard let item = widget(id: widgetId) else { throw SmartDesktopError.widgetNotFound(widgetId) }
        return item.capabilities
    }

    /// 占位抛出组件未找到错误以满足协议要求。
    func setLocked(widgetId: String, locked _: Bool) throws -> WidgetInstance { throw SmartDesktopError.widgetNotFound(widgetId) }
    /// 占位抛出组件未找到错误以满足协议要求。
    func updatePlacement(widgetId: String, grid _: GridRect, locked _: Bool) throws -> WidgetInstance { throw SmartDesktopError.widgetNotFound(widgetId) }
    /// 占位抛出组件未找到错误以满足协议要求。
    func updateState(widgetId: String, state _: JSONObject) throws -> WidgetUpdateStateResult { throw SmartDesktopError.widgetNotFound(widgetId) }
    /// 占位返回当前快照以满足协议要求。
    func archiveWidget(widgetId _: String) throws -> StateSnapshot { snapshot }
    /// 占位返回当前快照以满足协议要求。
    func restoreWidget(widgetId _: String, locked _: Bool) throws -> StateSnapshot { snapshot }
    /// 占位返回当前快照以满足协议要求。
    func deleteWidget(widgetId _: String) throws -> StateSnapshot { snapshot }
    /// 记录调用状态并返回当前快照以验证协议默认委托。
    func upsertGeneratedWidget(_: WidgetInstance, isNew: Bool) throws -> StateSnapshot {
        lastUpsertedIsNew = isNew
        return snapshot
    }

    /// 记录布局提交入参并返回当前快照以验证协议默认委托。
    func applyAILayout(placements: [String: GridRect], archiveWidgetIds: [String], allowMovingLocked _: Bool, updatedAtMs _: Int64) throws -> StateSnapshot {
        lastAppliedPlacements = placements
        lastAppliedArchivedIds = archiveWidgetIds
        return snapshot
    }

    /// 占位恢复检查点并返回当前快照。
    func restoreCheckpoint(_ checkpoint: DesktopCheckpoint, updatedAtMs _: Int64) throws -> StateSnapshot {
        snapshot.widgets = checkpoint.activeWidgets
        snapshot.archivedWidgets = checkpoint.archivedWidgets
        return snapshot
    }

    /// 原样返回输入主题状态。
    func updateTheme(_ theme: ThemeState) -> ThemeState { theme }
    /// 原样返回输入窗口模式。
    func updateWindowMode(_ mode: WindowMode) -> WindowMode { mode }
    /// 原样返回输入规划器状态。
    func updatePlannerStatus(_ status: PlannerStatusPayload) -> PlannerStatusPayload { status }
    /// 返回当前系统时间信号数据。
    func refreshSystemTime() -> SystemTimeData { snapshot.signals.systemTime }
    /// 构造并返回插件状态变更负载。
    func updatePluginState(plugins: [RustPluginSummary], rustToolchain: RustToolchainStatus) -> PluginStateChangedPayload {
        PluginStateChangedPayload(plugins: plugins, rustToolchain: rustToolchain)
    }

    /// 原样返回输入插件信号。
    func updatePluginSignal(_ signal: PluginSignalData) -> PluginSignalData { signal }
    /// 占位返回当前快照以满足协议要求。
    func removePluginData(pluginId _: String, removeBoundWidgets _: Bool) throws -> StateSnapshot { snapshot }
}

/// 覆盖 M0SnapshotStore、外观扩展与 SnapshotStoring 协议默认方法的测试套件。
@MainActor
struct CoverageSnapshotStoreTests {
    /// 验证 M0SnapshotStore 外观更新覆盖不存在报错、非法参数报错、单卡、全桌默认继承与资产汇总。
    @Test
    func m0SnapshotStoreAppearanceUpdatesDefaultAndAssetRefs() throws {
        let store = makeStore()
        let firstId = try #require(store.currentSnapshot().widgets.first?.id)
        let secondId = try #require(store.currentSnapshot().widgets.dropFirst().first?.id)

        #expect {
            try store.updateWidgetAppearance(id: CoverageSnapshotConstants.missingWidgetId, appearance: nil, applyToAll: false, setAsDefault: false)
        } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }

        let invalid = WidgetAppearance(accentOverride: CoverageSnapshotConstants.invalidHexColor)
        #expect {
            try store.updateWidgetAppearance(id: firstId, appearance: invalid, applyToAll: false, setAsDefault: false)
        } throws: { ($0 as? SmartDesktopError)?.code == .invalidParams }

        let activeStyle = makeImageAppearance(assetRef: CoverageSnapshotConstants.activeAssetRef)
        let single = try store.updateWidgetAppearance(id: firstId, appearance: activeStyle, applyToAll: false, setAsDefault: false)
        #expect(single.widget.appearance == activeStyle)

        let archivedStyle = makeImageAppearance(assetRef: CoverageSnapshotConstants.archivedAssetRef)
        _ = try store.updateWidgetAppearance(id: secondId, appearance: archivedStyle, applyToAll: false, setAsDefault: false)
        _ = try store.archiveWidget(widgetId: secondId)

        let defaultStyle = makeImageAppearance(assetRef: CoverageSnapshotConstants.defaultAssetRef)
        let bulk = try store.updateWidgetAppearance(id: firstId, appearance: defaultStyle, applyToAll: true, setAsDefault: true)
        #expect(bulk.snapshot.widgets.allSatisfy { $0.appearance == defaultStyle })
        let refs = store.referencedWidgetAssetRefs()
        #expect(refs.contains(CoverageSnapshotConstants.archivedAssetRef))
        #expect(refs.contains(CoverageSnapshotConstants.defaultAssetRef))

        let inserted = makeGeneratedWidget(id: CoverageSnapshotConstants.generatedWidgetId, pluginId: nil)
        let afterInsert = try store.upsertGeneratedWidget(inserted, isNew: true)
        #expect(afterInsert.widgets.first { $0.id == CoverageSnapshotConstants.generatedWidgetId }?.appearance == defaultStyle)
    }

    /// 验证 M0SnapshotStore 能力查询、归档、恢复、删除与缺失标识错误分支。
    @Test
    func m0SnapshotStoreCapabilitiesArchiveRestoreDeleteAndErrorPaths() throws {
        let store = makeStore()
        #expect(!M0SnapshotStore.defaultWorkspaceRoot().path.isEmpty)
        #expect(!M0SnapshotStore.discoverInitialProjects(in: nil, fallbackTimestampMs: 100).isEmpty)

        let missingId = CoverageSnapshotConstants.missingWidgetId
        #expect { try store.capabilities(for: missingId) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
        #expect { try store.archiveWidget(widgetId: missingId) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
        #expect { try store.restoreWidget(widgetId: missingId, locked: false) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
        #expect { try store.deleteWidget(widgetId: missingId) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
        #expect { try store.updateState(widgetId: missingId, state: [:]) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }

        let targetId = try #require(store.currentSnapshot().widgets.first?.id)
        let caps = try store.capabilities(for: targetId)
        #expect(caps.storage == store.widget(id: targetId)?.capabilities.storage)

        let archivedSnap = try store.archiveWidget(widgetId: targetId)
        #expect(archivedSnap.archivedWidgets.first?.id == targetId)
        let restoredSnap = try store.restoreWidget(widgetId: targetId, locked: true)
        #expect(restoredSnap.widgets.first { $0.id == targetId }?.locked == true)

        _ = try store.archiveWidget(widgetId: targetId)
        let afterDeleteArchived = try store.deleteWidget(widgetId: targetId)
        #expect(!afterDeleteArchived.archivedWidgets.contains { $0.id == targetId })

        let activeToDelete = try #require(store.currentSnapshot().widgets.first?.id)
        let afterDeleteActive = try store.deleteWidget(widgetId: activeToDelete)
        #expect(!afterDeleteActive.widgets.contains { $0.id == activeToDelete })
    }

    /// 验证 M0SnapshotStore 生成组件落位、更新、局部重排、规划状态与插件信号生命周期清理。
    @Test
    func m0SnapshotStoreGeneratedUpsertReflowAndPluginLifecycle() throws {
        let store = makeStore()
        let firstWidget = try #require(store.currentSnapshot().widgets.first)
        let movedSnap = try store.applyPlacementWithLocalReflow(
            placements: [firstWidget.id: CoverageSnapshotConstants.preferredGridRect],
            allowMovingLocked: true,
            updatedAtMs: CoverageSnapshotConstants.fixedTimestampMs + 10
        )
        #expect(movedSnap.widgets.first { $0.id == firstWidget.id }?.grid == CoverageSnapshotConstants.preferredGridRect)

        let generated = makeGeneratedWidget(id: CoverageSnapshotConstants.generatedWidgetId, pluginId: CoverageSnapshotConstants.pluginId)
        let inserted = try store.upsertGeneratedWidget(generated, isNew: true, preferredGrid: CoverageSnapshotConstants.preferredGridRect)
        #expect(inserted.widgets.contains { $0.id == CoverageSnapshotConstants.generatedWidgetId })

        var updatedDraft = generated
        updatedDraft.title = CoverageSnapshotConstants.generatedTitleUpdated
        let updated = try store.upsertGeneratedWidget(updatedDraft, isNew: false)
        #expect(updated.widgets.first { $0.id == CoverageSnapshotConstants.generatedWidgetId }?.title == CoverageSnapshotConstants.generatedTitleUpdated)

        let ghost = makeGeneratedWidget(id: CoverageSnapshotConstants.missingWidgetId, pluginId: nil)
        #expect { try store.upsertGeneratedWidget(ghost, isNew: false) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }

        let status = PlannerStatusPayload(state: .thinking, message: "test")
        #expect(store.updatePlannerStatus(status) == status)

        let stale = PluginSignalData(topic: CoverageSnapshotConstants.stalePluginTopic, data: .object([:]), ts: CoverageSnapshotConstants.pluginSignalTsMs)
        _ = store.updatePluginSignal(stale)
        let toolchain = RustToolchainStatus(available: true, rustcVersion: "1.80.0", cargoPath: "/usr/bin/cargo")
        let changed = store.updatePluginState(plugins: [makePluginSummary()], rustToolchain: toolchain)
        #expect(changed.plugins.count == 1)
        #expect(store.currentSnapshot().pluginSignals[CoverageSnapshotConstants.stalePluginTopic] == nil)

        let validSignal = PluginSignalData(topic: CoverageSnapshotConstants.pluginTopic, data: .object(["ok": .bool(true)]), ts: CoverageSnapshotConstants.pluginSignalTsMs)
        _ = store.updatePluginSignal(validSignal)
        #expect(store.currentSnapshot().plugins.first?.lastSignalAt == CoverageSnapshotConstants.pluginSignalTsMs)

        let kept = try store.removePluginData(pluginId: CoverageSnapshotConstants.pluginId, removeBoundWidgets: false)
        #expect(kept.plugins.isEmpty && kept.pluginSignals.isEmpty)
        #expect(kept.widgets.contains { $0.id == CoverageSnapshotConstants.generatedWidgetId })

        let purged = try store.removePluginData(pluginId: CoverageSnapshotConstants.pluginId, removeBoundWidgets: true)
        #expect(!purged.widgets.contains { $0.id == CoverageSnapshotConstants.generatedWidgetId })
    }

    /// 验证满屏锁定组件占满网格时恢复归档组件或无驱逐落位失败后抛出 layoutNoSpace。
    @Test
    func m0SnapshotStoreThrowsLayoutNoSpaceWhenLockedWidgetsFillGrid() throws {
        let store = makeStore()
        let grid = store.currentSnapshot().grid
        let archivedTarget = makeGeneratedWidget(id: CoverageSnapshotConstants.generatedWidgetId, pluginId: nil)
        let halfHeight = max(1, grid.rows / 2)
        let blockers = [
            makeLockedBlocker(id: "blocker-top", rect: GridRect(x: 0, y: 0, w: grid.columns, h: halfHeight)),
            makeLockedBlocker(id: "blocker-bottom", rect: GridRect(x: 0, y: halfHeight, w: grid.columns, h: grid.rows - halfHeight)),
        ]
        let checkpoint = DesktopCheckpoint(
            activeWidgets: blockers,
            archivedWidgets: [archivedTarget],
            capturedAtMs: CoverageSnapshotConstants.fixedTimestampMs
        )
        _ = try store.restoreCheckpoint(checkpoint, updatedAtMs: CoverageSnapshotConstants.fixedTimestampMs)

        #expect {
            try store.restoreWidget(widgetId: CoverageSnapshotConstants.generatedWidgetId, locked: false)
        } throws: { ($0 as? SmartDesktopError)?.code == .layoutNoSpace }
    }

    /// 验证 SnapshotStoring 协议扩展中的全部默认委托、空记忆降级、资产扫描与外观默认抛错。
    @Test
    func snapshotStoringProtocolExtensionDefaultsBehaveSafely() throws {
        let baseStore = makeStore()
        let firstId = try #require(baseStore.currentSnapshot().widgets.first?.id)
        let appearance = makeImageAppearance(assetRef: CoverageSnapshotConstants.activeAssetRef)
        let updated = try baseStore.updateWidgetAppearance(id: firstId, appearance: appearance, applyToAll: false, setAsDefault: false)

        let stub = MinimalSnapshotStoreStub(snapshot: updated.snapshot)
        let protocolRef: any SnapshotStoring = stub

        _ = try protocolRef.applyAILayout(
            placements: [firstId: CoverageSnapshotConstants.preferredGridRect],
            allowMovingLocked: false,
            updatedAtMs: CoverageSnapshotConstants.fixedTimestampMs
        )
        #expect(stub.lastAppliedArchivedIds.isEmpty)
        #expect(stub.lastAppliedPlacements[firstId] == CoverageSnapshotConstants.preferredGridRect)

        _ = try protocolRef.applyPlacementWithLocalReflow(
            placements: [firstId: CoverageSnapshotConstants.preferredGridRect],
            allowMovingLocked: true,
            updatedAtMs: CoverageSnapshotConstants.fixedTimestampMs
        )
        #expect(stub.lastAppliedPlacements[firstId] == CoverageSnapshotConstants.preferredGridRect)

        let draft = makeGeneratedWidget(id: CoverageSnapshotConstants.generatedWidgetId, pluginId: nil)
        _ = try protocolRef.upsertGeneratedWidget(draft, isNew: true, preferredGrid: CoverageSnapshotConstants.preferredGridRect)
        #expect(stub.lastUpsertedIsNew == true)

        #expect(protocolRef.currentUserMemories().isEmpty)
        #expect(try protocolRef.upsertUserMemory(key: CoverageSnapshotConstants.memoryKey, value: CoverageSnapshotConstants.memoryValue).isEmpty)
        #expect(try protocolRef.deleteUserMemory(key: CoverageSnapshotConstants.memoryKey).isEmpty)
        #expect(try protocolRef.clearUserMemories().isEmpty)
        #expect(protocolRef.referencedWidgetAssetRefs() == [CoverageSnapshotConstants.activeAssetRef])

        #expect {
            try protocolRef.updateWidgetAppearance(id: firstId, appearance: appearance, applyToAll: false, setAsDefault: false)
        } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
    }

    /// 构造使用固定时钟与 UTC 时区的隔离 M0SnapshotStore 实例。
    private func makeStore() -> M0SnapshotStore {
        M0SnapshotStore(
            nowProvider: { Date(timeIntervalSince1970: CoverageSnapshotConstants.fixedTimestampSeconds) },
            timeZoneProvider: { TimeZone(secondsFromGMT: 0) ?? .current }
        )
    }

    /// 构造引用指定背景图资产标识的合法组件外观配置。
    private func makeImageAppearance(assetRef: String) -> WidgetAppearance {
        WidgetAppearance(
            preset: .frostedPhoto,
            backdrop: WidgetBackdropConfig(kind: .image, image: WidgetBackdropImageConfig(source: .userFile, assetRef: assetRef)),
            accentOverride: CoverageSnapshotConstants.validHexColor
        )
    }

    /// 构造用于插入与更新测试的最小生成组件实例。
    private func makeGeneratedWidget(id: String, pluginId: String?) -> WidgetInstance {
        WidgetInstance(
            id: id,
            title: CoverageSnapshotConstants.generatedTitleInitial,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: CoverageSnapshotConstants.preferredGridRect,
            priorityScore: 0.5,
            userPrompt: "coverage prompt",
            pluginId: pluginId,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: true),
            state: [:],
            version: 1,
            createdAt: CoverageSnapshotConstants.fixedTimestampMs,
            updatedAt: CoverageSnapshotConstants.fixedTimestampMs,
            lastInteractedAt: CoverageSnapshotConstants.fixedTimestampMs,
            payload: .sandbox(SandboxMetadata(html: CoverageSnapshotConstants.sandboxHtml, auditedAt: CoverageSnapshotConstants.fixedTimestampMs, contentHash: CoverageSnapshotConstants.sandboxHash))
        )
    }

    /// 构造占据指定全宽区域的锁定占位组件实例。
    private func makeLockedBlocker(id: String, rect: GridRect) -> WidgetInstance {
        var item = makeGeneratedWidget(id: id, pluginId: nil)
        item.locked = true
        item.grid = rect
        return item
    }

    /// 构造用于插件状态同步与信号归属测试的插件摘要模型。
    private func makePluginSummary() -> RustPluginSummary {
        RustPluginSummary(
            id: CoverageSnapshotConstants.pluginId,
            name: "Coverage Plugin",
            description: "Coverage test plugin",
            version: "1.0.0",
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [CoverageSnapshotConstants.pluginTopic],
            permissions: PluginPermissions(),
            intervalMs: 1000,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: "abc123",
            createdAt: CoverageSnapshotConstants.fixedTimestampMs,
            updatedAt: CoverageSnapshotConstants.fixedTimestampMs,
            executionEngine: .wasm
        )
    }
}

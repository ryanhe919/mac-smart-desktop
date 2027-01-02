// 覆盖 DesktopStateService 核心生命周期、生成落位、信号融合、插件清理、自动规划与错误边界。
import Foundation
import SmartDesktopCore
import Testing

/// 定义 DesktopStateService 覆盖率补齐测试使用的集中常量。
private enum CoverageStateServiceConstants {
    static let baseTimeSec: TimeInterval = 1_700_000_000 // 测试可变时钟基准秒数
    static let missingId: String = "widget-missing-state-service" // 缺失组件错误校验标识
    static let generatedId: String = "widget-gen-service-01" // 生成组件落位与更新标识
    static let pluginId: String = "svc-plugin" // 插件生命周期联动测试标识
    static let pluginTopic: String = "plugin.svc-plugin.status" // 合法插件遥测主题
    static let staleTopic: String = "plugin.old.status" // 待清理的过期插件主题
    static let projectARoot: String = "/tmp/workspace/alpha/" // 带尾斜杠的项目甲路径
    static let projectBRoot: String = "/tmp/workspace/beta" // 项目乙路径
    static let projectAPort: Int = 5173 // 项目甲开发服务端口
    static let projectAURL: String = "http://localhost:5173/app" // 项目甲关联浏览器链接
    static let twoHoursSeconds: TimeInterval = 7_200 // 超过活动清理节流间隔的两小时秒数
}

/// 可在测试中按需前进时间戳的线程安全可变时钟桩。
private final class MutableTestClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var currentDate: Date

    /// 使用初始时间点初始化可变测试时钟。
    init(initialDate: Date) {
        currentDate = initialDate
    }

    /// 返回当前模拟时间点。
    func now() -> Date {
        lock.withLock { currentDate }
    }

    /// 将模拟时间向前推进指定秒数。
    func advance(by seconds: TimeInterval) {
        lock.withLock { currentDate = currentDate.addingTimeInterval(seconds) }
    }
}

/// 覆盖 DesktopStateService 及其全部扩展文件的正向、降级与错误边界测试套件。
@MainActor
struct CoverageDesktopStateServiceTests {
    /// 验证偏好读写、能力查询、生命周期错误处理、自动重排与删除活跃及归档组件。
    @Test
    func coreLifecyclePreferencesAutoLayoutAndErrorPathsWorkEndToEnd() throws {
        let (service, _) = try makeService()
        var prefs = service.currentPreferences()
        prefs.defaultWidgetAppearance = WidgetAppearance(preset: .tintedFrost)
        let savedPrefs = try service.updatePreferences(prefs)
        #expect(savedPrefs.defaultWidgetAppearance?.preset == .tintedFrost)

        let missing = CoverageStateServiceConstants.missingId
        #expect { try service.capabilities(for: missing) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
        #expect { try service.setLocked(widgetId: missing, locked: true) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
        #expect { try service.updatePlacement(widgetId: missing, grid: GridRect(x: 0, y: 0, w: 4, h: 3), locked: false) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
        #expect { try service.updateState(widgetId: missing, state: [:]) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
        #expect { try service.archiveWidget(widgetId: missing) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
        #expect { try service.restoreWidget(widgetId: missing, locked: false) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }
        #expect { try service.deleteWidget(widgetId: missing) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }

        let firstId = try #require(service.currentSnapshot().widgets.first?.id)
        #expect(try service.capabilities(for: firstId) == service.widget(id: firstId)?.capabilities)

        let autoSnap = try service.applyAutoLayout(newlyRequestedIds: [firstId])
        #expect(!autoSnap.widgets.isEmpty)

        _ = try service.archiveWidget(widgetId: firstId)
        let restored = try service.restoreWidget(widgetId: firstId, locked: true)
        #expect(restored.widgets.first { $0.id == firstId }?.locked == true)

        _ = try service.archiveWidget(widgetId: firstId)
        let afterDeleteArchived = try service.deleteWidget(widgetId: firstId)
        #expect(!afterDeleteArchived.archivedWidgets.contains { $0.id == firstId })

        let nextId = try #require(service.currentSnapshot().widgets.first?.id)
        let afterDeleteActive = try service.deleteWidget(widgetId: nextId)
        #expect(!afterDeleteActive.widgets.contains { $0.id == nextId })
    }

    /// 验证生成组件落位（首选局部重排、撞锁回退、默认外观继承、原地微调）与规划状态同步。
    @Test
    func generatedUpsertLocalReflowAndPlannerStatusCoverAllBranches() throws {
        let (service, _) = try makeService()
        var prefs = service.currentPreferences()
        prefs.defaultWidgetAppearance = WidgetAppearance(preset: .editorialMono)
        try service.updatePreferences(prefs)

        let status = PlannerStatusPayload(state: .generating, message: "building")
        #expect(service.updatePlannerStatus(status) == status)

        let draft = makeWidget(id: CoverageStateServiceConstants.generatedId, pluginId: CoverageStateServiceConstants.pluginId)
        let preferred = GridRect(x: 0, y: 0, w: 4, h: 3)
        let inserted = try service.upsertGeneratedWidget(draft, isNew: true, preferredGrid: preferred)
        let placed = try #require(inserted.widgets.first { $0.id == draft.id })
        #expect(placed.appearance?.preset == .editorialMono)

        var revised = draft
        revised.title = "Revised Title"
        let updated = try service.upsertGeneratedWidget(revised, isNew: false)
        #expect(updated.widgets.first { $0.id == draft.id }?.title == "Revised Title")

        let ghost = makeWidget(id: CoverageStateServiceConstants.missingId, pluginId: nil)
        #expect { try service.upsertGeneratedWidget(ghost, isNew: false) } throws: { ($0 as? SmartDesktopError)?.code == .widgetNotFound }

        let reflowSnap = try service.applyPlacementWithLocalReflow(
            placements: [draft.id: GridRect(x: 0, y: 0, w: 4, h: 3)],
            allowMovingLocked: true,
            updatedAtMs: Int64(CoverageStateServiceConstants.baseTimeSec * 1000) + 50
        )
        #expect(reflowSnap.widgets.contains { $0.id == draft.id })

        let secondDraft = makeWidget(id: "widget-gen-service-02", pluginId: nil)
        let lockAll = service.currentSnapshot().widgets.map { widget -> WidgetInstance in
            var copy = widget
            copy.locked = true
            return copy
        }
        let cp = DesktopCheckpoint(activeWidgets: lockAll, archivedWidgets: [], capturedAtMs: 1_700_000_000_000)
        _ = try service.restoreCheckpoint(cp, updatedAtMs: 1_700_000_000_100)
        let fallbackInserted = try service.upsertGeneratedWidget(secondDraft, isNew: true, preferredGrid: lockAll.first?.grid)
        #expect(fallbackInserted.widgets.contains { $0.id == secondDraft.id })
    }

    /// 验证全部信号更新、工作上下文、动作归因、活动节流清理、AI 简报保鲜与活跃主题计算。
    @Test
    func signalsEnrichmentWorkContextBriefFreshnessAndActiveTopicsWorkTogether() throws {
        let (service, clock) = try makeService()
        let nowMs = clock.nowTimestampMs()

        let customTheme = ThemeState(
            appearance: .light,
            accentColor: "#007AFF",
            wallpaperTone: .light,
            wallpaperLuminance: 0.75,
            reducedTransparency: false,
            reducedMotion: true
        )
        #expect(service.updateTheme(customTheme) == customTheme)
        #expect(service.updateWindowMode(.hud) == .hud)
        #expect(service.refreshSystemTime().now == nowMs)
        _ = service.updateWorkContext(bundleId: "com.apple.dt.Xcode", appName: "Xcode")
        #expect(service.currentWorkContextSummary() != nil)

        let projA = makeProject(id: "p-alpha", name: "Alpha", root: CoverageStateServiceConstants.projectARoot, lastActiveAt: nowMs)
        let projB = makeProject(id: "p-beta", name: "Beta", root: CoverageStateServiceConstants.projectBRoot, lastActiveAt: nowMs)
        let projRes = service.updateProjectsSignal([projB, projA])
        #expect(projRes.projects.items.count == 2)

        let portA = DevPortSignalItem(port: CoverageStateServiceConstants.projectAPort, pid: 10, processName: "vite", framework: "Vite", url: CoverageStateServiceConstants.projectAURL, cwd: CoverageStateServiceConstants.projectARoot + "src", projectId: nil, projectName: nil)
        let portNoCwd = DevPortSignalItem(port: 9999, pid: 11, processName: "node", framework: nil, url: "http://localhost:9999", cwd: nil, projectId: nil, projectName: nil)
        let portRes = service.updatePortsSignal([portA, portNoCwd])
        #expect(portRes.ports.items.first?.projectId == "p-alpha")

        let tab = ChromeTabSignalItem(id: "tab-1", title: "App", url: CoverageStateServiceConstants.projectAURL, domain: "localhost", projectId: "p-alpha", lastVisitedAt: nowMs)
        let tabUnlinked = ChromeTabSignalItem(id: "tab-2", title: "News", url: "https://example.com", domain: "example.com", projectId: nil, lastVisitedAt: nowMs)
        let chromeRes = service.updateChromeSignal([tab, tabUnlinked])
        #expect(chromeRes.chrome.items.count == 2)

        let inboxItem = InboxSignalItem(id: "in-1", name: "shot.png", path: "/tmp/shot.png", kind: .screenshot, sizeBytes: 100, fileExtension: "png", thumbnailUrl: nil, addedAt: nowMs)
        _ = service.updateInboxSignal([inboxItem])

        #expect(service.updateITermSessions([CoverageStateServiceConstants.projectARoot + "pkg"]) != nil)
        #expect(service.updateITermSessions([CoverageStateServiceConstants.projectARoot + "pkg"]) == nil)

        #expect(service.projectIdMatching(action: .openProjectEditor(projectPath: CoverageStateServiceConstants.projectARoot + "sub", editorId: nil)) == "p-alpha")
        #expect(service.projectIdMatching(action: .openInITerm2(directoryPath: CoverageStateServiceConstants.projectBRoot)) == "p-beta")
        #expect(service.projectIdMatching(action: .revealInFinder(filePath: CoverageStateServiceConstants.projectARoot + "a.txt")) == "p-alpha")
        #expect(service.projectIdMatching(action: .quickLookFile(filePath: CoverageStateServiceConstants.projectBRoot + "/b.txt")) == "p-beta")
        #expect(service.projectIdMatching(action: .openInChrome(url: CoverageStateServiceConstants.projectAURL)) == "p-alpha")
        #expect(service.projectIdMatching(action: .openInChrome(url: "http://localhost:5173/other")) == "p-alpha")
        #expect(service.projectIdMatching(action: .openInChrome(url: "https://unrelated.example")) == nil)
        #expect(service.projectIdMatching(action: .copyText(text: "x")) == nil)

        service.recordActivity(source: CoreConstants.activitySourceWidgetClick, entityKey: "p-alpha", summary: "open")
        #expect(service.pruneExpiredActivitiesIfNeeded() == 0)
        clock.advance(by: CoverageStateServiceConstants.twoHoursSeconds)
        _ = service.pruneExpiredActivitiesIfNeeded()

        for mode in [ContextSourceMode.rule, .localLLM, .cloudLLM] {
            let brief = ContextBriefData(
                summary: "Mode \(mode.rawValue)",
                workstreams: [ContextWorkstreamItem(title: "Alpha", detail: "Active", projectId: "p-alpha", filePath: nil)],
                sourceMode: mode,
                generatedAt: clock.nowTimestampMs()
            )
            #expect(service.updateContextBrief(brief).sourceMode == mode)
        }
        let topics = service.activeSignalTopics()
        #expect(topics.contains(.projectsRecent) && topics.contains(.portsListening) && topics.contains(.inboxRecent) && topics.contains(.chromeRecent) && topics.contains(.contextBrief))
    }

    /// 验证插件状态同步、信号归属更新与 removePluginData 保留或级联删除绑定持久化组件。
    @Test
    func pluginStateSignalAndRemovalSynchronizeSnapshotAndSQLite() throws {
        let (service, clock) = try makeService()
        let nowMs = clock.nowTimestampMs()

        let activeBound = makeWidget(id: "bound-active", pluginId: CoverageStateServiceConstants.pluginId)
        let archivedBound = makeWidget(id: "bound-archived", pluginId: CoverageStateServiceConstants.pluginId)
        _ = try service.upsertGeneratedWidget(activeBound, isNew: true)
        _ = try service.upsertGeneratedWidget(archivedBound, isNew: true)
        _ = try service.archiveWidget(widgetId: archivedBound.id)

        let stale = PluginSignalData(topic: CoverageStateServiceConstants.staleTopic, data: .object([:]), ts: nowMs)
        _ = service.updatePluginSignal(stale)
        let summary = RustPluginSummary(
            id: CoverageStateServiceConstants.pluginId,
            name: "Svc Plugin",
            description: "desc",
            version: "1.0.0",
            buildKind: .rustcSingle,
            source: .local,
            topics: [CoverageStateServiceConstants.pluginTopic],
            permissions: PluginPermissions(),
            intervalMs: 1000,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: "h1",
            createdAt: nowMs,
            updatedAt: nowMs
        )
        let payload = service.updatePluginState(plugins: [summary], rustToolchain: .unavailable(checkedAt: nowMs))
        #expect(payload.plugins.count == 1)
        #expect(service.currentSnapshot().pluginSignals[CoverageStateServiceConstants.staleTopic] == nil)

        let valid = PluginSignalData(topic: CoverageStateServiceConstants.pluginTopic, data: .object(["v": .int(1)]), ts: nowMs + 10)
        _ = service.updatePluginSignal(valid)
        #expect(service.currentSnapshot().plugins.first?.lastSignalAt == nowMs + 10)

        let kept = try service.removePluginData(pluginId: CoverageStateServiceConstants.pluginId, removeBoundWidgets: false)
        #expect(kept.plugins.isEmpty && kept.pluginSignals.isEmpty)
        #expect(kept.widgets.contains { $0.id == activeBound.id })

        let purged = try service.removePluginData(pluginId: CoverageStateServiceConstants.pluginId, removeBoundWidgets: true)
        #expect(!purged.widgets.contains { $0.id == activeBound.id })
        #expect(!purged.archivedWidgets.contains { $0.id == archivedBound.id })
        #expect(try service.widgetRepository.fetchAll().allSatisfy { $0.pluginId != CoverageStateServiceConstants.pluginId })
    }

    /// 构造基于内存 SQLite 与可变时钟的隔离 DesktopStateService 测试夹具。
    private func makeService() throws -> (DesktopStateService, MutableTestClock) {
        let db = try SQLiteDatabase.inMemory()
        let clock = MutableTestClock(initialDate: Date(timeIntervalSince1970: CoverageStateServiceConstants.baseTimeSec))
        let service = try DesktopStateService(database: db, clock: clock, timeZoneProvider: { TimeZone(secondsFromGMT: 0) ?? .current })
        return (service, clock)
    }

    /// 构造用于插入与插件绑定测试的最小生成组件实例。
    private func makeWidget(id: String, pluginId: String?) -> WidgetInstance {
        let ts = Int64(CoverageStateServiceConstants.baseTimeSec * 1000)
        return WidgetInstance(
            id: id,
            title: "Svc Widget",
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 0, y: 0, w: 4, h: 3),
            priorityScore: 0.6,
            userPrompt: "svc",
            pluginId: pluginId,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: true),
            state: [:],
            version: 1,
            createdAt: ts,
            updatedAt: ts,
            lastInteractedAt: ts,
            payload: .sandbox(SandboxMetadata(html: "<div>svc</div>", auditedAt: ts, contentHash: "h"))
        )
    }

    /// 构造用于跨信号融合测试的代码项目信号条目。
    private func makeProject(id: String, name: String, root: String, lastActiveAt: Int64) -> ProjectSignalItem {
        ProjectSignalItem(
            id: id,
            name: name,
            rootPath: root,
            gitBranch: "main",
            dirtyCount: 1,
            aheadCount: 0,
            lastCommitMsg: "init",
            lastCommitAt: lastActiveAt,
            lastActiveAt: lastActiveAt,
            heatScore: 0.5,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }
}

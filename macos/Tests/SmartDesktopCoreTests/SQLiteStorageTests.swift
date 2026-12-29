// 验证 SQLite WAL 持久化、四仓储完整读写、14 天活动清理与 DesktopStateService 重启恢复。
import Foundation
import SmartDesktopCore
import Testing

/// 提供线程安全可推进固定时刻的领域时钟测试桩。
private final class ControlledClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var seconds: TimeInterval

    /// 使用初始 Unix 秒级时间戳初始化可控时钟。
    init(initialSeconds: TimeInterval) {
        seconds = initialSeconds
    }

    /// 返回当前测试时钟对应的日期对象。
    func now() -> Date {
        lock.withLock { Date(timeIntervalSince1970: seconds) }
    }

    /// 将测试时钟推进至目标 Unix 秒级时间戳。
    func set(seconds nextSeconds: TimeInterval) {
        lock.withLock { seconds = nextSeconds }
    }
}

/// 覆盖原生 SQLite 存储层、全部仓储以及 DesktopStateService 跨重启恢复的集成测试套件。
@Suite
@MainActor
struct SQLiteStorageTests {
    /// 验证磁盘 SQLite 数据库启用 WAL 模式且多次重复打开保持 Migration v1 幂等。
    @Test
    func diskDatabaseEnablesWALAndIdempotentMigrationV1() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent(CoreTestConstants.sqliteTempFileName)

        do {
            let firstOpen = try SQLiteDatabase(url: dbURL)
            #expect(try firstOpen.journalMode().lowercased() == CoreTestConstants.expectedWalMode)
            #expect(try firstOpen.schemaVersion() == CoreConstants.sqliteSchemaVersionV1)
        }

        let secondOpen = try SQLiteDatabase(url: dbURL)
        #expect(try secondOpen.journalMode().lowercased() == CoreTestConstants.expectedWalMode)
        #expect(try secondOpen.schemaVersion() == CoreConstants.sqliteSchemaVersionV1)
    }

    /// 验证 WidgetRepository 对 schema 与 sandbox 两种负载的批量写入、单条查询、覆盖更新与删除。
    @Test
    func widgetRepositoryPersistsSchemaAndSandboxPayloads() throws {
        let db = try SQLiteDatabase.inMemory()
        let repo = WidgetRepository(database: db)
        let seeds = DesktopStateService.makeDefaultSeedWidgets(timestampMs: CoreTestConstants.initialClockMs)
        let sandboxWidget = makeSandboxWidget(timestampMs: CoreTestConstants.initialClockMs)

        try repo.upsertBatch(seeds + [sandboxWidget])
        let all = try repo.fetchAll()
        #expect(all.count == CoreTestConstants.expectedM1SeedWidgetCount + 1)

        let fetchedSandbox = try #require(try repo.fetch(id: CoreTestConstants.sandboxWidgetId))
        #expect(fetchedSandbox == sandboxWidget)

        var updatedNote = try #require(try repo.fetch(id: M1SeedConstants.quickNoteId))
        updatedNote.state = [M0SeedConstants.quickNoteStateKey: .string(CoreTestConstants.persistedNoteContent)]
        updatedNote.version += 1
        try repo.upsert(updatedNote)

        let reloadedNote = try #require(try repo.fetch(id: M1SeedConstants.quickNoteId))
        #expect(reloadedNote.state == updatedNote.state)
        #expect(reloadedNote.version == updatedNote.version)

        try repo.delete(id: CoreTestConstants.sandboxWidgetId)
        #expect(try repo.fetch(id: CoreTestConstants.sandboxWidgetId) == nil)
    }

    /// 验证 ProjectRepository 按热度排序、保留既有编辑器偏好、同路径去重与清理失效记录。
    @Test
    func projectRepositorySortsByHeatPreservesPreferredIdeAndPrunesMissing() throws {
        let db = try SQLiteDatabase.inMemory()
        let repo = ProjectRepository(database: db)
        let alpha = makeProjectRecord(
            id: CoreTestConstants.repoProjectAlphaId,
            name: "alpha",
            path: CoreTestConstants.repoProjectAlphaPath,
            heat: CoreTestConstants.repoProjectHeatHigh,
            preferredIde: CoreTestConstants.repoProjectPreferredIde
        )
        let beta = makeProjectRecord(
            id: CoreTestConstants.repoProjectBetaId,
            name: "beta",
            path: CoreTestConstants.repoProjectBetaPath,
            heat: CoreTestConstants.repoProjectHeatLow,
            preferredIde: nil
        )
        try repo.upsertBatch([beta, alpha])

        let sorted = try repo.fetchAllSortedByHeat()
        #expect(sorted.map(\.id) == [CoreTestConstants.repoProjectAlphaId, CoreTestConstants.repoProjectBetaId])

        let alphaUpdateWithoutIde = makeProjectRecord(
            id: CoreTestConstants.repoProjectAlphaId,
            name: "alpha",
            path: CoreTestConstants.repoProjectAlphaPath,
            heat: CoreTestConstants.repoProjectHeatHigh,
            preferredIde: nil
        )
        try repo.upsert(alphaUpdateWithoutIde)
        let reloadedAlpha = try #require(try repo.fetchAllSortedByHeat().first)
        #expect(reloadedAlpha.preferredIde == CoreTestConstants.repoProjectPreferredIde)

        let replacementPathRecord = makeProjectRecord(
            id: CoreTestConstants.repoProjectGammaId,
            name: "gamma",
            path: CoreTestConstants.repoProjectBetaPath,
            heat: CoreTestConstants.repoProjectHeatLow,
            preferredIde: nil
        )
        try repo.upsert(replacementPathRecord)
        try repo.deleteMissing(keepingIds: [CoreTestConstants.repoProjectAlphaId])
        #expect(try repo.fetchAllSortedByHeat().map(\.id) == [CoreTestConstants.repoProjectAlphaId])
    }

    /// 验证 ActivityRepository 事件追加、窗口倒序查询、14 天滚动清理与上下文简报来源映射。
    @Test
    func activityRepositoryPrunesExpiredEventsAndMapsContextSnapshotSourceMode() throws {
        let db = try SQLiteDatabase.inMemory()
        let repo = ActivityRepository(database: db)
        let nowMs = CoreTestConstants.initialClockMs
        let expiredMs = nowMs - CoreTestConstants.activityRetentionTestDays * CoreConstants.millisecondsPerDay
        let freshMs = nowMs - CoreTestConstants.activityFreshAgeDays * CoreConstants.millisecondsPerDay
        let cutoffMs = nowMs - Int64(CoreConstants.activityRetentionDays) * CoreConstants.millisecondsPerDay

        _ = try repo.append(source: CoreConstants.activitySourceApp, entityKey: "com.old", summary: "OldApp", createdAt: expiredMs)
        _ = try repo.append(source: CoreConstants.activitySourceWidgetClick, entityKey: M1SeedConstants.projectPodsId, summary: "open_in_iterm2", createdAt: freshMs)
        _ = try repo.append(source: CoreConstants.activitySourceApp, entityKey: "com.new", summary: "NewApp", createdAt: nowMs)

        let prunedCount = try repo.pruneOlderThan(cutoffMs: cutoffMs)
        #expect(prunedCount == 1)

        let recent = try repo.fetchRecent(sinceMs: 0, limit: CoreTestConstants.activityFetchLimit)
        #expect(recent.count == 2)
        #expect(recent.first?.summary == "NewApp")
        #expect(recent.last?.summary == "open_in_iterm2")

        let brief = ContextBriefData(
            summary: "测试上下文简报",
            workstreams: [ContextWorkstreamItem(title: "主线A", detail: "详情A", projectId: nil, filePath: nil)],
            sourceMode: .cloudLLM,
            generatedAt: nowMs
        )
        try repo.saveContextSnapshot(brief, modelUsed: CoreTestConstants.briefCloudModelId)
        let latestCloud = try #require(try repo.fetchLatestContextSnapshot())
        #expect(latestCloud.sourceMode == .cloudLLM)
        #expect(latestCloud.summary == brief.summary)

        try repo.saveContextSnapshot(brief, modelUsed: CoreTestConstants.briefLocalModelId)
        let latestLocal = try #require(try repo.fetchLatestContextSnapshot())
        #expect(latestLocal.sourceMode == .localLLM)
    }

    /// 验证 PreferencesRepository 空库默认配置回退与自定义偏好持久化往返读写。
    @Test
    func preferencesRepositoryPersistsAndReloadsAllSettings() throws {
        let db = try SQLiteDatabase.inMemory()
        let repo = PreferencesRepository(database: db)

        let defaults = try repo.load(defaultWorkspaceRoot: CoreTestConstants.customWorkspaceRootA)
        #expect(defaults.workspaceRoots == [CoreTestConstants.customWorkspaceRootA])
        #expect(defaults.enableITerm2 == false)
        #expect(defaults.hudHotKeyPreset == .optionSpace)

        let custom = UserPreferences(
            workspaceRoots: [CoreTestConstants.customWorkspaceRootA, CoreTestConstants.customWorkspaceRootB],
            preferredEditorId: CoreTestConstants.customPreferredEditor,
            enableProjectGit: true,
            enableDevPorts: false,
            enableInbox: true,
            enableActiveApp: false,
            enableITerm2: true,
            hudHotKeyPreset: .commandShiftSpace
        )
        try repo.save(custom, updatedAt: CoreTestConstants.initialClockMs)
        let loaded = try repo.load()
        #expect(loaded == custom)
    }

    /// 验证 DesktopStateService 冷启动种入 5 个默认不锁定零重叠组件且总覆盖率不超过 38% 留白预算。
    @Test
    func coldStartSeedsFiveNonOverlappingWidgetsWithinCoverageBudget() throws {
        let seeds = DesktopStateService.makeDefaultSeedWidgets(timestampMs: CoreTestConstants.initialClockMs)
        #expect(seeds.count == CoreTestConstants.expectedM1SeedWidgetCount)
        #expect(seeds.allSatisfy { !$0.locked })

        let db = try SQLiteDatabase.inMemory()
        let clock = ControlledClock(initialSeconds: CoreTestConstants.initialClockSeconds)
        let timeZone = try #require(TimeZone(identifier: CoreTestConstants.testTimeZoneIdentifier))
        let service = try DesktopStateService(
            database: db,
            clock: clock,
            timeZoneProvider: { timeZone },
            defaultWorkspaceRoot: CoreTestConstants.customWorkspaceRootA
        )

        let snapshot = service.currentSnapshot()
        #expect(snapshot.widgets.count == CoreTestConstants.expectedM1SeedWidgetCount)
        #expect(snapshot.widgets.allSatisfy { !$0.locked })
        #expect(snapshot.archivedWidgets.isEmpty)

        let totalCells = snapshot.grid.columns * snapshot.grid.rows
        let coveredCells = snapshot.widgets.reduce(0) { $0 + ($1.grid.w * $1.grid.h) }
        let ratio = Double(coveredCells) / Double(totalCells)
        #expect(ratio <= snapshot.grid.maxCoverageRatio)
        #expect(hasOverlappingRects(snapshot.widgets.map(\.grid)) == false)
    }

    /// 验证 upsertGeneratedWidget 在新建落库边界即使收到 locked 为真也强制落盘为未锁定状态。
    @Test
    func upsertGeneratedWidgetForcesUnlockedOnInsertBoundaryEvenWhenLockedRequested() throws {
        let db = try SQLiteDatabase.inMemory()
        let clock = ControlledClock(initialSeconds: CoreTestConstants.initialClockSeconds)
        let timeZone = try #require(TimeZone(identifier: CoreTestConstants.testTimeZoneIdentifier))
        let service = try DesktopStateService(
            database: db,
            clock: clock,
            timeZoneProvider: { timeZone },
            defaultWorkspaceRoot: CoreTestConstants.customWorkspaceRootA
        )

        var incoming = makeSandboxWidget(timestampMs: CoreTestConstants.initialClockMs)
        incoming.status = .active
        incoming.locked = true
        let updated = try service.upsertGeneratedWidget(incoming, isNew: true)

        let inserted = try #require(updated.widgets.first { $0.id == CoreTestConstants.sandboxWidgetId })
        #expect(inserted.status == .active)
        #expect(inserted.locked == false)
        let persisted = try #require(try service.widgetRepository.fetch(id: CoreTestConstants.sandboxWidgetId))
        #expect(persisted.locked == false)
    }

    /// 验证修改锁定态、拖拽新坐标、便签正文与收纳卡片在关闭并重开同一磁盘库后 100% 无损恢复。
    @Test
    func simulatedRestartRestoresLockedPlacementNoteAndArchiveLosslessly() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent(CoreTestConstants.sqliteTempFileName)
        let timeZone = try #require(TimeZone(identifier: CoreTestConstants.testTimeZoneIdentifier))
        let movedRect = GridRect(
            x: CoreTestConstants.restartedGridX,
            y: CoreTestConstants.restartedGridY,
            w: CoreTestConstants.restartedGridW,
            h: CoreTestConstants.restartedGridH
        )
        let expectedNoteState: JSONObject = [
            M0SeedConstants.quickNoteStateKey: .string(CoreTestConstants.persistedNoteContent),
        ]

        try mutateStateBeforeRestart(
            dbURL: dbURL,
            timeZone: timeZone,
            movedRect: movedRect,
            noteState: expectedNoteState
        )

        let reopenedDB = try SQLiteDatabase(url: dbURL)
        let reopenedClock = ControlledClock(initialSeconds: CoreTestConstants.advancedClockSeconds)
        let reopenedService = try DesktopStateService(
            database: reopenedDB,
            clock: reopenedClock,
            timeZoneProvider: { timeZone }
        )
        let restored = reopenedService.currentSnapshot()
        #expect(restored.widgets.count == CoreTestConstants.expectedAfterArchiveActiveCount)
        #expect(restored.archivedWidgets.count == CoreTestConstants.expectedAfterArchiveArchivedCount)

        let projectPods = try #require(reopenedService.widget(id: M1SeedConstants.projectPodsId))
        #expect(projectPods.locked == true)
        #expect(projectPods.version == CoreTestConstants.expectedVersionAfterFirstMutation)

        let devPorts = try #require(reopenedService.widget(id: M1SeedConstants.devPortsId))
        #expect(devPorts.grid == movedRect)
        #expect(devPorts.locked == true)

        let quickNote = try #require(reopenedService.widget(id: M1SeedConstants.quickNoteId))
        #expect(quickNote.state == expectedNoteState)

        let archivedInbox = try #require(restored.archivedWidgets.first)
        #expect(archivedInbox.id == M1SeedConstants.inboxDockId)
        #expect(archivedInbox.status == .archived)
        #expect(archivedInbox.locked == false)
    }

    /// 在首次数据库会话中执行锁定、落位、便签内容与收纳变更并释放连接句柄以模拟重启。
    private func mutateStateBeforeRestart(
        dbURL: URL,
        timeZone: TimeZone,
        movedRect: GridRect,
        noteState: JSONObject
    ) throws {
        let initialDB = try SQLiteDatabase(url: dbURL)
        let clock = ControlledClock(initialSeconds: CoreTestConstants.initialClockSeconds)
        let service = try DesktopStateService(
            database: initialDB,
            clock: clock,
            timeZoneProvider: { timeZone },
            defaultWorkspaceRoot: CoreTestConstants.customWorkspaceRootA
        )
        clock.set(seconds: CoreTestConstants.advancedClockSeconds)
        _ = try service.setLocked(widgetId: M1SeedConstants.projectPodsId, locked: true)
        _ = try service.updatePlacement(widgetId: M1SeedConstants.devPortsId, grid: movedRect, locked: true)
        _ = try service.updateState(widgetId: M1SeedConstants.quickNoteId, state: noteState)
        _ = try service.archiveWidget(widgetId: M1SeedConstants.inboxDockId)
    }

    /// 创建用于磁盘 SQLite 持久化测试的独立临时目录。
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.sqliteTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 构造用于仓储往返校验的沙箱渲染模式小组件实例。
    private func makeSandboxWidget(timestampMs: Int64) -> WidgetInstance {
        let bundle = SandboxMetadata(
            bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
            html: CoreTestConstants.sandboxWidgetHTML,
            cspProfile: CoreConstants.sandboxStrictCSPProfile,
            auditedAt: timestampMs,
            contentHash: CoreTestConstants.sampleSandboxHash
        )
        return WidgetInstance(
            id: CoreTestConstants.sandboxWidgetId,
            title: "Sandbox Widget",
            source: .userPrompt,
            status: .archived,
            locked: false,
            sizeHint: .small,
            grid: GridRect(x: 4, y: 0, w: 2, h: 2),
            priorityScore: 0.5,
            userPrompt: "create sandbox widget",
            capabilities: WidgetCapabilities(subscriptions: [.systemTime], actions: [], storage: false),
            state: [:],
            version: 1,
            createdAt: timestampMs,
            updatedAt: timestampMs,
            lastInteractedAt: timestampMs,
            payload: .sandbox(bundle)
        )
    }

    /// 构造用于项目仓储排序与去重验证的强类型项目记录。
    private func makeProjectRecord(
        id: String,
        name: String,
        path: String,
        heat: Double,
        preferredIde: String?
    ) -> ProjectRecord {
        ProjectRecord(
            id: id,
            name: name,
            rootPath: path,
            gitBranch: "main",
            dirtyCount: 1,
            aheadCount: 0,
            lastCommitMsg: "feat: initial",
            lastCommitAt: CoreTestConstants.initialClockMs,
            lastActiveAt: CoreTestConstants.initialClockMs,
            heatScore: heat,
            preferredIde: preferredIde,
            linkedUrls: ["http://localhost:5173"]
        )
    }

    /// 检测给定网格矩形列表中是否存在任意一对面积重叠矩形。
    private func hasOverlappingRects(_ rects: [GridRect]) -> Bool {
        for firstIdx in 0 ..< rects.count {
            for secondIdx in (firstIdx + 1) ..< rects.count {
                let first = rects[firstIdx]
                let second = rects[secondIdx]
                let overlapsX = first.x < (second.x + second.w) && (first.x + first.w) > second.x
                let overlapsY = first.y < (second.y + second.h) && (first.y + first.h) > second.y
                if overlapsX && overlapsY {
                    return true
                }
            }
        }
        return false
    }
}

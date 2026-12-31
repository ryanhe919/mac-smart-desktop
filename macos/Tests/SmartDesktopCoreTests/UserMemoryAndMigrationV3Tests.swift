// 验证 SQLite v3 迁移、UserMemoryRepository 十六条上限 LRU 淘汰及 DesktopStateService 记忆规范化与拦截。
import Foundation
import SmartDesktopCore
import SQLite3
import Testing

/// 提供可手工推进秒级时间戳的本地记忆测试时钟桩。
private final class MemoryControlledClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var seconds: TimeInterval

    /// 使用初始 Unix 秒级时间戳初始化记忆测试时钟。
    init(initialSeconds: TimeInterval) {
        seconds = initialSeconds
    }

    /// 返回当前测试时钟对应的日期对象。
    func now() -> Date {
        lock.withLock { Date(timeIntervalSince1970: seconds) }
    }

    /// 将当前测试时钟向前推进指定秒数。
    func advance(by deltaSeconds: TimeInterval) {
        lock.withLock { seconds += deltaSeconds }
    }
}

/// 覆盖 SQLite v3 迁移、UserMemoryRepository 读写淘汰与 DesktopStateService 记忆边界的测试套件。
@Suite
@MainActor
struct UserMemoryAndMigrationV3Tests {
    /// 验证新建与旧版 V2 数据库打开时均升级至 user_version 4 并创建 user_memories 表与更新时间索引。
    @Test
    func sqliteMigrationV3CreatesUserMemoriesTableAndPreservesV2Widgets() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent(CoreTestConstants.memoryMigrationDBFile)
        try seedLegacyV2Database(at: dbURL)

        let migratedDB = try SQLiteDatabase(url: dbURL)
        #expect(try migratedDB.schemaVersion() == CoreConstants.sqliteSchemaVersionV4)
        let columns = try migratedDB.query("PRAGMA table_info(\(CoreTestConstants.memoryTableName));") {
            $0.string(at: 1) ?? ""
        }
        #expect(columns == ["key", "value", "updated_at"])
        let indexes = try migratedDB.query("PRAGMA index_list(\(CoreTestConstants.memoryTableName));") {
            $0.string(at: 1) ?? ""
        }
        #expect(indexes.contains(CoreTestConstants.memoryIndexName))

        let widgetRepo = WidgetRepository(database: migratedDB)
        let legacyWidget = try #require(try widgetRepo.fetch(id: CoreTestConstants.memoryLegacyV2WidgetId))
        #expect(legacyWidget.pluginId == CoreTestConstants.memoryLegacyV2PluginId)
    }

    /// 验证 UserMemoryRepository 完整 CRUD、覆盖刷新顺序与清空逻辑。
    @Test
    func userMemoryRepositorySupportsCRUDOverwriteAndClear() throws {
        let db = try SQLiteDatabase.inMemory()
        let repo = UserMemoryRepository(database: db)
        let baseTs = CoreTestConstants.memoryBaseTimestampMs

        try repo.upsert(key: CoreTestConstants.memorySampleKeyA, value: CoreTestConstants.memorySampleValueA, updatedAt: baseTs)
        try repo.upsert(
            key: CoreTestConstants.memorySampleKeyB,
            value: CoreTestConstants.memorySampleValueB,
            updatedAt: baseTs + CoreTestConstants.memoryStepTimestampMs
        )
        let initial = try repo.fetchAll()
        #expect(initial.map(\.key) == [CoreTestConstants.memorySampleKeyB, CoreTestConstants.memorySampleKeyA])

        try repo.upsert(
            key: CoreTestConstants.memorySampleKeyA,
            value: CoreTestConstants.memorySampleValueAUpdated,
            updatedAt: baseTs + CoreTestConstants.memoryStepTimestampMs * 2
        )
        let updated = try repo.fetchAll()
        #expect(updated.map(\.key) == [CoreTestConstants.memorySampleKeyA, CoreTestConstants.memorySampleKeyB])
        #expect(updated.first?.value == CoreTestConstants.memorySampleValueAUpdated)

        try repo.delete(key: CoreTestConstants.memorySampleKeyB)
        #expect(try repo.fetchAll().map(\.key) == [CoreTestConstants.memorySampleKeyA])

        try repo.clearAll()
        #expect(try repo.fetchAll().isEmpty)
    }

    /// 验证 UserMemoryRepository 超过十六条上限时按递增与同毫秒时间戳稳定执行 LRU 淘汰。
    @Test
    func userMemoryRepositoryEnforcesSixteenEntryLRUEvictionAcrossIncreasingAndEqualTimestamps() throws {
        let increasingDB = try SQLiteDatabase.inMemory()
        let increasingRepo = UserMemoryRepository(database: increasingDB)
        for idx in 1 ... CoreTestConstants.memoryLRUOverflowCount {
            let key = String(format: "pref_%02d", idx)
            let ts = CoreTestConstants.memoryBaseTimestampMs + Int64(idx) * CoreTestConstants.memoryStepTimestampMs
            try increasingRepo.upsert(key: key, value: "val-\(idx)", updatedAt: ts)
        }
        let increasingItems = try increasingRepo.fetchAll()
        #expect(increasingItems.count == CoreConstants.userMemoryMaxEntries)
        #expect(!increasingItems.contains { $0.key == "pref_01" || $0.key == "pref_02" })
        #expect(increasingItems.first?.key == "pref_18")

        try increasingRepo.upsert(
            key: "pref_03",
            value: "refreshed",
            updatedAt: CoreTestConstants.memoryBaseTimestampMs + Int64(CoreTestConstants.memoryLRUOverflowCount + 1) * CoreTestConstants.memoryStepTimestampMs
        )
        try increasingRepo.upsert(
            key: "pref_19",
            value: "newest",
            updatedAt: CoreTestConstants.memoryBaseTimestampMs + Int64(CoreTestConstants.memoryLRUOverflowCount + 2) * CoreTestConstants.memoryStepTimestampMs
        )
        let afterRefresh = try increasingRepo.fetchAll()
        #expect(afterRefresh.count == CoreConstants.userMemoryMaxEntries)
        #expect(afterRefresh.contains { $0.key == "pref_03" && $0.value == "refreshed" })
        #expect(!afterRefresh.contains { $0.key == "pref_04" })

        let sameMsDB = try SQLiteDatabase.inMemory()
        let sameMsRepo = UserMemoryRepository(database: sameMsDB)
        let fixedTs = CoreTestConstants.memoryBaseTimestampMs
        for idx in 1 ... CoreTestConstants.memoryLRUSameMsOverflowCount {
            let key = String(format: "same_%02d", idx)
            try sameMsRepo.upsert(key: key, value: "same-\(idx)", updatedAt: fixedTs)
        }
        let sameMsItems = try sameMsRepo.fetchAll()
        #expect(sameMsItems.count == CoreConstants.userMemoryMaxEntries)
        #expect(sameMsItems.contains { $0.key == "same_18" })
        #expect(!sameMsItems.contains { $0.key == "same_01" || $0.key == "same_02" })
    }

    /// 验证 DesktopStateService 记忆长度截断、空白拦截、LRU 淘汰与重启持久化恢复。
    @Test
    func desktopStateServiceNormalizesTruncatesRejectsBlankAndPersistsMemories() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent(CoreTestConstants.memoryMigrationDBFile)
        let timeZone = try #require(TimeZone(identifier: CoreTestConstants.testTimeZoneIdentifier))
        let clock = MemoryControlledClock(initialSeconds: CoreTestConstants.memoryClockInitialSeconds)

        do {
            let db = try SQLiteDatabase(url: dbURL)
            let service = try DesktopStateService(database: db, clock: clock, timeZoneProvider: { timeZone })
            let longKey = "  " + String(repeating: "k", count: CoreTestConstants.memoryOverlongKeyLength) + "\n "
            let longValue = "  " + String(repeating: "v", count: CoreTestConstants.memoryOverlongValueLength) + "\t "

            let afterUpsert = try service.upsertUserMemory(key: longKey, value: longValue)
            let saved = try #require(afterUpsert.first)
            #expect(saved.key.count == CoreConstants.userMemoryMaxKeyLength)
            #expect(saved.value.count == CoreConstants.userMemoryMaxValueLength)
            #expect(service.currentUserMemories() == afterUpsert)

            #expect(throws: SmartDesktopError.self) {
                _ = try service.upsertUserMemory(key: CoreTestConstants.memoryWhitespaceOnlyInput, value: "valid")
            }
            #expect(throws: SmartDesktopError.self) {
                _ = try service.upsertUserMemory(key: "valid_key", value: CoreTestConstants.memoryWhitespaceOnlyInput)
            }
            #expect(throws: SmartDesktopError.self) {
                _ = try service.deleteUserMemory(key: CoreTestConstants.memoryWhitespaceOnlyInput)
            }

            clock.advance(by: CoreTestConstants.memoryClockStepSeconds)
            _ = try service.upsertUserMemory(key: "layout   density", value: "compact\n\trows")
            let normalized = try #require(service.currentUserMemories().first)
            #expect(normalized.key == "layout density")
            #expect(normalized.value == "compact rows")
        }

        let reopenedDB = try SQLiteDatabase(url: dbURL)
        let reopenedService = try DesktopStateService(database: reopenedDB, clock: clock, timeZoneProvider: { timeZone })
        #expect(reopenedService.currentUserMemories().count == 2)

        _ = try reopenedService.deleteUserMemory(key: "layout density")
        #expect(reopenedService.currentUserMemories().count == 1)

        _ = try reopenedService.clearUserMemories()
        #expect(reopenedService.currentUserMemories().isEmpty)
    }

    /// 创建用于磁盘 V3 迁移与记忆持久化测试的独立临时目录。
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.memoryMigrationDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 使用原生 sqlite3 C API 构造含 plugin_id 列且 user_version 为 2 的真实旧库。
    private func seedLegacyV2Database(at url: URL) throws {
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        guard status == SQLITE_OK, let validHandle = handle else {
            throw SmartDesktopError.internalError("Failed creating legacy V2 fixture database")
        }
        defer { sqlite3_close_v2(validHandle) }

        let specJSON = #"{"schemaVersion":1,"template":"quick_note","config":{"placeholder":"","monospace":false,"copyable":true}}"#
        let sql = """
        CREATE TABLE widgets (
            id TEXT PRIMARY KEY, title TEXT NOT NULL, render_mode TEXT NOT NULL,
            source TEXT NOT NULL, status TEXT NOT NULL, locked INTEGER NOT NULL DEFAULT 0,
            size_hint TEXT NOT NULL DEFAULT 'M', grid_x INTEGER NOT NULL, grid_y INTEGER NOT NULL,
            grid_w INTEGER NOT NULL, grid_h INTEGER NOT NULL, priority_score REAL NOT NULL DEFAULT 0.5,
            user_prompt TEXT, capabilities_json TEXT NOT NULL, state_json TEXT NOT NULL,
            spec_json TEXT, sandbox_bundle TEXT, version INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, last_interacted_at INTEGER NOT NULL,
            plugin_id TEXT
        );
        INSERT INTO widgets VALUES (
            '\(CoreTestConstants.memoryLegacyV2WidgetId)', 'V2 Note',
            'schema', 'auto', 'active', 0, 'S', 0, 0, 2, 2, 0.8, NULL,
            '{"subscriptions":[],"actions":[],"storage":true}', '{}', '\(specJSON)', NULL,
            1, \(CoreTestConstants.memoryBaseTimestampMs), \(CoreTestConstants.memoryBaseTimestampMs),
            \(CoreTestConstants.memoryBaseTimestampMs), '\(CoreTestConstants.memoryLegacyV2PluginId)'
        );
        PRAGMA user_version = 2;
        """
        let execStatus = sqlite3_exec(validHandle, sql, nil, nil, nil)
        #expect(execStatus == SQLITE_OK)
    }
}

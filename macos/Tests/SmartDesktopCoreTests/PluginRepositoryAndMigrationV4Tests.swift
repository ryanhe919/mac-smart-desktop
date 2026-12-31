// 验证 SQLite Migration v4 建表加列、PluginRepository CRUD 与历史 plugin-state.json 幂等一次性迁移。
import Foundation
import SmartDesktopCore
import SQLite3
import Testing

/// 覆盖 Migration v4 升级、plugins 表持久化读写与历史 plugin-state.json 迁移幂等性的测试套件。
@Suite
struct PluginRepositoryAndMigrationV4Tests {
    /// 验证旧版 V3 数据库升级至 V4 创建 plugins 表、widgets.appearance_json 列并保留存量数据且重开幂等。
    @Test
    func sqliteMigrationV4CreatesPluginsTableAndAppearanceColumnLosslessly() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent(CoreTestConstants.pluginV4MigrationDBFile)
        try seedLegacyV3Database(at: dbURL)

        let migratedDB = try SQLiteDatabase(url: dbURL)
        #expect(try migratedDB.schemaVersion() == CoreConstants.sqliteSchemaVersionV4)
        let pluginColumns = try migratedDB.query("PRAGMA table_info(\(CoreTestConstants.pluginsTableName));") {
            $0.string(at: 1) ?? ""
        }
        #expect(pluginColumns == CoreTestConstants.pluginExpectedTableColumns)

        let widgetColumns = try migratedDB.query("PRAGMA table_info(widgets);") { $0.string(at: 1) ?? "" }
        #expect(widgetColumns.contains(CoreTestConstants.pluginAppearanceColumnName))

        let widgetRepo = WidgetRepository(database: migratedDB)
        let legacyWidget = try #require(try widgetRepo.fetch(id: CoreTestConstants.pluginV3LegacyWidgetId))
        #expect(legacyWidget.pluginId == CoreTestConstants.pluginSampleId)

        let memoryRepo = UserMemoryRepository(database: migratedDB)
        let memories = try memoryRepo.fetchAll()
        #expect(memories.count == 1)
        #expect(memories.first?.key == CoreTestConstants.pluginV3LegacyMemoryKey)
        #expect(memories.first?.value == CoreTestConstants.pluginV3LegacyMemoryVal)

        let reopenedDB = try SQLiteDatabase(url: dbURL)
        #expect(try reopenedDB.schemaVersion() == CoreConstants.sqliteSchemaVersionV4)
    }

    /// 验证 PluginRepository 支持完整字段写入、排序查询、冲突覆盖更新与删除操作。
    @Test
    func pluginRepositorySupportsFullFieldUpsertOrderingUpdateAndDelete() throws {
        let db = try SQLiteDatabase.inMemory()
        let repo = PluginRepository(database: db)

        let first = PluginPersistedRecord(
            id: CoreTestConstants.pluginOtherId,
            approvalState: .pending,
            enabled: false,
            configJSON: CoreConstants.pluginDefaultConfigJSON,
            intervalOverride: nil,
            approvedSHA256: nil,
            activeSnapshotId: nil,
            lastError: nil,
            lastSignalAt: nil,
            createdAt: CoreTestConstants.pluginSampleTsMs + 100,
            updatedAt: CoreTestConstants.pluginSampleTsMs + 100
        )
        let second = PluginPersistedRecord(
            id: CoreTestConstants.pluginSampleId,
            approvalState: .approved,
            enabled: true,
            configJSON: CoreTestConstants.pluginCustomConfigJSON,
            intervalOverride: CoreTestConstants.pluginIntervalOverrideMs,
            approvedSHA256: CoreTestConstants.pluginSampleHash,
            activeSnapshotId: CoreTestConstants.pluginSnapshotIdSample,
            lastError: CoreTestConstants.pluginLastErrorSample,
            lastSignalAt: CoreTestConstants.pluginLegacyUpdatedTsMs,
            createdAt: CoreTestConstants.pluginSampleTsMs,
            updatedAt: CoreTestConstants.pluginLegacyUpdatedTsMs
        )
        try repo.upsert(first)
        try repo.upsert(second)

        let all = try repo.fetchAll()
        #expect(all.map(\.id) == [CoreTestConstants.pluginSampleId, CoreTestConstants.pluginOtherId])
        #expect(try repo.fetch(id: CoreTestConstants.pluginSampleId) == second)

        var updated = second
        updated.enabled = false
        updated.lastError = nil
        try repo.upsert(updated)
        #expect(try repo.fetch(id: CoreTestConstants.pluginSampleId) == updated)

        try repo.delete(id: CoreTestConstants.pluginSampleId)
        #expect(try repo.fetch(id: CoreTestConstants.pluginSampleId) == nil)
        #expect(try repo.fetchAll().map(\.id) == [CoreTestConstants.pluginOtherId])
    }

    /// 验证历史 plugin-state.json 一次性迁入 plugins 表并重命名为 .migrated，重复执行幂等且不覆盖新记录。
    @Test
    func pluginRepositoryMigratesLegacyStateFilesIdempotentlyWithMigratedRename() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let repo = try PluginRepository(database: SQLiteDatabase.inMemory())

        #expect(try repo.migrateLegacyStateFiles(in: dir.appendingPathComponent("missing-plugins", isDirectory: true)) == 0)

        let pluginsRoot = dir.appendingPathComponent(CoreConstants.pluginsDirectoryName, isDirectory: true)
        let validDir = pluginsRoot.appendingPathComponent(CoreTestConstants.pluginSampleId, isDirectory: true)
        let invalidDir = pluginsRoot.appendingPathComponent(CoreTestConstants.pluginInvalidDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: validDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: invalidDir, withIntermediateDirectories: true)

        let legacyJSON = makeLegacyStateJSON(
            approvalState: .approved,
            enabled: true,
            createdAt: CoreTestConstants.pluginSampleTsMs,
            updatedAt: CoreTestConstants.pluginLegacyUpdatedTsMs
        )
        let validLegacyURL = validDir.appendingPathComponent(CoreConstants.pluginLegacyStateFileName)
        let invalidLegacyURL = invalidDir.appendingPathComponent(CoreConstants.pluginLegacyStateFileName)
        try legacyJSON.write(to: validLegacyURL, atomically: true, encoding: .utf8)
        try legacyJSON.write(to: invalidLegacyURL, atomically: true, encoding: .utf8)

        #expect(try repo.migrateLegacyStateFiles(in: pluginsRoot) == 1)
        let migratedURL = validDir.appendingPathComponent(
            CoreConstants.pluginLegacyStateFileName + CoreConstants.pluginLegacyStateMigratedSuffix
        )
        #expect(!FileManager.default.fileExists(atPath: validLegacyURL.path))
        #expect(FileManager.default.fileExists(atPath: migratedURL.path))
        #expect(FileManager.default.fileExists(atPath: invalidLegacyURL.path))
        let persisted = try #require(try repo.fetch(id: CoreTestConstants.pluginSampleId))
        #expect(persisted.approvalState == .approved && persisted.enabled)

        try assertLegacyMigrationIdempotent(repo: repo, pluginsRoot: pluginsRoot, validLegacyURL: validLegacyURL)
    }

    /// 断言重复扫描历史状态文件返回零且后续冲突旧文件不会覆盖库内最新状态。
    private func assertLegacyMigrationIdempotent(
        repo: PluginRepository,
        pluginsRoot: URL,
        validLegacyURL: URL
    ) throws {
        #expect(try repo.migrateLegacyStateFiles(in: pluginsRoot) == 0)
        let conflictingLegacy = makeLegacyStateJSON(
            approvalState: .pending,
            enabled: false,
            createdAt: CoreTestConstants.pluginSampleTsMs,
            updatedAt: CoreTestConstants.pluginSampleTsMs
        )
        try conflictingLegacy.write(to: validLegacyURL, atomically: true, encoding: .utf8)
        #expect(try repo.migrateLegacyStateFiles(in: pluginsRoot) == 1)
        #expect(!FileManager.default.fileExists(atPath: validLegacyURL.path))
        let preserved = try #require(try repo.fetch(id: CoreTestConstants.pluginSampleId))
        #expect(preserved.approvalState == .approved && preserved.enabled)
    }

    /// 创建用于 Migration v4 与历史状态迁移测试的独立临时目录。
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.pluginV4MigrationDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 构造历史 plugin-state.json 编码文本。
    private func makeLegacyStateJSON(
        approvalState: PluginApprovalState,
        enabled: Bool,
        createdAt: Int64,
        updatedAt: Int64
    ) -> String {
        """
        {"approvalState":"\(approvalState.rawValue)","enabled":\(enabled),"createdAt":\(createdAt),"updatedAt":\(updatedAt)}
        """
    }

    /// 使用原生 sqlite3 C API 构造不含 plugins 表与 appearance_json 列的真实 V3 旧库。
    private func seedLegacyV3Database(at url: URL) throws {
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        guard status == SQLITE_OK, let validHandle = handle else {
            throw SmartDesktopError.internalError("Failed creating legacy V3 fixture database")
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
        CREATE TABLE user_memories (
            key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL
        );
        INSERT INTO widgets VALUES (
            '\(CoreTestConstants.pluginV3LegacyWidgetId)', 'V3 Note',
            'schema', 'auto', 'active', 0, 'S', 0, 0, 2, 2, 0.8, NULL,
            '{"subscriptions":[],"actions":[],"storage":true}', '{}', '\(specJSON)', NULL,
            1, \(CoreTestConstants.pluginSampleTsMs), \(CoreTestConstants.pluginSampleTsMs),
            \(CoreTestConstants.pluginSampleTsMs), '\(CoreTestConstants.pluginSampleId)'
        );
        INSERT INTO user_memories VALUES (
            '\(CoreTestConstants.pluginV3LegacyMemoryKey)',
            '\(CoreTestConstants.pluginV3LegacyMemoryVal)',
            \(CoreTestConstants.pluginSampleTsMs)
        );
        PRAGMA user_version = 3;
        """
        let execStatus = sqlite3_exec(validHandle, sql, nil, nil, nil)
        #expect(execStatus == SQLITE_OK)
    }
}

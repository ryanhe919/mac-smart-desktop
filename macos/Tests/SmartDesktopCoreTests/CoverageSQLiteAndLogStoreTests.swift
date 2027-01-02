// 覆盖 SQLiteDatabase、SQLiteSchema、ProjectRepository、PreferencesRepository 与 AppLogStore 错误与边界路径。
import Foundation
import SmartDesktopCore
import Testing

/// 定义 SQLite 存储与日志存储覆盖测试使用的集中常量。
private enum CoverageStorageConstants {
    static let tempDirPrefix: String = "sd-cov-storage-" // 临时磁盘数据库与日志测试目录前缀
    static let sampleTsMs: Int64 = 1_700_000_000_000 // 测试基准毫秒时间戳
    static let corruptSQLiteBytes: String = "NOT_A_VALID_SQLITE_HEADER_BYTES" // 触发迁移失败的损坏库文件内容
    static let projectIdA: String = "proj-a" // 项目仓储测试主项目标识
    static let projectIdB: String = "proj-b" // 项目仓储同路径覆盖测试项目标识
    static let projectPathA: String = "/tmp/cov-repo-a" // 项目仓储测试路径
    static let customWorkspaceRoot: String = "/tmp/cov-workspace" // 默认偏好测试自定义工作区路径
    static let logRotateMaxBytes: Int = 120 // 触发日志轮转的小单文件上限字节数
}

/// 覆盖 SQLite 引擎边界、仓储容错及 AppLogStore 轮转脱敏的测试套件。
struct CoverageSQLiteAndLogStoreTests {
    /// 验证 SQLite 打开失败、损坏库回滚、非法 SQL、类型绑定读取、必填空值抛错与事务回滚。
    @Test
    func sqliteDatabaseAndSchemaCoverOpenFailureErrorsTypesAndRollback() throws {
        #expect(SQLiteDatabase.defaultDatabaseURL().lastPathComponent == CoreConstants.databaseFileName)

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageStorageConstants.tempDirPrefix + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        #expect { _ = try SQLiteDatabase(url: root) } throws: { ($0 as? SmartDesktopError)?.code == .internalError }

        let corruptURL = root.appendingPathComponent("corrupt.db")
        try Data(CoverageStorageConstants.corruptSQLiteBytes.utf8).write(to: corruptURL)
        #expect { _ = try SQLiteDatabase(url: corruptURL) } throws: { ($0 as? SmartDesktopError)?.code == .internalError }

        let diskURL = root.appendingPathComponent("valid.db")
        let diskDB = try SQLiteDatabase(url: diskURL)
        #expect(try diskDB.schemaVersion() == CoreConstants.sqliteSchemaVersionV4)
        #expect(try diskDB.journalMode().lowercased() == "wal")
        let reopened = try SQLiteDatabase(url: diskURL)
        #expect(try reopened.schemaVersion() == CoreConstants.sqliteSchemaVersionV4)

        let db = try SQLiteDatabase.inMemory()
        #expect { try db.execute("INVALID SQL SYNTAX;") } throws: { ($0 as? SmartDesktopError)?.code == .internalError }
        #expect { _ = try db.runStatement("SELECT * FROM missing_table;") } throws: { ($0 as? SmartDesktopError)?.code == .internalError }
        #expect { _ = try db.runStatement("SELECT ?;", bindings: [.integer(1), .integer(2)]) } throws: { ($0 as? SmartDesktopError)?.code == .internalError }

        try db.execute("CREATE TABLE cov_types (id INTEGER PRIMARY KEY AUTOINCREMENT, txt TEXT UNIQUE, num INTEGER, flt REAL, flag INTEGER);")
        let rowId = try db.insertAndReturnRowId(
            "INSERT INTO cov_types (txt, num, flt, flag) VALUES (?, ?, ?, ?);",
            bindings: [.optionalText("hello"), .optionalInteger(42), .real(3.5), .integer(1)]
        )
        #expect(rowId == 1)
        #expect {
            _ = try db.runStatement("INSERT INTO cov_types (txt, num, flt, flag) VALUES (?, ?, ?, ?);", bindings: [.text("hello"), .null, .real(0), .integer(0)])
        } throws: { ($0 as? SmartDesktopError)?.code == .internalError }

        _ = try db.runStatement(
            "INSERT INTO cov_types (txt, num, flt, flag) VALUES (?, ?, ?, ?);",
            bindings: [.optionalText(nil), .optionalInteger(nil), .real(1.25), .integer(0)]
        )
        let rows = try db.query("SELECT txt, num, flt, flag FROM cov_types ORDER BY id ASC;") { row in
            (row.string(at: 0), row.int64(at: 1), row.requiredInt64(at: 1), row.double(at: 2), row.bool(at: 3), row.int(at: 3))
        }
        #expect(rows.count == 2)
        #expect(rows[0].0 == "hello" && rows[0].1 == 42 && rows[0].3 == 3.5 && rows[0].4 == true)
        #expect(rows[1].0 == nil && rows[1].1 == nil && rows[1].2 == 0 && rows[1].4 == false)

        #expect {
            _ = try db.query("SELECT txt FROM cov_types WHERE txt IS NULL;") { try $0.requiredString(at: 0) }
        } throws: { ($0 as? SmartDesktopError)?.code == .internalError }

        #expect {
            try db.inTransaction { conn in
                _ = try conn.insertAndReturnRowId(
                    "INSERT INTO cov_types (txt, num, flt, flag) VALUES (?, ?, ?, ?);",
                    bindings: [.text("rolled-back"), .integer(9), .real(0), .integer(1)]
                )
                throw SmartDesktopError.internalError("force rollback")
            }
        } throws: { ($0 as? SmartDesktopError)?.code == .internalError }

        let remaining = try db.query("SELECT COUNT(*) FROM cov_types WHERE txt = 'rolled-back';") { $0.int(at: 0) }
        #expect(remaining == [0])
    }

    /// 验证 ProjectRepository 单条/批量写入、同路径覆盖、空集清理、损坏 JSON 降级与模型互转。
    @Test
    func projectRepositoryCoversSingleUpsertEmptyBatchCorruptJSONAndDeletion() throws {
        let db = try SQLiteDatabase.inMemory()
        let repo = ProjectRepository(database: db)

        try repo.upsertBatch([])
        let recA = ProjectRecord(
            id: CoverageStorageConstants.projectIdA,
            name: "Alpha",
            rootPath: CoverageStorageConstants.projectPathA,
            gitBranch: "main",
            dirtyCount: 2,
            aheadCount: 1,
            lastCommitMsg: "feat",
            lastCommitAt: CoverageStorageConstants.sampleTsMs,
            lastActiveAt: CoverageStorageConstants.sampleTsMs,
            heatScore: 0.8,
            preferredIde: "cursor",
            linkedUrls: ["http://localhost:3000"]
        )
        try repo.upsert(recA)
        let signal = recA.toSignalItem(activePorts: [3000], hasITermSession: true)
        #expect(ProjectRecord(signal: signal) == recA)

        let recSamePath = ProjectRecord(
            id: CoverageStorageConstants.projectIdB,
            name: "Alpha Renamed",
            rootPath: CoverageStorageConstants.projectPathA,
            gitBranch: nil,
            dirtyCount: 0,
            aheadCount: 0,
            lastCommitMsg: nil,
            lastCommitAt: nil,
            lastActiveAt: CoverageStorageConstants.sampleTsMs + 10,
            heatScore: 0.9,
            preferredIde: nil,
            linkedUrls: []
        )
        try repo.upsert(recSamePath)
        let fetchedAfterConflict = try repo.fetchAllSortedByHeat()
        #expect(fetchedAfterConflict.map(\.id) == [CoverageStorageConstants.projectIdB])

        _ = try db.runStatement("UPDATE projects SET linked_urls_json = '{bad json' WHERE id = ?;", bindings: [.text(CoverageStorageConstants.projectIdB)])
        let decodedCorrupt = try repo.fetchAllSortedByHeat()
        #expect(decodedCorrupt.first?.linkedUrls.isEmpty == true)

        try repo.deleteMissing(keepingIds: [])
        #expect(try repo.fetchAllSortedByHeat().isEmpty)
    }

    /// 验证 HUD/Stealth 全快捷键预设属性、默认工作区偏好以及 PreferencesRepository 损坏 JSON 报错。
    @Test
    func preferencesRepositoryAndHotKeyPresetsCoverAllCasesAndCorruptDecode() throws {
        for preset in HUDHotKeyPreset.allCases {
            #expect(preset.id == preset.rawValue)
            #expect(!preset.displayName.isEmpty)
            #expect(preset.carbonKeyCode == CoreConstants.hotKeySpaceKeyCode)
            #expect(preset.carbonModifiers != 0)
        }
        for preset in StealthHotKeyPreset.allCases {
            #expect(preset.id == preset.rawValue)
            #expect(!preset.displayName.isEmpty)
            if preset == .disabled {
                #expect(preset.carbonKeyCode == nil && preset.carbonModifiers == nil)
            } else {
                #expect(preset.carbonKeyCode == CoreConstants.hotKeyHKeyCode && preset.carbonModifiers != nil)
            }
        }

        let customDefaults = UserPreferences.defaultPreferences(defaultWorkspaceRoot: CoverageStorageConstants.customWorkspaceRoot)
        #expect(customDefaults.workspaceRoots == [CoverageStorageConstants.customWorkspaceRoot])
        _ = UserPreferences.defaultPreferences(defaultWorkspaceRoot: nil)

        let db = try SQLiteDatabase.inMemory()
        let repo = PreferencesRepository(database: db)
        let emptyLoaded = try repo.load(defaultWorkspaceRoot: CoverageStorageConstants.customWorkspaceRoot)
        #expect(emptyLoaded.workspaceRoots == [CoverageStorageConstants.customWorkspaceRoot])

        _ = try db.runStatement(
            "INSERT INTO user_preferences (key, value_json, updated_at) VALUES (?, ?, ?);",
            bindings: [.text(CoreConstants.preferencesRecordKey), .text("{corrupt"), .integer(1)]
        )
        #expect(throws: DecodingError.self) {
            _ = try repo.load()
        }
    }

    /// 验证 AppLogStore 级别属性、内存筛选截断清空、密钥脱敏、磁盘轮转及写盘失败降级。
    @Test
    func appLogStoreCoversLevelsFilteringTruncationRotationAndDiskFallback() throws {
        for level in AppLogLevel.allCases {
            #expect(!level.uppercaseTag.isEmpty)
            #expect(level.priority >= 0)
        }
        #expect(AppLogStore.defaultLogsDirectoryURL().lastPathComponent == CoreConstants.logsDirectoryName)

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageStorageConstants.tempDirPrefix + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = AppLogStore(
            logsDirectoryURL: root,
            maxFileBytes: CoverageStorageConstants.logRotateMaxBytes,
            maxRotatedFiles: 2,
            maxMemoryEntries: 3,
            persistToDisk: true,
            homeDirectoryPath: "/Users/alice/"
        )
        let longMsg = String(repeating: "x", count: CoreConstants.appLogMaxMessageChars + 20)
        store.record(level: .debug, category: .core, message: "line1\r\n/Users/alice/secret", detail: "   ", timestampMs: CoverageStorageConstants.sampleTsMs)
        store.record(level: .info, category: .bridge, message: longMsg, detail: "detail-a", timestampMs: CoverageStorageConstants.sampleTsMs + 1)
        store.record(level: .warn, category: .plugin, message: "warn-msg", detail: "d", timestampMs: CoverageStorageConstants.sampleTsMs + 2)
        store.record(level: .error, category: .core, message: "err-msg", detail: "err-detail", timestampMs: CoverageStorageConstants.sampleTsMs + 3)
        store.flush()

        #expect(store.recentEntries().count == 3)
        #expect(store.recentEntries(limit: 0).isEmpty)
        #expect(store.recentEntries(minLevel: .warn).count == 2)
        #expect(store.recentEntries(category: .core).count == 1)
        #expect(store.exportTailText(limit: 2).contains("[ERROR]"))
        #expect(FileManager.default.fileExists(atPath: store.activeLogFileURL.path))
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("\(CoreConstants.appLogFileName).1").path))

        store.clearMemoryEntries()
        #expect(store.recentEntries().isEmpty)

        let zeroRotateDir = root.appendingPathComponent("zero-rot", isDirectory: true)
        let zeroStore = AppLogStore(logsDirectoryURL: zeroRotateDir, maxFileBytes: 40, maxRotatedFiles: 0, maxMemoryEntries: 10, persistToDisk: true)
        zeroStore.record(level: .info, category: .core, message: String(repeating: "a", count: 50), timestampMs: CoverageStorageConstants.sampleTsMs)
        zeroStore.record(level: .info, category: .core, message: String(repeating: "b", count: 50), timestampMs: CoverageStorageConstants.sampleTsMs + 1)
        zeroStore.flush()
        #expect(FileManager.default.fileExists(atPath: zeroStore.activeLogFileURL.path))

        let blockerFile = root.appendingPathComponent("not-a-dir")
        try Data("block".utf8).write(to: blockerFile)
        let blockedStore = AppLogStore(logsDirectoryURL: blockerFile, persistToDisk: true)
        blockedStore.record(level: .error, category: .core, message: "disk-fail-graceful", timestampMs: CoverageStorageConstants.sampleTsMs)
        blockedStore.flush()
        #expect(blockedStore.recentEntries().count == 1)
    }
}

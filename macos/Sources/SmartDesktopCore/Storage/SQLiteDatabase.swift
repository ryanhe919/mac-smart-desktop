// 提供并发安全、启用 WAL 与版本化迁移的原生 SQLite3 数据库封装。
import Foundation
import OSLog
import SQLite3

/// 管理 SmartDesktop 本地文件或内存 SQLite 数据库连接与原子事务执行。
public final class SQLiteDatabase: @unchecked Sendable {
    public let path: String

    private let lock = NSLock()
    private let logger = AppLogger.logger(for: .core)
    private var handle: OpaquePointer?

    /// 返回生产态默认状态库文件路径 ~/Library/Application Support/SmartDesktop/state.db。
    public static func defaultDatabaseURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent(CoreConstants.applicationSupportDirectoryName, isDirectory: true)
            .appendingPathComponent(CoreConstants.databaseFileName, isDirectory: false)
    }

    /// 创建用于单元测试与隔离验证的内存 SQLite 数据库实例。
    public static func inMemory() throws -> SQLiteDatabase {
        try SQLiteDatabase(path: CoreConstants.sqliteMemoryPath)
    }

    /// 使用本地文件地址打开并初始化状态数据库。
    public convenience init(url: URL) throws {
        try self.init(path: url.path)
    }

    /// 打开指定路径或内存 SQLite 数据库、配置 WAL 与超时并执行架构迁移。
    public init(path: String) throws {
        self.path = path
        if path != CoreConstants.sqliteMemoryPath {
            let parentDirectory = URL(fileURLWithPath: path).deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parentDirectory, withIntermediateDirectories: true)
        }
        var openedHandle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let status = sqlite3_open_v2(path, &openedHandle, flags, nil)
        guard status == SQLITE_OK, let validHandle = openedHandle else {
            let reason = openedHandle.flatMap { sqlite3_errmsg($0) }.map { String(cString: $0) } ?? "Open failed"
            if let openedHandle {
                sqlite3_close_v2(openedHandle)
            }
            throw SmartDesktopError.internalError("Failed to open SQLite database: \(reason)")
        }
        handle = validHandle
        do {
            try configurePragmasAndMigrate()
        } catch {
            sqlite3_close_v2(validHandle)
            handle = nil
            throw error
        }
    }

    /// 在实例销毁时安全释放底层 SQLite 数据库连接。
    deinit {
        lock.withLock {
            if let activeHandle = handle {
                sqlite3_close_v2(activeHandle)
                handle = nil
            }
        }
    }

    /// 返回当前数据库通过 PRAGMA user_version 记录的架构版本号。
    public func schemaVersion() throws -> Int32 {
        let versions = try query("PRAGMA user_version;") { Int32($0.requiredInt64(at: 0)) }
        return versions.first ?? 0
    }

    /// 返回当前数据库通过 PRAGMA journal_mode 生效的日志模式名称。
    public func journalMode() throws -> String {
        let modes = try query("PRAGMA journal_mode;") { $0.string(at: 0) ?? "" }
        return modes.first ?? ""
    }

    /// 在互斥锁保护下执行无参数 SQL 语句。
    public func execute(_ sql: String) throws {
        try withConnection { connection in
            try connection.execute(sql)
        }
    }

    /// 在互斥锁保护下执行带参数绑定的写操作语句并返回受影响行数。
    @discardableResult
    public func runStatement(_ sql: String, bindings: [SQLiteValue] = []) throws -> Int {
        try withConnection { connection in
            try connection.runStatement(sql, bindings: bindings)
        }
    }

    /// 在互斥锁保护下执行插入语句并返回新生成的自增行号。
    public func insertAndReturnRowId(_ sql: String, bindings: [SQLiteValue] = []) throws -> Int64 {
        try withConnection { connection in
            try connection.insertAndReturnRowId(sql, bindings: bindings)
        }
    }

    /// 在互斥锁保护下执行参数化查询并返回映射后的强类型结果集合。
    public func query<T>(
        _ sql: String,
        bindings: [SQLiteValue] = [],
        mapRow: (SQLiteRow) throws -> T
    ) throws -> [T] {
        try withConnection { connection in
            try connection.query(sql, bindings: bindings, mapRow: mapRow)
        }
    }

    /// 在单个原子数据库事务内执行多条读写操作，出错时自动回滚。
    public func inTransaction<T>(_ body: (SQLiteConnection) throws -> T) throws -> T {
        try withConnection { connection in
            try connection.execute("BEGIN IMMEDIATE TRANSACTION;")
            do {
                let result = try body(connection)
                try connection.execute("COMMIT;")
                return result
            } catch {
                try? connection.execute("ROLLBACK;")
                throw error
            }
        }
    }

    /// 获取连接互斥锁并向闭包暴露有效事务连接句柄。
    private func withConnection<T>(_ body: (SQLiteConnection) throws -> T) throws -> T {
        try lock.withLock {
            guard let activeHandle = handle else {
                throw SmartDesktopError.internalError("SQLite database handle is closed")
            }
            return try body(SQLiteConnection(handle: activeHandle))
        }
    }

    /// 设置数据库外键、忙等待超时、WAL 日志模式并顺序执行版本化建表迁移。
    private func configurePragmasAndMigrate() throws {
        try withConnection { connection in
            try connection.execute("PRAGMA foreign_keys = ON;")
            try connection.execute("PRAGMA busy_timeout = \(CoreConstants.sqliteBusyTimeoutMs);")
            if path != CoreConstants.sqliteMemoryPath {
                _ = try connection.query("PRAGMA journal_mode = WAL;") { $0.string(at: 0) ?? "" }
            }
        }
        var currentVersion = try schemaVersion()
        try applyMigrationIfNeeded(
            currentVersion: &currentVersion,
            targetVersion: CoreConstants.sqliteSchemaVersionV1,
            statements: SQLiteMigrations.migrationV1Statements
        )
        try applyMigrationIfNeeded(
            currentVersion: &currentVersion,
            targetVersion: CoreConstants.sqliteSchemaVersionV2,
            statements: SQLiteMigrations.migrationV2Statements
        )
        try applyMigrationIfNeeded(
            currentVersion: &currentVersion,
            targetVersion: CoreConstants.sqliteSchemaVersionV3,
            statements: SQLiteMigrations.migrationV3Statements
        )
        try applyMigrationIfNeeded(
            currentVersion: &currentVersion,
            targetVersion: CoreConstants.sqliteSchemaVersionV4,
            statements: SQLiteMigrations.migrationV4Statements
        )
    }

    /// 当当前架构版本低于目标版本时在原子事务内执行迁移语句并更新 user_version。
    private func applyMigrationIfNeeded(
        currentVersion: inout Int32,
        targetVersion: Int32,
        statements: [String]
    ) throws {
        guard currentVersion < targetVersion else {
            return
        }
        try inTransaction { connection in
            for statement in statements {
                try connection.execute(statement)
            }
            try connection.execute("PRAGMA user_version = \(targetVersion);")
        }
        currentVersion = targetVersion
        logger.info("Applied SQLite schema migration v\(targetVersion)")
    }
}

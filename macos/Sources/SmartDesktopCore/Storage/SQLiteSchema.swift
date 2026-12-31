// 定义原生 SQLite 绑定值、结果行读取器、事务连接句柄与首版建表迁移语句。
import Foundation
import SQLite3

/// 表示可安全绑定到预处理 SQL 语句参数的强类型标量值。
public enum SQLiteValue: Sendable, Equatable {
    case text(String)
    case integer(Int64)
    case real(Double)
    case null

    /// 根据可选字符串构造文本或空值绑定项。
    public static func optionalText(_ value: String?) -> SQLiteValue {
        value.map(text) ?? .null
    }

    /// 根据可选 64 位整数构造整型或空值绑定项。
    public static func optionalInteger(_ value: Int64?) -> SQLiteValue {
        value.map(integer) ?? .null
    }
}

/// 封装单行 SQLite 查询结果的按列索引只读解码访问器。
public struct SQLiteRow {
    private let statement: OpaquePointer

    /// 使用当前步进至有效行的 SQLite 语句指针初始化行读取器。
    init(statement: OpaquePointer) {
        self.statement = statement
    }

    /// 读取指定列索引处的可选 UTF-8 文本值。
    public func string(at index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL,
              let pointer = sqlite3_column_text(statement, index) else {
            return nil
        }
        return String(cString: pointer)
    }

    /// 读取指定列索引处的必填 UTF-8 文本值并在空值时抛出内部错误。
    public func requiredString(at index: Int32) throws -> String {
        guard let value = string(at: index) else {
            throw SmartDesktopError.internalError("Missing required SQLite text column at index \(index)")
        }
        return value
    }

    /// 读取指定列索引处的可选 64 位有符号整数值。
    public func int64(at index: Int32) -> Int64? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else {
            return nil
        }
        return sqlite3_column_int64(statement, index)
    }

    /// 读取指定列索引处的必填 64 位整数并在空值时返回零。
    public func requiredInt64(at index: Int32) -> Int64 {
        int64(at: index) ?? 0
    }

    /// 读取指定列索引处的整数值。
    public func int(at index: Int32) -> Int {
        Int(requiredInt64(at: index))
    }

    /// 读取指定列索引处的布尔值表示。
    public func bool(at index: Int32) -> Bool {
        requiredInt64(at: index) != 0
    }

    /// 读取指定列索引处的双精度浮点数值。
    public func double(at index: Int32) -> Double {
        sqlite3_column_double(statement, index)
    }
}

/// 在持有数据库互斥锁的事务闭包内提供无重入风险的底层 SQLite 执行能力。
public struct SQLiteConnection {
    private let handle: OpaquePointer

    /// 使用已打开的底层 SQLite 数据库句柄初始化事务连接。
    init(handle: OpaquePointer) {
        self.handle = handle
    }

    /// 直接执行单条或多条无参数 SQL DDL 或控制语句。
    public func execute(_ sql: String) throws {
        var errorMessage: UnsafeMutablePointer<CChar>?
        let status = sqlite3_exec(handle, sql, nil, nil, &errorMessage)
        guard status == SQLITE_OK else {
            let reason = errorMessage.map { String(cString: $0) } ?? currentErrorMessage()
            sqlite3_free(errorMessage)
            throw SmartDesktopError.internalError("SQLite execute failed: \(reason)")
        }
    }

    /// 编译并执行一条带参数绑定的写操作语句并返回受影响行数。
    @discardableResult
    public func runStatement(_ sql: String, bindings: [SQLiteValue] = []) throws -> Int {
        let statement = try prepare(sql, bindings: bindings)
        defer { sqlite3_finalize(statement) }
        let stepStatus = sqlite3_step(statement)
        guard stepStatus == SQLITE_DONE || stepStatus == SQLITE_ROW else {
            throw SmartDesktopError.internalError("SQLite step failed: \(currentErrorMessage())")
        }
        return Int(sqlite3_changes(handle))
    }

    /// 执行插入语句并返回最近生成的自增主键行号。
    public func insertAndReturnRowId(_ sql: String, bindings: [SQLiteValue] = []) throws -> Int64 {
        _ = try runStatement(sql, bindings: bindings)
        return sqlite3_last_insert_rowid(handle)
    }

    /// 编译并执行带参数查询语句并将每行映射为强类型结果数组。
    public func query<T>(
        _ sql: String,
        bindings: [SQLiteValue] = [],
        mapRow: (SQLiteRow) throws -> T
    ) throws -> [T] {
        let statement = try prepare(sql, bindings: bindings)
        defer { sqlite3_finalize(statement) }
        var rows: [T] = []
        while true {
            let status = sqlite3_step(statement)
            if status == SQLITE_ROW {
                try rows.append(mapRow(SQLiteRow(statement: statement)))
            } else if status == SQLITE_DONE {
                return rows
            } else {
                throw SmartDesktopError.internalError("SQLite query failed: \(currentErrorMessage())")
            }
        }
    }

    /// 预处理 SQL 语句并依次绑定全部强类型参数值。
    private func prepare(_ sql: String, bindings: [SQLiteValue]) throws -> OpaquePointer {
        var statement: OpaquePointer?
        let status = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard status == SQLITE_OK, let prepared = statement else {
            throw SmartDesktopError.internalError("SQLite prepare failed: \(currentErrorMessage())")
        }
        do {
            try bindValues(bindings, to: prepared)
            return prepared
        } catch {
            sqlite3_finalize(prepared)
            throw error
        }
    }

    /// 按 1 起始位置索引向预处理语句绑定全部参数值。
    private func bindValues(_ bindings: [SQLiteValue], to statement: OpaquePointer) throws {
        for (offset, value) in bindings.enumerated() {
            let position = Int32(offset + 1)
            let status = bindSingleValue(value, at: position, to: statement)
            guard status == SQLITE_OK else {
                throw SmartDesktopError.internalError("SQLite bind failed at \(position): \(currentErrorMessage())")
            }
        }
    }

    /// 将单个强类型 SQLiteValue 绑定至指定参数位。
    private func bindSingleValue(
        _ value: SQLiteValue,
        at position: Int32,
        to statement: OpaquePointer
    ) -> Int32 {
        switch value {
        case let .text(string):
            sqlite3_bind_text(statement, position, string, -1, Self.transientDestructor)
        case let .integer(integer):
            sqlite3_bind_int64(statement, position, integer)
        case let .real(number):
            sqlite3_bind_double(statement, position, number)
        case .null:
            sqlite3_bind_null(statement, position)
        }
    }

    /// 读取当前数据库连接句柄最近一次错误的可读文本。
    private func currentErrorMessage() -> String {
        guard let message = sqlite3_errmsg(handle) else {
            return "Unknown SQLite error"
        }
        return String(cString: message)
    }

    /// 返回指示 SQLite 立即拷贝绑定字符串的瞬态析构函数指针。
    private static var transientDestructor: sqlite3_destructor_type {
        unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    }
}

/// 收口 SmartDesktop 本地状态库各版本迁移 DDL 语句。
enum SQLiteMigrations {
    static let migrationV1Statements: [String] = [
        """
        CREATE TABLE IF NOT EXISTS projects (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            root_path TEXT NOT NULL UNIQUE,
            git_branch TEXT,
            dirty_count INTEGER NOT NULL DEFAULT 0,
            ahead_count INTEGER NOT NULL DEFAULT 0,
            last_commit_msg TEXT,
            last_commit_at INTEGER,
            last_active_at INTEGER NOT NULL,
            heat_score REAL NOT NULL DEFAULT 0,
            preferred_ide TEXT,
            linked_urls_json TEXT NOT NULL DEFAULT '[]'
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS activity_events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            source TEXT NOT NULL,
            entity_key TEXT,
            summary TEXT NOT NULL,
            created_at INTEGER NOT NULL
        );
        """,
        "CREATE INDEX IF NOT EXISTS idx_activity_created ON activity_events(created_at);",
        """
        CREATE TABLE IF NOT EXISTS widgets (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            render_mode TEXT NOT NULL,
            source TEXT NOT NULL,
            status TEXT NOT NULL,
            locked INTEGER NOT NULL DEFAULT 0,
            size_hint TEXT NOT NULL DEFAULT 'M',
            grid_x INTEGER NOT NULL,
            grid_y INTEGER NOT NULL,
            grid_w INTEGER NOT NULL,
            grid_h INTEGER NOT NULL,
            priority_score REAL NOT NULL DEFAULT 0.5,
            user_prompt TEXT,
            capabilities_json TEXT NOT NULL DEFAULT '{"subscriptions":[],"actions":[],"storage":false}',
            state_json TEXT NOT NULL DEFAULT '{}',
            spec_json TEXT,
            sandbox_bundle TEXT,
            version INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            last_interacted_at INTEGER NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS context_snapshots (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            summary_text TEXT NOT NULL,
            workstreams_json TEXT NOT NULL,
            model_used TEXT NOT NULL,
            created_at INTEGER NOT NULL
        );
        """,
        """
        CREATE TABLE IF NOT EXISTS user_preferences (
            key TEXT PRIMARY KEY,
            value_json TEXT NOT NULL,
            updated_at INTEGER NOT NULL
        );
        """,
    ]

    static let migrationV2Statements: [String] = [
        "ALTER TABLE widgets ADD COLUMN plugin_id TEXT;",
    ]

    static let migrationV3Statements: [String] = [
        """
        CREATE TABLE IF NOT EXISTS user_memories (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL,
            updated_at INTEGER NOT NULL
        );
        """,
        "CREATE INDEX IF NOT EXISTS idx_user_memories_updated ON user_memories(updated_at);",
    ]

    static let migrationV4Statements: [String] = [
        """
        CREATE TABLE IF NOT EXISTS plugins (
            id TEXT PRIMARY KEY,
            approval_state TEXT NOT NULL DEFAULT 'pending',
            enabled INTEGER NOT NULL DEFAULT 0,
            config_json TEXT NOT NULL DEFAULT '{}',
            interval_override INTEGER,
            approved_sha256 TEXT,
            active_snapshot_id TEXT,
            last_error TEXT,
            last_signal_at INTEGER,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
        );
        """,
        "ALTER TABLE widgets ADD COLUMN appearance_json TEXT;",
    ]
}

// 提供基于 SQLite user_memories 表的本地脱敏用户偏好记忆读写与容量淘汰仓储。
import Foundation

/// 负责在 SQLite user_memories 表中持久化维护带 LRU 上限控制的用户偏好记忆。
public struct UserMemoryRepository: Sendable {
    private let database: SQLiteDatabase

    /// 使用底层 SQLite 数据库实例初始化本地用户偏好记忆仓储。
    public init(database: SQLiteDatabase) {
        self.database = database
    }

    /// 按最近更新时间倒序读取全部已保存的本地用户偏好记忆条目。
    public func fetchAll() throws -> [UserMemoryItem] {
        try database.query(Self.selectAllSQL) { row in
            try UserMemoryItem(
                key: row.requiredString(at: 0),
                value: row.requiredString(at: 1),
                updatedAt: row.requiredInt64(at: 2)
            )
        }
    }

    /// 在原子事务内写入或覆盖单条用户偏好记忆并在超出上限时按最旧更新时间淘汰多余条目。
    public func upsert(
        key: String,
        value: String,
        updatedAt: Int64,
        maxEntries: Int = CoreConstants.userMemoryMaxEntries
    ) throws {
        let limit = Int64(max(1, maxEntries))
        try database.inTransaction { connection in
            _ = try connection.runStatement(
                Self.upsertSQL,
                bindings: [.text(key), .text(value), .integer(updatedAt)]
            )
            _ = try connection.runStatement(
                Self.pruneOldestSQL,
                bindings: [.text(key), .integer(limit)]
            )
        }
    }

    /// 按唯一语义键名删除单条本地用户偏好记忆。
    public func delete(key: String) throws {
        _ = try database.runStatement(Self.deleteSQL, bindings: [.text(key)])
    }

    /// 彻底清空本地保存的全部用户偏好记忆记录。
    public func clearAll() throws {
        _ = try database.runStatement(Self.clearAllSQL)
    }

    private static let selectAllSQL =
        "SELECT key, value, updated_at FROM user_memories ORDER BY updated_at DESC, key ASC;"
    private static let upsertSQL = """
    INSERT INTO user_memories (key, value, updated_at)
    VALUES (?, ?, ?)
    ON CONFLICT(key) DO UPDATE SET
        value = excluded.value,
        updated_at = excluded.updated_at;
    """
    private static let pruneOldestSQL = """
    DELETE FROM user_memories
    WHERE key IN (
        SELECT key FROM user_memories
        WHERE key != ?
        ORDER BY updated_at ASC, key ASC
        LIMIT MAX(0, (SELECT COUNT(*) FROM user_memories) - ?)
    );
    """
    private static let deleteSQL = "DELETE FROM user_memories WHERE key = ?;"
    private static let clearAllSQL = "DELETE FROM user_memories;"
}

// 提供本地感知项目画像记录在 SQLite projects 表中的持久化读写仓储。
import Foundation

/// 表示持久化存储在 SQLite projects 表中的代码项目画像记录。
public struct ProjectRecord: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let rootPath: String
    public let gitBranch: String?
    public let dirtyCount: Int
    public let aheadCount: Int
    public let lastCommitMsg: String?
    public let lastCommitAt: Int64?
    public let lastActiveAt: Int64
    public let heatScore: Double
    public let preferredIde: String?
    public let linkedUrls: [String]

    /// 使用完整项目元数据与热度信息初始化持久化项目记录。
    public init(
        id: String,
        name: String,
        rootPath: String,
        gitBranch: String?,
        dirtyCount: Int,
        aheadCount: Int,
        lastCommitMsg: String?,
        lastCommitAt: Int64?,
        lastActiveAt: Int64,
        heatScore: Double,
        preferredIde: String?,
        linkedUrls: [String]
    ) {
        self.id = id
        self.name = name
        self.rootPath = rootPath
        self.gitBranch = gitBranch
        self.dirtyCount = dirtyCount
        self.aheadCount = aheadCount
        self.lastCommitMsg = lastCommitMsg
        self.lastCommitAt = lastCommitAt
        self.lastActiveAt = lastActiveAt
        self.heatScore = heatScore
        self.preferredIde = preferredIde
        self.linkedUrls = linkedUrls
    }

    /// 从跨端项目信号条目剥离瞬态端口与终端标志后构造持久化项目记录。
    public init(signal: ProjectSignalItem) {
        self.init(
            id: signal.id,
            name: signal.name,
            rootPath: signal.rootPath,
            gitBranch: signal.gitBranch,
            dirtyCount: signal.dirtyCount,
            aheadCount: signal.aheadCount,
            lastCommitMsg: signal.lastCommitMsg,
            lastCommitAt: signal.lastCommitAt,
            lastActiveAt: signal.lastActiveAt,
            heatScore: signal.heatScore,
            preferredIde: signal.preferredIde,
            linkedUrls: signal.linkedUrls
        )
    }

    /// 结合当前实时监听端口与终端会话状态转换为跨端项目信号条目。
    public func toSignalItem(
        activePorts: [Int] = [],
        hasITermSession: Bool = false
    ) -> ProjectSignalItem {
        ProjectSignalItem(
            id: id,
            name: name,
            rootPath: rootPath,
            gitBranch: gitBranch,
            dirtyCount: dirtyCount,
            aheadCount: aheadCount,
            lastCommitMsg: lastCommitMsg,
            lastCommitAt: lastCommitAt,
            lastActiveAt: lastActiveAt,
            heatScore: heatScore,
            activePorts: activePorts,
            hasITermSession: hasITermSession,
            linkedUrls: linkedUrls,
            preferredIde: preferredIde
        )
    }
}

/// 负责在 SQLite projects 表中按热度查询、单条与批量更新以及清理失效项目记录。
public struct ProjectRepository: Sendable {
    private let database: SQLiteDatabase

    /// 使用底层 SQLite 数据库实例初始化项目仓储。
    public init(database: SQLiteDatabase) {
        self.database = database
    }

    /// 按活跃热度与最近活跃时间降序读取全部本地项目记录。
    public func fetchAllSortedByHeat() throws -> [ProjectRecord] {
        try database.query(Self.selectSortedSQL) { row in
            try decodeProject(from: row)
        }
    }

    /// 插入或更新单个项目画像记录，保留已有自定义编辑器偏好。
    public func upsert(_ project: ProjectRecord) throws {
        try database.inTransaction { connection in
            try upsertProject(project, on: connection)
        }
    }

    /// 在单个原子事务内批量插入或更新项目画像列表。
    public func upsertBatch(_ projects: [ProjectRecord]) throws {
        guard !projects.isEmpty else {
            return
        }
        try database.inTransaction { connection in
            for project in projects {
                try upsertProject(project, on: connection)
            }
        }
    }

    /// 删除不在指定保留集合中的失效项目记录。
    public func deleteMissing(keepingIds: Set<String>) throws {
        if keepingIds.isEmpty {
            _ = try database.runStatement("DELETE FROM projects;")
            return
        }
        let sortedIds = keepingIds.sorted()
        let placeholders = Array(repeating: "?", count: sortedIds.count).joined(separator: ", ")
        let sql = "DELETE FROM projects WHERE id NOT IN (\(placeholders));"
        let bindings = sortedIds.map(SQLiteValue.text)
        _ = try database.runStatement(sql, bindings: bindings)
    }

    /// 在事务连接上清理同路径冲突旧记录并写入最新项目画像。
    private func upsertProject(_ project: ProjectRecord, on connection: SQLiteConnection) throws {
        _ = try connection.runStatement(
            "DELETE FROM projects WHERE root_path = ? AND id != ?;",
            bindings: [.text(project.rootPath), .text(project.id)]
        )
        let urlsData = try JSONEncoder().encode(project.linkedUrls)
        let urlsJSON = String(data: urlsData, encoding: .utf8) ?? CoreConstants.sqliteEmptyJSONArray
        let bindings: [SQLiteValue] = [
            .text(project.id),
            .text(project.name),
            .text(project.rootPath),
            .optionalText(project.gitBranch),
            .integer(Int64(project.dirtyCount)),
            .integer(Int64(project.aheadCount)),
            .optionalText(project.lastCommitMsg),
            .optionalInteger(project.lastCommitAt),
            .integer(project.lastActiveAt),
            .real(project.heatScore),
            .optionalText(project.preferredIde),
            .text(urlsJSON),
        ]
        _ = try connection.runStatement(Self.upsertSQL, bindings: bindings)
    }

    /// 将单行 SQLite 查询结果解码为强类型项目记录。
    private func decodeProject(from row: SQLiteRow) throws -> ProjectRecord {
        let rawUrls = row.string(at: 11) ?? CoreConstants.sqliteEmptyJSONArray
        let linkedUrls = (try? JSONDecoder().decode([String].self, from: Data(rawUrls.utf8))) ?? []
        return ProjectRecord(
            id: try row.requiredString(at: 0),
            name: try row.requiredString(at: 1),
            rootPath: try row.requiredString(at: 2),
            gitBranch: row.string(at: 3),
            dirtyCount: row.int(at: 4),
            aheadCount: row.int(at: 5),
            lastCommitMsg: row.string(at: 6),
            lastCommitAt: row.int64(at: 7),
            lastActiveAt: row.requiredInt64(at: 8),
            heatScore: row.double(at: 9),
            preferredIde: row.string(at: 10),
            linkedUrls: linkedUrls
        )
    }

    private static let selectColumns = """
        id, name, root_path, git_branch, dirty_count, ahead_count,
        last_commit_msg, last_commit_at, last_active_at, heat_score,
        preferred_ide, linked_urls_json
        """

    private static let selectSortedSQL = """
        SELECT \(selectColumns) FROM projects
        ORDER BY heat_score DESC, last_active_at DESC, name ASC;
        """

    private static let upsertSQL = """
        INSERT INTO projects (
            \(selectColumns)
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            root_path = excluded.root_path,
            git_branch = excluded.git_branch,
            dirty_count = excluded.dirty_count,
            ahead_count = excluded.ahead_count,
            last_commit_msg = excluded.last_commit_msg,
            last_commit_at = excluded.last_commit_at,
            last_active_at = excluded.last_active_at,
            heat_score = excluded.heat_score,
            preferred_ide = COALESCE(excluded.preferred_ide, projects.preferred_ide),
            linked_urls_json = excluded.linked_urls_json;
        """
}

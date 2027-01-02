// 提供活动事件流与上下文简报快照在 SQLite 中的追加、查询与滚动清理仓储。
import Foundation

/// 表示持久化存储在 activity_events 表中的单条脱敏活动事件记录。
public struct ActivityEventRecord: Codable, Sendable, Equatable {
    public let id: Int64
    public let source: String
    public let entityKey: String?
    public let summary: String
    public let createdAt: Int64

    /// 使用自增主键、来源、实体键、摘要文本与创建毫秒时间戳初始化活动事件记录。
    public init(id: Int64, source: String, entityKey: String?, summary: String, createdAt: Int64) {
        self.id = id
        self.source = source
        self.entityKey = entityKey
        self.summary = summary
        self.createdAt = createdAt
    }
}

/// 负责活动事件记录的写入、窗口查询、14 天滚动清理以及上下文简报快照读写。
public struct ActivityRepository: Sendable {
    private let database: SQLiteDatabase

    /// 使用底层 SQLite 数据库实例初始化活动事件与上下文快照仓储。
    public init(database: SQLiteDatabase) {
        self.database = database
    }

    /// 向 activity_events 表追加一条新活动事件并返回自增行号。
    @discardableResult
    public func append(
        source: String,
        entityKey: String?,
        summary: String,
        createdAt: Int64
    ) throws -> Int64 {
        try database.insertAndReturnRowId(
            Self.insertEventSQL,
            bindings: [
                .text(source),
                .optionalText(entityKey),
                .text(summary),
                .integer(createdAt),
            ]
        )
    }

    /// 查询指定毫秒时间戳之后产生的近期活动事件并按时间倒序返回。
    public func fetchRecent(
        sinceMs: Int64,
        limit: Int = CoreConstants.defaultActivityFetchLimit
    ) throws -> [ActivityEventRecord] {
        let clampedLimit = max(1, limit)
        return try database.query(
            Self.selectRecentSQL,
            bindings: [.integer(sinceMs), .integer(Int64(clampedLimit))]
        ) { row in
            try ActivityEventRecord(
                id: row.requiredInt64(at: 0),
                source: row.requiredString(at: 1),
                entityKey: row.string(at: 2),
                summary: row.requiredString(at: 3),
                createdAt: row.requiredInt64(at: 4)
            )
        }
    }

    /// 删除创建时间早于指定截止毫秒时间戳的过期活动事件并返回清理条数。
    @discardableResult
    public func pruneOlderThan(cutoffMs: Int64) throws -> Int {
        try database.runStatement(Self.pruneEventsSQL, bindings: [.integer(cutoffMs)])
    }

    /// 统计指定来源在给定时间窗口内按实体键分组的活动交互次数映射。
    public func fetchEntityCounts(source: String, sinceMs: Int64) throws -> [String: Int] {
        let pairs = try database.query(
            Self.selectEntityCountsSQL,
            bindings: [.text(source), .integer(sinceMs)]
        ) { row in
            try (row.requiredString(at: 0), Int(row.requiredInt64(at: 1)))
        }
        return Dictionary(uniqueKeysWithValues: pairs)
    }

    /// 清理历史上下文简报快照仅保留最近的指定条数并返回本次删除条数。
    @discardableResult
    public func pruneContextSnapshots(
        keepLatest: Int = CoreConstants.contextSnapshotKeepLatestCount
    ) throws -> Int {
        let clampedKeep = max(1, keepLatest)
        return try database.runStatement(Self.pruneSnapshotsSQL, bindings: [.integer(Int64(clampedKeep))])
    }

    /// 将最新生成的上下文简报持久化写入 context_snapshots 表。
    public func saveContextSnapshot(
        _ brief: ContextBriefData,
        modelUsed: String = CoreConstants.contextBriefRuleModelId
    ) throws {
        let workstreamsData = try JSONEncoder().encode(brief.workstreams)
        let workstreamsJSON = String(data: workstreamsData, encoding: .utf8) ?? CoreConstants.sqliteEmptyJSONArray
        _ = try database.insertAndReturnRowId(
            Self.insertSnapshotSQL,
            bindings: [
                .text(brief.summary),
                .text(workstreamsJSON),
                .text(modelUsed),
                .integer(brief.generatedAt),
            ]
        )
    }

    /// 读取最近一次持久化的上下文简报快照，表为空时返回空值。
    public func fetchLatestContextSnapshot() throws -> ContextBriefData? {
        let items = try database.query(Self.selectLatestSnapshotSQL) { row in
            let summary = try row.requiredString(at: 0)
            let workstreamsRaw = row.string(at: 1) ?? CoreConstants.sqliteEmptyJSONArray
            let modelUsed = try row.requiredString(at: 2)
            let createdAt = row.requiredInt64(at: 3)
            let workstreams = (try? JSONDecoder().decode(
                [ContextWorkstreamItem].self,
                from: Data(workstreamsRaw.utf8)
            )) ?? []
            let sourceMode = Self.sourceMode(for: modelUsed)
            return ContextBriefData(
                summary: summary,
                workstreams: workstreams,
                sourceMode: sourceMode,
                generatedAt: createdAt
            )
        }
        return items.first
    }

    /// 根据持久化记录的模型标识映射上下文简报生成来源枚举。
    private static func sourceMode(for modelUsed: String) -> ContextSourceMode {
        if modelUsed == CoreConstants.contextBriefRuleModelId {
            return .rule
        }
        if modelUsed == CoreConstants.contextBriefLocalModelId {
            return .localLLM
        }
        let normalized = modelUsed.lowercased()
        if modelUsed == CoreConstants.contextBriefCloudModelId
            || CoreConstants.contextBriefCloudModelMarkers.contains(where: { normalized.contains($0) }) {
            return .cloudLLM
        }
        return .localLLM
    }

    private static let insertEventSQL = """
    INSERT INTO activity_events (source, entity_key, summary, created_at)
    VALUES (?, ?, ?, ?);
    """

    private static let selectRecentSQL = """
    SELECT id, source, entity_key, summary, created_at
    FROM activity_events
    WHERE created_at >= ?
    ORDER BY created_at DESC, id DESC
    LIMIT ?;
    """

    private static let pruneEventsSQL = "DELETE FROM activity_events WHERE created_at < ?;"

    private static let insertSnapshotSQL = """
    INSERT INTO context_snapshots (summary_text, workstreams_json, model_used, created_at)
    VALUES (?, ?, ?, ?);
    """

    private static let selectLatestSnapshotSQL = """
    SELECT summary_text, workstreams_json, model_used, created_at
    FROM context_snapshots
    ORDER BY created_at DESC, id DESC
    LIMIT 1;
    """

    private static let selectEntityCountsSQL = """
    SELECT entity_key, COUNT(*)
    FROM activity_events
    WHERE source = ? AND entity_key IS NOT NULL AND created_at >= ?
    GROUP BY entity_key;
    """

    private static let pruneSnapshotsSQL = """
    DELETE FROM context_snapshots
    WHERE id NOT IN (
        SELECT id FROM context_snapshots
        ORDER BY created_at DESC, id DESC
        LIMIT ?
    );
    """
}

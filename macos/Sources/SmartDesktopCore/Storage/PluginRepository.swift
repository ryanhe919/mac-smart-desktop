// 提供 SQLite plugins 表的强类型插件状态持久化读写及历史 plugin-state.json 迁移仓储。
import Foundation

/// 映射 SQLite plugins 表完整列结构的强类型插件持久化状态记录。
public struct PluginPersistedRecord: Codable, Sendable, Equatable {
    public let id: String
    public var approvalState: PluginApprovalState
    public var enabled: Bool
    public var configJSON: String
    public var intervalOverride: Int?
    public var approvedSHA256: String?
    public var activeSnapshotId: String?
    public var lastError: String?
    public var lastSignalAt: Int64?
    public let createdAt: Int64
    public var updatedAt: Int64

    /// 使用插件标识、授权态、启停状态、配置 JSON、校验摘要、快照标识与时间戳初始化记录。
    public init(
        id: String,
        approvalState: PluginApprovalState = .pending,
        enabled: Bool = false,
        configJSON: String = CoreConstants.pluginDefaultConfigJSON,
        intervalOverride: Int? = nil,
        approvedSHA256: String? = nil,
        activeSnapshotId: String? = nil,
        lastError: String? = nil,
        lastSignalAt: Int64? = nil,
        createdAt: Int64,
        updatedAt: Int64
    ) {
        self.id = id
        self.approvalState = approvalState
        self.enabled = enabled
        self.configJSON = configJSON
        self.intervalOverride = intervalOverride
        self.approvedSHA256 = approvedSHA256
        self.activeSnapshotId = activeSnapshotId
        self.lastError = lastError
        self.lastSignalAt = lastSignalAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// 映射历史磁盘目录 plugin-state.json 结构的轻量解码模型。
private struct LegacyPluginStateFile: Decodable {
    let approvalState: PluginApprovalState
    let enabled: Bool
    let createdAt: Int64
    let updatedAt: Int64
}

/// 负责在 SQLite plugins 表中读写插件权威状态并一次性迁移历史 plugin-state.json 文件。
public struct PluginRepository: Sendable {
    private let database: SQLiteDatabase

    /// 使用底层 SQLite 数据库实例初始化插件持久化仓储。
    public init(database: SQLiteDatabase) {
        self.database = database
    }

    /// 按创建时间与标识稳定排序读取全部持久化插件状态记录。
    public func fetchAll() throws -> [PluginPersistedRecord] {
        try database.query(Self.selectAllSQL) { row in
            try decodeRecord(from: row)
        }
    }

    /// 按唯一插件标识读取单条持久化状态记录，不存在时返回空值。
    public func fetch(id: String) throws -> PluginPersistedRecord? {
        let items = try database.query(Self.selectByIdSQL, bindings: [.text(id)]) { row in
            try decodeRecord(from: row)
        }
        return items.first
    }

    /// 插入新插件状态或按唯一标识原子覆盖更新已有状态记录。
    public func upsert(_ record: PluginPersistedRecord) throws {
        let bindings = makeBindings(for: record)
        _ = try database.runStatement(Self.upsertSQL, bindings: bindings)
    }

    /// 按唯一插件标识从 plugins 表删除指定插件状态记录。
    public func delete(id: String) throws {
        _ = try database.runStatement(Self.deleteSQL, bindings: [.text(id)])
    }

    /// 扫描插件根目录将历史 Plugins/<id>/plugin-state.json 一次性迁移入库并重命名为 .migrated。
    @discardableResult
    public func migrateLegacyStateFiles(in pluginsDirectoryURL: URL) throws -> Int {
        let fm = FileManager.default
        guard fm.fileExists(atPath: pluginsDirectoryURL.path) else {
            return 0
        }
        let entries = try fm.contentsOfDirectory(
            at: pluginsDirectoryURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        var migratedCount = 0
        for entry in entries.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if try migrateSingleDirectoryIfNeeded(entry, fileManager: fm) {
                migratedCount += 1
            }
        }
        return migratedCount
    }

    /// 迁移单个插件目录下的历史状态文件并在落库后将其重命名为 .migrated。
    private func migrateSingleDirectoryIfNeeded(
        _ directoryURL: URL,
        fileManager: FileManager
    ) throws -> Bool {
        let pluginId = directoryURL.lastPathComponent
        guard PluginSignalTopicValidator.isValidPluginId(pluginId) else {
            return false
        }
        let legacyURL = directoryURL.appendingPathComponent(CoreConstants.pluginLegacyStateFileName)
        guard fileManager.fileExists(atPath: legacyURL.path) else {
            return false
        }
        let migratedURL = directoryURL.appendingPathComponent(
            CoreConstants.pluginLegacyStateFileName + CoreConstants.pluginLegacyStateMigratedSuffix
        )
        if try fetch(id: pluginId) == nil,
           let data = try? Data(contentsOf: legacyURL),
           let legacy = try? JSONDecoder().decode(LegacyPluginStateFile.self, from: data) {
            let record = PluginPersistedRecord(
                id: pluginId,
                approvalState: legacy.approvalState,
                enabled: legacy.enabled,
                configJSON: CoreConstants.pluginDefaultConfigJSON,
                intervalOverride: nil,
                approvedSHA256: nil,
                activeSnapshotId: nil,
                lastError: nil,
                lastSignalAt: nil,
                createdAt: legacy.createdAt,
                updatedAt: legacy.updatedAt
            )
            try upsert(record)
        }
        if fileManager.fileExists(atPath: migratedURL.path) {
            try? fileManager.removeItem(at: migratedURL)
        }
        try fileManager.moveItem(at: legacyURL, to: migratedURL)
        return true
    }

    /// 将插件状态模型映射为与 upsert 语句列顺序一一对应的绑定参数数组。
    private func makeBindings(for record: PluginPersistedRecord) -> [SQLiteValue] {
        [
            .text(record.id),
            .text(record.approvalState.rawValue),
            .integer(record.enabled ? 1 : 0),
            .text(record.configJSON),
            .optionalInteger(record.intervalOverride.map(Int64.init)),
            .optionalText(record.approvedSHA256),
            .optionalText(record.activeSnapshotId),
            .optionalText(record.lastError),
            .optionalInteger(record.lastSignalAt),
            .integer(record.createdAt),
            .integer(record.updatedAt),
        ]
    }

    /// 将单行 SQLite 查询结果解码为强类型插件持久化状态记录。
    private func decodeRecord(from row: SQLiteRow) throws -> PluginPersistedRecord {
        let approvalRaw = try row.requiredString(at: 1)
        guard let approval = PluginApprovalState(rawValue: approvalRaw) else {
            throw SmartDesktopError.internalError("Invalid stored plugin approval_state '\(approvalRaw)'")
        }
        return try PluginPersistedRecord(
            id: row.requiredString(at: 0),
            approvalState: approval,
            enabled: row.bool(at: 2),
            configJSON: row.requiredString(at: 3),
            intervalOverride: row.int64(at: 4).map(Int.init),
            approvedSHA256: row.string(at: 5),
            activeSnapshotId: row.string(at: 6),
            lastError: row.string(at: 7),
            lastSignalAt: row.int64(at: 8),
            createdAt: row.requiredInt64(at: 9),
            updatedAt: row.requiredInt64(at: 10)
        )
    }

    private static let selectColumns = """
    id, approval_state, enabled, config_json, interval_override,
    approved_sha256, active_snapshot_id, last_error, last_signal_at,
    created_at, updated_at
    """

    private static let selectAllSQL =
        "SELECT \(selectColumns) FROM plugins ORDER BY created_at ASC, id ASC;"
    private static let selectByIdSQL =
        "SELECT \(selectColumns) FROM plugins WHERE id = ?;"
    private static let deleteSQL = "DELETE FROM plugins WHERE id = ?;"
    private static let upsertSQL = """
    INSERT INTO plugins (
        \(selectColumns)
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        approval_state = excluded.approval_state,
        enabled = excluded.enabled,
        config_json = excluded.config_json,
        interval_override = excluded.interval_override,
        approved_sha256 = excluded.approved_sha256,
        active_snapshot_id = excluded.active_snapshot_id,
        last_error = excluded.last_error,
        last_signal_at = excluded.last_signal_at,
        created_at = excluded.created_at,
        updated_at = excluded.updated_at;
    """
}

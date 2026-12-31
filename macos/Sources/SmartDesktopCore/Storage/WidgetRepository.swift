// 提供桌面小组件实例在 SQLite widgets 表中的强类型持久化读写仓储。
import Foundation

/// 负责在 SQLite 中查询、写入与删除桌面小组件权威状态记录。
public struct WidgetRepository: Sendable {
    private let database: SQLiteDatabase

    /// 使用底层 SQLite 数据库实例初始化小组件仓储。
    public init(database: SQLiteDatabase) {
        self.database = database
    }

    /// 读取全部活跃与已归档的桌面小组件实例并按创建时间稳定排序。
    public func fetchAll() throws -> [WidgetInstance] {
        try database.query(Self.selectAllSQL) { row in
            try decodeWidget(from: row)
        }
    }

    /// 按唯一标识读取单个小组件实例，不存在时返回空值。
    public func fetch(id: String) throws -> WidgetInstance? {
        let items = try database.query(Self.selectByIdSQL, bindings: [.text(id)]) { row in
            try decodeWidget(from: row)
        }
        return items.first
    }

    /// 插入新组件或按唯一标识覆盖更新已有组件的全部权威属性。
    public func upsert(_ widget: WidgetInstance) throws {
        let bindings = try makeBindings(for: widget)
        _ = try database.runStatement(Self.upsertSQL, bindings: bindings)
    }

    /// 在单个原子事务内批量插入或更新多个小组件记录。
    public func upsertBatch(_ widgets: [WidgetInstance]) throws {
        guard !widgets.isEmpty else {
            return
        }
        try database.inTransaction { connection in
            for widget in widgets {
                let bindings = try makeBindings(for: widget)
                _ = try connection.runStatement(Self.upsertSQL, bindings: bindings)
            }
        }
    }

    /// 按唯一标识从 widgets 表永久删除指定小组件记录。
    public func delete(id: String) throws {
        _ = try database.runStatement(Self.deleteSQL, bindings: [.text(id)])
    }

    /// 在单个原子事务内以指定完整组件集合替换 widgets 表全部记录。
    public func replaceAll(with widgets: [WidgetInstance]) throws {
        try database.inTransaction { connection in
            _ = try connection.runStatement(Self.deleteAllSQL)
            for widget in widgets {
                let bindings = try makeBindings(for: widget)
                _ = try connection.runStatement(Self.upsertSQL, bindings: bindings)
            }
        }
    }

    /// 将小组件强类型模型编码为与 upsert 语句列顺序一一对应的参数数组。
    private func makeBindings(for widget: WidgetInstance) throws -> [SQLiteValue] {
        let encoder = JSONEncoder()
        let capabilitiesJSON = try encodeJSONString(widget.capabilities, using: encoder)
        let stateJSON = try encodeJSONString(widget.state, using: encoder)
        let specJSON = try widget.spec.map { try encodeJSONString($0, using: encoder) }
        let sandboxJSON = try widget.sandbox.map { try encodeJSONString($0, using: encoder) }
        let appearanceJSON = try widget.appearance.map { try encodeJSONString($0, using: encoder) }
        return [
            .text(widget.id),
            .text(widget.title),
            .text(widget.renderMode.rawValue),
            .text(widget.source.rawValue),
            .text(widget.status.rawValue),
            .integer(widget.locked ? 1 : 0),
            .text(widget.sizeHint.rawValue),
            .integer(Int64(widget.grid.x)),
            .integer(Int64(widget.grid.y)),
            .integer(Int64(widget.grid.w)),
            .integer(Int64(widget.grid.h)),
            .real(widget.priorityScore),
            .optionalText(widget.userPrompt),
            .text(capabilitiesJSON),
            .text(stateJSON),
            .optionalText(specJSON),
            .optionalText(sandboxJSON),
            .integer(Int64(widget.version)),
            .integer(widget.createdAt),
            .integer(widget.updatedAt),
            .integer(widget.lastInteractedAt),
            .optionalText(widget.pluginId),
            .optionalText(appearanceJSON),
        ]
    }

    /// 在持久化反序列化边界将单行 SQLite 记录解码为强类型小组件实例。
    private func decodeWidget(from row: SQLiteRow) throws -> WidgetInstance {
        let decoder = JSONDecoder()
        let renderMode = try decodeEnum(WidgetRenderMode.self, from: row, at: 2)
        let source = try decodeEnum(WidgetSource.self, from: row, at: 3)
        let status = try decodeEnum(WidgetStatus.self, from: row, at: 4)
        let sizeHint = try decodeEnum(SizeHint.self, from: row, at: 6)
        let capabilities: WidgetCapabilities = try decodeJSONString(
            row.requiredString(at: 13),
            using: decoder
        )
        let state: JSONObject = try decodeJSONString(row.requiredString(at: 14), using: decoder)
        let payload = try decodePayload(mode: renderMode, row: row, decoder: decoder)
        let appearance: WidgetAppearance? = try row.string(at: 22).map {
            try decodeJSONString($0, using: decoder)
        }
        return try WidgetInstance(
            id: row.requiredString(at: 0),
            title: row.requiredString(at: 1),
            source: source,
            status: status,
            locked: row.bool(at: 5),
            sizeHint: sizeHint,
            grid: GridRect(
                x: row.int(at: 7),
                y: row.int(at: 8),
                w: row.int(at: 9),
                h: row.int(at: 10)
            ),
            priorityScore: row.double(at: 11),
            userPrompt: row.string(at: 12),
            pluginId: row.string(at: 21),
            capabilities: capabilities,
            state: state,
            appearance: appearance,
            version: row.int(at: 17),
            createdAt: row.requiredInt64(at: 18),
            updatedAt: row.requiredInt64(at: 19),
            lastInteractedAt: row.requiredInt64(at: 20),
            payload: payload
        )
    }

    /// 根据渲染模式从互斥的 spec_json 或 sandbox_bundle 列解码组件负载。
    private func decodePayload(
        mode: WidgetRenderMode,
        row: SQLiteRow,
        decoder: JSONDecoder
    ) throws -> WidgetPayload {
        switch mode {
        case .schema:
            let specRaw = try row.requiredString(at: 15)
            return try .schema(decodeJSONString(specRaw, using: decoder))
        case .sandbox:
            let sandboxRaw = try row.requiredString(at: 16)
            return try .sandbox(decodeJSONString(sandboxRaw, using: decoder))
        }
    }

    /// 从指定文本列解析字符串原始值枚举并在值非法时抛出内部错误。
    private func decodeEnum<T: RawRepresentable>(
        _ type: T.Type,
        from row: SQLiteRow,
        at index: Int32
    ) throws -> T where T.RawValue == String {
        let raw = try row.requiredString(at: index)
        guard let value = T(rawValue: raw) else {
            throw SmartDesktopError.internalError("Invalid stored enum value '\(raw)'")
        }
        return value
    }

    /// 将可编码值序列化为 UTF-8 JSON 字符串。
    private func encodeJSONString(_ value: some Encodable, using encoder: JSONEncoder) throws -> String {
        let data = try encoder.encode(value)
        guard let json = String(data: data, encoding: .utf8) else {
            throw SmartDesktopError.internalError("Failed encoding JSON payload to UTF-8")
        }
        return json
    }

    /// 将 UTF-8 JSON 字符串反序列化为目标可解码类型。
    private func decodeJSONString<T: Decodable>(_ raw: String, using decoder: JSONDecoder) throws -> T {
        try decoder.decode(T.self, from: Data(raw.utf8))
    }

    private static let selectColumns = """
    id, title, render_mode, source, status, locked, size_hint,
    grid_x, grid_y, grid_w, grid_h, priority_score, user_prompt,
    capabilities_json, state_json, spec_json, sandbox_bundle,
    version, created_at, updated_at, last_interacted_at, plugin_id, appearance_json
    """

    private static let selectAllSQL = "SELECT \(selectColumns) FROM widgets ORDER BY created_at ASC, id ASC;"
    private static let selectByIdSQL = "SELECT \(selectColumns) FROM widgets WHERE id = ?;"
    private static let deleteSQL = "DELETE FROM widgets WHERE id = ?;"
    private static let deleteAllSQL = "DELETE FROM widgets;"
    private static let upsertSQL = """
    INSERT INTO widgets (
        \(selectColumns)
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        title = excluded.title,
        render_mode = excluded.render_mode,
        source = excluded.source,
        status = excluded.status,
        locked = excluded.locked,
        size_hint = excluded.size_hint,
        grid_x = excluded.grid_x,
        grid_y = excluded.grid_y,
        grid_w = excluded.grid_w,
        grid_h = excluded.grid_h,
        priority_score = excluded.priority_score,
        user_prompt = excluded.user_prompt,
        capabilities_json = excluded.capabilities_json,
        state_json = excluded.state_json,
        spec_json = excluded.spec_json,
        sandbox_bundle = excluded.sandbox_bundle,
        version = excluded.version,
        created_at = excluded.created_at,
        updated_at = excluded.updated_at,
        last_interacted_at = excluded.last_interacted_at,
        plugin_id = excluded.plugin_id,
        appearance_json = excluded.appearance_json;
    """
}

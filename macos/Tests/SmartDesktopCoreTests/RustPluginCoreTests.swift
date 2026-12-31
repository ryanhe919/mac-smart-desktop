// 验证 Rust 插件领域模型编解码、主题校验、向后兼容与 SQLite V1 到 V2 无损迁移。
import Foundation
import SmartDesktopCore
import SQLite3
import Testing

/// 覆盖 Rust 插件核心契约模型、校验器、旧数据兼容性与 SQLite V2 迁移的测试套件。
@Suite
struct RustPluginCoreTests {
    /// 验证 RustToolchainStatus 与 RustPluginSummary 在空值时显式输出 JSON null 并无损往返解码。
    @Test
    func toolchainAndPluginSummaryEncodeExplicitNullKeys() throws {
        let unavailable = RustToolchainStatus.unavailable(checkedAt: CoreTestConstants.pluginSampleTsMs)
        let unavailableData = try JSONEncoder().encode(unavailable)
        let unavailableJSON = try JSONDecoder().decode(JSONObject.self, from: unavailableData)
        #expect(unavailableJSON["rustcPath"] == .null)
        #expect(unavailableJSON["rustcVersion"] == .null)
        #expect(unavailableJSON["cargoPath"] == .null)
        #expect(unavailableJSON["cargoVersion"] == .null)
        #expect(unavailableJSON["available"] == .bool(false))
        #expect(unavailableJSON["source"] == nil)
        #expect(unavailableJSON["diagnostic"] == nil)
        #expect(try JSONDecoder().decode(RustToolchainStatus.self, from: unavailableData) == unavailable)

        let summary = makeSamplePluginSummary(sourcePreview: nil, lastError: nil, lastSignalAt: nil)
        let summaryData = try JSONEncoder().encode(summary)
        let summaryJSON = try JSONDecoder().decode(JSONObject.self, from: summaryData)
        #expect(summaryJSON["sourcePreview"] == .null)
        #expect(summaryJSON["lastError"] == .null)
        #expect(summaryJSON["lastSignalAt"] == .null)
        #expect(try JSONDecoder().decode(RustPluginSummary.self, from: summaryData) == summary)
    }

    /// 验证 RustToolchainStatus 省略可选字段时不输出 source/diagnostic null 且全部来源层级与诊断编解码无损。
    @Test
    func toolchainStatusOmitsNilOptionalKeysAndRoundTripsAllSources() throws {
        let omitted = RustToolchainStatus(
            available: true,
            rustcPath: CoreTestConstants.pluginSampleRustcPath,
            rustcVersion: CoreTestConstants.pluginSampleRustcVersion,
            cargoPath: CoreTestConstants.pluginSampleCargoPath,
            cargoVersion: CoreTestConstants.pluginSampleCargoVersion,
            checkedAt: CoreTestConstants.pluginSampleTsMs
        )
        let omittedData = try JSONEncoder().encode(omitted)
        let omittedText = try #require(String(data: omittedData, encoding: .utf8))
        #expect(!omittedText.contains("\"source\""))
        #expect(!omittedText.contains("\"diagnostic\""))
        let decodedOmitted = try JSONDecoder().decode(RustToolchainStatus.self, from: omittedData)
        #expect(decodedOmitted == omitted)
        #expect(decodedOmitted.source == nil)
        #expect(decodedOmitted.diagnostic == nil)

        for source in [RustToolchainSource.bundled, .managed, .custom, .system, .none] {
            let isAvailable = source != .none
            let diagnostic = isAvailable ? nil : CoreConstants.rustToolchainMissingCLTDiagnostic
            let status = RustToolchainStatus(
                available: isAvailable,
                rustcPath: isAvailable ? CoreTestConstants.pluginSampleRustcPath : nil,
                rustcVersion: isAvailable ? CoreTestConstants.pluginSampleRustcVersion : nil,
                cargoPath: isAvailable ? CoreTestConstants.pluginSampleCargoPath : nil,
                cargoVersion: isAvailable ? CoreTestConstants.pluginSampleCargoVersion : nil,
                checkedAt: CoreTestConstants.pluginSampleTsMs,
                source: source,
                diagnostic: diagnostic
            )
            let encoded = try JSONEncoder().encode(status)
            let jsonObj = try JSONDecoder().decode(JSONObject.self, from: encoded)
            #expect(jsonObj["source"] == .string(source.rawValue))
            #expect(jsonObj["diagnostic"] == diagnostic.map { JSONValue.string($0) })
            #expect(try JSONDecoder().decode(RustToolchainStatus.self, from: encoded) == status)
        }

        let sysroot = URL(fileURLWithPath: CoreTestConstants.pluginPortableSysrootPath, isDirectory: true)
        let linker = URL(fileURLWithPath: CoreTestConstants.pluginPortableLinkerPath, isDirectory: false)
        #expect(ResolvedRustToolchain(status: omitted, sysrootURL: sysroot, linkerURL: linker).isPortable)
        #expect(!ResolvedRustToolchain(status: omitted, sysrootURL: sysroot, linkerURL: nil).isPortable)
        #expect(!ResolvedRustToolchain(status: .unavailable(), sysrootURL: sysroot, linkerURL: linker).isPortable)
    }

    /// 验证 PluginSignalTopicValidator 对合法与非法 PluginId、主题、归属前缀及 SHA-256 的判定。
    @Test
    func pluginTopicValidatorChecksPositiveAndNegativeCases() {
        #expect(PluginSignalTopicValidator.isValidPluginId(CoreTestConstants.pluginSampleId))
        #expect(PluginSignalTopicValidator.isValidPluginSignalTopic(CoreTestConstants.pluginSampleTopic))
        #expect(
            PluginSignalTopicValidator.isTopic(
                CoreTestConstants.pluginSampleTopic,
                ownedBy: CoreTestConstants.pluginSampleId
            )
        )
        #expect(
            !PluginSignalTopicValidator.isTopic(
                CoreTestConstants.pluginOtherTopic,
                ownedBy: CoreTestConstants.pluginSampleId
            )
        )
        #expect(
            PluginSignalTopicValidator.extractPluginId(from: CoreTestConstants.pluginSampleTopic)
                == CoreTestConstants.pluginSampleId
        )
        #expect(PluginSignalTopicValidator.isValidSHA256Hex(CoreTestConstants.pluginSampleHash))
        #expect(!PluginSignalTopicValidator.isValidSHA256Hex(CoreTestConstants.pluginInvalidHashUpper))

        for badId in CoreTestConstants.pluginInvalidIds {
            #expect(!PluginSignalTopicValidator.isValidPluginId(badId))
        }
        for badTopic in CoreTestConstants.pluginInvalidTopics {
            #expect(!PluginSignalTopicValidator.isValidPluginSignalTopic(badTopic))
            #expect(PluginSignalTopicValidator.extractPluginId(from: badTopic) == nil)
        }
    }

    /// 验证 WidgetCapabilities.pluginSubscriptions 与 WidgetInstance.pluginId 向后兼容编解码。
    @Test
    func capabilitiesAndWidgetInstanceRemainBackwardCompatible() throws {
        let legacyCapsJSON = #"{"subscriptions":["system.time"],"actions":[],"storage":false}"#
        let legacyCaps = try JSONDecoder().decode(WidgetCapabilities.self, from: Data(legacyCapsJSON.utf8))
        #expect(legacyCaps.pluginSubscriptions == nil)
        let encodedLegacy = try JSONEncoder().encode(legacyCaps)
        let reencodedLegacy = try JSONDecoder().decode(JSONObject.self, from: encodedLegacy)
        #expect(reencodedLegacy["pluginSubscriptions"] == nil)

        let pluginCaps = WidgetCapabilities(
            subscriptions: [],
            pluginSubscriptions: [CoreTestConstants.pluginSampleTopic],
            actions: [.copyText],
            storage: false
        )
        let encodedPluginCaps = try JSONEncoder().encode(pluginCaps)
        let decodedPluginCaps = try JSONDecoder().decode(WidgetCapabilities.self, from: encodedPluginCaps)
        #expect(decodedPluginCaps == pluginCaps)

        let boundWidget = makeBoundSandboxWidget()
        let encodedWidget = try JSONEncoder().encode(boundWidget)
        let decodedWidget = try JSONDecoder().decode(WidgetInstance.self, from: encodedWidget)
        #expect(decodedWidget.pluginId == CoreTestConstants.pluginSampleId)
        #expect(decodedWidget.capabilities.pluginSubscriptions == [CoreTestConstants.pluginSampleTopic])

        var legacyWidgetJSON = try JSONDecoder().decode(JSONObject.self, from: encodedWidget)
        legacyWidgetJSON.removeValue(forKey: "pluginId")
        let legacyWidgetData = try JSONEncoder().encode(legacyWidgetJSON)
        let decodedLegacyWidget = try JSONDecoder().decode(WidgetInstance.self, from: legacyWidgetData)
        #expect(decodedLegacyWidget.pluginId == nil)
    }

    /// 验证 SQLite 旧版 V1 widgets 表在打开时无损迁移至 V4、补齐 plugin_id/appearance_json 列与 plugins/user_memories 表。
    @Test
    func sqliteMigratesLegacyV1TableToV4Losslessly() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.pluginMigrationDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent(CoreTestConstants.pluginMigrationDBFile)

        try seedLegacyV1Database(at: dbURL)

        let migratedDB = try SQLiteDatabase(url: dbURL)
        #expect(try migratedDB.schemaVersion() == CoreConstants.sqliteSchemaVersionV4)
        let columns = try migratedDB.query("PRAGMA table_info(widgets);") { $0.string(at: 1) ?? "" }
        #expect(columns.contains("plugin_id"))
        #expect(columns.contains(CoreTestConstants.pluginAppearanceColumnName))
        let tables = try migratedDB.query("SELECT name FROM sqlite_master WHERE type = 'table';") {
            $0.string(at: 0) ?? ""
        }
        #expect(tables.contains(CoreTestConstants.memoryTableName))
        #expect(tables.contains(CoreTestConstants.pluginsTableName))

        let repo = WidgetRepository(database: migratedDB)
        let legacyRow = try #require(try repo.fetch(id: CoreTestConstants.pluginLegacyWidgetId))
        #expect(legacyRow.title == CoreTestConstants.pluginLegacyWidgetTitle)
        #expect(legacyRow.pluginId == nil)

        let boundWidget = makeBoundSandboxWidget()
        try repo.upsert(boundWidget)
        let reloadedBound = try #require(try repo.fetch(id: CoreTestConstants.pluginBoundWidgetId))
        #expect(reloadedBound.pluginId == CoreTestConstants.pluginSampleId)
        #expect(reloadedBound == boundWidget)
    }

    /// 验证旧版缺失 autoApproveAIPlugins 字段的用户偏好 JSON 解码默认回退为 false。
    @Test
    func legacyPreferencesDecodeAutoApproveAIPluginsAsFalse() throws {
        let legacyJSON = """
        {
          "workspaceRoots": [],
          "enableProjectGit": true,
          "enableDevPorts": true,
          "enableInbox": true,
          "enableActiveApp": true,
          "enableITerm2": false,
          "hudHotKeyPreset": "option_space"
        }
        """
        let decoded = try JSONDecoder().decode(UserPreferences.self, from: Data(legacyJSON.utf8))
        #expect(!decoded.autoApproveAIPlugins)

        let db = try SQLiteDatabase.inMemory()
        let repo = PreferencesRepository(database: db)
        var enabledPrefs = decoded
        enabledPrefs.autoApproveAIPlugins = true
        try repo.save(enabledPrefs, updatedAt: CoreTestConstants.pluginSampleTsMs)
        let loaded = try repo.load()
        #expect(loaded.autoApproveAIPlugins)
    }

    /// 验证 PluginSignalData 边界解码拒绝非法主题、非对象载荷与负毫秒时间戳。
    @Test
    func pluginSignalDataBoundaryRejectsInvalidFrames() throws {
        let validJSON = """
        {"topic":"\(CoreTestConstants.pluginSampleTopic)","data":{"tempC":\(CoreTestConstants.pluginTempCValue)},"ts":\(CoreTestConstants.pluginSampleTsMs)}
        """
        let decoded = try JSONDecoder().decode(PluginSignalData.self, from: Data(validJSON.utf8))
        #expect(decoded.topic == CoreTestConstants.pluginSampleTopic)
        #expect(decoded.ts == CoreTestConstants.pluginSampleTsMs)

        let badFrames = [
            #"{"topic":"system.time","data":{"v":1},"ts":100}"#,
            #"{"topic":"plugin.gpu-thermal.metrics","data":[1,2],"ts":100}"#,
            #"{"topic":"plugin.gpu-thermal.metrics","data":{"v":1},"ts":-5}"#,
        ]
        for raw in badFrames {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(PluginSignalData.self, from: Data(raw.utf8))
            }
        }
    }

    /// 使用原生 sqlite3 C API 构造不含 plugin_id 列的真实 V1 旧库与预置便签行。
    private func seedLegacyV1Database(at url: URL) throws {
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        guard status == SQLITE_OK, let validHandle = handle else {
            throw SmartDesktopError.internalError("Failed creating legacy V1 fixture database")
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
            created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, last_interacted_at INTEGER NOT NULL
        );
        INSERT INTO widgets VALUES (
            '\(CoreTestConstants.pluginLegacyWidgetId)', '\(CoreTestConstants.pluginLegacyWidgetTitle)',
            'schema', 'auto', 'active', 1, 'S', 0, 0, 2, 2, 0.8, NULL,
            '{"subscriptions":[],"actions":[],"storage":true}', '{}', '\(specJSON)', NULL,
            1, \(CoreTestConstants.pluginSampleTsMs), \(CoreTestConstants.pluginSampleTsMs), \(CoreTestConstants.pluginSampleTsMs)
        );
        PRAGMA user_version = 1;
        """
        let execStatus = sqlite3_exec(validHandle, sql, nil, nil, nil)
        #expect(execStatus == SQLITE_OK)
    }

    /// 构造用于编解码测试的 RustPluginSummary 标准样本。
    private func makeSamplePluginSummary(
        sourcePreview: String?,
        lastError: String?,
        lastSignalAt: Int64?
    ) -> RustPluginSummary {
        RustPluginSummary(
            id: CoreTestConstants.pluginSampleId,
            name: CoreTestConstants.pluginSampleName,
            description: CoreTestConstants.pluginSampleDesc,
            version: CoreTestConstants.pluginSampleVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [CoreTestConstants.pluginSampleTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreTestConstants.pluginSampleIntervalMs,
            approvalState: .pending,
            enabled: false,
            status: .pendingApproval,
            sourceHash: CoreTestConstants.pluginSampleHash,
            sourcePreview: sourcePreview,
            lastError: lastError,
            lastSignalAt: lastSignalAt,
            createdAt: CoreTestConstants.pluginSampleTsMs,
            updatedAt: CoreTestConstants.pluginSampleTsMs
        )
    }

    /// 构造绑定示例 Rust 插件的沙箱小组件测试样本。
    private func makeBoundSandboxWidget() -> WidgetInstance {
        let sandbox = SandboxMetadata(
            bundleVersion: CoreConstants.sandboxBundleVersionCurrent,
            html: "<div>gpu</div>",
            cspProfile: CoreConstants.sandboxStrictCSPProfile,
            auditedAt: CoreTestConstants.pluginSampleTsMs,
            contentHash: CoreTestConstants.pluginSampleHash
        )
        return WidgetInstance(
            id: CoreTestConstants.pluginBoundWidgetId,
            title: CoreTestConstants.pluginBoundWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 4, y: 0, w: 4, h: 2),
            priorityScore: 0.75,
            userPrompt: "GPU thermal monitor",
            pluginId: CoreTestConstants.pluginSampleId,
            capabilities: WidgetCapabilities(
                subscriptions: [],
                pluginSubscriptions: [CoreTestConstants.pluginSampleTopic],
                actions: [],
                storage: false
            ),
            state: [:],
            version: 1,
            createdAt: CoreTestConstants.pluginSampleTsMs,
            updatedAt: CoreTestConstants.pluginSampleTsMs,
            lastInteractedAt: CoreTestConstants.pluginSampleTsMs,
            payload: .sandbox(sandbox)
        )
    }
}

// 覆盖 PresetWorkflowModels、LocalPresetLibraryStore 与 PresetModels 编解码及文件边界错误路径。
import Foundation
import SmartDesktopCore
import Testing

/// 定义方案工作流与本地方案库覆盖测试使用的集中常量。
private enum CoveragePresetLibraryConstants {
    static let tempDirPrefix: String = "sd-cov-preset-lib-" // 临时本地方案库目录前缀
    static let sampleTsMs: Int64 = 1_700_000_000_000 // 测试基准毫秒时间戳
    static let samplePresetId: String = "focus-desk" // 合法方案标识样本
    static let secondPresetId: String = "alpha-desk" // 用于排序校验的第二方案标识
    static let invalidPresetId: String = "../escape-id" // 非法路径穿越方案标识
    static let sampleWidgetKey: String = "card_main" // 合法方案内小组件键
    static let samplePluginId: String = "demo-plugin" // 示例插件标识
    static let overLimitBytes: Int = 33 * 1024 * 1024 // 超出 32 MB 归档体积上限的字节数
}

/// 覆盖方案工作流模型、本地方案库读写删改与 PresetModels 互斥解码边界的测试套件。
struct CoveragePresetWorkflowAndLibraryTests {
    /// 验证 PresetWorkflowModels 全部模型初始化、计算属性、推荐导入模式与可选过滤逻辑。
    @Test
    @MainActor
    func presetWorkflowModelsCoverAllInitializersAndComputedProperties() throws {
        #expect(PresetImportMode.replaceArchiveExisting.id == "replace_archive_existing")
        #expect(PresetImportMode.mergeKeepExisting.id == "merge_keep_existing")
        #expect(PresetPluginConflictPolicy.keepLocal.id == "keep_local")
        #expect(PresetPluginConflictPolicy.overwriteWithSnapshot.id == "overwrite_with_snapshot")

        let exportReq = PresetExportRequest(
            name: "Dev Setup",
            description: "Desk",
            author: "QA",
            tags: ["dev"],
            selectedWidgetIds: ["w1"],
            includeArchivedWidgets: true,
            includeWidgetState: true,
            includeDefaultAppearance: false,
            includeWallpaper: true,
            presetIdOverride: CoveragePresetLibraryConstants.samplePresetId
        )
        #expect(exportReq.includeWallpaper == true)

        let importReq = PresetImportRequest(
            selectedWidgetKeys: [CoveragePresetLibraryConstants.sampleWidgetKey],
            importMode: .mergeKeepExisting,
            applyDefaultAppearance: false,
            applyWallpaper: true,
            saveToLocalLibrary: true,
            pluginConflictPolicies: [CoveragePresetLibraryConstants.samplePluginId: .keepLocal]
        )
        #expect(importReq.saveToLocalLibrary == true)

        let snapshot = try DesktopStateService(database: SQLiteDatabase.inMemory()).currentSnapshot()
        let firstWidget = try #require(snapshot.widgets.first)
        let undoSnap = PresetUndoSnapshot(
            capturedAtMs: CoveragePresetLibraryConstants.sampleTsMs,
            presetName: "Dev Setup",
            activeWidgets: snapshot.widgets,
            archivedWidgets: snapshot.archivedWidgets,
            defaultWidgetAppearance: nil,
            previousWallpaperPath: "/tmp/bg.png",
            didReplaceWallpaper: true,
            overwrittenPluginSnapshots: ["p1": "s1"]
        )
        #expect(undoSnap.didReplaceWallpaper == true)

        let widgetEntry = makeSandboxWidgetEntry(key: CoveragePresetLibraryConstants.sampleWidgetKey)
        let cardFromEntry = PresetPreviewCardItem(entry: widgetEntry)
        let cardFromWidget = PresetPreviewCardItem(widget: firstWidget)
        let cardDirect = PresetPreviewCardItem(id: "c1", title: "T", renderMode: .schema, grid: firstWidget.grid, locked: false, pluginId: nil, appearance: nil)
        #expect(cardFromEntry.id == CoveragePresetLibraryConstants.sampleWidgetKey)
        #expect(cardFromWidget.id == firstWidget.id)
        #expect(cardDirect.id == "c1")

        #expect(PresetWidgetAuditStatus.passed.isPassed == true)
        #expect(PresetWidgetAuditStatus.blocked(reasons: ["bad"]).isPassed == false)
        #expect(PresetPluginAuditStatus.passed.isPassed == true)
        #expect(PresetPluginAuditStatus.blocked(reasons: ["bad"]).isPassed == false)

        let inspectedPass = PresetInspectedWidget(entry: widgetEntry, auditStatus: .passed, auditedSandboxMetadata: nil, hasPrivateState: false, boundPluginBlocked: false)
        let inspectedPluginBlocked = PresetInspectedWidget(entry: widgetEntry, auditStatus: .passed, auditedSandboxMetadata: nil, hasPrivateState: true, boundPluginBlocked: true)
        let inspectedAuditBlocked = PresetInspectedWidget(entry: widgetEntry, auditStatus: .blocked(reasons: ["xss"]), auditedSandboxMetadata: nil, hasPrivateState: false, boundPluginBlocked: false)
        #expect(inspectedPass.id == CoveragePresetLibraryConstants.sampleWidgetKey && inspectedPass.isSelectable == true)
        #expect(inspectedPluginBlocked.isSelectable == false && inspectedAuditBlocked.isSelectable == false)

        let pluginEntry = makeDummyPluginEntry()
        let pPass = PresetInspectedPlugin(entry: pluginEntry, auditStatus: .passed, localState: .newPlugin)
        let pBlocked = PresetInspectedPlugin(entry: pluginEntry, auditStatus: .blocked(reasons: ["unsafe"]), localState: .conflictDifferentSource(localHash: "abc"))
        #expect(pPass.id == pluginEntry.id && pPass.isSelectable == true && pBlocked.isSelectable == false)

        let subsetBundle = makeMinimalBundle(presetId: CoveragePresetLibraryConstants.samplePresetId, name: "Sub", scope: .widgetSubset, updatedAt: CoveragePresetLibraryConstants.sampleTsMs)
        let fullBundle = makeMinimalBundle(presetId: CoveragePresetLibraryConstants.secondPresetId, name: "Full", scope: .desktopPreset, updatedAt: CoveragePresetLibraryConstants.sampleTsMs)
        let subsetInspection = PresetImportInspection(
            sourceURL: nil,
            archiveData: Data(),
            bundle: subsetBundle,
            widgets: [inspectedPass, inspectedPluginBlocked, inspectedAuditBlocked],
            plugins: [pPass, pBlocked],
            toolchainAvailable: true,
            currentLockedWidgetCount: 1,
            currentActiveWidgetCount: 4,
            wallpaperImageData: nil
        )
        let fullInspection = PresetImportInspection(
            sourceURL: nil,
            archiveData: Data(),
            bundle: fullBundle,
            widgets: [inspectedPass],
            plugins: [],
            toolchainAvailable: false,
            currentLockedWidgetCount: 0,
            currentActiveWidgetCount: 1,
            wallpaperImageData: nil
        )
        #expect(subsetInspection.selectableWidgetCount == 1)
        #expect(subsetInspection.recommendedImportMode == .mergeKeepExisting)
        #expect(fullInspection.recommendedImportMode == .replaceArchiveExisting)

        let applyRes = PresetImportApplyResult(
            importedWidgetCount: 1,
            archivedPreviousCount: 2,
            overflowArchivedCount: 0,
            importedAssetCount: 0,
            installedPluginIds: [],
            reusedPluginIds: [],
            pendingToolchainPluginIds: [],
            appliedWallpaper: false,
            savedLibraryPresetId: CoveragePresetLibraryConstants.samplePresetId,
            snapshot: snapshot
        )
        #expect(applyRes.importedWidgetCount == 1)
    }

    /// 验证 LocalPresetLibraryStore 列表、保存、重命名、删除、唯一 ID 生成与损坏/越界/超限错误处理。
    @Test
    func localPresetLibraryStoreHandlesLifecycleCorruptArchivesAndBoundaryErrors() throws {
        #expect(LocalPresetLibraryStore.defaultDirectoryURL().lastPathComponent == CoreConstants.presetsDirectoryName)

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoveragePresetLibraryConstants.tempDirPrefix + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalPresetLibraryStore(directoryURL: root)

        #expect(store.listPresets().isEmpty)
        #expect { try store.presetFileURL(for: CoveragePresetLibraryConstants.invalidPresetId) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
        #expect { try store.saveArchive(data: Data(count: CoveragePresetLibraryConstants.overLimitBytes), presetId: CoveragePresetLibraryConstants.samplePresetId) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
        #expect { try store.deletePreset(presetId: CoveragePresetLibraryConstants.samplePresetId) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }
        #expect { try store.renamePreset(presetId: CoveragePresetLibraryConstants.samplePresetId, newName: "   ", nowMs: 100) } throws: { ($0 as? SmartDesktopError)?.code == .invalidParams }
        #expect { try store.renamePreset(presetId: CoveragePresetLibraryConstants.samplePresetId, newName: "Valid Name", nowMs: 100) } throws: { ($0 as? SmartDesktopError)?.code == .presetInvalidArchive }

        let archiveA = try makeValidArchiveData(presetId: CoveragePresetLibraryConstants.samplePresetId, name: "Desk A", updatedAt: CoveragePresetLibraryConstants.sampleTsMs)
        let archiveB = try makeValidArchiveData(presetId: CoveragePresetLibraryConstants.secondPresetId, name: "Desk B", updatedAt: CoveragePresetLibraryConstants.sampleTsMs)
        _ = try store.saveArchive(data: archiveA, presetId: CoveragePresetLibraryConstants.samplePresetId)
        _ = try store.saveArchive(data: archiveB, presetId: CoveragePresetLibraryConstants.secondPresetId)

        let corruptURL = root.appendingPathComponent("corrupt-item.sdpreset")
        try Data("not-a-zip".utf8).write(to: corruptURL)
        let emptyURL = root.appendingPathComponent("empty-item.sdpreset")
        try Data().write(to: emptyURL)
        let badNameURL = root.appendingPathComponent("BAD NAME!.sdpreset")
        try archiveA.write(to: badNameURL)

        let listed = store.listPresets()
        #expect(listed.map(\.id) == [CoveragePresetLibraryConstants.secondPresetId, CoveragePresetLibraryConstants.samplePresetId])

        let renamed = try store.renamePreset(
            presetId: CoveragePresetLibraryConstants.samplePresetId,
            newName: "Desk A Renamed",
            nowMs: CoveragePresetLibraryConstants.sampleTsMs + 500
        )
        #expect(renamed.name == "Desk A Renamed")
        #expect(store.listPresets().first?.id == CoveragePresetLibraryConstants.samplePresetId)

        let uniqueSame = store.makeUniquePresetId(suggestedBase: "Focus Desk!!!")
        #expect(uniqueSame == "\(CoveragePresetLibraryConstants.samplePresetId)-2")
        let fallbackStem = LocalPresetLibraryStore.sanitizePresetIdStem("中文🔥---")
        #expect(fallbackStem.hasPrefix(CoreConstants.presetDefaultIdPrefix))

        try store.deletePreset(presetId: CoveragePresetLibraryConstants.secondPresetId)
        #expect(store.listPresets().count == 1)
    }

    /// 验证 PresetModels 中 schema 与 sandbox 互斥访问器以及未知额外键拒绝守卫。
    @Test
    func presetModelsEnforcePayloadExclusivityAndRejectUnknownKeys() throws {
        let sandboxEntry = makeSandboxWidgetEntry(key: CoveragePresetLibraryConstants.sampleWidgetKey)
        #expect(sandboxEntry.id == CoveragePresetLibraryConstants.sampleWidgetKey)
        #expect(sandboxEntry.spec == nil && sandboxEntry.sandboxHtml != nil)

        let schemaEntry = PresetWidgetEntry(
            presetWidgetKey: "schema_card",
            title: "Schema",
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: GridRect(x: 0, y: 0, w: 4, h: 3),
            priorityScore: 0.5,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            payload: .schema(.blocks(.header(HeaderBlock(title: "Hi"))))
        )
        #expect(schemaEntry.spec != nil && schemaEntry.sandboxHtml == nil)
        let encodedSchema = try JSONEncoder().encode(schemaEntry)
        let decodedSchema = try JSONDecoder().decode(PresetWidgetEntry.self, from: encodedSchema)
        #expect(decodedSchema == schemaEntry)

        let extraMetaJSON = Data(#"{"presetId":"p1","name":"n","createdAt":1,"updatedAt":1,"sourceAppVersion":"1.0","includesWidgetState":false,"includesWallpaper":false,"unknownKey":1}"#.utf8)
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(PresetMetadata.self, from: extraMetaJSON) }

        let extraLayoutJSON = Data(#"{"grid":{"columns":12,"rows":8,"cellGapPx":12,"safePaddingPx":20,"maxCoverageRatio":0.6},"extra":true}"#.utf8)
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(PresetLayout.self, from: extraLayoutJSON) }

        let bothPayloadsSchema = Data(#"{"presetWidgetKey":"k1","title":"T","renderMode":"schema","source":"auto","status":"active","locked":false,"sizeHint":"S","grid":{"x":0,"y":0,"w":4,"h":3},"priorityScore":0.5,"userPrompt":null,"capabilities":{"subscriptions":[],"actions":[],"storage":false},"state":{},"spec":{"template":"blocks","root":{"type":"header","title":"H"}},"sandboxHtml":"<div>x</div>"}"#.utf8)
        let bothPayloadsSandbox = Data(#"{"presetWidgetKey":"k1","title":"T","renderMode":"sandbox","source":"auto","status":"active","locked":false,"sizeHint":"S","grid":{"x":0,"y":0,"w":4,"h":3},"priorityScore":0.5,"userPrompt":null,"capabilities":{"subscriptions":[],"actions":[],"storage":false},"state":{},"spec":{"template":"blocks","root":{"type":"header","title":"H"}},"sandboxHtml":"<div>x</div>"}"#.utf8)
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(PresetWidgetEntry.self, from: bothPayloadsSchema) }
        #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(PresetWidgetEntry.self, from: bothPayloadsSandbox) }
    }

    /// 构造合法沙箱模式方案组件条目样本。
    private func makeSandboxWidgetEntry(key: String) -> PresetWidgetEntry {
        PresetWidgetEntry(
            presetWidgetKey: key,
            title: "Sandbox Card",
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 0, y: 0, w: 4, h: 3),
            priorityScore: 0.7,
            userPrompt: "card",
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            payload: .sandbox("<div>hello</div>")
        )
    }

    /// 构造最小合法方案包模型。
    private func makeMinimalBundle(presetId: String, name: String, scope: PresetScope, updatedAt: Int64) -> PresetBundle {
        PresetBundle(
            schemaVersion: CoreConstants.presetSchemaVersionCurrent,
            scope: scope,
            metadata: PresetMetadata(
                presetId: presetId,
                name: name,
                description: "desc",
                author: "qa",
                tags: ["tag1"],
                createdAt: updatedAt,
                updatedAt: updatedAt,
                sourceAppVersion: "1.0.0",
                includesWidgetState: false,
                includesWallpaper: false
            ),
            layout: PresetLayout(grid: .defaultConfig),
            widgets: [makeSandboxWidgetEntry(key: CoveragePresetLibraryConstants.sampleWidgetKey)],
            plugins: [],
            assets: [],
            wallpaper: nil
        )
    }

    /// 将最小合法方案包打包为 .sdpreset ZIP 归档字节数据。
    private func makeValidArchiveData(presetId: String, name: String, updatedAt: Int64) throws -> Data {
        let bundle = makeMinimalBundle(presetId: presetId, name: name, scope: .desktopPreset, updatedAt: updatedAt)
        let manifest = try JSONEncoder().encode(bundle)
        return try PresetZipArchive.write(entries: [PresetZipEntry(path: CoreConstants.presetManifestEntryPath, data: manifest)])
    }

    /// 构造用于审查模型测试的最小插件条目样本。
    private func makeDummyPluginEntry() -> PresetPluginEntry {
        PresetPluginEntry(
            id: CoveragePresetLibraryConstants.samplePluginId,
            name: "Demo",
            description: "Demo plugin",
            version: "1.0.0",
            buildKind: .rustcSingle,
            topics: ["plugin.demo-plugin.tick"],
            permissions: PluginPermissions(),
            intervalMs: 1000,
            sourceSha256: String(repeating: "a", count: 64),
            archiveDir: "plugins/demo-plugin",
            sourceFiles: ["src/main.rs"]
        )
    }
}

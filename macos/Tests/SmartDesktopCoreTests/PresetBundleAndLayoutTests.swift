// 验证 PresetBundle 夹具编解码、PresetBundleValidator、PresetLayoutAdapter、本地方案库与状态回滚。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖方案包契约编解码、校验器正负例、跨网格排布、本地方案库 CRUD 与状态事务回滚的测试套件。
@Suite
struct PresetBundleAndLayoutTests {
    /// 验证共享 preset-bundle.fixture.json 完整解码为 PresetBundle 并可无损编码回环。
    @Test
    func decodesAndRoundTripsSharedPresetBundleFixture() throws {
        let fixtureURL = PresetCoreTestSupport.repoRootURL()
            .appendingPathComponent(CoreTestConstants.presetFixtureRelativePath)
        let rawData = try Data(contentsOf: fixtureURL)
        let decoded = try JSONDecoder().decode(PresetBundle.self, from: rawData)
        #expect(decoded.schemaVersion == CoreConstants.presetSchemaVersionCurrent)
        #expect(decoded.scope == .desktopPreset)
        #expect(decoded.widgets.count == 3)
        #expect(decoded.plugins.count == 1)
        #expect(decoded.assets.count == 1)
        #expect(decoded.wallpaper != nil)

        let reEncoded = try JSONEncoder().encode(decoded)
        let roundTripped = try JSONDecoder().decode(PresetBundle.self, from: reEncoded)
        #expect(roundTripped == decoded)
    }

    /// 验证 PresetBundleValidator 接受完整一致归档并拒绝互斥、未知键、非法动作协议、哈希错配与额外夹带文件。
    @Test
    func validatesPresetBundlePositiveAndNegativeSecurityCases() throws {
        let (bundle, entries) = try PresetCoreTestSupport.makeValidPresetArchiveEntries(
            presetId: CoreTestConstants.presetSampleId,
            name: CoreTestConstants.presetSampleName,
            updatedAt: CoreTestConstants.presetOlderTimestampMs
        )
        let validated = try PresetBundleValidator.validate(entries: entries)
        #expect(validated.bundle == bundle)

        var badHashEntries = entries
        badHashEntries[CoreTestConstants.presetSampleAssetArchivePath]?.append(0x99)
        PresetCoreTestSupport.expectInvalidArchive {
            _ = try PresetBundleValidator.validate(entries: badHashEntries)
        }

        var smuggledEntries = entries
        smuggledEntries[CoreTestConstants.presetSampleExtraAssetPath] = PresetCoreTestSupport.makePNGBytes(
            totalLength: CoreTestConstants.presetZipValidAssetPaddingBytes
        )
        PresetCoreTestSupport.expectInvalidArchive {
            _ = try PresetBundleValidator.validate(entries: smuggledEntries)
        }

        for badURL in [CoreTestConstants.presetBadJavascriptURL, CoreTestConstants.presetBadFileURL] {
            let block = BlockNode.buttonRow(
                ButtonRowBlock(buttons: [BlockButton(label: "Link", action: .openInChrome(url: badURL))])
            )
            let badBundle = PresetCoreTestSupport.makeSingleBlockBundle(root: block)
            let encoded = try JSONEncoder().encode(badBundle)
            PresetCoreTestSupport.expectInvalidArchive {
                try PresetBundleValidator.validate(
                    bundle: badBundle,
                    entries: [CoreConstants.presetManifestEntryPath: encoded]
                )
            }
        }

        try assertDecodingRejectsMutualExclusionAndUnknownKeys()
    }

    /// 验证 PresetLayoutAdapter 替换模式归档不删、跨网格缩放不越界、合并模式守护锁点并归档溢出卡。
    @Test
    func adaptsReplacementCrossGridAndMergeWithLockedAnchors() {
        let sourceGrid = GridConfig.defaultConfig
        let targetSmallGrid = GridConfig(
            columns: CoreTestConstants.presetTargetSmallGridCols,
            rows: CoreTestConstants.presetTargetSmallGridRows,
            cellGapPx: sourceGrid.cellGapPx,
            safePaddingPx: sourceGrid.safePaddingPx,
            maxCoverageRatio: sourceGrid.maxCoverageRatio
        )

        let existingLocked = PresetCoreTestSupport.makeWidgetInstance(
            id: "w-existing-locked",
            grid: GridRect(x: 0, y: 0, w: 4, h: 3),
            locked: true,
            priority: 0.9
        )
        let existingUnlocked = PresetCoreTestSupport.makeWidgetInstance(
            id: "w-existing-free",
            grid: GridRect(x: 8, y: 0, w: 4, h: 2),
            locked: false,
            priority: 0.7
        )
        let importedA = PresetCoreTestSupport.makeWidgetInstance(
            id: "w-imp-a",
            grid: GridRect(x: 0, y: 0, w: 4, h: 3),
            locked: true,
            priority: 0.95
        )
        let importedB = PresetCoreTestSupport.makeWidgetInstance(
            id: "w-imp-b",
            grid: GridRect(x: 8, y: 5, w: 4, h: 3),
            locked: false,
            priority: 0.85
        )

        let replacePlan = PresetLayoutAdapter.buildReplacementPlan(
            importedWidgets: [importedA, importedB],
            existingActive: [existingLocked, existingUnlocked],
            existingArchived: [],
            sourceGrid: sourceGrid,
            targetGrid: sourceGrid,
            timestampMs: CoreTestConstants.presetNewerTimestampMs
        )
        #expect(replacePlan.activeWidgets.count == 2)
        #expect(replacePlan.archivedPreviousCount == 2)
        #expect(replacePlan.archivedWidgets.count == 2)
        #expect(replacePlan.archivedWidgets.allSatisfy { $0.status == .archived && !$0.locked })
        #expect(Set(replacePlan.archivedWidgets.map(\.id)) == Set(["w-existing-locked", "w-existing-free"]))

        let scaledRect = PresetLayoutAdapter.adaptRect(
            GridRect(x: 8, y: 5, w: 4, h: 3),
            from: sourceGrid,
            to: targetSmallGrid
        )
        #expect(scaledRect.x >= 0 && scaledRect.y >= 0)
        #expect(scaledRect.w >= 1 && scaledRect.h >= 1)
        #expect(scaledRect.x + scaledRect.w <= targetSmallGrid.columns)
        #expect(scaledRect.y + scaledRect.h <= targetSmallGrid.rows)

        assertMergePlanPreservesLocksAndArchivesOverflow()
    }

    /// 验证 LocalPresetLibraryStore 保存、按 updatedAt 降序列表、重命名、删除及 presetId 穿越拒绝。
    @Test
    func managesLocalPresetLibraryCRUDAndRejectsTraversalIds() throws {
        let tempDir = try PresetCoreTestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = LocalPresetLibraryStore(directoryURL: tempDir)

        let (_, olderEntries) = try PresetCoreTestSupport.makeValidPresetArchiveEntries(
            presetId: CoreTestConstants.presetSampleId,
            name: CoreTestConstants.presetSampleName,
            updatedAt: CoreTestConstants.presetOlderTimestampMs
        )
        let olderZip = try PresetZipArchive.write(entries: olderEntries.map { PresetZipEntry(path: $0.key, data: $0.value) })
        try store.saveArchive(data: olderZip, presetId: CoreTestConstants.presetSampleId)

        let (_, newerEntries) = try PresetCoreTestSupport.makeValidPresetArchiveEntries(
            presetId: CoreTestConstants.presetSecondId,
            name: CoreTestConstants.presetSecondName,
            updatedAt: CoreTestConstants.presetNewerTimestampMs
        )
        let newerZip = try PresetZipArchive.write(entries: newerEntries.map { PresetZipEntry(path: $0.key, data: $0.value) })
        try store.saveArchive(data: newerZip, presetId: CoreTestConstants.presetSecondId)

        let listed = store.listPresets()
        #expect(listed.map(\.presetId) == [CoreTestConstants.presetSecondId, CoreTestConstants.presetSampleId])

        let renamed = try store.renamePreset(
            presetId: CoreTestConstants.presetSampleId,
            newName: CoreTestConstants.presetRenamedName,
            nowMs: CoreTestConstants.presetRenamedTimestampMs
        )
        #expect(renamed.name == CoreTestConstants.presetRenamedName)
        #expect(renamed.updatedAt == CoreTestConstants.presetRenamedTimestampMs)
        #expect(store.listPresets().first?.presetId == CoreTestConstants.presetSampleId)

        try store.deletePreset(presetId: CoreTestConstants.presetSecondId)
        #expect(store.listPresets().map(\.presetId) == [CoreTestConstants.presetSampleId])

        for badId in CoreTestConstants.presetInvalidIdTraversals {
            PresetCoreTestSupport.expectInvalidArchive {
                _ = try store.presetFileURL(for: badId)
            }
            PresetCoreTestSupport.expectInvalidArchive {
                try store.deletePreset(presetId: badId)
            }
        }
    }

    /// 验证 DesktopStateService+Presets 事务化应用导入持久化到磁盘并可通过撤销快照完整还原。
    @Test
    @MainActor
    func appliesPresetImportTransactionallyAndRestoresUndoSnapshot() throws {
        let tempDir = try PresetCoreTestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let dbURL = tempDir.appendingPathComponent(CoreTestConstants.presetSQLiteFileName)

        let service = try DesktopStateService(database: SQLiteDatabase(path: dbURL.path))
        let initialSnapshot = service.currentSnapshot()
        let initialAppearance = WidgetAppearance(preset: .tintedFrost, inkMode: .auto)
        var initialPrefs = service.currentPreferences()
        initialPrefs.defaultWidgetAppearance = initialAppearance
        _ = try service.updatePreferences(initialPrefs)

        let undoSnapshot = PresetUndoSnapshot(
            capturedAtMs: CoreTestConstants.presetOlderTimestampMs,
            presetName: CoreTestConstants.presetSampleName,
            activeWidgets: initialSnapshot.widgets,
            archivedWidgets: initialSnapshot.archivedWidgets,
            defaultWidgetAppearance: initialAppearance,
            previousWallpaperPath: nil,
            didReplaceWallpaper: false
        )

        let importedActive = [
            PresetCoreTestSupport.makeWidgetInstance(
                id: "w-preset-imported-1",
                grid: GridRect(x: 0, y: 0, w: 4, h: 3),
                locked: false,
                priority: 0.9
            ),
        ]
        let importedArchived = initialSnapshot.widgets.map { widget -> WidgetInstance in
            var copy = widget
            copy.status = .archived
            copy.locked = false
            return copy
        }
        let nextAppearance = WidgetAppearance(preset: .editorialMono, inkMode: .forceDark)
        let applied = try service.applyPresetImport(
            activeWidgets: importedActive,
            archivedWidgets: importedArchived,
            updateDefaultWidgetAppearance: true,
            defaultWidgetAppearance: nextAppearance
        )
        #expect(applied.widgets.map(\.id) == ["w-preset-imported-1"])
        #expect(applied.archivedWidgets.count == initialSnapshot.widgets.count)
        #expect(service.currentPreferences().defaultWidgetAppearance == nextAppearance)

        let reloadedService = try DesktopStateService(database: SQLiteDatabase(path: dbURL.path))
        #expect(reloadedService.currentSnapshot().widgets.map(\.id) == ["w-preset-imported-1"])
        #expect(reloadedService.currentPreferences().defaultWidgetAppearance == nextAppearance)

        let restored = try reloadedService.restorePresetUndoSnapshot(undoSnapshot)
        #expect(Set(restored.widgets.map(\.id)) == Set(initialSnapshot.widgets.map(\.id)))
        #expect(restored.archivedWidgets.count == initialSnapshot.archivedWidgets.count)
        #expect(reloadedService.currentPreferences().defaultWidgetAppearance == initialAppearance)
    }

    /// 验证含 XL 超大组件（6×4 与 8×6）的 .sdpreset 经归档、校验与布局适配后无损保留 XL 档位与尺寸。
    @Test
    func roundTripsExtraLargeWidgetsThroughZipValidatorAndLayoutAdapter() throws {
        let xlRects: [GridRect] = [
            GridRect(x: 0, y: 0, w: CoreTestConstants.xlExpectedWidth, h: CoreTestConstants.xlExpectedHeight),
            GridRect(x: 0, y: 0, w: CoreTestConstants.largeCustomW, h: CoreTestConstants.largeCustomH),
        ]
        for rect in xlRects {
            try assertExtraLargePresetRoundTrip(rect: rect)
        }
    }

    /// 执行单个超大尺寸组件在 PresetZipArchive、PresetBundleValidator 与 PresetLayoutAdapter 间的回环断言。
    private func assertExtraLargePresetRoundTrip(rect: GridRect) throws {
        let bundle = PresetCoreTestSupport.makeExtraLargePresetBundle(rect: rect)
        let manifestData = try JSONEncoder().encode(bundle)
        let rawRoot = try #require(try JSONSerialization.jsonObject(with: manifestData) as? [String: Any])
        let rawWidgets = try #require(rawRoot[CoreTestConstants.presetWidgetsJSONKey] as? [[String: Any]])
        #expect(rawWidgets.first?[CoreTestConstants.presetSizeHintJSONKey] as? String == CoreTestConstants.xlRawValue)

        let archiveData = try PresetZipArchive.write(entries: [
            PresetZipEntry(path: CoreConstants.presetManifestEntryPath, data: manifestData),
        ])
        let extracted = try PresetZipArchive.read(data: archiveData)
        let validated = try PresetBundleValidator.validate(entries: extracted)
        let entry = try #require(validated.bundle.widgets.first)
        #expect(entry.sizeHint == .extraLarge)
        #expect(entry.grid == rect)
        try assertExtraLargeReplacementAndMerge(entry: entry, expectedRect: rect)
        assertExtraLargeWideGridScaling(rect: rect)
    }

    /// 验证经校验的 XL 组件在替换与合并排布中无损保留 .extraLarge 与尺寸并守护锁定锚点。
    private func assertExtraLargeReplacementAndMerge(entry: PresetWidgetEntry, expectedRect: GridRect) throws {
        let imported = PresetCoreTestSupport.makeWidgetInstance(
            id: CoreTestConstants.presetXLWidgetId,
            grid: entry.grid,
            locked: entry.locked,
            priority: entry.priorityScore,
            sizeHint: entry.sizeHint,
            source: entry.source
        )
        let cornerAnchor = PresetCoreTestSupport.makeWidgetInstance(
            id: CoreTestConstants.presetXLAnchorId,
            grid: GridRect(
                x: CoreTestConstants.presetXLAnchorCol,
                y: CoreTestConstants.presetXLAnchorRow,
                w: CoreTestConstants.areaBoundarySmallMaxW,
                h: CoreTestConstants.areaBoundarySmallMaxH
            ),
            locked: true,
            priority: CoreTestConstants.largeWidgetPriority
        )
        let grid = GridConfig.defaultConfig
        let replacePlan = PresetLayoutAdapter.buildReplacementPlan(
            importedWidgets: [imported],
            existingActive: [cornerAnchor],
            existingArchived: [],
            sourceGrid: grid,
            targetGrid: grid,
            timestampMs: CoreTestConstants.presetNewerTimestampMs
        )
        let placedReplace = try #require(replacePlan.activeWidgets.first { $0.id == imported.id })
        #expect(replacePlan.overflowArchivedCount == 0 && placedReplace.sizeHint == .extraLarge && placedReplace.grid == expectedRect)

        let mergePlan = PresetLayoutAdapter.buildMergePlan(
            importedWidgets: [imported],
            existingActive: [cornerAnchor],
            existingArchived: [],
            sourceGrid: grid,
            targetGrid: grid,
            timestampMs: CoreTestConstants.presetNewerTimestampMs
        )
        let placedMerge = try #require(mergePlan.activeWidgets.first { $0.id == imported.id })
        let preservedAnchor = try #require(mergePlan.activeWidgets.first { $0.id == cornerAnchor.id })
        #expect(mergePlan.overflowArchivedCount == 0 && placedMerge.sizeHint == .extraLarge && placedMerge.grid == expectedRect)
        #expect(preservedAnchor.grid == cornerAnchor.grid && preservedAnchor.locked)
    }

    /// 验证 XL 超大矩形跨网格等比放大后保持不缩水并仍推断为 .extraLarge 档位。
    private func assertExtraLargeWideGridScaling(rect: GridRect) {
        let baseGrid = GridConfig.defaultConfig
        let wideGrid = GridConfig(
            columns: CoreTestConstants.presetXLWideTargetCols,
            rows: CoreTestConstants.presetXLWideTargetRows,
            cellGapPx: baseGrid.cellGapPx,
            safePaddingPx: baseGrid.safePaddingPx,
            maxCoverageRatio: baseGrid.maxCoverageRatio
        )
        let scaled = PresetLayoutAdapter.adaptRect(rect, from: baseGrid, to: wideGrid)
        #expect(scaled.w >= rect.w && scaled.h >= rect.h)
        #expect(LayoutSolver.inferredSizeHint(for: scaled) == .extraLarge)
    }

    /// 验证合并导入模式完全保留既有活跃组件与锁定锚点，并将放不下的溢出卡片归档至历史抽屉。
    private func assertMergePlanPreservesLocksAndArchivesOverflow() {
        let tinyGrid = GridConfig(columns: 4, rows: 4, cellGapPx: 14, safePaddingPx: 24, maxCoverageRatio: 1.0)
        let anchorTop = PresetCoreTestSupport.makeWidgetInstance(
            id: "w-anchor-top",
            grid: GridRect(x: 0, y: 0, w: 4, h: 2),
            locked: true,
            priority: 0.9
        )
        let anchorBottom = PresetCoreTestSupport.makeWidgetInstance(
            id: "w-anchor-bot",
            grid: GridRect(x: 0, y: 2, w: 2, h: 2),
            locked: false,
            priority: 0.8
        )
        let fitsCard = PresetCoreTestSupport.makeWidgetInstance(
            id: "w-merge-fit",
            grid: GridRect(x: 0, y: 0, w: 2, h: 2),
            locked: false,
            priority: 0.95
        )
        let overflowCard = PresetCoreTestSupport.makeWidgetInstance(
            id: "w-merge-overflow",
            grid: GridRect(x: 0, y: 0, w: 2, h: 2),
            locked: false,
            priority: 0.5
        )

        let mergePlan = PresetLayoutAdapter.buildMergePlan(
            importedWidgets: [fitsCard, overflowCard],
            existingActive: [anchorTop, anchorBottom],
            existingArchived: [],
            sourceGrid: tinyGrid,
            targetGrid: tinyGrid,
            timestampMs: CoreTestConstants.presetNewerTimestampMs
        )
        #expect(mergePlan.archivedPreviousCount == 0)
        #expect(mergePlan.overflowArchivedCount == 1)
        let preservedTop = mergePlan.activeWidgets.first { $0.id == "w-anchor-top" }
        let preservedBottom = mergePlan.activeWidgets.first { $0.id == "w-anchor-bot" }
        #expect(preservedTop?.grid == anchorTop.grid && preservedTop?.locked == true)
        #expect(preservedBottom?.grid == anchorBottom.grid)
        #expect(mergePlan.activeWidgets.contains { $0.id == "w-merge-fit" && $0.grid == GridRect(x: 2, y: 2, w: 2, h: 2) })
        #expect(mergePlan.archivedWidgets.contains { $0.id == "w-merge-overflow" && $0.status == .archived })
    }

    /// 验证 PresetBundle 解码层拒绝 spec/sandboxHtml 互斥违约及沙箱或插件伪造未知字段。
    private func assertDecodingRejectsMutualExclusionAndUnknownKeys() throws {
        let fixtureURL = PresetCoreTestSupport.repoRootURL()
            .appendingPathComponent(CoreTestConstants.presetFixtureRelativePath)
        let rawObj = try JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL))
        guard let root = rawObj as? [String: Any],
              let widgets = root["widgets"] as? [[String: Any]],
              let plugins = root["plugins"] as? [[String: Any]] else {
            Issue.record("Failed parsing preset fixture dictionary")
            return
        }

        var bothPayloads = root
        var firstWidget = widgets[0]
        firstWidget["sandboxHtml"] = CoreTestConstants.presetSampleSandboxHTML
        bothPayloads["widgets"] = [firstWidget]
        assertPresetJSONRejected(bothPayloads)

        var forgedAudit = root
        var sandboxWidget = widgets[2]
        sandboxWidget["auditedAt"] = CoreTestConstants.presetOlderTimestampMs
        forgedAudit["widgets"] = [sandboxWidget]
        assertPresetJSONRejected(forgedAudit)

        var forgedPluginApproval = root
        var firstPlugin = plugins[0]
        firstPlugin["approvalState"] = "approved"
        forgedPluginApproval["plugins"] = [firstPlugin]
        assertPresetJSONRejected(forgedPluginApproval)

        var unknownTopKey = root
        unknownTopKey["forgedTopField"] = true
        assertPresetJSONRejected(unknownTopKey)
    }

    /// 序列化篡改后的方案包 JSON 对象并断言 PresetBundleValidator 拒绝。
    private func assertPresetJSONRejected(_ jsonObject: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: jsonObject) else {
            Issue.record("Failed serializing negative JSON object")
            return
        }
        PresetCoreTestSupport.expectInvalidArchive {
            _ = try PresetBundleValidator.validate(entries: [CoreConstants.presetManifestEntryPath: data])
        }
    }
}

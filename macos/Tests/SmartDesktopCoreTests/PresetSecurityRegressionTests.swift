// 验证 Cargo.toml 审计、ZIP 大小写去重与切片读取、网格越界、未知键拦截、清单一致性与导出结果编码回归。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖方案包核心安全加固与契约边界修复的回归测试套件。
@Suite
struct PresetSecurityRegressionTests {
    /// 验证 Cargo.toml 审计放行零依赖与离线 sd_plugin_sdk 镜像，并拒绝 build 脚本、宏、git、任意 path 与外部依赖。
    @Test
    func auditsCargoManifestAllowlistAndBlocksUnsafeDirectives() {
        let allowedManifests = [
            CoreTestConstants.presetCargoZeroDepToml,
            CoreTestConstants.presetCargoSDKInlineToml,
            CoreTestConstants.presetCargoSDKDottedToml,
            CoreTestConstants.presetCargoSDKTableToml,
        ]
        for manifest in allowedManifests {
            #expect(PresetBundleValidator.auditCargoManifest(manifest).isEmpty)
        }

        for forbidden in CoreTestConstants.presetCargoForbiddenManifests {
            #expect(!PresetBundleValidator.auditCargoManifest(forbidden).isEmpty)
        }
    }

    /// 验证 .cargo 归档在缺少 .rs 源码或 Cargo.toml 违规时被拦截，且 .rustcSingle 拒绝任何额外源码文件。
    @Test
    func rejectsCargoWithoutRustSourcesAndRustcSingleWithExtraFiles() throws {
        let validCargoEntries = try makeCargoArchiveEntries(
            cargoToml: CoreTestConstants.presetCargoSDKInlineToml,
            includeMainRust: true
        )
        _ = try PresetBundleValidator.validate(entries: validCargoEntries)

        let badTomlEntries = try makeCargoArchiveEntries(
            cargoToml: CoreTestConstants.presetCargoForbiddenManifests[0],
            includeMainRust: true
        )
        PresetCoreTestSupport.expectInvalidArchive {
            _ = try PresetBundleValidator.validate(entries: badTomlEntries)
        }

        let noRustCargoEntries = try makeCargoArchiveEntries(
            cargoToml: CoreTestConstants.presetCargoZeroDepToml,
            includeMainRust: false
        )
        PresetCoreTestSupport.expectInvalidArchive {
            _ = try PresetBundleValidator.validate(entries: noRustCargoEntries)
        }
        PresetCoreTestSupport.expectInvalidArchive {
            _ = try PresetBundleValidator.computePluginSourceHash(
                buildKind: .cargo,
                sourceFilesByRelativePath: [
                    CoreConstants.presetPluginCargoTomlFileName: Data(CoreTestConstants.presetCargoZeroDepToml.utf8),
                ]
            )
        }

        let extraSingleFileEntries = try makeRustcSingleArchiveWithExtraFile()
        PresetCoreTestSupport.expectInvalidArchive {
            _ = try PresetBundleValidator.validate(entries: extraSingleFileEntries)
        }
    }

    /// 验证大小写冲突的 ZIP 条目在读写两端均因重复条目被拦截，且非零 startIndex 的 Data 子切片可正常解压。
    @Test
    func rejectsCaseInsensitiveDuplicateZipEntriesAndReadsNonZeroStartIndexSlice() throws {
        let rustBytes = Data(CoreTestConstants.presetCargoHelperRustSource.utf8)
        expectDuplicateArchiveError {
            _ = try PresetZipArchive.write(entries: [
                PresetZipEntry(path: CoreTestConstants.presetZipCaseLowerPath, data: rustBytes),
                PresetZipEntry(path: CoreTestConstants.presetZipCaseUpperPath, data: rustBytes),
            ])
        }

        let rawDuplicateZip = PresetCoreTestSupport.buildMinimalStoredZip(entries: [
            (CoreTestConstants.presetZipCaseLowerPath, rustBytes),
            (CoreTestConstants.presetZipCaseUpperPath, rustBytes),
        ])
        expectDuplicateArchiveError {
            _ = try PresetZipArchive.read(data: rawDuplicateZip)
        }

        let manifestBytes = Data(CoreTestConstants.presetSampleRustSource.utf8)
        let validZip = try PresetZipArchive.write(entries: [
            PresetZipEntry(path: CoreConstants.presetManifestEntryPath, data: manifestBytes),
            PresetZipEntry(path: CoreTestConstants.presetSamplePluginMainPath, data: rustBytes),
        ])
        let prefixLen = CoreTestConstants.presetZipSlicePrefixLength
        var padded = Data(repeating: CoreTestConstants.presetZipPaddingBytePrefix, count: prefixLen)
        padded.append(validZip)
        padded.append(Data(repeating: CoreTestConstants.presetZipPaddingByteSuffix, count: CoreTestConstants.presetZipSliceSuffixLength))
        let slice = padded[prefixLen ..< (prefixLen + validZip.count)]
        #expect(slice.startIndex == prefixLen)

        let extracted = try PresetZipArchive.read(data: slice)
        #expect(extracted[CoreConstants.presetManifestEntryPath] == manifestBytes)
        #expect(extracted[CoreTestConstants.presetSamplePluginMainPath] == rustBytes)
        let single = try PresetZipArchive.readEntry(named: CoreConstants.presetManifestEntryPath, from: slice)
        #expect(single == manifestBytes)
    }

    /// 验证 GridConfig 列数、行数、间距、安全留白与覆盖率超出允许区间时均被 PresetBundleValidator 拦截。
    @Test
    func rejectsOutOfRangeGridConfigBounds() {
        let base = GridConfig.defaultConfig
        let badGrids: [GridConfig] = [
            GridConfig(columns: CoreTestConstants.presetGridLowColumns, rows: base.rows, cellGapPx: base.cellGapPx, safePaddingPx: base.safePaddingPx, maxCoverageRatio: base.maxCoverageRatio),
            GridConfig(columns: CoreTestConstants.presetGridHighColumns, rows: base.rows, cellGapPx: base.cellGapPx, safePaddingPx: base.safePaddingPx, maxCoverageRatio: base.maxCoverageRatio),
            GridConfig(columns: base.columns, rows: CoreTestConstants.presetGridLowRows, cellGapPx: base.cellGapPx, safePaddingPx: base.safePaddingPx, maxCoverageRatio: base.maxCoverageRatio),
            GridConfig(columns: base.columns, rows: CoreTestConstants.presetGridHighRows, cellGapPx: base.cellGapPx, safePaddingPx: base.safePaddingPx, maxCoverageRatio: base.maxCoverageRatio),
            GridConfig(columns: base.columns, rows: base.rows, cellGapPx: CoreTestConstants.presetGridLowCellGap, safePaddingPx: base.safePaddingPx, maxCoverageRatio: base.maxCoverageRatio),
            GridConfig(columns: base.columns, rows: base.rows, cellGapPx: CoreTestConstants.presetGridHighCellGap, safePaddingPx: base.safePaddingPx, maxCoverageRatio: base.maxCoverageRatio),
            GridConfig(columns: base.columns, rows: base.rows, cellGapPx: base.cellGapPx, safePaddingPx: CoreTestConstants.presetGridLowSafePadding, maxCoverageRatio: base.maxCoverageRatio),
            GridConfig(columns: base.columns, rows: base.rows, cellGapPx: base.cellGapPx, safePaddingPx: CoreTestConstants.presetGridHighSafePadding, maxCoverageRatio: base.maxCoverageRatio),
            GridConfig(columns: base.columns, rows: base.rows, cellGapPx: base.cellGapPx, safePaddingPx: base.safePaddingPx, maxCoverageRatio: CoreTestConstants.presetGridZeroCoverage),
            GridConfig(columns: base.columns, rows: base.rows, cellGapPx: base.cellGapPx, safePaddingPx: base.safePaddingPx, maxCoverageRatio: CoreTestConstants.presetGridOverCoverage),
            GridConfig(columns: base.columns, rows: base.rows, cellGapPx: base.cellGapPx, safePaddingPx: base.safePaddingPx, maxCoverageRatio: .nan),
        ]
        for grid in badGrids {
            let bundle = makeMinimalBundle(grid: grid)
            PresetCoreTestSupport.expectInvalidArchive {
                try PresetBundleValidator.validate(
                    bundle: bundle,
                    entries: [CoreConstants.presetManifestEntryPath: Data()]
                )
            }
        }
    }

    /// 验证 PresetMetadata、PresetLayout、PresetAssetEntry 与 PresetWallpaperEntry 均拒绝未声明的未知 JSON 键。
    @Test
    func rejectsUnknownKeysOnMetadataLayoutAssetAndWallpaperModels() throws {
        let (_, validEntries) = try PresetCoreTestSupport.makeValidPresetArchiveEntries(
            presetId: CoreTestConstants.presetSampleId,
            name: CoreTestConstants.presetSampleName,
            updatedAt: CoreTestConstants.presetOlderTimestampMs
        )
        let manifestData = try #require(validEntries[CoreConstants.presetManifestEntryPath])
        let baseRoot = try #require(try JSONSerialization.jsonObject(with: manifestData) as? [String: Any])

        try assertNestedUnknownKeyRejected(
            in: baseRoot,
            entries: validEntries,
            sectionKey: CoreTestConstants.presetSectionKeyMetadata
        )
        try assertNestedUnknownKeyRejected(
            in: baseRoot,
            entries: validEntries,
            sectionKey: CoreTestConstants.presetSectionKeyLayout
        )
        try assertNestedUnknownKeyRejected(
            in: baseRoot,
            entries: validEntries,
            sectionKey: CoreTestConstants.presetSectionKeyWallpaper
        )
        try assertFirstArrayItemUnknownKeyRejected(
            in: baseRoot,
            entries: validEntries,
            arrayKey: CoreTestConstants.presetSectionKeyAssets
        )
    }

    /// 验证 manifest.json 与 PresetPluginEntry 的 permissions、intervalMs 或 version 任一项不一致时均被拦截。
    @Test
    func rejectsMismatchedPluginManifestSecurityMetadata() throws {
        let (_, baseEntries) = try PresetCoreTestSupport.makeValidPresetArchiveEntries(
            presetId: CoreTestConstants.presetSampleId,
            name: CoreTestConstants.presetSampleName,
            updatedAt: CoreTestConstants.presetOlderTimestampMs
        )
        let rawManifest = try #require(baseEntries[CoreTestConstants.presetSamplePluginManifestPath])
        let baseManifest = try JSONDecoder().decode(RustPluginManifest.self, from: rawManifest)

        let alteredManifests: [RustPluginManifest] = [
            makeAlteredManifest(
                base: baseManifest,
                permissions: PluginPermissions(readSystemMetrics: true, spawnSubprocess: true)
            ),
            makeAlteredManifest(
                base: baseManifest,
                intervalMs: CoreTestConstants.presetMismatchedManifestIntervalMs
            ),
            makeAlteredManifest(
                base: baseManifest,
                version: CoreTestConstants.presetMismatchedManifestVersion
            ),
        ]

        for altered in alteredManifests {
            var entries = baseEntries
            entries[CoreTestConstants.presetSamplePluginManifestPath] = try JSONEncoder().encode(altered)
            PresetCoreTestSupport.expectInvalidArchive {
                _ = try PresetBundleValidator.validate(entries: entries)
            }
        }
    }

    /// 验证 PresetExportWidgetsResult 准确编码 opened 为 false 与 true 而不写死常量。
    @Test
    func encodesPresetExportWidgetsResultOpenedBooleanAccurately() throws {
        let falseData = try JSONEncoder().encode(PresetExportWidgetsResult(opened: false))
        let falseObject = try JSONDecoder().decode(JSONObject.self, from: falseData)
        #expect(falseObject[CoreTestConstants.presetExportResultOpenedKey] == .bool(false))
        let decodedFalse = try JSONDecoder().decode(PresetExportWidgetsResult.self, from: falseData)
        #expect(!decodedFalse.opened)

        let trueData = try JSONEncoder().encode(PresetExportWidgetsResult(opened: true))
        let trueObject = try JSONDecoder().decode(JSONObject.self, from: trueData)
        #expect(trueObject[CoreTestConstants.presetExportResultOpenedKey] == .bool(true))
    }

    /// 复制基础插件清单并覆盖指定的 permissions、intervalMs 或 version 字段。
    private func makeAlteredManifest(
        base: RustPluginManifest,
        permissions: PluginPermissions? = nil,
        intervalMs: Int? = nil,
        version: String? = nil
    ) -> RustPluginManifest {
        RustPluginManifest(
            id: base.id,
            name: base.name,
            description: base.description,
            version: version ?? base.version,
            buildKind: base.buildKind,
            source: base.source,
            topics: base.topics,
            permissions: permissions ?? base.permissions,
            intervalMs: intervalMs ?? base.intervalMs
        )
    }

    /// 构造包含指定 Cargo.toml 与可选 src/main.rs 的 .cargo 方案包归档条目映射。
    private func makeCargoArchiveEntries(cargoToml: String, includeMainRust: Bool) throws -> [String: Data] {
        let tomlData = Data(cargoToml.utf8)
        let mainData = Data(CoreTestConstants.presetSampleRustSource.utf8)
        var sourceMap: [String: Data] = [CoreConstants.presetPluginCargoTomlFileName: tomlData]
        var sourceFiles = [CoreConstants.presetPluginCargoTomlFileName]
        if includeMainRust {
            sourceMap[CoreConstants.presetPluginMainSourcePath] = mainData
            sourceFiles.append(CoreConstants.presetPluginMainSourcePath)
        }
        let sourceSha = includeMainRust
            ? try PresetBundleValidator.computePluginSourceHash(buildKind: .cargo, sourceFilesByRelativePath: sourceMap)
            : PresetBundleValidator.sha256Hex(of: tomlData)
        let manifest = RustPluginManifest(
            id: CoreTestConstants.presetCargoPluginId,
            name: CoreTestConstants.presetCargoPluginName,
            description: CoreTestConstants.presetCargoPluginDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .cargo,
            source: .local,
            topics: [CoreTestConstants.presetCargoPluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreConstants.pluginDefaultIntervalMs
        )
        let pluginEntry = PresetPluginEntry(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: .cargo,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            sourceSha256: sourceSha,
            archiveDir: CoreTestConstants.presetCargoPluginDir,
            sourceFiles: sourceFiles
        )
        let bundle = makeMinimalBundle(grid: .defaultConfig, plugins: [pluginEntry])
        let bundleData = try JSONEncoder().encode(bundle)
        let manifestData = try JSONEncoder().encode(manifest)
        var entries: [String: Data] = [
            CoreConstants.presetManifestEntryPath: bundleData,
            CoreTestConstants.presetCargoPluginManifestPath: manifestData,
            CoreTestConstants.presetCargoPluginTomlPath: tomlData,
        ]
        if includeMainRust {
            entries[CoreTestConstants.presetCargoPluginMainPath] = mainData
        }
        return entries
    }

    /// 构造声明额外源码文件的非法 .rustcSingle 插件方案归档条目映射。
    private func makeRustcSingleArchiveWithExtraFile() throws -> [String: Data] {
        let (baseBundle, baseEntries) = try PresetCoreTestSupport.makeValidPresetArchiveEntries(
            presetId: CoreTestConstants.presetSampleId,
            name: CoreTestConstants.presetSampleName,
            updatedAt: CoreTestConstants.presetOlderTimestampMs
        )
        let orig = try #require(baseBundle.plugins.first)
        let badPlugin = PresetPluginEntry(
            id: orig.id,
            name: orig.name,
            description: orig.description,
            version: orig.version,
            buildKind: .rustcSingle,
            topics: orig.topics,
            permissions: orig.permissions,
            intervalMs: orig.intervalMs,
            sourceSha256: orig.sourceSha256,
            archiveDir: orig.archiveDir,
            sourceFiles: [CoreConstants.presetPluginMainSourcePath, CoreTestConstants.presetCargoPluginHelperRelPath]
        )
        let badBundle = PresetBundle(
            scope: baseBundle.scope,
            metadata: baseBundle.metadata,
            layout: baseBundle.layout,
            widgets: baseBundle.widgets,
            plugins: [badPlugin],
            assets: baseBundle.assets,
            wallpaper: baseBundle.wallpaper
        )
        var entries = baseEntries
        entries[CoreConstants.presetManifestEntryPath] = try JSONEncoder().encode(badBundle)
        entries["\(orig.archiveDir)/\(CoreTestConstants.presetCargoPluginHelperRelPath)"] =
            Data(CoreTestConstants.presetCargoHelperRustSource.utf8)
        return entries
    }

    /// 构造仅包含最小合法声明式组件与指定网格及插件列表的 PresetBundle。
    private func makeMinimalBundle(grid: GridConfig, plugins: [PresetPluginEntry] = []) -> PresetBundle {
        PresetBundle(
            scope: .widgetSubset,
            metadata: PresetMetadata(
                presetId: CoreTestConstants.presetSampleId,
                name: CoreTestConstants.presetSampleName,
                createdAt: CoreTestConstants.presetOlderTimestampMs,
                updatedAt: CoreTestConstants.presetOlderTimestampMs,
                sourceAppVersion: CoreTestConstants.presetSampleAppVersion,
                includesWidgetState: false,
                includesWallpaper: false
            ),
            layout: PresetLayout(grid: grid),
            widgets: [
                PresetWidgetEntry(
                    presetWidgetKey: CoreTestConstants.presetRegressionWidgetKey,
                    title: CoreTestConstants.presetRegressionWidgetTitle,
                    source: .auto,
                    status: .active,
                    locked: false,
                    sizeHint: .small,
                    grid: GridRect(x: 0, y: 0, w: 2, h: 2),
                    priorityScore: 0.8,
                    userPrompt: nil,
                    capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
                    state: [:],
                    payload: .schema(
                        .quickNote(
                            QuickNoteConfig(
                                placeholder: CoreTestConstants.presetRegressionNotePlaceholder,
                                monospace: false,
                                copyable: true
                            )
                        )
                    )
                ),
            ],
            plugins: plugins
        )
    }

    /// 向指定顶层字典子对象注入未声明键并断言 PresetBundleValidator 拒绝。
    private func assertNestedUnknownKeyRejected(
        in root: [String: Any],
        entries: [String: Data],
        sectionKey: String
    ) throws {
        var mutatedRoot = root
        var section = try #require(mutatedRoot[sectionKey] as? [String: Any])
        section[CoreTestConstants.presetUnknownKeyName] = true
        mutatedRoot[sectionKey] = section
        var mutatedEntries = entries
        mutatedEntries[CoreConstants.presetManifestEntryPath] = try JSONSerialization.data(withJSONObject: mutatedRoot)
        PresetCoreTestSupport.expectInvalidArchive {
            _ = try PresetBundleValidator.validate(entries: mutatedEntries)
        }
    }

    /// 向指定数组字段的首个元素对象注入未声明键并断言 PresetBundleValidator 拒绝。
    private func assertFirstArrayItemUnknownKeyRejected(
        in root: [String: Any],
        entries: [String: Data],
        arrayKey: String
    ) throws {
        var mutatedRoot = root
        var items = try #require(mutatedRoot[arrayKey] as? [[String: Any]])
        items[0][CoreTestConstants.presetUnknownKeyName] = true
        mutatedRoot[arrayKey] = items
        var mutatedEntries = entries
        mutatedEntries[CoreConstants.presetManifestEntryPath] = try JSONSerialization.data(withJSONObject: mutatedRoot)
        PresetCoreTestSupport.expectInvalidArchive {
            _ = try PresetBundleValidator.validate(entries: mutatedEntries)
        }
    }

    /// 断言操作抛出包含重复条目说明的 presetInvalidArchive 错误。
    private func expectDuplicateArchiveError(_ body: () throws -> Void) {
        do {
            try body()
            Issue.record("Expected duplicate entry presetInvalidArchive error")
        } catch let error as SmartDesktopError {
            #expect(error.code == .presetInvalidArchive)
            #expect(error.userMessage.contains(CoreTestConstants.presetZipDuplicateErrorFragment))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}

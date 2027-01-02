// 验证 PresetCoordinator 零信任沙箱重审、全违规阻断、插件强制待批准、冲突快照与无工具链预览降级。
import Foundation
import SmartDesktopApp
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖零信任代码重审与 Rust 插件导入全场景策略（强制待批准、同哈希复用、快照覆盖、无工具链）的测试套件。
@Suite
@MainActor
struct PresetCoordinatorSecurityAndPluginsTests {
    /// 验证含 fetch 与嵌套 backdrop-filter 的恶意沙箱被标红拦截，但允许跳过违规卡仅导入合法卡并本地重算哈希。
    @Test
    func blocksMaliciousSandboxesWhileAllowingValidWidgetsAndRejectsAllBlockedBundle() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let service = try PresetUITestSupport.makeInMemoryStateService()
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )

        let mixedArchive = try buildSandboxBundleArchive(widgets: [
            makePresetSandboxEntry(key: "pw-safe", title: "Safe", html: AppUITestConstants.presetSafeSandboxHTML),
            makePresetSandboxEntry(key: "pw-fetch", title: "FetchEvil", html: AppUITestConstants.presetMaliciousFetchHTML),
            makePresetSandboxEntry(key: "pw-blur", title: "BlurEvil", html: AppUITestConstants.presetMaliciousBlurHTML),
        ])
        let inspection = try await coordinator.inspectArchive(data: mixedArchive)
        #expect(inspection.selectableWidgetCount == 1)

        let safeInspected = try #require(inspection.widgets.first { $0.id == "pw-safe" })
        let fetchInspected = try #require(inspection.widgets.first { $0.id == "pw-fetch" })
        let blurInspected = try #require(inspection.widgets.first { $0.id == "pw-blur" })
        #expect(safeInspected.isSelectable)
        #expect(safeInspected.auditedSandboxMetadata?.auditedAt == AppUITestConstants.presetImportClockMs)
        #expect(safeInspected.auditedSandboxMetadata?.contentHash == SandboxCodeAuditor.sha256Hex(of: AppUITestConstants.presetSafeSandboxHTML))
        #expect(!fetchInspected.isSelectable && !fetchInspected.auditStatus.isPassed)
        #expect(!blurInspected.isSelectable && !blurInspected.auditStatus.isPassed)

        let applied = try await coordinator.applyImport(
            inspection: inspection,
            request: PresetImportRequest(
                selectedWidgetKeys: ["pw-safe", "pw-fetch", "pw-blur"],
                importMode: .replaceArchiveExisting
            )
        )
        #expect(applied.importedWidgetCount == 1)
        #expect(applied.snapshot.widgets.count == 1)
        #expect(applied.snapshot.widgets.first?.title == "Safe")

        let allMaliciousArchive = try buildSandboxBundleArchive(widgets: [
            makePresetSandboxEntry(key: "pw-fetch", title: "FetchEvil", html: AppUITestConstants.presetMaliciousFetchHTML),
            makePresetSandboxEntry(key: "pw-blur", title: "BlurEvil", html: AppUITestConstants.presetMaliciousBlurHTML),
        ])
        do {
            _ = try await coordinator.inspectArchive(data: allMaliciousArchive)
            Issue.record("Expected SmartDesktopError.presetAuditFailed for all-malicious archive")
        } catch let error as SmartDesktopError {
            #expect(error.code == .presetAuditFailed)
        }
    }

    /// 验证即使 autoApproveAIPlugins == true 导入 Rust 插件仍强制 pending/disabled，且恶意 unsafe 插件被词法拦截。
    @Test
    func forcesPendingDisabledIgnoringAutoApproveAndBlocksUnsafeRustPlugin() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let service = try PresetUITestSupport.makeInMemoryStateService()
        var prefs = service.currentPreferences()
        prefs.autoApproveAIPlugins = true
        _ = try service.updatePreferences(prefs)

        let pluginsRoot = tempDir.appendingPathComponent("target-plugins", isDirectory: true)
        let toolchain = PresetUITestSupport.makeToolchain(available: true)
        let host = PresetStubPluginHost(pluginsDirectoryURL: pluginsRoot, plugins: [], toolchain: toolchain)
        let compiler = PresetStubPluginCompiler(pluginsDirectoryURL: pluginsRoot, toolchain: toolchain)
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
            rustPluginHost: host,
            rustPluginCompiler: compiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )

        let safeArchive = try buildPluginBundleArchive(rustSource: AppUITestConstants.presetSafeRustSourceV1)
        let inspection = try await coordinator.inspectArchive(data: safeArchive)
        #expect(inspection.plugins.first?.auditStatus.isPassed == true)
        #expect(inspection.plugins.first?.localState == .newPlugin)

        let applied = try await coordinator.applyImport(
            inspection: inspection,
            request: PresetImportRequest(
                selectedWidgetKeys: Set(inspection.widgets.map(\.id)),
                importMode: .mergeKeepExisting
            )
        )
        #expect(applied.installedPluginIds == [AppUITestConstants.presetPluginId])
        #expect(await compiler.compileCount == 0)
        #expect(await host.scanCount == 1)
        #expect(await host.registeredAutoApproveFlags.isEmpty)

        try await assertRealHostDefersSingleFileCompileUntilApproval(
            in: tempDir,
            archive: safeArchive
        )

        let unsafeArchive = try buildPluginBundleArchive(rustSource: AppUITestConstants.presetMaliciousRustSource)
        do {
            _ = try await coordinator.inspectArchive(data: unsafeArchive)
            Issue.record("Expected PRESET_AUDIT_FAILED when only widget binds unsafe Rust plugin")
        } catch let error as SmartDesktopError {
            #expect(error.code == .presetAuditFailed)
        }
    }

    /// 验证插件同哈希自动复用、异源码 keepLocal 与 overwriteWithSnapshot（生成 snapshots/ 且支持撤销回滚）。
    @Test
    func handlesSameHashReuseKeepLocalAndOverwriteWithSnapshotCreation() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let pluginsRoot = tempDir.appendingPathComponent("plugins", isDirectory: true)
        let seededV1 = try PresetUITestSupport.seedLocalPluginOnDisk(
            pluginsRoot: pluginsRoot,
            rustSource: AppUITestConstants.presetSafeRustSourceV1
        )
        let summaryV1 = PresetUITestSupport.makePluginSummary(manifest: seededV1.manifest, sourceHash: seededV1.sourceHash)
        let toolchain = PresetUITestSupport.makeToolchain(available: true)
        let host = PresetStubPluginHost(pluginsDirectoryURL: pluginsRoot, plugins: [summaryV1], toolchain: toolchain)
        let compiler = PresetStubPluginCompiler(pluginsDirectoryURL: pluginsRoot, toolchain: toolchain)
        let service = try PresetUITestSupport.makeInMemoryStateService()
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
            rustPluginHost: host,
            rustPluginCompiler: compiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )

        let sameHashArchive = try buildPluginBundleArchive(rustSource: AppUITestConstants.presetSafeRustSourceV1)
        let sameInspection = try await coordinator.inspectArchive(data: sameHashArchive)
        #expect(sameInspection.plugins.first?.localState == .sameHashReuse)
        let reuseResult = try await coordinator.applyImport(
            inspection: sameInspection,
            request: PresetImportRequest(
                selectedWidgetKeys: Set(sameInspection.widgets.map(\.id)),
                importMode: .mergeKeepExisting
            )
        )
        #expect(reuseResult.reusedPluginIds == [AppUITestConstants.presetPluginId])
        #expect(await compiler.compileCount == 0)

        let v2Archive = try buildPluginBundleArchive(rustSource: AppUITestConstants.presetSafeRustSourceV2)
        let conflictInspection = try await coordinator.inspectArchive(data: v2Archive)
        if case let .conflictDifferentSource(localHash) = conflictInspection.plugins.first?.localState {
            #expect(localHash == seededV1.sourceHash)
        } else {
            Issue.record("Expected conflictDifferentSource for different plugin source hash")
        }

        let keepResult = try await coordinator.applyImport(
            inspection: conflictInspection,
            request: PresetImportRequest(
                selectedWidgetKeys: Set(conflictInspection.widgets.map(\.id)),
                importMode: .mergeKeepExisting,
                pluginConflictPolicies: [AppUITestConstants.presetPluginId: .keepLocal]
            )
        )
        #expect(keepResult.reusedPluginIds == [AppUITestConstants.presetPluginId])
        #expect(await compiler.compileCount == 0)

        let overwriteResult = try await coordinator.applyImport(
            inspection: conflictInspection,
            request: PresetImportRequest(
                selectedWidgetKeys: Set(conflictInspection.widgets.map(\.id)),
                importMode: .mergeKeepExisting,
                pluginConflictPolicies: [AppUITestConstants.presetPluginId: .overwriteWithSnapshot]
            )
        )
        #expect(overwriteResult.installedPluginIds == [AppUITestConstants.presetPluginId])
        #expect(await compiler.compileCount == 0)
        #expect(await host.scanCount == 1)
        #expect(await host.registeredAutoApproveFlags.isEmpty)

        let snapshotsDir = pluginsRoot
            .appendingPathComponent(AppUITestConstants.presetPluginId, isDirectory: true)
            .appendingPathComponent("snapshots", isDirectory: true)
        let snapshotItems = try FileManager.default.contentsOfDirectory(atPath: snapshotsDir.path)
        #expect(!snapshotItems.isEmpty)

        _ = try await coordinator.undoLastImport()
        let rolledBack = await host.rolledBackSnapshots
        #expect(rolledBack.count == 1)
        #expect(rolledBack.first?.pluginId == AppUITestConstants.presetPluginId)
    }

    /// 验证本机缺少 Rust 工具链时落盘保留纯文本源码与 samplePayloads 且绝不阻断对应组件导入。
    @Test
    func retainsSourceAndSamplePayloadsWithoutBlockingImportWhenToolchainUnavailable() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let pluginsRoot = tempDir.appendingPathComponent("plugins-no-tc", isDirectory: true)
        let noToolchain = PresetUITestSupport.makeToolchain(available: false)
        let host = PresetStubPluginHost(pluginsDirectoryURL: pluginsRoot, plugins: [], toolchain: noToolchain)
        let compiler = PresetStubPluginCompiler(pluginsDirectoryURL: pluginsRoot, toolchain: noToolchain)
        let service = try PresetUITestSupport.makeInMemoryStateService()
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
            rustPluginHost: host,
            rustPluginCompiler: compiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )

        let archive = try buildPluginBundleArchive(rustSource: AppUITestConstants.presetSafeRustSourceV1)
        let inspection = try await coordinator.inspectArchive(data: archive)
        #expect(!inspection.toolchainAvailable)
        #expect(inspection.selectableWidgetCount == 1)

        let applied = try await coordinator.applyImport(
            inspection: inspection,
            request: PresetImportRequest(
                selectedWidgetKeys: Set(inspection.widgets.map(\.id)),
                importMode: .replaceArchiveExisting
            )
        )
        #expect(applied.importedWidgetCount == 1)
        #expect(applied.pendingToolchainPluginIds == [AppUITestConstants.presetPluginId])
        #expect(await compiler.compileCount == 0)
        #expect(await host.scanCount == 1)

        let pluginDir = pluginsRoot.appendingPathComponent(AppUITestConstants.presetPluginId, isDirectory: true)
        let writtenSource = try String(
            contentsOf: pluginDir.appendingPathComponent(CoreConstants.presetPluginMainSourcePath),
            encoding: .utf8
        )
        #expect(writtenSource == AppUITestConstants.presetSafeRustSourceV1)
        let writtenManifest = try JSONDecoder().decode(
            RustPluginManifest.self,
            from: Data(contentsOf: pluginDir.appendingPathComponent(CoreConstants.presetPluginManifestFileName))
        )
        #expect(writtenManifest.samplePayloads?[AppUITestConstants.presetPluginTopic]?["tempC"] == .int(54))
    }

    /// 验证真实 RustPluginHost 在导入单文件插件时保持零编译待批准，仅在显式批准后触发唯一一次编译。
    private func assertRealHostDefersSingleFileCompileUntilApproval(
        in tempDir: URL,
        archive: Data
    ) async throws {
        let pluginsRoot = tempDir.appendingPathComponent("real-single-defer-plugins", isDirectory: true)
        let toolchain = PresetUITestSupport.makeToolchain(available: true)
        let compiler = PresetStubPluginCompiler(pluginsDirectoryURL: pluginsRoot, toolchain: toolchain)
        let host = try RustPluginHost(
            pluginsDirectoryURL: pluginsRoot,
            compiler: compiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs),
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        _ = await host.scanLocalPlugins()
        await host.setPaused(true)

        let service = try PresetUITestSupport.makeInMemoryStateService()
        var prefs = service.currentPreferences()
        prefs.autoApproveAIPlugins = true
        _ = try service.updatePreferences(prefs)
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("PresetsReal", isDirectory: true)),
            rustPluginHost: host,
            rustPluginCompiler: compiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )
        let inspection = try await coordinator.inspectArchive(data: archive)
        let applied = try await coordinator.applyImport(
            inspection: inspection,
            request: PresetImportRequest(
                selectedWidgetKeys: Set(inspection.widgets.map(\.id)),
                importMode: .mergeKeepExisting
            )
        )
        #expect(applied.installedPluginIds == [AppUITestConstants.presetPluginId])
        #expect(await compiler.compileCount == 0)
        let pending = try #require(await host.listPlugins().first { $0.id == AppUITestConstants.presetPluginId })
        #expect(pending.approvalState == .pending && !pending.enabled)

        let approved = try await host.approvePlugin(id: AppUITestConstants.presetPluginId)
        #expect(await compiler.compileCount == 1)
        #expect(approved.approvalState == .approved && approved.enabled)
    }

    /// 构造仅包含自定义沙箱组件列表的合法 .sdpreset ZIP 字节数据。
    private func buildSandboxBundleArchive(widgets: [PresetWidgetEntry]) throws -> Data {
        let bundle = PresetBundle(
            scope: .desktopPreset,
            metadata: PresetMetadata(
                presetId: "sandbox-audit-bundle",
                name: "Sandbox Audit Test",
                createdAt: AppUITestConstants.presetFixedClockMs,
                updatedAt: AppUITestConstants.presetFixedClockMs,
                sourceAppVersion: AppUITestConstants.presetAppVersion,
                includesWidgetState: false,
                includesWallpaper: false
            ),
            layout: PresetLayout(grid: .defaultConfig),
            widgets: widgets
        )
        let manifestData = try JSONEncoder().encode(bundle)
        return try PresetZipArchive.write(entries: [
            PresetZipEntry(path: CoreConstants.presetManifestEntryPath, data: manifestData),
        ])
    }

    /// 构造绑定单文件 Rust 插件与合法沙箱组件的完整 .sdpreset ZIP 归档。
    private func buildPluginBundleArchive(rustSource: String) throws -> Data {
        let srcBytes = Data(rustSource.utf8)
        let sourceSha = try PresetBundleValidator.computePluginSourceHash(
            buildKind: .rustcSingle,
            sourceFilesByRelativePath: [CoreConstants.presetPluginMainSourcePath: srcBytes]
        )
        let samples: [String: JSONObject] = [AppUITestConstants.presetPluginTopic: ["tempC": .int(54)]]
        let manifest = RustPluginManifest(
            id: AppUITestConstants.presetPluginId,
            name: AppUITestConstants.presetPluginName,
            description: AppUITestConstants.presetPluginDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .local,
            topics: [AppUITestConstants.presetPluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreConstants.pluginDefaultIntervalMs,
            samplePayloads: samples
        )
        let archiveDir = "\(CoreConstants.presetPluginsPathPrefix)\(manifest.id)"
        let pluginEntry = PresetPluginEntry(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            samplePayloads: samples,
            sourceSha256: sourceSha,
            archiveDir: archiveDir,
            sourceFiles: [CoreConstants.presetPluginMainSourcePath]
        )
        let widget = PresetWidgetEntry(
            presetWidgetKey: "pw-plugin-sandbox",
            title: "Plugin Thermal",
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 0, y: 0, w: 4, h: 2),
            priorityScore: 0.9,
            userPrompt: "thermal",
            pluginId: manifest.id,
            capabilities: WidgetCapabilities(
                subscriptions: [],
                pluginSubscriptions: [AppUITestConstants.presetPluginTopic],
                actions: [],
                storage: false
            ),
            state: [:],
            payload: .sandbox(AppUITestConstants.presetSafeSandboxHTML)
        )
        let bundle = PresetBundle(
            scope: .desktopPreset,
            metadata: PresetMetadata(
                presetId: "plugin-preset-test",
                name: "Plugin Preset Test",
                createdAt: AppUITestConstants.presetFixedClockMs,
                updatedAt: AppUITestConstants.presetFixedClockMs,
                sourceAppVersion: AppUITestConstants.presetAppVersion,
                includesWidgetState: false,
                includesWallpaper: false
            ),
            layout: PresetLayout(grid: .defaultConfig),
            widgets: [widget],
            plugins: [pluginEntry]
        )
        return try PresetZipArchive.write(entries: [
            PresetZipEntry(path: CoreConstants.presetManifestEntryPath, data: JSONEncoder().encode(bundle)),
            PresetZipEntry(path: "\(archiveDir)/\(CoreConstants.presetPluginManifestFileName)", data: JSONEncoder().encode(manifest)),
            PresetZipEntry(path: "\(archiveDir)/\(CoreConstants.presetPluginMainSourcePath)", data: srcBytes),
        ])
    }

    /// 构造单条带指定原始 HTML 的方案沙箱组件条目。
    private func makePresetSandboxEntry(key: String, title: String, html: String) -> PresetWidgetEntry {
        PresetWidgetEntry(
            presetWidgetKey: key,
            title: title,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 0, y: 0, w: 4, h: 2),
            priorityScore: 0.85,
            userPrompt: title,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            payload: .sandbox(html)
        )
    }
}

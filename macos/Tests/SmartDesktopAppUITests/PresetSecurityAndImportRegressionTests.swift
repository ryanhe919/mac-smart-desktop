// 验证 Cargo 插件延迟审批防篡改、恶意 Cargo.toml 拦截、共享原图导出、隐私扫描、旧文件清理与部分失败撤销回归。
import Foundation
import SmartDesktopApp
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 覆盖 Blocker 1–3 与 Warning 4–8 方案包安全、导出、导入与 Bridge 路由修复的回归测试套件。
@Suite
@MainActor
struct PresetSecurityAndImportRegressionTests {
    /// 验证导入 .cargo 插件落盘源码后在导入与重新扫描期间保持零编译待批准，并在篡改时拒绝审批，未篡改审批才首次编译。
    @Test
    func keepsImportedCargoPluginPendingWithoutCompileUntilExplicitApprovalAndRejectsTOCTOU() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let cargoArchive = try PresetRegressionTestSupport.buildCargoPluginArchive(
            cargoToml: AppUITestConstants.presetCargoValidSDKToml,
            includeHelperFile: true,
            includeSafeCompanion: false
        )
        try await assertCargoImportStaysPendingAndRejectsTOCTOU(in: tempDir, archive: cargoArchive)
        try await assertCargoExplicitApprovalCompilesOnce(in: tempDir, archive: cargoArchive)
    }

    /// 验证恶意 Cargo.toml 在 inspectArchive 中标红上报 [Cargo.toml] 违规，且在零合法组件时抛出 PRESET_AUDIT_FAILED。
    @Test
    func surfacesMaliciousCargoTomlInInspectionAndThrowsWhenZeroWidgetsRemain() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let service = try PresetUITestSupport.makeInMemoryStateService()
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )

        let mixedArchive = try PresetRegressionTestSupport.buildCargoPluginArchive(
            cargoToml: AppUITestConstants.presetCargoMaliciousBuildToml,
            includeHelperFile: false,
            includeSafeCompanion: true
        )
        let inspection = try await coordinator.inspectArchive(data: mixedArchive)
        #expect(inspection.selectableWidgetCount == 1)
        let inspectedPlugin = try #require(inspection.plugins.first)
        if case let .blocked(reasons) = inspectedPlugin.auditStatus {
            #expect(reasons.contains { $0.hasPrefix(PresetSettingsText.importCargoAuditPrefix) })
        } else {
            Issue.record("Expected blocked audit status with [Cargo.toml] violation")
        }
        let blockedWidget = try #require(inspection.widgets.first { $0.id == AppUITestConstants.presetCargoWidgetKey })
        #expect(!blockedWidget.isSelectable && blockedWidget.boundPluginBlocked)

        let soloMaliciousArchive = try PresetRegressionTestSupport.buildCargoPluginArchive(
            cargoToml: AppUITestConstants.presetCargoMaliciousBuildToml,
            includeHelperFile: false,
            includeSafeCompanion: false
        )
        do {
            _ = try await coordinator.inspectArchive(data: soloMaliciousArchive)
            Issue.record("Expected SmartDesktopError.presetAuditFailed when zero widgets remain")
        } catch let error as SmartDesktopError {
            #expect(error.code == .presetAuditFailed)
        }
    }

    /// 验证两张小组件以不同模糊半径共享同一 .raw-<sha16>.png 原图时导出成功且归档仅含一份去重原图条目。
    @Test
    func exportsTwoWidgetsSharingRawBackdropCacheAtDifferentBlurRadii() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let assetStore = WidgetAssetStore(storageDirectory: tempDir.appendingPathComponent("assets", isDirectory: true))
        let sourcePNG = try PresetUITestSupport.synthesizePNG(red: 0.18, green: 0.42, blue: 0.72)
        let assetA = try await assetStore.storeBackdropImage(data: sourcePNG, blurRadiusPx: AppUITestConstants.presetAssetBlurPx)
        let assetB = try await assetStore.storeBackdropImage(data: sourcePNG, blurRadiusPx: AppUITestConstants.presetAssetBlurSecondPx)
        let prefixLen = AppConstants.widgetAssetHashHexLength
        #expect(assetA.assetRef != assetB.assetRef && assetA.assetRef.prefix(prefixLen) == assetB.assetRef.prefix(prefixLen))

        let service = try PresetUITestSupport.makeInMemoryStateService()
        let widgetA = PresetRegressionTestSupport.makeImageBackdropWidget(
            id: AppUITestConstants.presetSandboxWidgetId, title: AppUITestConstants.presetImportWidgetTitleA, assetRef: assetA.assetRef, x: 0
        )
        let widgetB = PresetRegressionTestSupport.makeImageBackdropWidget(
            id: AppUITestConstants.presetSandboxSecondWidgetId, title: AppUITestConstants.presetImportWidgetTitleB, assetRef: assetB.assetRef, x: 4
        )
        _ = try service.upsertGeneratedWidget(widgetA, isNew: true)
        _ = try service.upsertGeneratedWidget(widgetB, isNew: true)

        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
            widgetAssetStore: assetStore,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetFixedClockMs)
        )
        let built = try await coordinator.buildExportArchive(
            request: PresetExportRequest(name: AppUITestConstants.presetExportName, selectedWidgetIds: [widgetA.id, widgetB.id])
        )
        let rawPaths = built.bundle.assets.compactMap(\.rawArchivePath)
        #expect(built.bundle.assets.count == 2 && rawPaths.count == 2 && Set(rawPaths).count == 1)

        let entries = try PresetZipArchive.read(data: built.data)
        let rawPrefix = "\(CoreConstants.presetAssetsPathPrefix)\(AppConstants.widgetAssetRawFilePrefix)"
        #expect(entries.keys.filter { $0.hasPrefix(rawPrefix) }.count == 1)
        #expect(entries["\(CoreConstants.presetAssetsPathPrefix)\(assetA.assetRef)"] != nil)
        #expect(entries["\(CoreConstants.presetAssetsPathPrefix)\(assetB.assetRef)"] != nil)
    }

    /// 验证 scanPrivateStateWarnings 不转义斜杠，能准确检出主目录路径与黑名单 https:// 链接且不误报普通状态。
    @Test
    func detectsHomePathAndBlockedHttpsUrlInPrivateStateWarnings() throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let service = try PresetUITestSupport.makeInMemoryStateService()
        let homePath = FileManager.default.homeDirectoryForCurrentUser.path + AppUITestConstants.presetStateHomeSubpath
        let homeWidget = PresetRegressionTestSupport.makeStateWidget(
            id: AppUITestConstants.presetStateHomeWidgetId, title: AppUITestConstants.presetStateHomeWidgetTitle,
            state: ["filePath": .string(homePath)], x: 0
        )
        let urlWidget = PresetRegressionTestSupport.makeStateWidget(
            id: AppUITestConstants.presetStateURLWidgetId, title: AppUITestConstants.presetStateURLWidgetTitle,
            state: ["vaultUrl": .string(AppUITestConstants.presetStateBlockedHttpsURL)], x: 3
        )
        let cleanWidget = PresetRegressionTestSupport.makeStateWidget(
            id: AppUITestConstants.presetStateCleanWidgetId, title: AppUITestConstants.presetStateCleanWidgetTitle,
            state: ["note": .string(AppUITestConstants.presetStateCleanNote)], x: 6
        )
        _ = try service.upsertGeneratedWidget(homeWidget, isNew: true)
        _ = try service.upsertGeneratedWidget(urlWidget, isNew: true)
        _ = try service.upsertGeneratedWidget(cleanWidget, isNew: true)

        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetFixedClockMs)
        )
        let homeWarnings = coordinator.scanPrivateStateWarnings(for: [homeWidget.id], includeArchived: false)
        let urlWarnings = coordinator.scanPrivateStateWarnings(for: [urlWidget.id], includeArchived: false)
        let cleanWarnings = coordinator.scanPrivateStateWarnings(for: [cleanWidget.id], includeArchived: false)
        let combined = coordinator.scanPrivateStateWarnings(for: [homeWidget.id, urlWidget.id, cleanWidget.id], includeArchived: false)
        #expect(homeWarnings.count == 1 && homeWarnings.first?.contains(homeWidget.title) == true)
        #expect(urlWarnings.count == 1 && urlWarnings.first?.contains(urlWidget.title) == true)
        #expect(cleanWarnings.isEmpty && combined.count == 2)
    }

    /// 验证覆盖插件前彻底清除旧 src/*.rs 与 Cargo 文件，且单文件插件编译失败时仅编译一次不触发二次扫描重编。
    @Test
    func cleansStalePluginFilesOnOverwriteAndCompilesFailedSingleFileOnce() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try await assertOverwriteCleansStalePluginFiles(in: tempDir)
        try await assertFailedSingleFileImportCompilesOnlyOnce(in: tempDir)
    }

    /// 验证核心组件落盘后若后置壁纸失败则记为非致命警告，仍成功返回、保留撤销快照且 undoLastImport 可完整回滚。
    @Test
    func preservesUndoSnapshotAndPushesSnapshotOnPartialImportFailure() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let archive = try PresetRegressionTestSupport.buildWallpaperPresetArchive()
        let service = try PresetUITestSupport.makeInMemoryStateService()
        let originalAppearance = WidgetAppearance(preset: .warmPaper, inkMode: .forceDark)
        var prefs = service.currentPreferences()
        prefs.defaultWidgetAppearance = originalAppearance
        _ = try service.updatePreferences(prefs)
        let originalWidgetIds = Set(service.currentSnapshot().widgets.map(\.id))

        let failingWallpaper = PresetFailingWallpaperManager(initialWallpaperPath: nil)
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
            wallpaperManager: failingWallpaper,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )
        var pushedSnapshots: [StateSnapshot] = []
        coordinator.onSnapshotUpdated = { snapshot in
            pushedSnapshots.append(snapshot)
        }

        let inspection = try await coordinator.inspectArchive(data: archive)
        let summary = try await coordinator.applyImport(
            inspection: inspection,
            request: PresetImportRequest(
                selectedWidgetKeys: Set(inspection.widgets.map(\.id)),
                importMode: .replaceArchiveExisting,
                applyDefaultAppearance: true,
                applyWallpaper: true
            )
        )

        #expect(summary.importedWidgetCount > 0 && !summary.appliedWallpaper)
        #expect(!coordinator.lastImportWarnings.isEmpty)
        #expect(coordinator.canUndoLastImport && coordinator.lastUndoSnapshot?.didReplaceWallpaper == false)
        #expect(!pushedSnapshots.isEmpty && Set(service.currentSnapshot().widgets.map(\.id)) != originalWidgetIds)
        let restored = try await coordinator.undoLastImport()
        #expect(restored != nil && !coordinator.canUndoLastImport)
        #expect(Set(service.currentSnapshot().widgets.map(\.id)) == originalWidgetIds)
        #expect(service.currentPreferences().defaultWidgetAppearance == originalAppearance)
    }

    /// 验证 BridgeRouter 在未绑定导出回调时返回 INTERNAL_ERROR，并对显式 null widgetIds 返回 INVALID_PARAMS。
    @Test
    func rejectsPresetExportWidgetsWhenHandlerMissingOrWidgetIdsExplicitNull() throws {
        let store = try PresetUITestSupport.makeInMemoryStateService()
        let sink = PresetRegressionBridgeSink()
        let router = BridgeRouter(store: store)
        router.messageSink = sink

        let noHandlerReq =
            #"{"kind":"request","id":"\#(AppUITestConstants.presetBridgeReqExportNilHandler)","method":"preset.exportWidgets"}"#
        router.handleIncomingJSON(noHandlerReq)
        let firstMsg = try #require(sink.rawMessages.last)
        let firstDecoded = try JSONDecoder().decode(BridgeResponse.self, from: Data(firstMsg.utf8))
        if case let .failure(_, error) = firstDecoded {
            #expect(error.code == .internalError)
        } else {
            Issue.record("Expected INTERNAL_ERROR when onExportPresetWidgets is nil")
        }

        var invoked = false
        router.onExportPresetWidgets = { _ in
            invoked = true
        }
        let explicitNullReq =
            #"{"kind":"request","id":"\#(AppUITestConstants.presetBridgeReqExportNullIds)","method":"preset.exportWidgets","params":{"widgetIds":null}}"#
        router.handleIncomingJSON(explicitNullReq)
        let secondMsg = try #require(sink.rawMessages.last)
        let secondDecoded = try JSONDecoder().decode(BridgeResponse.self, from: Data(secondMsg.utf8))
        if case let .failure(_, error) = secondDecoded {
            #expect(error.code == .invalidParams)
        } else {
            Issue.record("Expected INVALID_PARAMS for explicit null widgetIds")
        }
        #expect(!invoked)
    }

    /// 验证导入 .cargo 插件落盘源码、跨导入与重扫描保持零编译待批准，且批准前磁盘源码被篡改时拒绝审批。
    private func assertCargoImportStaysPendingAndRejectsTOCTOU(in tempDir: URL, archive: Data) async throws {
        let pluginsRoot = tempDir.appendingPathComponent("cargo-toctou-plugins", isDirectory: true)
        let toolchain = PresetUITestSupport.makeToolchain(available: true)
        let compiler = PresetCargoAwareStubCompiler(pluginsDirectoryURL: pluginsRoot, toolchain: toolchain, shouldFail: false)
        let host = try RustPluginHost(
            pluginsDirectoryURL: pluginsRoot,
            compiler: compiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs),
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        _ = await host.scanLocalPlugins()

        let service = try PresetUITestSupport.makeInMemoryStateService()
        var prefs = service.currentPreferences()
        prefs.autoApproveAIPlugins = true
        _ = try service.updatePreferences(prefs)
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("presets-a", isDirectory: true)),
            rustPluginHost: host,
            rustPluginCompiler: compiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )
        let inspection = try await coordinator.inspectArchive(data: archive)
        _ = try await coordinator.applyImport(
            inspection: inspection,
            request: PresetImportRequest(selectedWidgetKeys: Set(inspection.widgets.map(\.id)), importMode: .mergeKeepExisting)
        )
        try await verifyPendingCargoAndTOCTOURejection(pluginsRoot: pluginsRoot, host: host, compiler: compiler)
    }

    /// 核验已导入 .cargo 插件文件落盘、重扫描零编译维持待批准，且篡改源码后审批被防篡改门禁拦截。
    private func verifyPendingCargoAndTOCTOURejection(
        pluginsRoot: URL,
        host: RustPluginHost,
        compiler: PresetCargoAwareStubCompiler
    ) async throws {
        let pluginDir = pluginsRoot.appendingPathComponent(AppUITestConstants.presetCargoPluginId, isDirectory: true)
        let expectedFiles = [
            CoreConstants.presetPluginManifestFileName,
            CoreConstants.presetPluginCargoTomlFileName,
            CoreConstants.presetPluginMainSourcePath,
            AppUITestConstants.presetCargoHelperRelPath,
        ]
        #expect(expectedFiles.allSatisfy { FileManager.default.fileExists(atPath: pluginDir.appendingPathComponent($0).path) })
        #expect(await compiler.compileCount == 0)

        let rescanned = await host.scanLocalPlugins()
        let pending = try #require(rescanned.plugins.first { $0.id == AppUITestConstants.presetCargoPluginId })
        #expect(pending.approvalState == .pending && !pending.enabled && pending.status == .pendingApproval)
        #expect(await compiler.compileCount == 0)

        try Data(AppUITestConstants.presetCargoTamperedRustSource.utf8).write(
            to: pluginDir.appendingPathComponent(CoreConstants.presetPluginMainSourcePath), options: .atomic
        )
        do {
            _ = try await host.approvePlugin(id: AppUITestConstants.presetCargoPluginId)
            Issue.record("Expected pluginAuditFailed for TOCTOU tampered Cargo plugin before approval")
        } catch let error as SmartDesktopError {
            #expect(error.code == .pluginAuditFailed)
        }
        #expect(await compiler.compileCount == 0)
    }

    /// 验证未篡改的已导入 .cargo 插件仅在显式调用 approvePlugin 后触发唯一一次编译并转为已批准启用态。
    private func assertCargoExplicitApprovalCompilesOnce(in tempDir: URL, archive: Data) async throws {
        let pluginsRoot = tempDir.appendingPathComponent("cargo-approve-plugins", isDirectory: true)
        let toolchain = PresetUITestSupport.makeToolchain(available: true)
        let compiler = PresetCargoAwareStubCompiler(pluginsDirectoryURL: pluginsRoot, toolchain: toolchain, shouldFail: false)
        let host = try RustPluginHost(
            pluginsDirectoryURL: pluginsRoot,
            compiler: compiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs),
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        _ = await host.scanLocalPlugins()
        await host.setPaused(true)

        let service = try PresetUITestSupport.makeInMemoryStateService()
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("presets-b", isDirectory: true)),
            rustPluginHost: host,
            rustPluginCompiler: compiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )
        let inspection = try await coordinator.inspectArchive(data: archive)
        _ = try await coordinator.applyImport(
            inspection: inspection,
            request: PresetImportRequest(selectedWidgetKeys: Set(inspection.widgets.map(\.id)), importMode: .mergeKeepExisting)
        )
        #expect(await compiler.compileCount == 0)

        let approved = try await host.approvePlugin(id: AppUITestConstants.presetCargoPluginId)
        #expect(await compiler.compileCount == 1)
        #expect(approved.approvalState == .approved && approved.enabled)
    }

    /// 验证覆盖已存在插件前清理残留的旧 src/*.rs、Cargo.toml 与 Cargo.lock 文件。
    private func assertOverwriteCleansStalePluginFiles(in tempDir: URL) async throws {
        let pluginsRoot = tempDir.appendingPathComponent("overwrite-clean-plugins", isDirectory: true)
        let seeded = try PresetUITestSupport.seedLocalPluginOnDisk(
            pluginsRoot: pluginsRoot,
            rustSource: AppUITestConstants.presetSafeRustSourceV1
        )
        let pluginDir = pluginsRoot.appendingPathComponent(AppUITestConstants.presetPluginId, isDirectory: true)
        let staleRustURL = pluginDir.appendingPathComponent(AppUITestConstants.presetStaleRustRelPath)
        let staleTomlURL = pluginDir.appendingPathComponent(CoreConstants.presetPluginCargoTomlFileName)
        let staleLockURL = pluginDir.appendingPathComponent(CoreConstants.presetPluginCargoLockFileName)
        try Data(AppUITestConstants.presetStaleRustSource.utf8).write(to: staleRustURL, options: .atomic)
        try Data(AppUITestConstants.presetCargoValidSDKToml.utf8).write(to: staleTomlURL, options: .atomic)
        try Data(AppUITestConstants.presetStaleCargoLockContent.utf8).write(to: staleLockURL, options: .atomic)

        let toolchain = PresetUITestSupport.makeToolchain(available: true)
        let summaryV1 = PresetUITestSupport.makePluginSummary(manifest: seeded.manifest, sourceHash: seeded.sourceHash)
        let host = PresetStubPluginHost(pluginsDirectoryURL: pluginsRoot, plugins: [summaryV1], toolchain: toolchain)
        let compiler = PresetCargoAwareStubCompiler(pluginsDirectoryURL: pluginsRoot, toolchain: toolchain, shouldFail: false)
        let service = try PresetUITestSupport.makeInMemoryStateService()
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("presets-c", isDirectory: true)),
            rustPluginHost: host,
            rustPluginCompiler: compiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )

        let v2Archive = try PresetRegressionTestSupport.buildSingleFilePluginArchive(rustSource: AppUITestConstants.presetSafeRustSourceV2)
        let inspection = try await coordinator.inspectArchive(data: v2Archive)
        _ = try await coordinator.applyImport(
            inspection: inspection,
            request: PresetImportRequest(
                selectedWidgetKeys: Set(inspection.widgets.map(\.id)),
                importMode: .mergeKeepExisting,
                pluginConflictPolicies: [AppUITestConstants.presetPluginId: .overwriteWithSnapshot]
            )
        )
        #expect(!FileManager.default.fileExists(atPath: staleRustURL.path))
        #expect(!FileManager.default.fileExists(atPath: staleTomlURL.path))
        #expect(!FileManager.default.fileExists(atPath: staleLockURL.path))
        let writtenMain = try String(contentsOf: pluginDir.appendingPathComponent(CoreConstants.presetPluginMainSourcePath), encoding: .utf8)
        #expect(writtenMain == AppUITestConstants.presetSafeRustSourceV2)
    }

    /// 验证单文件插件导入阶段延迟零编译，仅在用户显式调用 approvePlugin 时触发唯一一次编译尝试。
    private func assertFailedSingleFileImportCompilesOnlyOnce(in tempDir: URL) async throws {
        let pluginsRoot = tempDir.appendingPathComponent("single-fail-plugins", isDirectory: true)
        let toolchain = PresetUITestSupport.makeToolchain(available: true)
        let failingCompiler = PresetCargoAwareStubCompiler(pluginsDirectoryURL: pluginsRoot, toolchain: toolchain, shouldFail: true)
        let host = try RustPluginHost(
            pluginsDirectoryURL: pluginsRoot,
            compiler: failingCompiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs),
            pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
        )
        _ = await host.scanLocalPlugins()

        let service = try PresetUITestSupport.makeInMemoryStateService()
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("presets-d", isDirectory: true)),
            rustPluginHost: host,
            rustPluginCompiler: failingCompiler,
            clock: PresetFixedClock(timestampMs: AppUITestConstants.presetImportClockMs)
        )
        let archive = try PresetRegressionTestSupport.buildSingleFilePluginArchive(rustSource: AppUITestConstants.presetSafeRustSourceV1)
        let inspection = try await coordinator.inspectArchive(data: archive)
        let applied = try await coordinator.applyImport(
            inspection: inspection,
            request: PresetImportRequest(selectedWidgetKeys: Set(inspection.widgets.map(\.id)), importMode: .mergeKeepExisting)
        )
        #expect(applied.installedPluginIds == [AppUITestConstants.presetPluginId])
        #expect(await failingCompiler.compileCount == 0)
        await #expect(throws: SmartDesktopError.self) {
            _ = try await host.approvePlugin(id: AppUITestConstants.presetPluginId)
        }
        #expect(await failingCompiler.compileCount == 1)
    }
}

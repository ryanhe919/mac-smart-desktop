// 覆盖 PresetCoordinator 导出收集、文件安全校验、零信任导入失败与撤销恢复全分支。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 验证桌面方案协调器的错误边界、导出收集器校验、名称清洗与撤销保护集合。
@MainActor
extension CoverageCoreRoot {
    /// 验证方案协调器核心覆盖率测试套件。
    @Suite(.serialized)
    @MainActor
    struct PresetsCoordinatorTests {
        /// 验证 makeSafeFileName 清洗非法路径字符、空名称回退、缺失与越界导出文件检查。
        @Test("PresetCoordinator covers safe filenames, missing/oversized local export, and protected refs")
        func presetCoordinatorSafeFilenameAndExportGuards() throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let database = try SQLiteDatabase.inMemory()
            let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
            let libraryStore = LocalPresetLibraryStore(directoryURL: tempRoot)
            let coordinator = PresetCoordinator(
                stateService: service,
                libraryStore: libraryStore,
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            let cleaned = PresetCoordinator.makeSafeFileName(from: AppUITestConstants.covCorePresetDisplayName)
            #expect(cleaned.hasSuffix(".\(CoreConstants.presetFileExtension)"))
            #expect(!cleaned.contains("/"))
            let fallbackName = PresetCoordinator.makeSafeFileName(from: "   ")
            #expect(fallbackName == "\(PresetSettingsText.libraryDefaultDesktopName).\(CoreConstants.presetFileExtension)")
            #expect(coordinator.protectedAssetRefs().isEmpty)
            #expect(!coordinator.canUndoLastImport)
            #expect(coordinator.lastImportedPresetName == nil)
            #expect(throws: SmartDesktopError.self) {
                _ = try coordinator.exportLocalPresetWithSavePanel(
                    presetId: AppUITestConstants.covCoreMissingPresetId,
                    suggestedName: AppUITestConstants.covCoreNonExportableWidgetName
                )
            }
            #expect(throws: SmartDesktopError.self) {
                _ = try coordinator.exportLocalPresetWithSavePanel(
                    presetId: AppUITestConstants.covCoreInvalidPresetId,
                    suggestedName: AppUITestConstants.covCoreNonExportableWidgetName
                )
            }
            let emptyFileURL = tempRoot.appendingPathComponent(
                "\(AppUITestConstants.covCoreOversizedPresetId).\(CoreConstants.presetFileExtension)"
            )
            try Data().write(to: emptyFileURL)
            #expect(throws: SmartDesktopError.self) {
                _ = try coordinator.exportLocalPresetWithSavePanel(
                    presetId: AppUITestConstants.covCoreOversizedPresetId,
                    suggestedName: AppUITestConstants.covCoreNonExportableWidgetName
                )
            }
            let undo = PresetUndoSnapshot(
                capturedAtMs: AppUITestConstants.covCoreFixedClockMs,
                presetName: AppUITestConstants.covCoreNonExportableWidgetName,
                activeWidgets: [],
                archivedWidgets: [],
                defaultWidgetAppearance: WidgetAppearance(
                    backdrop: WidgetBackdropConfig(
                        kind: .image,
                        image: WidgetBackdropImageConfig(
                            source: .userFile,
                            assetRef: AppUITestConstants.covCoreAssetMissingRef,
                            blurRadiusPx: 8
                        )
                    )
                ),
                previousWallpaperPath: nil,
                didReplaceWallpaper: false,
                overwrittenPluginSnapshots: [:]
            )
            coordinator.recordUndoSnapshot(undo)
            #expect(coordinator.canUndoLastImport)
            #expect(coordinator.lastImportedPresetName == AppUITestConstants.covCoreNonExportableWidgetName)
            #expect(coordinator.protectedAssetRefs().contains(AppUITestConstants.covCoreAssetMissingRef))
        }

        /// 验证方案导出对空名称、超长名称、零组件选择、壁纸缺失、格式错误与写盘失败的报错拦截。
        @Test("PresetCoordinator export covers invalid names, empty selection, and bad wallpaper errors")
        func presetCoordinatorExportErrorPaths() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let database = try SQLiteDatabase.inMemory()
            let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
            let allIds = service.currentSnapshot().widgets.map(\.id)
            let libraryStore = LocalPresetLibraryStore(directoryURL: tempRoot.appendingPathComponent("lib", isDirectory: true))
            let wallpaperStubNil = PresetStubWallpaperManager(initialWallpaperPath: nil, outputDirectory: tempRoot)
            let coordinator = PresetCoordinator(
                stateService: service,
                libraryStore: libraryStore,
                wallpaperManager: wallpaperStubNil,
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            let emptyNameReq = PresetExportRequest(name: "   ", selectedWidgetIds: allIds)
            await #expect(throws: SmartDesktopError.self) {
                _ = try await coordinator.buildExportArchive(request: emptyNameReq)
            }
            let longNameReq = PresetExportRequest(
                name: AppUITestConstants.covCoreTooLongExportName,
                selectedWidgetIds: allIds
            )
            await #expect(throws: SmartDesktopError.self) {
                _ = try await coordinator.buildExportArchive(request: longNameReq)
            }
            let noWidgetReq = PresetExportRequest(
                name: AppUITestConstants.covCoreNonExportableWidgetName,
                selectedWidgetIds: ["nonexistent-widget-id"]
            )
            await #expect(throws: SmartDesktopError.self) {
                _ = try await coordinator.buildExportArchive(request: noWidgetReq)
            }
            let missingWallReq = PresetExportRequest(
                name: AppUITestConstants.covCoreNonExportableWidgetName,
                selectedWidgetIds: allIds,
                includeWallpaper: true
            )
            await #expect(throws: SmartDesktopError.self) {
                _ = try await coordinator.buildExportArchive(request: missingWallReq)
            }
            let badExtWall = tempRoot.appendingPathComponent("wall.bmp")
            try Data("not-supported".utf8).write(to: badExtWall)
            let badExtCoordinator = PresetCoordinator(
                stateService: service,
                libraryStore: libraryStore,
                wallpaperManager: PresetStubWallpaperManager(initialWallpaperPath: badExtWall.path, outputDirectory: tempRoot),
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            await #expect(throws: SmartDesktopError.self) {
                _ = try await badExtCoordinator.buildExportArchive(request: missingWallReq)
            }
            let zeroSizeWall = tempRoot.appendingPathComponent("empty.png")
            try Data().write(to: zeroSizeWall)
            let zeroWallCoordinator = PresetCoordinator(
                stateService: service,
                libraryStore: libraryStore,
                wallpaperManager: PresetStubWallpaperManager(initialWallpaperPath: zeroSizeWall.path, outputDirectory: tempRoot),
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            await #expect(throws: SmartDesktopError.self) {
                _ = try await zeroWallCoordinator.buildExportArchive(request: missingWallReq)
            }
            let validReq = PresetExportRequest(
                name: AppUITestConstants.covCoreNonExportableWidgetName,
                description: "desc",
                author: "qa",
                tags: ["work"],
                selectedWidgetIds: allIds
            )
            let unwritableTarget = tempRoot.appendingPathComponent("missing-parent/out.sdpreset")
            await #expect(throws: SmartDesktopError.self) {
                _ = try await coordinator.exportToFile(request: validReq, destinationURL: unwritableTarget)
            }
        }

        /// 验证方案零信任导入对目录路径、缺失文件、超限文件与空勾选组件的拒绝路径。
        @Test("PresetCoordinator import rejects directories, missing files, invalid archives, and empty selection")
        func presetCoordinatorImportErrorPaths() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let database = try SQLiteDatabase.inMemory()
            let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
            let allIds = service.currentSnapshot().widgets.map(\.id)
            let libraryStore = LocalPresetLibraryStore(directoryURL: tempRoot.appendingPathComponent("lib", isDirectory: true))
            let coordinator = PresetCoordinator(
                stateService: service,
                libraryStore: libraryStore,
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            await #expect(throws: SmartDesktopError.self) {
                _ = try await coordinator.inspectArchive(at: tempRoot)
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await coordinator.inspectArchive(at: tempRoot.appendingPathComponent("missing.sdpreset"))
            }
            let corruptArchive = tempRoot.appendingPathComponent("corrupt.sdpreset")
            try Data("not-a-valid-zip".utf8).write(to: corruptArchive)
            await #expect(throws: SmartDesktopError.self) {
                _ = try await coordinator.inspectArchive(at: corruptArchive)
            }
            let validReq = PresetExportRequest(
                name: AppUITestConstants.covCoreNonExportableWidgetName,
                selectedWidgetIds: allIds
            )
            let exportedURL = tempRoot.appendingPathComponent("valid.sdpreset")
            _ = try await coordinator.exportToFile(request: validReq, destinationURL: exportedURL)
            let inspection = try await coordinator.inspectArchive(at: exportedURL)
            let emptyApply = PresetImportRequest(
                selectedWidgetKeys: [],
                importMode: .replaceArchiveExisting
            )
            await #expect(throws: SmartDesktopError.self) {
                _ = try await coordinator.applyImport(inspection: inspection, request: emptyApply)
            }
            let fullApply = PresetImportRequest(
                selectedWidgetKeys: Set(inspection.bundle.widgets.map(\.presetWidgetKey)),
                importMode: .replaceArchiveExisting,
                applyDefaultAppearance: true,
                applyWallpaper: false,
                saveToLocalLibrary: true
            )
            _ = try await coordinator.applyImport(inspection: inspection, request: fullApply)
            #expect(coordinator.canUndoLastImport)
            let undone = try await coordinator.undoLastImport()
            #expect(undone != nil)
            #expect(!coordinator.canUndoLastImport)
        }
    }
}

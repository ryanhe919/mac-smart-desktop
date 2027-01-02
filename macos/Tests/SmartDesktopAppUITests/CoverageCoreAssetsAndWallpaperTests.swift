// 覆盖 WidgetAssetStore 图像处理与方案资产读写及 DesktopWallpaperManager 全部异常与恢复分支。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 验证受控组件背景图资产库与原生壁纸管理器的边界校验、错误处理与清理闭环。
extension CoverageCoreRoot {
    /// 验证资产存储与桌面壁纸管理器核心覆盖率测试套件。
    @Suite(.serialized)
    struct AssetsAndWallpaperTests {
        /// 验证 WidgetAssetStore 对非法字节、魔数、模糊半径钳制、重模糊回退与孤儿回收的处理。
        @Test("WidgetAssetStore covers invalid formats, blur clamping, reblur fallback, and pruning")
        func widgetAssetStoreBoundariesAndReblur() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let missingDir = tempRoot.appendingPathComponent("not-created-yet", isDirectory: true)
            let emptyStore = WidgetAssetStore(storageDirectory: missingDir, localFilePicker: { nil })
            #expect(await emptyStore.pruneOrphanAssets(referencedAssetRefs: []) == 0)
            let store = WidgetAssetStore(storageDirectory: tempRoot, localFilePicker: { nil })
            await #expect(throws: SmartDesktopError.self) {
                _ = try await store.storeBackdropImage(
                    data: Data(repeating: 0x01, count: AppUITestConstants.covCoreShortBytesLength),
                    blurRadiusPx: AppUITestConstants.covCoreAssetBlurRadius
                )
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await store.storeBackdropImage(
                    data: Data(repeating: 0x5A, count: 64),
                    blurRadiusPx: AppUITestConstants.covCoreAssetBlurRadius
                )
            }
            var corruptPNG = Data(CoreConstants.wallpaperPNGMagicBytes)
            corruptPNG.append(Data(repeating: 0xFF, count: 64))
            await #expect(throws: SmartDesktopError.self) {
                _ = try await store.storeBackdropImage(
                    data: corruptPNG,
                    blurRadiusPx: AppUITestConstants.covCoreAssetBlurRadius
                )
            }
            var fakeHEIC = Data([0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70, 0x68, 0x65, 0x69, 0x63])
            fakeHEIC.append(Data(repeating: 0x00, count: 64))
            await #expect(throws: SmartDesktopError.self) {
                _ = try await store.storeBackdropImage(data: fakeHEIC, blurRadiusPx: 8)
            }
            let pngData = try CoverageCoreSupport.makePNGData(red: 220, green: 60, blue: 40)
            let jpegData = try CoverageCoreSupport.makeJPEGData()
            let zeroBlur = try await store.storeBackdropImage(
                data: pngData,
                blurRadiusPx: AppUITestConstants.covCoreAssetZeroBlurRadius
            )
            let maxBlur = try await store.storeBackdropImage(
                data: jpegData,
                blurRadiusPx: AppUITestConstants.covCoreAssetOverMaxBlurRadius
            )
            let nanBlur = try await store.storeBackdropImage(data: pngData, blurRadiusPx: .nan)
            let negBlur = try await store.storeBackdropImage(
                data: pngData,
                blurRadiusPx: AppUITestConstants.covCoreAssetNegativeBlurRadius
            )
            #expect(zeroBlur.assetRef.contains("_b0."))
            #expect(maxBlur.assetRef.contains("_b40."))
            #expect(nanBlur.avgLuminance >= 0.0)
            #expect(negBlur.assetRef.contains("_b0."))
            await #expect(throws: SmartDesktopError.self) {
                _ = try await store.reblurBackdropAsset(
                    assetRef: AppUITestConstants.covCoreAssetInvalidRef,
                    blurRadiusPx: AppUITestConstants.covCoreAssetBlurRadius
                )
            }
            await #expect(throws: SmartDesktopError.self) {
                _ = try await store.reblurBackdropAsset(
                    assetRef: AppUITestConstants.covCoreAssetMissingRef,
                    blurRadiusPx: AppUITestConstants.covCoreAssetBlurRadius
                )
            }
            let rawHash = WidgetAssetStore.extractRawHash(from: zeroBlur.assetRef)
            let rawPath = tempRoot.appendingPathComponent(".raw-\(rawHash).png")
            try? FileManager.default.removeItem(at: rawPath)
            let reblurredWithoutRaw = try await store.reblurBackdropAsset(
                assetRef: zeroBlur.assetRef,
                blurRadiusPx: AppUITestConstants.covCoreAssetBlurRadius
            )
            #expect(reblurredWithoutRaw.assetRef.contains("_b12."))
            try Data("keep".utf8).write(to: tempRoot.appendingPathComponent("unrelated.txt"))
            let removed = await store.pruneOrphanAssets(referencedAssetRefs: [reblurredWithoutRaw.assetRef])
            #expect(removed >= 1)
            #expect(FileManager.default.fileExists(atPath: tempRoot.appendingPathComponent("unrelated.txt").path))
        }

        /// 验证 WidgetAssetStore 的本地选图分支与方案包资产导出/导入安全校验逻辑。
        @Test("WidgetAssetStore covers local picker errors and preset asset export/import validation")
        func widgetAssetStorePickerAndPresets() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let cancelStore = WidgetAssetStore(storageDirectory: tempRoot, localFilePicker: { nil })
            #expect(try await cancelStore.pickLocalBackdropImage(blurRadiusPx: 8) == nil)
            let dirStore = WidgetAssetStore(storageDirectory: tempRoot, localFilePicker: { tempRoot })
            await #expect(throws: SmartDesktopError.self) {
                _ = try await dirStore.pickLocalBackdropImage(blurRadiusPx: 8)
            }
            let missingFile = tempRoot.appendingPathComponent("missing-pick.png")
            let missingStore = WidgetAssetStore(storageDirectory: tempRoot, localFilePicker: { missingFile })
            await #expect(throws: SmartDesktopError.self) {
                _ = try await missingStore.pickLocalBackdropImage(blurRadiusPx: 8)
            }
            let validFile = tempRoot.appendingPathComponent("picked.png")
            let pngData = try CoverageCoreSupport.makePNGData()
            try pngData.write(to: validFile)
            let validStore = WidgetAssetStore(storageDirectory: tempRoot, localFilePicker: { validFile })
            let picked = try await validStore.pickLocalBackdropImage(blurRadiusPx: 10)
            #expect(picked != nil)
            if let assetRef = picked?.assetRef {
                let exported = await validStore.readAssetForPresetExport(assetRef: assetRef)
                #expect(exported != nil)
                #expect(exported?.rawFilename != nil)
            }
            #expect(await validStore.readAssetForPresetExport(assetRef: AppUITestConstants.covCoreAssetInvalidRef) == nil)
            #expect(WidgetAssetStore.detectRasterMimeType(for: Data([0x01, 0x02])) == nil)
            #expect(WidgetAssetStore.detectRasterMimeType(for: pngData) == CoreConstants.wallpaperPNGMimeType)
            let jpegData = try CoverageCoreSupport.makeJPEGData()
            #expect(WidgetAssetStore.detectRasterMimeType(for: jpegData) == CoreConstants.wallpaperJPEGMimeType)
            await #expect(throws: SmartDesktopError.self) {
                try await validStore.importValidatedPresetAsset(
                    assetRef: AppUITestConstants.covCoreAssetInvalidRef,
                    data: pngData,
                    mimeType: CoreConstants.wallpaperPNGMimeType
                )
            }
            await #expect(throws: SmartDesktopError.self) {
                try await validStore.importValidatedPresetAsset(
                    assetRef: AppUITestConstants.covCoreAssetMissingRef,
                    data: pngData,
                    mimeType: CoreConstants.wallpaperPNGMimeType,
                    rawFilename: "invalid-raw-name.png",
                    rawData: pngData
                )
            }
            try await validStore.importValidatedPresetAsset(
                assetRef: AppUITestConstants.covCoreAssetMissingRef,
                data: pngData,
                mimeType: CoreConstants.wallpaperPNGMimeType,
                rawFilename: ".raw-0123456789abcdef.png",
                rawData: pngData
            )
            #expect(FileManager.default.fileExists(atPath: tempRoot.appendingPathComponent(AppUITestConstants.covCoreAssetMissingRef).path))
        }

        /// 验证 DesktopWallpaperManager 失败孤儿清理、配额裁剪、非常规文件拒绝与上一张恢复异常。
        @Test("DesktopWallpaperManager covers apply failures, quota pruning, invalid paths, and restore errors")
        func desktopWallpaperManagerErrorAndPruningPaths() async throws {
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let origWall = tempRoot.appendingPathComponent("original.png")
            let pngBytes = try CoverageCoreSupport.makePNGData()
            try pngBytes.write(to: origWall)
            let validated = ValidatedWallpaperImage(data: pngBytes, format: .png)
            let failingManager = DesktopWallpaperManager(
                storageDirectory: tempRoot,
                maxRetainedCount: AppUITestConstants.covCoreWallpaperMaxRetained,
                currentURLProvider: { origWall },
                applyURLHandler: { _ in
                    throw NSError(
                        domain: AppUITestConstants.covCoreUnknownErrorDomain,
                        code: AppUITestConstants.covCoreUnknownErrorCode
                    )
                },
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            await #expect(throws: SmartDesktopError.self) {
                _ = try await failingManager.applyGeneratedWallpaper(validated)
            }
            let leftover = try FileManager.default.contentsOfDirectory(atPath: tempRoot.path)
                .filter { $0.hasPrefix(AppConstants.wallpaperFileNamePrefix) }
            #expect(leftover.isEmpty)
            let manager = DesktopWallpaperManager(
                storageDirectory: tempRoot,
                maxRetainedCount: AppUITestConstants.covCoreWallpaperMaxRetained,
                currentURLProvider: { origWall },
                applyURLHandler: { _ in },
                clock: PresetFixedClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
            )
            #expect(try await manager.restorePreviousWallpaper() == nil)
            #expect(await manager.hasPreviousWallpaper() == false)
            await #expect(throws: SmartDesktopError.self) {
                try await manager.applyWallpaper(atPath: "   ")
            }
            await #expect(throws: SmartDesktopError.self) {
                try await manager.applyWallpaper(atPath: tempRoot.path)
            }
            for _ in 0 ..< AppUITestConstants.covCoreWallpaperSeedCount {
                _ = try await manager.applyGeneratedWallpaper(validated)
            }
            let retained = try FileManager.default.contentsOfDirectory(atPath: tempRoot.path)
                .filter { $0.hasPrefix(AppConstants.wallpaperFileNamePrefix) }
            #expect(retained.count <= AppUITestConstants.covCoreWallpaperMaxRetained + 1)
            #expect(await manager.hasPreviousWallpaper())
            try FileManager.default.removeItem(at: origWall)
            await #expect(throws: SmartDesktopError.self) {
                _ = try await manager.restorePreviousWallpaper()
            }
            let secondWall = tempRoot.appendingPathComponent("second.png")
            try pngBytes.write(to: secondWall)
            try await manager.applyWallpaper(atPath: secondWall.path)
            #expect(await manager.hasPreviousWallpaper() == false)
        }
    }
}

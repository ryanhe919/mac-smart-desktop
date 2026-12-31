// 验证 WidgetAssetStore 魔数体积守卫、CoreImage 降采样预烘焙、重模糊复用缓存、光学提取与孤儿清理。
import CoreGraphics
import Foundation
import ImageIO
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 覆盖受控组件背景图资产存储、预处理光学计算与孤儿回收保护的测试套件。
@Suite
struct WidgetAssetStoreTests {
    /// 验证非法魔数头、过小字节与超过 24 MB 的图像输入均在单一信任边界被拒绝。
    @Test
    func rejectsInvalidMagicTooSmallAndOver24MBPayload() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = WidgetAssetStore(storageDirectory: tempDir)

        await expectInvalidParams {
            _ = try await store.storeBackdropImage(
                data: Data(AppUITestConstants.assetInvalidMagicBytes),
                blurRadiusPx: AppUITestConstants.assetDefaultBlurPx
            )
        }
        await expectInvalidParams {
            _ = try await store.storeBackdropImage(
                data: Data(AppUITestConstants.assetTooSmallBytes),
                blurRadiusPx: AppUITestConstants.assetDefaultBlurPx
            )
        }
        var oversized = Data(repeating: 0x00, count: CoreConstants.widgetAssetMaxBytes + 1)
        oversized.replaceSubrange(0 ..< CoreConstants.wallpaperPNGMagicBytes.count, with: CoreConstants.wallpaperPNGMagicBytes)
        await expectInvalidParams {
            _ = try await store.storeBackdropImage(
                data: oversized,
                blurRadiusPx: AppUITestConstants.assetDefaultBlurPx
            )
        }
    }

    /// 验证大图经 CoreImage 离屏降采样预烘焙至目标长边内，且 reblurBackdropAsset 复用隐藏低清原图缓存。
    @Test
    func downsamplesPrebakesAndReblursUsingRawCache() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = WidgetAssetStore(storageDirectory: tempDir)

        let largePNG = try synthesizePNGData(
            width: AppUITestConstants.assetLargeImageWidth,
            height: AppUITestConstants.assetLargeImageHeight,
            red: AppUITestConstants.assetSaturatedBlueRed,
            green: AppUITestConstants.assetSaturatedBlueGreen,
            blue: AppUITestConstants.assetSaturatedBlueBlue
        )
        let stored = try await store.storeBackdropImage(
            data: largePNG,
            blurRadiusPx: AppUITestConstants.assetDefaultBlurPx
        )
        #expect(WidgetAssetStore.isValidAssetFilename(stored.assetRef))

        let bakedURL = tempDir.appendingPathComponent(stored.assetRef)
        let bakedDimensions = try readImagePixelDimensions(at: bakedURL)
        #expect(max(bakedDimensions.width, bakedDimensions.height) <= AppConstants.widgetAssetTargetMaxEdgePx)

        let rawHash = String(stored.assetRef.prefix(AppConstants.widgetAssetHashHexLength))
        let rawURL = tempDir.appendingPathComponent(
            "\(AppConstants.widgetAssetRawFilePrefix)\(rawHash).\(AppConstants.widgetAssetRawFileExtension)"
        )
        #expect(FileManager.default.fileExists(atPath: rawURL.path))

        try FileManager.default.removeItem(at: bakedURL)
        let reblurred = try await store.reblurBackdropAsset(
            assetRef: stored.assetRef,
            blurRadiusPx: AppUITestConstants.assetReblurTargetPx
        )
        #expect(reblurred.assetRef.hasPrefix(rawHash))
        #expect(reblurred.assetRef.contains(AppUITestConstants.assetReblurTokenSuffix))
        #expect(FileManager.default.fileExists(atPath: tempDir.appendingPathComponent(reblurred.assetRef).path))
        #expect(FileManager.default.fileExists(atPath: rawURL.path))
    }

    /// 验证纯白、纯黑与饱和彩色图像提取出的 dominantColor、avgLuminance 与 p90Luminance 光学精度。
    @Test
    func extractsOpticalMetadataForWhiteBlackAndColoredImages() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = WidgetAssetStore(storageDirectory: tempDir)
        let edge = AppUITestConstants.assetOpticalSampleEdge

        let whitePNG = try synthesizePNGData(width: edge, height: edge, red: 1.0, green: 1.0, blue: 1.0)
        let whiteAsset = try await store.storeBackdropImage(data: whitePNG, blurRadiusPx: 0)
        #expect(whiteAsset.avgLuminance >= AppUITestConstants.assetWhiteMinLuminance)
        #expect(whiteAsset.p90Luminance >= AppUITestConstants.assetWhiteMinLuminance)
        #expect(WidgetAppearanceValidator.isValidHexColor(whiteAsset.dominantColor))
        #expect(whiteAsset.dominantColor == "#FFFFFF")

        let blackPNG = try synthesizePNGData(width: edge, height: edge, red: 0.0, green: 0.0, blue: 0.0)
        let blackAsset = try await store.storeBackdropImage(data: blackPNG, blurRadiusPx: 0)
        #expect(blackAsset.avgLuminance <= AppUITestConstants.assetBlackMaxLuminance)
        #expect(blackAsset.p90Luminance <= AppUITestConstants.assetBlackMaxLuminance)
        #expect(blackAsset.dominantColor == "#000000")

        let bluePNG = try synthesizePNGData(
            width: edge,
            height: edge,
            red: AppUITestConstants.assetSaturatedBlueRed,
            green: AppUITestConstants.assetSaturatedBlueGreen,
            blue: AppUITestConstants.assetSaturatedBlueBlue
        )
        let blueAsset = try await store.storeBackdropImage(data: bluePNG, blurRadiusPx: 0)
        #expect(blueAsset.avgLuminance >= AppUITestConstants.assetColorMinLuminance)
        #expect(blueAsset.avgLuminance <= AppUITestConstants.assetColorMaxLuminance)
        #expect(blueAsset.p90Luminance >= blueAsset.avgLuminance)
        #expect(WidgetAppearanceValidator.isValidHexColor(blueAsset.dominantColor))
        #expect(hasBlueDominance(hex: blueAsset.dominantColor))
    }

    /// 验证 pruneOrphanAssets 保护活跃、归档、默认与撤销栈引用的资产并精准清理无引用孤儿文件与原图缓存。
    @Test
    func prunesOnlyUnreferencedOrphanAssetsWhileProtectingAllLiveScopes() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = WidgetAssetStore(storageDirectory: tempDir)
        let edge = AppUITestConstants.assetOpticalSampleEdge

        let activeAsset = try await store.storeBackdropImage(
            data: synthesizePNGData(width: edge, height: edge, red: 0.9, green: 0.1, blue: 0.1),
            blurRadiusPx: AppUITestConstants.assetDefaultBlurPx
        )
        let archivedAsset = try await store.storeBackdropImage(
            data: synthesizePNGData(width: edge, height: edge, red: 0.1, green: 0.9, blue: 0.1),
            blurRadiusPx: AppUITestConstants.assetDefaultBlurPx
        )
        let defaultAsset = try await store.storeBackdropImage(
            data: synthesizePNGData(width: edge, height: edge, red: 0.1, green: 0.1, blue: 0.9),
            blurRadiusPx: AppUITestConstants.assetDefaultBlurPx
        )
        let undoAsset = try await store.storeBackdropImage(
            data: synthesizePNGData(width: edge, height: edge, red: 0.9, green: 0.9, blue: 0.1),
            blurRadiusPx: AppUITestConstants.assetDefaultBlurPx
        )
        let orphanAsset = try await store.storeBackdropImage(
            data: synthesizePNGData(width: edge, height: edge, red: 0.5, green: 0.2, blue: 0.8),
            blurRadiusPx: AppUITestConstants.assetDefaultBlurPx
        )

        let protectedRefs: Set<String> = [
            activeAsset.assetRef,
            archivedAsset.assetRef,
            defaultAsset.assetRef,
            undoAsset.assetRef,
        ]
        let removed = await store.pruneOrphanAssets(referencedAssetRefs: protectedRefs)
        #expect(removed == AppUITestConstants.assetPruneExpectedRemoved)

        for ref in protectedRefs {
            #expect(FileManager.default.fileExists(atPath: tempDir.appendingPathComponent(ref).path))
        }
        #expect(!FileManager.default.fileExists(atPath: tempDir.appendingPathComponent(orphanAsset.assetRef).path))
        let orphanRawHash = String(orphanAsset.assetRef.prefix(AppConstants.widgetAssetHashHexLength))
        let orphanRawPath = tempDir.appendingPathComponent(
            "\(AppConstants.widgetAssetRawFilePrefix)\(orphanRawHash).\(AppConstants.widgetAssetRawFileExtension)"
        ).path
        #expect(!FileManager.default.fileExists(atPath: orphanRawPath))
    }

    /// 创建测试隔离使用的临时资产存储目录。
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.assetStoreTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 使用 CoreGraphics 与 ImageIO 合成真实单色 sRGB PNG 字节数据。
    private func synthesizePNGData(
        width: Int,
        height: Int,
        red: CGFloat,
        green: CGFloat,
        blue: CGFloat
    ) throws -> Data {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            throw SmartDesktopError.internalError("Failed creating test CGContext")
        }
        context.setFillColor(red: red, green: green, blue: blue, alpha: 1.0)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else {
            throw SmartDesktopError.internalError("Failed creating test CGImage")
        }
        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            AppConstants.widgetAssetPNGUTI as CFString,
            1,
            nil
        ) else {
            throw SmartDesktopError.internalError("Failed creating PNG destination")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw SmartDesktopError.internalError("Failed finalizing PNG data")
        }
        return mutableData as Data
    }

    /// 读取落盘图像文件的实际像素宽高用于断言预降采样上限。
    private func readImagePixelDimensions(at url: URL) throws -> (width: Int, height: Int) {
        let data = try Data(contentsOf: url)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw SmartDesktopError.internalError("Failed reading baked image")
        }
        return (image.width, image.height)
    }

    /// 校验六位十六进制色值的蓝色通道严格大于红色与绿色通道。
    private func hasBlueDominance(hex: String) -> Bool {
        let stripped = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard stripped.count == 6,
              let value = Int(stripped, radix: 16) else {
            return false
        }
        let red = (value >> 16) & 0xFF
        let green = (value >> 8) & 0xFF
        let blue = value & 0xFF
        return blue > red && blue > green
    }

    /// 断言异步闭包抛出 invalidParams 领域错误。
    private func expectInvalidParams(_ body: () async throws -> Void) async {
        do {
            try await body()
            Issue.record("Expected SmartDesktopError.invalidParams")
        } catch let error as SmartDesktopError {
            #expect(error.code == .invalidParams)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}

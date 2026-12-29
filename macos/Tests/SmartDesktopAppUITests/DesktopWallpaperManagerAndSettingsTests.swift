// 验证 DesktopWallpaperManager 隔离落盘配额恢复、OffscreenVisualVerifier 缩略图编码及设置页壁纸交互。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SmartDesktopCore
import Testing
import UniformTypeIdentifiers
@testable import SmartDesktopApp

/// 覆盖原生壁纸安全落盘裁剪恢复、离屏真实壁纸 JPEG 缩放与 SettingsViewModel 开关回滚闭环的测试套件。
@Suite(.serialized)
@MainActor
struct DesktopWallpaperManagerAndSettingsTests {
    /// 验证唯一文件名防缓存冲突、hasPreviousWallpaper 与 restorePreviousWallpaper 闭环及变更回调触发。
    @Test
    func wallpaperManagerUsesUniqueFilenamesRestoresPreviousAndNotifies() async throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let originalURL = dir.appendingPathComponent(AppUITestConstants.wallpaperOriginalFileName)
        try makeValidatedPNG().data.write(to: originalURL)

        let state = IsolatedWallpaperHarness(initialURL: originalURL)
        let manager = makeIsolatedManager(storageDir: dir, state: state)
        #expect(await manager.hasPreviousWallpaper() == false)

        let first = try await manager.applyGeneratedWallpaper(makeValidatedPNG())
        let second = try await manager.applyGeneratedWallpaper(makeValidatedPNG())
        #expect(first.appliedPath != second.appliedPath)
        #expect(first.previousWallpaperPath == originalURL.path)
        #expect(second.previousWallpaperPath == first.appliedPath)
        #expect(await manager.hasPreviousWallpaper())
        #expect(state.notifiedURLs.map(\.path) == [first.appliedPath, second.appliedPath])

        let restoredPath = try await manager.restorePreviousWallpaper()
        #expect(restoredPath == first.appliedPath)
        #expect(state.currentURL?.path == first.appliedPath)
        #expect(state.notifiedURLs.map(\.path) == [first.appliedPath, second.appliedPath, first.appliedPath])
        #expect(await manager.hasPreviousWallpaper() == false)

        await assertActionFailed {
            try await manager.applyWallpaper(atPath: AppUITestConstants.wallpaperMissingTargetPath)
        }
    }

    /// 验证超过十二张自动裁剪最旧文件，且严格保护当前生效壁纸与待恢复上一张壁纸不被误删。
    @Test
    func wallpaperManagerPrunesExcessFilesWhileProtectingCurrentAndPrevious() async throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let seededPaths = try seedManagedWallpapers(
            in: dir,
            count: AppUITestConstants.wallpaperRetentionBatchCount - 1
        )
        let oldestProtectedPath = seededPaths[0]
        let oldestUnprotectedPath = seededPaths[1]

        let state = IsolatedWallpaperHarness(initialURL: URL(fileURLWithPath: oldestProtectedPath))
        let manager = makeIsolatedManager(storageDir: dir, state: state)
        let latest = try await manager.applyGeneratedWallpaper(makeValidatedPNG())
        #expect(FileManager.default.fileExists(atPath: latest.appliedPath))
        #expect(FileManager.default.fileExists(atPath: oldestProtectedPath))
        #expect(!FileManager.default.fileExists(atPath: oldestUnprotectedPath))

        let newer = try await manager.applyGeneratedWallpaper(makeValidatedPNG())
        let remaining = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(FileManager.default.fileExists(atPath: newer.appliedPath))
        #expect(!FileManager.default.fileExists(atPath: oldestProtectedPath))
        #expect(remaining.count == CoreConstants.wallpaperMaxRetainedCount)
    }

    /// 验证 OffscreenVisualVerifier 对超宽真实 PNG 编码出不超过 1280px 的合法 JPEG，且异常数据时回退渐变。
    @Test
    func offscreenVerifierEncodesScaledJPEGAndFallsBackToGradientOnInvalidData() async throws {
        let widePNG = try makeRealPNGData(
            width: AppUITestConstants.wallpaperWideSourceWidth,
            height: AppUITestConstants.wallpaperWideSourceHeight
        )
        let source = try #require(CGImageSourceCreateWithData(widePNG as CFData, nil))
        let jpegData = try #require(
            OffscreenVisualVerifier.encodeWallpaperThumbnailJPEG(from: source, appearance: .dark)
        )
        #expect(Array(jpegData.prefix(AppUITestConstants.wallpaperJPEGMagicBytes.count)) == AppUITestConstants
            .wallpaperJPEGMagicBytes)
        let decoded = try #require(NSBitmapImageRep(data: jpegData))
        #expect(max(decoded.pixelsWide, decoded.pixelsHigh) <= AppConstants.offscreenRealWallpaperMaxPixelSize)

        let validVerifier = OffscreenVisualVerifier(wallpaperImageDataProvider: { widePNG })
        let dataURI = try #require(await validVerifier.loadOffscreenWallpaperDataURI(appearance: .dark))
        #expect(dataURI.hasPrefix(AppConstants.offscreenWallpaperJPEGDataURIPrefix))
        let validScript = await validVerifier.buildOffscreenWallpaperStyleScript(for: .defaultDark)
        #expect(validScript.contains(AppUITestConstants.wallpaperStyleImageMarker))

        let nilVerifier = OffscreenVisualVerifier(wallpaperImageDataProvider: { nil })
        #expect(await nilVerifier.loadOffscreenWallpaperDataURI(appearance: .dark) == nil)
        let nilScript = await nilVerifier.buildOffscreenWallpaperStyleScript(for: .defaultDark)
        #expect(!nilScript.contains(AppUITestConstants.wallpaperStyleImageMarker))
        #expect(nilScript.contains(AppUITestConstants.wallpaperStyleGradientMarker))

        let badVerifier = OffscreenVisualVerifier(
            wallpaperImageDataProvider: { Data(AppUITestConstants.wallpaperCorruptedDataText.utf8) }
        )
        #expect(await badVerifier.loadOffscreenWallpaperDataURI(appearance: .light) == nil)
    }

    /// 验证 SettingsViewModel 切换自动换壁纸开关、覆写云端生图模型及异步恢复上一张壁纸状态更新。
    @Test
    func settingsViewModelUpdatesWallpaperPreferencesAndRestoresPreviousWallpaper() async {
        let permissionStub = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        let viewModel = SettingsViewModel(
            theme: .defaultDark,
            windowMode: .desktop,
            permissionService: permissionStub
        )
        var committed: [UserPreferences] = []
        viewModel.onCommitPreferences = { committed.append($0) }
        var hasPrevious = true
        viewModel.onCheckPreviousWallpaper = { hasPrevious }
        viewModel.onRestorePreviousWallpaper = {
            guard hasPrevious else {
                return false
            }
            hasPrevious = false
            return true
        }

        viewModel.setAutoReplaceWallpaperOnBeautify(false)
        #expect(viewModel.preferences.autoReplaceWallpaperOnBeautify == false)
        viewModel.updateAIPreferences { $0.geminiImageModel = AppUITestConstants.wallpaperCustomGeminiModel }
        #expect(viewModel.preferences.ai.geminiImageModel == AppUITestConstants.wallpaperCustomGeminiModel)
        #expect(committed.count == 2)

        viewModel.refreshWallpaperRestoreState()
        await waitUntil { viewModel.canRestorePreviousWallpaper }
        #expect(viewModel.canRestorePreviousWallpaper)

        viewModel.restorePreviousWallpaper()
        await waitUntil { !viewModel.isRestoringWallpaper && viewModel.wallpaperNotice != nil }
        #expect(viewModel.canRestorePreviousWallpaper == false)
        #expect(viewModel.wallpaperNotice == WallpaperSettingsText.restoredNotice)
    }

    /// 构造使用隔离临时目录与内存闭包的 DesktopWallpaperManager 测试实例。
    private func makeIsolatedManager(storageDir: URL, state: IsolatedWallpaperHarness) -> DesktopWallpaperManager {
        DesktopWallpaperManager(
            storageDirectory: storageDir,
            currentURLProvider: { state.currentURL },
            applyURLHandler: { url in
                state.appliedURLs.append(url)
                state.currentURL = url
            },
            onWallpaperChanged: { appliedURL in state.notifiedURLs.append(appliedURL) },
            clock: FixedWallpaperTestClock()
        )
    }

    /// 在隔离目录按递增修改时间预置指定数量的受控历史壁纸文件并返回路径数组。
    private func seedManagedWallpapers(in dir: URL, count: Int) throws -> [String] {
        let png = try makeValidatedPNG()
        var paths: [String] = []
        for idx in 0 ..< count {
            let fileURL = dir.appendingPathComponent(
                "\(AppConstants.wallpaperFileNamePrefix)seed-\(idx).\(CoreConstants.wallpaperPNGExtension)"
            )
            try png.data.write(to: fileURL)
            let offset = AppUITestConstants.wallpaperProtectedOldAgeSeconds
                + TimeInterval(idx) * AppUITestConstants.wallpaperSeedIntervalSeconds
            let stamp = Date().addingTimeInterval(offset)
            try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: fileURL.path)
            paths.append(fileURL.path)
        }
        return paths
    }

    /// 构造已通过单边界魔数校验的最小 PNG 测试壁纸载体。
    private func makeValidatedPNG() throws -> ValidatedWallpaperImage {
        var bytes = Data(count: AppUITestConstants.wallpaperMinValidBytes)
        bytes.replaceSubrange(
            0 ..< AppUITestConstants.wallpaperPNGMagicBytes.count,
            with: AppUITestConstants.wallpaperPNGMagicBytes
        )
        return try WallpaperImageValidator.validate(bytes)
    }

    /// 在内存中渲染指定尺寸的真实 sRGB PNG 图像字节用于验证缩略图缩放编码。
    private func makeRealPNGData(width: Int, height: Int) throws -> Data {
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let bytesPerRow = width * AppConstants.bytesPerPixelRGBA
        var pixels = [UInt8](repeating: 0x60, count: height * bytesPerRow)
        let context = try #require(
            CGContext(
                data: &pixels,
                width: width,
                height: height,
                bitsPerComponent: AppConstants.bitsPerComponentRGBA,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        let image = try #require(context.makeImage())
        let buffer = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(buffer, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
        return buffer as Data
    }

    /// 创建隔离的壁纸管理测试临时目录。
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.wallpaperTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 轮询主线程异步状态直至目标条件成立或达到上限次数。
    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0 ..< AppUITestConstants.settingsAsyncPollLimit {
            if condition() {
                return
            }
            try? await Task.sleep(nanoseconds: AppUITestConstants.settingsWindowZeroWaitNanos)
        }
    }

    /// 断言给定异步闭包抛出错误码为 actionFailed 的领域错误。
    private func assertActionFailed(_ operation: () async throws -> Void) async {
        do {
            try await operation()
            Issue.record("Expected SmartDesktopError.actionFailed")
        } catch let error as SmartDesktopError {
            #expect(error.code == .actionFailed)
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
    }
}

/// 在主线程保存隔离壁纸管理器回调状态且完全不触碰真实系统桌面的测试载体。
@MainActor
private final class IsolatedWallpaperHarness {
    var currentURL: URL?
    var appliedURLs: [URL] = []
    var notifiedURLs: [URL] = []

    /// 使用初始模拟生效壁纸文件地址初始化隔离载体。
    init(initialURL: URL?) {
        currentURL = initialURL
    }
}

/// 始终返回同一固定时刻以验证唯一文件名防碰撞的确定性测试时钟。
private struct FixedWallpaperTestClock: ClockProtocol {
    /// 返回固定测试时间点。
    func now() -> Date {
        Date(timeIntervalSince1970: AppUITestConstants.wallpaperFixedClockSeconds)
    }
}

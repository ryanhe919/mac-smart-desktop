// 验证壁纸覆盖路径直接采样与 DesktopWallpaperManager 并发串行化、孤儿清理、目录拦截及软链保护。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SmartDesktopCore
import Testing
import UniformTypeIdentifiers
@testable import SmartDesktopApp

/// 覆盖 AppearanceMonitor 指定壁纸直采与 DesktopWallpaperManager 并发可靠性边界的测试套件。
@Suite(.serialized)
@MainActor
struct WallpaperReliabilityAndSamplingTests {
    /// 验证 AppearanceMonitor.sampleCurrentTheme(overrideWallpaperURL:) 直接采样深浅临时 PNG 得出对应色调与亮度。
    @Test
    func appearanceMonitorDirectlySamplesOverrideWallpaperURL() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let darkURL = dir.appendingPathComponent(AppUITestConstants.wallpaperDarkFileName)
        let lightURL = dir.appendingPathComponent(AppUITestConstants.wallpaperLightFileName)
        try makeSolidPNGData(channelValue: AppUITestConstants.wallpaperDarkSolidByte).write(to: darkURL)
        try makeSolidPNGData(channelValue: AppUITestConstants.wallpaperLightSolidByte).write(to: lightURL)

        let monitor = AppearanceMonitor()
        let darkTheme = monitor.sampleCurrentTheme(overrideWallpaperURL: darkURL)
        #expect(darkTheme.wallpaperTone == .dark)
        #expect(darkTheme.wallpaperLuminance < AppUITestConstants.wallpaperDarkMaxLuminance)

        let lightTheme = monitor.sampleCurrentTheme(overrideWallpaperURL: lightURL)
        #expect(lightTheme.wallpaperTone == .light)
        #expect(lightTheme.wallpaperLuminance > AppUITestConstants.wallpaperLightMinLuminance)

        var emitted: [ThemeState] = []
        monitor.onThemeChanged = { emitted.append($0) }
        monitor.refreshAndEmitIfNeeded(overrideWallpaperURL: darkURL)
        monitor.refreshAndEmitIfNeeded(overrideWallpaperURL: lightURL)
        #expect(monitor.currentTheme.wallpaperTone == .light)
        #expect(emitted.last?.wallpaperTone == .light)
    }

    /// 验证 applyURLHandler 抛错时新落盘孤儿文件被立即删除且目录不残留，同时目录路径被 applyWallpaper 拒绝。
    @Test
    func wallpaperManagerCleansOrphanOnApplyErrorAndRejectsDirectoryPath() async throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let state = ReliabilityWallpaperHarness(initialURL: nil, shouldFailApply: true)
        let manager = makeManager(storageDir: dir, state: state)

        await assertActionFailed {
            _ = try await manager.applyGeneratedWallpaper(makeValidatedPNG())
        }
        let leftover = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(leftover.isEmpty)
        #expect(state.notifiedURLs.isEmpty)
        #expect(await manager.hasPreviousWallpaper() == false)

        let okState = ReliabilityWallpaperHarness(initialURL: nil, shouldFailApply: false)
        let okManager = makeManager(storageDir: dir, state: okState)
        await assertActionFailed {
            try await okManager.applyWallpaper(atPath: dir.path)
        }
        #expect(okState.appliedURLs.isEmpty)
        #expect(okState.notifiedURLs.isEmpty)
    }

    /// 验证 applyWallpaper(atPath:) 恢复原壁纸后立即清空过期的 lastPreviousWallpaperPath。
    @Test
    func wallpaperManagerClearsPreviousPathAfterExplicitApplyByPath() async throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let originalURL = dir.appendingPathComponent(AppUITestConstants.wallpaperOriginalFileName)
        try makeValidatedPNG().data.write(to: originalURL)

        let state = ReliabilityWallpaperHarness(initialURL: originalURL, shouldFailApply: false)
        let manager = makeManager(storageDir: dir, state: state)
        _ = try await manager.applyGeneratedWallpaper(makeValidatedPNG())
        _ = try await manager.applyGeneratedWallpaper(makeValidatedPNG())
        #expect(await manager.hasPreviousWallpaper())

        try await manager.applyWallpaper(atPath: originalURL.path)
        #expect(await manager.hasPreviousWallpaper() == false)
        #expect(state.currentURL?.path == originalURL.path)
        #expect(state.notifiedURLs.last?.path == originalURL.path)
    }

    /// 验证并发两次调用 applyGeneratedWallpaper 严格串行落盘且按序记录上一张路径并回调生效 URL。
    @Test
    func wallpaperManagerSerializesConcurrentApplyGeneratedCalls() async throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let originalURL = dir.appendingPathComponent(AppUITestConstants.wallpaperOriginalFileName)
        try makeValidatedPNG().data.write(to: originalURL)

        let state = ReliabilityWallpaperHarness(initialURL: originalURL, shouldFailApply: false)
        let manager = makeManager(storageDir: dir, state: state)
        let imgA = try makeValidatedPNG(fillByte: AppUITestConstants.wallpaperFirstMarkerByte)
        let imgB = try makeValidatedPNG(fillByte: AppUITestConstants.wallpaperSecondMarkerByte)

        async let firstCall = manager.applyGeneratedWallpaper(imgA)
        async let secondCall = manager.applyGeneratedWallpaper(imgB)
        let results = try await [firstCall, secondCall]
        #expect(results[0].appliedPath != results[1].appliedPath)
        #expect(state.appliedURLs.count == 2)
        #expect(state.notifiedURLs == state.appliedURLs)

        let ordered = try state.appliedURLs.map { url in
            try #require(results.first { $0.appliedPath == url.path })
        }
        #expect(ordered[0].previousWallpaperPath == originalURL.path)
        #expect(ordered[1].previousWallpaperPath == ordered[0].appliedPath)
        #expect(FileManager.default.fileExists(atPath: ordered[0].appliedPath))
        #expect(FileManager.default.fileExists(atPath: ordered[1].appliedPath))
        #expect(try await manager.restorePreviousWallpaper() == ordered[0].appliedPath)
    }

    /// 验证经符号链接目录引用的上一张壁纸在配额裁剪时经路径标准化仍受保护不被误删。
    @Test
    func wallpaperManagerProtectsSymlinkAliasedPreviousWallpaperDuringPruning() async throws {
        let parent = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: parent) }
        let storageDir = parent.appendingPathComponent(
            AppUITestConstants.wallpaperStorageSubdirName,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: storageDir, withIntermediateDirectories: true)
        let aliasDir = parent.appendingPathComponent(AppUITestConstants.wallpaperSymlinkDirName)
        try FileManager.default.createSymbolicLink(at: aliasDir, withDestinationURL: storageDir)

        let seeded = try seedWallpapers(
            in: storageDir,
            count: CoreConstants.wallpaperMaxRetainedCount + 1
        )
        let oldestName = URL(fileURLWithPath: seeded[0]).lastPathComponent
        let aliasedOldestURL = aliasDir.appendingPathComponent(oldestName)

        let state = ReliabilityWallpaperHarness(initialURL: aliasedOldestURL, shouldFailApply: false)
        let manager = makeManager(storageDir: storageDir, state: state)
        let applied = try await manager.applyGeneratedWallpaper(makeValidatedPNG())
        #expect(FileManager.default.fileExists(atPath: applied.appliedPath))
        #expect(FileManager.default.fileExists(atPath: seeded[0]))
        #expect(!FileManager.default.fileExists(atPath: seeded[1]))
    }

    /// 构造使用隔离临时目录与内存回调状态载体的 DesktopWallpaperManager 实例。
    private func makeManager(
        storageDir: URL,
        state: ReliabilityWallpaperHarness
    ) -> DesktopWallpaperManager {
        DesktopWallpaperManager(
            storageDirectory: storageDir,
            currentURLProvider: { state.currentURL },
            applyURLHandler: { url in
                if state.shouldFailApply {
                    throw SmartDesktopError.actionFailed(AppUITestConstants.wallpaperApplyFailureMessage)
                }
                state.appliedURLs.append(url)
                state.currentURL = url
            },
            onWallpaperChanged: { appliedURL in state.notifiedURLs.append(appliedURL) },
            clock: ReliabilityFixedClock()
        )
    }

    /// 在目标目录按递增修改时间预置指定张数受控壁纸文件并返回绝对路径列表。
    private func seedWallpapers(in dir: URL, count: Int) throws -> [String] {
        let png = try makeValidatedPNG()
        var paths: [String] = []
        for idx in 0 ..< count {
            let fileURL = dir.appendingPathComponent(
                "\(AppConstants.wallpaperFileNamePrefix)rel-\(idx).\(CoreConstants.wallpaperPNGExtension)"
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

    /// 构造已通过单边界魔数与体积校验的最小合法测试壁纸图像载体。
    private func makeValidatedPNG(fillByte: UInt8 = 0x00) throws -> ValidatedWallpaperImage {
        var bytes = Data(repeating: fillByte, count: AppUITestConstants.wallpaperMinValidBytes)
        bytes.replaceSubrange(
            0 ..< AppUITestConstants.wallpaperPNGMagicBytes.count,
            with: AppUITestConstants.wallpaperPNGMagicBytes
        )
        return try WallpaperImageValidator.validate(bytes)
    }

    /// 渲染指定纯灰通道值的 8 位 sRGB PNG 图像字节用于验证 AppearanceMonitor 直接磁盘采样。
    private func makeSolidPNGData(channelValue: UInt8) throws -> Data {
        let side = AppUITestConstants.wallpaperSamplePNGSidePx
        let bytesPerRow = side * AppConstants.bytesPerPixelRGBA
        var pixels = [UInt8](repeating: channelValue, count: side * bytesPerRow)
        for idx in 0 ..< (side * side) {
            pixels[idx * AppConstants.bytesPerPixelRGBA + 3] = UInt8.max
        }
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: &pixels,
                width: side,
                height: side,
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

    /// 创建隔离的壁纸可靠性与采样测试临时目录。
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.wallpaperTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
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

/// 在主线程记录隔离壁纸管理器应用与变更回调状态并支持失败注入的测试载体。
@MainActor
private final class ReliabilityWallpaperHarness {
    var currentURL: URL?
    var appliedURLs: [URL] = []
    var notifiedURLs: [URL] = []
    let shouldFailApply: Bool

    /// 使用初始生效壁纸地址与可选失败开关初始化隔离载体。
    init(initialURL: URL?, shouldFailApply: Bool) {
        currentURL = initialURL
        self.shouldFailApply = shouldFailApply
    }
}

/// 返回固定时间戳以验证并发请求在同毫秒下仍生成唯一文件名的测试时钟。
private struct ReliabilityFixedClock: ClockProtocol {
    /// 返回固定测试时间点。
    func now() -> Date {
        Date(timeIntervalSince1970: AppUITestConstants.wallpaperFixedClockSeconds)
    }
}

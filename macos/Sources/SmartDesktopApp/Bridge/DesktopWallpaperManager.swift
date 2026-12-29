// 实现受控壁纸目录落盘、唯一文件名防缓存、滚动配额裁剪与系统桌面壁纸替换管理。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore

/// 实现 WallpaperManaging 协议，安全管理生成壁纸落盘、NSWorkspace 应用、十二张配额与一键恢复。
public actor DesktopWallpaperManager: WallpaperManaging {
    private let storageDirectory: URL
    private let maxRetainedCount: Int
    private let currentURLProvider: @MainActor @Sendable () -> URL?
    private let applyURLHandler: @MainActor @Sendable (URL) throws -> Void
    private var onWallpaperChanged: (@MainActor @Sendable (URL) -> Void)?
    private let clock: any ClockProtocol
    private let logger = AppLogger.logger(for: .appearance)
    private var lastPreviousWallpaperPath: String?
    private var operationTail: Task<Void, Never>?

    /// 使用受控落盘目录、最大保留张数、可注入系统壁纸读写闭包与变更回调初始化壁纸管理器。
    public init(
        storageDirectory: URL = DesktopWallpaperManager.defaultStorageDirectory(),
        maxRetainedCount: Int = CoreConstants.wallpaperMaxRetainedCount,
        currentURLProvider: @escaping @MainActor @Sendable () -> URL? =
            DesktopWallpaperManager.defaultCurrentWallpaperURL,
        applyURLHandler: @escaping @MainActor @Sendable (URL) throws -> Void =
            DesktopWallpaperManager.defaultApplyWallpaperURL,
        onWallpaperChanged: (@MainActor @Sendable (URL) -> Void)? = nil,
        clock: any ClockProtocol = SystemClock()
    ) {
        self.storageDirectory = storageDirectory
        self.maxRetainedCount = max(1, maxRetainedCount)
        self.currentURLProvider = currentURLProvider
        self.applyURLHandler = applyURLHandler
        self.onWallpaperChanged = onWallpaperChanged
        self.clock = clock
    }

    /// 返回应用支持目录下用于存储生成壁纸的默认受控目录地址。
    public static func defaultStorageDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent(CoreConstants.applicationSupportDirectoryName, isDirectory: true)
            .appendingPathComponent(CoreConstants.wallpaperDirectoryName, isDirectory: true)
    }

    /// 更新壁纸变更或恢复完成后在主线程接收生效目标文件地址的主题重采样回调。
    public func setOnWallpaperChanged(_ handler: (@MainActor @Sendable (URL) -> Void)?) {
        onWallpaperChanged = handler
    }

    /// 读取当前生效桌面壁纸的本地绝对文件路径。
    public func currentWallpaperPath() async -> String? {
        let provider = currentURLProvider
        return await MainActor.run {
            provider()?.path
        }
    }

    /// 串行执行生成壁纸唯一文件原子落盘、系统应用、失败孤儿清理、配额裁剪与主题刷新。
    public func applyGeneratedWallpaper(_ image: ValidatedWallpaperImage) async throws -> WallpaperApplyResult {
        try await runSerialized {
            try await self.performApplyGeneratedWallpaper(image)
        }
    }

    /// 串行按本地常规文件路径切换或恢复系统桌面壁纸、清空过期回退引用并即时通知重采样。
    public func applyWallpaper(atPath path: String) async throws {
        try await runSerialized {
            try await self.performApplyWallpaper(atPath: path)
        }
    }

    /// 串行恢复最近一次 AI 替换前记录的上一张桌面壁纸并返回被恢复的绝对路径。
    public func restorePreviousWallpaper() async throws -> String? {
        try await runSerialized {
            try await self.performRestorePreviousWallpaper()
        }
    }

    /// 查询当前是否存在可一键恢复且磁盘仍为常规文件的上一张桌面壁纸记录。
    public func hasPreviousWallpaper() async -> Bool {
        guard let previousPath = lastPreviousWallpaperPath, !previousPath.isEmpty else {
            return false
        }
        return isRegularFile(atPath: previousPath)
    }

    /// 将跨异步挂起点的壁纸写入、切换与恢复操作按先来先服务串行排队以消除 Actor 重入竞态。
    private func runSerialized<T: Sendable>(
        _ operation: () async throws -> T
    ) async throws -> T {
        let previous = operationTail
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let currentTail = Task {
            for await _ in stream {}
        }
        operationTail = currentTail
        defer {
            continuation.finish()
            if operationTail == currentTail {
                operationTail = nil
            }
        }
        await previous?.value
        return try await operation()
    }

    /// 执行已串行化的生成壁纸原子落盘、系统设置、失败孤儿文件清理与配额裁剪主流程。
    private func performApplyGeneratedWallpaper(_ image: ValidatedWallpaperImage) async throws -> WallpaperApplyResult {
        try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        let previousPath = await currentWallpaperPath()
        let destinationURL = makeUniqueFileURL(fileExtension: image.fileExtension)
        do {
            try image.data.write(to: destinationURL, options: .atomic)
        } catch {
            throw SmartDesktopError.actionFailed("Failed writing generated wallpaper: \(error.localizedDescription)")
        }
        do {
            try await applyURLOnMain(destinationURL)
        } catch {
            try? FileManager.default.removeItem(at: destinationURL)
            throw error
        }
        if let previousPath, !previousPath.isEmpty,
           normalizedPath(previousPath) != normalizedPath(destinationURL.path) {
            lastPreviousWallpaperPath = previousPath
        }
        pruneExcessWallpapers(protecting: protectedPaths(including: destinationURL.path))
        await notifyWallpaperChanged(appliedURL: destinationURL)
        logger.info("Applied generated desktop wallpaper: \(destinationURL.lastPathComponent, privacy: .public)")
        return WallpaperApplyResult(appliedPath: destinationURL.path, previousWallpaperPath: previousPath)
    }

    /// 执行已串行化的本地常规壁纸路径校验、系统应用、清空旧回退记录与主题刷新通知。
    private func performApplyWallpaper(atPath path: String) async throws {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, isRegularFile(atPath: trimmed) else {
            throw SmartDesktopError.actionFailed("Target wallpaper file does not exist or is not a regular file")
        }
        let targetURL = URL(fileURLWithPath: trimmed)
        try await applyURLOnMain(targetURL)
        lastPreviousWallpaperPath = nil
        await notifyWallpaperChanged(appliedURL: targetURL)
        logger.info("Applied desktop wallpaper from path: \(targetURL.lastPathComponent, privacy: .private)")
    }

    /// 执行已串行化的上一张常规壁纸恢复与主题重采样通知流程。
    private func performRestorePreviousWallpaper() async throws -> String? {
        guard let previousPath = lastPreviousWallpaperPath, !previousPath.isEmpty else {
            return nil
        }
        guard isRegularFile(atPath: previousPath) else {
            lastPreviousWallpaperPath = nil
            throw SmartDesktopError.actionFailed("Previous wallpaper file no longer exists or is not a regular file")
        }
        let previousURL = URL(fileURLWithPath: previousPath)
        try await applyURLOnMain(previousURL)
        lastPreviousWallpaperPath = nil
        await notifyWallpaperChanged(appliedURL: previousURL)
        logger.info("Restored previous desktop wallpaper")
        return previousPath
    }

    /// 校验目标路径存在且指向常规文件而非目录。
    private func isRegularFile(atPath path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && !isDirectory.boolValue
    }

    /// 构造包含毫秒时间戳与随机短标识的唯一壁纸文件路径以彻底绕过 macOS URL 缓存。
    private func makeUniqueFileURL(fileExtension: String) -> URL {
        let shortId = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
            .prefix(AppConstants.wallpaperUUIDPrefixLength)
        let name = "\(AppConstants.wallpaperFileNamePrefix)\(clock.nowTimestampMs())-\(shortId).\(fileExtension)"
        return storageDirectory.appendingPathComponent(name)
    }

    /// 收集当前生效壁纸与待恢复上一张壁纸的规范化路径集合以免配额清理误删。
    private func protectedPaths(including currentPath: String) -> Set<String> {
        var result: Set<String> = [normalizedPath(currentPath)]
        if let previous = lastPreviousWallpaperPath, !previous.isEmpty {
            result.insert(normalizedPath(previous))
        }
        return result
    }

    /// 按修改时间与文件名降序裁剪超出十二张配额的历史生成壁纸并严格保护受保护路径。
    private func pruneExcessWallpapers(protecting protected: Set<String>) {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: storageDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        let managed = sortedManagedWallpaperEntries(from: entries)
        guard managed.count > maxRetainedCount else {
            return
        }
        for entry in managed.dropFirst(maxRetainedCount) {
            let stdPath = normalizedPath(entry.url.path)
            if protected.contains(stdPath) {
                continue
            }
            try? FileManager.default.removeItem(at: entry.url)
        }
    }

    /// 过滤受控目录内的历史生成壁纸文件并按最新到最旧稳定排序。
    private func sortedManagedWallpaperEntries(from entries: [URL]) -> [(url: URL, modifiedAt: Date)] {
        let items: [(url: URL, modifiedAt: Date)] = entries.compactMap { url in
            let fileName = url.lastPathComponent
            let ext = url.pathExtension.lowercased()
            guard fileName.hasPrefix(AppConstants.wallpaperFileNamePrefix),
                  AppConstants.wallpaperAllowedExtensions.contains(ext)
            else {
                return nil
            }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            guard values?.isRegularFile == true else {
                return nil
            }
            return (url, values?.contentModificationDate ?? .distantPast)
        }
        return items.sorted { lhs, rhs in
            if lhs.modifiedAt != rhs.modifiedAt {
                return lhs.modifiedAt > rhs.modifiedAt
            }
            return lhs.url.lastPathComponent > rhs.url.lastPathComponent
        }
    }

    /// 在主线程调用系统桌面壁纸设置处理器并将非领域错误规范化为 actionFailed。
    private func applyURLOnMain(_ url: URL) async throws {
        let handler = applyURLHandler
        try await MainActor.run {
            do {
                try handler(url)
            } catch let error as SmartDesktopError {
                throw error
            } catch {
                throw SmartDesktopError.actionFailed("Failed setting macOS wallpaper: \(error.localizedDescription)")
            }
        }
    }

    /// 在主线程执行壁纸变更后的主题重采样与设置界面状态同步回调并传入生效目标文件地址。
    private func notifyWallpaperChanged(appliedURL: URL) async {
        guard let handler = onWallpaperChanged else {
            return
        }
        await MainActor.run {
            handler(appliedURL)
        }
    }

    /// 解析软链接并返回用于路径去重与保护比对的标准化文件路径字符串。
    private func normalizedPath(_ raw: String) -> String {
        URL(fileURLWithPath: raw).resolvingSymlinksInPath().standardizedFileURL.path
    }

    /// 通过 NSWorkspace 读取当前主屏幕或首个屏幕生效的桌面壁纸文件地址。
    @MainActor
    public static func defaultCurrentWallpaperURL() -> URL? {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            return nil
        }
        return NSWorkspace.shared.desktopImageURL(for: screen)
    }

    /// 通过 NSWorkspace 将目标壁纸文件同步应用至当前所有可用 macOS 显示器屏幕。
    @MainActor
    public static func defaultApplyWallpaperURL(_ url: URL) throws {
        let screens = NSScreen.screens.isEmpty ? [NSScreen.main].compactMap(\.self) : NSScreen.screens
        guard !screens.isEmpty else {
            throw SmartDesktopError.actionFailed("No available macOS screen to apply wallpaper")
        }
        let workspace = NSWorkspace.shared
        for screen in screens {
            let options = workspace.desktopImageOptions(for: screen) ?? [:]
            try workspace.setDesktopImageURL(url, for: screen, options: options)
        }
    }
}

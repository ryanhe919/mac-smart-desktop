// 监听下载目录与系统截图目录变更并按添加时间倒序采集近期文件与截图条目。
import Foundation
import SmartDesktopCore

/// 标识临时收件浮岛扫描目标目录的来源角色类型。
public enum InboxDirectoryRole: Sendable, Equatable {
    case downloads
    case desktopScreenshots
    case customScreenshots
}

/// 基于 FSEvents 实时监听 Downloads 与系统截图目录并输出近期前十条收件条目。
public final class InboxCollector: SignalCollector, @unchecked Sendable {
    public let collectorId: String = CollectorsConstants.collectorIdInbox

    private let directories: [(url: URL, role: InboxDirectoryRole)]
    private let fileSystem: any FileSystemProtocol
    private let clock: any ClockProtocol
    private let lock = NSLock()

    private var emitHandler: (@Sendable (CollectorSignal) -> Void)?
    private var watcher: DirectoryWatcher?
    private var lastEmittedItems: [InboxSignalItem]?
    private var isPaused: Bool = false
    private var isRunning: Bool = false
    private var scanTask: Task<Void, Never>?

    /// 使用可选自定义目录清单、文件系统与时钟依赖初始化临时收件箱采集器。
    public init(
        directories: [(url: URL, role: InboxDirectoryRole)]? = nil,
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        clock: any ClockProtocol = SystemClock()
    ) {
        self.directories = directories ?? Self.defaultMonitoredDirectories()
        self.fileSystem = fileSystem
        self.clock = clock
    }

    /// 返回当前用户默认的下载目录地址 ~/Downloads。
    public static func defaultDownloadsDirectory(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        homeDirectory.appendingPathComponent(CollectorsConstants.downloadsRelativePath, isDirectory: true)
    }

    /// 读取 macOS com.apple.screencapture 偏好并解析实际截图目录，缺省回退至 ~/Desktop。
    public static func defaultScreenshotDirectory(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let custom = UserDefaults(suiteName: CollectorsConstants.screenCaptureDefaultsSuite)?
            .string(forKey: CollectorsConstants.screenCaptureLocationKey)
        return resolveScreenshotDirectory(customLocation: custom, homeDirectory: homeDirectory)
    }

    /// 根据可选自定义路径配置解析最终规范化的系统截图目录地址。
    public static func resolveScreenshotDirectory(
        customLocation: String?,
        homeDirectory: URL
    ) -> URL {
        let desktop = homeDirectory.appendingPathComponent(CollectorsConstants.desktopRelativePath, isDirectory: true)
        guard let raw = customLocation?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return desktop
        }
        let expanded = (raw as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded, isDirectory: true).standardizedFileURL
    }

    /// 构造默认同时监控下载目录与系统截图目录的角色映射列表。
    public static func defaultMonitoredDirectories(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [(url: URL, role: InboxDirectoryRole)] {
        let downloads = defaultDownloadsDirectory(homeDirectory: homeDirectory).standardizedFileURL
        let screenshots = defaultScreenshotDirectory(homeDirectory: homeDirectory).standardizedFileURL
        let desktop = homeDirectory.appendingPathComponent(
            CollectorsConstants.desktopRelativePath,
            isDirectory: true
        ).standardizedFileURL
        var result: [(url: URL, role: InboxDirectoryRole)] = [(downloads, .downloads)]
        if screenshots.path != downloads.path {
            let role: InboxDirectoryRole = screenshots.path == desktop.path
                ? .desktopScreenshots
                : .customScreenshots
            result.append((screenshots, role))
        }
        return result
    }

    /// 根据文件名与所在目录角色判定收件类型，不满足条件的文件返回空值以忽略。
    public static func classifyFile(
        name: String,
        directoryRole: InboxDirectoryRole
    ) -> InboxItemKind? {
        guard !name.isEmpty,
              !name.hasPrefix("."),
              !CollectorsConstants.ignoredInboxFileNames.contains(name) else {
            return nil
        }
        let ext = URL(fileURLWithPath: name).pathExtension.lowercased()
        guard !CollectorsConstants.ignoredInboxExtensions.contains(ext) else {
            return nil
        }
        let isImage = CollectorsConstants.imageFileExtensions.contains(ext)
        let matchesPrefix = matchesScreenshotPrefix(name)
        switch directoryRole {
        case .downloads:
            return (isImage && matchesPrefix) ? .screenshot : .download
        case .desktopScreenshots:
            return (isImage && matchesPrefix) ? .screenshot : nil
        case .customScreenshots:
            return isImage ? .screenshot : nil
        }
    }

    /// 扫描指定目录列表并按添加时间倒序返回最多 maxItems 条收件箱文件信号。
    public static func scanDirectories(
        _ directories: [(url: URL, role: InboxDirectoryRole)],
        fileSystem: any FileSystemProtocol,
        fallbackTimestampMs: Int64,
        maxItems: Int = CollectorsConstants.maxInboxItemsCount
    ) -> [InboxSignalItem] {
        var seenPaths: Set<String> = []
        var items: [InboxSignalItem] = []
        for entry in directories {
            guard fileSystem.directoryExists(atPath: entry.url.path),
                  let children = try? fileSystem.contentsOfDirectory(at: entry.url, includingHidden: false) else {
                continue
            }
            for child in children {
                let standardized = child.standardizedFileURL
                let path = standardized.path
                let name = standardized.lastPathComponent
                guard seenPaths.insert(path).inserted,
                      let kind = classifyFile(name: name, directoryRole: entry.role),
                      let attrs = try? fileSystem.attributes(at: standardized),
                      !attrs.isDirectory,
                      !attrs.isPackage else {
                    continue
                }
                let addedMs = attrs.addedAt.map { SystemClock.timestampMs(from: $0) } ?? fallbackTimestampMs
                let ext = standardized.pathExtension.lowercased()
                items.append(
                    InboxSignalItem(
                        id: stableInboxId(for: path),
                        name: name,
                        path: path,
                        kind: kind,
                        sizeBytes: max(0, attrs.sizeBytes),
                        fileExtension: ext,
                        thumbnailUrl: nil,
                        addedAt: addedMs
                    )
                )
            }
        }
        return items
            .sorted { lhs, rhs in
                if lhs.addedAt != rhs.addedAt {
                    return lhs.addedAt > rhs.addedAt
                }
                return lhs.path < rhs.path
            }
            .prefix(max(0, maxItems))
            .map(\.self)
    }

    /// 启动 1 秒去抖 FSEvents 目录监听并立即执行一次收件箱扫描。
    public func start(emit: @escaping @Sendable (CollectorSignal) -> Void) async {
        lock.withLock {
            emitHandler = emit
            isRunning = true
            lastEmittedItems = nil
        }
        startWatcher()
        await refreshNow()
    }

    /// 停止目录监听流并取消尚未完成的后台扫描任务。
    public func stop() async {
        let resources = lock.withLock { () -> (DirectoryWatcher?, Task<Void, Never>?) in
            isRunning = false
            emitHandler = nil
            lastEmittedItems = nil
            let currentWatcher = watcher
            let currentTask = scanTask
            watcher = nil
            scanTask = nil
            return (currentWatcher, currentTask)
        }
        resources.0?.stop()
        resources.1?.cancel()
    }

    /// 切换采集器暂停状态，暂停期间忽略目录变更与刷新触发。
    public func setPaused(_ paused: Bool) {
        lock.withLock { isPaused = paused }
    }

    /// 立即扫描已配置的下载与截图目录并在列表发生实质变化时发布至事件总线。
    public func refreshNow() async {
        let context = lock.withLock { () -> (emit: (@Sendable (CollectorSignal) -> Void)?, active: Bool) in
            (emitHandler, isRunning && !isPaused)
        }
        guard context.active, let emit = context.emit else {
            return
        }
        let items = Self.scanDirectories(
            directories,
            fileSystem: fileSystem,
            fallbackTimestampMs: clock.nowTimestampMs(),
            maxItems: CollectorsConstants.maxInboxItemsCount
        )
        let shouldEmit = lock.withLock { () -> Bool in
            guard lastEmittedItems != items else {
                return false
            }
            lastEmittedItems = items
            return true
        }
        if shouldEmit {
            emit(.inboxUpdated(items))
        }
    }

    /// 启动监听全部存在目标目录的带去抖目录监视器。
    private func startWatcher() {
        let paths = directories
            .map(\.url.standardizedFileURL.path)
            .filter { fileSystem.directoryExists(atPath: $0) }
        let newWatcher = DirectoryWatcher(
            label: "inbox",
            debounceSeconds: CollectorsConstants.inboxDebounceSeconds,
            ignoredSegments: []
        ) { [weak self] in
            self?.scheduleRefresh()
        }
        let previous = lock.withLock { () -> DirectoryWatcher? in
            let old = watcher
            watcher = newWatcher
            return old
        }
        previous?.stop()
        newWatcher.start(paths: paths)
    }

    /// 取消旧扫描并派发新一轮异步收件箱刷新任务。
    private func scheduleRefresh() {
        let nextTask = Task<Void, Never> { [weak self] in
            await self?.refreshNow()
        }
        let previous = lock.withLock { () -> Task<Void, Never>? in
            let old = scanTask
            scanTask = nextTask
            return old
        }
        previous?.cancel()
    }

    /// 判断文件名是否以常见中英文系统截图命名约定开头。
    private static func matchesScreenshotPrefix(_ name: String) -> Bool {
        let lower = name.lowercased()
        return CollectorsConstants.screenshotNamePrefixes.contains { lower.hasPrefix($0) }
    }

    /// 基于规范化文件路径生成稳定且跨运行一致的收件箱条目标识。
    private static func stableInboxId(for path: String) -> String {
        var hash = CoreConstants.fnvOffsetBasis64
        for byte in path.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* CoreConstants.fnvPrime64
        }
        return "\(CollectorsConstants.inboxIdPrefix)\(String(format: CoreConstants.projectIdHexFormat, hash))"
    }
}

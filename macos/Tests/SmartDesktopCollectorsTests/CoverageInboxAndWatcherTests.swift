// 覆盖 InboxCollector 目录权限异常、截图分类边界与 DirectoryWatcher 过滤、去抖及真实事件回调。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 在本机文件系统上模拟目录枚举失败与属性读取失败的收件箱测试文件系统桩。
private struct FaultyInboxFileSystem: FileSystemProtocol {
    private let base = LocalFileSystem()
    let failDirectoryPaths: Set<String>
    let failAttributePaths: Set<String>
    let clearAddedAtPaths: Set<String>

    /// 委托本机文件系统检查文件是否存在。
    func fileExists(atPath path: String) -> Bool {
        base.fileExists(atPath: path)
    }

    /// 委托本机文件系统检查目录是否存在。
    func directoryExists(atPath path: String) -> Bool {
        base.directoryExists(atPath: path)
    }

    /// 对指定故障目录抛出错误，否则委托本机文件系统列出目录条目。
    func contentsOfDirectory(at url: URL, includingHidden: Bool) throws -> [URL] {
        if failDirectoryPaths.contains(url.standardizedFileURL.path) {
            throw NSError(
                domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
                code: CoverageCollectorTestConstants.sampleFsErrorCode
            )
        }
        return try base.contentsOfDirectory(at: url, includingHidden: includingHidden)
    }

    /// 按配置对特定路径抛出属性异常或清空 addedAt 以覆盖回退时间戳逻辑。
    func attributes(at url: URL) throws -> FileAttributes {
        let path = url.standardizedFileURL.path
        if failAttributePaths.contains(path) {
            throw NSError(
                domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
                code: CoverageCollectorTestConstants.sampleFsErrorCode
            )
        }
        let attrs = try base.attributes(at: url)
        if clearAddedAtPaths.contains(path) {
            return FileAttributes(
                isDirectory: attrs.isDirectory,
                isPackage: attrs.isPackage,
                sizeBytes: attrs.sizeBytes,
                modifiedAt: attrs.modifiedAt,
                addedAt: nil
            )
        }
        return attrs
    }

    /// 委托本机文件系统读取 UTF-8 文本。
    func readUTF8String(at url: URL) throws -> String {
        try base.readUTF8String(at: url)
    }

    /// 委托本机文件系统递归创建目录。
    func createDirectory(at url: URL) throws {
        try base.createDirectory(at: url)
    }
}

/// 线程安全记录 DirectoryWatcher 路径回调与防抖触发次数的计数器。
private final class WatcherCallbackRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var changedPathBatches: [[String]] = []
    private var fireCount: Int = 0

    /// 记录一次底层路径变更回调。
    func recordPaths(_ paths: [String]) {
        lock.withLock { changedPathBatches.append(paths) }
    }

    /// 递增防抖触发次数。
    func recordFire() {
        lock.withLock { fireCount += 1 }
    }

    /// 返回当前已记录的防抖触发总次数与路径批次数。
    func summary() -> (fires: Int, batches: Int) {
        lock.withLock { (fireCount, changedPathBatches.count) }
    }
}

/// 线程安全收集收件箱采集器发出信号事件的容器。
private final class InboxSignalCaptureBox: @unchecked Sendable {
    private let lock = NSLock()
    private var signals: [CollectorSignal] = []

    /// 追加一条采集器信号。
    func append(_ signal: CollectorSignal) {
        lock.withLock { signals.append(signal) }
    }

    /// 返回全部已捕获信号的快照。
    func snapshot() -> [CollectorSignal] {
        lock.withLock { signals }
    }
}

/// 覆盖 InboxCollector 分类规则、故障降级与 DirectoryWatcher 真实事件回调去抖的测试套件。
@Suite
struct CoverageInboxAndWatcherTests {
    /// 验证截图目录路径解析与三种目录角色下隐藏文件、临时扩展名、截图前缀和非图片过滤规则。
    @Test
    func inboxResolveDirectoryAndClassifyFileCoversAllEdgeCases() {
        let fakeHome = URL(fileURLWithPath: "/Users/qa-home", isDirectory: true)
        let fallback = InboxCollector.resolveScreenshotDirectory(customLocation: "   ", homeDirectory: fakeHome)
        #expect(fallback.path == "/Users/qa-home/Desktop")
        let nilFallback = InboxCollector.resolveScreenshotDirectory(customLocation: nil, homeDirectory: fakeHome)
        #expect(nilFallback.path == "/Users/qa-home/Desktop")
        let customAbs = InboxCollector.resolveScreenshotDirectory(customLocation: "/tmp/custom-shots", homeDirectory: fakeHome)
        #expect(customAbs.path == "/tmp/custom-shots")
        let customTilde = InboxCollector.resolveScreenshotDirectory(customLocation: "~/Pictures/Shots", homeDirectory: fakeHome)
        #expect(customTilde.path.hasSuffix("/Pictures/Shots"))

        #expect(InboxCollector.classifyFile(name: "", directoryRole: .downloads) == nil)
        #expect(InboxCollector.classifyFile(name: CoverageCollectorTestConstants.inboxHiddenFileName, directoryRole: .downloads) == nil)
        #expect(InboxCollector.classifyFile(name: ".DS_Store", directoryRole: .downloads) == nil)
        #expect(InboxCollector.classifyFile(name: CollectorsTestConstants.inboxIgnoredPartialName, directoryRole: .downloads) == nil)
        #expect(InboxCollector.classifyFile(name: CollectorsTestConstants.inboxEnglishShotName, directoryRole: .downloads) == .screenshot)
        #expect(InboxCollector.classifyFile(name: CollectorsTestConstants.inboxDownloadPdfName, directoryRole: .downloads) == .download)
        #expect(InboxCollector.classifyFile(name: CollectorsTestConstants.inboxEnglishShotName, directoryRole: .desktopScreenshots) == .screenshot)
        #expect(InboxCollector.classifyFile(name: CollectorsTestConstants.inboxIgnoredDesktopDocName, directoryRole: .desktopScreenshots) == nil)
        #expect(InboxCollector.classifyFile(name: CollectorsTestConstants.inboxCustomShotName, directoryRole: .customScreenshots) == .screenshot)
        #expect(InboxCollector.classifyFile(name: CollectorsTestConstants.inboxDownloadPdfName, directoryRole: .customScreenshots) == nil)
    }

    /// 验证收件箱扫描对缺失目录、不可读目录、属性读取失败、子目录跳过、回退时间戳、同时间戳排序与截断的处理。
    @Test
    func inboxScanHandlesMissingUnreadableDuplicatesTieBreakAndFallbackTimestamp() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageCollectorTestConstants.inboxTempPrefix + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        let brokenDir = root.appendingPathComponent("Broken", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: brokenDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: downloads.appendingPathComponent(CoverageCollectorTestConstants.inboxDirectoryEntryName, isDirectory: true),
            withIntermediateDirectories: true
        )

        let fileA = downloads.appendingPathComponent("a-report.pdf")
        let fileB = downloads.appendingPathComponent("b-report.pdf")
        let brokenAttrFile = downloads.appendingPathComponent("broken-attr.pdf")
        try Data("a".utf8).write(to: fileA)
        try Data("b".utf8).write(to: fileB)
        try Data("c".utf8).write(to: brokenAttrFile)

        let fs = FaultyInboxFileSystem(
            failDirectoryPaths: [brokenDir.standardizedFileURL.path],
            failAttributePaths: [brokenAttrFile.standardizedFileURL.path],
            clearAddedAtPaths: [fileA.standardizedFileURL.path, fileB.standardizedFileURL.path]
        )
        let dirs: [(url: URL, role: InboxDirectoryRole)] = [
            (URL(fileURLWithPath: CoverageCollectorTestConstants.missingRootPath, isDirectory: true), .downloads),
            (brokenDir, .downloads),
            (downloads, .downloads),
            (downloads, .downloads),
        ]
        let items = InboxCollector.scanDirectories(
            dirs,
            fileSystem: fs,
            fallbackTimestampMs: CoverageCollectorTestConstants.clockBaseMs,
            maxItems: 10
        )
        #expect(items.map(\.name) == ["a-report.pdf", "b-report.pdf"])
        #expect(items.allSatisfy { $0.addedAt == CoverageCollectorTestConstants.clockBaseMs })

        let zeroCapped = InboxCollector.scanDirectories(
            dirs,
            fileSystem: fs,
            fallbackTimestampMs: CoverageCollectorTestConstants.clockBaseMs,
            maxItems: 0
        )
        #expect(zeroCapped.isEmpty)
    }

    /// 验证 InboxCollector 暂停、未运行态早退、重复启停以及监听真实目录写入后自动刷新。
    @Test
    func inboxCollectorHandlesPauseRestartAndRealDirectoryEventRefresh() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageCollectorTestConstants.inboxTempPrefix + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        let collector = InboxCollector(
            directories: [(root, .downloads)],
            clock: FixedPluginClock(seconds: CoverageCollectorTestConstants.clockBaseSeconds)
        )
        let box = InboxSignalCaptureBox()

        await collector.refreshNow()
        #expect(box.snapshot().isEmpty)

        await collector.start { box.append($0) }
        await collector.start { box.append($0) }
        #expect(box.snapshot().count == 2)

        collector.setPaused(true)
        try Data("paused-file".utf8).write(to: root.appendingPathComponent("paused.pdf"))
        await collector.refreshNow()
        #expect(box.snapshot().count == 2)

        collector.setPaused(false)
        await collector.refreshNow()
        #expect(box.snapshot().count == 3)
        if case let .inboxUpdated(items) = box.snapshot().last {
            #expect(items.map(\.name) == ["paused.pdf"])
        } else {
            Issue.record("Expected inboxUpdated signal after resume")
        }
        await collector.stop()
        await collector.stop()
    }

    /// 验证 DirectoryWatcher 忽略路径判定、空路径安全早退、真实文件写入去抖回调以及停止后彻底静音。
    @Test
    func directoryWatcherFiltersIgnoredSegmentsDebouncesAndStopsCleanly() async throws {
        #expect(!DirectoryWatcher.containsRelevantPath(["/a/node_modules/pkg.json", "/a/.git"], ignoredSegments: ["node_modules", ".git"]))
        #expect(DirectoryWatcher.containsRelevantPath(["/a/node_modules/x", "/a/src/main.swift"], ignoredSegments: ["node_modules"]))

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(CoverageCollectorTestConstants.watcherTempPrefix + UUID().uuidString, isDirectory: true)
        let ignoredDir = dir.appendingPathComponent("node_modules", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: ignoredDir, withIntermediateDirectories: true)

        let recorder = WatcherCallbackRecorder()
        let watcher = DirectoryWatcher(
            label: "cov-test",
            debounceSeconds: Double(CoverageCollectorTestConstants.watcherDebounceMs) / 1000.0,
            ignoredSegments: ["node_modules"],
            onChangedPaths: { recorder.recordPaths($0) },
            onChange: { recorder.recordFire() }
        )

        watcher.start(paths: [])
        watcher.start(paths: [dir.path, dir.path])

        try Data(CoverageCollectorTestConstants.watcherSampleContent.utf8)
            .write(to: ignoredDir.appendingPathComponent("ignored.js"))
        try Data(CoverageCollectorTestConstants.watcherSampleContent.utf8)
            .write(to: dir.appendingPathComponent(CoverageCollectorTestConstants.watcherSampleFileA))
        try Data(CoverageCollectorTestConstants.watcherSampleContent.utf8)
            .write(to: dir.appendingPathComponent(CoverageCollectorTestConstants.watcherSampleFileB))

        var fired = false
        for _ in 0 ..< CoverageCollectorTestConstants.asyncWaitMaxSteps {
            if recorder.summary().fires >= 1 {
                fired = true
                break
            }
            try? await Task.sleep(nanoseconds: CoverageCollectorTestConstants.asyncWaitStepNs)
        }
        #expect(fired)
        #expect(recorder.summary().batches >= 1)

        watcher.stop()
        let afterStopCount = recorder.summary().fires
        try Data("after-stop".utf8).write(to: dir.appendingPathComponent("after-stop.txt"))
        try? await Task.sleep(nanoseconds: CoverageCollectorTestConstants.watcherWaitNs)
        #expect(recorder.summary().fires == afterStopCount)
    }
}

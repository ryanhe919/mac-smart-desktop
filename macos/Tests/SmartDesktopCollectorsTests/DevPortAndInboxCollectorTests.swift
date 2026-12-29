// 验证 DevPortCollector、InboxCollector、ITerm2Collector 与 SignalBus 的解析、分类、守卫与广播。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 记录调用次数并按参数返回预置标准输出的可注入进程执行测试桩。
private final class MockProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var recordedCalls: [(executable: String, arguments: [String])] = []
    private let handler: @Sendable (String, [String]) -> ProcessOutput

    /// 使用响应闭包初始化可计数进程执行测试桩。
    init(handler: @escaping @Sendable (String, [String]) -> ProcessOutput) {
        self.handler = handler
    }

    /// 返回迄今记录的全部子进程调用总次数。
    var callCount: Int {
        lock.withLock { recordedCalls.count }
    }

    /// 记录调用参数并返回预置子进程输出结果。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        lock.withLock { recordedCalls.append((executablePath, arguments)) }
        return handler(executablePath, arguments)
    }
}

/// 包装真实临时目录文件系统并允许按文件名注入确定性添加时间的文件系统测试桩。
private final class TimedFileSystemWrapper: FileSystemProtocol, @unchecked Sendable {
    private let base = LocalFileSystem()
    private let addedAtByFileName: [String: Date]

    /// 使用文件名到确定性加入时间的映射表初始化文件系统测试桩。
    init(addedAtByFileName: [String: Date]) {
        self.addedAtByFileName = addedAtByFileName
    }

    /// 委托真实文件系统判断条目存在性。
    func fileExists(atPath path: String) -> Bool {
        base.fileExists(atPath: path)
    }

    /// 委托真实文件系统判断目录存在性。
    func directoryExists(atPath path: String) -> Bool {
        base.directoryExists(atPath: path)
    }

    /// 委托真实文件系统列举目录子条目。
    func contentsOfDirectory(at url: URL, includingHidden: Bool) throws -> [URL] {
        try base.contentsOfDirectory(at: url, includingHidden: includingHidden)
    }

    /// 读取真实文件属性并用预置映射覆盖加入时间以实现确定性倒序验证。
    func attributes(at url: URL) throws -> FileAttributes {
        let real = try base.attributes(at: url)
        let overrideDate = addedAtByFileName[url.lastPathComponent] ?? real.addedAt
        return FileAttributes(
            isDirectory: real.isDirectory,
            isPackage: real.isPackage,
            sizeBytes: real.sizeBytes,
            modifiedAt: real.modifiedAt,
            addedAt: overrideDate
        )
    }

    /// 委托真实文件系统读取 UTF-8 文件内容。
    func readUTF8String(at url: URL) throws -> String {
        try base.readUTF8String(at: url)
    }

    /// 委托真实文件系统创建目录。
    func createDirectory(at url: URL) throws {
        try base.createDirectory(at: url)
    }
}

/// 线程安全收集异步采集器发射信号的轻量盒容器。
private final class SignalRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var signals: [CollectorSignal] = []

    /// 追加一条采集器发射的实时信号。
    func append(_ signal: CollectorSignal) {
        lock.withLock { signals.append(signal) }
    }

    /// 返回按发射顺序快照的全部已收集信号。
    func snapshot() -> [CollectorSignal] {
        lock.withLock { signals }
    }
}

/// 覆盖端口雷达、临时收件箱、iTerm2 会话守卫与事件总线广播控制的测试套件。
@Suite
struct DevPortAndInboxCollectorTests {
    /// 验证 DevPortCollector 正确解析 lsof 监听端口、转义空格、去重排序并识别常见开发框架。
    @Test
    func devPortParserExtractsSocketsAndInfersFrameworks() {
        let lsofOutput = """
            p\(CollectorsTestConstants.lsofOllamaPid)
            collama
            n127.0.0.1:\(CollectorsTestConstants.lsofOllamaPort)
            p\(CollectorsTestConstants.lsofVitePid)
            cnode
            n127.0.0.1:\(CollectorsTestConstants.lsofVitePort)
            n[::1]:\(CollectorsTestConstants.lsofVitePort)
            p\(CollectorsTestConstants.lsofUvicornPid)
            cPython\\x20Uvicorn
            n*:\(CollectorsTestConstants.lsofUvicornPort)
            """
        let sockets = DevPortCollector.parseListeningSocketsOutput(lsofOutput)
        #expect(sockets.map(\.port) == [
            CollectorsTestConstants.lsofVitePort,
            CollectorsTestConstants.lsofUvicornPort,
            CollectorsTestConstants.lsofOllamaPort,
        ])
        #expect(sockets[1].processName == "Python Uvicorn")

        #expect(DevPortCollector.inferFramework(processName: "node", port: CollectorsTestConstants.lsofVitePort, cwd: nil) == CollectorsConstants.frameworkNameVite)
        #expect(DevPortCollector.inferFramework(processName: "uvicorn", port: CollectorsTestConstants.lsofUvicornPort, cwd: nil) == CollectorsConstants.frameworkNameUvicorn)
        #expect(DevPortCollector.inferFramework(processName: "ollama", port: CollectorsTestConstants.lsofOllamaPort, cwd: nil) == CollectorsConstants.frameworkNameOllama)
        #expect(DevPortCollector.inferFramework(processName: "node", port: CollectorsTestConstants.lsofNodePort, cwd: nil) == CollectorsConstants.frameworkNameNode)
        #expect(DevPortCollector.inferFramework(processName: "go", port: CollectorsTestConstants.lsofGoPort, cwd: nil) == CollectorsConstants.frameworkNameGo)
        #expect(DevPortCollector.inferFramework(processName: "com.docker.backend", port: CollectorsTestConstants.lsofDockerPort, cwd: nil) == CollectorsConstants.frameworkNameDocker)
    }

    /// 验证 DevPortParser 按最长根目录前缀精确归属嵌套项目并防相似前缀兄弟目录误匹配。
    @Test
    func devPortParserMatchesLongestProjectPrefixSafely() async throws {
        let projects = [
            makeProject(id: CollectorsTestConstants.parentProjectId, name: "monorepo", root: CollectorsTestConstants.parentProjectRoot),
            makeProject(id: CollectorsTestConstants.nestedProjectId, name: "api", root: CollectorsTestConstants.nestedProjectRoot),
            makeProject(id: CollectorsTestConstants.siblingProjectId, name: "monorepo2", root: CollectorsTestConstants.siblingProjectRoot),
        ]

        let nestedMatch = DevPortParser.matchProject(cwd: CollectorsTestConstants.nestedServiceCwd, projects: projects)
        #expect(nestedMatch?.id == CollectorsTestConstants.nestedProjectId)

        let siblingMatch = DevPortParser.matchProject(cwd: CollectorsTestConstants.siblingServiceCwd, projects: projects)
        #expect(siblingMatch?.id == CollectorsTestConstants.siblingProjectId)

        let runner = MockProcessRunner { _, args in
            if args.contains("-iTCP") {
                return ProcessOutput(
                    exitCode: 0,
                    stdout: "p\(CollectorsTestConstants.lsofUvicornPid)\ncuvicorn\n*:\(CollectorsTestConstants.lsofUvicornPort)\nn127.0.0.1:\(CollectorsTestConstants.lsofUvicornPort)\n",
                    stderr: ""
                )
            }
            return ProcessOutput(
                exitCode: 0,
                stdout: "p\(CollectorsTestConstants.lsofUvicornPid)\nn\(CollectorsTestConstants.nestedServiceCwd)\n",
                stderr: ""
            )
        }
        let collector = DevPortCollector(processRunner: runner, initialProjects: projects)
        let scanned = await collector.scanListeningPorts(knownProjects: projects)
        let item = try #require(scanned.first)
        #expect(item.port == CollectorsTestConstants.lsofUvicornPort)
        #expect(item.projectId == CollectorsTestConstants.nestedProjectId)
        #expect(item.framework == CollectorsConstants.frameworkNameUvicorn)
    }

    /// 验证 InboxCollector 在临时下载与自定义截图目录中准确分类中英文截图并按时间倒序截断前 10。
    @Test
    func inboxCollectorClassifiesScreenshotsAndTruncatesTopTenDescending() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CollectorsTestConstants.inboxTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        let downloadsDir = root.appendingPathComponent(CollectorsTestConstants.inboxDownloadsDirName, isDirectory: true)
        let customShotsDir = root.appendingPathComponent(CollectorsTestConstants.inboxCustomShotsDirName, isDirectory: true)
        let desktopDir = root.appendingPathComponent(CollectorsTestConstants.inboxDesktopDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: downloadsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: customShotsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: desktopDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try writeInboxFixtures(downloadsDir: downloadsDir, customShotsDir: customShotsDir, desktopDir: desktopDir)
        let kindScan = InboxCollector.scanDirectories(
            [
                (downloadsDir, .downloads),
                (customShotsDir, .customScreenshots),
                (desktopDir, .desktopScreenshots),
            ],
            fileSystem: LocalFileSystem(),
            fallbackTimestampMs: CollectorsTestConstants.fallbackTimestampMs
        )
        let kindsByName = Dictionary(uniqueKeysWithValues: kindScan.map { ($0.name, $0.kind) })
        #expect(kindsByName[CollectorsTestConstants.inboxEnglishShotName] == .screenshot)
        #expect(kindsByName[CollectorsTestConstants.inboxChineseShotName] == .screenshot)
        #expect(kindsByName[CollectorsTestConstants.inboxCustomShotName] == .screenshot)
        #expect(kindsByName[CollectorsTestConstants.inboxDownloadPdfName] == .download)
        #expect(kindsByName[CollectorsTestConstants.inboxIgnoredPartialName] == nil)
        #expect(kindsByName[CollectorsTestConstants.inboxIgnoredDesktopDocName] == nil)

        try verifyDescendingTopTenTruncation(in: root)
    }

    /// 验证 ITerm2Collector 规范解析会话路径且在 iTerm2 未运行时绝不调用 osascript 子进程。
    @Test
    func iTerm2CollectorParsesPathsAndSkipsScriptWhenNotRunning() async {
        let parsed = ITerm2Collector.parseSessionPathsOutput(
            "\(CollectorsTestConstants.iTermSessionPathA)/\n  relative/ignored\n\(CollectorsTestConstants.iTermSessionPathB)\n\(CollectorsTestConstants.iTermSessionPathA)\n"
        )
        #expect(parsed == Set([CollectorsTestConstants.iTermSessionPathA, CollectorsTestConstants.iTermSessionPathB]))

        let runner = MockProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.iTermSessionPathA)\n", stderr: "")
        }
        let recorder = SignalRecorder()
        let guardedCollector = ITerm2Collector(
            processRunner: runner,
            isITerm2RunningProvider: { false }
        )
        await guardedCollector.start { recorder.append($0) }
        await guardedCollector.refreshNow()
        await guardedCollector.stop()

        #expect(runner.callCount == 0)
        #expect(recorder.snapshot().allSatisfy { $0 == .iTermSessionsUpdated(paths: []) })

        let activeCollector = ITerm2Collector(
            processRunner: runner,
            isITerm2RunningProvider: { true }
        )
        let activeRecorder = SignalRecorder()
        await activeCollector.start { activeRecorder.append($0) }
        await activeCollector.stop()
        #expect(runner.callCount == 1)
        #expect(activeRecorder.snapshot().contains(.iTermSessionsUpdated(paths: [CollectorsTestConstants.iTermSessionPathA])))
    }

    /// 验证 SignalBus 向全部订阅者广播信号，并在暂停期间丢弃信号、恢复后继续投递。
    @Test
    func signalBusBroadcastsToMultipleSubscribersAndHonorsPauseControl() async {
        let bus = SignalBus()
        let streamA = bus.subscribe()
        let streamB = bus.subscribe()
        let firstSignal = CollectorSignal.activeAppChanged(
            bundleId: CollectorsTestConstants.sampleBundleId,
            appName: CollectorsTestConstants.sampleAppName
        )
        let droppedSignal = CollectorSignal.iTermSessionsUpdated(paths: [CollectorsTestConstants.iTermSessionPathA])
        let resumedSignal = CollectorSignal.iTermSessionsUpdated(paths: [CollectorsTestConstants.iTermSessionPathB])

        bus.publish(firstSignal)
        bus.setPaused(true)
        #expect(bus.isPaused == true)
        bus.publish(droppedSignal)
        bus.setPaused(false)
        #expect(bus.isPaused == false)
        bus.publish(resumedSignal)
        bus.finishAll()

        let receivedA = await collectAllSignals(from: streamA)
        let receivedB = await collectAllSignals(from: streamB)
        #expect(receivedA.count == CollectorsTestConstants.busExpectedDeliveredCount)
        #expect(receivedA == [firstSignal, resumedSignal])
        #expect(receivedB == [firstSignal, resumedSignal])
    }

    /// 在模拟的下载、自定义截图与桌面目录中写入中英文截图、文档与应忽略文件。
    private func writeInboxFixtures(downloadsDir: URL, customShotsDir: URL, desktopDir: URL) throws {
        try Data("png".utf8).write(to: downloadsDir.appendingPathComponent(CollectorsTestConstants.inboxEnglishShotName))
        try Data("png".utf8).write(to: desktopDir.appendingPathComponent(CollectorsTestConstants.inboxChineseShotName))
        try Data("webp".utf8).write(to: customShotsDir.appendingPathComponent(CollectorsTestConstants.inboxCustomShotName))
        try Data("pdf".utf8).write(to: downloadsDir.appendingPathComponent(CollectorsTestConstants.inboxDownloadPdfName))
        try Data("tmp".utf8).write(to: downloadsDir.appendingPathComponent(CollectorsTestConstants.inboxIgnoredPartialName))
        try Data("txt".utf8).write(to: desktopDir.appendingPathComponent(CollectorsTestConstants.inboxIgnoredDesktopDocName))
    }

    /// 生成 12 个具确定性递增时间戳的文件并校验扫描结果按加入时间倒序精确截断为前 10 条。
    private func verifyDescendingTopTenTruncation(in root: URL) throws {
        let bulkDir = root.appendingPathComponent("BulkDownloads", isDirectory: true)
        try FileManager.default.createDirectory(at: bulkDir, withIntermediateDirectories: true)
        var addedDates: [String: Date] = [:]
        for index in 1 ... CollectorsTestConstants.inboxOverflowFileCount {
            let name = String(format: "file-%02d.pdf", index)
            try Data("bulk".utf8).write(to: bulkDir.appendingPathComponent(name))
            let seconds = CollectorsTestConstants.inboxBaseTimestampSeconds
                + Double(index) * CollectorsTestConstants.inboxFileStepSeconds
            addedDates[name] = Date(timeIntervalSince1970: seconds)
        }
        let timedFS = TimedFileSystemWrapper(addedAtByFileName: addedDates)
        let scanned = InboxCollector.scanDirectories(
            [(bulkDir, .downloads)],
            fileSystem: timedFS,
            fallbackTimestampMs: CollectorsTestConstants.fallbackTimestampMs
        )
        #expect(scanned.count == CollectorsTestConstants.inboxExpectedTruncatedCount)
        #expect(scanned.first?.name == "file-12.pdf")
        #expect(scanned.last?.name == "file-03.pdf")
        for idx in 1 ..< scanned.count {
            #expect(scanned[idx - 1].addedAt >= scanned[idx].addedAt)
        }
    }

    /// 构造用于端口目录归属匹配测试的最小项目信号条目。
    private func makeProject(id: String, name: String, root: String) -> ProjectSignalItem {
        ProjectSignalItem(
            id: id,
            name: name,
            rootPath: root,
            gitBranch: "main",
            dirtyCount: 0,
            aheadCount: 0,
            lastCommitMsg: nil,
            lastCommitAt: nil,
            lastActiveAt: CollectorsTestConstants.fallbackTimestampMs,
            heatScore: 0.8,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }

    /// 消费指定事件流直至终止并返回收到的全部信号数组。
    private func collectAllSignals(from stream: AsyncStream<CollectorSignal>) async -> [CollectorSignal] {
        var items: [CollectorSignal] = []
        for await item in stream {
            items.append(item)
        }
        return items
    }
}

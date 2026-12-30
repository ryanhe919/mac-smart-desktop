// 验证采集器热度衰减、受控深度二仓库发现、噪声过滤、ps 框架识别与全采集器 diff 去重。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 支持按测试步骤推进时刻的可变采集器时钟桩。
private final class CollectorMutableClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var currentSeconds: TimeInterval

    /// 使用初始秒级时间戳初始化采集器测试时钟。
    init(startSeconds: TimeInterval) {
        currentSeconds = startSeconds
    }

    /// 返回当前模拟时间对应的日期对象。
    func now() -> Date {
        lock.withLock { Date(timeIntervalSince1970: currentSeconds) }
    }

    /// 将模拟时钟向前推进指定秒数。
    func advance(by seconds: TimeInterval) {
        lock.withLock { currentSeconds += seconds }
    }
}

/// 支持动态切换预设响应并计数调用次数的进程执行测试桩。
private final class DynamicProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var handler: @Sendable (String, [String]) -> ProcessOutput

    /// 使用初始响应处理闭包初始化动态进程测试桩。
    init(handler: @escaping @Sendable (String, [String]) -> ProcessOutput) {
        self.handler = handler
    }

    /// 替换后续调用使用的模拟输出处理闭包。
    func setHandler(_ next: @escaping @Sendable (String, [String]) -> ProcessOutput) {
        lock.withLock { handler = next }
    }

    /// 执行当前预置闭包并返回模拟进程输出。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let current = lock.withLock { handler }
        return current(executablePath, arguments)
    }
}

/// 线程安全收集并统计采集器发射信号序列的测试记录器。
private final class CollectorSignalBox: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [CollectorSignal] = []

    /// 追加一条采集器发射的信号事件。
    func append(_ signal: CollectorSignal) {
        lock.withLock { events.append(signal) }
    }

    /// 返回已记录信号的只读快照。
    func snapshot() -> [CollectorSignal] {
        lock.withLock { events }
    }
}

/// 覆盖五类采集器热度衰减、受控深度扫描、mtime 感知、噪声过滤、ps 识别与 diff 去重的测试套件。
@Suite
struct CollectorSensingAndDiffTests {
    /// 验证 ProjectGitParser 热度衰减让沉睡多脏仓库低于近两天活跃干净仓库且单调有界。
    @Test
    func gitParserHeatDecaysDormantDirtyReposAndStaysMonotonicAndClamped() {
        let nowMs = CollectorsTestConstants.sensingNowMs
        let dormant = ProjectGitParser.computeHeatScore(
            lastActiveAtMs: nowMs - CollectorsTestConstants.sensingThirtyDaysMs,
            lastCommitAtMs: nowMs - CollectorsTestConstants.sensingThirtyDaysMs,
            dirtyCount: 10,
            aheadCount: 5,
            nowMs: nowMs
        )
        let recentClean = ProjectGitParser.computeHeatScore(
            lastActiveAtMs: nowMs - CollectorsTestConstants.sensingTwoDaysMs,
            lastCommitAtMs: nowMs - CollectorsTestConstants.sensingTwoDaysMs,
            dirtyCount: 0,
            aheadCount: 0,
            nowMs: nowMs
        )
        #expect(dormant < recentClean)

        let recentMs = nowMs - CollectorsTestConstants.sensingOneHourMs
        let cleanNow = ProjectGitParser.computeHeatScore(
            lastActiveAtMs: recentMs,
            lastCommitAtMs: recentMs,
            dirtyCount: 0,
            aheadCount: 0,
            nowMs: nowMs
        )
        let dirtyNow = ProjectGitParser.computeHeatScore(
            lastActiveAtMs: recentMs,
            lastCommitAtMs: recentMs,
            dirtyCount: 2,
            aheadCount: 1,
            nowMs: nowMs
        )
        let maxNow = ProjectGitParser.computeHeatScore(
            lastActiveAtMs: nowMs,
            lastCommitAtMs: nowMs,
            dirtyCount: 99,
            aheadCount: 99,
            nowMs: nowMs
        )
        #expect(cleanNow < dirtyNow)
        #expect(dormant >= CollectorsConstants.heatMinScore)
        #expect(maxNow <= CollectorsConstants.heatMaxScore)
    }

    /// 验证 ProjectGitCollector 受控深度二发现、命中 .git 停止下钻、跳过忽略目录、mtime 感知与 diff 去重。
    @Test
    func projectGitCollectorDiscoversDepthTwoSamplesRealMtimeAndDeduplicatesEmit() async throws {
        let root = try makeDepthTwoFixtureWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let statusOut = "# branch.head main\n? \(CollectorsTestConstants.depthDirtyRelativePath)\n"
        let logOut = "\(CollectorsTestConstants.sensingStaleCommitSeconds)\(CollectorsConstants.gitLogFieldSeparator)old commit\n"
        let runner = DynamicProcessRunner { _, args in
            let stdout = args.contains("status") ? statusOut : logOut
            return ProcessOutput(exitCode: 0, stdout: stdout, stderr: "", timedOut: false)
        }
        let clock = CollectorMutableClock(startSeconds: CollectorsTestConstants.sensingNowSeconds)
        let collector = ProjectGitCollector(workspaceRoots: [root], processRunner: runner, clock: clock)
        let box = CollectorSignalBox()

        await collector.start { box.append($0) }
        await collector.refreshNow()
        await collector.stop()

        let emitted = box.snapshot()
        #expect(emitted.count == 1)
        guard case let .projectsUpdated(items) = emitted.first else {
            Issue.record("Expected projectsUpdated signal")
            return
        }
        let names = Set(items.map(\.name))
        #expect(names == [CollectorsTestConstants.depthLevel1RepoName, CollectorsTestConstants.depthLevel2RepoName])
        let level1 = try #require(items.first { $0.name == CollectorsTestConstants.depthLevel1RepoName })
        #expect(level1.lastActiveAt >= CollectorsTestConstants.sensingFreshDirtyMs)
    }

    /// 验证 DevPortCollector 与 DevPortParser 过滤系统噪声、项目优先排序、ps 框架识别与 diff 去重。
    @Test
    func devPortFiltersNoisePrioritizesProjectsInfersPsFrameworksAndDeduplicates() async {
        let project = makeKnownProject()
        assertPsFrameworkInference()
        assertProjectPriorityOrdering(project: project)

        let runner = makeDevPortMockRunner(projectRoot: project.rootPath)
        let collector = DevPortCollector(
            processRunner: runner,
            initialProjects: [project],
            pollIntervalSeconds: 60.0
        )
        let box = CollectorSignalBox()
        await collector.start { box.append($0) }
        await collector.refreshNow()
        await collector.stop()

        let emitted = box.snapshot()
        #expect(emitted.count == 1)
        guard case let .portsUpdated(ports) = emitted.first else {
            Issue.record("Expected portsUpdated signal")
            return
        }
        #expect(!ports.contains { $0.processName == CollectorsTestConstants.noiseProcessName })
        #expect(ports.count == 2)
        #expect(ports[0].projectId == project.id)
        #expect(ports[0].framework == CollectorsConstants.frameworkNameStorybook)
        #expect(ports[1].projectId == nil)
        #expect(ports[1].framework == CollectorsConstants.frameworkNameAstro)
    }

    /// 验证 ChromeCollector 输出 diff 去重，并保持未变后台标签 visitedAt 不被覆盖而前台切换刷新。
    @Test
    func chromeCollectorDeduplicatesAndPreservesBackgroundTabVisitedTimestamp() async throws {
        let sep = CollectorsConstants.chromeTabFieldSeparator
        let frontFlag = CollectorsConstants.chromeFrontActiveFlag
        let firstStdout = [
            "\(CollectorsTestConstants.chromeTabBgTitle)\(sep)\(CollectorsTestConstants.chromeTabBgURL)\(sep)\(frontFlag)",
            "\(CollectorsTestConstants.chromeTabFrontTitle)\(sep)\(CollectorsTestConstants.chromeTabFrontURL)\(sep)0",
        ].joined(separator: "\n")
        let switchedStdout = [
            "\(CollectorsTestConstants.chromeTabFrontTitle)\(sep)\(CollectorsTestConstants.chromeTabFrontURL)\(sep)\(frontFlag)",
            "\(CollectorsTestConstants.chromeTabBgTitle)\(sep)\(CollectorsTestConstants.chromeTabBgURL)\(sep)0",
        ].joined(separator: "\n")

        let runner = DynamicProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: firstStdout, stderr: "", timedOut: false)
        }
        let clock = CollectorMutableClock(startSeconds: CollectorsTestConstants.sensingNowSeconds)
        let collector = ChromeCollector(
            processRunner: runner,
            isChromeRunningProvider: { true },
            clock: clock,
            pollIntervalSeconds: 60.0
        )
        let box = CollectorSignalBox()
        await collector.start { box.append($0) }
        clock.advance(by: CollectorsTestConstants.sensingClockAdvanceSeconds)
        await collector.refreshNow()
        #expect(box.snapshot().count == 1)

        runner.setHandler { _, _ in
            ProcessOutput(exitCode: 0, stdout: switchedStdout, stderr: "", timedOut: false)
        }
        await collector.refreshNow()
        await collector.stop()

        let emitted = box.snapshot()
        #expect(emitted.count == 2)
        guard case let .chromeTabsUpdated(tabs) = emitted.last else {
            Issue.record("Expected chromeTabsUpdated signal")
            return
        }
        let bgTab = try #require(tabs.first { $0.url == CollectorsTestConstants.chromeTabBgURL })
        let frontTab = try #require(tabs.first { $0.url == CollectorsTestConstants.chromeTabFrontURL })
        #expect(bgTab.lastVisitedAt == CollectorsTestConstants.sensingChromeInitialMs)
        #expect(frontTab.lastVisitedAt == CollectorsTestConstants.sensingChromeAdvancedMs)
    }

    /// 验证 ITerm2Collector 与 InboxCollector 对未变化输出执行 diff 去重并在变更后重新发射。
    @Test
    func iTerm2AndInboxCollectorsDeduplicateUnchangedOutputsAndEmitOnChange() async throws {
        let iTermRunner = DynamicProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.iTermSessionPathA)\n", stderr: "", timedOut: false)
        }
        let iTerm = ITerm2Collector(
            processRunner: iTermRunner,
            isITerm2RunningProvider: { true },
            pollIntervalSeconds: 60.0
        )
        let iTermBox = CollectorSignalBox()
        await iTerm.start { iTermBox.append($0) }
        await iTerm.refreshNow()
        #expect(iTermBox.snapshot().count == 1)
        iTermRunner.setHandler { _, _ in
            ProcessOutput(exitCode: 0, stdout: "\(CollectorsTestConstants.iTermSessionPathB)\n", stderr: "", timedOut: false)
        }
        await iTerm.refreshNow()
        await iTerm.stop()
        #expect(iTermBox.snapshot().count == 2)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CollectorsTestConstants.inboxTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let inbox = InboxCollector(directories: [(dir, .downloads)])
        let inboxBox = CollectorSignalBox()
        await inbox.start { inboxBox.append($0) }
        await inbox.refreshNow()
        #expect(inboxBox.snapshot().count == 1)
        try "hello".write(to: dir.appendingPathComponent(CollectorsTestConstants.inboxDownloadPdfName), atomically: true, encoding: .utf8)
        await inbox.refreshNow()
        await inbox.stop()
        #expect(inboxBox.snapshot().count == 2)
    }

    /// 构造包含深度一、深度二、子仓库、忽略目录与深度三仓库及真实 mtime 文件的临时工作区。
    private func makeDepthTwoFixtureWorkspace() throws -> URL {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(
            "\(CollectorsTestConstants.depthWorkspacePrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        let level1 = root.appendingPathComponent(CollectorsTestConstants.depthLevel1RepoName, isDirectory: true)
        let subInsideLevel1 = level1.appendingPathComponent(CollectorsTestConstants.depthSubmoduleRepoName, isDirectory: true)
        let level2 = root
            .appendingPathComponent(CollectorsTestConstants.depthGroupDirName, isDirectory: true)
            .appendingPathComponent(CollectorsTestConstants.depthLevel2RepoName, isDirectory: true)
        let ignoredRepo = root
            .appendingPathComponent(CollectorsTestConstants.depthIgnoredDirName, isDirectory: true)
            .appendingPathComponent(CollectorsTestConstants.depthIgnoredRepoName, isDirectory: true)
        let level3 = root
            .appendingPathComponent(CollectorsTestConstants.depthGroupDirName, isDirectory: true)
            .appendingPathComponent(CollectorsTestConstants.depthLevel3DirName, isDirectory: true)
            .appendingPathComponent(CollectorsTestConstants.depthLevel3RepoName, isDirectory: true)

        for repo in [level1, subInsideLevel1, level2, ignoredRepo, level3] {
            try fm.createDirectory(at: repo.appendingPathComponent(".git", isDirectory: true), withIntermediateDirectories: true)
        }
        let indexFile = level1.appendingPathComponent(".git/index")
        try Data("idx".utf8).write(to: indexFile)
        try fm.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: CollectorsTestConstants.sensingFreshIndexSeconds)],
            ofItemAtPath: indexFile.path
        )
        let dirtyFile = level1.appendingPathComponent(CollectorsTestConstants.depthDirtyRelativePath)
        try fm.createDirectory(at: dirtyFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("edit".utf8).write(to: dirtyFile)
        try fm.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: CollectorsTestConstants.sensingFreshDirtySeconds)],
            ofItemAtPath: dirtyFile.path
        )
        return root
    }

    /// 断言 DevPortParser 从各类 ps 完整命令行参数中准确识别主流前后端开发框架。
    private func assertPsFrameworkInference() {
        #expect(DevPortParser.inferFramework(processName: "node", port: 6006, cwd: nil, commandArgs: CollectorsTestConstants.psStorybookArgs) == CollectorsConstants.frameworkNameStorybook)
        #expect(DevPortParser.inferFramework(processName: "node", port: 4321, cwd: nil, commandArgs: CollectorsTestConstants.psAstroArgs) == CollectorsConstants.frameworkNameAstro)
        #expect(DevPortParser.inferFramework(processName: "node", port: 3000, cwd: nil, commandArgs: CollectorsTestConstants.psNuxtArgs) == CollectorsConstants.frameworkNameNuxt)
        #expect(DevPortParser.inferFramework(processName: "python3", port: 8000, cwd: nil, commandArgs: CollectorsTestConstants.psFastAPIArgs) == CollectorsConstants.frameworkNameFastAPI)
        #expect(DevPortParser.inferFramework(processName: "python3", port: 8000, cwd: nil, commandArgs: CollectorsTestConstants.psDjangoArgs) == CollectorsConstants.frameworkNameDjango)
        #expect(DevPortParser.inferFramework(processName: "python3", port: 5000, cwd: nil, commandArgs: CollectorsTestConstants.psFlaskArgs) == CollectorsConstants.frameworkNameFlask)
        #expect(DevPortParser.inferFramework(processName: "ruby", port: 3000, cwd: nil, commandArgs: CollectorsTestConstants.psRailsArgs) == CollectorsConstants.frameworkNameRails)
        #expect(DevPortParser.inferFramework(processName: "rust", port: 8080, cwd: nil, commandArgs: CollectorsTestConstants.psCargoArgs) == CollectorsConstants.frameworkNameCargo)
    }

    /// 断言 prioritizeAndLimit 将关联项目端口排在未关联端口之前。
    private func assertProjectPriorityOrdering(project: ProjectSignalItem) {
        let unlinked = DevPortSignalItem(
            port: CollectorsTestConstants.unlinkedLowPort,
            pid: 1,
            processName: "node",
            framework: "Vite",
            url: "http://localhost:3001",
            cwd: nil,
            projectId: nil,
            projectName: nil
        )
        let linked = DevPortSignalItem(
            port: CollectorsTestConstants.linkedHighPort,
            pid: 2,
            processName: "custom",
            framework: nil,
            url: "http://localhost:8888",
            cwd: project.rootPath,
            projectId: project.id,
            projectName: project.name
        )
        let sorted = DevPortParser.prioritizeAndLimit([unlinked, linked])
        #expect(sorted.first?.port == CollectorsTestConstants.linkedHighPort)
    }

    /// 构造同时返回系统噪声、项目关联端口与未关联 Astro 进程的端口测试桩。
    private func makeDevPortMockRunner(projectRoot: String) -> DynamicProcessRunner {
        let listenOut = """
        p\(CollectorsTestConstants.noiseProcessPid)
        c\(CollectorsTestConstants.noiseProcessName)
        n127.0.0.1:\(CollectorsTestConstants.noiseProcessPort)
        p\(CollectorsTestConstants.linkedProcessPid)
        cnode
        n127.0.0.1:\(CollectorsTestConstants.linkedProcessPort)
        p\(CollectorsTestConstants.unlinkedFrameworkPid)
        cnode
        n127.0.0.1:\(CollectorsTestConstants.unlinkedFrameworkPort)
        """
        let cwdOut = """
        p\(CollectorsTestConstants.noiseProcessPid)
        n/System/Library/CoreServices
        p\(CollectorsTestConstants.linkedProcessPid)
        n\(projectRoot)/web
        p\(CollectorsTestConstants.unlinkedFrameworkPid)
        n/tmp/scratch
        """
        let psOut = """
        \(CollectorsTestConstants.linkedProcessPid) \(CollectorsTestConstants.psStorybookArgs)
        \(CollectorsTestConstants.unlinkedFrameworkPid) \(CollectorsTestConstants.psAstroArgs)
        """
        return DynamicProcessRunner { executable, args in
            if executable == CollectorsConstants.psExecutablePath {
                return ProcessOutput(exitCode: 0, stdout: psOut, stderr: "", timedOut: false)
            }
            if args.contains("-iTCP") {
                return ProcessOutput(exitCode: 0, stdout: listenOut, stderr: "", timedOut: false)
            }
            return ProcessOutput(exitCode: 0, stdout: cwdOut, stderr: "", timedOut: false)
        }
    }

    /// 构造用于端口归属验证的已知项目样本。
    private func makeKnownProject() -> ProjectSignalItem {
        ProjectSignalItem(
            id: CollectorsTestConstants.chromeSmartDesktopId,
            name: CollectorsTestConstants.chromeSmartDesktopName,
            rootPath: CollectorsTestConstants.chromeSmartDesktopRoot,
            gitBranch: "main",
            dirtyCount: 0,
            aheadCount: 0,
            lastCommitMsg: nil,
            lastCommitAt: nil,
            lastActiveAt: CollectorsTestConstants.sensingNowMs,
            heatScore: 0.9,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }
}

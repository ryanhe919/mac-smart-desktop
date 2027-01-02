// 覆盖 CollectorCoordinator 全生命周期、动态偏好切换、暂停恢复、刷新调度与 ActiveAppCollector 边界行为。
import AppKit
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 为协调器测试提供可计数且支持按可执行文件与参数返回确定性输出的进程执行桩。
private final class CoordinatorStubProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var invocations: [(String, [String])] = []
    private let handler: @Sendable (String, [String]) -> ProcessOutput

    /// 使用响应构造闭包初始化协调器测试进程桩。
    init(handler: @escaping @Sendable (String, [String]) -> ProcessOutput) {
        self.handler = handler
    }

    /// 记录调用并返回预设的模拟子进程输出。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        lock.withLock { invocations.append((executablePath, arguments)) }
        return handler(executablePath, arguments)
    }

    /// 返回当前已记录的全部进程调用快照。
    func recorded() -> [(String, [String])] {
        lock.withLock { invocations }
    }

    /// 清空已记录的进程调用列表。
    func reset() {
        lock.withLock { invocations.removeAll() }
    }
}

/// 线程安全收集协调器或活跃应用采集器发出的信号事件列表。
private final class CoverageSignalCollectorBox: @unchecked Sendable {
    private let lock = NSLock()
    private var signals: [CollectorSignal] = []

    /// 追加一条采集器事件至内部缓冲。
    func append(_ signal: CollectorSignal) {
        lock.withLock { signals.append(signal) }
    }

    /// 返回已捕获信号的只读快照。
    func snapshot() -> [CollectorSignal] {
        lock.withLock { signals }
    }

    /// 清空已捕获信号缓冲。
    func clear() {
        lock.withLock { signals.removeAll() }
    }
}

/// 仅允许访问系统临时目录的隔离文件系统实现，避免测试触发真实用户受保护目录 TCC 阻塞。
private struct TempOnlyCoordinatorFileSystem: FileSystemProtocol {
    private let local = LocalFileSystem()
    private let allowedRoots: [(exact: String, childPrefix: String)]

    /// 初始化仅放行当前进程临时目录及其符号链接解析路径前缀的隔离文件系统。
    init() {
        let tempDir = FileManager.default.temporaryDirectory
        let candidates = [
            tempDir.standardizedFileURL.path,
            tempDir.resolvingSymlinksInPath().standardizedFileURL.path,
        ]
        var seen: Set<String> = []
        var roots: [(exact: String, childPrefix: String)] = []
        for rawPath in candidates {
            let trimmed = rawPath.hasSuffix(CoverageCollectorTestConstants.pathSeparator)
                ? String(rawPath.dropLast())
                : rawPath
            if seen.insert(trimmed).inserted {
                roots.append((exact: trimmed, childPrefix: trimmed + CoverageCollectorTestConstants.pathSeparator))
            }
        }
        allowedRoots = roots
    }

    /// 仅对临时目录前缀内路径委托本地文件系统判断条目是否存在，外部路径固定返回 false。
    func fileExists(atPath path: String) -> Bool {
        isAllowed(path: path) ? local.fileExists(atPath: path) : false
    }

    /// 仅对临时目录前缀内路径委托本地文件系统判断目录是否存在，外部路径固定返回 false。
    func directoryExists(atPath path: String) -> Bool {
        isAllowed(path: path) ? local.directoryExists(atPath: path) : false
    }

    /// 仅对临时目录前缀内路径枚举子条目，外部受保护路径安全返回空数组。
    func contentsOfDirectory(at url: URL, includingHidden: Bool) throws -> [URL] {
        guard isAllowed(path: url.path) else {
            return []
        }
        return try local.contentsOfDirectory(at: url, includingHidden: includingHidden)
    }

    /// 仅对临时目录前缀内路径读取文件属性，外部路径拒绝访问并抛错。
    func attributes(at url: URL) throws -> FileAttributes {
        guard isAllowed(path: url.path) else {
            throw makeDeniedError()
        }
        return try local.attributes(at: url)
    }

    /// 仅对临时目录前缀内路径读取 UTF-8 文本，外部路径拒绝访问并抛错。
    func readUTF8String(at url: URL) throws -> String {
        guard isAllowed(path: url.path) else {
            throw makeDeniedError()
        }
        return try local.readUTF8String(at: url)
    }

    /// 仅对临时目录前缀内路径创建目录，外部路径拒绝写入并抛错。
    func createDirectory(at url: URL) throws {
        guard isAllowed(path: url.path) else {
            throw makeDeniedError()
        }
        try local.createDirectory(at: url)
    }

    /// 判断标准化后的路径是否位于允许的临时目录前缀边界之内。
    private func isAllowed(path: String) -> Bool {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        return allowedRoots.contains { root in
            normalized == root.exact || normalized.hasPrefix(root.childPrefix)
        }
    }

    /// 构造外部目录拒绝访问时返回的确定性文件系统错误。
    private func makeDeniedError() -> NSError {
        NSError(
            domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
            code: CoverageCollectorTestConstants.sampleFsErrorCode
        )
    }
}

/// 覆盖 CollectorCoordinator 编排控制与 ActiveAppCollector 事件驱动边界的测试套件。
@Suite
struct CoverageCoordinatorAndActiveAppTests {
    /// 验证协调器全开启动、健康快照更新、重复 applyPreferences 幂等、工作区热重载及全部关闭时清空外部信号。
    @Test
    func coordinatorAppliesPreferencesReconcilesReloadsRootsAndStopsCleanly() async throws {
        let workspaceA = try makeGitFixtureWorkspace(
            prefix: CoverageCollectorTestConstants.tempWorkspacePrefixA,
            repoName: CoverageCollectorTestConstants.repoFolderAlpha
        )
        let workspaceB = try makeGitFixtureWorkspace(
            prefix: CoverageCollectorTestConstants.tempWorkspacePrefixB,
            repoName: CoverageCollectorTestConstants.repoFolderBeta
        )
        defer {
            try? FileManager.default.removeItem(at: workspaceA)
            try? FileManager.default.removeItem(at: workspaceB)
        }

        let bus = SignalBus()
        let stream = bus.subscribe()
        let box = CoverageSignalCollectorBox()
        let readerTask = Task {
            for await signal in stream {
                box.append(signal)
            }
        }
        let diagnostics = DiagnosticsRecorder()
        let initialPrefs = makePreferences(roots: [workspaceA.path], allEnabled: true)
        let coordinator = makeCoordinator(bus: bus, prefs: initialPrefs, runner: makeFullCoordinatorRunner(), diagnostics: diagnostics)

        await coordinator.applyPreferences(initialPrefs)
        await coordinator.applyPreferences(initialPrefs)
        assertCollectorHealth(diagnostics, enabled: true, status: .running)

        await coordinator.applyPreferences(makePreferences(roots: [workspaceB.path], allEnabled: true))
        let disabledPrefs = makePreferences(roots: [workspaceB.path], allEnabled: false)
        await coordinator.applyPreferences(disabledPrefs)
        await coordinator.applyPreferences(disabledPrefs)
        assertCollectorHealth(diagnostics, enabled: false, status: .disabled)

        let cleared = await waitUntil {
            let list = box.snapshot()
            return list.contains(.iTermSessionsUpdated(paths: [])) && list.contains(.chromeTabsUpdated([]))
        }
        #expect(cleared)
        await coordinator.stopAll()
        await coordinator.stopAll()
        await readerTask.value
    }

    /// 验证协调器暂停与恢复同步状态到总线与诊断快照、暂停期间拦截手动刷新、恢复后自动刷新并同步已知项目。
    @Test
    func coordinatorPauseResumeRefreshFilteringAndKnownProjects() async throws {
        let workspace = try makeGitFixtureWorkspace(
            prefix: CoverageCollectorTestConstants.tempWorkspacePrefixA,
            repoName: CoverageCollectorTestConstants.repoFolderAlpha
        )
        defer { try? FileManager.default.removeItem(at: workspace) }

        let bus = SignalBus()
        let diagnostics = DiagnosticsRecorder()
        let runner = makeFullCoordinatorRunner()
        let prefs = makePreferences(roots: [workspace.path], allEnabled: true)
        let coordinator = makeCoordinator(bus: bus, prefs: prefs, runner: runner, diagnostics: diagnostics)

        await coordinator.applyPreferences(prefs)
        coordinator.updateKnownProjects([makeSampleProject()])

        await coordinator.setPaused(true)
        #expect(bus.isPaused)
        assertCollectorHealth(diagnostics, enabled: true, status: .paused)

        runner.reset()
        #expect(await coordinator.refreshAllNow(topics: nil).isEmpty)
        #expect(runner.recorded().isEmpty)

        await coordinator.setPaused(false)
        #expect(!bus.isPaused)
        assertCollectorHealth(diagnostics, enabled: true, status: .running)
        #expect(!runner.recorded().isEmpty)

        runner.reset()
        #expect(await coordinator.refreshAllNow(topics: [.portsListening]) == [.portsListening])
        #expect(runner.recorded().contains { $0.0 == CollectorsConstants.lsofExecutablePath })
        #expect(await coordinator.refreshAllNow(topics: [.contextBrief]) == [.contextBrief])
        await coordinator.stopAll()
    }

    /// 验证 scheduledTopics 在不同开关组合下准确计算待刷新主题列表且无诊断记录器时协调器正常工作。
    @Test
    func coordinatorScheduledTopicsMatrixAndNilDiagnosticsSafety() async {
        let allOff = makePreferences(roots: [], allEnabled: false)
        let coordinator = makeCoordinator(
            bus: SignalBus(),
            prefs: allOff,
            runner: makeFullCoordinatorRunner(),
            diagnostics: nil
        )

        #expect(coordinator.scheduledTopics(for: nil).isEmpty)
        #expect(coordinator.scheduledTopics(for: [.contextBrief]).isEmpty)

        var onlyActiveAndITerm = allOff
        onlyActiveAndITerm.enableActiveApp = true
        onlyActiveAndITerm.enableITerm2 = true
        await coordinator.applyPreferences(onlyActiveAndITerm)
        #expect(coordinator.scheduledTopics(for: nil).isEmpty)
        #expect(coordinator.scheduledTopics(for: [.contextBrief]).isEmpty)

        var onlyChrome = allOff
        onlyChrome.enableChrome = true
        await coordinator.applyPreferences(onlyChrome)
        #expect(coordinator.scheduledTopics(for: nil) == [.chromeRecent, .contextBrief])
        #expect(coordinator.scheduledTopics(for: [.projectsRecent, .chromeRecent]) == [.chromeRecent])

        await coordinator.applyPreferences(makePreferences(roots: [], allEnabled: true))
        let fullTopics = coordinator.scheduledTopics(for: nil)
        #expect(fullTopics.count == CoverageCollectorTestConstants.expectedAllTopicsCount)
        #expect(fullTopics == [.projectsRecent, .portsListening, .inboxRecent, .chromeRecent, .contextBrief])
        await coordinator.stopAll()
    }

    /// 验证 ActiveAppCollector 启停幂等、重复 start 替换观察者、暂停屏蔽与非法通知载荷安全忽略。
    @Test
    func activeAppCollectorHandlesNotificationsPauseRestartAndInvalidPayload() async {
        let collector = ActiveAppCollector()
        let box = CoverageSignalCollectorBox()

        await collector.refreshNow()
        #expect(box.snapshot().isEmpty)

        await collector.start { box.append($0) }
        await collector.start { box.append($0) }
        if NSWorkspace.shared.frontmostApplication != nil {
            #expect(box.snapshot().count >= 1)
        }
        box.clear()

        postActivationNotification(payload: CoverageCollectorTestConstants.invalidNotificationPayload)
        #expect(box.snapshot().isEmpty)

        if let sampleApp = NSWorkspace.shared.frontmostApplication ?? NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier != nil }) {
            postActivationNotification(payload: sampleApp)
        }
        await collector.refreshNow()
        let received = box.snapshot()
        if NSWorkspace.shared.frontmostApplication != nil {
            #expect(!received.isEmpty)
            if case let .activeAppChanged(bundleId, appName) = received.first {
                #expect(!bundleId.isEmpty || !appName.isEmpty)
            } else {
                Issue.record("Expected activeAppChanged signal from ActiveAppCollector")
            }
        }

        collector.setPaused(true)
        box.clear()
        postActivationNotification(payload: NSRunningApplication.current)
        await collector.refreshNow()
        #expect(box.snapshot().isEmpty)

        collector.setPaused(false)
        await collector.refreshNow()
        if NSWorkspace.shared.frontmostApplication != nil {
            #expect(box.snapshot().count == 1)
        }

        await collector.stop()
        await collector.stop()
        box.clear()
        postActivationNotification(payload: NSRunningApplication.current)
        await collector.refreshNow()
        #expect(box.snapshot().isEmpty)
    }

    /// 组装带确定性时钟与测试依赖的采集协调器实例。
    private func makeCoordinator(
        bus: SignalBus,
        prefs: UserPreferences,
        runner: CoordinatorStubProcessRunner,
        diagnostics: DiagnosticsRecorder?
    ) -> CollectorCoordinator {
        CollectorCoordinator(
            signalBus: bus,
            initialPreferences: prefs,
            processRunner: runner,
            fileSystem: TempOnlyCoordinatorFileSystem(),
            clock: FixedPluginClock(seconds: CoverageCollectorTestConstants.clockBaseSeconds),
            diagnosticsRecorder: diagnostics
        )
    }

    /// 断言诊断快照中包含全部六个采集器且均满足预期的开关与健康状态。
    private func assertCollectorHealth(
        _ diagnostics: DiagnosticsRecorder,
        enabled: Bool,
        status: CollectorHealthStatus
    ) {
        let collectors = diagnostics.snapshot().collectors
        #expect(collectors.count == CoverageCollectorTestConstants.expectedAllCollectorsCount)
        #expect(collectors.allSatisfy { $0.enabled == enabled && $0.status == status })
    }

    /// 向 NSWorkspace 通知中心投递模拟应用激活通知载荷。
    private func postActivationNotification(payload: Any) {
        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            userInfo: [NSWorkspace.applicationUserInfoKey: payload]
        )
    }

    /// 构造用于验证项目关联同步的样例项目信号条目。
    private func makeSampleProject() -> ProjectSignalItem {
        ProjectSignalItem(
            id: CoverageCollectorTestConstants.sampleProjectId,
            name: CoverageCollectorTestConstants.sampleProjectName,
            rootPath: CoverageCollectorTestConstants.sampleProjectRoot,
            gitBranch: CollectorsTestConstants.gitDefaultBranch,
            dirtyCount: 0,
            aheadCount: 0,
            lastCommitMsg: nil,
            lastCommitAt: CoverageCollectorTestConstants.clockBaseMs,
            lastActiveAt: CoverageCollectorTestConstants.clockBaseMs,
            heatScore: 0.5,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }

    /// 构造模拟六个本地采集器全部外部命令成功返回的进程执行桩。
    private func makeFullCoordinatorRunner() -> CoordinatorStubProcessRunner {
        CoordinatorStubProcessRunner { executablePath, arguments in
            if executablePath == CollectorsConstants.gitExecutablePath {
                let out = arguments.contains("status")
                    ? CoverageCollectorTestConstants.sampleGitStatusOut
                    : CoverageCollectorTestConstants.sampleGitLogOut
                return ProcessOutput(exitCode: 0, stdout: out, stderr: "", timedOut: false)
            }
            if executablePath == CollectorsConstants.lsofExecutablePath {
                let out = arguments.contains("cwd")
                    ? CoverageCollectorTestConstants.sampleLsofCwdOut
                    : CoverageCollectorTestConstants.sampleLsofListenOut
                return ProcessOutput(exitCode: 0, stdout: out, stderr: "", timedOut: false)
            }
            if executablePath == CollectorsConstants.psExecutablePath {
                return ProcessOutput(exitCode: 0, stdout: CoverageCollectorTestConstants.samplePsOut, stderr: "", timedOut: false)
            }
            if executablePath == CollectorsConstants.osascriptExecutablePath {
                let joined = arguments.joined(separator: " ")
                let out = joined.contains("Chrome")
                    ? CoverageCollectorTestConstants.sampleChromeLine
                    : "\(CoverageCollectorTestConstants.sampleITermPath)\n"
                return ProcessOutput(exitCode: 0, stdout: out, stderr: "", timedOut: false)
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: false)
        }
    }

    /// 创建包含单层模拟 Git 仓库目录的临时测试工作区。
    private func makeGitFixtureWorkspace(prefix: String, repoName: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(prefix + UUID().uuidString, isDirectory: true)
        let repo = root.appendingPathComponent(repoName, isDirectory: true)
        let gitDir = repo.appendingPathComponent(".git", isDirectory: true)
        try FileManager.default.createDirectory(at: gitDir, withIntermediateDirectories: true)
        try Data("sample".utf8).write(to: repo.appendingPathComponent("README.md"))
        return root
    }

    /// 构造指定工作区路径与全开或全关采集器开关的用户偏好对象。
    private func makePreferences(roots: [String], allEnabled: Bool) -> UserPreferences {
        UserPreferences(
            workspaceRoots: roots,
            enableProjectGit: allEnabled,
            enableDevPorts: allEnabled,
            enableInbox: allEnabled,
            enableActiveApp: allEnabled,
            enableITerm2: allEnabled,
            enableChrome: allEnabled
        )
    }

    /// 在短超时上限内按固定步长轮询等待异步条件达成。
    private func waitUntil(_ predicate: @escaping @Sendable () -> Bool) async -> Bool {
        for _ in 0 ..< CoverageCollectorTestConstants.asyncWaitMaxSteps {
            if predicate() {
                return true
            }
            try? await Task.sleep(nanoseconds: CoverageCollectorTestConstants.asyncWaitStepNs)
        }
        return predicate()
    }
}

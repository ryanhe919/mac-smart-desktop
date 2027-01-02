// 覆盖 DevPortCollector、DevPortParser、ITerm2Collector 与 ChromeCollector 的异常子进程、超时与边界路径。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 支持按测试阶段动态切换抛错、超时或指定输出的可变本地采集进程桩。
private final class FaultyLocalCollectorRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var handler: @Sendable (String, [String]) throws -> ProcessOutput

    /// 使用初始进程调用处理闭包初始化本地采集测试桩。
    init(handler: @escaping @Sendable (String, [String]) throws -> ProcessOutput) {
        self.handler = handler
    }

    /// 替换后续子进程调用使用的模拟处理闭包。
    func setHandler(_ next: @escaping @Sendable (String, [String]) throws -> ProcessOutput) {
        lock.withLock { handler = next }
    }

    /// 执行当前处理闭包并按需抛出子进程错误或返回预设输出。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let current = lock.withLock { handler }
        return try current(executablePath, arguments)
    }
}

/// 线程安全记录本地采集器发布信号的测试容器。
private final class LocalCollectorSignalBox: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [CollectorSignal] = []

    /// 追加一条采集器发射的信号。
    func append(_ signal: CollectorSignal) {
        lock.withLock { events.append(signal) }
    }

    /// 返回当前已记录信号的只读快照。
    func snapshot() -> [CollectorSignal] {
        lock.withLock { events }
    }
}

/// 覆盖 DevPort、ITerm2 与 Chrome 采集器故障降级、框架全量推断与边界输入的测试套件。
@Suite
struct CoverageLocalCollectorsTests {
    /// 验证 DevPortParser 处理畸形 lsof 与 ps 输出、全量框架推断规则及边界项目路径匹配。
    @Test
    func devPortParserHandlesMalformedOutputsAllFrameworksAndEdgePaths() {
        let malformedLsof = "\npabc\nn*:3000\np100\ncMy\\x20App\nnno-colon\nn*:0\nn*:70000\nn*:abc\nn127.0.0.1:4100 (LISTEN)\n"
        let sockets = DevPortCollector.parseListeningSocketsOutput(malformedLsof)
        #expect(sockets.count == 1)
        #expect(sockets.first == ListeningSocketRecord(pid: 100, processName: "My App", port: 4100))

        let cwdOut = "\nn/orphan\np100\nnrelative/path\nn/Users/dev/app\n"
        #expect(DevPortParser.parseProcessCwdOutput(cwdOut) == [100: "/Users/dev/app"])

        let psOut = "\n   \nnotpid cmd\n100\n200  /usr/bin/python manage.py runserver\n"
        #expect(DevPortParser.parseProcessArgsOutput(psOut) == [200: "/usr/bin/python manage.py runserver"])

        assertAllInferredFrameworks()
        #expect(DevPortParser.matchProject(cwd: nil, projects: []) == nil)
        #expect(DevPortParser.matchProject(cwd: "", projects: []) == nil)
        let rootProject = makeProject(id: "root", name: "root", rootPath: "/")
        #expect(DevPortParser.matchProject(cwd: "/", projects: [rootProject])?.id == "root")
    }

    /// 验证 DevPortCollector 在 lsof 与 ps 超时、非零退出、抛错与无通用进程时的降级与生命周期防护。
    @Test
    func devPortCollectorDegradesOnProcessFailuresAndHonorsPauseRestart() async {
        let runner = FaultyLocalCollectorRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: true)
        }
        let collector = DevPortCollector(processRunner: runner, pollIntervalSeconds: 60)
        #expect(await collector.scanListeningPorts(knownProjects: []).isEmpty)

        runner.setHandler { _, _ in
            throw NSError(
                domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
                code: CoverageCollectorTestConstants.sampleTimeoutErrorCode
            )
        }
        #expect(await collector.scanListeningPorts(knownProjects: []).isEmpty)

        runner.setHandler { path, args in
            if path == CollectorsConstants.lsofExecutablePath, !args.contains("cwd") {
                return ProcessOutput(exitCode: 0, stdout: "p301\ncnode\nn127.0.0.1:4567\np302\ncrust-bin\nn127.0.0.1:4568\n", stderr: "", timedOut: false)
            }
            if path == CollectorsConstants.lsofExecutablePath {
                return ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: true)
            }
            return ProcessOutput(exitCode: 1, stdout: "", stderr: "ps err", timedOut: false)
        }
        let partialItems = await collector.scanListeningPorts(knownProjects: [])
        #expect(partialItems.count == 2)

        runner.setHandler { path, args in
            if path == CollectorsConstants.lsofExecutablePath, !args.contains("cwd") {
                return ProcessOutput(exitCode: 0, stdout: "p301\ncnode\nn127.0.0.1:4567\n", stderr: "", timedOut: false)
            }
            if path == CollectorsConstants.psExecutablePath {
                throw NSError(
                    domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
                    code: CoverageCollectorTestConstants.sampleTimeoutErrorCode
                )
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: false)
        }
        let psThrowItems = await collector.scanListeningPorts(knownProjects: [])
        #expect(psThrowItems.count == 1)

        let box = LocalCollectorSignalBox()
        await collector.refreshNow()
        #expect(box.snapshot().isEmpty)
        await collector.start { box.append($0) }
        await collector.start { box.append($0) }
        collector.setPaused(true)
        await collector.refreshNow()
        collector.setPaused(false)
        await collector.stop()
        await collector.stop()
    }

    /// 验证 ITerm2Collector 在 osascript 超时、非零退出、抛错、相对路径过滤与暂停重启动下的行为。
    @Test
    func iTerm2CollectorDegradesOnScriptErrorsAndHonorsLifecycle() async {
        let parsed = ITerm2Collector.parseSessionPathsOutput("\nrelative/dir\n/Users/dev/a/../b\n")
        #expect(parsed == ["/Users/dev/b"])

        let runner = FaultyLocalCollectorRunner { _, _ in
            ProcessOutput(exitCode: 1, stdout: "", stderr: "not authorized", timedOut: false)
        }
        let collector = ITerm2Collector(
            processRunner: runner,
            isITerm2RunningProvider: { true },
            pollIntervalSeconds: 60
        )
        let box = LocalCollectorSignalBox()

        await collector.refreshNow()
        #expect(box.snapshot().isEmpty)

        await collector.start { box.append($0) }
        await collector.start { box.append($0) }
        #expect(box.snapshot().last == .iTermSessionsUpdated(paths: []))

        runner.setHandler { _, _ in
            ProcessOutput(exitCode: 0, stdout: "/Users/dev/proj\n", stderr: "", timedOut: true)
        }
        await collector.refreshNow()
        #expect(box.snapshot().last == .iTermSessionsUpdated(paths: []))

        runner.setHandler { _, _ in
            throw NSError(
                domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
                code: CoverageCollectorTestConstants.sampleTimeoutErrorCode
            )
        }
        await collector.refreshNow()
        #expect(box.snapshot().last == .iTermSessionsUpdated(paths: []))

        collector.setPaused(true)
        runner.setHandler { _, _ in
            ProcessOutput(exitCode: 0, stdout: "/Users/dev/resumed\n", stderr: "", timedOut: false)
        }
        await collector.refreshNow()
        #expect(box.snapshot().last == .iTermSessionsUpdated(paths: []))

        collector.setPaused(false)
        await collector.refreshNow()
        #expect(box.snapshot().last == .iTermSessionsUpdated(paths: ["/Users/dev/resumed"]))
        await collector.stop()
        await collector.stop()
    }

    /// 验证 ChromeCollector 在异常脚本输出、空域名、切换退出清空访问缓存与暂停重启动下的行为。
    @Test
    func chromeCollectorHandlesMalformedLinesErrorsPauseAndExitReset() async {
        #expect(ChromeCollector.isPrivacyDomain(""))
        let malformed = "no-separator-line\n\t   \n\thttps://example.org/docs\n"
        let parsed = ChromeCollector.parseTabsOutput(
            malformed,
            knownProjects: [],
            nowMs: CoverageCollectorTestConstants.clockBaseMs
        )
        #expect(parsed.count == 1)
        #expect(parsed.first?.title == "example.org")

        let runningState = LockedFlag(initialValue: true)
        let runner = FaultyLocalCollectorRunner { _, _ in
            ProcessOutput(exitCode: 1, stdout: "", stderr: "script error", timedOut: false)
        }
        let collector = ChromeCollector(
            processRunner: runner,
            isChromeRunningProvider: { runningState.get() },
            clock: FixedPluginClock(seconds: CoverageCollectorTestConstants.clockBaseSeconds),
            pollIntervalSeconds: 60
        )
        let box = LocalCollectorSignalBox()

        await collector.refreshNow()
        #expect(box.snapshot().isEmpty)

        await collector.start { box.append($0) }
        await collector.start { box.append($0) }
        #expect(box.snapshot().last == .chromeTabsUpdated([]))

        runner.setHandler { _, _ in
            throw NSError(
                domain: CoverageCollectorTestConstants.sampleTimeoutErrorDomain,
                code: CoverageCollectorTestConstants.sampleTimeoutErrorCode
            )
        }
        await collector.refreshNow()
        #expect(box.snapshot().last == .chromeTabsUpdated([]))

        runner.setHandler { _, _ in
            ProcessOutput(exitCode: 0, stdout: "Docs\thttps://docs.swift.org/guide\t1\n", stderr: "", timedOut: false)
        }
        collector.setPaused(true)
        await collector.refreshNow()
        #expect(box.snapshot().last == .chromeTabsUpdated([]))

        collector.setPaused(false)
        collector.updateKnownProjects([makeProject(id: "p1", name: "swift", rootPath: "/tmp/swift")])
        await collector.refreshNow()
        if case let .chromeTabsUpdated(tabs) = box.snapshot().last {
            #expect(tabs.count == 1)
        } else {
            Issue.record("Expected non-empty chromeTabsUpdated signal")
        }

        runningState.set(false)
        await collector.refreshNow()
        #expect(box.snapshot().last == .chromeTabsUpdated([]))
        await collector.stop()
        await collector.stop()
    }

    /// 逐一验证命令行参数与进程名对应的所有开发框架推断分支。
    private func assertAllInferredFrameworks() {
        #expect(DevPortParser.inferFramework(processName: "node", port: 6006, cwd: nil, commandArgs: "storybook dev") == CollectorsConstants.frameworkNameStorybook)
        #expect(DevPortParser.inferFramework(processName: "node", port: 4321, cwd: nil, commandArgs: "astro dev") == CollectorsConstants.frameworkNameAstro)
        #expect(DevPortParser.inferFramework(processName: "node", port: 3000, cwd: nil, commandArgs: "nuxi dev") == CollectorsConstants.frameworkNameNuxt)
        #expect(DevPortParser.inferFramework(processName: "node", port: 3000, cwd: nil, commandArgs: "next-server") == CollectorsConstants.frameworkNameNextJS)
        #expect(DevPortParser.inferFramework(processName: "node", port: 5173, cwd: nil, commandArgs: "vite") == CollectorsConstants.frameworkNameVite)
        #expect(DevPortParser.inferFramework(processName: "python", port: 8000, cwd: nil, commandArgs: "fastapi dev") == CollectorsConstants.frameworkNameFastAPI)
        #expect(DevPortParser.inferFramework(processName: "python", port: 8000, cwd: nil, commandArgs: "uvicorn app:app") == CollectorsConstants.frameworkNameUvicorn)
        #expect(DevPortParser.inferFramework(processName: "python", port: 8000, cwd: nil, commandArgs: "django") == CollectorsConstants.frameworkNameDjango)
        #expect(DevPortParser.inferFramework(processName: "python", port: 5000, cwd: nil, commandArgs: "flask run") == CollectorsConstants.frameworkNameFlask)
        #expect(DevPortParser.inferFramework(processName: "ruby", port: 3000, cwd: nil, commandArgs: "puma -C config") == CollectorsConstants.frameworkNameRails)
        #expect(DevPortParser.inferFramework(processName: "cargo", port: 8080, cwd: nil, commandArgs: "cargo run") == CollectorsConstants.frameworkNameCargo)
        #expect(DevPortCollector.inferFramework(processName: "node", port: 3000, cwd: "/tmp/next-app") == CollectorsConstants.frameworkNameNextJS)
        #expect(DevPortCollector.inferFramework(processName: "python3", port: 9100, cwd: nil) == CollectorsConstants.frameworkNamePython)
        #expect(DevPortCollector.inferFramework(processName: "swift-server", port: 9101, cwd: nil) == CollectorsConstants.frameworkNameSwift)
        #expect(DevPortCollector.inferFramework(processName: "cargo-watch", port: 9102, cwd: nil) == CollectorsConstants.frameworkNameCargo)
        #expect(DevPortCollector.inferFramework(processName: "go-api", port: 9103, cwd: nil) == CollectorsConstants.frameworkNameGo)
        #expect(DevPortCollector.inferFramework(processName: "custom-daemon", port: 9104, cwd: nil) == nil)
    }

    /// 构造用于本地采集器项目关联测试的最小项目信号对象。
    private func makeProject(id: String, name: String, rootPath: String) -> ProjectSignalItem {
        ProjectSignalItem(
            id: id,
            name: name,
            rootPath: rootPath,
            gitBranch: "main",
            dirtyCount: 0,
            aheadCount: 0,
            lastCommitMsg: nil,
            lastCommitAt: nil,
            lastActiveAt: CoverageCollectorTestConstants.clockBaseMs,
            heatScore: 0.5,
            activePorts: [],
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }
}

/// 为测试闭包提供线程安全可变布尔开关的轻量容器。
private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Bool

    /// 使用初始布尔值初始化线程安全开关。
    init(initialValue: Bool) {
        value = initialValue
    }

    /// 读取当前布尔值。
    func get() -> Bool {
        lock.withLock { value }
    }

    /// 更新当前布尔值。
    func set(_ next: Bool) {
        lock.withLock { value = next }
    }
}

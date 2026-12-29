// 验证 ChromeCollector 隐私域名黑名单、协议拦截、项目归属、12 条去重上限与运行守卫。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 记录调用明细并按预置结果响应的 Chrome 采集子进程测试桩。
private final class ChromeMockProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var recordedExecutables: [String] = []
    private let response: ProcessOutput

    /// 使用预置进程输出结果初始化子进程测试桩。
    init(response: ProcessOutput) {
        self.response = response
    }

    /// 返回迄今记录的全部子进程可执行文件路径列表。
    func executables() -> [String] {
        lock.withLock { recordedExecutables }
    }

    /// 记录调用的可执行文件路径并返回预置输出。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        lock.withLock { recordedExecutables.append(executablePath) }
        return response
    }
}

/// 线程安全收集 ChromeCollector 发射信号的轻量记录容器。
private final class ChromeSignalRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [CollectorSignal] = []

    /// 追加一条采集器发射的实时信号。
    func append(_ signal: CollectorSignal) {
        lock.withLock { items.append(signal) }
    }

    /// 返回按发射顺序快照的全部信号数组。
    func snapshot() -> [CollectorSignal] {
        lock.withLock { items }
    }
}

/// 覆盖 ChromeCollector 纯解析规则、隐私拦截、项目匹配、去重截断与未运行零调用的测试套件。
@Suite
struct ChromeCollectorTests {
    /// 验证隐私域名黑名单准确拦截银行、支付、密码管理器与鉴权子域并放行常见开发域名。
    @Test
    func privacyDomainFilterBlocksSensitiveHostsAndAllowsDeveloperHosts() {
        #expect(ChromeCollector.isPrivacyDomain("") == true)
        for blockedHost in CollectorsTestConstants.chromeBlockedHosts {
            #expect(ChromeCollector.isPrivacyDomain(blockedHost) == true)
        }
        for allowedHost in CollectorsTestConstants.chromeAllowedHosts {
            #expect(ChromeCollector.isPrivacyDomain(allowedHost) == false)
        }
    }

    /// 验证 parseTabsOutput 拦截全部隐私黑名单域名与非 http/https 非法协议链接。
    @Test
    func parseTabsOutputDropsPrivacyDomainsAndNonHTTPSchemes() {
        let sep = CollectorsConstants.chromeTabFieldSeparator
        var lines = CollectorsTestConstants.chromeBlockedHosts.map { host in
            "Sensitive \(host)\(sep)https://\(host)/account/overview"
        }
        lines.append(contentsOf: CollectorsTestConstants.chromeBlockedSchemeURLs.map { url in
            "Illegal Scheme\(sep)\(url)"
        })
        lines.append("MalformedLineWithoutSeparator")
        lines.append("EmptyURL\(sep)   ")
        lines.append("Valid Docs\(sep)\(CollectorsTestConstants.chromeDocsTabURL)")

        let parsed = ChromeCollector.parseTabsOutput(
            lines.joined(separator: "\n"),
            knownProjects: makeKnownProjects(),
            nowMs: CollectorsTestConstants.fallbackTimestampMs
        )
        #expect(parsed.count == 1)
        #expect(parsed.first?.url == CollectorsTestConstants.chromeDocsTabURL)
        #expect(parsed.first?.domain == "docs.swift.org")
    }

    /// 验证 localhost 端口、GitHub/GitLab 仓库路径与技术文档标题三级项目归属及敏感查询串剥离。
    @Test
    func parseTabsOutputCorrelatesLocalhostGitPathsAndDocTitlesToProjects() throws {
        let sep = CollectorsConstants.chromeTabFieldSeparator
        let fallbackSep = CollectorsConstants.chromeTabFallbackSeparator
        let rawOutput = [
            "Local Preview\(sep)\(CollectorsTestConstants.chromeLocalhostTabURL)",
            "API Health\(sep)\(CollectorsTestConstants.chromeLoopbackTabURL)",
            "PR #42\(sep)\(CollectorsTestConstants.chromeGitHubTabURL)",
            "Issue #9\(sep)\(CollectorsTestConstants.chromeGitLabTabURL)",
            "\(CollectorsTestConstants.chromeDocsTabTitle)\(sep)\(CollectorsTestConstants.chromeDocsTabURL)",
            "\(CollectorsTestConstants.chromeUnrelatedTitle)\(fallbackSep)\(CollectorsTestConstants.chromeUnrelatedURL)",
            "\(sep)https://example.org/empty-title",
        ].joined(separator: "\n")

        let tabs = ChromeCollector.parseTabsOutput(
            rawOutput,
            knownProjects: makeKnownProjects(),
            nowMs: CollectorsTestConstants.fallbackTimestampMs
        )
        let byURL = Dictionary(uniqueKeysWithValues: tabs.map { ($0.url, $0) })

        let localTab = try #require(byURL[CollectorsTestConstants.chromeExpectedLocalhostURL])
        #expect(localTab.projectId == CollectorsTestConstants.chromeSmartDesktopId)
        #expect(localTab.id.hasPrefix(CollectorsConstants.chromeTabIdPrefix))

        let loopbackTab = try #require(byURL[CollectorsTestConstants.chromeExpectedLoopbackURL])
        #expect(loopbackTab.projectId == CollectorsTestConstants.chromeTelemetryId)

        let ghTab = try #require(byURL[CollectorsTestConstants.chromeExpectedGitHubURL])
        #expect(ghTab.projectId == CollectorsTestConstants.chromeSmartDesktopId)

        let glTab = try #require(byURL[CollectorsTestConstants.chromeGitLabTabURL])
        #expect(glTab.projectId == CollectorsTestConstants.chromeTelemetryId)

        let docsTab = try #require(byURL[CollectorsTestConstants.chromeDocsTabURL])
        #expect(docsTab.projectId == CollectorsTestConstants.chromeSmartDesktopId)

        let unrelatedTab = try #require(byURL[CollectorsTestConstants.chromeUnrelatedURL])
        #expect(unrelatedTab.projectId == nil)

        let emptyTitleTab = try #require(byURL["https://example.org/empty-title"])
        #expect(emptyTitleTab.title == "example.org")
    }

    /// 验证 parseTabsOutput 剥离查询与片段后稳定去重并严格遵守 12 条上限。
    @Test
    func parseTabsOutputDeduplicatesNormalizedURLsAndEnforcesTwelveTabCap() {
        let sep = CollectorsConstants.chromeTabFieldSeparator
        var lines: [String] = [
            "Guide A\(sep)\(CollectorsTestConstants.chromeDuplicateURLA)",
            "Guide B\(sep)\(CollectorsTestConstants.chromeDuplicateURLB)",
        ]
        for idx in 1 ... CollectorsTestConstants.chromeBulkTabCount {
            lines.append("Page \(idx)\(sep)https://docs.example.org/page-\(idx)?ref=\(idx)")
        }

        let tabs = ChromeCollector.parseTabsOutput(
            lines.joined(separator: "\n"),
            knownProjects: [],
            nowMs: CollectorsTestConstants.fallbackTimestampMs
        )
        #expect(tabs.count == CollectorsTestConstants.chromeExpectedCapCount)
        #expect(tabs.first?.url == CollectorsTestConstants.chromeExpectedDedupURL)
        #expect(Set(tabs.map(\.url)).count == CollectorsTestConstants.chromeExpectedCapCount)
        #expect(Set(tabs.map(\.id)).count == CollectorsTestConstants.chromeExpectedCapCount)
    }

    /// 验证 Chrome 未运行时零 osascript 子进程调用，运行态正常采集且暂停后不再轮询调用。
    @Test
    func chromeCollectorSkipsOsascriptWhenNotRunningAndEmitsTabsWhenRunning() async throws {
        let sep = CollectorsConstants.chromeTabFieldSeparator
        let sampleStdout = "SmartDesktop PR\(sep)\(CollectorsTestConstants.chromeGitHubTabURL)\n"
        let runner = ChromeMockProcessRunner(
            response: ProcessOutput(exitCode: 0, stdout: sampleStdout, stderr: "")
        )
        let stoppedRecorder = ChromeSignalRecorder()
        let idleCollector = ChromeCollector(
            processRunner: runner,
            isChromeRunningProvider: { false },
            initialProjects: makeKnownProjects()
        )
        await idleCollector.start { stoppedRecorder.append($0) }
        await idleCollector.refreshNow()
        await idleCollector.stop()

        #expect(runner.executables().isEmpty)
        #expect(stoppedRecorder.snapshot().allSatisfy { $0 == .chromeTabsUpdated([]) })

        let activeRecorder = ChromeSignalRecorder()
        let activeCollector = ChromeCollector(
            processRunner: runner,
            isChromeRunningProvider: { true },
            initialProjects: makeKnownProjects()
        )
        await activeCollector.start { activeRecorder.append($0) }
        activeCollector.setPaused(true)
        await activeCollector.refreshNow()
        await activeCollector.stop()

        #expect(runner.executables() == [CollectorsConstants.osascriptExecutablePath])
        let emittedTabs = activeRecorder.snapshot().compactMap { signal -> [ChromeTabSignalItem]? in
            if case let .chromeTabsUpdated(items) = signal {
                return items
            }
            return nil
        }
        let firstBatch = try #require(emittedTabs.first)
        #expect(firstBatch.count == 1)
        #expect(firstBatch.first?.projectId == CollectorsTestConstants.chromeSmartDesktopId)
    }

    /// 构造涵盖主项目、次项目与短名称项目的测试项目列表。
    private func makeKnownProjects() -> [ProjectSignalItem] {
        [
            makeProject(
                id: CollectorsTestConstants.chromeSmartDesktopId,
                name: CollectorsTestConstants.chromeSmartDesktopName,
                root: CollectorsTestConstants.chromeSmartDesktopRoot,
                ports: [CollectorsTestConstants.lsofVitePort]
            ),
            makeProject(
                id: CollectorsTestConstants.chromeTelemetryId,
                name: CollectorsTestConstants.chromeTelemetryName,
                root: CollectorsTestConstants.chromeTelemetryRoot,
                ports: [CollectorsTestConstants.lsofUvicornPort]
            ),
            makeProject(
                id: CollectorsTestConstants.chromeShortNameId,
                name: CollectorsTestConstants.chromeShortName,
                root: CollectorsTestConstants.chromeShortNameRoot,
                ports: []
            ),
        ]
    }

    /// 构造单条用于 Chrome 归属关联测试的项目信号模型。
    private func makeProject(id: String, name: String, root: String, ports: [Int]) -> ProjectSignalItem {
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
            heatScore: 0.9,
            activePorts: ports,
            hasITermSession: false,
            linkedUrls: [],
            preferredIde: nil
        )
    }
}

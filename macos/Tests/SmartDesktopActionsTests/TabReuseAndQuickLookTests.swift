// 验证 iTerm2 与 Chrome 静态 AppleScript 零注入智能复用、全场景回退及 SafeActionExecutor Quick Look 委托。
import Foundation
import SmartDesktopActions
import SmartDesktopCore
import Testing

/// 记录单次调用 ProcessRunnerProtocol 时的执行路径、参数列表与超时配置。
private struct RecordedProcessCall: Sendable, Equatable {
    let executablePath: String
    let arguments: [String]
    let timeoutSeconds: TimeInterval
}

/// 替代真实 osascript 进程并支持预设输出或抛错的线程安全子进程测试桩。
private final class MockProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var nextResult: Result<ProcessOutput, Error>
    private var recordedCalls: [RecordedProcessCall] = []

    /// 使用预设进程执行结果或错误初始化子进程测试桩。
    init(result: Result<ProcessOutput, Error>) {
        nextResult = result
    }

    /// 记录外部调用参数并返回预设的 ProcessOutput 或抛出错误。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL _: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let outcome = lock.withLock { () -> Result<ProcessOutput, Error> in
            recordedCalls.append(
                RecordedProcessCall(
                    executablePath: executablePath,
                    arguments: arguments,
                    timeoutSeconds: timeoutSeconds
                )
            )
            return nextResult
        }
        return try outcome.get()
    }

    /// 返回迄今记录的全部子进程调用明细列表。
    func calls() -> [RecordedProcessCall] {
        lock.withLock { recordedCalls }
    }
}

/// 替代真实原生 Quick Look 面板以记录预览路径与模拟失败的测试桩。
@MainActor
private final class MockQuickLookPresenter: QuickLookPresenting {
    private(set) var previewedURLs: [URL] = []
    var stubError: Error?

    /// 记录预览目标文件并在配置错误时抛出预设异常。
    func previewFile(at fileURL: URL) throws {
        previewedURLs.append(fileURL)
        if let stubError {
            throw stubError
        }
    }
}

/// 封装 iTerm2 与 Chrome 复用测试共享的运行桩、工作区打开记录与执行器夹具。
@MainActor
private struct ExecutorReuseHarness {
    let executor: SafeActionExecutor
    let runner: MockProcessRunner
    let openedTargets: @MainActor () -> [(target: URL, app: URL?)]
}

/// 覆盖智能标签页复用安全参数、静态脚本审计、全分支回退以及 Quick Look 委托逻辑的测试套件。
@MainActor
struct TabReuseAndQuickLookTests {
    /// 验证 iTerm2 静态脚本声明 argv、采用两阶段精确与前缀匹配、正确读取会话 path 且不含 write text。
    @Test
    func iTerm2StaticScriptUsesArgvTwoPhaseMatchAndForbidsWriteText() {
        let script = ActionsConstants.iTerm2FocusTabAppleScript
        #expect(script.contains(ActionsTestConstants.expectedArgvEntryToken))
        #expect(script.contains(ActionsTestConstants.iTerm2TwoPhaseLoopToken))
        #expect(script.contains(ActionsTestConstants.iTerm2ExactMatchToken))
        #expect(script.contains(ActionsTestConstants.iTerm2PrefixMatchToken))
        #expect(script.contains(ActionsTestConstants.iTerm2SessionPathToken))
        #expect(!script.lowercased().contains(ActionsTestConstants.forbiddenWriteTextToken))
    }

    /// 验证 Chrome 静态脚本声明 argv、包含 [::1] 归一化、stripQueryAndFragment 与 minimized 恢复逻辑。
    @Test
    func chromeStaticScriptUsesArgvLoopbackNormalizationAndUnminimize() {
        let script = ActionsConstants.chromeFocusTabAppleScript
        #expect(script.contains(ActionsTestConstants.expectedArgvEntryToken))
        #expect(script.contains(ActionsTestConstants.chromeIPv6LoopbackToken))
        #expect(script.contains(ActionsTestConstants.chromeStripQueryToken))
        #expect(script.contains(ActionsTestConstants.chromeUnminimizeToken))
    }

    /// 验证 iTerm2 复用在关闭开关或应用未运行时零调用 osascript 并立即回退工作区打开。
    @Test
    func iTerm2SkipsAppleScriptWhenDisabledOrNotRunningAndOpensWorkspace() async throws {
        let targetDir = URL(fileURLWithPath: ActionsTestConstants.sampleProjectWithInjectionChars)
        try await assertITerm2FallbackSkip(
            targetDir: targetDir,
            runningBundleIds: [ActionsConstants.iTerm2BundleId],
            reuseITerm2: false
        )
        try await assertITerm2FallbackSkip(
            targetDir: targetDir,
            runningBundleIds: [],
            reuseITerm2: true
        )
    }

    /// 验证 iTerm2 命中 FOCUSED 时严格使用 argv 传参、不拼接脚本且零调用工作区打开。
    @Test
    func iTerm2FocusesExistingTabViaArgvWithoutCallingWorkspaceOpener() async throws {
        let targetDir = URL(fileURLWithPath: ActionsTestConstants.sampleProjectWithInjectionChars)
        let harness = makeFocusedHarness(
            runningBundleIds: [ActionsConstants.iTerm2BundleId],
            reuseITerm2: true,
            reuseChrome: false
        )
        try harness.executor.execute(.openInITerm2(directoryURL: targetDir))
        await harness.executor.waitForPendingAutomation()

        let calls = harness.runner.calls()
        #expect(calls.count == 1)
        let call = try #require(calls.first)
        #expect(call.executablePath == ActionsConstants.osascriptExecutablePath)
        #expect(call.timeoutSeconds == ActionsConstants.tabReuseTimeoutSeconds)
        #expect(call.arguments.count == ActionsTestConstants.expectedOsascriptArgCount)
        #expect(
            call.arguments == [
                ActionsConstants.osascriptScriptFlag,
                ActionsConstants.iTerm2FocusTabAppleScript,
                ActionsConstants.osascriptArgSeparator,
                targetDir.path,
            ]
        )
        #expect(!call.arguments[1].contains(targetDir.path))
        #expect(harness.openedTargets().isEmpty)
    }

    /// 验证 iTerm2 在 NOT_FOUND、非零退出、超时及抛错时等待后均无缝触发工作区回退打开。
    @Test
    func iTerm2FallsBackToWorkspaceOnNotFoundNonZeroTimeoutAndRunnerError() async throws {
        let targetDir = URL(fileURLWithPath: ActionsTestConstants.sampleProjectWithInjectionChars)
        for outcome in makeFallbackOutcomes() {
            let harness = makeHarness(
                result: outcome,
                runningBundleIds: [ActionsConstants.iTerm2BundleId],
                reuseITerm2: true,
                reuseChrome: false
            )
            try harness.executor.execute(.openInITerm2(directoryURL: targetDir))
            await harness.executor.waitForPendingAutomation()
            #expect(harness.runner.calls().count == 1)
            #expect(harness.openedTargets().map(\.target) == [targetDir])
        }
    }

    /// 验证 Chrome 复用在关闭开关或应用未运行时零调用 osascript 并立即回退工作区打开。
    @Test
    func chromeSkipsAppleScriptWhenDisabledOrNotRunningAndOpensWorkspace() async throws {
        let targetURL = try #require(URL(string: ActionsTestConstants.validHTTPURL))
        try await assertChromeFallbackSkip(
            targetURL: targetURL,
            runningBundleIds: [ActionsConstants.chromeBundleId],
            reuseChrome: false
        )
        try await assertChromeFallbackSkip(
            targetURL: targetURL,
            runningBundleIds: [],
            reuseChrome: true
        )
    }

    /// 验证 Chrome 命中 FOCUSED 时严格使用 argv 传参、不拼接脚本且零调用工作区打开。
    @Test
    func chromeFocusesExistingTabViaArgvWithoutCallingWorkspaceOpener() async throws {
        let targetURL = try #require(URL(string: ActionsTestConstants.validHTTPURL))
        let harness = makeFocusedHarness(
            runningBundleIds: [ActionsConstants.chromeBundleId],
            reuseITerm2: false,
            reuseChrome: true
        )
        try harness.executor.execute(.openInChrome(url: targetURL))
        await harness.executor.waitForPendingAutomation()

        let call = try #require(harness.runner.calls().first)
        #expect(
            call.arguments == [
                ActionsConstants.osascriptScriptFlag,
                ActionsConstants.chromeFocusTabAppleScript,
                ActionsConstants.osascriptArgSeparator,
                targetURL.absoluteString,
            ]
        )
        #expect(!call.arguments[1].contains(targetURL.absoluteString))
        #expect(harness.openedTargets().isEmpty)
    }

    /// 验证 Chrome 在 NOT_FOUND、非零退出、超时及抛错时等待后均触发工作区回退打开。
    @Test
    func chromeFallsBackToWorkspaceOnNotFoundNonZeroTimeoutAndRunnerError() async throws {
        let targetURL = try #require(URL(string: ActionsTestConstants.validHTTPSURL))
        for outcome in makeFallbackOutcomes() {
            let harness = makeHarness(
                result: outcome,
                runningBundleIds: [ActionsConstants.chromeBundleId],
                reuseITerm2: false,
                reuseChrome: true
            )
            try harness.executor.execute(.openInChrome(url: targetURL))
            await harness.executor.waitForPendingAutomation()
            #expect(harness.runner.calls().count == 1)
            #expect(harness.openedTargets().map(\.target) == [targetURL])
        }
    }

    /// 验证 SafeActionExecutor 正确委托 QuickLookPresenting 并向调用方透传预览错误。
    @Test
    func safeActionExecutorDelegatesQuickLookAndPropagatesPresenterError() throws {
        let rawURL = URL(fileURLWithPath: ActionsTestConstants.sampleQuickLookFilePath)
        let mockPresenter = MockQuickLookPresenter()
        let executor = SafeActionExecutor(quickLookPresenter: mockPresenter)

        try executor.execute(.quickLookFile(fileURL: rawURL))
        #expect(mockPresenter.previewedURLs == [rawURL])

        mockPresenter.stubError = SmartDesktopError.actionFailed(
            ActionsTestConstants.sampleQuickLookErrorMessage
        )
        #expect {
            try executor.execute(.quickLookFile(fileURL: rawURL))
        } throws: { error in
            (error as? SmartDesktopError)?.code == .actionFailed
        }
    }

    /// 核验 iTerm2 跳过 AppleScript 并在当前配置下直接回退工作区打开目标目录。
    private func assertITerm2FallbackSkip(
        targetDir: URL,
        runningBundleIds: Set<String>,
        reuseITerm2: Bool
    ) async throws {
        let harness = makeFocusedHarness(
            runningBundleIds: runningBundleIds,
            reuseITerm2: reuseITerm2,
            reuseChrome: false
        )
        try harness.executor.execute(.openInITerm2(directoryURL: targetDir))
        await harness.executor.waitForPendingAutomation()
        #expect(harness.runner.calls().isEmpty)
        #expect(harness.openedTargets().map(\.target) == [targetDir])
    }

    /// 核验 Chrome 跳过 AppleScript 并在当前配置下直接回退工作区打开目标网址。
    private func assertChromeFallbackSkip(
        targetURL: URL,
        runningBundleIds: Set<String>,
        reuseChrome: Bool
    ) async throws {
        let harness = makeFocusedHarness(
            runningBundleIds: runningBundleIds,
            reuseITerm2: false,
            reuseChrome: reuseChrome
        )
        try harness.executor.execute(.openInChrome(url: targetURL))
        await harness.executor.waitForPendingAutomation()
        #expect(harness.runner.calls().isEmpty)
        #expect(harness.openedTargets().map(\.target) == [targetURL])
    }

    /// 构造默认返回 FOCUSED outputs 的复用测试夹具以消除重复样板代码。
    private func makeFocusedHarness(
        runningBundleIds: Set<String>,
        reuseITerm2: Bool,
        reuseChrome: Bool
    ) -> ExecutorReuseHarness {
        makeHarness(
            result: .success(
                ProcessOutput(
                    exitCode: 0,
                    stdout: ActionsTestConstants.focusedStdoutWithNewline,
                    stderr: ""
                )
            ),
            runningBundleIds: runningBundleIds,
            reuseITerm2: reuseITerm2,
            reuseChrome: reuseChrome
        )
    }

    /// 构造涵盖未命中、非零退出、超时与执行抛错的四组异步回退场景结果。
    private func makeFallbackOutcomes() -> [Result<ProcessOutput, Error>] {
        [
            .success(ProcessOutput(exitCode: 0, stdout: ActionsTestConstants.notFoundStdout, stderr: "")),
            .success(
                ProcessOutput(
                    exitCode: ActionsTestConstants.nonZeroExitCode,
                    stdout: "",
                    stderr: ActionsTestConstants.nonZeroStderrMessage
                )
            ),
            .success(
                ProcessOutput(
                    exitCode: CoreConstants.processTimedOutExitCode,
                    stdout: "",
                    stderr: "",
                    timedOut: true
                )
            ),
            .failure(SmartDesktopError.actionFailed(ActionsTestConstants.runnerFailureMessage)),
        ]
    }

    /// 构造注入 Mock 进程执行器、应用运行态与工作区打开器的 SafeActionExecutor 测试夹具。
    private func makeHarness(
        result: Result<ProcessOutput, Error>,
        runningBundleIds: Set<String>,
        reuseITerm2: Bool,
        reuseChrome: Bool
    ) -> ExecutorReuseHarness {
        let runner = MockProcessRunner(result: result)
        var opened: [(target: URL, app: URL?)] = []
        let executor = SafeActionExecutor(
            processRunner: runner,
            isAppRunningProvider: { runningBundleIds.contains($0) },
            workspaceOpener: { targetURL, appURL in
                opened.append((target: targetURL, app: appURL))
                return true
            },
            reuseITerm2Tabs: reuseITerm2,
            reuseChromeTabs: reuseChrome
        )
        return ExecutorReuseHarness(executor: executor, runner: runner, openedTargets: { opened })
    }
}

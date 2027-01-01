// 验证 SmartDesktopError 的 LocalizedError 一致性以及 LocalProcessRunner 超时强杀兜底行为。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖核心领域错误本地化文案与子进程 SIGKILL 强杀回收的测试套件。
@Suite
struct ErrorAndProcessRunnerTests {
    /// 验证 SmartDesktopError 遵循 LocalizedError 且典型分支 localizedDescription 严格等于 userMessage。
    @Test
    func smartDesktopErrorLocalizedDescriptionMatchesUserMessage() {
        let cases: [SmartDesktopError] = [
            .llmUnavailable(CoreTestConstants.errorSampleUnavailableMsg),
            .llmInvalidOutput(CoreTestConstants.errorSampleInvalidOutputMsg),
            .widgetNotFound(CoreTestConstants.errorSampleWidgetNotFoundMsg),
            .layoutNoSpace(CoreTestConstants.errorSampleLayoutNoSpaceMsg),
        ]
        for domainError in cases {
            let asError: any Error = domainError
            #expect(domainError.errorDescription == domainError.userMessage)
            #expect(domainError.localizedDescription == domainError.userMessage)
            #expect(asError.localizedDescription == domainError.userMessage)
        }
    }

    /// 验证忽略 SIGTERM 的子进程在超时宽限期满后被 LocalProcessRunner 发送 SIGKILL 强制回收。
    @Test
    func localProcessRunnerForceKillsProcessIgnoringSigterm() async throws {
        let runner = LocalProcessRunner()
        let start = Date()
        let output = try await runner.run(
            executablePath: CoreTestConstants.shellExecutablePath,
            arguments: [CoreTestConstants.shellCommandFlag, CoreTestConstants.shellIgnoreSigtermScript],
            timeoutSeconds: CoreTestConstants.processShortTimeoutSeconds
        )
        let elapsed = Date().timeIntervalSince(start)

        #expect(output.timedOut)
        #expect(output.exitCode == CoreConstants.processTimedOutExitCode)
        #expect(output.stdout.contains(CoreTestConstants.processArmedStdoutMarker))
        #expect(elapsed >= CoreConstants.processKillGraceSeconds)
        #expect(elapsed < CoreTestConstants.processForceKillMaxElapsedSeconds)
    }

    /// 验证 timeoutSeconds 为零时 LocalProcessRunner 不强杀仍在运行的子进程并等待其正常退出。
    @Test
    func localProcessRunnerWithZeroTimeoutWaitsForNaturalCompletion() async throws {
        let runner = LocalProcessRunner()
        let output = try await runner.run(
            executablePath: CoreTestConstants.shellExecutablePath,
            arguments: [CoreTestConstants.shellCommandFlag, CoreTestConstants.shellShortWaitFinishScript],
            timeoutSeconds: CoreTestConstants.processZeroTimeoutSeconds
        )

        #expect(!output.timedOut)
        #expect(output.exitCode == 0)
        #expect(output.stdout.contains(CoreTestConstants.processZeroTimeoutStdoutMarker))
    }

    /// 验证 LocalProcessRunner.runStreaming 逐行实时回调多行标准输出并在 EOF 时冲刷无换行尾行。
    @Test
    func localProcessRunnerStreamsLinesAndFlushesTrailingEOFLine() async throws {
        let runner = LocalProcessRunner()
        let collector = StreamLineCollector()
        let output = try await runner.runStreaming(
            executablePath: CoreTestConstants.shellExecutablePath,
            arguments: [CoreTestConstants.shellCommandFlag, CoreTestConstants.streamingScriptCommand],
            workingDirectory: nil,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: CoreTestConstants.streamingTimeoutSeconds
        ) { line in
            collector.append(line)
        }

        #expect(!output.timedOut)
        #expect(output.exitCode == 0)
        #expect(collector.snapshot() == CoreTestConstants.streamingExpectedLines)
        #expect(output.stdout.contains(CoreTestConstants.streamingExpectedLines[0]))
        #expect(output.stdout.contains(CoreTestConstants.streamingExpectedLines[2]))
    }

    /// 验证预取消 Task 调用 LocalProcessRunner.runStreaming 不启动子进程并立即返回 timedOut 为真。
    @Test
    func localProcessRunnerPreCancelledRunStreamingSkipsProcessLaunch() async throws {
        let runner = LocalProcessRunner()
        let markerURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.preCancelledMarkerPrefix)\(UUID().uuidString)"
        )
        defer { try? FileManager.default.removeItem(at: markerURL) }
        let touchCommand = "touch '\(markerURL.path)'"

        let task = Task<ProcessOutput, Error> {
            while !Task.isCancelled {
                await Task.yield()
            }
            return try await runner.runStreaming(
                executablePath: CoreTestConstants.shellExecutablePath,
                arguments: [CoreTestConstants.shellCommandFlag, touchCommand],
                workingDirectory: nil,
                stdinData: nil,
                environment: nil,
                timeoutSeconds: CoreTestConstants.streamingTimeoutSeconds,
                onStdoutLine: { _ in }
            )
        }
        task.cancel()
        let output = try await task.value
        try await Task.sleep(nanoseconds: CoreTestConstants.preCancelledSettleNanoseconds)

        #expect(output.timedOut)
        #expect(output.exitCode == CoreConstants.processTimedOutExitCode)
        #expect(!FileManager.default.fileExists(atPath: markerURL.path))
    }

    /// 验证标准输出包含单个非法 UTF-8 字节时 LocalProcessRunner 容错解码并保留前后合法文本。
    @Test
    func localProcessRunnerPreservesValidTextAroundInvalidUTF8Byte() async throws {
        let runner = LocalProcessRunner()
        let collector = StreamLineCollector()
        let streamed = try await runner.runStreaming(
            executablePath: CoreTestConstants.shellExecutablePath,
            arguments: [CoreTestConstants.shellCommandFlag, CoreTestConstants.invalidUTF8ScriptCommand],
            workingDirectory: nil,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: CoreTestConstants.streamingTimeoutSeconds
        ) { line in
            collector.append(line)
        }

        #expect(!streamed.timedOut)
        #expect(streamed.exitCode == 0)
        #expect(streamed.stdout.contains(CoreTestConstants.invalidUTF8ExpectedHead))
        #expect(streamed.stdout.contains(CoreTestConstants.invalidUTF8ExpectedTail))
        #expect(streamed.stdout.contains(CoreTestConstants.utf8ReplacementChar))
        let streamedLines = collector.snapshot()
        #expect(streamedLines.count == 1)
        #expect(streamedLines[0].contains(CoreTestConstants.invalidUTF8ExpectedHead))
        #expect(streamedLines[0].contains(CoreTestConstants.invalidUTF8ExpectedTail))
        #expect(streamedLines[0].contains(CoreTestConstants.utf8ReplacementChar))
    }
}

/// 线程安全收集子进程流式标准输出回调行列表的测试辅助容器。
private final class StreamLineCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    /// 追加单行标准输出回调文本。
    func append(_ line: String) {
        lock.lock()
        lines.append(line)
        lock.unlock()
    }

    /// 读取已收集的全部回调行快照。
    func snapshot() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return lines
    }
}

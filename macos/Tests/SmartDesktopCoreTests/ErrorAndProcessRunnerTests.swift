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
        _ = try await runner.run(
            executablePath: CoreTestConstants.pythonExecutablePath,
            arguments: [CoreTestConstants.pythonInlineFlag, CoreTestConstants.pythonWarmupScript],
            timeoutSeconds: CoreTestConstants.processWarmupTimeoutSeconds
        )
        let start = Date()
        let output = try await runner.run(
            executablePath: CoreTestConstants.pythonExecutablePath,
            arguments: [CoreTestConstants.pythonInlineFlag, CoreTestConstants.pythonIgnoreSigtermScript],
            timeoutSeconds: CoreTestConstants.processShortTimeoutSeconds
        )
        let elapsed = Date().timeIntervalSince(start)

        #expect(output.timedOut)
        #expect(output.exitCode == CoreConstants.processTimedOutExitCode)
        #expect(output.stdout.contains(CoreTestConstants.processArmedStdoutMarker))
        #expect(elapsed >= CoreConstants.processKillGraceSeconds)
        #expect(elapsed < CoreTestConstants.processForceKillMaxElapsedSeconds)
    }
}

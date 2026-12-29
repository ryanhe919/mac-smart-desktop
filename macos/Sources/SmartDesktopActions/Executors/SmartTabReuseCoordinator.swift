// 协调 iTerm2 与 Chrome 静态 AppleScript 已有标签页复用与主线程无缝回退任务。
import Foundation
import OSLog
import SmartDesktopCore

/// 管理经 argv 传参的零注入 AppleScript 标签页聚焦任务及其回退与完成等待。
@MainActor
final class SmartTabReuseCoordinator {
    private let processRunner: any ProcessRunnerProtocol
    private let logger = AppLogger.logger(for: .actions)
    private var pendingTasks: [UUID: Task<Void, Never>] = [:]

    /// 使用可注入的子进程执行器初始化智能标签页复用协调器。
    init(processRunner: any ProcessRunnerProtocol) {
        self.processRunner = processRunner
    }

    /// 异步尝试通过静态 AppleScript 聚焦目标已有标签页，未命中或失败时在主线程执行回退。
    func focusTabOrFallback(
        script: String,
        argument: String,
        appLabel: String,
        fallback: @escaping @MainActor () -> Void
    ) {
        let taskId = UUID()
        let runner = processRunner
        let task = Task { @MainActor [weak self] in
            let focused = await Self.executeFocusScript(
                runner: runner,
                script: script,
                argument: argument,
                appLabel: appLabel,
                logger: self?.logger
            )
            if focused {
                self?.logger.info("Focused existing \(appLabel, privacy: .public) tab")
            } else {
                fallback()
            }
            self?.pendingTasks.removeValue(forKey: taskId)
        }
        pendingTasks[taskId] = task
    }

    /// 依次等待当前所有排队中的异步标签页复用与回退任务执行完成。
    func waitForPendingTasks() async {
        while let nextTask = pendingTasks.values.first {
            await nextTask.value
        }
    }

    /// 以静态脚本与独立参数列表执行 osascript 并判断是否成功命中并聚焦已有标签页。
    private static func executeFocusScript(
        runner: any ProcessRunnerProtocol,
        script: String,
        argument: String,
        appLabel: String,
        logger: Logger?
    ) async -> Bool {
        let arguments = [
            ActionsConstants.osascriptScriptFlag,
            script,
            ActionsConstants.osascriptArgSeparator,
            argument,
        ]
        do {
            let output = try await runner.run(
                executablePath: ActionsConstants.osascriptExecutablePath,
                arguments: arguments,
                currentDirectoryURL: nil,
                timeoutSeconds: ActionsConstants.tabReuseTimeoutSeconds
            )
            guard !output.timedOut, output.exitCode == 0 else {
                return false
            }
            let result = output.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            return result == ActionsConstants.tabReuseFocusedToken
        } catch {
            let reason = error.localizedDescription
            logger?.debug("Tab reuse script failed for \(appLabel, privacy: .public): \(reason, privacy: .public)")
            return false
        }
    }
}

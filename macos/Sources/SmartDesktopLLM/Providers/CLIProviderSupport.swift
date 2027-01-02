// 提供订阅 CLI 模型提供者复用的临时目录创建、版本健康探测、推理档位与子进程执行辅助函数。
import Foundation
import SmartDesktopCore

/// 集中封装 Antigravity 与 Codex CLI 通道共享的沙箱临时目录、版本探活与进程异常映射逻辑。
enum CLIProviderSupport {
    /// 创建单次 CLI 推理隔离使用的全新空临时工作目录。
    static func createEmptyTempDirectory(prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(prefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 提取多行文本中的第一条非空白内容行用于版本展示与错误摘要。
    static func firstNonEmptyLine(in text: String) -> String? {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    /// 解析单次请求优先级覆盖与通道默认覆盖后的有效模型名称。
    static func resolvedModel(preferred: String?, override: String?) -> String? {
        let candidate = (preferred ?? override)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (candidate?.isEmpty == false) ? candidate : nil
    }

    /// 按任务类型映射订阅 CLI 使用的高创意中等推理档位或确定性低延迟档位。
    static func effortLevel(for taskKind: LLMTaskKind, low: String, medium: String) -> String {
        switch taskKind {
        case .widgetSandboxCodeGen, .rustPluginCodeGen, .agentStep:
            medium
        case .contextSummarize, .layoutPlan, .widgetSchemaGen, .visualReview, .wallpaperImageGen:
            low
        }
    }

    /// 定位本机订阅 CLI 二进制并通过 --version 子命令核验可执行连通性与健康状态。
    static func probeHealth(
        id: String,
        displayName: String,
        binaryName: String,
        customBinaryPath: String?,
        binaryLocator: CLIBinaryLocator,
        processRunner: any ProcessRunnerProtocol
    ) async -> ProviderHealth {
        guard let binaryPath = binaryLocator.locate(binaryName: binaryName, customPath: customBinaryPath) else {
            return ProviderHealth(
                id: id,
                displayName: displayName,
                status: .unavailable,
                detail: LLMConstants.healthDetailBinaryMissing,
                resolvedBinaryPath: nil
            )
        }
        return await probeVersion(
            id: id,
            displayName: displayName,
            binaryName: binaryName,
            binaryPath: binaryPath,
            binaryLocator: binaryLocator,
            processRunner: processRunner
        )
    }

    /// 执行 --version 子命令探测已定位 CLI 二进制的就绪详情与退出状态。
    private static func probeVersion(
        id: String,
        displayName: String,
        binaryName: String,
        binaryPath: String,
        binaryLocator: CLIBinaryLocator,
        processRunner: any ProcessRunnerProtocol
    ) async -> ProviderHealth {
        do {
            let output = try await processRunner.run(
                executablePath: binaryPath,
                arguments: [LLMConstants.cliVersionFlag],
                workingDirectory: nil,
                stdinData: nil,
                environment: binaryLocator.makeChildEnvironment(),
                timeoutSeconds: LLMConstants.healthCheckTimeoutSeconds
            )
            guard !output.timedOut, output.exitCode == 0 else {
                return ProviderHealth(
                    id: id,
                    displayName: displayName,
                    status: .unavailable,
                    detail: "\(binaryName) 退出码 \(output.exitCode)",
                    resolvedBinaryPath: binaryPath
                )
            }
            let versionLine = firstNonEmptyLine(in: output.stdout) ?? LLMConstants.healthDetailReadyPrefix
            return ProviderHealth(
                id: id,
                displayName: displayName,
                status: .ready,
                detail: "\(LLMConstants.healthDetailReadyPrefix) · \(versionLine)",
                resolvedBinaryPath: binaryPath
            )
        } catch {
            return ProviderHealth(
                id: id,
                displayName: displayName,
                status: .unavailable,
                detail: error.localizedDescription,
                resolvedBinaryPath: binaryPath
            )
        }
    }

    /// 启动非流式 CLI 子进程并统一拦截任务取消、启动异常与超时状态。
    static func runProcess(
        processRunner: any ProcessRunnerProtocol,
        binaryLocator: CLIBinaryLocator,
        binaryName: String,
        cliLabel: String,
        binaryPath: String,
        arguments: [String],
        workingDirectory: URL,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        try await executeProcess(
            binaryName: binaryName,
            cliLabel: cliLabel,
            timeoutSeconds: timeoutSeconds
        ) {
            try await processRunner.run(
                executablePath: binaryPath,
                arguments: arguments,
                workingDirectory: workingDirectory,
                stdinData: nil,
                environment: binaryLocator.makeChildEnvironment(),
                timeoutSeconds: timeoutSeconds
            )
        }
    }

    /// 启动逐行流式 CLI 子进程并统一拦截任务取消、启动异常与超时状态。
    static func runStreamingProcess(
        processRunner: any ProcessRunnerProtocol,
        binaryLocator: CLIBinaryLocator,
        binaryName: String,
        cliLabel: String,
        binaryPath: String,
        arguments: [String],
        workingDirectory: URL,
        timeoutSeconds: TimeInterval,
        onStdoutLine: @escaping @Sendable (String) -> Void
    ) async throws -> ProcessOutput {
        try await executeProcess(
            binaryName: binaryName,
            cliLabel: cliLabel,
            timeoutSeconds: timeoutSeconds
        ) {
            try await processRunner.runStreaming(
                executablePath: binaryPath,
                arguments: arguments,
                workingDirectory: workingDirectory,
                stdinData: nil,
                environment: binaryLocator.makeChildEnvironment(),
                timeoutSeconds: timeoutSeconds,
                onStdoutLine: onStdoutLine
            )
        }
    }

    /// 脱敏格式化 CLI 非零退出原因、记录结构化告警日志并构造通道不可用错误。
    static func makeProcessFailureError(
        cliLabel: String,
        exitCode: Int32,
        rawReason: String
    ) -> SmartDesktopError {
        let reason = PrivacyRedactor().redactText(rawReason)
        AppLogger.warning(category: .llm, "\(cliLabel) failed", detail: "exit=\(exitCode) \(reason)")
        return .llmUnavailable("\(cliLabel) failed: \(reason)")
    }

    /// 统一执行子进程调用闭包并在启动失败或超时时记录脱敏日志与抛出规范领域错误。
    private static func executeProcess(
        binaryName: String,
        cliLabel: String,
        timeoutSeconds: TimeInterval,
        operation: () async throws -> ProcessOutput
    ) async throws -> ProcessOutput {
        let output: ProcessOutput
        do {
            output = try await operation()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            AppLogger.error(category: .llm, "Failed launching \(binaryName) CLI", detail: error.localizedDescription)
            throw SmartDesktopError.llmUnavailable("Failed launching \(cliLabel)")
        }
        guard !output.timedOut else {
            try Task.checkCancellation()
            AppLogger.warning(
                category: .llm,
                "\(cliLabel) timed out",
                detail: "timeout=\(Int(timeoutSeconds.rounded()))s"
            )
            throw SmartDesktopError.llmUnavailable("\(cliLabel) timed out")
        }
        return output
    }
}

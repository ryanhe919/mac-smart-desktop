// 通过零 Shell 拼接子进程在独立空临时目录只读沙箱中调用本机 Codex CLI (codex)。
import Foundation
import OSLog
import SmartDesktopCore

/// 封装本机已登录 Codex CLI 通道的文件输出式结构化调用与连通性探测。
public struct CodexCLIProvider: LLMProvider {
    public let id: String = LLMConstants.providerIdCodex
    public let displayName: String = LLMConstants.providerNameCodex

    let processRunner: any ProcessRunnerProtocol
    let binaryLocator: CLIBinaryLocator
    let customBinaryPath: String?
    let modelOverride: String?
    let codexHomePath: String?
    let clock: any ClockProtocol
    let logger = AppLogger.logger(for: .llm)

    /// 使用子进程执行器、二进制定位器、可选路径、模型覆盖与隔离主目录初始化 Codex 通道。
    public init(
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        binaryLocator: CLIBinaryLocator = CLIBinaryLocator(),
        customBinaryPath: String? = nil,
        modelOverride: String? = nil,
        clock: any ClockProtocol = SystemClock(),
        codexHomePath: String? = nil
    ) {
        self.processRunner = processRunner
        self.binaryLocator = binaryLocator
        self.customBinaryPath = customBinaryPath
        self.modelOverride = modelOverride
        self.clock = clock
        self.codexHomePath = codexHomePath
    }

    /// 在独立空临时目录以只读无痕模式直调 codex exec 并仅从输出文件读取结构化载荷。
    public func complete(_ request: LLMRequest) async throws -> LLMResponse {
        guard let binaryPath = binaryLocator.locate(
            binaryName: LLMConstants.codexBinaryName,
            customPath: customBinaryPath
        ) else {
            throw SmartDesktopError.llmUnavailable("Codex CLI (codex) binary not found")
        }
        let tempDir = try createEmptyTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let outFile = tempDir.appendingPathComponent(LLMConstants.codexOutputFileName)
        let schemaFile = try writeSchemaFileIfNeeded(request.jsonSchema, in: tempDir)
        let imageURLs = try LLMProviderSupport.writeAttachments(request.attachments, in: tempDir)
        let selectedModel = resolvedModel(for: request)
        let startMs = clock.nowTimestampMs()
        try await runWithIsolationFallback(
            binaryPath: binaryPath,
            tempDir: tempDir,
            schemaFile: schemaFile,
            outputFile: outFile,
            imageURLs: imageURLs,
            model: selectedModel,
            taskKind: request.taskKind,
            prompt: request.combinedCLIPrompt(),
            timeoutSeconds: LLMConstants.resolvedCLIProcessTimeout(for: request.timeoutSeconds)
        )
        let rawContent = try readOutputFile(at: outFile)
        let split = StreamingThinkTagSplitter.split(rawContent)
        let content = LLMProviderSupport.stripCodeFences(from: split.content)
        guard !content.isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Codex CLI output file was empty")
        }
        let latencyMs = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: clock.nowTimestampMs())
        return LLMResponse(
            providerId: id,
            modelName: selectedModel ?? LLMConstants.codexDefaultModelLabel,
            content: content,
            latencyMs: latencyMs,
            thinking: split.thinking
        )
    }

    /// 探测本机 codex 二进制路径并通过版本子命令核验其可执行连通性。
    public func healthCheck() async -> ProviderHealth {
        guard let binaryPath = binaryLocator.locate(
            binaryName: LLMConstants.codexBinaryName,
            customPath: customBinaryPath
        ) else {
            return ProviderHealth(
                id: id,
                displayName: displayName,
                status: .unavailable,
                detail: LLMConstants.healthDetailBinaryMissing,
                resolvedBinaryPath: nil
            )
        }
        return await probeVersion(binaryPath: binaryPath)
    }

    /// 通过执行版本子命令核验已定位的 codex 可执行文件响应状态。
    private func probeVersion(binaryPath: String) async -> ProviderHealth {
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
                    detail: "codex 退出码 \(output.exitCode)",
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

    /// 构造经实机验证的只读无痕 codex exec 参数数组并按任务档位注入配置隔离与流式推理参数。
    func buildArguments(
        tempDir: URL,
        schemaFile: URL?,
        outputFile: URL,
        imageURLs: [URL],
        model: String?,
        taskKind: LLMTaskKind,
        prompt: String,
        isolated: Bool = true,
        includeJSON: Bool = false,
        includeReasoningSummary: Bool = false
    ) -> [String] {
        var args = [
            LLMConstants.codexSubcommandExec,
            LLMConstants.codexFlagWorkdir,
            tempDir.path,
            LLMConstants.codexFlagEphemeral,
            LLMConstants.codexFlagSkipGitCheck,
            LLMConstants.codexFlagSandbox,
            LLMConstants.codexSandboxReadOnly,
        ]
        if isolated {
            args.append(contentsOf: [
                LLMConstants.codexFlagIgnoreUserConfig,
                LLMConstants.codexFlagIgnoreRules,
                LLMConstants.codexFlagNoSubagents,
                LLMConstants.codexFlagEffort,
                effortLevel(for: taskKind),
            ])
        }
        if includeJSON {
            args.append(LLMConstants.codexFlagJSON)
        }
        if includeReasoningSummary {
            args.append(contentsOf: [
                LLMConstants.codexFlagReasoningSummary,
                LLMConstants.codexReasoningSummaryAuto,
            ])
        }
        if let schemaFile {
            args.append(contentsOf: [LLMConstants.codexFlagOutputSchema, schemaFile.path])
        }
        for imageURL in imageURLs {
            args.append(contentsOf: [LLMConstants.codexFlagImage, imageURL.path])
        }
        args.append(contentsOf: [LLMConstants.codexFlagOutputFile, outputFile.path])
        if let model, !model.isEmpty {
            args.append(contentsOf: [LLMConstants.codexFlagModel, model])
        }
        args.append(prompt)
        return args
    }

    /// 按任务类型选择中等创造推理力度或低延迟确定性推理力度档位。
    private func effortLevel(for taskKind: LLMTaskKind) -> String {
        switch taskKind {
        case .widgetSandboxCodeGen, .rustPluginCodeGen, .agentStep:
            LLMConstants.codexEffortMedium
        case .contextSummarize, .layoutPlan, .widgetSchemaGen, .visualReview, .wallpaperImageGen:
            LLMConstants.codexEffortLow
        }
    }

    /// 优先以隔离参数执行 codex，若旧版二进制拒绝新参数则自动以非隔离模式优雅回退重试一次。
    private func runWithIsolationFallback(
        binaryPath: String,
        tempDir: URL,
        schemaFile: URL?,
        outputFile: URL,
        imageURLs: [URL],
        model: String?,
        taskKind: LLMTaskKind,
        prompt: String,
        timeoutSeconds: TimeInterval
    ) async throws {
        let makeArgs: (Bool) -> [String] = { isolated in
            buildArguments(
                tempDir: tempDir,
                schemaFile: schemaFile,
                outputFile: outputFile,
                imageURLs: imageURLs,
                model: model,
                taskKind: taskKind,
                prompt: prompt,
                isolated: isolated
            )
        }
        let first = try await executeCodexProcess(
            binaryPath: binaryPath,
            arguments: makeArgs(true),
            workingDirectory: tempDir,
            timeoutSeconds: timeoutSeconds
        )
        if first.exitCode == 0 {
            return
        }
        try Task.checkCancellation()
        guard shouldRetryWithoutIsolation(first) else {
            throw makeProcessFailureError(for: first)
        }
        AppLogger.warning(category: .llm, "Codex CLI rejected isolation flags; retrying without isolation flags")
        let retry = try await executeCodexProcess(
            binaryPath: binaryPath,
            arguments: makeArgs(false),
            workingDirectory: tempDir,
            timeoutSeconds: timeoutSeconds
        )
        guard retry.exitCode == 0 else {
            throw makeProcessFailureError(for: retry)
        }
    }

    /// 执行单次 codex 子进程并统一拦截启动失败与超时状态。
    func executeCodexProcess(
        binaryPath: String,
        arguments: [String],
        workingDirectory: URL,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let output: ProcessOutput
        do {
            output = try await processRunner.run(
                executablePath: binaryPath,
                arguments: arguments,
                workingDirectory: workingDirectory,
                stdinData: nil,
                environment: binaryLocator.makeChildEnvironment(),
                timeoutSeconds: timeoutSeconds
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            AppLogger.error(category: .llm, "Failed launching codex CLI", detail: error.localizedDescription)
            throw SmartDesktopError.llmUnavailable("Failed launching Codex CLI")
        }
        guard !output.timedOut else {
            try Task.checkCancellation()
            AppLogger.warning(
                category: .llm,
                "Codex CLI timed out",
                detail: "timeout=\(Int(timeoutSeconds.rounded()))s"
            )
            throw SmartDesktopError.llmUnavailable("Codex CLI timed out")
        }
        return output
    }

    /// 判断非零退出结果是否由旧版 codex 不支持新增隔离参数所致。
    func shouldRetryWithoutIsolation(_ output: ProcessOutput) -> Bool {
        !output.timedOut
            && output.exitCode != 0
            && output.stderr.lowercased().contains(LLMConstants.codexUnsupportedFlagNeedle)
    }

    /// 基于非零退出码与标准错误首行构造通道不可用错误并记录告警日志。
    func makeProcessFailureError(for output: ProcessOutput) -> SmartDesktopError {
        let reason = firstNonEmptyLine(in: output.stderr) ?? "exit code \(output.exitCode)"
        AppLogger.warning(category: .llm, "Codex CLI failed", detail: "exit=\(output.exitCode) \(reason)")
        return .llmUnavailable("Codex CLI failed: \(reason)")
    }

    /// 当请求附带结构化 Schema 时将其写入临时目录并返回对应文件地址。
    func writeSchemaFileIfNeeded(_ schema: String?, in tempDir: URL) throws -> URL? {
        guard let schema, !schema.isEmpty else {
            return nil
        }
        let fileURL = tempDir.appendingPathComponent(LLMConstants.codexSchemaFileName)
        try Data(schema.utf8).write(to: fileURL, options: .atomic)
        return fileURL
    }

    /// 从 -o 输出文件读取 Codex 生成的结构化载荷并规避标准输出日志干扰。
    private func readOutputFile(at url: URL) throws -> String {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SmartDesktopError.llmInvalidOutput("Codex CLI did not write output file")
        }
        let raw = try String(contentsOf: url, encoding: .utf8)
        let cleaned = LLMProviderSupport.stripCodeFences(from: raw)
        guard !cleaned.isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Codex CLI output file was empty")
        }
        return cleaned
    }

    /// 创建单次调用隔离使用的空临时目录。
    func createEmptyTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(LLMConstants.codexTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 解析请求优先级覆盖后的有效 Codex 模型名称。
    func resolvedModel(for request: LLMRequest) -> String? {
        let candidate = (request.preferredModel ?? modelOverride)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (candidate?.isEmpty == false) ? candidate : nil
    }

    /// 提取多行输出中的首条非空白文本行。
    private func firstNonEmptyLine(in text: String) -> String? {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }
}

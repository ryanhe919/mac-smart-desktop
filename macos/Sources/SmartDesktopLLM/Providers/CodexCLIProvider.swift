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
        await CLIProviderSupport.probeHealth(
            id: id,
            displayName: displayName,
            binaryName: LLMConstants.codexBinaryName,
            customBinaryPath: customBinaryPath,
            binaryLocator: binaryLocator,
            processRunner: processRunner
        )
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
                CLIProviderSupport.effortLevel(
                    for: taskKind,
                    low: LLMConstants.codexEffortLow,
                    medium: LLMConstants.codexEffortMedium
                ),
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
        args.append(contentsOf: [LLMConstants.cliEndOfOptionsFlag, prompt])
        return args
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
        try await CLIProviderSupport.runProcess(
            processRunner: processRunner,
            binaryLocator: binaryLocator,
            binaryName: LLMConstants.codexBinaryName,
            cliLabel: LLMConstants.codexCLILabel,
            binaryPath: binaryPath,
            arguments: arguments,
            workingDirectory: workingDirectory,
            timeoutSeconds: timeoutSeconds
        )
    }

    /// 判断非零退出结果是否由旧版 codex 不支持扩展或隔离参数所致。
    func shouldRetryWithoutIsolation(_ output: ProcessOutput) -> Bool {
        guard !output.timedOut, output.exitCode != 0 else {
            return false
        }
        let lowerStderr = output.stderr.lowercased()
        return LLMConstants.codexUnsupportedFlagNeedles.contains { lowerStderr.contains($0) }
    }

    /// 基于脱敏后的非零退出码与标准错误首行构造通道不可用错误并记录告警日志。
    func makeProcessFailureError(for output: ProcessOutput) -> SmartDesktopError {
        let rawReason = CLIProviderSupport.firstNonEmptyLine(in: output.stderr) ?? "exit code \(output.exitCode)"
        return CLIProviderSupport.makeProcessFailureError(
            cliLabel: LLMConstants.codexCLILabel,
            exitCode: output.exitCode,
            rawReason: rawReason
        )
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

    /// 从 -o 输出文件读取 Codex 生成的原始文本载荷并规避标准输出日志干扰。
    private func readOutputFile(at url: URL) throws -> String {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SmartDesktopError.llmInvalidOutput("Codex CLI did not write output file")
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// 创建单次调用隔离使用的空临时目录。
    func createEmptyTempDirectory() throws -> URL {
        try CLIProviderSupport.createEmptyTempDirectory(prefix: LLMConstants.codexTempDirPrefix)
    }

    /// 解析请求优先级覆盖后的有效 Codex 模型名称。
    func resolvedModel(for request: LLMRequest) -> String? {
        CLIProviderSupport.resolvedModel(preferred: request.preferredModel, override: modelOverride)
    }
}

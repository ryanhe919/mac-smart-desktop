// 通过零 Shell 拼接子进程在独立空临时目录沙箱中调用本机 Antigravity CLI (agy)。
import Foundation
import OSLog
import SmartDesktopCore

/// 封装本机已登录 Antigravity CLI 通道的结构化推理调用与版本连通性探测。
public struct AntigravityCLIProvider: LLMProvider {
    public let id: String = LLMConstants.providerIdAntigravity
    public let displayName: String = LLMConstants.providerNameAntigravity

    let processRunner: any ProcessRunnerProtocol
    let binaryLocator: CLIBinaryLocator
    let customBinaryPath: String?
    let modelOverride: String?
    let allowedImageRoots: [URL]?
    let clock: any ClockProtocol
    let logger = AppLogger.logger(for: .llm)

    /// 使用子进程执行器、二进制定位器、可选路径、模型覆盖与允许生图根目录初始化 Antigravity 通道。
    public init(
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        binaryLocator: CLIBinaryLocator = CLIBinaryLocator(),
        customBinaryPath: String? = nil,
        modelOverride: String? = nil,
        clock: any ClockProtocol = SystemClock(),
        allowedImageRoots: [URL]? = nil
    ) {
        self.processRunner = processRunner
        self.binaryLocator = binaryLocator
        self.customBinaryPath = customBinaryPath
        self.modelOverride = modelOverride
        self.clock = clock
        self.allowedImageRoots = allowedImageRoots
    }

    /// 在独立空临时目录中以只读沙箱参数直调 agy 并提取 structured_output 与可选思考结果。
    public func complete(_ request: LLMRequest) async throws -> LLMResponse {
        try await executeCompletion(request, onStreamEvent: nil)
    }

    /// 探测本机 agy 二进制路径并通过版本子命令核验其可执行连通性。
    public func healthCheck() async -> ProviderHealth {
        guard let binaryPath = binaryLocator.locate(
            binaryName: LLMConstants.antigravityBinaryName,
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

    /// 通过执行版本子命令核验已定位的 agy 可执行文件响应状态。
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
                    detail: "agy 退出码 \(output.exitCode)",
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

    /// 解析 agy JSON 封包、校验 SUCCESS 状态并优先提取 structured_output 回退 response。
    public static func extractStructuredContent(from stdout: String) throws -> String {
        try extractParsedContent(from: stdout).content
    }

    /// 解析 agy JSON 封包并同时提取结构化正文与可选封包思考字段或内联思考标签。
    static func extractParsedContent(from stdout: String) throws -> ParsedThinkingContent {
        let envelope = try decodeEnvelope(from: stdout)
        guard envelope.status.uppercased() == LLMConstants.agySuccessStatus else {
            let reason = envelope.error ?? "Antigravity CLI returned status '\(envelope.status)'"
            throw SmartDesktopError.llmInvalidOutput(reason)
        }
        let envelopeThinking = envelope.thinking ?? envelope.thought ?? envelope.reasoning
        if let structured = envelope.structuredOutput, structured != .null {
            let serialized = try serializeStructuredOutput(structured)
            return ParsedThinkingContent(content: serialized, thinking: envelopeThinking)
        }
        if let fallback = envelope.response {
            let split = StreamingThinkTagSplitter.split(fallback)
            let cleaned = LLMProviderSupport.stripCodeFences(from: split.content)
            if !cleaned.isEmpty {
                let merged = HTTPResponseThinkingParser.joinThinking(envelopeThinking, split.thinking)
                return ParsedThinkingContent(content: cleaned, thinking: merged)
            }
        }
        throw SmartDesktopError.llmInvalidOutput("Antigravity CLI returned empty structured_output and response")
    }

    /// 构造经实机验证的零 Shell 拼接 agy 参数数组并在附带截图时挂载只读目录授权。
    func buildArguments(
        for request: LLMRequest,
        model: String?,
        tempDir: URL,
        imageURLs: [URL],
        outputFormat: String = LLMConstants.agyFormatJSON
    ) -> [String] {
        var args = [LLMConstants.agyFlagOutputFormat, outputFormat]
        if let schema = request.jsonSchema, !schema.isEmpty {
            args.append(contentsOf: [LLMConstants.agyFlagJSONSchema, schema])
        }
        let printTimeoutArg = LLMConstants.resolvedAntigravityPrintTimeoutArgument(for: request.timeoutSeconds)
        args.append(contentsOf: [
            LLMConstants.agyFlagDisableSlashCommands,
            LLMConstants.agyFlagSandbox,
            LLMConstants.agyFlagEffort,
            effortLevel(for: request.taskKind),
            LLMConstants.agyFlagPrintTimeout,
            printTimeoutArg,
        ])
        if !imageURLs.isEmpty {
            args.append(contentsOf: [LLMConstants.agyFlagAddDir, tempDir.path])
        }
        if let model, !model.isEmpty {
            args.append(contentsOf: [LLMConstants.agyFlagModel, model])
        }
        args.append(contentsOf: [LLMConstants.agyFlagPrint, buildPromptText(for: request, imageURLs: imageURLs)])
        return args
    }

    /// 在附带多模态截图文件时于提示词顶部显式要求先读取图像再输出结构化结果。
    private func buildPromptText(for request: LLMRequest, imageURLs: [URL]) -> String {
        let basePrompt = request.combinedCLIPrompt()
        guard !imageURLs.isEmpty else {
            return basePrompt
        }
        let paths = imageURLs.map { "- \($0.path)" }.joined(separator: "\n")
        let header = "Read and visually inspect the attached screenshot file(s) first before returning JSON:\n\(paths)"
        return "\(header)\n\n\(basePrompt)"
    }

    /// 调用子进程执行器并统一拦截启动失败、超时与非零退出状态。
    func runProcess(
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
            AppLogger.error(category: .llm, "Failed launching agy CLI", detail: error.localizedDescription)
            throw SmartDesktopError.llmUnavailable("Failed launching Antigravity CLI")
        }
        guard !output.timedOut else {
            try Task.checkCancellation()
            AppLogger.warning(
                category: .llm,
                "Antigravity CLI timed out",
                detail: "timeout=\(Int(timeoutSeconds.rounded()))s"
            )
            throw SmartDesktopError.llmUnavailable("Antigravity CLI timed out")
        }
        guard output.exitCode == 0 else {
            try Task.checkCancellation()
            throw makeProcessFailureError(for: output)
        }
        return output
    }

    /// 基于标准错误或封包 error 字段构造 Antigravity 通道失败错误并记录告警日志。
    func makeProcessFailureError(for output: ProcessOutput) -> SmartDesktopError {
        let reason = firstNonEmptyLine(in: output.stderr)
            ?? extractEnvelopeError(from: output.stdout)
            ?? "exit code \(output.exitCode)"
        AppLogger.warning(category: .llm, "Antigravity CLI failed", detail: "exit=\(output.exitCode) \(reason)")
        return .llmUnavailable("Antigravity CLI failed: \(reason)")
    }

    /// 按任务类型选择中等创造推理力度或低延迟确定性推理力度档位。
    private func effortLevel(for taskKind: LLMTaskKind) -> String {
        switch taskKind {
        case .widgetSandboxCodeGen, .rustPluginCodeGen, .agentStep:
            LLMConstants.agyEffortMedium
        case .contextSummarize, .layoutPlan, .widgetSchemaGen, .visualReview, .wallpaperImageGen:
            LLMConstants.agyEffortLow
        }
    }

    /// 从非零退出时的标准输出 JSON 封包中提取可选 error 字段文本。
    private func extractEnvelopeError(from stdout: String) -> String? {
        let decoder = JSONDecoder()
        if let direct = try? decoder.decode(AntigravityErrorPayload.self, from: Data(stdout.utf8)),
           let message = direct.error {
            return firstNonEmptyLine(in: message)
        }
        guard let start = stdout.firstIndex(of: "{"),
              let end = stdout.lastIndex(of: "}"),
              start <= end
        else {
            return nil
        }
        let sliced = String(stdout[start ... end])
        guard let recovered = try? decoder.decode(AntigravityErrorPayload.self, from: Data(sliced.utf8)),
              let message = recovered.error
        else {
            return nil
        }
        return firstNonEmptyLine(in: message)
    }

    /// 解析单次请求优先级覆盖后的有效模型名称。
    func resolvedModel(for request: LLMRequest) -> String? {
        let candidate = (request.preferredModel ?? modelOverride)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (candidate?.isEmpty == false) ? candidate : nil
    }

    /// 创建每次调用独立使用的空临时工作目录。
    func createEmptyTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(LLMConstants.agyTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 提取多行文本中的第一行非空白内容用于状态展示。
    private func firstNonEmptyLine(in text: String) -> String? {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    /// 将标准输出解码为 Antigravity JSON 封包，优先逆序扫描单行及 stream-json result 封包后再截断兜底。
    private static func decodeEnvelope(from stdout: String) throws -> AntigravityEnvelope {
        let decoder = JSONDecoder()
        if let direct = try? decoder.decode(AntigravityEnvelope.self, from: Data(stdout.utf8)) {
            return direct
        }
        if let lineDecoded = decodeEnvelopeFromLines(in: stdout, using: decoder) {
            return lineDecoded
        }
        if let start = stdout.firstIndex(of: "{"),
           let end = stdout.lastIndex(of: "}"),
           start <= end {
            let sliced = String(stdout[start ... end])
            if let recovered = try? decoder.decode(AntigravityEnvelope.self, from: Data(sliced.utf8)) {
                return recovered
            }
        }
        throw SmartDesktopError.llmInvalidOutput("Failed decoding Antigravity CLI JSON envelope")
    }

    /// 按逆序逐行尝试解码 Antigravity 单行封包或 stream-json 终态 result 内嵌封包。
    private static func decodeEnvelopeFromLines(
        in stdout: String,
        using decoder: JSONDecoder
    ) -> AntigravityEnvelope? {
        for rawLine in stdout.components(separatedBy: .newlines).reversed() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.hasPrefix("{") else {
                continue
            }
            let data = Data(trimmed.utf8)
            if let nested = try? decoder.decode(AntigravityStreamResultEnvelope.self, from: data) {
                return nested.result
            }
            if let direct = try? decoder.decode(AntigravityEnvelope.self, from: data) {
                return direct
            }
        }
        return nil
    }

    /// 将 structured_output 字段序列化为可供上游解码的标准 JSON 文本。
    private static func serializeStructuredOutput(_ value: JSONValue) throws -> String {
        if case let .string(text) = value {
            let cleaned = LLMProviderSupport.stripCodeFences(from: text)
            guard !cleaned.isEmpty else {
                throw SmartDesktopError.llmInvalidOutput("Antigravity structured_output string is empty")
            }
            return cleaned
        }
        let encoded = try JSONEncoder().encode(value)
        guard let json = String(data: encoded, encoding: .utf8), !json.isEmpty else {
            throw SmartDesktopError.llmInvalidOutput("Failed serializing Antigravity structured_output")
        }
        return json
    }
}

/// 映射 Antigravity CLI --output-format json 标准输出外层封包结构。
private struct AntigravityEnvelope: Decodable {
    let status: String
    let structuredOutput: JSONValue?
    let response: String?
    let thinking: String?
    let thought: String?
    let reasoning: String?
    let error: String?

    /// 定义 Antigravity 输出封包字段与蛇形键名的映射关系。
    private enum CodingKeys: String, CodingKey {
        case status
        case structuredOutput = "structured_output"
        case response
        case thinking
        case thought
        case reasoning
        case error
    }
}

/// 映射 Antigravity CLI stream-json 终态 result 行内嵌的封包结构。
private struct AntigravityStreamResultEnvelope: Decodable {
    let event: String?
    let result: AntigravityEnvelope
}

/// 映射 Antigravity CLI 失败输出封包中用于错误回退提取的 error 字段。
private struct AntigravityErrorPayload: Decodable {
    let error: String?
}

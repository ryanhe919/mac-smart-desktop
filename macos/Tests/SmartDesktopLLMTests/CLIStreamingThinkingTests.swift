// 验证 Antigravity CLI stream-json 与 Codex CLI --json 流式思考解析、去重与旧版参数回退。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 记录所有调用参数并支持逐行流式回调的 CLI 子进程测试桩。
private final class StreamingCLIProcessStub: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var capturedArgs: [[String]] = []
    private let handler: @Sendable ([String], Int, (@Sendable (String) -> Void)?) throws -> ProcessOutput

    /// 使用按调用序号产出进程输出与逐行回调的闭包初始化 CLI 测试桩。
    init(handler: @escaping @Sendable ([String], Int, (@Sendable (String) -> Void)?) throws -> ProcessOutput) {
        self.handler = handler
    }

    /// 转发四参数非流式调用至完整参数执行方法。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        try await run(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: currentDirectoryURL,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: timeoutSeconds
        )
    }

    /// 记录非流式调用参数并交由预设闭包返回输出。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let index = recordCall(arguments)
        return try handler(arguments, index, nil)
    }

    /// 记录流式调用参数、触发逐行输出回调并返回最终进程输出。
    func runStreaming(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval,
        onStdoutLine: @escaping @Sendable (String) -> Void
    ) async throws -> ProcessOutput {
        let index = recordCall(arguments)
        return try handler(arguments, index, onStdoutLine)
    }

    /// 返回迄今捕获的全部调用参数数组列表。
    func allArguments() -> [[String]] {
        lock.withLock { capturedArgs }
    }

    /// 线程安全登记本次调用参数并返回零基调用序号。
    private func recordCall(_ arguments: [String]) -> Int {
        lock.withLock {
            let index = capturedArgs.count
            capturedArgs.append(arguments)
            return index
        }
    }
}

/// 线程安全收集 CLI 通道派发的思考与工具活动事件的辅助记录器。
private final class CLIStreamEventRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var thinkingChunks: [String] = []
    private var toolActivities: [String] = []

    /// 分类记录单条流式思考或工具活动事件。
    func record(_ event: LLMStreamEvent) {
        lock.withLock {
            switch event {
            case let .thinkingDelta(text):
                thinkingChunks.append(text)
            case let .toolActivity(activity):
                toolActivities.append(activity)
            case .contentDelta:
                break
            }
        }
    }

    /// 返回已收集的全部思考片段拼接文本。
    func joinedThinking() -> String {
        lock.withLock { thinkingChunks.joined() }
    }

    /// 返回已收集的全部工具活动列表。
    func activities() -> [String] {
        lock.withLock { toolActivities }
    }
}

/// 覆盖 Antigravity CLI 与 Codex CLI 流式解析、旧版单行封包兼容与参数降级重试的测试套件。
@Suite
struct CLIStreamingThinkingTests {
    /// 验证 Antigravity CLI 解析 stream-json 思考、工具活动、正文与结果事件。
    @Test
    func antigravityStreamsThinkingToolActivityAndStructuredResult() async throws {
        let runner = StreamingCLIProcessStub { _, _, onLine in
            for line in LLMTestConstants.agyStreamJSONL.split(separator: "\n") {
                onLine?(String(line))
            }
            return ProcessOutput(exitCode: 0, stdout: LLMTestConstants.agyStreamJSONL, stderr: "")
        }
        let provider = makeAntigravityProvider(runner: runner)
        let recorder = CLIStreamEventRecorder()

        let response = try await provider.complete(makeCLIRequest()) { recorder.record($0) }
        #expect(response.content == LLMTestConstants.streamExpectedJSON)
        #expect(response.thinking == "检查当前桌面布局")
        #expect(recorder.joinedThinking() == "检查当前桌面布局")
        #expect(recorder.activities().contains { $0.contains("inspect_grid") })
        let args = try #require(runner.allArguments().first)
        #expect(args.contains(LLMConstants.agyFormatStreamJSON))
    }

    /// 验证 Antigravity CLI 兼容旧版单行 json 封包及 stream-json 不支持时自动回退 json 格式。
    @Test
    func antigravitySupportsLegacyEnvelopeAndFallsBackToJSONFormat() async throws {
        let legacyRunner = StreamingCLIProcessStub { _, _, onLine in
            onLine?(LLMTestConstants.agyLegacySingleLineJSON)
            return ProcessOutput(exitCode: 0, stdout: LLMTestConstants.agyLegacySingleLineJSON, stderr: "")
        }
        let legacyRecorder = CLIStreamEventRecorder()
        let legacyProvider = makeAntigravityProvider(runner: legacyRunner)
        let legacyResponse = try await legacyProvider.complete(makeCLIRequest()) { legacyRecorder.record($0) }
        #expect(legacyResponse.content == LLMTestConstants.streamExpectedJSON)
        #expect(legacyResponse.thinking == "旧版封包思考")
        #expect(legacyRecorder.joinedThinking() == "旧版封包思考")

        let fallbackRunner = StreamingCLIProcessStub { _, index, _ in
            if index == 0 {
                return ProcessOutput(exitCode: 2, stdout: "", stderr: LLMTestConstants.agyUnsupportedStreamStderr)
            }
            return ProcessOutput(exitCode: 0, stdout: LLMTestConstants.agyLegacySingleLineJSON, stderr: "")
        }
        let fallbackRecorder = CLIStreamEventRecorder()
        let fallbackProvider = makeAntigravityProvider(runner: fallbackRunner)
        let fallbackResponse = try await fallbackProvider.complete(makeCLIRequest()) { fallbackRecorder.record($0) }
        #expect(fallbackResponse.content == LLMTestConstants.streamExpectedJSON)
        #expect(fallbackResponse.thinking == "旧版封包思考")
        #expect(fallbackRecorder.joinedThinking() == "旧版封包思考")
        let calls = fallbackRunner.allArguments()
        #expect(calls.count == 2)
        #expect(calls[0].contains(LLMConstants.agyFormatStreamJSON))
        #expect(calls[1].contains(LLMConstants.agyFormatJSON))
    }

    /// 验证 Codex CLI 流式解析 reasoning 增量与条目去重、工具活动及 -o 缺失时回退 agent_message。
    @Test
    func codexStreamsDeduplicatedReasoningToolActivityAndAgentMessageFallback() async throws {
        let runner = StreamingCLIProcessStub { _, _, onLine in
            for line in LLMTestConstants.codexStreamJSONL.split(separator: "\n") {
                onLine?(String(line))
            }
            return ProcessOutput(exitCode: 0, stdout: LLMTestConstants.codexStreamJSONL, stderr: "")
        }
        let provider = makeCodexProvider(runner: runner)
        let recorder = CLIStreamEventRecorder()

        let response = try await provider.complete(makeCLIRequest()) { recorder.record($0) }
        #expect(response.content == LLMTestConstants.streamExpectedJSON)
        #expect(response.thinking == "先梳理目标阶段一与阶段二")
        #expect(recorder.joinedThinking() == "先梳理目标阶段一与阶段二")
        #expect(recorder.activities().contains { $0.contains("git status") })
        let args = try #require(runner.allArguments().first)
        #expect(args.contains(LLMConstants.codexFlagJSON))
        #expect(args.contains(LLMConstants.codexFlagReasoningSummary))
    }

    /// 验证 Codex CLI 在旧版仅拒绝 --reasoning-summary 时第 2 次重试保留全部隔离参数与 --json。
    @Test
    func codexFallsBackWhenLegacyCLIRejectsReasoningSummaryFlag() async throws {
        let runner = StreamingCLIProcessStub { _, index, onLine in
            if index == 0 {
                return ProcessOutput(exitCode: 2, stdout: "", stderr: LLMTestConstants.codexUnsupportedFlagStderr)
            }
            for line in LLMTestConstants.codexFallbackAgentMessageJSONL.split(separator: "\n") {
                onLine?(String(line))
            }
            return ProcessOutput(exitCode: 0, stdout: LLMTestConstants.codexFallbackAgentMessageJSONL, stderr: "")
        }
        let provider = makeCodexProvider(runner: runner)
        let recorder = CLIStreamEventRecorder()

        let response = try await provider.complete(makeCLIRequest()) { recorder.record($0) }
        #expect(response.content == LLMTestConstants.streamExpectedJSON)
        let calls = runner.allArguments()
        #expect(calls.count == 2)
        #expect(calls[0].contains(LLMConstants.codexFlagReasoningSummary))
        #expect(calls[1].contains(LLMConstants.codexFlagJSON))
        #expect(!calls[1].contains(LLMConstants.codexFlagReasoningSummary))
        #expect(calls[1].contains(LLMConstants.codexSandboxReadOnly))
        #expect(calls[1].contains(LLMConstants.codexFlagIgnoreUserConfig))
        #expect(calls[1].contains(LLMConstants.codexFlagIgnoreRules))
        #expect(calls[1].contains(LLMConstants.codexFlagNoSubagents))
        #expect(calls[1].contains(LLMConstants.codexFlagEffort))
    }

    /// 验证 Codex CLI 完整四档逐级降级并在末档非流式 -o 输出含 think 标签时自动补发思考增量。
    @Test
    func codexDegradesAcrossAllFourFallbackProfilesAndEmitsOutputFileThinkTag() async throws {
        let runner = StreamingCLIProcessStub { args, index, _ in
            if index == 0 {
                return ProcessOutput(exitCode: 2, stdout: "", stderr: LLMTestConstants.codexUnsupportedFlagStderr)
            }
            if index == 1 {
                return ProcessOutput(exitCode: 2, stdout: "", stderr: LLMTestConstants.codexUnsupportedIsolationStderr)
            }
            if index == 2 {
                return ProcessOutput(exitCode: 2, stdout: "", stderr: LLMTestConstants.codexUnsupportedJSONStderr)
            }
            if let outFlagIndex = args.firstIndex(of: LLMConstants.codexFlagOutputFile),
               outFlagIndex + 1 < args.count {
                let outputURL = URL(fileURLWithPath: args[outFlagIndex + 1])
                try Data(LLMTestConstants.codexOutputFileThinkPayload.utf8).write(to: outputURL)
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let provider = makeCodexProvider(runner: runner)
        let recorder = CLIStreamEventRecorder()

        let response = try await provider.complete(makeCLIRequest()) { recorder.record($0) }
        #expect(response.content == LLMTestConstants.streamExpectedJSON)
        #expect(response.thinking == LLMTestConstants.codexOutputFileExpectedThinking)
        #expect(recorder.joinedThinking() == LLMTestConstants.codexOutputFileExpectedThinking)

        let calls = runner.allArguments()
        #expect(calls.count == 4)
        #expect(calls[0].contains(LLMConstants.codexFlagIgnoreUserConfig))
        #expect(calls[0].contains(LLMConstants.codexFlagJSON))
        #expect(calls[0].contains(LLMConstants.codexFlagReasoningSummary))
        #expect(calls[1].contains(LLMConstants.codexFlagIgnoreUserConfig))
        #expect(calls[1].contains(LLMConstants.codexFlagJSON))
        #expect(!calls[1].contains(LLMConstants.codexFlagReasoningSummary))
        #expect(!calls[2].contains(LLMConstants.codexFlagIgnoreUserConfig))
        #expect(calls[2].contains(LLMConstants.codexFlagJSON))
        #expect(!calls[3].contains(LLMConstants.codexFlagIgnoreUserConfig))
        #expect(!calls[3].contains(LLMConstants.codexFlagJSON))
    }

    /// 验证 CodexStreamParser.finalize 在无流式推理但 -o 文件含 think 标签时补发 thinkingDelta 事件。
    @Test
    func codexStreamParserFinalizeEmitsThinkingDeltaFromOutputFileThinkTag() throws {
        let recorder = CLIStreamEventRecorder()
        let parser = CodexStreamParser { recorder.record($0) }

        let parsed = try #require(parser.finalize(outputFileContent: LLMTestConstants.codexOutputFileThinkPayload))
        #expect(parsed.content == LLMTestConstants.streamExpectedJSON)
        #expect(parsed.thinking == LLMTestConstants.codexOutputFileExpectedThinking)
        #expect(recorder.joinedThinking() == LLMTestConstants.codexOutputFileExpectedThinking)
    }

    /// 构造注入桩进程执行器与虚拟路径定位器的 Antigravity CLI 提供者。
    private func makeAntigravityProvider(runner: StreamingCLIProcessStub) -> AntigravityCLIProvider {
        AntigravityCLIProvider(
            processRunner: runner,
            binaryLocator: CLIBinaryLocator(isExecutable: { $0 == LLMTestConstants.cliFakeAgyPath }),
            customBinaryPath: LLMTestConstants.cliFakeAgyPath
        )
    }

    /// 构造注入桩进程执行器与虚拟路径定位器的 Codex CLI 提供者。
    private func makeCodexProvider(runner: StreamingCLIProcessStub) -> CodexCLIProvider {
        CodexCLIProvider(
            processRunner: runner,
            binaryLocator: CLIBinaryLocator(isExecutable: { $0 == LLMTestConstants.cliFakeCodexPath }),
            customBinaryPath: LLMTestConstants.cliFakeCodexPath
        )
    }

    /// 构造标准 CLI 流式测试请求样本。
    private func makeCLIRequest() -> LLMRequest {
        LLMRequest(
            taskKind: .agentStep,
            systemPrompt: LLMTestConstants.streamSystemPrompt,
            userPrompt: LLMTestConstants.streamUserPrompt
        )
    }
}

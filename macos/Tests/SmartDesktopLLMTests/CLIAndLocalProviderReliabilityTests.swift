// 验证 Antigravity CLI、Codex CLI 与 LocalLLMProvider 的超时参数、隔离回退及错误诊断能力。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖三类通道在微调超时治理、CLI 隔离降级重试与本地错误和模型探测上的测试套件。
@Suite
struct CLIAndLocalProviderReliabilityTests {
    /// 验证 AntigravityCLIProvider 默认 0s 传 --print-timeout 0s 与零子进程超时，显式正数超时仍正确钳制。
    @Test
    func antigravityCLIProviderPassesTieredEffortAndResolvedPrintTimeout() async throws {
        let runner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: LLMTestConstants.agyStructuredEnvelopeStdout, stderr: "")
        }
        let provider = AntigravityCLIProvider(processRunner: runner, binaryLocator: makeAgyLocator())

        _ = try await provider.complete(
            makeRequest(taskKind: .widgetSandboxCodeGen, timeoutSeconds: LLMConstants.sandboxWidgetTimeoutSeconds)
        )
        _ = try await provider.complete(
            makeRequest(taskKind: .visualReview, timeoutSeconds: LLMConstants.sandboxWidgetTimeoutSeconds)
        )
        _ = try await provider.complete(
            makeRequest(taskKind: .visualReview, timeoutSeconds: LLMTestConstants.explicitOverrideTimeoutSeconds)
        )

        let calls = runner.calls()
        #expect(calls.count == 3)
        let expectedEfforts = [LLMConstants.agyEffortMedium, LLMConstants.agyEffortLow, LLMConstants.agyEffortLow]
        let expectedPrintArgs = [
            LLMConstants.agyNoPrintTimeoutValue,
            LLMConstants.agyNoPrintTimeoutValue,
            LLMTestConstants.expectedExplicitPrintTimeoutArg,
        ]
        let expectedProcessTimeouts = [
            LLMConstants.noTimeoutSeconds,
            LLMConstants.noTimeoutSeconds,
            LLMTestConstants.explicitOverrideTimeoutSeconds + LLMConstants.cliProcessGraceSeconds,
        ]
        for (index, call) in calls.enumerated() {
            let effortIdx = try #require(call.arguments.firstIndex(of: LLMConstants.agyFlagEffort))
            let timeoutIdx = try #require(call.arguments.firstIndex(of: LLMConstants.agyFlagPrintTimeout))
            #expect(call.arguments[effortIdx + 1] == expectedEfforts[index])
            #expect(call.arguments[timeoutIdx + 1] == expectedPrintArgs[index])
            #expect(call.timeoutSeconds == expectedProcessTimeouts[index])
        }
    }

    /// 验证 AntigravityCLIProvider 非零退出且 stderr 为空时提取 stdout JSON 错误或回退退出码。
    @Test
    func antigravityCLIProviderExtractsEnvelopeErrorAndFallsBackToExitCode() async {
        await assertAgyFailureReason(
            exitCode: LLMTestConstants.agyFailureExitCodeA,
            stdout: LLMTestConstants.agyEnvelopeErrorStdout,
            expectedSnippet: LLMTestConstants.agyExpectedEnvelopeErrorReason
        )
        await assertAgyFailureReason(
            exitCode: LLMTestConstants.agyFailureExitCodeB,
            stdout: LLMTestConstants.agyInvalidStdoutText,
            expectedSnippet: LLMTestConstants.expectedExitCode2Fallback
        )
        await assertAgyFailureReason(
            exitCode: LLMTestConstants.agyFailureExitCodeC,
            stdout: LLMTestConstants.agyMissingErrorFieldStdout,
            expectedSnippet: LLMTestConstants.expectedExitCode3Fallback
        )
    }

    /// 验证 CodexCLIProvider 默认传入隔离与低档位参数并在旧版报 unexpected argument 时自动回退重试。
    @Test
    func codexCLIProviderPassesIsolationFlagsAndRetriesWithoutThemOnUnsupportedFlag() async throws {
        let defaultRunner = MultimodalProcessRunner { args, _ in
            try writeCodexOutput(for: args)
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let defaultProvider = CodexCLIProvider(processRunner: defaultRunner, binaryLocator: makeCodexLocator())
        _ = try await defaultProvider.complete(
            makeRequest(taskKind: .widgetSandboxCodeGen, timeoutSeconds: LLMConstants.sandboxWidgetTimeoutSeconds)
        )
        let defaultCall = try #require(defaultRunner.calls().first)
        try assertIsolationFlags(in: defaultCall.arguments, present: true)
        #expect(defaultCall.timeoutSeconds == LLMConstants.noTimeoutSeconds)

        let counter = InvocationCounter()
        let fallbackRunner = MultimodalProcessRunner { args, _ in
            if counter.next() == 1 {
                return ProcessOutput(
                    exitCode: LLMTestConstants.codexFailureExitCode,
                    stdout: "",
                    stderr: LLMTestConstants.codexUnexpectedArgStderr
                )
            }
            try writeCodexOutput(for: args)
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let fallbackProvider = CodexCLIProvider(processRunner: fallbackRunner, binaryLocator: makeCodexLocator())
        let response = try await fallbackProvider.complete(
            makeRequest(taskKind: .widgetSandboxCodeGen, timeoutSeconds: LLMConstants.sandboxWidgetTimeoutSeconds)
        )
        let fallbackCalls = fallbackRunner.calls()
        #expect(fallbackCalls.count == 2)
        try assertIsolationFlags(in: fallbackCalls[0].arguments, present: true)
        try assertIsolationFlags(in: fallbackCalls[1].arguments, present: false)
        #expect(response.content == LLMTestConstants.expectedCodexJSON)
    }

    /// 验证 CodexCLIProvider 首轮超时或普通非零错误不触发隔离回退重试且仅调用一次子进程。
    @Test
    func codexCLIProviderDoesNotRetryOnTimeoutOrOrdinaryError() async {
        let timeoutRunner = MultimodalProcessRunner { _, _ in
            ProcessOutput(
                exitCode: CoreConstants.processTimedOutExitCode,
                stdout: "",
                stderr: "",
                timedOut: true
            )
        }
        let timeoutProvider = CodexCLIProvider(processRunner: timeoutRunner, binaryLocator: makeCodexLocator())
        do {
            _ = try await timeoutProvider.complete(
                makeRequest(taskKind: .widgetSchemaGen, timeoutSeconds: LLMTestConstants.sampleTimeoutSeconds)
            )
            Issue.record("Expected llmUnavailable on Codex CLI timeout")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmUnavailable)
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
        #expect(timeoutRunner.calls().count == 1)

        let errorRunner = MultimodalProcessRunner { _, _ in
            ProcessOutput(
                exitCode: LLMTestConstants.codexOrdinaryExitCode,
                stdout: "",
                stderr: LLMTestConstants.codexOrdinaryErrorStderr
            )
        }
        let errorProvider = CodexCLIProvider(processRunner: errorRunner, binaryLocator: makeCodexLocator())
        do {
            _ = try await errorProvider.complete(
                makeRequest(taskKind: .widgetSchemaGen, timeoutSeconds: LLMTestConstants.sampleTimeoutSeconds)
            )
            Issue.record("Expected llmUnavailable on ordinary Codex CLI failure")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmUnavailable)
            #expect(error.userMessage.contains(LLMTestConstants.codexOrdinaryErrorStderr))
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
        #expect(errorRunner.calls().count == 1)
    }

    /// 验证 LocalLLMProvider 解析 Ollama 与 OpenAI 非 2xx 错误正文并安全截断超长错误体。
    @Test
    func localLLMProviderExtractsAndTruncatesNon2xxErrorBodies() async {
        await assertLocalHTTPError(
            protocolKind: .ollama,
            statusCode: LLMTestConstants.httpStatusNotFound,
            body: LLMTestConstants.ollamaNotFoundErrorBody,
            expectedSnippets: [
                LLMTestConstants.httpStatusNotFoundLabel,
                LLMTestConstants.expectedOllamaNotFoundDetail,
            ],
            excludedSnippet: nil
        )
        await assertLocalHTTPError(
            protocolKind: .openAICompatible,
            statusCode: LLMTestConstants.httpStatusBadRequest,
            body: LLMTestConstants.openAINestedErrorBody,
            expectedSnippets: [
                LLMTestConstants.httpStatusBadRequestLabel,
                LLMTestConstants.expectedOpenAINestedDetail,
            ],
            excludedSnippet: nil
        )
        let longText = String(
            repeating: LLMTestConstants.overlongErrorPadChar,
            count: LLMTestConstants.overlongErrorRepeatCount
        ) + LLMTestConstants.overlongErrorTailSentinel
        let longBody = "{\"error\":\"\(longText)\"}"
        let expectedPrefix = String(
            repeating: LLMTestConstants.overlongErrorPadChar,
            count: LLMConstants.maxLocalErrorDetailLength
        )
        await assertLocalHTTPError(
            protocolKind: .ollama,
            statusCode: LLMTestConstants.httpStatusBadRequest,
            body: longBody,
            expectedSnippets: [LLMTestConstants.httpStatusBadRequestLabel, expectedPrefix],
            excludedSnippet: LLMTestConstants.overlongErrorTailSentinel
        )
    }

    /// 验证 LocalLLMProvider 健康检查的 Ollama :latest 匹配、缺模型前三项预览与 OpenAI 严格匹配规则。
    @Test
    func localLLMProviderHealthCheckValidatesLatestTagAndMissingModelPreview() async {
        let ollamaLatestTransport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMTestConstants.httpStatusOK,
                data: Data(LLMTestConstants.ollamaLatestTagsJSON.utf8)
            )
        }
        let ollamaLatest = LocalLLMProvider(
            protocolKind: .ollama,
            modelName: LLMTestConstants.localUntaggedModelName,
            transport: ollamaLatestTransport
        )
        let readyHealth = await ollamaLatest.healthCheck()
        #expect(readyHealth.status == .ready)

        let missingTransport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMTestConstants.httpStatusOK,
                data: Data(LLMTestConstants.ollamaFourModelsTagsJSON.utf8)
            )
        }
        let missingProvider = LocalLLMProvider(
            protocolKind: .ollama,
            modelName: LLMTestConstants.ollamaModelName,
            transport: missingTransport
        )
        let missingHealth = await missingProvider.healthCheck()
        #expect(missingHealth.status == .misconfigured)
        #expect(missingHealth.detail.contains(LLMTestConstants.expectedMissingModelPrefix))
        #expect(missingHealth.detail.contains(LLMTestConstants.ollamaModelName))
        #expect(missingHealth.detail.contains(LLMTestConstants.expectedPreviewModel1))
        #expect(missingHealth.detail.contains(LLMTestConstants.expectedPreviewModel3))
        #expect(!missingHealth.detail.contains(LLMTestConstants.excludedPreviewModel4))

        let openAITransport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMTestConstants.httpStatusOK,
                data: Data(LLMTestConstants.openAILatestModelsJSON.utf8)
            )
        }
        let openAIProvider = LocalLLMProvider(
            protocolKind: .openAICompatible,
            baseURL: LLMTestConstants.openAIBaseURL,
            modelName: LLMTestConstants.localUntaggedModelName,
            transport: openAITransport
        )
        let openAIHealth = await openAIProvider.healthCheck()
        #expect(openAIHealth.status == .misconfigured)
    }

    /// 断言 Antigravity 非零退出且空 stderr 时抛出包含预期原因片段的 llmUnavailable 错误。
    private func assertAgyFailureReason(exitCode: Int32, stdout: String, expectedSnippet: String) async {
        let runner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: exitCode, stdout: stdout, stderr: "")
        }
        let provider = AntigravityCLIProvider(processRunner: runner, binaryLocator: makeAgyLocator())
        do {
            _ = try await provider.complete(
                makeRequest(taskKind: .widgetSchemaGen, timeoutSeconds: LLMTestConstants.sampleTimeoutSeconds)
            )
            Issue.record("Expected llmUnavailable for non-zero Antigravity CLI exit")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmUnavailable)
            #expect(error.userMessage.contains(expectedSnippet))
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
    }

    /// 断言 Codex 参数数组中四项隔离与预期推理档位参数同时存在或同时缺席。
    private func assertIsolationFlags(
        in arguments: [String],
        present: Bool,
        expectedEffort: String = LLMConstants.codexEffortMedium
    ) throws {
        #expect(arguments.contains(LLMConstants.codexFlagIgnoreUserConfig) == present)
        #expect(arguments.contains(LLMConstants.codexFlagIgnoreRules) == present)
        #expect(arguments.contains(LLMConstants.codexFlagNoSubagents) == present)
        #expect(arguments.contains(LLMConstants.codexFlagEffort) == present)
        if present {
            let effortIdx = try #require(arguments.firstIndex(of: LLMConstants.codexFlagEffort))
            #expect(arguments[effortIdx + 1] == expectedEffort)
        }
    }

    /// 断言 LocalLLMProvider 在指定非 2xx 响应体下抛出含预期片段且不含截断尾部的不可用错误。
    private func assertLocalHTTPError(
        protocolKind: LocalLLMProtocol,
        statusCode: Int,
        body: String,
        expectedSnippets: [String],
        excludedSnippet: String?
    ) async {
        let transport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(statusCode: statusCode, data: Data(body.utf8))
        }
        let baseURL = protocolKind == .ollama ? LLMTestConstants.ollamaBaseURL : LLMTestConstants.openAIBaseURL
        let model = protocolKind == .ollama ? LLMTestConstants.ollamaModelName : LLMTestConstants.openAIModelName
        let provider = LocalLLMProvider(
            protocolKind: protocolKind,
            baseURL: baseURL,
            modelName: model,
            transport: transport
        )
        do {
            _ = try await provider.complete(
                makeRequest(taskKind: .widgetSchemaGen, timeoutSeconds: LLMTestConstants.sampleTimeoutSeconds)
            )
            Issue.record("Expected llmUnavailable for non-2xx Local LLM response")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmUnavailable)
            for snippet in expectedSnippets {
                #expect(error.userMessage.contains(snippet))
            }
            if let excludedSnippet {
                #expect(!error.userMessage.contains(excludedSnippet))
            }
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
    }

    /// 将模拟 Codex 结构化输出写入命令行参数指定的 -o 目标文件路径。
    private func writeCodexOutput(for arguments: [String]) throws {
        if let outIdx = arguments.firstIndex(of: LLMConstants.codexFlagOutputFile),
           arguments.indices.contains(outIdx + 1) {
            try Data(LLMTestConstants.codexOutputFilePayload.utf8).write(
                to: URL(fileURLWithPath: arguments[outIdx + 1])
            )
        }
    }

    /// 构造仅命中模拟 Antigravity 二进制绝对路径的定位器夹具。
    private func makeAgyLocator() -> CLIBinaryLocator {
        CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) { path in
            path == LLMTestConstants.fakeAgyBinaryPath
        }
    }

    /// 构造仅命中模拟 Codex 二进制绝对路径的定位器夹具。
    private func makeCodexLocator() -> CLIBinaryLocator {
        CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) { path in
            path == LLMTestConstants.fakeCodexBinaryPath
        }
    }

    /// 构造携带指定任务类型与超时秒数的精简大模型推理请求。
    private func makeRequest(taskKind: LLMTaskKind, timeoutSeconds: TimeInterval) -> LLMRequest {
        LLMRequest(
            taskKind: taskKind,
            systemPrompt: LLMTestConstants.sampleSystemPrompt,
            userPrompt: LLMTestConstants.sampleUserPrompt,
            jsonSchema: LLMTestConstants.sampleJSONSchema,
            timeoutSeconds: timeoutSeconds
        )
    }
}

/// 线程安全递增记录单次测试中子进程调用序号的轻量计数器。
private final class InvocationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    /// 递增并返回本次调用从 1 起始的序号。
    func next() -> Int {
        lock.withLock {
            count += 1
            return count
        }
    }
}

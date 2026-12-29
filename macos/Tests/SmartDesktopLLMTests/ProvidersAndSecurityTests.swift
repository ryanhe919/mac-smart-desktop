// 验证隐私脱敏器以及 Antigravity CLI、Codex CLI、本地模型与 Gemini 四类通道的协议与隔离安全。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 记录单次子进程调用完整参数与调用时刻临时目录状态的观测模型。
private struct CapturedProcessCall: Sendable {
    let executablePath: String
    let arguments: [String]
    let workingDirectory: URL?
    let workingDirExistedDuringRun: Bool
    let workingDirEntryCountDuringRun: Int
}

/// 替代真实系统子进程并支持在运行期间检查临时目录或写入输出文件的测试桩。
private final class MockCLIProcessRunner: ProcessRunnerProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var recordedCalls: [CapturedProcessCall] = []
    private let handler: @Sendable (String, [String], URL?) throws -> ProcessOutput

    /// 使用可自定义输出与副作用的处理闭包初始化子进程测试桩。
    init(handler: @escaping @Sendable (String, [String], URL?) throws -> ProcessOutput) {
        self.handler = handler
    }

    /// 转发基础四参数调用至完整参数执行方法。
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

    /// 记录入参及运行期临时目录内容后交由预设闭包产出确定性进程输出。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let existed = workingDirectory.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        let entries = workingDirectory.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        let call = CapturedProcessCall(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: workingDirectory,
            workingDirExistedDuringRun: existed,
            workingDirEntryCountDuringRun: entries.count
        )
        lock.withLock { recordedCalls.append(call) }
        return try handler(executablePath, arguments, workingDirectory)
    }

    /// 返回迄今捕获的全部子进程调用记录快照。
    func calls() -> [CapturedProcessCall] {
        lock.withLock { recordedCalls }
    }
}

/// 替代真实网络请求的线程安全异步 HTTP 传输测试桩。
private final class MockHTTPTransport: HTTPTransportProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var capturedRequests: [URLRequest] = []
    private let handler: @Sendable (URLRequest) throws -> HTTPResponsePayload

    /// 使用按请求动态返回状态码与字节体的处理闭包初始化 HTTP 测试桩。
    init(handler: @escaping @Sendable (URLRequest) throws -> HTTPResponsePayload) {
        self.handler = handler
    }

    /// 记录请求对象并返回测试桩构造的确定性 HTTP 响应负载。
    func send(_ request: URLRequest) async throws -> HTTPResponsePayload {
        lock.withLock { capturedRequests.append(request) }
        return try handler(request)
    }

    /// 返回迄今捕获的全部 HTTP 请求列表。
    func requests() -> [URLRequest] {
        lock.withLock { capturedRequests }
    }
}

/// 在内存中隔离保存与读取 API Key 以替代真实系统 Keychain 的测试凭据库。
private final class InMemoryCredentialStore: CredentialStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: String]

    /// 使用初始账户密钥字典初始化内存凭据库。
    init(initial: [String: String] = [:]) {
        storage = initial
    }

    /// 读取内存中指定账户对应的密钥文本。
    func loadAPIKey(for account: String) throws -> String? {
        lock.withLock { storage[account] }
    }

    /// 写入或更新内存中指定账户对应的密钥文本。
    func saveAPIKey(_ apiKey: String, for account: String) throws {
        lock.withLock { storage[account] = apiKey }
    }

    /// 移除内存中指定账户对应的密钥记录。
    func deleteAPIKey(for account: String) throws {
        lock.withLock { _ = storage.removeValue(forKey: account) }
    }
}

/// 按调用次数依次返回预设时间戳以验证毫秒耗时计算的步进测试时钟。
private final class SteppingClock: ClockProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private let timestamps: [TimeInterval]
    private var index = 0

    /// 使用按序消费的 Unix 秒级时间戳数组初始化步进时钟。
    init(timestamps: [TimeInterval]) {
        self.timestamps = timestamps
    }

    /// 返回当前步进位置对应的时间日期并推进索引至末尾。
    func now() -> Date {
        let seconds = lock.withLock { () -> TimeInterval in
            let safeIndex = min(index, max(0, timestamps.count - 1))
            index += 1
            return timestamps[safeIndex]
        }
        return Date(timeIntervalSince1970: seconds)
    }
}

/// 覆盖 PrivacyRedactor 与四类 LLMProvider 协议解析、安全隔离与连通性检查的测试套件。
@Suite
struct ProvidersAndSecurityTests {
    /// 验证 PrivacyRedactor 脱敏主目录路径、五类凭据模式、黑名单域名及查询串剥离。
    @Test
    func privacyRedactorSanitizesHomePathSecretsAndBlockedDomains() {
        let redactor = PrivacyRedactor(homeDirectoryPath: LLMTestConstants.fakeHomeDir)
        let rawText = [
            LLMTestConstants.sampleProjectPath,
            LLMTestConstants.sampleGeminiKey,
            LLMTestConstants.sampleOpenAIKey,
            LLMTestConstants.sampleGitHubToken,
            LLMTestConstants.sampleBearerToken,
            LLMTestConstants.samplePasswordAssignment,
            LLMTestConstants.sampleBlockedURL,
            LLMTestConstants.sampleBlockedBareDomain,
        ].joined(separator: " ")

        let redacted = redactor.redactText(rawText)
        #expect(redactor.redactPath(LLMTestConstants.sampleProjectPath) == LLMTestConstants.expectedRedactedPath)
        #expect(!redacted.contains(LLMTestConstants.fakeHomeDir))
        #expect(!redacted.contains(LLMTestConstants.sampleGeminiKey))
        #expect(!redacted.contains(LLMTestConstants.sampleOpenAIKey))
        #expect(!redacted.contains(LLMTestConstants.sampleGitHubToken))
        #expect(!redacted.contains(LLMTestConstants.leakedBearerSnippet))
        #expect(!redacted.contains(LLMTestConstants.leakedPasswordSnippet))
        #expect(!redacted.contains(LLMTestConstants.leakedBlockedDomainSnippet))
        #expect(!redacted.contains(LLMTestConstants.sampleBlockedBareDomain))
        #expect(redacted.contains(LLMConstants.redactedAPIKeyToken))
        #expect(redacted.contains(LLMConstants.redactedSecretToken))
        #expect(redacted.contains(LLMConstants.redactedValueToken))
        #expect(redacted.contains(LLMConstants.redactedPrivateURLToken))
        #expect(redacted.contains(LLMConstants.redactedDomainToken))
        #expect(redactor.isDomainBlocked(LLMTestConstants.sampleBlockedURL))
        #expect(redactor.redactURL(LLMTestConstants.sampleBlockedURL) == nil)
        #expect(redactor.redactURL(LLMTestConstants.sampleSafeURLWithQuery) == LLMTestConstants.expectedSanitizedSafeURL)
    }

    /// 验证 AntigravityCLIProvider 零 Shell 参数数组、空临时目录创建清理与 structured_output 优先提取。
    @Test
    func antigravityCLIProviderUsesIsolatedTempDirAndExtractsStructuredOutput() async throws {
        let runner = MockCLIProcessRunner { _, args, _ in
            if args == [LLMConstants.cliVersionFlag] {
                return ProcessOutput(exitCode: 0, stdout: LLMTestConstants.agyVersionOutput, stderr: "")
            }
            return ProcessOutput(exitCode: 0, stdout: LLMTestConstants.agyStructuredEnvelopeStdout, stderr: "")
        }
        let locator = makeLocator(executablePaths: [LLMTestConstants.fakeAgyBinaryPath])
        let clock = SteppingClock(timestamps: [
            LLMTestConstants.fixedStartEpochSeconds,
            LLMTestConstants.fixedEndEpochSeconds,
        ])
        let provider = AntigravityCLIProvider(
            processRunner: runner,
            binaryLocator: locator,
            modelOverride: LLMTestConstants.sampleAgyModel,
            clock: clock
        )
        let request = makeSampleRequest(taskKind: .widgetSandboxCodeGen)
        let response = try await provider.complete(request)
        let call = try #require(runner.calls().first)
        let workdir = try #require(call.workingDirectory)

        #expect(call.executablePath == LLMTestConstants.fakeAgyBinaryPath)
        #expect(call.workingDirExistedDuringRun)
        #expect(call.workingDirEntryCountDuringRun == 0)
        #expect(!FileManager.default.fileExists(atPath: workdir.path))
        #expect(call.arguments.contains(LLMConstants.agyFlagOutputFormat))
        #expect(call.arguments.contains(LLMConstants.agyFormatJSON))
        #expect(call.arguments.contains(LLMConstants.agyFlagJSONSchema))
        #expect(call.arguments.contains(LLMConstants.agyFlagDisableSlashCommands))
        #expect(call.arguments.contains(LLMConstants.agyFlagSandbox))
        #expect(call.arguments.contains(LLMConstants.agyFlagPrint))
        #expect(call.arguments.contains(LLMTestConstants.sampleAgyModel))
        #expect(response.providerId == LLMConstants.providerIdAntigravity)
        #expect(response.modelName == LLMTestConstants.sampleAgyModel)
        #expect(response.latencyMs == LLMTestConstants.expectedLatencyMs)
        #expect(response.content.contains(LLMTestConstants.expectedAgyTitleFragment))

        let health = await provider.healthCheck()
        #expect(health.status == .ready)
        #expect(health.resolvedBinaryPath == LLMTestConstants.fakeAgyBinaryPath)
    }

    /// 验证 AntigravityCLIProvider 在 structured_output 为空时回退 response 并拦截非 SUCCESS 状态。
    @Test
    func antigravityCLIProviderFallsBackToResponseAndRejectsErrorStatus() throws {
        let fallback = try AntigravityCLIProvider.extractStructuredContent(
            from: LLMTestConstants.agyFallbackResponseStdout
        )
        #expect(fallback == LLMTestConstants.expectedAgyFallbackJSON)

        do {
            _ = try AntigravityCLIProvider.extractStructuredContent(from: LLMTestConstants.agyFailureEnvelopeStdout)
            Issue.record("Expected llmInvalidOutput for non-SUCCESS Antigravity envelope")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmInvalidOutput)
        }
    }

    /// 验证 CodexCLIProvider 参数数组、仅从 -o 输出文件读取免疫噪声明 stdout 与临时目录清理。
    @Test
    func codexCLIProviderReadsOutputFileIgnoringNoisyStdoutAndCleansTempDir() async throws {
        let runner = MockCLIProcessRunner { _, args, _ in
            if args == [LLMConstants.cliVersionFlag] {
                return ProcessOutput(exitCode: 0, stdout: LLMTestConstants.codexVersionOutput, stderr: "")
            }
            if let outFlagIndex = args.firstIndex(of: LLMConstants.codexFlagOutputFile),
               args.indices.contains(outFlagIndex + 1) {
                let outURL = URL(fileURLWithPath: args[outFlagIndex + 1])
                try Data(LLMTestConstants.codexOutputFilePayload.utf8).write(to: outURL)
            }
            return ProcessOutput(exitCode: 0, stdout: LLMTestConstants.codexNoisyStdout, stderr: "")
        }
        let locator = makeLocator(executablePaths: [LLMTestConstants.fakeCodexBinaryPath])
        let provider = CodexCLIProvider(
            processRunner: runner,
            binaryLocator: locator,
            modelOverride: LLMTestConstants.sampleCodexModel
        )
        let response = try await provider.complete(makeSampleRequest(taskKind: .widgetSchemaGen))
        let call = try #require(runner.calls().first)
        let workdir = try #require(call.workingDirectory)

        #expect(call.executablePath == LLMTestConstants.fakeCodexBinaryPath)
        #expect(call.workingDirExistedDuringRun)
        #expect(!FileManager.default.fileExists(atPath: workdir.path))
        #expect(call.arguments.first == LLMConstants.codexSubcommandExec)
        #expect(call.arguments.contains(LLMConstants.codexFlagWorkdir))
        #expect(call.arguments.contains(workdir.path))
        #expect(call.arguments.contains(LLMConstants.codexFlagEphemeral))
        #expect(call.arguments.contains(LLMConstants.codexFlagSkipGitCheck))
        #expect(call.arguments.contains(LLMConstants.codexFlagSandbox))
        #expect(call.arguments.contains(LLMConstants.codexSandboxReadOnly))
        #expect(call.arguments.contains(LLMConstants.codexFlagOutputSchema))
        #expect(call.arguments.contains(LLMConstants.codexFlagOutputFile))
        #expect(response.content == LLMTestConstants.expectedCodexJSON)

        let health = await provider.healthCheck()
        #expect(health.status == .ready)
        #expect(health.resolvedBinaryPath == LLMTestConstants.fakeCodexBinaryPath)
    }

    /// 验证 LocalLLMProvider 完整覆盖 Ollama 协议与 OpenAI 兼容端点的补全、模型拉取及健康检查。
    @Test
    func localLLMProviderSupportsOllamaAndOpenAICompatibleProtocols() async throws {
        let ollamaTransport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            let body = path == LLMConstants.ollamaTagsPath
                ? LLMTestConstants.ollamaTagsResponseJSON
                : LLMTestConstants.ollamaChatResponseJSON
            return HTTPResponsePayload(statusCode: LLMTestConstants.httpStatusOK, data: Data(body.utf8))
        }
        let ollama = LocalLLMProvider(
            protocolKind: .ollama,
            baseURL: LLMTestConstants.ollamaBaseURL,
            modelName: LLMTestConstants.ollamaModelName,
            transport: ollamaTransport
        )
        let ollamaResp = try await ollama.complete(makeSampleRequest(taskKind: .contextSummarize))
        let ollamaModels = try await ollama.listModels()
        let ollamaHealth = await ollama.healthCheck()
        #expect(ollamaResp.content == LLMTestConstants.expectedSimpleOKJSON)
        #expect(ollamaModels == [LLMTestConstants.secondaryOllamaModelName, LLMTestConstants.ollamaModelName])
        #expect(ollamaHealth.status == .ready)
        #expect(ollamaTransport.requests().first?.url?.path == LLMConstants.ollamaChatPath)

        let openAITransport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            let body = path == LLMConstants.openAIModelsPath
                ? LLMTestConstants.openAIModelsResponseJSON
                : LLMTestConstants.openAIChatResponseJSON
            return HTTPResponsePayload(statusCode: LLMTestConstants.httpStatusOK, data: Data(body.utf8))
        }
        let openAI = LocalLLMProvider(
            protocolKind: .openAICompatible,
            baseURL: LLMTestConstants.openAIBaseURLWithV1,
            modelName: LLMTestConstants.openAIModelName,
            transport: openAITransport
        )
        let openAIResp = try await openAI.complete(makeSampleRequest(taskKind: .widgetSchemaGen))
        let openAIHealth = await openAI.healthCheck()
        #expect(openAIResp.content == LLMTestConstants.expectedSimpleOKJSON)
        #expect(openAIHealth.status == .ready)
        #expect(openAITransport.requests().first?.url?.path == LLMConstants.openAIChatPath)
    }

    /// 验证 LocalLLMProvider 在本地服务在线但无已安装模型时返回 misconfigured 状态。
    @Test
    func localLLMProviderReportsMisconfiguredWhenNoModelsInstalled() async {
        let transport = MockHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMTestConstants.httpStatusOK,
                data: Data(LLMTestConstants.emptyOllamaTagsJSON.utf8)
            )
        }
        let provider = LocalLLMProvider(protocolKind: .ollama, transport: transport)
        let health = await provider.healthCheck()
        #expect(health.status == .misconfigured)
    }

    /// 验证 GeminiAPIProvider 经请求头发送密钥、按任务切换 Flash/Pro 模型及缺密钥返回不可用错误。
    @Test
    func geminiAPIProviderSendsHeaderSelectsModelByTaskAndHandlesMissingKey() async throws {
        let store = InMemoryCredentialStore(initial: [
            LLMConstants.geminiAPIKeyAccount: LLMTestConstants.sampleGeminiKey,
        ])
        let transport = MockHTTPTransport { _ in
            HTTPResponsePayload(
                statusCode: LLMTestConstants.httpStatusOK,
                data: Data(LLMTestConstants.geminiResponseJSON.utf8)
            )
        }
        let provider = GeminiAPIProvider(
            credentialStore: store,
            fastModel: LLMTestConstants.geminiFastModel,
            proModel: LLMTestConstants.geminiProModel,
            transport: transport
        )
        let fastResp = try await provider.complete(makeSampleRequest(taskKind: .widgetSchemaGen))
        let proResp = try await provider.complete(makeSampleRequest(taskKind: .widgetSandboxCodeGen))
        let requests = transport.requests()

        #expect(fastResp.modelName == LLMTestConstants.geminiFastModel)
        #expect(proResp.modelName == LLMTestConstants.geminiProModel)
        #expect(requests.count == 2)
        #expect(requests[0].value(forHTTPHeaderField: LLMConstants.headerGeminiAPIKey) == LLMTestConstants.sampleGeminiKey)
        #expect(requests[0].url?.query == nil)
        #expect(requests[0].url?.absoluteString.contains(LLMTestConstants.geminiFastModel) == true)
        #expect(requests[1].url?.absoluteString.contains(LLMTestConstants.geminiProModel) == true)
        let readyHealth = await provider.healthCheck()
        #expect(readyHealth.status == .ready)

        try store.deleteGeminiAPIKey()
        let misconfiguredHealth = await provider.healthCheck()
        #expect(misconfiguredHealth.status == .misconfigured)
        do {
            _ = try await provider.complete(makeSampleRequest(taskKind: .contextSummarize))
            Issue.record("Expected llmUnavailable when Gemini API Key is missing")
        } catch let error as SmartDesktopError {
            #expect(error.code == .llmUnavailable)
        }
    }

    /// 构造仅对给定绝对路径返回可执行的确定性 CLI 二进制定位器。
    private func makeLocator(executablePaths: Set<String>) -> CLIBinaryLocator {
        CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) { path in
            executablePaths.contains(path)
        }
    }

    /// 构造附带紧凑 JSON Schema 的标准大模型通道测试请求。
    private func makeSampleRequest(taskKind: LLMTaskKind) -> LLMRequest {
        LLMRequest(
            taskKind: taskKind,
            systemPrompt: LLMTestConstants.sampleSystemPrompt,
            userPrompt: LLMTestConstants.sampleUserPrompt,
            jsonSchema: LLMTestConstants.sampleJSONSchema,
            timeoutSeconds: LLMTestConstants.sampleTimeoutSeconds
        )
    }
}

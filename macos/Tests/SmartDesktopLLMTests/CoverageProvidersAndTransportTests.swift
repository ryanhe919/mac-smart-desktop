// 深度验证 URLSessionHTTPTransport、CLIBinaryLocator、Keychain 与四通道 Provider 全部故障与边界路径。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopLLM

/// 覆盖 HTTP 传输、二进制定位、Keychain 隔离存取与四大 Provider 全量故障分支的测试套件。
@Suite(.serialized)
struct CoverageProvidersAndTransportTests {
    /// 验证 URLSessionHTTPTransport 的 send 与 sendStreaming 在 200、500 与非 HTTP 响应下的行为。
    @Test
    func urlSessionHTTPTransportHandlesSuccessStreamingErrorAndNonHTTPResponse() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockCoverageURLProtocol.self]
        let transport = URLSessionHTTPTransport(session: URLSession(configuration: config))
        let url = try #require(URL(string: LLMTestConstants.covStreamURL))
        let request = URLRequest(url: url)

        MockCoverageURLProtocol.setHandler { req in
            let http = HTTPURLResponse(
                url: req.url ?? url,
                statusCode: LLMTestConstants.covHTTPStatusOK,
                httpVersion: nil,
                headerFields: nil
            )
            return try (#require(http), Data(LLMTestConstants.covStreamHeaderLine.utf8))
        }
        let plain = try await transport.send(request)
        #expect(plain.statusCode == LLMTestConstants.covHTTPStatusOK)

        let collected = NSLock()
        nonisolated(unsafe) var lines: [String] = []
        let streamed = try await transport.sendStreaming(request) { line in
            collected.withLock { lines.append(line) }
        }
        #expect(streamed.statusCode == LLMTestConstants.covHTTPStatusOK)
        #expect(lines == ["data: {\"ok\":true}", "second-line", "trailing-chunk"])

        MockCoverageURLProtocol.setHandler { req in
            let http = HTTPURLResponse(
                url: req.url ?? url,
                statusCode: LLMTestConstants.covHTTPStatusServerError,
                httpVersion: nil,
                headerFields: nil
            )
            return try (#require(http), Data(LLMTestConstants.covStreamErrorBody.utf8))
        }
        let errorPayload = try await transport.sendStreaming(request) { _ in }
        #expect(errorPayload.statusCode == LLMTestConstants.covHTTPStatusServerError)
        #expect(String(data: errorPayload.data, encoding: .utf8) == LLMTestConstants.covStreamErrorBody)

        MockCoverageURLProtocol.setHandler { req in
            let nonHTTP = URLResponse(
                url: req.url ?? url,
                mimeType: nil,
                expectedContentLength: 0,
                textEncodingName: nil
            )
            return (nonHTTP, Data())
        }
        await #expect(throws: SmartDesktopError.self) {
            _ = try await transport.send(request)
        }
        await #expect(throws: SmartDesktopError.self) {
            _ = try await transport.sendStreaming(request) { _ in }
        }
        MockCoverageURLProtocol.setHandler(nil)
    }

    /// 验证 CLIBinaryLocator、LLMRequest、ProviderHealth、默认流式回退与附件文件名清洗边界。
    @Test
    func llmProviderSupportAndLocatorCoverFallbackDefaultsAndEdgePaths() async throws {
        let missingLocator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.covMockHomePath) { _ in false }
        #expect(missingLocator.locate(binaryName: LLMTestConstants.covMissingBinaryName) == nil)
        let tildeLocator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.covMockHomePath) { path in
            path == LLMTestConstants.covExpandedCustomPath
        }
        #expect(
            tildeLocator.locate(
                binaryName: LLMTestConstants.covMissingBinaryName,
                customPath: LLMTestConstants.covTildeCustomPath
            ) == LLMTestConstants.covExpandedCustomPath
        )

        let req = LLMRequest(taskKind: .agentStep, systemPrompt: "   ", userPrompt: "only-user")
        #expect(req.combinedCLIPrompt() == "only-user")
        let stub = DefaultStreamFallbackProvider()
        #expect(await stub.healthCheck().isAvailable)
        let lock = NSLock()
        nonisolated(unsafe) var events: [LLMStreamEvent] = []
        _ = try await stub.complete(req) { event in lock.withLock { events.append(event) } }
        #expect(events == [.thinkingDelta(LLMTestConstants.covStreamEventChunkThinking)])

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let urls = try LLMProviderSupport.writeAttachments(
            [LLMImageAttachment(data: Data([1, 2, 3]), filename: "   ")],
            in: tempDir
        )
        #expect(urls.first?.lastPathComponent.hasPrefix(LLMConstants.visualPreviewFilePrefix) == true)
    }

    /// 验证 writeAttachments 彻底拒绝各类点号穿越与空尾段路径，并准确提取合法末端文件名。
    @Test
    func writeAttachmentsRejectsTraversalSegmentsAndExtractsSafeLeafFilename() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let allFilenames = LLMTestConstants.covUnsafeAttachmentFilenames
            + [LLMTestConstants.covNestedSafeAttachmentFilename]
        let attachments = allFilenames.map { LLMImageAttachment(data: Data([0x89, 0x50]), filename: $0) }
        let writtenURLs = try LLMProviderSupport.writeAttachments(attachments, in: tempDir)
        #expect(writtenURLs.count == allFilenames.count)

        let unsafeCount = LLMTestConstants.covUnsafeAttachmentFilenames.count
        for index in 0 ..< unsafeCount {
            let expectedName = "\(LLMConstants.visualPreviewFilePrefix)\(index).\(LLMConstants.visualPreviewFileExtension)"
            #expect(writtenURLs[index].lastPathComponent == expectedName)
            #expect(writtenURLs[index].deletingLastPathComponent().standardizedFileURL == tempDir.standardizedFileURL)
            #expect(FileManager.default.fileExists(atPath: writtenURLs[index].path))
        }
        let safeURL = writtenURLs[unsafeCount]
        #expect(safeURL.lastPathComponent == LLMTestConstants.covExpectedExtractedAttachmentFilename)
        #expect(safeURL.deletingLastPathComponent().standardizedFileURL == tempDir.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: safeURL.path))
    }

    /// 验证 HTTPTransportProtocol 默认 sendStreaming 扩展对 CRLF 与尾换行响应体精准按行拆分。
    @Test
    func httpTransportDefaultSendStreamingSplitsCRLFAndTrailingNewline() async throws {
        let payload = HTTPResponsePayload(
            statusCode: LLMTestConstants.covHTTPStatusOK,
            data: Data(LLMTestConstants.covDefaultHTTPStreamCRLFBody.utf8)
        )
        let transport: any HTTPTransportProtocol = ScriptedCoverageHTTPTransport(outcomes: [.success(payload)])
        let url = try #require(URL(string: LLMTestConstants.covStreamURL))
        let lock = NSLock()
        nonisolated(unsafe) var receivedLines: [String] = []
        let response = try await transport.sendStreaming(URLRequest(url: url)) { line in
            lock.withLock { receivedLines.append(line) }
        }
        #expect(response.statusCode == LLMTestConstants.covHTTPStatusOK)
        #expect(receivedLines == LLMTestConstants.covExpectedDefaultHTTPStreamLines)
    }

    /// 验证 LocalLLMProvider 的多协议显示名、健康检查失败、空模型名、畸形响应、500 及图片载荷编码。
    @Test
    func localLLMProviderCoversAllErrorPathsAndMultimodalBuilders() async throws {
        let req = LLMRequest(
            taskKind: .visualReview,
            systemPrompt: "sys",
            userPrompt: "usr",
            attachments: [LLMImageAttachment(data: Data([0x89, 0x50]), filename: "snap.png")]
        )
        let respProvider = LocalLLMProvider(
            protocolKind: .openAIResponses,
            modelName: "m1",
            transport: ScriptedCoverageHTTPTransport(outcomes: [
                .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusOK, data: Data(#"{"output_text":"ok"}"#.utf8))),
                .failure(SmartDesktopError.llmUnavailable("down")),
                .failure(URLError(.timedOut)),
            ])
        )
        #expect(respProvider.displayName == LLMConstants.providerNameLocalOpenAIResponses)
        #expect(try await respProvider.complete(req).content == "ok")
        #expect(await respProvider.healthCheck().status == .unavailable)
        #expect(await respProvider.healthCheck().status == .unavailable)

        let anthProvider = LocalLLMProvider(
            protocolKind: .anthropicCompatible,
            modelName: "claude-local",
            transport: ScriptedCoverageHTTPTransport(outcomes: [
                .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusOK, data: Data(#"{"content":[{"type":"text","text":"anth-ok"}]}"#.utf8))),
            ])
        )
        #expect(anthProvider.displayName == LLMConstants.providerNameLocalAnthropic)
        #expect(try await anthProvider.complete(req).content == "anth-ok")

        let noModel = LocalLLMProvider(
            protocolKind: .ollama,
            modelName: "   ",
            transport: ScriptedCoverageHTTPTransport(outcomes: [])
        )
        await #expect(throws: SmartDesktopError.self) { _ = try await noModel.complete(req) }

        let badResponses = LocalLLMProvider(
            protocolKind: .ollama,
            modelName: "llama",
            transport: ScriptedCoverageHTTPTransport(outcomes: [
                .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusOK, data: Data("not-json".utf8))),
                .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusOK, data: Data(#"{"message":{"content":"   "}}"#.utf8))),
                .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusServerError, data: Data("err".utf8))),
            ])
        )
        for _ in 0 ..< 3 {
            await #expect(throws: SmartDesktopError.self) { _ = try await badResponses.complete(req) }
        }
    }

    /// 验证 GeminiAPIProvider 全部健康检查错误状态、preferredModel 覆盖、HTTP 错误与空候选拒绝。
    @Test
    func geminiAPIProviderCoversHealthErrorsBadStatusEmptyCandidateAndPreferredModel() async throws {
        let store = StaticCoverageCredentialStore(geminiKey: "test-key")
        let badURLProvider = GeminiAPIProvider(
            credentialStore: store,
            fastModel: LLMTestConstants.covGeminiInvalidModel,
            baseURL: "http://[::1",
            transport: ScriptedCoverageHTTPTransport(outcomes: [])
        )
        #expect(await badURLProvider.healthCheck().status == .misconfigured)

        let transport = ScriptedCoverageHTTPTransport(outcomes: [
            .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusUnauthorized, data: Data())),
            .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusForbidden, data: Data())),
            .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusServerError, data: Data())),
            .failure(URLError(.notConnectedToInternet)),
            .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusOK, data: Data(#"{"candidates":[{"content":{"parts":[{"text":"   "}]}}]}"#.utf8))),
            .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusOK, data: Data("bad-json".utf8))),
            .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusTooManyRequests, data: Data("rate limit".utf8))),
            .failure(URLError(.timedOut)),
            .success(HTTPResponsePayload(statusCode: LLMTestConstants.covHTTPStatusOK, data: Data(#"{"candidates":[{"content":{"parts":[{"text":"override-ok"}]}}]}"#.utf8))),
        ])
        let provider = GeminiAPIProvider(credentialStore: store, transport: transport)
        #expect(await provider.healthCheck().status == .misconfigured)
        #expect(await provider.healthCheck().status == .misconfigured)
        #expect(await provider.healthCheck().status == .unavailable)
        #expect(await provider.healthCheck().status == .unavailable)

        let req = LLMRequest(
            taskKind: .agentStep,
            systemPrompt: "sys",
            userPrompt: "usr",
            preferredModel: LLMTestConstants.covGeminiPreferredModel
        )
        for _ in 0 ..< 4 {
            await #expect(throws: SmartDesktopError.self) { _ = try await provider.complete(req) }
        }
        let ok = try await provider.complete(req)
        #expect(ok.modelName == LLMTestConstants.covGeminiPreferredModel)
        #expect(ok.content == "override-ok")
    }

    /// 验证 AntigravityCLIProvider 与 CodexCLIProvider 二进制缺失、非零退出、超时、启动失败与空输出分支。
    @Test
    func cliProvidersCoverMissingBinaryExitFailureLaunchErrorTimeoutAndEmptyOutput() async throws {
        let missingLocator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.covMockHomePath) { _ in false }
        let foundLocator = CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.covMockHomePath) { _ in true }
        let req = LLMRequest(taskKind: .agentStep, systemPrompt: "sys", userPrompt: "usr")

        let agyMissing = AntigravityCLIProvider(processRunner: FailingCoverageCLIRunner(outcomes: []), binaryLocator: missingLocator)
        #expect(await agyMissing.healthCheck().status == .unavailable)
        await #expect(throws: SmartDesktopError.self) { _ = try await agyMissing.complete(req, onStreamEvent: { _ in }) }

        let agyRunner = FailingCoverageCLIRunner(outcomes: [
            .success(ProcessOutput(exitCode: LLMTestConstants.covCLIExitFailure, stdout: "", stderr: "fail", timedOut: false)),
            .failure(URLError(.cannotOpenFile)),
            .failure(URLError(.cannotOpenFile)),
            .success(ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: true)),
            .success(ProcessOutput(exitCode: 0, stdout: #"{"status":"SUCCESS","structured_output":"   "}"#, stderr: "", timedOut: false)),
            .success(ProcessOutput(exitCode: 0, stdout: "\(LLMTestConstants.covAgyNoisePrefix){\"status\":\"SUCCESS\",\"response\":\"ok-noisy\"}\(LLMTestConstants.covAgyNoiseSuffix)", stderr: "", timedOut: false)),
            .success(ProcessOutput(exitCode: LLMTestConstants.covCLIExitFailure, stdout: "", stderr: "stream-err", timedOut: false)),
            .failure(URLError(.cannotOpenFile)),
            .success(ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: true)),
        ])
        let agy = AntigravityCLIProvider(processRunner: agyRunner, binaryLocator: foundLocator)
        #expect(await agy.healthCheck().status == .unavailable)
        #expect(await agy.healthCheck().status == .unavailable)
        for _ in 0 ..< 3 {
            await #expect(throws: SmartDesktopError.self) { _ = try await agy.complete(req) }
        }
        #expect(try await agy.complete(req).content == "ok-noisy")
        for _ in 0 ..< 3 {
            await #expect(throws: SmartDesktopError.self) { _ = try await agy.complete(req, onStreamEvent: { _ in }) }
        }

        let codexMissing = CodexCLIProvider(processRunner: FailingCoverageCLIRunner(outcomes: []), binaryLocator: missingLocator)
        #expect(await codexMissing.healthCheck().status == .unavailable)
        await #expect(throws: SmartDesktopError.self) { _ = try await codexMissing.complete(req) }
        await #expect(throws: SmartDesktopError.self) { _ = try await codexMissing.complete(req, onStreamEvent: { _ in }) }

        let codexRunner = FailingCoverageCLIRunner(outcomes: [
            .success(ProcessOutput(exitCode: LLMTestConstants.covCLIExitFailure, stdout: "", stderr: "err", timedOut: false)),
            .failure(URLError(.cannotOpenFile)),
            .failure(URLError(.cannotOpenFile)),
            .success(ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: false)),
            .success(ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: false)),
            .failure(URLError(.cannotOpenFile)),
            .success(ProcessOutput(exitCode: 0, stdout: "", stderr: "", timedOut: true)),
            .success(ProcessOutput(exitCode: LLMTestConstants.covCLIExitFailure, stdout: "", stderr: "err", timedOut: false)),
        ])
        let codex = CodexCLIProvider(processRunner: codexRunner, binaryLocator: foundLocator)
        #expect(await codex.healthCheck().status == .unavailable)
        #expect(await codex.healthCheck().status == .unavailable)
        for _ in 0 ..< 2 {
            await #expect(throws: SmartDesktopError.self) { _ = try await codex.complete(req) }
        }
        for _ in 0 ..< 4 {
            await #expect(throws: SmartDesktopError.self) { _ = try await codex.complete(req, onStreamEvent: { _ in }) }
        }
    }

    /// 验证隔离 service 名的 KeychainCredentialStore 完整读写、更新、空白清除与幂等删除闭环。
    @Test
    func keychainCredentialStoreIsolatedRoundTripAndCleanup() throws {
        let isolatedService = "com.smartdesktop.qa.coverage.\(UUID().uuidString)"
        let store = KeychainCredentialStore(service: isolatedService)
        defer { try? store.deleteGeminiAPIKey() }
        #expect(try store.loadGeminiAPIKey() == nil)
        #expect(store.hasGeminiAPIKey() == false)

        var keychainUnlocked = true
        do {
            try store.saveGeminiAPIKey("qa-secret-v1")
        } catch let SmartDesktopError.internalError(message) where message.contains(LLMTestConstants.covKeychainInteractionNotAllowedCode) {
            keychainUnlocked = false
        }
        if keychainUnlocked {
            #expect(try store.loadGeminiAPIKey() == "qa-secret-v1")
            #expect(store.hasGeminiAPIKey() == true)

            try store.saveGeminiAPIKey("qa-secret-v2")
            #expect(try store.loadGeminiAPIKey() == "qa-secret-v2")
        }

        try store.saveGeminiAPIKey("   ")
        #expect(try store.loadGeminiAPIKey() == nil)
        #expect(store.hasGeminiAPIKey() == false)

        try store.deleteGeminiAPIKey()
    }
}

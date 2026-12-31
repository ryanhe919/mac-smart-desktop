// 验证 Antigravity、Codex、Gemini 三通道壁纸生图协议及 LLMGateway 四路由模式与故障切换。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖三通道生图产物定位、503 空路径降级、请求头鉴权及网关四模式故障切换的测试套件。
struct WallpaperImageGenProvidersTests {
    /// 验证 AntigravityCLIProvider 解析合法 imagePath 并读取临时 PNG 与 JPEG 返回强类型响应。
    @Test
    func antigravityGenerateImageReadsValidPNGAndJPEG() async throws {
        let dir = try makeWallpaperTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let pngURL = dir.appendingPathComponent(LLMTestConstants.wallpaperAgySuccessFileName)
        let jpegURL = dir.appendingPathComponent(LLMTestConstants.wallpaperAgyJPEGFileName)
        try makeValidWallpaperBytes(header: LLMTestConstants.wallpaperPNGHeaderBytes).write(to: pngURL)
        try makeValidWallpaperBytes(header: LLMTestConstants.wallpaperJPEGHeaderBytes).write(to: jpegURL)

        let pngResp = try await runAntigravityImageCase(imagePath: pngURL.path)
        #expect(pngResp.providerId == LLMConstants.providerIdAntigravity)
        #expect(pngResp.image.format == .png)
        #expect(pngResp.mimeType == CoreConstants.wallpaperPNGMimeType)
        #expect(pngResp.summary == LLMTestConstants.wallpaperSummarySample)

        let jpegResp = try await runAntigravityImageCase(imagePath: jpegURL.path)
        #expect(jpegResp.image.format == .jpeg)
        #expect(jpegResp.mimeType == CoreConstants.wallpaperJPEGMimeType)
    }

    /// 验证 AntigravityCLIProvider 遇到 503 空 imagePath 及不存在路径时统一抛出 llmUnavailable。
    @Test
    func antigravityGenerateImageTreats503EmptyPathAndMissingFileAsUnavailable() async {
        let locator = makeWallpaperCLILocator(executablePaths: [LLMTestConstants.fakeAgyBinaryPath])
        let emptyRunner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: LLMTestConstants.wallpaperAgy503EmptyPathStdout, stderr: "")
        }
        let emptyProvider = AntigravityCLIProvider(processRunner: emptyRunner, binaryLocator: locator)
        await assertThrowsUnavailable { _ = try await emptyProvider.generateImage(makeSampleWallpaperImageRequest()) }

        let missingJSON = makeAgyImageEnvelope(imagePath: LLMTestConstants.wallpaperMissingPath)
        let missingRunner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: missingJSON, stderr: "")
        }
        let missingProvider = AntigravityCLIProvider(processRunner: missingRunner, binaryLocator: locator)
        await assertThrowsUnavailable {
            _ = try await missingProvider.generateImage(makeSampleWallpaperImageRequest())
        }
    }

    /// 验证 CodexCLIProvider 携带只读生图参数并按 JSONL thread_id 从隔离目录读取最新 PNG。
    @Test
    func codexGenerateImageUsesReadOnlyFlagsAndReadsNewestThreadImage() async throws {
        let codexHome = try makeWallpaperTempDir()
        defer { try? FileManager.default.removeItem(at: codexHome) }
        let expectedNewBytes = try seedCodexThreadImages(in: codexHome)
        let runner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: LLMTestConstants.wallpaperCodexThreadJSONL, stderr: "")
        }
        let provider = CodexCLIProvider(
            processRunner: runner,
            binaryLocator: makeWallpaperCLILocator(executablePaths: [LLMTestConstants.fakeCodexBinaryPath]),
            codexHomePath: codexHome.path
        )
        let response = try await provider.generateImage(makeSampleWallpaperImageRequest())
        let call = try #require(runner.calls().first)
        #expect(call.arguments.contains(LLMConstants.codexFlagSandbox))
        #expect(call.arguments.contains(LLMConstants.codexSandboxReadOnly))
        #expect(call.arguments.contains(LLMConstants.codexFlagEnable))
        #expect(call.arguments.contains(LLMConstants.codexFeatureImageGeneration))
        #expect(call.arguments.contains(LLMConstants.codexFlagJSON))
        #expect(response.providerId == LLMConstants.providerIdCodex)
        #expect(response.imageData == expectedNewBytes)
    }

    /// 验证 CodexCLIProvider 旧版隔离参数只读重试及 -o JSON 二级回退与临时目录三级回退定位。
    @Test
    func codexGenerateImageRetriesWithoutIsolationAndSupportsFallbackLocators() async throws {
        let tempRoot = try makeWallpaperTempDir()
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let counter = WallpaperAttemptCounter()
        let retryRunner = MultimodalProcessRunner { args, workdir in
            if counter.incrementAndGet() == 1 {
                return ProcessOutput(
                    exitCode: LLMTestConstants.codexFailureExitCode,
                    stdout: "",
                    stderr: LLMTestConstants.codexUnexpectedArgStderr
                )
            }
            try writeNestedCodexFallbackJPEG(args: args, workdir: workdir)
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let locator = makeWallpaperCLILocator(executablePaths: [LLMTestConstants.fakeCodexBinaryPath])
        let retryResp = try await CodexCLIProvider(
            processRunner: retryRunner, binaryLocator: locator, codexHomePath: tempRoot.path
        ).generateImage(makeSampleWallpaperImageRequest())
        #expect(retryRunner.calls().count == 2)
        #expect(retryRunner.calls()[1].arguments.contains(LLMConstants.codexSandboxReadOnly))
        #expect(!retryRunner.calls()[1].arguments.contains(LLMConstants.codexFlagIgnoreUserConfig))
        #expect(retryResp.image.format == .jpeg)

        let tempFallbackRunner = MultimodalProcessRunner { _, workdir in
            if let workdir {
                let file = workdir.appendingPathComponent(LLMTestConstants.wallpaperCodexTempFallbackFileName)
                try makeValidWallpaperBytes().write(to: file)
            }
            return ProcessOutput(exitCode: 0, stdout: "", stderr: "")
        }
        let thirdResp = try await CodexCLIProvider(
            processRunner: tempFallbackRunner, binaryLocator: locator, codexHomePath: tempRoot.path
        ).generateImage(makeSampleWallpaperImageRequest())
        #expect(thirdResp.image.format == .png)
    }

    /// 验证 GeminiAPIProvider 经请求头发送 Key、携带 IMAGE/TEXT 模态并解码 inlineData 图像。
    @Test
    func geminiGenerateImageSendsKeyHeaderAndDecodesInlineImage() async throws {
        let expectedBytes = makeValidWallpaperBytes()
        let responseBody = """
        {"candidates":[{"content":{"parts":[
          {"text":"\(LLMTestConstants.wallpaperSummarySample)"},
          {"inlineData":{"mimeType":"image/png","data":"\(expectedBytes.base64EncodedString())"}}
        ]}}]}
        """
        let transport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(statusCode: LLMTestConstants.httpStatusOK, data: Data(responseBody.utf8))
        }
        let provider = GeminiAPIProvider(
            credentialStore: StaticCredentialStore(key: LLMTestConstants.sampleGeminiKey),
            imageModel: LLMTestConstants.wallpaperGeminiImageModelOverride,
            transport: transport
        )
        let response = try await provider.generateImage(makeSampleWallpaperImageRequest())
        let req = try #require(transport.requests().first)
        let bodyText = try String(data: #require(req.httpBody), encoding: .utf8) ?? ""
        #expect(req.value(forHTTPHeaderField: LLMConstants.headerGeminiAPIKey) == LLMTestConstants.sampleGeminiKey)
        #expect(req.url?.query == nil)
        #expect(bodyText.contains(#""IMAGE""#))
        #expect(bodyText.contains(#""TEXT""#))
        #expect(response.providerId == LLMConstants.providerIdGemini)
        #expect(response.imageData == expectedBytes)
        #expect(response.summary == LLMTestConstants.wallpaperSummarySample)
    }

    /// 验证 GeminiAPIProvider 在缺失密钥、HTTP 401/429 及无图像分片时映射为 llmUnavailable。
    @Test
    func geminiGenerateImageMapsAuthRateLimitAndEmptyPartsToUnavailable() async {
        let noKey = GeminiAPIProvider(
            credentialStore: StaticCredentialStore(key: nil),
            transport: MultimodalHTTPTransport { _ in
                HTTPResponsePayload(statusCode: LLMTestConstants.httpStatusOK, data: Data())
            }
        )
        await assertThrowsUnavailable { _ = try await noKey.generateImage(makeSampleWallpaperImageRequest()) }

        for status in [LLMTestConstants.httpStatusUnauthorized, LLMTestConstants.wallpaperHTTPStatusRateLimited] {
            let errProvider = GeminiAPIProvider(
                credentialStore: StaticCredentialStore(key: LLMTestConstants.sampleGeminiKey),
                transport: MultimodalHTTPTransport { _ in HTTPResponsePayload(statusCode: status, data: Data()) }
            )
            await assertThrowsUnavailable { _ = try await errProvider.generateImage(makeSampleWallpaperImageRequest()) }
        }

        let noImg = GeminiAPIProvider(
            credentialStore: StaticCredentialStore(key: LLMTestConstants.sampleGeminiKey),
            transport: MultimodalHTTPTransport { _ in
                HTTPResponsePayload(
                    statusCode: LLMTestConstants.httpStatusOK,
                    data: Data(LLMTestConstants.wallpaperGeminiNoImageJSON.utf8)
                )
            }
        )
        await assertThrowsUnavailable { _ = try await noImg.generateImage(makeSampleWallpaperImageRequest()) }
    }

    /// 验证固定单通道下 agy 503 空路径直接报错不切换并记录无降级诊断，切至 codex 与 gemini 独立成功。
    @Test
    func gatewayFixedProvidersRecordNoFallbackDiagnosticsOnAgy503AndManualSwitch() async throws {
        let agy503 = AntigravityCLIProvider(
            processRunner: MultimodalProcessRunner { _, _ in
                ProcessOutput(exitCode: 0, stdout: LLMTestConstants.wallpaperAgy503EmptyPathStdout, stderr: "")
            },
            binaryLocator: makeWallpaperCLILocator(executablePaths: [LLMTestConstants.fakeAgyBinaryPath])
        )
        let codex = try ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdCodex,
            imageQueue: [.success(makeSampleImageResponse(providerId: LLMConstants.providerIdCodex))]
        )
        let gemini = try ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdGemini,
            imageQueue: [.success(makeSampleImageResponse(providerId: LLMConstants.providerIdGemini))]
        )
        let recorder = DiagnosticsRecorder()
        let gateway = makeWallpaperGateway(
            selectedProvider: .antigravity,
            agy: agy503,
            codex: codex,
            gemini: gemini,
            recorder: recorder
        )

        await assertThrowsUnavailable { _ = try await gateway.generateImage(makeSampleWallpaperImageRequest()) }
        #expect(codex.imageRequests().isEmpty && gemini.imageRequests().isEmpty)

        await gateway.updatePreferences(AIProviderPreferences(selectedProvider: .codex))
        #expect(try await gateway.generateImage(makeSampleWallpaperImageRequest()).providerId == LLMConstants
            .providerIdCodex)
        await gateway.updatePreferences(AIProviderPreferences(selectedProvider: .gemini))
        #expect(try await gateway.generateImage(makeSampleWallpaperImageRequest()).providerId == LLMConstants
            .providerIdGemini)

        let routes = recorder.snapshot().llmRoutes
        #expect(routes.allSatisfy { $0.taskKind == LLMTestConstants.wallpaperExpectedRouteTaskKind && !$0.usedFallback })
        #expect(routes.contains { $0.providerId == LLMConstants.providerIdAntigravity && !$0.succeeded })
        #expect(routes.contains { $0.providerId == LLMConstants.providerIdCodex && $0.succeeded })
        #expect(routes.contains { $0.providerId == LLMConstants.providerIdGemini && $0.succeeded })
    }

    /// 验证 antigravity、codex、gemini 与 local 四种固定生图通道的严格单通道隔离与本地零外联承诺。
    @Test
    func gatewayEnforcesStrictSingleProviderImageRoutesAndBlocksLocalImageGen() async throws {
        let agyFail = ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            imageQueue: [.failure(.llmUnavailable("agy busy"))]
        )
        let codexOK = try ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdCodex,
            imageQueue: [.success(makeSampleImageResponse(providerId: LLMConstants.providerIdCodex))]
        )
        let geminiOK = try ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdGemini,
            imageQueue: [.success(makeSampleImageResponse(providerId: LLMConstants.providerIdGemini))]
        )

        let agyOnly = makeWallpaperGateway(selectedProvider: .antigravity, agy: agyFail, codex: codexOK, gemini: geminiOK)
        await assertThrowsUnavailable { _ = try await agyOnly.generateImage(makeSampleWallpaperImageRequest()) }
        #expect(codexOK.imageRequests().isEmpty && geminiOK.imageRequests().isEmpty)

        let codexOnly = makeWallpaperGateway(selectedProvider: .codex, agy: agyFail, codex: codexOK, gemini: geminiOK)
        #expect(try await codexOnly.generateImage(makeSampleWallpaperImageRequest()).providerId == LLMConstants
            .providerIdCodex)
        #expect(geminiOK.imageRequests().isEmpty)

        let geminiOnly = makeWallpaperGateway(selectedProvider: .gemini, agy: agyFail, codex: codexOK, gemini: geminiOK)
        #expect(try await geminiOnly.generateImage(makeSampleWallpaperImageRequest()).providerId == LLMConstants
            .providerIdGemini)

        let agyZero = ScriptedImageAndLLMProvider(id: LLMConstants.providerIdAntigravity)
        let codexZero = ScriptedImageAndLLMProvider(id: LLMConstants.providerIdCodex)
        let geminiZero = ScriptedImageAndLLMProvider(id: LLMConstants.providerIdGemini)
        let localOnly = makeWallpaperGateway(selectedProvider: .local, agy: agyZero, codex: codexZero, gemini: geminiZero)
        #expect(await localOnly.orderedImageProviders().isEmpty)
        await assertThrowsUnavailable { _ = try await localOnly.generateImage(makeSampleWallpaperImageRequest()) }
        #expect(agyZero.imageRequests().isEmpty && codexZero.imageRequests().isEmpty && geminiZero.imageRequests()
            .isEmpty)
    }

    /// 在隔离 Codex 线程目录写入一旧一新两张 PNG 并返回预期选中的最新字节。
    private func seedCodexThreadImages(in codexHome: URL) throws -> Data {
        let threadDir = codexHome
            .appendingPathComponent(LLMConstants.codexGeneratedImagesDirName, isDirectory: true)
            .appendingPathComponent(LLMTestConstants.wallpaperCodexThreadId, isDirectory: true)
        try FileManager.default.createDirectory(at: threadDir, withIntermediateDirectories: true)
        let oldURL = threadDir.appendingPathComponent(LLMTestConstants.wallpaperCodexOlderFileName)
        let newURL = threadDir.appendingPathComponent(LLMTestConstants.wallpaperCodexNewerFileName)
        try makeValidWallpaperBytes(marker: LLMTestConstants.wallpaperOlderPNGMarkerByte).write(to: oldURL)
        let olderDate = Date().addingTimeInterval(LLMTestConstants.wallpaperCodexOlderDateOffsetSeconds)
        try FileManager.default.setAttributes([.modificationDate: olderDate], ofItemAtPath: oldURL.path)
        let expectedNewBytes = makeValidWallpaperBytes(marker: LLMTestConstants.wallpaperPNGMarkerByte)
        try expectedNewBytes.write(to: newURL)
        return expectedNewBytes
    }

    /// 执行一次携带预设产物路径的 Antigravity 生图调用并返回强类型响应。
    private func runAntigravityImageCase(imagePath: String) async throws -> LLMImageGenerationResponse {
        let runner = MultimodalProcessRunner { _, _ in
            ProcessOutput(exitCode: 0, stdout: makeAgyImageEnvelope(imagePath: imagePath), stderr: "")
        }
        let provider = AntigravityCLIProvider(
            processRunner: runner,
            binaryLocator: makeWallpaperCLILocator(executablePaths: [LLMTestConstants.fakeAgyBinaryPath])
        )
        let response = try await provider.generateImage(makeSampleWallpaperImageRequest())
        let call = try #require(runner.calls().first)
        #expect(call.arguments.contains(LLMConstants.agyFlagSandbox))
        #expect(call.arguments.contains(LLMConstants.agyFlagJSONSchema))
        return response
    }

    /// 断言给定异步闭包抛出错误码为 llmUnavailable 的领域错误。
    private func assertThrowsUnavailable(_ operation: () async throws -> Void) async {
        await assertThrowsWallpaperError(.llmUnavailable, operation: operation)
    }
}

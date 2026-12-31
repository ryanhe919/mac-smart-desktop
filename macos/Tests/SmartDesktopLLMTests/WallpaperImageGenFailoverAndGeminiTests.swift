// 验证生图网关固定单通道报错与诊断记录、Codex 多候选跳坏图及 Gemini 宽高比、模型名与 Base64 校验。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖网关固定单通道异常诊断、Codex 损坏候选跳过及 Gemini 请求与响应边界校验的测试套件。
struct WallpaperImageGenFailoverAndGeminiTests {
    /// 验证 LLMGateway.generateImage 在选中通道抛 llmInvalidOutput 或意外异常时直抛且不降级并记录诊断。
    @Test
    func gatewayReportsErrorsWithoutFallbackAcrossFixedImageProviders() async throws {
        let invalidAgy = ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdAntigravity,
            imageQueue: [.failure(.llmInvalidOutput(LLMTestConstants.wallpaperInvalidOutputErrorMessage))]
        )
        let unexpectedCodex = UnexpectedErrorImageProvider(
            id: LLMConstants.providerIdCodex,
            displayName: LLMConstants.providerNameCodex,
            errorMessage: LLMTestConstants.wallpaperUnexpectedErrorMessage
        )
        let geminiOK = try ScriptedImageAndLLMProvider(
            id: LLMConstants.providerIdGemini,
            imageQueue: [.success(makeSampleImageResponse(providerId: LLMConstants.providerIdGemini))]
        )
        let recorder = DiagnosticsRecorder()
        let gateway = makeWallpaperGateway(
            selectedProvider: .antigravity, agy: invalidAgy, codex: unexpectedCodex, gemini: geminiOK, recorder: recorder
        )

        await assertThrowsWallpaperError(.llmInvalidOutput) {
            _ = try await gateway.generateImage(makeSampleWallpaperImageRequest())
        }
        #expect(geminiOK.imageRequests().isEmpty)

        await gateway.updatePreferences(AIProviderPreferences(selectedProvider: .codex))
        await assertThrowsWallpaperError(.llmUnavailable) {
            _ = try await gateway.generateImage(makeSampleWallpaperImageRequest())
        }
        #expect(geminiOK.imageRequests().isEmpty)

        await gateway.updatePreferences(AIProviderPreferences(selectedProvider: .gemini))
        let response = try await gateway.generateImage(makeSampleWallpaperImageRequest())
        #expect(response.providerId == LLMConstants.providerIdGemini)
        let routes = recorder.snapshot().llmRoutes
        #expect(routes.count == 3)
        #expect(routes.allSatisfy { !$0.usedFallback })
        #expect(routes.contains {
            $0.providerId == LLMConstants.providerIdAntigravity && !$0.succeeded
                && $0.errorCode == BridgeErrorCode.llmInvalidOutput.rawValue
        })
        #expect(routes.contains {
            $0.providerId == LLMConstants.providerIdCodex && !$0.succeeded
                && $0.errorCode == BridgeErrorCode.llmUnavailable.rawValue
        })
        #expect(routes.contains {
            $0.providerId == LLMConstants.providerIdGemini && $0.succeeded && !$0.usedFallback
        })
    }

    /// 验证 CodexCLIProvider 自动跳过线程目录中的零字节与损坏魔数候选，采纳同目录次新合法图或回退工作目录合法图。
    @Test
    func codexSkipsZeroByteAndCorruptedCandidatesAndFallsBackToWorkdir() async throws {
        let codexHome = try makeWallpaperTempDir()
        defer { try? FileManager.default.removeItem(at: codexHome) }
        let threadDir = try makeThreadDir(in: codexHome, threadId: LLMTestConstants.wallpaperCodexValidUUIDThreadId)
        try writeBadCandidates(in: threadDir)
        let olderValidBytes = makeValidWallpaperBytes(marker: LLMTestConstants.wallpaperOlderPNGMarkerByte)
        let olderValidURL = try writeDatedValidCandidate(in: threadDir, bytes: olderValidBytes)
        let jsonl = #"{"type":"thread.started","thread_id":"\#(LLMTestConstants.wallpaperCodexValidUUIDThreadId)"}"#
        let locator = makeWallpaperCLILocator(executablePaths: [LLMTestConstants.fakeCodexBinaryPath])

        let sameDirResp = try await CodexCLIProvider(
            processRunner: MultimodalProcessRunner { _, _ in ProcessOutput(exitCode: 0, stdout: jsonl, stderr: "") },
            binaryLocator: locator,
            codexHomePath: codexHome.path
        ).generateImage(makeSampleWallpaperImageRequest())
        #expect(sameDirResp.imageData == olderValidBytes)

        try FileManager.default.removeItem(at: olderValidURL)
        let workdirFallbackBytes = makeValidWallpaperBytes(marker: LLMTestConstants.wallpaperSecondMarkerByte)
        let fallbackRunner = MultimodalProcessRunner { _, workdir in
            if let workdir {
                let validFile = workdir.appendingPathComponent(LLMTestConstants.wallpaperCodexTempFallbackFileName)
                try workdirFallbackBytes.write(to: validFile)
            }
            return ProcessOutput(exitCode: 0, stdout: jsonl, stderr: "")
        }
        let fallbackResp = try await CodexCLIProvider(
            processRunner: fallbackRunner, binaryLocator: locator, codexHomePath: codexHome.path
        ).generateImage(makeSampleWallpaperImageRequest())
        #expect(fallbackResp.imageData == workdirFallbackBytes)
    }

    /// 验证 GeminiAPIProvider 将 16:10 映射为 16:9、拦截非法模型名并前置拒绝超长 Base64 响应。
    @Test
    func geminiMapsAspectRatioRejectsInvalidModelAndOversizedBase64() async throws {
        let validBytes = makeValidWallpaperBytes()
        let okBody = """
        {"candidates":[{"content":{"parts":[
          {"inlineData":{"mimeType":"image/png","data":"\(validBytes.base64EncodedString())"}}
        ]}}]}
        """
        let aspectTransport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(statusCode: LLMTestConstants.httpStatusOK, data: Data(okBody.utf8))
        }
        let provider = GeminiAPIProvider(
            credentialStore: StaticCredentialStore(key: LLMTestConstants.sampleGeminiKey),
            imageModel: LLMTestConstants.wallpaperGeminiImageModelOverride,
            transport: aspectTransport
        )
        let request16x10 = LLMImageGenerationRequest(
            prompt: LLMTestConstants.wallpaperPromptSample,
            aspectRatio: LLMTestConstants.wallpaperAspectRatio16x10,
            appearance: .dark
        )
        _ = try await provider.generateImage(request16x10)
        let sentBody = try #require(aspectTransport.requests().first?.httpBody)
        let parsedRatio = try extractSentGeminiAspectRatio(from: sentBody)
        #expect(parsedRatio == CoreConstants.wallpaperDefaultAspectRatio)

        try await assertGeminiRejectsInvalidModelAndOversizedBase64()
    }

    /// 校验非法 Gemini 生图模型标识符抛 llmUnavailable 且零外联，以及超长 Base64 响应在解码前抛 llmInvalidOutput。
    private func assertGeminiRejectsInvalidModelAndOversizedBase64() async throws {
        let unusedTransport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(statusCode: LLMTestConstants.httpStatusOK, data: Data())
        }
        let badModelProvider = GeminiAPIProvider(
            credentialStore: StaticCredentialStore(key: LLMTestConstants.sampleGeminiKey),
            imageModel: LLMTestConstants.wallpaperInvalidGeminiModel,
            transport: unusedTransport
        )
        await assertThrowsWallpaperError(.llmUnavailable) {
            _ = try await badModelProvider.generateImage(makeSampleWallpaperImageRequest())
        }
        #expect(unusedTransport.requests().isEmpty)

        let oversizedBase64 = String(
            repeating: LLMTestConstants.wallpaperBase64PadChar,
            count: CoreConstants.wallpaperMaxBase64Chars + 1
        )
        let oversizedPayload = Data(
            #"{"candidates":[{"content":{"parts":[{"inlineData":{"mimeType":"image/png","data":""#.utf8
        ) + Data(oversizedBase64.utf8) + Data(#""}}]}}]}"#.utf8)
        let hugeTransport = MultimodalHTTPTransport { _ in
            HTTPResponsePayload(statusCode: LLMTestConstants.httpStatusOK, data: oversizedPayload)
        }
        let hugeProvider = GeminiAPIProvider(
            credentialStore: StaticCredentialStore(key: LLMTestConstants.sampleGeminiKey),
            imageModel: LLMTestConstants.wallpaperGeminiImageModelOverride,
            transport: hugeTransport
        )
        await assertThrowsWallpaperError(.llmInvalidOutput) {
            _ = try await hugeProvider.generateImage(makeSampleWallpaperImageRequest())
        }
    }

    /// 在指定 Codex 主目录下创建并返回目标线程生图目录地址。
    private func makeThreadDir(in codexHome: URL, threadId: String) throws -> URL {
        let dir = codexHome
            .appendingPathComponent(LLMConstants.codexGeneratedImagesDirName, isDirectory: true)
            .appendingPathComponent(threadId, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 在线程目录中写入指定字节的较旧合法候选 PNG 文件并返回路径。
    private func writeDatedValidCandidate(in threadDir: URL, bytes: Data) throws -> URL {
        let url = threadDir.appendingPathComponent(LLMTestConstants.wallpaperCodexValidOlderCandidateName)
        try bytes.write(to: url)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(LLMTestConstants.wallpaperCodexOlderDateOffsetSeconds)],
            ofItemAtPath: url.path
        )
        return url
    }

    /// 在线程目录中写入最新的零字节文件与次新的损坏魔数文件以测试候选自动跳过。
    private func writeBadCandidates(in threadDir: URL) throws {
        let emptyURL = threadDir.appendingPathComponent(LLMTestConstants.wallpaperCodexEmptyCandidateName)
        try Data().write(to: emptyURL)
        let corruptURL = threadDir.appendingPathComponent(LLMTestConstants.wallpaperCodexCorruptCandidateName)
        let corruptData = Data(
            repeating: LLMTestConstants.wallpaperCodexCorruptByte,
            count: LLMTestConstants.wallpaperMinValidBytes
        )
        try corruptData.write(to: corruptURL)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(LLMTestConstants.wallpaperCodexMiddleDateOffsetSeconds)],
            ofItemAtPath: corruptURL.path
        )
    }

    /// 从发往 Gemini API 的 JSON 请求体中解析 generationConfig.imageConfig.aspectRatio 字段。
    private func extractSentGeminiAspectRatio(from body: Data) throws -> String {
        let root = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let genConfig = try #require(root["generationConfig"] as? [String: Any])
        let imageConfig = try #require(genConfig["imageConfig"] as? [String: Any])
        return try #require(imageConfig["aspectRatio"] as? String)
    }
}

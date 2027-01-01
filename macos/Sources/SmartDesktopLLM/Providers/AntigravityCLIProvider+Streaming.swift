// 扩展 AntigravityCLIProvider 实现 stream-json 实时流式思考消费与旧版 json 回退兼容。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 AntigravityCLIProvider 扩展流式补全、旧版 stream-json 降级与封包思考提取能力。
extension AntigravityCLIProvider {
    /// 在提供流式回调时以 stream-json 模式实时消费思考与活动事件，不兼容时自动回退 json 模式。
    public func complete(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse {
        try await executeCompletion(request, onStreamEvent: onStreamEvent)
    }

    /// 统一调度 agy 非流式与流式子进程执行、旧版回退重试及结构化正文与思考分离。
    func executeCompletion(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse {
        guard let binaryPath = binaryLocator.locate(
            binaryName: LLMConstants.antigravityBinaryName,
            customPath: customBinaryPath
        ) else {
            throw SmartDesktopError.llmUnavailable("Antigravity CLI (agy) binary not found")
        }
        let tempDir = try createEmptyTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let imageURLs = try LLMProviderSupport.writeAttachments(request.attachments, in: tempDir)
        let startMs = clock.nowTimestampMs()
        let selectedModel = resolvedModel(for: request)
        let timeoutSeconds = LLMConstants.resolvedCLIProcessTimeout(for: request.timeoutSeconds)
        let parsed = try await runCompletionMode(
            binaryPath: binaryPath,
            request: request,
            model: selectedModel,
            tempDir: tempDir,
            imageURLs: imageURLs,
            timeoutSeconds: timeoutSeconds,
            onStreamEvent: onStreamEvent
        )
        let latencyMs = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: clock.nowTimestampMs())
        return LLMResponse(
            providerId: id,
            modelName: selectedModel ?? LLMConstants.antigravityDefaultModelLabel,
            content: parsed.content,
            latencyMs: latencyMs,
            thinking: parsed.thinking
        )
    }

    /// 按是否提供流式回调分发执行 stream-json 流式模式或单帧 json 非流式模式。
    private func runCompletionMode(
        binaryPath: String,
        request: LLMRequest,
        model: String?,
        tempDir: URL,
        imageURLs: [URL],
        timeoutSeconds: TimeInterval,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> ParsedThinkingContent {
        if let onStreamEvent {
            return try await runStreamingWithFallback(
                binaryPath: binaryPath,
                request: request,
                model: model,
                tempDir: tempDir,
                imageURLs: imageURLs,
                timeoutSeconds: timeoutSeconds,
                onStreamEvent: onStreamEvent
            )
        }
        return try await runSingleJSONCompletion(
            binaryPath: binaryPath,
            request: request,
            model: model,
            tempDir: tempDir,
            imageURLs: imageURLs,
            timeoutSeconds: timeoutSeconds
        )
    }

    /// 使用单帧 json 输出格式执行 agy 子进程并解析纯净正文与可选思考文本。
    private func runSingleJSONCompletion(
        binaryPath: String,
        request: LLMRequest,
        model: String?,
        tempDir: URL,
        imageURLs: [URL],
        timeoutSeconds: TimeInterval
    ) async throws -> ParsedThinkingContent {
        let arguments = buildArguments(
            for: request,
            model: model,
            tempDir: tempDir,
            imageURLs: imageURLs,
            outputFormat: LLMConstants.agyFormatJSON
        )
        let output = try await runProcess(
            binaryPath: binaryPath,
            arguments: arguments,
            workingDirectory: tempDir,
            timeoutSeconds: timeoutSeconds
        )
        return try Self.extractParsedContent(from: output.stdout)
    }

    /// 优先使用 stream-json 流式调用 agy，遇旧版不支持时静默回退至单帧 json 格式。
    private func runStreamingWithFallback(
        binaryPath: String,
        request: LLMRequest,
        model: String?,
        tempDir: URL,
        imageURLs: [URL],
        timeoutSeconds: TimeInterval,
        onStreamEvent: @escaping @Sendable (LLMStreamEvent) -> Void
    ) async throws -> ParsedThinkingContent {
        let streamArgs = buildArguments(
            for: request,
            model: model,
            tempDir: tempDir,
            imageURLs: imageURLs,
            outputFormat: LLMConstants.agyFormatStreamJSON
        )
        let parser = AntigravityStreamParser(onEvent: onStreamEvent)
        let streamOutput = try await runStreamingProcess(
            binaryPath: binaryPath,
            arguments: streamArgs,
            workingDirectory: tempDir,
            timeoutSeconds: timeoutSeconds,
            onStdoutLine: { parser.ingestLine($0) }
        )
        if streamOutput.exitCode == 0 {
            return try parser.finalize(fullStdout: streamOutput.stdout)
        }
        try Task.checkCancellation()
        guard isStreamFormatUnsupported(streamOutput) else {
            throw makeProcessFailureError(for: streamOutput)
        }
        AppLogger.warning(category: .llm, "Antigravity CLI rejected stream-json; retrying with --output-format json")
        let parsed = try await runSingleJSONCompletion(
            binaryPath: binaryPath,
            request: request,
            model: model,
            tempDir: tempDir,
            imageURLs: imageURLs,
            timeoutSeconds: timeoutSeconds
        )
        if let thinking = parsed.thinking, !thinking.isEmpty {
            onStreamEvent(.thinkingDelta(thinking))
        }
        return parsed
    }

    /// 以逐行标准输出回调启动 agy 流式子进程并统一拦截启动失败与超时。
    private func runStreamingProcess(
        binaryPath: String,
        arguments: [String],
        workingDirectory: URL,
        timeoutSeconds: TimeInterval,
        onStdoutLine: @escaping @Sendable (String) -> Void
    ) async throws -> ProcessOutput {
        let output: ProcessOutput
        do {
            output = try await processRunner.runStreaming(
                executablePath: binaryPath,
                arguments: arguments,
                workingDirectory: workingDirectory,
                stdinData: nil,
                environment: binaryLocator.makeChildEnvironment(),
                timeoutSeconds: timeoutSeconds,
                onStdoutLine: onStdoutLine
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
        return output
    }

    /// 判断非零退出是否由旧版 agy 不支持 stream-json 输出格式所致。
    private func isStreamFormatUnsupported(_ output: ProcessOutput) -> Bool {
        let combined = "\(output.stderr)\n\(output.stdout)".lowercased()
        return LLMConstants.agyStreamUnsupportedNeedles.contains { combined.contains($0) }
    }
}

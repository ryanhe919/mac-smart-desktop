// 扩展 CodexCLIProvider 实现 --json 与 --reasoning-summary 实时流式思考消费及旧版参数回退。
import Foundation
import OSLog
import SmartDesktopCore

/// 描述 Codex CLI 流式调用逐级降级使用的参数档位组合。
private struct CodexStreamingFlagProfile {
    let isolated: Bool
    let includeJSON: Bool
    let includeReasoningSummary: Bool

    static let fallbackProfiles: [CodexStreamingFlagProfile] = [
        CodexStreamingFlagProfile(isolated: true, includeJSON: true, includeReasoningSummary: true),
        CodexStreamingFlagProfile(isolated: true, includeJSON: true, includeReasoningSummary: false),
        CodexStreamingFlagProfile(isolated: false, includeJSON: true, includeReasoningSummary: false),
        CodexStreamingFlagProfile(isolated: false, includeJSON: false, includeReasoningSummary: false),
    ]
}

/// 为 CodexCLIProvider 扩展流式 JSONL 推理事件解析、旧版参数降级与 agent_message 兜底能力。
extension CodexCLIProvider {
    /// 在提供流式回调时以 --json 与 --reasoning-summary auto 实时推送思考与工具活动。
    public func complete(
        _ request: LLMRequest,
        onStreamEvent: (@Sendable (LLMStreamEvent) -> Void)?
    ) async throws -> LLMResponse {
        guard let onStreamEvent else {
            return try await complete(request)
        }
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
        let parser = try await runStreamingWithFlagFallback(
            binaryPath: binaryPath,
            tempDir: tempDir,
            schemaFile: schemaFile,
            outputFile: outFile,
            imageURLs: imageURLs,
            model: selectedModel,
            request: request,
            onStreamEvent: onStreamEvent
        )
        let outputFileText = try? String(contentsOf: outFile, encoding: .utf8)
        guard let parsed = parser.finalize(outputFileContent: outputFileText) else {
            throw SmartDesktopError.llmInvalidOutput("Codex CLI did not produce output file or agent message")
        }
        let latencyMs = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: clock.nowTimestampMs())
        return LLMResponse(
            providerId: id,
            modelName: selectedModel ?? LLMConstants.codexDefaultModelLabel,
            content: parsed.content,
            latencyMs: latencyMs,
            thinking: parsed.thinking
        )
    }

    /// 依次尝试完整流式、保留隔离的基础 --json、无隔离 --json 与非流式四档参数，仅在旧版拒绝扩展标志时自动降级重试。
    private func runStreamingWithFlagFallback(
        binaryPath: String,
        tempDir: URL,
        schemaFile: URL?,
        outputFile: URL,
        imageURLs: [URL],
        model: String?,
        request: LLMRequest,
        onStreamEvent: @escaping @Sendable (LLMStreamEvent) -> Void
    ) async throws -> CodexStreamParser {
        let profiles = CodexStreamingFlagProfile.fallbackProfiles
        let timeoutSeconds = LLMConstants.resolvedCLIProcessTimeout(for: request.timeoutSeconds)
        var lastOutput = ProcessOutput(exitCode: 1, stdout: "", stderr: "")
        for (index, profile) in profiles.enumerated() {
            let parser = CodexStreamParser(onEvent: onStreamEvent)
            let args = buildArguments(
                tempDir: tempDir, schemaFile: schemaFile, outputFile: outputFile, imageURLs: imageURLs,
                model: model, taskKind: request.taskKind, prompt: request.combinedCLIPrompt(),
                isolated: profile.isolated, includeJSON: profile.includeJSON,
                includeReasoningSummary: profile.includeReasoningSummary
            )
            let output = try await executeStreamingCodexProcess(
                binaryPath: binaryPath, arguments: args, workingDirectory: tempDir,
                timeoutSeconds: timeoutSeconds, onStdoutLine: { parser.ingestLine($0) }
            )
            if output.exitCode == 0 {
                return parser
            }
            try Task.checkCancellation()
            lastOutput = output
            let isLastProfile = index == profiles.count - 1
            guard !isLastProfile, isUnsupportedStreamingFlag(output) else {
                throw makeProcessFailureError(for: output)
            }
            AppLogger.warning(category: .llm, "Codex CLI rejected streaming/isolation flags; retrying with fallback profile")
        }
        throw makeProcessFailureError(for: lastOutput)
    }

    /// 以实时逐行标准输出回调执行单次 codex 子进程并拦截启动失败与超时。
    private func executeStreamingCodexProcess(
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

    /// 判断非零退出是否由旧版 codex 不支持扩展参数所致。
    private func isUnsupportedStreamingFlag(_ output: ProcessOutput) -> Bool {
        guard !output.timedOut, output.exitCode != 0 else {
            return false
        }
        let lowerStderr = output.stderr.lowercased()
        return LLMConstants.codexUnsupportedFlagNeedles.contains { lowerStderr.contains($0) }
    }
}

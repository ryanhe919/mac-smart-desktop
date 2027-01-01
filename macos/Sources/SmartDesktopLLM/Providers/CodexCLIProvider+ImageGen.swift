// 扩展 CodexCLIProvider 实现在只读沙箱启用 image_generation 并从线程目录定位壁纸产物。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 CodexCLIProvider 扩展基于内置 image_gen__imagegen 的本机零费订阅壁纸生图能力。
extension CodexCLIProvider: ImageGeneratingProvider {
    /// 以只读沙箱启用 image_generation 执行 codex exec，按优先级定位产物并完成魔数校验。
    public func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse {
        guard let binaryPath = binaryLocator.locate(
            binaryName: LLMConstants.codexBinaryName,
            customPath: customBinaryPath
        ) else {
            throw SmartDesktopError.llmUnavailable("Codex CLI (codex) binary not found")
        }
        let tempDir = try createEmptyTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let outFile = tempDir.appendingPathComponent(LLMConstants.codexOutputFileName)
        let schemaFile = try writeSchemaFileIfNeeded(LLMConstants.wallpaperCLIOutputJSONSchema, in: tempDir)
        let selectedModel = resolvedImageModel(for: request)
        let startMs = clock.nowTimestampMs()
        let output = try await runImageProcessWithFallback(
            binaryPath: binaryPath,
            tempDir: tempDir,
            schemaFile: schemaFile,
            outputFile: outFile,
            model: selectedModel,
            prompt: buildImagePrompt(for: request),
            timeoutSeconds: LLMConstants.resolvedCLIProcessTimeout(for: request.timeoutSeconds)
        )
        let payload = decodeOptionalOutputPayload(at: outFile)
        let validated = try readValidatedLocatedImage(stdout: output.stdout, payload: payload, tempDir: tempDir)
        let latencyMs = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: clock.nowTimestampMs())
        return LLMImageGenerationResponse(
            providerId: id,
            modelName: selectedModel ?? LLMConstants.codexDefaultModelLabel,
            image: validated,
            summary: WallpaperImageGenSupport.normalizedSummary(payload?.summary),
            latencyMs: latencyMs
        )
    }

    /// 优先以全隔离只读参数执行生图命令，若旧版 CLI 拒绝新隔离参数则降级去掉隔离参数重试一次。
    private func runImageProcessWithFallback(
        binaryPath: String,
        tempDir: URL,
        schemaFile: URL?,
        outputFile: URL,
        model: String?,
        prompt: String,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let makeArgs: (Bool) -> [String] = { isolated in
            buildImageArguments(
                tempDir: tempDir,
                schemaFile: schemaFile,
                outputFile: outputFile,
                model: model,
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
            return first
        }
        try Task.checkCancellation()
        guard shouldRetryWithoutIsolation(first) else {
            throw makeProcessFailureError(for: first)
        }
        logger.warning("Codex CLI rejected isolation flags during image generation; retrying read-only")
        let retry = try await executeCodexProcess(
            binaryPath: binaryPath,
            arguments: makeArgs(false),
            workingDirectory: tempDir,
            timeoutSeconds: timeoutSeconds
        )
        guard retry.exitCode == 0 else {
            throw makeProcessFailureError(for: retry)
        }
        return retry
    }

    /// 构造经实机验证的零 Shell 只读 codex exec 生图参数数组。
    private func buildImageArguments(
        tempDir: URL,
        schemaFile: URL?,
        outputFile: URL,
        model: String?,
        prompt: String,
        isolated: Bool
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
                LLMConstants.codexEffortLow,
            ])
        }
        args.append(contentsOf: [
            LLMConstants.codexFlagEnable,
            LLMConstants.codexFeatureImageGeneration,
            LLMConstants.codexFlagJSON,
        ])
        if let schemaFile {
            args.append(contentsOf: [LLMConstants.codexFlagOutputSchema, schemaFile.path])
        }
        args.append(contentsOf: [LLMConstants.codexFlagOutputFile, outputFile.path])
        if let model, !model.isEmpty {
            args.append(contentsOf: [LLMConstants.codexFlagModel, model])
        }
        args.append(prompt)
        return args
    }

    /// 构造禁止读取文件与执行 Shell 并要求直接调用一次 image_gen__imagegen 的生图提示词。
    private func buildImagePrompt(for request: LLMImageGenerationRequest) -> String {
        let visualBrief = WallpaperImageGenSupport.buildVisualPrompt(for: request)
        return """
        Do NOT read any files and do NOT run any shell commands. Directly call the built-in \
        image_gen__imagegen tool once to generate a single \(request.aspectRatio) macOS desktop wallpaper.
        \(visualBrief)
        After generating the image, return ONLY JSON matching the schema: \
        {"summary":"<concise Simplified Chinese summary>","imagePath":null}.
        """
    }

    /// 按线程目录、受控 imagePath 与临时目录三级顺序逐一验图，自动跳过损坏或零字节候选。
    private func readValidatedLocatedImage(
        stdout: String,
        payload: CLIWallpaperOutputPayload?,
        tempDir: URL
    ) throws -> ValidatedWallpaperImage {
        let threadDir = resolveSafeThreadDirectory(from: stdout)
        let allowedRoots: [URL] = threadDir.map { [$0, tempDir] } ?? [tempDir]
        let candidates = collectCandidateImageURLs(
            threadDir: threadDir,
            payload: payload,
            tempDir: tempDir,
            allowedRoots: allowedRoots
        )
        var seenPaths: Set<String> = []
        for candidate in candidates {
            let key = candidate.resolvingSymlinksInPath().standardizedFileURL.path
            guard seenPaths.insert(key).inserted else {
                continue
            }
            do {
                return try WallpaperImageGenSupport.readValidatedImageBytes(
                    at: candidate,
                    allowedRoots: allowedRoots
                )
            } catch {
                let reason = (error as? SmartDesktopError)?.userMessage ?? error.localizedDescription
                logger.warning("Skipping invalid Codex wallpaper candidate: \(reason, privacy: .public)")
            }
        }
        throw SmartDesktopError.llmUnavailable("Codex CLI did not produce a valid readable wallpaper image file")
    }

    /// 汇总线程目录降序候选、受控声明路径与临时目录降序候选形成有序待验图列表。
    private func collectCandidateImageURLs(
        threadDir: URL?,
        payload: CLIWallpaperOutputPayload?,
        tempDir: URL,
        allowedRoots: [URL]
    ) -> [URL] {
        var urls: [URL] = []
        if let threadDir {
            urls.append(contentsOf: WallpaperImageGenSupport.sortedRasterImageURLs(in: threadDir))
        }
        if let declaredURL = WallpaperImageGenSupport.resolveAllowedImageURL(
            rawPath: payload?.imagePath,
            relativeTo: tempDir,
            allowedRoots: allowedRoots
        ) {
            urls.append(declaredURL)
        }
        urls.append(contentsOf: WallpaperImageGenSupport.sortedRasterImageURLs(in: tempDir))
        return urls
    }

    /// 从 stdout JSONL 提取安全单段 thread_id 并二次校验线程目录严格位于 generated_images 之内。
    private func resolveSafeThreadDirectory(from stdout: String) -> URL? {
        guard let threadId = Self.extractThreadId(fromJSONL: stdout) else {
            return nil
        }
        let generatedImagesRoot = resolvedCodexHomeURL()
            .appendingPathComponent(LLMConstants.codexGeneratedImagesDirName, isDirectory: true)
        let threadDir = generatedImagesRoot.appendingPathComponent(threadId, isDirectory: true)
        let canonicalRoot = generatedImagesRoot.resolvingSymlinksInPath().standardizedFileURL.path
        let canonicalThread = threadDir.resolvingSymlinksInPath().standardizedFileURL.path
        guard canonicalThread != canonicalRoot,
              WallpaperImageGenSupport.isCanonicalPath(canonicalThread, insideRoot: canonicalRoot)
        else {
            return nil
        }
        return URL(fileURLWithPath: canonicalThread, isDirectory: true)
    }

    /// 按注入覆盖、CODEX_HOME 环境变量与 ~/.codex 顺位解析并展开波浪号的 Codex 主数据目录地址。
    private func resolvedCodexHomeURL() -> URL {
        if let explicit = codexHomePath?.trimmingCharacters(in: .whitespacesAndNewlines), !explicit.isEmpty {
            return WallpaperImageGenSupport.expandTildePath(explicit, isDirectory: true)
        }
        let rawEnvHome = ProcessInfo.processInfo.environment[LLMConstants.codexHomeEnvironmentKey]
        if let envHome = rawEnvHome?.trimmingCharacters(in: .whitespacesAndNewlines), !envHome.isEmpty {
            return WallpaperImageGenSupport.expandTildePath(envHome, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(LLMConstants.codexDefaultHomeSubdir, isDirectory: true)
    }

    /// 容错解码 -o 输出文件中可能附带的 imagePath 与中文摘要信息。
    private func decodeOptionalOutputPayload(at url: URL) -> CLIWallpaperOutputPayload? {
        guard FileManager.default.fileExists(atPath: url.path),
              let raw = try? String(contentsOf: url, encoding: .utf8)
        else {
            return nil
        }
        let jsonText = LLMProviderSupport.extractJSONObject(from: raw)
        return try? JSONDecoder().decode(CLIWallpaperOutputPayload.self, from: Data(jsonText.utf8))
    }

    /// 解析生图请求优先级覆盖后的有效 Codex 模型名。
    private func resolvedImageModel(for request: LLMImageGenerationRequest) -> String? {
        let candidate = (request.preferredModel ?? modelOverride)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (candidate?.isEmpty == false) ? candidate : nil
    }

    /// 从 Codex --json 标准输出事件流中提取首个合法单段字符构成的 thread.started 线程标识。
    public static func extractThreadId(fromJSONL stdout: String) -> String? {
        let decoder = JSONDecoder()
        for rawLine in stdout.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("{"),
                  let event = try? decoder.decode(CodexJSONLEvent.self, from: Data(trimmed.utf8)),
                  event.type == LLMConstants.codexThreadStartedEventType,
                  let threadId = event.threadId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  WallpaperImageGenSupport.isSafeSinglePathSegment(threadId)
            else {
                continue
            }
            return threadId
        }
        return nil
    }
}

/// 映射 Codex CLI --json 标准输出事件流中的线程启动事件结构。
private struct CodexJSONLEvent: Decodable {
    let type: String?
    let threadId: String?

    /// 定义 Codex JSONL 事件字段到蛇形键名的解码映射。
    private enum CodingKeys: String, CodingKey {
        case type
        case threadId = "thread_id"
    }
}

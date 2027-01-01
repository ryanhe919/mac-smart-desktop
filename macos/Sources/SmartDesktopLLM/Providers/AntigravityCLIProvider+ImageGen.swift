// 扩展 AntigravityCLIProvider 实现调用内置 image-generator 子代理生成并校验桌面壁纸。
import Foundation
import OSLog
import SmartDesktopCore

/// 为 AntigravityCLIProvider 扩展基于 Nano Banana 3 的本机零费订阅壁纸生图能力。
extension AntigravityCLIProvider: ImageGeneratingProvider {
    /// 在独立空临时沙箱目录调用 agy 内置 image-generator 生图，失败或空路径统一转不可用触发降级。
    public func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse {
        guard let binaryPath = binaryLocator.locate(
            binaryName: LLMConstants.antigravityBinaryName,
            customPath: customBinaryPath
        ) else {
            throw SmartDesktopError.llmUnavailable("Antigravity CLI (agy) binary not found")
        }
        let tempDir = try createEmptyTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let startMs = clock.nowTimestampMs()
        let selectedModel = resolvedImageModel(for: request)
        let arguments = buildImageArguments(for: request, model: selectedModel)
        let output = try await runProcess(
            binaryPath: binaryPath,
            arguments: arguments,
            workingDirectory: tempDir,
            timeoutSeconds: LLMConstants.resolvedCLIProcessTimeout(for: request.timeoutSeconds)
        )
        let payload = try decodeImagePayload(from: output.stdout)
        let validated = try readValidatedGeneratedImage(payload: payload, tempDir: tempDir)
        let latencyMs = LLMProviderSupport.elapsedMilliseconds(since: startMs, nowMs: clock.nowTimestampMs())
        return LLMImageGenerationResponse(
            providerId: id,
            modelName: selectedModel ?? LLMConstants.antigravityDefaultModelLabel,
            image: validated,
            summary: WallpaperImageGenSupport.normalizedSummary(payload.summary),
            latencyMs: latencyMs
        )
    }

    /// 构造经实机验证的零 Shell 拼接 agy 生图参数数组。
    private func buildImageArguments(
        for request: LLMImageGenerationRequest,
        model: String?
    ) -> [String] {
        let printTimeoutArg = LLMConstants.resolvedAntigravityPrintTimeoutArgument(for: request.timeoutSeconds)
        var args = [
            LLMConstants.agyFlagOutputFormat,
            LLMConstants.agyFormatJSON,
            LLMConstants.agyFlagJSONSchema,
            LLMConstants.wallpaperCLIOutputJSONSchema,
            LLMConstants.agyFlagDisableSlashCommands,
            LLMConstants.agyFlagSandbox,
            LLMConstants.agyFlagEffort,
            LLMConstants.agyEffortLow,
            LLMConstants.agyFlagPrintTimeout,
            printTimeoutArg,
        ]
        if let model, !model.isEmpty {
            args.append(contentsOf: [LLMConstants.agyFlagModel, model])
        }
        args.append(contentsOf: [LLMConstants.agyFlagPrint, buildImagePrompt(for: request)])
        return args
    }

    /// 构造明确要求调用内置 image-generator 子代理并返回生成图片绝对路径的提示词。
    private func buildImagePrompt(for request: LLMImageGenerationRequest) -> String {
        let visualBrief = WallpaperImageGenSupport.buildVisualPrompt(for: request)
        return """
        Use your built-in image-generator subagent (Nano Banana 3) to generate one high-resolution \
        \(request.aspectRatio) macOS desktop wallpaper image and save it to disk.
        \(visualBrief)
        After the image is generated, return ONLY JSON matching the schema with "imagePath" set to the exact \
        saved absolute file path and "summary" set to a concise Simplified Chinese description. If image \
        generation fails or is unavailable, return {"imagePath":"","summary":"unavailable"}.
        """
    }

    /// 在单一信任边界解析 agy 生图结构化响应，解码异常或状态异常均转为不可用以触发故障切换。
    private func decodeImagePayload(from stdout: String) throws -> CLIWallpaperOutputPayload {
        let structured: String
        do {
            structured = try Self.extractStructuredContent(from: stdout)
        } catch {
            logger.warning("Antigravity image envelope unavailable: \(error.localizedDescription, privacy: .public)")
            throw SmartDesktopError.llmUnavailable("Antigravity CLI image generation did not return valid output")
        }
        let jsonText = LLMProviderSupport.extractJSONObject(from: structured)
        guard let decoded = try? JSONDecoder().decode(CLIWallpaperOutputPayload.self, from: Data(jsonText.utf8)) else {
            throw SmartDesktopError.llmUnavailable("Antigravity CLI returned malformed image payload JSON")
        }
        return decoded
    }

    /// 在受控根目录、常规文件与体积预检保护下读取并魔数校验生成的桌面壁纸图像。
    private func readValidatedGeneratedImage(
        payload: CLIWallpaperOutputPayload,
        tempDir: URL
    ) throws -> ValidatedWallpaperImage {
        let roots = resolvedAllowedImageRoots(tempDir: tempDir)
        guard let imageURL = WallpaperImageGenSupport.resolveAllowedImageURL(
            rawPath: payload.imagePath,
            relativeTo: tempDir,
            allowedRoots: roots
        ) else {
            throw SmartDesktopError.llmUnavailable(
                "Antigravity CLI image-generator returned empty or disallowed imagePath"
            )
        }
        return try WallpaperImageGenSupport.readValidatedImageBytes(at: imageURL, allowedRoots: roots)
    }

    /// 计算本次调用允许读取生图产物的受控根目录集合，拒绝任意用户目录与系统路径。
    private func resolvedAllowedImageRoots(tempDir: URL) -> [URL] {
        if let customRoots = allowedImageRoots {
            return [tempDir] + customRoots
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let homeSubdirs = LLMConstants.antigravityAllowedHomeSubdirs.map {
            home.appendingPathComponent($0, isDirectory: true)
        }
        return [tempDir, FileManager.default.temporaryDirectory] + homeSubdirs
    }

    /// 解析生图请求优先级覆盖后的有效 Antigravity 模型名。
    private func resolvedImageModel(for request: LLMImageGenerationRequest) -> String? {
        let candidate = (request.preferredModel ?? modelOverride)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (candidate?.isEmpty == false) ? candidate : nil
    }
}

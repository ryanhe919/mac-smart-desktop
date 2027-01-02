// 定义桌面壁纸生图请求、已校验响应模型、生图通道协议及跨通道公共辅助函数。
import Foundation
import SmartDesktopCore

/// 封装发往支持生图的模型通道的壁纸提示词、画面比例、外观色调与超时参数。
public struct LLMImageGenerationRequest: Sendable, Equatable {
    public let prompt: String
    public let aspectRatio: String
    public let appearance: AppearanceMode
    public let accentColor: String?
    public let timeoutSeconds: TimeInterval
    public let preferredModel: String?

    /// 使用生图提示词、画面宽高比、系统外观模式、可选强调色、超时与覆盖模型初始化生图请求。
    public init(
        prompt: String,
        aspectRatio: String = CoreConstants.wallpaperDefaultAspectRatio,
        appearance: AppearanceMode = .dark,
        accentColor: String? = nil,
        timeoutSeconds: TimeInterval = LLMConstants.wallpaperImageGenTimeoutSeconds,
        preferredModel: String? = nil
    ) {
        self.prompt = prompt
        self.aspectRatio = aspectRatio
        self.appearance = appearance
        self.accentColor = accentColor
        self.timeoutSeconds = timeoutSeconds
        self.preferredModel = preferredModel
    }
}

/// 封装经单边界魔数与体积校验后的桌面壁纸生图响应与通道元数据。
public struct LLMImageGenerationResponse: Sendable, Equatable {
    public let providerId: String
    public let modelName: String
    public let image: ValidatedWallpaperImage
    public let summary: String?
    public let latencyMs: Int

    /// 返回已校验壁纸图像的原始字节数据。
    public var imageData: Data {
        image.data
    }

    /// 返回已校验壁纸图像对应的标准 MIME 媒体类型。
    public var mimeType: String {
        image.mimeType
    }

    /// 使用命中通道标识、生效模型名、已校验图像载体、可选摘要与毫秒耗时初始化生图响应。
    public init(
        providerId: String,
        modelName: String,
        image: ValidatedWallpaperImage,
        summary: String? = nil,
        latencyMs: Int
    ) {
        self.providerId = providerId
        self.modelName = modelName
        self.image = image
        self.summary = summary
        self.latencyMs = latencyMs
    }
}

/// 抽象可供支持桌面壁纸生图的模型通道实现的异步图像生成协议。
public protocol ImageGeneratingProvider: Sendable {
    var id: String { get }
    var displayName: String { get }

    /// 按请求提示词与主题约束生成桌面壁纸并在单一信任边界完成图像校验后返回结果。
    func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse
}

/// 解码订阅 CLI 通道生图结构化输出中的图像路径与可选摘要载体。
struct CLIWallpaperOutputPayload: Decodable {
    let imagePath: String?
    let summary: String?
}

/// 提供三通道生图复用的 Apple Liquid Glass 壁纸提示词组装与产物目录检索辅助方法。
enum WallpaperImageGenSupport {
    /// 结合外观、系统强调色与宽高比构造通用的 Liquid Glass 桌面壁纸视觉规范说明。
    static func buildVisualPrompt(for request: LLMImageGenerationRequest) -> String {
        let appearanceText = request.appearance == .dark
            ? "dark macOS appearance (deep calm low-glare backdrop for crisp translucent dark glass)"
            : "light macOS appearance (airy luminous calm backdrop for translucent frosted light glass)"
        let accentPart = request.accentColor.map { ", subtly harmonizing with system accent \($0)" } ?? ""
        let trimmedPrompt = request.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let basePrompt = trimmedPrompt.isEmpty ? defaultFallbackPrompt(for: request.appearance) : trimmedPrompt
        return """
        Create a single ultra-high-resolution \(request.aspectRatio) macOS desktop wallpaper designed for \
        Apple Liquid Glass widgets.
        Visual brief: \(basePrompt)
        Theme constraints: \(appearanceText)\(accentPart). Keep the central 40% calm and uncluttered for \
        visual breathing room, with refined depth near the left and right edges. Strictly NO text, NO letters, \
        NO numbers, NO logos, NO watermarks, and NO UI cards or frames.
        """
    }

    /// 按暗亮外观返回缺省推荐词时使用的确定性液态玻璃适配壁纸提示词。
    static func defaultFallbackPrompt(for appearance: AppearanceMode) -> String {
        appearance == .light
            ? LLMConstants.wallpaperFallbackLightPrompt
            : LLMConstants.wallpaperFallbackDarkPrompt
    }

    /// 将通道标识映射为面向对话摘要与状态提示展示的友好生图引擎名称。
    static func engineDisplayName(for providerId: String) -> String {
        switch providerId {
        case LLMConstants.providerIdAntigravity:
            LLMConstants.wallpaperEngineLabelAntigravity
        case LLMConstants.providerIdCodex:
            LLMConstants.wallpaperEngineLabelCodex
        case LLMConstants.providerIdGemini:
            LLMConstants.wallpaperEngineLabelGemini
        default:
            providerId
        }
    }

    /// 将空白或仅含空白符的可选生图摘要规范化为 nil。
    static func normalizedSummary(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// 校验字符串是否为仅含安全 ASCII 字符且不含目录穿越语义的单段标识符。
    static func isSafeSinglePathSegment(_ raw: String) -> Bool {
        guard !raw.isEmpty,
              raw != LLMConstants.wallpaperPathCurrentSegment,
              raw != LLMConstants.wallpaperPathTraversalSegment,
              !raw.contains(LLMConstants.wallpaperPathTraversalSegment),
              !raw.contains(LLMConstants.wallpaperPathSlash),
              !raw.contains(LLMConstants.wallpaperPathBackslash),
              !raw.contains(LLMConstants.wallpaperPathNullChar)
        else {
            return false
        }
        return raw.unicodeScalars.allSatisfy { LLMConstants.safeSingleSegmentCharset.contains($0) }
    }

    /// 将以波浪号开头的路径字符串展开为指定用户主目录下的绝对路径字符串。
    static func expandTildePathString(
        _ raw: String,
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> String {
        guard raw == LLMConstants.homeTildePrefix
            || raw.hasPrefix("\(LLMConstants.homeTildePrefix)\(LLMConstants.wallpaperPathSlash)") else {
            return raw
        }
        return homeDirectoryPath + String(raw.dropFirst())
    }

    /// 将以波浪号开头的路径展开为当前用户主目录下的本地文件地址。
    static func expandTildePath(_ raw: String, isDirectory: Bool = false) -> URL {
        URL(fileURLWithPath: expandTildePathString(raw), isDirectory: isDirectory)
    }

    /// 判断已解析软链接与标准化的候选路径是否严格落于规范根目录路径前缀之内。
    static func isCanonicalPath(_ candidate: String, insideRoot root: String) -> Bool {
        let slash = LLMConstants.wallpaperPathSlash
        let trimmedRoot = root.count > 1 && root.hasSuffix(slash) ? String(root.dropLast()) : root
        if trimmedRoot == slash {
            return candidate.hasPrefix(slash)
        }
        return candidate == trimmedRoot || candidate.hasPrefix("\(trimmedRoot)\(slash)")
    }

    /// 校验原始路径不含穿越与非法字符、解析软链接并确认严格落于允许根目录集合之内。
    static func resolveAllowedImageURL(
        rawPath: String?,
        relativeTo baseDir: URL,
        allowedRoots: [URL]
    ) -> URL? {
        guard let trimmed = rawPath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              !trimmed.contains(LLMConstants.wallpaperPathNullChar),
              !trimmed.contains(LLMConstants.wallpaperPathBackslash)
        else {
            return nil
        }
        let segments = trimmed.split(separator: Character(LLMConstants.wallpaperPathSlash))
        guard !segments.contains(where: { $0 == LLMConstants.wallpaperPathTraversalSegment }) else {
            return nil
        }
        let initialURL = buildInitialFileURL(from: trimmed, relativeTo: baseDir)
        let canonical = initialURL.resolvingSymlinksInPath().standardizedFileURL
        guard isURL(canonical, insideAnyOf: allowedRoots) else {
            return nil
        }
        return canonical
    }

    /// 在受控根目录与常规文件体积预检通过后读取生图字节并执行单边界魔数校验。
    static func readValidatedImageBytes(
        at candidateURL: URL,
        allowedRoots: [URL]
    ) throws -> ValidatedWallpaperImage {
        let canonical = candidateURL.resolvingSymlinksInPath().standardizedFileURL
        guard isURL(canonical, insideAnyOf: allowedRoots) else {
            throw SmartDesktopError.llmUnavailable("Wallpaper image path is outside allowed directories")
        }
        let values: URLResourceValues
        do {
            values = try canonical.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        } catch {
            throw SmartDesktopError.llmUnavailable("Wallpaper image file is unreadable or missing")
        }
        guard values.isRegularFile == true else {
            throw SmartDesktopError.llmUnavailable("Wallpaper image path is not a regular file")
        }
        let minBytes = CoreConstants.wallpaperMinImageBytes
        let maxBytes = CoreConstants.wallpaperMaxImageBytes
        guard let fileSize = values.fileSize, fileSize >= minBytes, fileSize <= maxBytes else {
            throw SmartDesktopError.llmInvalidOutput("Wallpaper image file size is outside allowed bounds")
        }
        let data: Data
        do {
            data = try Data(contentsOf: canonical)
        } catch {
            throw SmartDesktopError.llmUnavailable(
                "Failed reading wallpaper image bytes: \(error.localizedDescription)"
            )
        }
        return try WallpaperImageValidator.validate(data)
    }

    /// 扫描目标目录返回按修改时间降序排列的全部常规栅格图片文件地址列表。
    static func sortedRasterImageURLs(in directory: URL) -> [URL] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        let candidates: [(url: URL, modifiedAt: Date)] = entries.compactMap { url in
            let ext = url.pathExtension.lowercased()
            guard LLMConstants.wallpaperSupportedRasterExtensions.contains(ext) else {
                return nil
            }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            guard values?.isRegularFile == true else {
                return nil
            }
            return (url, values?.contentModificationDate ?? .distantPast)
        }
        return candidates
            .sorted { lhs, rhs in
                if lhs.modifiedAt != rhs.modifiedAt {
                    return lhs.modifiedAt > rhs.modifiedAt
                }
                return lhs.url.lastPathComponent > rhs.url.lastPathComponent
            }
            .map(\.url)
    }

    /// 将已预检的绝对、波浪号或相对路径构造为初始本地文件地址。
    private static func buildInitialFileURL(from trimmed: String, relativeTo baseDir: URL) -> URL {
        let tildePrefix = "\(LLMConstants.homeTildePrefix)\(LLMConstants.wallpaperPathSlash)"
        if trimmed == LLMConstants.homeTildePrefix || trimmed.hasPrefix(tildePrefix) {
            return expandTildePath(trimmed)
        }
        if trimmed.hasPrefix(LLMConstants.wallpaperPathSlash) {
            return URL(fileURLWithPath: trimmed)
        }
        return baseDir.appendingPathComponent(trimmed)
    }

    /// 校验规范化候选地址是否严格位于允许根目录集合中的至少一个规范前缀内。
    private static func isURL(_ canonical: URL, insideAnyOf allowedRoots: [URL]) -> Bool {
        let candidatePath = canonical.path
        return allowedRoots.contains { root in
            let canonicalRoot = root.resolvingSymlinksInPath().standardizedFileURL.path
            return isCanonicalPath(candidatePath, insideRoot: canonicalRoot)
        }
    }
}

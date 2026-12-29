// 提供壁纸生图通道、网关故障切换、终检自动换壁纸与对话回滚测试共用的线程安全测试桩与辅助工具。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM

/// 在内存中记录壁纸读写、应用与按路径恢复调用且零触碰真实系统桌面的隔离测试桩。
final class MockWallpaperManager: WallpaperManaging, @unchecked Sendable {
    private let lock = NSLock()
    private var currentPath: String?
    private var previousPath: String?
    private var appliedImages: [ValidatedWallpaperImage] = []
    private var appliedPaths: [String] = []
    private var shouldThrowOnApply: Bool
    private var shouldThrowOnApplyPath: Bool
    private var applySequence = 0

    /// 使用初始壁纸路径与可选失败开关初始化隔离壁纸管理器桩。
    init(
        initialPath: String? = LLMTestConstants.wallpaperOriginalPath,
        shouldThrowOnApply: Bool = false,
        shouldThrowOnApplyPath: Bool = false
    ) {
        currentPath = initialPath
        self.shouldThrowOnApply = shouldThrowOnApply
        self.shouldThrowOnApplyPath = shouldThrowOnApplyPath
    }

    /// 返回当前内存模拟生效的壁纸绝对路径。
    func currentWallpaperPath() async -> String? {
        lock.withLock { currentPath }
    }

    /// 记录生成的壁纸图像并在未配置失败开关时更新模拟当前与上一张路径。
    func applyGeneratedWallpaper(_ image: ValidatedWallpaperImage) async throws -> WallpaperApplyResult {
        try lock.withLock {
            appliedImages.append(image)
            if shouldThrowOnApply {
                throw SmartDesktopError.actionFailed(LLMTestConstants.wallpaperApplyErrorMessage)
            }
            applySequence += 1
            let oldPath = currentPath
            let nextPath = "\(LLMTestConstants.wallpaperAppliedPathPrefix)\(applySequence).\(image.fileExtension)"
            previousPath = oldPath
            currentPath = nextPath
            return WallpaperApplyResult(appliedPath: nextPath, previousWallpaperPath: oldPath)
        }
    }

    /// 记录按绝对路径恢复或切换壁纸的调用并更新当前模拟路径，按开关模拟恢复失败异常。
    func applyWallpaper(atPath path: String) async throws {
        try lock.withLock {
            appliedPaths.append(path)
            if shouldThrowOnApplyPath {
                throw SmartDesktopError.actionFailed(LLMTestConstants.wallpaperApplyPathErrorMessage)
            }
            currentPath = path
            if previousPath == path {
                previousPath = nil
            }
        }
    }

    /// 恢复上一张模拟壁纸并返回被恢复路径。
    func restorePreviousWallpaper() async throws -> String? {
        lock.withLock {
            guard let prev = previousPath else {
                return nil
            }
            appliedPaths.append(prev)
            currentPath = prev
            previousPath = nil
            return prev
        }
    }

    /// 查询内存桩是否存在可恢复的上一张模拟壁纸路径。
    func hasPreviousWallpaper() async -> Bool {
        lock.withLock { previousPath != nil }
    }

    /// 返回迄今通过 applyGeneratedWallpaper 提交的全部壁纸图像记录。
    func recordedAppliedImages() -> [ValidatedWallpaperImage] {
        lock.withLock { appliedImages }
    }

    /// 返回迄今通过 applyWallpaper(atPath:) 提交的全部恢复路径记录。
    func recordedAppliedPaths() -> [String] {
        lock.withLock { appliedPaths }
    }
}

/// 同时实现 LLMProvider 与 ImageGeneratingProvider 的线程安全脚本化双能提供者桩。
final class ScriptedImageAndLLMProvider: LLMProvider, ImageGeneratingProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let lock = NSLock()
    private var textQueues: [LLMTaskKind: [Result<String, SmartDesktopError>]]
    private var imageQueue: [Result<LLMImageGenerationResponse, SmartDesktopError>]
    private var capturedTextRequests: [LLMRequest] = []
    private var capturedImageRequests: [LLMImageGenerationRequest] = []

    /// 使用通道标识、文本任务脚本队列与生图任务脚本队列初始化双能测试桩。
    init(
        id: String,
        displayName: String? = nil,
        textQueues: [LLMTaskKind: [Result<String, SmartDesktopError>]] = [:],
        imageQueue: [Result<LLMImageGenerationResponse, SmartDesktopError>] = []
    ) {
        self.id = id
        self.displayName = displayName ?? id
        self.textQueues = textQueues
        self.imageQueue = imageQueue
    }

    /// 记录文本请求并按任务类型弹出下一条预设响应或抛出错误。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        let outcome = lock.withLock { () -> Result<String, SmartDesktopError> in
            capturedTextRequests.append(request)
            var list = textQueues[request.taskKind] ?? []
            guard !list.isEmpty else {
                return .failure(.llmUnavailable("\(id) text queue empty"))
            }
            let first = list.removeFirst()
            textQueues[request.taskKind] = list
            return first
        }
        switch outcome {
        case let .success(content):
            return LLMResponse(
                providerId: id,
                modelName: "\(id)-model",
                content: content,
                latencyMs: LLMTestConstants.scriptedLatencyMs
            )
        case let .failure(error):
            throw error
        }
    }

    /// 记录生图请求并弹出下一条预设壁纸响应或抛出领域错误。
    func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse {
        let outcome = lock.withLock { () -> Result<LLMImageGenerationResponse, SmartDesktopError> in
            capturedImageRequests.append(request)
            guard !imageQueue.isEmpty else {
                return .failure(.llmUnavailable("\(id) image queue empty"))
            }
            return imageQueue.removeFirst()
        }
        switch outcome {
        case let .success(response):
            return response
        case let .failure(error):
            throw error
        }
    }

    /// 返回固定就绪的健康状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }

    /// 返回迄今捕获的全部生图请求数组。
    func imageRequests() -> [LLMImageGenerationRequest] {
        lock.withLock { capturedImageRequests }
    }

    /// 返回迄今捕获的全部文本推理请求数组。
    func textRequests() -> [LLMRequest] {
        lock.withLock { capturedTextRequests }
    }
}

/// 构造带指定文件头魔数与尾标字节的合法测试壁纸字节数据。
func makeValidWallpaperBytes(
    header: [UInt8] = LLMTestConstants.wallpaperPNGHeaderBytes,
    marker: UInt8 = LLMTestConstants.wallpaperPNGMarkerByte,
    size: Int = LLMTestConstants.wallpaperMinValidBytes
) -> Data {
    var data = Data(repeating: marker, count: size)
    data.replaceSubrange(0 ..< min(header.count, size), with: header)
    return data
}

/// 构造已通过单边界验证的模拟生图成功响应对象。
func makeSampleImageResponse(
    providerId: String,
    modelName: String? = nil,
    marker: UInt8 = LLMTestConstants.wallpaperPNGMarkerByte
) throws -> LLMImageGenerationResponse {
    let validated = try WallpaperImageValidator.validate(makeValidWallpaperBytes(marker: marker))
    return LLMImageGenerationResponse(
        providerId: providerId,
        modelName: modelName ?? "\(providerId)-img",
        image: validated,
        summary: LLMTestConstants.wallpaperSummarySample,
        latencyMs: LLMTestConstants.scriptedLatencyMs
    )
}

/// 创建自动隔离的临时目录用于 CLI 生图文件读写测试。
func makeWallpaperTempDir() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
        "\(LLMTestConstants.wallpaperTempDirPrefix)\(UUID().uuidString)",
        isDirectory: true
    )
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

/// 构造仅对给定路径返回可执行的确定性 CLI 定位器。
func makeWallpaperCLILocator(executablePaths: Set<String>) -> CLIBinaryLocator {
    CLIBinaryLocator(homeDirectoryPath: LLMTestConstants.fakeHomeDir) { path in
        executablePaths.contains(path)
    }
}

/// 构造标准测试用桌面壁纸生图请求对象。
func makeSampleWallpaperImageRequest() -> LLMImageGenerationRequest {
    LLMImageGenerationRequest(prompt: LLMTestConstants.wallpaperPromptSample, appearance: .dark)
}

/// 构造 Antigravity 成功态结构化生图 JSON 封包文本。
func makeAgyImageEnvelope(imagePath: String) -> String {
    #"{"status":"SUCCESS","structured_output":"#
        + #"{"imagePath":"\#(imagePath)","summary":"\#(LLMTestConstants.wallpaperSummarySample)"}}"#
}

/// 向 Codex 命令行参数中指定的 -o 文件写入结构化 imagePath JSON 载荷。
func writeCodexImageOutputJSON(args: [String], imagePath: String) throws {
    guard let idx = args.firstIndex(of: LLMConstants.codexFlagOutputFile), args.indices.contains(idx + 1) else {
        return
    }
    let json = #"{"imagePath":"\#(imagePath)","summary":"\#(LLMTestConstants.wallpaperSummarySample)"}"#
    try Data(json.utf8).write(to: URL(fileURLWithPath: args[idx + 1]))
}

/// 线程安全记录子进程桩调用次数的轻量计数器。
final class WallpaperAttemptCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    /// 递增计数并返回更新后的调用序号。
    func incrementAndGet() -> Int {
        lock.withLock {
            count += 1
            return count
        }
    }
}

/// 使用指定路由模式与四通道提供者构造隔离生图网关。
func makeWallpaperGateway(
    routeMode: LLMRouteMode,
    primaryCLI: CLIProviderKind = .antigravity,
    agy: any LLMProvider,
    codex: any LLMProvider,
    local: any LLMProvider = ScriptedImageAndLLMProvider(id: LLMConstants.providerIdLocal),
    gemini: any LLMProvider,
    recorder: DiagnosticsRecorder? = nil
) -> LLMGateway {
    LLMGateway(
        preferences: AIProviderPreferences(routeMode: routeMode, primaryCLI: primaryCLI),
        antigravityProvider: agy,
        codexProvider: codex,
        localProvider: local,
        geminiProvider: gemini,
        diagnosticsRecorder: recorder
    )
}

/// 在 Codex 临时工作目录嵌套子目录写入合法 JPEG 并将绝对路径写入 -o 响应文件以验证二级回退。
func writeNestedCodexFallbackJPEG(args: [String], workdir: URL?) throws {
    guard let workdir else {
        return
    }
    let nested = workdir.appendingPathComponent(LLMTestConstants.wallpaperNestedWorkdirSubdir, isDirectory: true)
    try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
    let outURL = nested.appendingPathComponent(LLMTestConstants.wallpaperCodexFallbackOutFileName)
    try makeValidWallpaperBytes(header: LLMTestConstants.wallpaperJPEGHeaderBytes).write(to: outURL)
    try writeCodexImageOutputJSON(args: args, imagePath: outURL.path)
}

/// 构造返回单张合法最小 PNG 的零缺陷离屏验证器桩。
func makeSinglePNGVerifier() -> ScriptedVisualVerifier {
    let capture = VisualCaptureResult(
        pngData: Data(LLMTestConstants.samplePNGBytes), domIssues: [],
        captureLatencyMs: LLMTestConstants.agentCaptureLatencyMs
    )
    return ScriptedVisualVerifier(results: [capture])
}

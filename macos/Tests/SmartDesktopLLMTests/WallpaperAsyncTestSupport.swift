// 提供壁纸异步非阻断测试闸门、门控生图提供者桩与意外异常故障切换辅助工具。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 线程安全且响应任务取消的异步信号闸门，用于确定性编排后台换壁纸并发与取消时序。
final class AsyncTestGate: @unchecked Sendable {
    private let lock = NSLock()
    private var isOpen = false
    private var waiters: [UUID: CheckedContinuation<Void, Never>] = [:]

    /// 挂起当前任务直至闸门打开或当前任务被取消后立即恢复。
    func wait() async {
        let waiterId = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let resumeNow = lock.withLock { () -> Bool in
                    if isOpen || Task.isCancelled {
                        return true
                    }
                    waiters[waiterId] = continuation
                    return false
                }
                if resumeNow {
                    continuation.resume()
                }
            }
        } onCancel: {
            let pending = lock.withLock { waiters.removeValue(forKey: waiterId) }
            pending?.resume()
        }
    }

    /// 打开闸门并唤醒当前所有等待中的任务。
    func release() {
        let pending = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            isOpen = true
            let current = Array(waiters.values)
            waiters.removeAll()
            return current
        }
        for continuation in pending {
            continuation.resume()
        }
    }
}

/// 描述单次门控生图调用的预设返回值与可选进入、放行及退出同步闸门。
struct ScriptedImageStep: Sendable {
    let result: Result<LLMImageGenerationResponse, SmartDesktopError>
    let enteredGate: AsyncTestGate?
    let releaseGate: AsyncTestGate?
    let exitedGate: AsyncTestGate?

    /// 使用预设生图结果与可选异步同步闸门初始化单步脚本项。
    init(
        result: Result<LLMImageGenerationResponse, SmartDesktopError>,
        enteredGate: AsyncTestGate? = nil,
        releaseGate: AsyncTestGate? = nil,
        exitedGate: AsyncTestGate? = nil
    ) {
        self.result = result
        self.enteredGate = enteredGate
        self.releaseGate = releaseGate
        self.exitedGate = exitedGate
    }
}

/// 支持按步骤挂载异步闸门暂停与恢复的线程安全脚本化双能提供者测试桩。
final class GatedImageAndLLMProvider: LLMProvider, ImageGeneratingProvider, @unchecked Sendable {
    let id: String
    let displayName: String

    private let lock = NSLock()
    private var textQueues: [LLMTaskKind: [Result<String, SmartDesktopError>]]
    private var imageSteps: [ScriptedImageStep]
    private var capturedImageRequests: [LLMImageGenerationRequest] = []

    /// 使用通道标识、文本任务脚本队列与门控生图步骤队列初始化双能测试桩。
    init(
        id: String,
        textQueues: [LLMTaskKind: [Result<String, SmartDesktopError>]] = [:],
        imageSteps: [ScriptedImageStep] = []
    ) {
        self.id = id
        displayName = id
        self.textQueues = textQueues
        self.imageSteps = imageSteps
    }

    /// 按任务类型弹出下一条预设文本推理输出或抛出领域错误。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        let outcome = lock.withLock { () -> Result<String, SmartDesktopError> in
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

    /// 记录生图请求、按步骤闸门同步暂停与通知，随后返回预设壁纸响应或抛出错误。
    func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse {
        let step = lock.withLock { () -> ScriptedImageStep? in
            capturedImageRequests.append(request)
            guard !imageSteps.isEmpty else {
                return nil
            }
            return imageSteps.removeFirst()
        }
        guard let step else {
            throw SmartDesktopError.llmUnavailable("\(id) image queue empty")
        }
        step.enteredGate?.release()
        if let releaseGate = step.releaseGate {
            await releaseGate.wait()
        }
        defer { step.exitedGate?.release() }
        switch step.result {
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
}

/// 模拟底层网络或系统运行时抛出的非 SmartDesktopError 意外异常类型。
struct UnexpectedWallpaperRuntimeError: LocalizedError, Sendable {
    let message: String

    /// 返回本地化错误描述文案以供网关诊断日志记录。
    var errorDescription: String? {
        message
    }
}

/// 在生图调用时固定抛出非 SmartDesktopError 意外异常的故障切换测试提供者桩。
struct UnexpectedErrorImageProvider: LLMProvider, ImageGeneratingProvider, Sendable {
    let id: String
    let displayName: String
    let errorMessage: String

    /// 文本推理回退抛出通道不可用错误。
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        throw SmartDesktopError.llmUnavailable("\(id) text unused")
    }

    /// 固定抛出非 SmartDesktopError 意外异常以验证网关捕获并故障切换。
    func generateImage(_ request: LLMImageGenerationRequest) async throws -> LLMImageGenerationResponse {
        throw UnexpectedWallpaperRuntimeError(message: errorMessage)
    }

    /// 返回固定就绪的健康状态。
    func healthCheck() async -> ProviderHealth {
        ProviderHealth(id: id, displayName: displayName, status: .ready, detail: "ready")
    }
}

/// 构造指定单行或多行摘要文本的 Antigravity 成功态结构化生图 JSON 封包。
func makeAgyImageEnvelope(imagePath: String, summary: String) throws -> String {
    let payload: [String: Any] = [
        "status": LLMConstants.agySuccessStatus,
        "structured_output": [
            "imagePath": imagePath,
            "summary": summary,
        ],
    ]
    let data = try JSONSerialization.data(withJSONObject: payload)
    guard let text = String(data: data, encoding: .utf8) else {
        throw SmartDesktopError.internalError("Failed encoding agy image envelope")
    }
    return text
}

/// 向 Codex 命令行 -o 参数指向的文件写入含自定义摘要与可选图像路径的结构化 JSON。
func writeCodexImageOutputJSON(args: [String], imagePath: String?, summary: String) throws {
    guard let idx = args.firstIndex(of: LLMConstants.codexFlagOutputFile), args.indices.contains(idx + 1) else {
        return
    }
    let payload: [String: Any] = [
        "imagePath": imagePath ?? NSNull(),
        "summary": summary,
    ]
    let data = try JSONSerialization.data(withJSONObject: payload)
    try data.write(to: URL(fileURLWithPath: args[idx + 1]))
}

/// 断言给定异步闭包抛出具备预期 BridgeErrorCode 错误码的 SmartDesktopError。
func assertThrowsWallpaperError(
    _ expectedCode: BridgeErrorCode,
    operation: () async throws -> Void
) async {
    do {
        try await operation()
        Issue.record("Expected SmartDesktopError.\(expectedCode.rawValue)")
    } catch let error as SmartDesktopError {
        #expect(error.code == expectedCode)
    } catch {
        Issue.record("Unexpected error type: \(error)")
    }
}

/// 封装双轮非阻断异步换壁纸与旧任务取消回归测试使用的隔离依赖集合。
@MainActor
struct TwoRoundAsyncBeautifyFixture {
    let store: DesktopStateService
    let service: AILayoutDesignService
    let wallpaperManager: MockWallpaperManager
    let collector: ReviewStatusCollector
    let r1Entered: AsyncTestGate
    let r1Release: AsyncTestGate
    let r1Exited: AsyncTestGate
    let round2Image: LLMImageGenerationResponse
}

/// 构造首轮门控暂停、次轮立即返回不同壁纸的双轮非阻断异步美化测试夹具。
@MainActor
func makeTwoRoundAsyncBeautifyFixture() throws -> TwoRoundAsyncBeautifyFixture {
    let store = try makeAgentDesktopService(includeExistingClock: false)
    let (r1Entered, r1Release, r1Exited) = (AsyncTestGate(), AsyncTestGate(), AsyncTestGate())
    let round2Image = try makeSampleImageResponse(
        providerId: LLMConstants.providerIdAntigravity, marker: LLMTestConstants.wallpaperSecondMarkerByte
    )
    let provider = try makeTwoRoundGatedProvider(
        entered: r1Entered, release: r1Release, exited: r1Exited, round2Image: round2Image
    )
    let unused = ScriptedImageAndLLMProvider(id: LLMTestConstants.unusedProviderId)
    let gateway = makeWallpaperGateway(selectedProvider: .antigravity, agy: provider, codex: unused, gemini: unused)
    let wallpaperManager = MockWallpaperManager()
    let service = AILayoutDesignService(
        store: store, gateway: gateway,
        critiqueService: VisualCritiqueService(gateway: gateway, visualVerifier: makeSinglePNGVerifier()),
        wallpaperManager: wallpaperManager, autoReplaceWallpaperEnabled: { true }
    )
    return TwoRoundAsyncBeautifyFixture(
        store: store, service: service, wallpaperManager: wallpaperManager, collector: ReviewStatusCollector(),
        r1Entered: r1Entered, r1Release: r1Release, r1Exited: r1Exited, round2Image: round2Image
    )
}

/// 构造首轮门控、次轮立即返回不同壁纸的双轮双能提供者测试桩。
private func makeTwoRoundGatedProvider(
    entered: AsyncTestGate,
    release: AsyncTestGate,
    exited: AsyncTestGate,
    round2Image: LLMImageGenerationResponse
) throws -> GatedImageAndLLMProvider {
    let round1Image = try makeSampleImageResponse(
        providerId: LLMConstants.providerIdAntigravity, marker: LLMTestConstants.wallpaperOlderPNGMarkerByte
    )
    let layoutOK: Result<String, SmartDesktopError> = .success(LLMTestConstants.layoutMirroredBentoJSON)
    let visionBad: Result<String, SmartDesktopError> = .success(LLMTestConstants.wallpaperVisionMismatchJSON)
    return GatedImageAndLLMProvider(
        id: LLMConstants.providerIdAntigravity,
        textQueues: [.layoutPlan: [layoutOK, layoutOK], .visualReview: [visionBad, visionBad]],
        imageSteps: [
            ScriptedImageStep(
                result: .success(round1Image), enteredGate: entered, releaseGate: release, exitedGate: exited
            ),
            ScriptedImageStep(result: .success(round2Image)),
        ]
    )
}

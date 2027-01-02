// 提供核心覆盖率测试共用的隔离环境构造、离线网络协议桩、通用 Bridge 接收桩与图像合成工具。
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SmartDesktopActions
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM
import Testing
import WebKit
@testable import SmartDesktopApp

/// 串联执行全部核心模块覆盖率子套件以避免全局 URLProtocol 与离屏窗口状态串扰。
@Suite(.serialized)
enum CoverageCoreRoot {}

/// 记录 BridgeRouter 发往 Web 画布全部原始 JSON 消息的线程安全接收桩。
@MainActor
final class CoverageCoreBridgeSink: BridgeMessageSink {
    private(set) var sentJSONs: [String] = []

    /// 追加单条发往画布的 JSON 文本。
    func sendBridgeJSON(_ json: String) {
        sentJSONs.append(json)
    }

    /// 返回按 JSON 字典解析后的最新一条封包。
    func lastEnvelope() -> [String: Any]? {
        guard let last = sentJSONs.last,
              let data = last.data(using: .utf8) else {
            return nil
        }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}

/// 捕获 WKURLSchemeTask 响应状态码、响应头与响应字节的内存任务替身。
final class CoverageCoreSchemeTask: NSObject, WKURLSchemeTask {
    let request: URLRequest
    private(set) var receivedResponses: [URLResponse] = []
    private(set) var receivedData = Data()
    private(set) var didFinishCount: Int = 0
    private(set) var failedError: (any Error)?

    /// 使用指定请求对象初始化内存 Scheme 任务替身。
    init(request: URLRequest) {
        self.request = request
        super.init()
    }

    /// 记录处理器发回的 HTTP 响应对象。
    func didReceive(_ response: URLResponse) {
        receivedResponses.append(response)
    }

    /// 追加处理器发回的资源数据块。
    func didReceive(_ data: Data) {
        receivedData.append(data)
    }

    /// 标记资源加载任务正常结束。
    func didFinish() {
        didFinishCount += 1
    }

    /// 记录处理器报告的任务失败错误。
    func didFailWithError(_ error: any Error) {
        failedError = error
    }
}

/// 拦截 URLSession.shared 请求并返回确定性离线 HTTP 或错误结果的测试协议桩。
final class CoverageCoreURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var handler: (@Sendable (URLRequest) throws -> (URLResponse, Data))?

    /// 注册拦截回调并启用自定义 URLProtocol 协议类。
    static func install(handler: @escaping @Sendable (URLRequest) throws -> (URLResponse, Data)) {
        lock.withLock {
            self.handler = handler
        }
        URLProtocol.registerClass(Self.self)
    }

    /// 清空拦截回调并注销自定义 URLProtocol 协议类。
    static func uninstall() {
        URLProtocol.unregisterClass(Self.self)
        lock.withLock {
            handler = nil
        }
    }

    /// 判断当前请求是否由测试协议桩接管，仅拦截显式注册期间的 HTTP 或 HTTPS 请求。
    override static func canInit(with request: URLRequest) -> Bool {
        guard let scheme = request.url?.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return false
        }
        return lock.withLock { handler != nil }
    }

    /// 返回规范化请求对象。
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    /// 执行预设回调并将响应、数据或错误同步回报给 URLProtocol 客户端。
    override func startLoading() {
        let activeHandler = Self.lock.withLock { Self.handler }
        guard let activeHandler else {
            client?.urlProtocol(
                self,
                didFailWithError: NSError(
                    domain: AppUITestConstants.covCoreUnknownErrorDomain,
                    code: AppUITestConstants.covCoreUnknownErrorCode
                )
            )
            return
        }
        do {
            let (response, data) = try activeHandler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if !data.isEmpty {
                client?.urlProtocol(self, didLoad: data)
            }
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    /// 停止离线测试请求的加载过程。
    override func stopLoading() {}
}

/// 模拟会抛出领域错误或非领域错误的 Prompt 处理器测试桩。
final class CoverageCoreThrowingPromptHandler: WidgetPromptHandling, @unchecked Sendable {
    let errorToThrow: any Error

    /// 使用待抛出的错误对象初始化 Prompt 测试桩。
    init(errorToThrow: any Error) {
        self.errorToThrow = errorToThrow
    }

    /// 始终抛出预设错误以覆盖 BridgeRouter 错误响应分支。
    func handlePrompt(
        requestId: String,
        params: WidgetSubmitPromptParams,
        onStatus: @escaping @MainActor @Sendable (PlannerStatusPayload) -> Void
    ) async throws -> WidgetSubmitPromptResult {
        _ = requestId
        _ = params
        _ = onStatus
        throw errorToThrow
    }
}

/// 模拟会抛出领域错误或非领域错误的对话助手处理器测试桩。
final class CoverageCoreThrowingAssistantHandler: DesktopAssistantHandling, @unchecked Sendable {
    let errorToThrow: any Error

    /// 使用待抛出的错误对象初始化对话助手测试桩。
    init(errorToThrow: any Error) {
        self.errorToThrow = errorToThrow
    }

    /// 始终抛出预设错误以验证助手发送消息错误映射。
    func handleMessage(
        requestId: String,
        params: AssistantSendMessageParams,
        onProgress: @escaping @MainActor @Sendable (AssistantProgressPayload) -> Void,
        onSnapshotChanged: @escaping @MainActor @Sendable (StateSnapshot) -> Void
    ) async throws -> AssistantSendMessageResult {
        _ = requestId
        _ = params
        _ = onProgress
        _ = onSnapshotChanged
        throw errorToThrow
    }

    /// 始终抛出预设错误以验证撤销轮次失败分支。
    func undoTurn(params: AssistantUndoTurnParams) async throws -> AssistantUndoTurnResult {
        _ = params
        throw errorToThrow
    }

    /// 始终抛出预设错误以验证清空会话失败分支。
    func resetSession(params: AssistantResetSessionParams) async throws -> AssistantResetSessionResult {
        _ = params
        throw errorToThrow
    }
}

/// 聚合核心覆盖率测试常用的临时目录、图像构造、隔离 AppDelegate 装配与异步等待辅助方法。
@MainActor
enum CoverageCoreSupport {
    private static let sharedReadOnlyAssetStore: WidgetAssetStore = .init(
        storageDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.covCoreTempPrefix)shared-readonly-assets",
            isDirectory: true
        ),
        localFilePicker: { nil }
    )

    /// 构造标准亮色外观主题状态供外观与主题切换覆盖率测试复用。
    static var lightTheme: ThemeState {
        ThemeState(
            appearance: .light,
            accentColor: CoreConstants.defaultLightAccentHex,
            wallpaperTone: .light,
            wallpaperLuminance: 0.82,
            reducedTransparency: false,
            reducedMotion: false
        )
    }

    /// 创建供单个测试用例独占使用的临时目录。
    nonisolated static func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.covCoreTempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 创建用于测试的纯色 RGBA CGImage 位图。
    nonisolated static func makeSolidCGImage(
        width: Int = AppUITestConstants.covCoreImageSidePx,
        height: Int = AppUITestConstants.covCoreImageSidePx,
        red: UInt8 = 40,
        green: UInt8 = 120,
        blue: UInt8 = 220
    ) -> CGImage? {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for index in 0 ..< (width * height) {
            let offset = index * 4
            bytes[offset] = red
            bytes[offset + 1] = green
            bytes[offset + 2] = blue
            bytes[offset + 3] = 255
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else {
            return nil
        }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    /// 将指定纯色位图编码为合法 PNG 字节数据。
    nonisolated static func makePNGData(
        width: Int = AppUITestConstants.covCoreImageSidePx,
        height: Int = AppUITestConstants.covCoreImageSidePx,
        red: UInt8 = 40,
        green: UInt8 = 120,
        blue: UInt8 = 220
    ) throws -> Data {
        guard let image = makeSolidCGImage(width: width, height: height, red: red, green: green, blue: blue) else {
            throw SmartDesktopError.internalError("Failed creating test CGImage")
        }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
            throw SmartDesktopError.internalError("Failed creating PNG destination")
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw SmartDesktopError.internalError("Failed finalizing PNG data")
        }
        return data as Data
    }

    /// 将指定纯色位图编码为合法 JPEG 字节数据。
    nonisolated static func makeJPEGData(
        width: Int = AppUITestConstants.covCoreImageSidePx,
        height: Int = AppUITestConstants.covCoreImageSidePx
    ) throws -> Data {
        guard let image = makeSolidCGImage(width: width, height: height) else {
            throw SmartDesktopError.internalError("Failed creating test JPEG CGImage")
        }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else {
            throw SmartDesktopError.internalError("Failed creating JPEG destination")
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw SmartDesktopError.internalError("Failed finalizing JPEG data")
        }
        return data as Data
    }

    /// 创建不拉起冗余 WKWebView 的轻量隔离 AppDelegate 以高速覆盖各类业务回调与异常分支。
    static func makeIsolatedAppDelegate(
        tempRoot: URL,
        initialWallpaperPath: String? = nil,
        updateTransport: (any UpdateHTTPTransport)? = nil,
        includeAppearanceMonitor: Bool = false
    ) throws -> (delegate: AppDelegate, service: DesktopStateService, sink: CoverageCoreBridgeSink) {
        CoverageViewsRenderSupport.preventAutomaticTermination()
        let database = try SQLiteDatabase.inMemory()
        let service = try DesktopStateService(database: database, initialTheme: .defaultDark, initialWindowMode: .desktop)
        let diagnostics = DiagnosticsRecorder()
        let pluginsDir = tempRoot.appendingPathComponent(AppUITestConstants.covCorePluginsSubdir, isDirectory: true)
        let presetsDir = tempRoot.appendingPathComponent(AppUITestConstants.covCorePresetsSubdir, isDirectory: true)
        let wallpapersDir = tempRoot.appendingPathComponent(AppUITestConstants.covCoreWallpapersSubdir, isDirectory: true)
        let toolchainDir = tempRoot.appendingPathComponent(AppUITestConstants.covCoreToolchainSubdir, isDirectory: true)
        try FileManager.default.createDirectory(at: pluginsDir, withIntermediateDirectories: true)
        let assetStore = sharedReadOnlyAssetStore
        let wallpaperManager = DesktopWallpaperManager(
            storageDirectory: wallpapersDir,
            currentURLProvider: { initialWallpaperPath.map { URL(fileURLWithPath: $0) } },
            applyURLHandler: { _ in }
        )
        let detector = RustToolchainDetector(
            processRunner: CoverageCoreOfflineProcessRunner(),
            isExecutable: { _ in false }
        )
        let installer = ManagedToolchainInstaller(
            toolchainBaseDirectoryURL: toolchainDir,
            processRunner: CoverageCoreOfflineProcessRunner(),
            isExecutable: { _ in false }
        )
        let compiler = RustPluginCompiler(pluginsDirectoryURL: pluginsDir, detector: detector)
        let bus = SignalBus()
        let host = RustPluginHost(
            pluginsDirectoryURL: pluginsDir,
            compiler: compiler,
            signalBus: bus,
            pluginRepository: PluginRepository(database: database)
        )
        let pluginRuntime = RustPluginRuntimeComponents(
            signalBus: bus,
            detector: detector,
            managedToolchainInstaller: installer,
            compiler: compiler,
            host: host
        )
        let delegate = AppDelegate()
        let prefs = service.currentPreferences()
        let aiRuntime = delegate.buildAIRuntime(
            service: service,
            preferences: prefs.ai,
            diagnosticsRecorder: diagnostics,
            wallpaperManagerOverride: wallpaperManager,
            assetStoreOverride: assetStore,
            pluginCompiler: compiler,
            pluginHost: host
        )
        let guardChecker = delegate.makeActionGuard(for: prefs)
        let executor = SafeActionExecutor(actionGuard: guardChecker)
        let sink = CoverageCoreBridgeSink()
        let router = BridgeRouter(
            store: service,
            actionGuard: guardChecker,
            actionExecutor: executor,
            promptHandler: aiRuntime.generationService,
            assistantHandler: aiRuntime.agentService,
            pluginHost: host,
            assetStore: assetStore,
            llmGateway: aiRuntime.gateway,
            diagnosticsRecorder: diagnostics
        )
        router.messageSink = sink
        delegate.diagnosticsRecorder = diagnostics
        delegate.autoPlanner = AutoPlanner(diagnosticsRecorder: diagnostics)
        delegate.storeCoreModules(service: service, executor: executor, aiRuntime: aiRuntime, pluginRuntime: pluginRuntime)
        delegate.bridgeRouter = router
        if includeAppearanceMonitor {
            delegate.appearanceMonitor = AppearanceMonitor()
        }
        delegate.assembleControllers(
            service: service,
            signalBus: bus,
            preferences: prefs,
            initialTheme: .defaultDark,
            hasGeminiAPIKey: false,
            diagnosticsRecorder: diagnostics
        )
        let libraryStore = LocalPresetLibraryStore(directoryURL: presetsDir)
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: libraryStore,
            widgetAssetStore: assetStore,
            wallpaperManager: wallpaperManager,
            rustPluginHost: host,
            rustPluginCompiler: compiler
        )
        delegate.presetWindowController = PresetWindowController(coordinator: coordinator, theme: .defaultDark)
        let mockTransport = updateTransport ?? MockUpdateHTTPTransport { _ in
            (Data(), AppUITestConstants.covCoreUpdateHTTPStatusNotFound)
        }
        delegate.updateService = AppUpdateService(
            currentVersion: SemanticVersion(major: 1, minor: 0, patch: 0),
            bundleURL: tempRoot.appendingPathComponent("Test.app", isDirectory: true),
            transport: mockTransport,
            installer: MockAppUpdateInstaller(selfReplaceAllowed: false),
            clock: FixedUpdateClock(timestampMs: AppUITestConstants.covCoreFixedClockMs)
        )
        return (delegate, service, sink)
    }

    /// 彻底清理测试隔离构造的 AppDelegate 窗口、监听与后台任务。
    static func teardown(_ delegate: AppDelegate) {
        delegate.rustPluginHost = nil
        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        if let window = delegate.windowController?.window {
            CoverageViewsRenderSupport.teardownOffscreenWindow(window)
        }
        delegate.onboardingWindowController?.closeWindow()
    }

    /// 轮询挂起主线程任务直到条件满足或达到最大重试次数。
    static func waitUntil(
        maxAttempts: Int = AppUITestConstants.covCoreAsyncWaitAttempts,
        condition: () -> Bool
    ) async -> Bool {
        for _ in 0 ..< maxAttempts {
            if condition() {
                return true
            }
            try? await Task.sleep(nanoseconds: UInt64(AppUITestConstants.covCoreRunLoopTick * 1_000_000_000))
        }
        return condition()
    }
}

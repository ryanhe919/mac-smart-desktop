// 实现基于屏幕外可合成离屏 WKWebView 的画布生命周期、有界超时控制与验证入口。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore
import WebKit

/// 复用真实画布静态资源与 Bridge 协议执行离屏渲染、DOM 体检与真图捕获的验证器。
@MainActor
public final class OffscreenVisualVerifier: NSObject, VisualVerifying, WKNavigationDelegate {
    let schemeHandler: SmartDesktopSchemeHandler
    let clock: any ClockProtocol
    let logger = AppLogger.logger(for: .bridge)
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()

    var offscreenWindow: NSWindow?
    var webView: WKWebView?
    var userContentController: WKUserContentController?
    var isPageLoaded = false
    var loadFinishHandler: (@MainActor (Bool) -> Void)?
    var pendingCancelHandlers: [UUID: @MainActor () -> Void] = [:]
    var latestSnapshot: StateSnapshot?

    /// 使用自定义资源协议处理器与时钟初始化原生离屏可视化验证器。
    public init(
        schemeHandler: SmartDesktopSchemeHandler = SmartDesktopSchemeHandler(),
        clock: any ClockProtocol = SystemClock()
    ) {
        self.schemeHandler = schemeHandler
        self.clock = clock
        super.init()
    }

    /// 在严格总时长预算内完成离屏画布渲染、DOM 缺陷扫描与真实 PNG 截图捕获。
    public func verify(snapshot: StateSnapshot) async -> VisualCaptureResult {
        let startMs = clock.nowTimestampMs()
        guard let entryURL = resolveCanvasEntryURL(),
              case .success = schemeHandler.resolveAssetURL(for: entryURL) else {
            logger.info("Offscreen verify skipped: canvas entry asset unavailable")
            return .unavailable
        }
        let staticSnapshot = makeStaticOffscreenSnapshot(from: snapshot)
        latestSnapshot = staticSnapshot
        let activeWebView = ensureWebView()
        let loadStartMs = clock.nowTimestampMs()
        let loaded = await ensureLoaded(webView: activeWebView, url: entryURL, startMs: startMs)
        let loadMs = elapsedMs(since: loadStartMs)
        guard loaded else {
            return makeDegradedResult(stage: "load", startMs: startMs)
        }
        return await executeCapturePipeline(
            snapshot: staticSnapshot,
            webView: activeWebView,
            startMs: startMs,
            loadMs: loadMs
        )
    }

    /// 停止离屏页面加载、中止全部挂起超时任务、释放离屏窗口并注销消息通道。
    public func teardown() {
        cancelAllPendingOperations()
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        userContentController?.removeScriptMessageHandler(forName: CoreConstants.bridgeChannelName)
        offscreenWindow?.contentView = nil
        offscreenWindow?.close()
        offscreenWindow = nil
        webView = nil
        userContentController = nil
        isPageLoaded = false
    }

    /// 响应离屏画布主文档导航加载完成事件并唤醒等待中的校验流程。
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        isPageLoaded = true
        completeLoadWait(succeeded: true)
    }

    /// 响应离屏画布主文档导航失败事件并结束加载等待。
    public func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation?,
        withError error: any Error
    ) {
        logger.warning("Offscreen visual canvas load failed: \(error.localizedDescription, privacy: .public)")
        completeLoadWait(succeeded: false)
    }

    /// 响应离屏画布初始导航阶段失败事件并结束加载等待。
    public func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation?,
        withError error: any Error
    ) {
        logger.warning("Offscreen visual provisional load failed: \(error.localizedDescription, privacy: .public)")
        completeLoadWait(succeeded: false)
    }

    /// 在 WebKit 渲染子进程异常终止时重置页面就绪标记并释放挂起等待协程。
    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        logger.warning("Offscreen visual WebContent process terminated; resetting page state")
        isPageLoaded = false
        cancelAllPendingOperations()
    }

    /// 响应离屏画布发来的只读 Bridge 请求，为 canvas.ready 返回当前候选快照。
    func handleBridgeScriptMessage(_ rawJSON: String) {
        guard let data = rawJSON.data(using: .utf8),
              let request = try? decoder.decode(BridgeRequest.self, from: data),
              let activeWebView = webView else {
            return
        }
        if request.method == BridgeMethod.canvasReady.rawValue, let snapshot = latestSnapshot {
            if let response = try? BridgeResponse.success(id: request.id, payload: snapshot) {
                dispatchEncodable(response, to: activeWebView)
            }
            return
        }
        if request.method == BridgeMethod.canvasUpdateHitRegions.rawValue {
            if let response = try? BridgeResponse.success(id: request.id, payload: EmptyObject()) {
                dispatchEncodable(response, to: activeWebView)
            }
        }
    }

    /// 在主线程以有限毫秒硬超时运行异步回调型原生操作，超时或销毁时立刻返回回退值。
    func runWithTimeout<T: Sendable>(
        timeoutMs: UInt64,
        fallback: T,
        operation: (@escaping @MainActor (T) -> Void) -> Void
    ) async -> T {
        let token = UUID()
        return await withCheckedContinuation { continuation in
            let box = OnceContinuationBox(continuation: continuation)
            let finish: @MainActor (T) -> Void = { [weak self] value in
                self?.pendingCancelHandlers.removeValue(forKey: token)
                box.resolve(with: value)
            }
            pendingCancelHandlers[token] = {
                finish(fallback)
            }
            box.armTimeout(milliseconds: timeoutMs) {
                finish(fallback)
            }
            operation(finish)
        }
    }

    /// 按总时长硬预算与单步超时上限计算当前步骤允许等待的最大毫秒数。
    func remainingStepTimeoutMs(maxStepMs: UInt64, startMs: Int64) -> UInt64? {
        let elapsed = UInt64(elapsedMs(since: startMs))
        guard elapsed < AppConstants.offscreenTotalBudgetMs else {
            return nil
        }
        return min(maxStepMs, AppConstants.offscreenTotalBudgetMs - elapsed)
    }

    /// 记录降级阶段日志并返回无图降级捕获结果以保证调用链永不挂起。
    func makeDegradedResult(stage: String, startMs: Int64) -> VisualCaptureResult {
        let totalMs = elapsedMs(since: startMs)
        logger.warning(
            "Offscreen verify degraded at stage=\(stage, privacy: .public) totalMs=\(totalMs, privacy: .public)"
        )
        return VisualCaptureResult(pngData: nil, domIssues: [], captureLatencyMs: totalMs)
    }

    /// 计算相对起始时刻的非负毫秒耗时。
    func elapsedMs(since startMs: Int64) -> Int {
        Int(max(0, clock.nowTimestampMs() - startMs))
    }

    /// 构造仅开启减弱动效的离屏静态快照副本以跳过入场淡入动画并保留全部玻璃主题参数。
    private func makeStaticOffscreenSnapshot(from snapshot: StateSnapshot) -> StateSnapshot {
        var copy = snapshot
        let theme = snapshot.theme
        copy.theme = ThemeState(
            appearance: theme.appearance,
            accentColor: theme.accentColor,
            wallpaperTone: theme.wallpaperTone,
            wallpaperLuminance: theme.wallpaperLuminance,
            reducedTransparency: theme.reducedTransparency,
            reducedMotion: true
        )
        return copy
    }

    /// 懒初始化屏幕外可合成离屏宿主窗口与固定逻辑视口尺寸的 WKWebView。
    private func ensureWebView() -> WKWebView {
        if let existing = webView {
            return existing
        }
        let contentFrame = CGRect(
            x: 0,
            y: 0,
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        )
        let controller = WKUserContentController()
        let forceMockScript = WKUserScript(
            source: AppConstants.offscreenForceMockSurfaceScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        controller.addUserScript(forceMockScript)
        controller.add(OffscreenBridgeMessageProxy(owner: self), name: CoreConstants.bridgeChannelName)
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.setURLSchemeHandler(schemeHandler, forURLScheme: CoreConstants.customSchemeName)
        let created = WKWebView(frame: contentFrame, configuration: config)
        created.navigationDelegate = self
        created.setValue(false, forKey: AppConstants.webViewDrawsBackgroundKey)
        created.underPageBackgroundColor = .clear
        let window = makeOffscreenHostWindow(contentView: created)
        userContentController = controller
        offscreenWindow = window
        webView = created
        return created
    }

    /// 构造位于屏幕外安全坐标、永不抢焦点且具备真实 GPU 合成表面的离屏宿主窗口。
    private func makeOffscreenHostWindow(contentView: WKWebView) -> NSWindow {
        let origin = CGPoint(
            x: AppConstants.offscreenWindowOriginX,
            y: AppConstants.offscreenWindowOriginY
        )
        let size = CGSize(
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        )
        let window = NSWindow(
            contentRect: CGRect(origin: origin, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.alphaValue = AppConstants.offscreenWindowAlpha
        window.ignoresMouseEvents = true
        window.isExcludedFromWindowsMenu = true
        window.collectionBehavior = [.transient, .ignoresCycle, .stationary]
        window.contentView = contentView
        window.setFrameOrigin(origin)
        window.orderBack(nil)
        return window
    }

    /// 首次验证时加载真实画布入口页面并附带有界硬超时守卫。
    private func ensureLoaded(webView: WKWebView, url: URL, startMs: Int64) async -> Bool {
        if isPageLoaded {
            return true
        }
        guard let timeoutMs = remainingStepTimeoutMs(
            maxStepMs: AppConstants.offscreenLoadTimeoutMs,
            startMs: startMs
        ) else {
            return false
        }
        return await runWithTimeout(timeoutMs: timeoutMs, fallback: false) { [weak self] finish in
            self?.completeLoadWait(succeeded: false)
            self?.loadFinishHandler = finish
            webView.load(URLRequest(url: url))
        }
    }

    /// 一次性兑现挂起的页面导航加载等待回调。
    private func completeLoadWait(succeeded: Bool) {
        guard let handler = loadFinishHandler else {
            return
        }
        loadFinishHandler = nil
        handler(succeeded)
    }

    /// 统一中止全部尚在等待超时或原生回调的挂起协程。
    private func cancelAllPendingOperations() {
        completeLoadWait(succeeded: false)
        let handlers = Array(pendingCancelHandlers.values)
        pendingCancelHandlers.removeAll()
        for cancel in handlers {
            cancel()
        }
    }

    /// 将可编码 Bridge 封包异步投递至离屏画布全局接收器。
    private func dispatchEncodable<T: Encodable>(_ payload: T, to webView: WKWebView) {
        guard let data = try? encoder.encode(payload),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        let script = BridgeRouter.makeDispatchScript(forJSON: json)
        webView.evaluateJavaScript(script) { _, _ in }
    }

    /// 构造内嵌自定义 Scheme 的画布入口地址。
    private func resolveCanvasEntryURL() -> URL? {
        var components = URLComponents()
        components.scheme = CoreConstants.customSchemeName
        components.host = CoreConstants.customSchemeHost
        components.path = CoreConstants.canvasEntryPath
        return components.url
    }
}

/// 保证挂起的离屏异步回调至多兑现一次并可由超时定时器安全中止的防重入句柄。
@MainActor
final class OnceContinuationBox<T: Sendable> {
    private var continuation: CheckedContinuation<T, Never>?
    private var timeoutTask: Task<Void, Never>?

    /// 使用待兑现协程续体初始化一次性防重入句柄。
    init(continuation: CheckedContinuation<T, Never>) {
        self.continuation = continuation
    }

    /// 启动毫秒级超时倒计时并在到期未取消时触发统一中止回调。
    func armTimeout(milliseconds: UInt64, onTimeout: @escaping @MainActor () -> Void) {
        timeoutTask = Task { @MainActor in
            let nanos = milliseconds * AppConstants.nanosecondsPerMillisecond
            do {
                try await Task.sleep(nanoseconds: nanos)
                onTimeout()
            } catch {}
        }
    }

    /// 一次性以结果值唤醒等待协程并立即取消残留超时任务。
    func resolve(with value: T) {
        guard let active = continuation else {
            return
        }
        continuation = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        active.resume(returning: value)
    }
}

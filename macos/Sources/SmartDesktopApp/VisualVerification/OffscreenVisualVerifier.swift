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
    let backdropCapturer: (any DesktopBackdropCapturing)?
    let wallpaperImageDataProvider: (@MainActor () -> Data?)?
    let logger = AppLogger.logger(for: .bridge)
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()

    public var liveDesktopContextProvider: (@MainActor () -> LiveDesktopCaptureContext?)?
    public var liveDOMScriptEvaluator: (@MainActor (String) async -> String?)?

    var offscreenWindow: NSWindow?
    var webView: WKWebView?
    var userContentController: WKUserContentController?
    var isPageLoaded = false
    var loadFinishHandler: (@MainActor (Bool) -> Void)?
    var pendingCancelHandlers: [UUID: @MainActor () -> Void] = [:]
    var isVerifying = false
    var verifyWaiters: [(id: UUID, resume: @MainActor (Bool) -> Void)] = []
    var latestSnapshot: StateSnapshot?

    /// 使用自定义资源协议处理器、时钟、可选真实桌面背景捕获器与兼容壁纸数据提供器初始化视觉验证器。
    public init(
        schemeHandler: SmartDesktopSchemeHandler = SmartDesktopSchemeHandler(),
        clock: any ClockProtocol = SystemClock(),
        backdropCapturer: (any DesktopBackdropCapturing)? = nil,
        wallpaperImageDataProvider: (@MainActor () -> Data?)? = nil
    ) {
        self.schemeHandler = schemeHandler
        self.clock = clock
        self.wallpaperImageDataProvider = wallpaperImageDataProvider
        if let backdropCapturer {
            self.backdropCapturer = backdropCapturer
        } else if wallpaperImageDataProvider == nil, !NativeHapticFeedback.isHeadlessOrTestingEnvironment() {
            self.backdropCapturer = SystemDesktopBackdropCapturer(clock: clock)
        } else {
            self.backdropCapturer = nil
        }
        super.init()
    }

    /// 清除底层纯净桌面背景缓存以在壁纸或系统外观变化后立刻重新采样。
    public func invalidateBackdropCache() {
        backdropCapturer?.invalidateCache()
    }

    /// 在严格总时长预算内完成整桌视觉渲染、DOM 缺陷扫描与真实 PNG 截图捕获。
    public func verify(snapshot: StateSnapshot) async -> VisualCaptureResult {
        await verify(snapshot: snapshot, targetWidgetId: nil)
    }

    /// 在严格总时长预算内串行执行实景直截或真实桌面背景离屏合成与 DOM 体检，任务取消时立即中止。
    public func verify(snapshot: StateSnapshot, targetWidgetId: String?) async -> VisualCaptureResult {
        let startMs = clock.nowTimestampMs()
        guard await acquireVerifySlot() else {
            return makeDegradedResult(stage: "cancelled", startMs: startMs)
        }
        defer { releaseVerifySlot() }
        guard !Task.isCancelled else {
            return makeDegradedResult(stage: "cancelled", startMs: startMs)
        }
        return await runSerializedVerify(snapshot: snapshot, targetWidgetId: targetWidgetId, startMs: startMs)
    }

    /// 在独占离屏验证槽位内顺序执行实景直截、背景采样、页面加载与离屏渲染捕获管线。
    private func runSerializedVerify(
        snapshot: StateSnapshot,
        targetWidgetId: String?,
        startMs: Int64
    ) async -> VisualCaptureResult {
        if let liveResult = await tryCaptureLiveDesktop(
            snapshot: snapshot,
            targetWidgetId: targetWidgetId,
            startMs: startMs
        ) {
            return liveResult
        }
        guard !Task.isCancelled else {
            return makeDegradedResult(stage: "cancelled", startMs: startMs)
        }
        guard let entryURL = resolveCanvasEntryURL(),
              case .success = schemeHandler.resolveAssetURL(for: entryURL) else {
            logger.info("Offscreen verify skipped: canvas entry asset unavailable")
            return .unavailable
        }
        let staticSnapshot = makeStaticOffscreenSnapshot(from: snapshot)
        latestSnapshot = staticSnapshot
        let backdrop = await fetchCleanBackdropIfAvailable(theme: staticSnapshot.theme, startMs: startMs)
        guard !Task.isCancelled else {
            return makeDegradedResult(stage: "cancelled", startMs: startMs)
        }
        let canvasSize = backdrop?.geometry.canvasRectInDesktop.size ?? defaultCanvasSize()
        let activeWebView = ensureWebView(size: canvasSize)
        resizeOffscreenSurfaceIfNeeded(webView: activeWebView, to: canvasSize)
        let loadStartMs = clock.nowTimestampMs()
        let loaded = await ensureLoaded(webView: activeWebView, url: entryURL, startMs: startMs)
        let loadMs = elapsedMs(since: loadStartMs)
        guard loaded else {
            return makeDegradedResult(stage: Task.isCancelled ? "cancelled" : "load", startMs: startMs)
        }
        return await executeCapturePipeline(
            snapshot: staticSnapshot,
            targetWidgetId: targetWidgetId,
            backdrop: backdrop,
            canvasSize: canvasSize,
            webView: activeWebView,
            startMs: startMs,
            loadMs: loadMs
        )
    }

    /// 停止离屏页面加载、释放排队等待者、中止全部挂起超时任务、清空背景缓存并释放离屏窗口与通道。
    public func teardown() {
        cancelAllVerifyWaiters()
        cancelAllPendingOperations()
        invalidateBackdropCache()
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

    /// 校验离屏画布脚本消息是否来自受信任的 smartdesktop://app 主框架源。
    public nonisolated static func isAllowedBridgeOrigin(
        isMainFrame: Bool,
        protocol originProtocol: String,
        host: String
    ) -> Bool {
        guard isMainFrame else {
            return false
        }
        return originProtocol.lowercased() == CoreConstants.customSchemeName
            && host.lowercased() == CoreConstants.customSchemeHost
    }

    /// 校验离屏验证 WKWebView 主框架与子框架导航目标是否命中安全白名单。
    public nonisolated static func isAllowedNavigation(url: URL?, isMainFrame: Bool?) -> Bool {
        WKWebViewHost.isAllowedNavigation(url: url, isMainFrame: isMainFrame)
    }

    /// 在离屏验证画布导航发生前执行白名单策略，拦截一切非受信任跳转及弹窗请求。
    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        let isMainFrame = navigationAction.targetFrame?.isMainFrame
        let allowed = Self.isAllowedNavigation(
            url: navigationAction.request.url,
            isMainFrame: isMainFrame
        )
        if !allowed {
            let scheme = navigationAction.request.url?.scheme ?? ""
            logger.warning(
                "Blocked disallowed offscreen WebView navigation (mainFrame=\(String(describing: isMainFrame), privacy: .public), scheme=\(scheme, privacy: .public))"
            )
        }
        decisionHandler(allowed ? .allow : .cancel)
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
        if request.method == BridgeMethod.canvasUpdateHitRegions.rawValue,
           let response = try? BridgeResponse.success(id: request.id, payload: EmptyObject()) {
            dispatchEncodable(response, to: activeWebView)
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

    /// 构造强制桌面态、清空规划状态并开启减弱动效的离屏静态快照副本以消除遮罩与状态胶囊。
    public func makeStaticOffscreenSnapshot(from snapshot: StateSnapshot) -> StateSnapshot {
        var copy = snapshot
        copy.windowMode = .desktop
        copy.plannerStatus = .idle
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

    /// 在超时守卫内通过背景捕获器获取纯净真实桌面背景，不可用时返回空值退回渐变壁纸。
    private func fetchCleanBackdropIfAvailable(
        theme: ThemeState,
        startMs: Int64
    ) async -> DesktopBackdropSnapshot? {
        guard let capturer = backdropCapturer,
              let timeoutMs = remainingStepTimeoutMs(
                  maxStepMs: AppConstants.desktopBackdropTimeoutMs,
                  startMs: startMs
              ) else {
            return nil
        }
        let liveContext = liveDesktopContextProvider?()
        return await runAsyncWithTimeout(timeoutMs: timeoutMs, fallback: nil) {
            await capturer.captureCleanDesktopBackdrop(theme: theme, context: liveContext)
        }
    }

    /// 返回缺少真实屏幕几何时的默认离屏逻辑画布尺寸。
    private func defaultCanvasSize() -> CGSize {
        CGSize(
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        )
    }

    /// 仅在目标画布逻辑尺寸发生变化时调整离屏宿主窗口与 WKWebView 尺寸。
    private func resizeOffscreenSurfaceIfNeeded(webView: WKWebView, to targetSize: CGSize) {
        let currentSize = webView.frame.size
        guard currentSize.width != targetSize.width || currentSize.height != targetSize.height else {
            return
        }
        let origin = CGPoint(
            x: AppConstants.offscreenWindowOriginX,
            y: AppConstants.offscreenWindowOriginY
        )
        offscreenWindow?.setContentSize(targetSize)
        offscreenWindow?.setFrameOrigin(origin)
        webView.frame = CGRect(origin: .zero, size: targetSize)
    }

    /// 懒初始化屏幕外可合成离屏宿主窗口与按目标画布尺寸配置的 WKWebView。
    private func ensureWebView(size: CGSize) -> WKWebView {
        if let existing = webView {
            return existing
        }
        let contentFrame = CGRect(origin: .zero, size: size)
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
        let window = makeOffscreenHostWindow(contentView: created, size: size)
        userContentController = controller
        offscreenWindow = window
        webView = created
        return created
    }

    /// 构造位于屏幕外安全坐标、永不抢焦点且具备真实 GPU 合成表面的离屏宿主窗口。
    private func makeOffscreenHostWindow(contentView: WKWebView, size: CGSize) -> NSWindow {
        let origin = CGPoint(
            x: AppConstants.offscreenWindowOriginX,
            y: AppConstants.offscreenWindowOriginY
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
    private func dispatchEncodable(_ payload: some Encodable, to webView: WKWebView) {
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

// 实现基于隐藏离屏 WKWebView 的真实画布生命周期管理、导航超时控制与验证入口。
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
    var loadContinuation: CheckedContinuation<Bool, Never>?
    var snapshotContinuation: CheckedContinuation<Data?, Never>?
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

    /// 离屏渲染候选快照、执行两帧等待与 DOM 缺陷扫描并返回真实 PNG 截图数据。
    public func verify(snapshot: StateSnapshot) async -> VisualCaptureResult {
        let startMs = clock.nowTimestampMs()
        guard let entryURL = resolveCanvasEntryURL(),
              case .success = schemeHandler.resolveAssetURL(for: entryURL) else {
            return .unavailable
        }
        latestSnapshot = snapshot
        let activeWebView = ensureWebView()
        let loaded = await ensureLoaded(webView: activeWebView, url: entryURL)
        guard loaded else {
            return VisualCaptureResult(
                pngData: nil,
                domIssues: [],
                captureLatencyMs: elapsedMs(since: startMs)
            )
        }
        await injectCandidateSnapshot(snapshot, into: activeWebView, timestampMs: startMs)
        await applyOffscreenWallpaper(theme: snapshot.theme, to: activeWebView)
        await waitForRenderSettle(on: activeWebView)
        let domIssues = await inspectDOMIssues(on: activeWebView)
        let pngData = await capturePNG(on: activeWebView)
        return VisualCaptureResult(
            pngData: pngData,
            domIssues: domIssues,
            captureLatencyMs: elapsedMs(since: startMs)
        )
    }

    /// 停止离屏页面加载、释放隐藏窗口并注销脚本消息通道。
    public func teardown() {
        resolveLoadWait(succeeded: false)
        resolveSnapshotWait(with: nil)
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
        resolveLoadWait(succeeded: true)
    }

    /// 响应离屏画布主文档导航失败事件并结束加载等待。
    public func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation?,
        withError error: any Error
    ) {
        logger.warning("Offscreen visual canvas load failed: \(error.localizedDescription, privacy: .public)")
        resolveLoadWait(succeeded: false)
    }

    /// 响应离屏画布初始导航阶段失败事件并结束加载等待。
    public func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation?,
        withError error: any Error
    ) {
        logger.warning("Offscreen visual provisional load failed: \(error.localizedDescription, privacy: .public)")
        resolveLoadWait(succeeded: false)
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

    /// 一次性兑现挂起的离屏截图等待协程。
    func resolveSnapshotWait(with data: Data?) {
        guard let continuation = snapshotContinuation else {
            return
        }
        snapshotContinuation = nil
        continuation.resume(returning: data)
    }

    /// 懒初始化隐藏无边框离屏宿主窗口与固定逻辑视口尺寸的 WKWebView。
    private func ensureWebView() -> WKWebView {
        if let existing = webView {
            return existing
        }
        let frame = CGRect(
            x: 0,
            y: 0,
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        )
        let controller = WKUserContentController()
        controller.add(OffscreenBridgeMessageProxy(owner: self), name: CoreConstants.bridgeChannelName)
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.setURLSchemeHandler(schemeHandler, forURLScheme: CoreConstants.customSchemeName)
        let created = WKWebView(frame: frame, configuration: config)
        created.navigationDelegate = self
        created.setValue(false, forKey: AppConstants.webViewDrawsBackgroundKey)
        created.underPageBackgroundColor = .clear
        let window = makeHiddenHostWindow(frame: frame, contentView: created)
        userContentController = controller
        offscreenWindow = window
        webView = created
        return created
    }

    /// 构造绝不显屏且脱离窗口循环的隐藏无边框宿主窗口以提供离屏渲染上下文。
    private func makeHiddenHostWindow(frame: CGRect, contentView: WKWebView) -> NSWindow {
        let window = NSWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.transient, .ignoresCycle]
        window.contentView = contentView
        window.orderOut(nil)
        return window
    }

    /// 首次验证时加载真实画布入口页面并附带短超时守卫，避免卡死主线程。
    private func ensureLoaded(webView: WKWebView, url: URL) async -> Bool {
        if isPageLoaded {
            return true
        }
        return await withCheckedContinuation { continuation in
            resolveLoadWait(succeeded: false)
            loadContinuation = continuation
            webView.load(URLRequest(url: url))
            Task { @MainActor [weak self] in
                let nanos = AppConstants.offscreenLoadTimeoutMs * AppConstants.nanosecondsPerMillisecond
                try? await Task.sleep(nanoseconds: nanos)
                self?.resolveLoadWait(succeeded: false)
            }
        }
    }

    /// 一次性兑现挂起的页面加载等待协程。
    private func resolveLoadWait(succeeded: Bool) {
        guard let continuation = loadContinuation else {
            return
        }
        loadContinuation = nil
        continuation.resume(returning: succeeded)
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

    /// 计算相对起始时刻的非负毫秒耗时。
    private func elapsedMs(since startMs: Int64) -> Int {
        Int(max(0, clock.nowTimestampMs() - startMs))
    }
}

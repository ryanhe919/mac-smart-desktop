// 配置透明背景 WKWebView 宿主、自定义 Scheme、消息通道与开发地址加载。
import AppKit
import OSLog
import SmartDesktopCore
import WebKit

/// 托管透明 WKWebView 实例并桥接自定义资源协议、双向脚本通信、早到命令缓冲与进程崩溃自愈。
@MainActor
public final class WKWebViewHost: NSObject, WKNavigationDelegate, BridgeMessageSink {
    public let webView: WKWebView
    public let schemeHandler: SmartDesktopSchemeHandler
    public private(set) var isBridgeReady: Bool = false
    public var onWebContentTerminated: (() -> Void)?

    /// 返回当前在画布就绪前暂存的早到 canvas.command 事件数量。
    public var pendingCommandCount: Int {
        pendingCommandEnvelopes.count
    }

    private let logger = AppLogger.logger(for: .bridge)
    private let userContentController: WKUserContentController
    private var lastLoadedEnvironment: [String: String] = ProcessInfo.processInfo.environment
    private var pendingCommandEnvelopes: [String] = []

    /// 使用 Bridge 路由器与资源协议处理器初始化透明 WKWebView 宿主。
    public init(
        router: BridgeRouter,
        schemeHandler: SmartDesktopSchemeHandler = SmartDesktopSchemeHandler()
    ) {
        self.schemeHandler = schemeHandler
        let contentController = WKUserContentController()
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = contentController
        configuration.setURLSchemeHandler(schemeHandler, forURLScheme: CoreConstants.customSchemeName)
        userContentController = contentController
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        let proxy = WeakScriptMessageHandlerProxy(target: router)
        contentController.add(proxy, name: CoreConstants.bridgeChannelName)
        configureTransparentWebView()
    }

    /// 按环境变量优先或自定义 Scheme 回退策略加载画布入口页面并重置桥接就绪态。
    public func loadCanvas(environment: [String: String] = ProcessInfo.processInfo.environment) {
        lastLoadedEnvironment = environment
        isBridgeReady = false
        guard let url = resolveEntryURL(environment: environment) else {
            logger.error("Failed to resolve canvas entry URL")
            return
        }
        logger.info("Loading canvas URL: \(url.absoluteString, privacy: .public)")
        webView.load(URLRequest(url: url))
    }

    /// 重置桥接就绪态并按最近一次入口配置重新加载画布以实现崩溃自愈。
    public func reloadCanvas() {
        loadCanvas(environment: lastLoadedEnvironment)
    }

    /// 标记画布已完成 canvas.ready 握手并按序派发冷启动期间排队的早到 canvas.command 事件。
    public func markBridgeReady() {
        isBridgeReady = true
        guard !pendingCommandEnvelopes.isEmpty else {
            return
        }
        let queued = pendingCommandEnvelopes
        pendingCommandEnvelopes.removeAll()
        for envelopeJSON in queued {
            evaluateBridgeScript(envelopeJSON)
        }
    }

    /// 解析当前运行环境应加载的开发服务器地址或内嵌自定义 Scheme 地址。
    public func resolveEntryURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL? {
        if let rawDevURL = environment[CoreConstants.devURLEnvironmentKey],
           !rawDevURL.isEmpty,
           let devURL = URL(string: rawDevURL),
           let scheme = devURL.scheme?.lowercased(),
           AppConstants.allowedDevSchemes.contains(scheme) {
            return devURL
        }
        var components = URLComponents()
        components.scheme = CoreConstants.customSchemeName
        components.host = CoreConstants.customSchemeHost
        components.path = CoreConstants.canvasEntryPath
        return components.url
    }

    /// 通过安全转义脚本向画布投递 JSON 封包，就绪前的 canvas.command 自动排队等待握手完成。
    public func sendBridgeJSON(_ json: String) {
        if !isBridgeReady, Self.isCanvasCommandEventJSON(json) {
            enqueuePendingCommand(json)
            return
        }
        evaluateBridgeScript(json)
    }

    /// 停止画布加载、清空早到命令缓冲并注销脚本消息处理器以释放资源。
    public func teardown() {
        isBridgeReady = false
        pendingCommandEnvelopes.removeAll()
        webView.stopLoading()
        webView.navigationDelegate = nil
        userContentController.removeScriptMessageHandler(forName: CoreConstants.bridgeChannelName)
    }

    /// 捕获 WebContent 子进程异常终止并自动重置就绪态与重载画布以防永久空白桌面。
    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        isBridgeReady = false
        AppLogger.error(category: .bridge, "WKWebView web content process terminated; reloading canvas")
        onWebContentTerminated?()
        reloadCanvas()
    }

    /// 记录画布主文档导航加载完成事件。
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        logger.info("Canvas navigation finished")
    }

    /// 记录画布主文档导航失败错误以便排查加载异常。
    public func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation?,
        withError error: any Error
    ) {
        logger.error("Canvas navigation failed: \(error.localizedDescription, privacy: .public)")
    }

    /// 记录画布初始导航阶段失败错误。
    public func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation?,
        withError error: any Error
    ) {
        logger.error("Canvas provisional navigation failed: \(error.localizedDescription, privacy: .public)")
    }

    /// 将 WKWebView 背景配置为全透明以直接折射底层真实桌面壁纸。
    private func configureTransparentWebView() {
        webView.navigationDelegate = self
        webView.setValue(false, forKey: AppConstants.webViewDrawsBackgroundKey)
        webView.underPageBackgroundColor = .clear
        webView.wantsLayer = true
        webView.layer?.backgroundColor = NSColor.clear.cgColor
    }

    /// 将单条桥接 JSON 封装为带可选链保护的脚本并在主文档执行。
    private func evaluateBridgeScript(_ json: String) {
        let script = BridgeRouter.makeDispatchScript(forJSON: json)
        webView.evaluateJavaScript(script) { [weak self] _, error in
            guard let error else {
                return
            }
            Task { @MainActor [weak self] in
                self?.logger.debug("Bridge JS dispatch note: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// 将就绪前到达的 canvas.command 事件加入有界 FIFO 队列等待握手后按序回放。
    private func enqueuePendingCommand(_ json: String) {
        if pendingCommandEnvelopes.count >= AppConstants.maxBufferedCanvasCommands {
            pendingCommandEnvelopes.removeFirst()
        }
        pendingCommandEnvelopes.append(json)
    }

    /// 判断待发送的桥接 JSON 封包是否为需要冷启动缓冲的 canvas.command 事件。
    private static func isCanvasCommandEventJSON(_ json: String) -> Bool {
        guard let data = json.data(using: .utf8),
              let header = try? JSONDecoder().decode(BridgeEventTopicHeader.self, from: data)
        else {
            return false
        }
        return header.kind == CoreConstants.bridgeEnvelopeEventKind
            && header.topic == BridgeEventTopic.canvasCommand.rawValue
    }
}

/// 仅用于识别出站事件封包类型与主题名的轻量解码头结构。
private struct BridgeEventTopicHeader: Decodable {
    let kind: String
    let topic: String
}

/// 以弱引用代理转发脚本消息，避免 WKUserContentController 强引用循环。
@MainActor
private final class WeakScriptMessageHandlerProxy: NSObject, WKScriptMessageHandler {
    private weak var target: (any WKScriptMessageHandler)?

    /// 使用目标脚本消息处理器初始化弱引用转发代理。
    init(target: any WKScriptMessageHandler) {
        self.target = target
        super.init()
    }

    /// 将收到的脚本消息安全转发给存活的目标路由器。
    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

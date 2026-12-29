// 配置透明背景 WKWebView 宿主、自定义 Scheme、消息通道与开发地址加载。
import AppKit
import OSLog
import SmartDesktopCore
import WebKit

/// 托管透明 WKWebView 实例并桥接自定义资源协议与双向脚本通信。
@MainActor
public final class WKWebViewHost: NSObject, WKNavigationDelegate, BridgeMessageSink {
    public let webView: WKWebView
    public let schemeHandler: SmartDesktopSchemeHandler

    private let logger = AppLogger.logger(for: .bridge)
    private let userContentController: WKUserContentController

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

    /// 按环境变量优先或自定义 Scheme 回退策略加载画布入口页面。
    public func loadCanvas(environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard let url = resolveEntryURL(environment: environment) else {
            logger.error("Failed to resolve canvas entry URL")
            return
        }
        logger.info("Loading canvas URL: \(url.absoluteString, privacy: .public)")
        webView.load(URLRequest(url: url))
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

    /// 通过安全转义脚本向画布全局桥接接收函数投递 JSON 封包。
    public func sendBridgeJSON(_ json: String) {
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

    /// 停止画布加载并注销脚本消息处理器以释放资源。
    public func teardown() {
        webView.stopLoading()
        webView.navigationDelegate = nil
        userContentController.removeScriptMessageHandler(forName: CoreConstants.bridgeChannelName)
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

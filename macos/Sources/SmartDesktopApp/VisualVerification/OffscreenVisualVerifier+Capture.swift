// 扩展 OffscreenVisualVerifier 实现候选快照注入、模拟壁纸背景、DOM 体检与真图捕获。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore
import WebKit

/// 为 OffscreenVisualVerifier 扩展快照投递、离屏渲染等待、DOM 体检与 PNG 编码能力。
extension OffscreenVisualVerifier {
    /// 通过既有 state.snapshot Bridge 事件将候选快照注入离屏画布。
    func injectCandidateSnapshot(
        _ snapshot: StateSnapshot,
        into webView: WKWebView,
        timestampMs: Int64
    ) async {
        guard let event = try? BridgeEvent.make(topic: .stateSnapshot, payload: snapshot, ts: timestampMs),
              let data = try? encoder.encode(event),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        let script = BridgeRouter.makeDispatchScript(forJSON: json)
        _ = try? await webView.evaluateJavaScript(script)
    }

    /// 按当前主题与壁纸明暗向离屏画布设置模拟渐变壁纸并开启清玻璃表面渲染。
    func applyOffscreenWallpaper(theme: ThemeState, to webView: WKWebView) async {
        let gradient = wallpaperGradient(for: theme)
        let script = """
            (function(){
              document.documentElement.dataset.renderSurface='mock';
              document.documentElement.style.background='\(gradient)';
              document.body.style.background='\(gradient)';
            })()
            """
        _ = try? await webView.evaluateJavaScript(script)
    }

    /// 等待两帧浏览器重排与短暂沙箱挂载窗口确保渲染稳定。
    func waitForRenderSettle(on webView: WKWebView) async {
        _ = try? await webView.callAsyncJavaScript(
            "return await \(AppConstants.offscreenWaitTwoFramesScript);",
            arguments: [:],
            in: nil,
            contentWorld: .page
        )
        let settleNanos = AppConstants.offscreenSettleDelayMs * AppConstants.nanosecondsPerMillisecond
        try? await Task.sleep(nanoseconds: settleNanos)
    }

    /// 在离屏画布执行 DOM 视觉体检脚本并在单一边界解码为强类型缺陷数组。
    func inspectDOMIssues(on webView: WKWebView) async -> [DOMVisualIssue] {
        do {
            let raw = try await webView.evaluateJavaScript(AppConstants.offscreenDOMInspectScript)
            guard let json = raw as? String,
                  let data = json.data(using: .utf8) else {
                return []
            }
            return (try? decoder.decode([DOMVisualIssue].self, from: data)) ?? []
        } catch {
            logger.debug("Offscreen DOM inspection note: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// 调用 WKWebView 离屏快照接口捕获真实画面并附带短超时保护返回 PNG 字节数据。
    func capturePNG(on webView: WKWebView) async -> Data? {
        let config = WKSnapshotConfiguration()
        config.rect = CGRect(
            x: 0,
            y: 0,
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        )
        return await withCheckedContinuation { continuation in
            resolveSnapshotWait(with: nil)
            snapshotContinuation = continuation
            webView.takeSnapshot(with: config) { [weak self] image, error in
                Task { @MainActor [weak self] in
                    self?.finishSnapshotCapture(image: image, error: error)
                }
            }
            Task { @MainActor [weak self] in
                let nanos = AppConstants.offscreenSnapshotTimeoutMs * AppConstants.nanosecondsPerMillisecond
                try? await Task.sleep(nanoseconds: nanos)
                self?.resolveSnapshotWait(with: nil)
            }
        }
    }

    /// 处理离屏截图异步回调并将图像编码为 PNG 字节后唤醒等待协程。
    private func finishSnapshotCapture(image: NSImage?, error: (any Error)?) {
        if let error {
            let reason = error.localizedDescription
            logger.warning("Offscreen WKWebView snapshot failed: \(reason, privacy: .public)")
            resolveSnapshotWait(with: nil)
            return
        }
        resolveSnapshotWait(with: image.flatMap { encodePNGData(from: $0) })
    }

    /// 将 AppKit NSImage 无损编码为标准 PNG 字节数据。
    private func encodePNGData(from image: NSImage) -> Data? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        return bitmap.representation(using: .png, properties: [:])
    }

    /// 根据当前主题外观与壁纸色调选取对应离屏模拟渐变壁纸。
    private func wallpaperGradient(for theme: ThemeState) -> String {
        if theme.wallpaperTone == .vibrant {
            return AppConstants.offscreenWallpaperVibrantGradient
        }
        return theme.appearance == .light
            ? AppConstants.offscreenWallpaperLightGradient
            : AppConstants.offscreenWallpaperDarkGradient
    }
}

/// 以弱引用代理转发离屏脚本消息，避免 WKUserContentController 循环强引用。
@MainActor
final class OffscreenBridgeMessageProxy: NSObject, WKScriptMessageHandler {
    private weak var owner: OffscreenVisualVerifier?

    /// 使用所属离屏验证器实例初始化弱引用脚本消息代理。
    init(owner: OffscreenVisualVerifier) {
        self.owner = owner
        super.init()
    }

    /// 将离屏画布发来的文本消息安全转发至验证器处理。
    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let raw = message.body as? String else {
            return
        }
        owner?.handleBridgeScriptMessage(raw)
    }
}

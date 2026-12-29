// 扩展 OffscreenVisualVerifier 实现单组件边界查询、留白裁剪夹紧、DOM 缺陷过滤与超时防重入句柄。
import CoreGraphics
import Foundation
import OSLog
import SmartDesktopCore
import WebKit

/// 为 OffscreenVisualVerifier 扩展单组件特写裁剪计算与目标 DOM 缺陷过滤辅助能力。
extension OffscreenVisualVerifier {
    /// 查询目标小组件在离屏画布坐标系中的原始边界矩形，未命中或失败时返回空值。
    func queryWidgetRectInCanvas(
        widgetId: String,
        on webView: WKWebView,
        startMs: Int64
    ) async -> CGRect? {
        guard let json = await queryWidgetBoundingRectJSON(widgetId: widgetId, on: webView, startMs: startMs),
              let data = json.data(using: .utf8),
              let box = try? decoder.decode(DOMBoundingBox.self, from: data) else {
            return nil
        }
        return CGRect(x: box.x, y: box.y, width: box.width, height: box.height)
    }

    /// 查询目标小组件离屏渲染边界矩形、叠加四周留白并夹紧至指定离屏视口范围内。
    func resolveWidgetCropRect(
        widgetId: String,
        viewportSize: CGSize = CGSize(
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        ),
        on webView: WKWebView,
        startMs: Int64
    ) async -> CGRect {
        let fullRect = fullViewportRect(size: viewportSize)
        guard let raw = await queryWidgetRectInCanvas(widgetId: widgetId, on: webView, startMs: startMs) else {
            return fullRect
        }
        return Self.clampedWidgetCropRect(
            from: raw,
            viewportWidth: viewportSize.width,
            viewportHeight: viewportSize.height,
            padding: AppConstants.offscreenWidgetCropPaddingPx
        ) ?? fullRect
    }

    /// 返回按目标尺寸构造的完整逻辑视口矩形。
    func fullViewportRect(
        size: CGSize = CGSize(
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        )
    ) -> CGRect {
        CGRect(origin: .zero, size: size)
    }

    /// 为原始组件边界矩形四周增加留白并严格夹紧到离屏视口范围内，尺寸坍塌时返回空值。
    public nonisolated static func clampedWidgetCropRect(
        from rawRect: CGRect,
        viewportWidth: CGFloat,
        viewportHeight: CGFloat,
        padding: CGFloat
    ) -> CGRect? {
        guard rawRect.origin.x.isFinite, rawRect.origin.y.isFinite,
              rawRect.size.width.isFinite, rawRect.size.height.isFinite,
              rawRect.size.width >= AppConstants.offscreenMinCropDimensionPx,
              rawRect.size.height >= AppConstants.offscreenMinCropDimensionPx else {
            return nil
        }
        let minX = max(0, rawRect.minX - padding)
        let minY = max(0, rawRect.minY - padding)
        let maxX = min(viewportWidth, rawRect.maxX + padding)
        let maxY = min(viewportHeight, rawRect.maxY + padding)
        let width = maxX - minX
        let height = maxY - minY
        guard width >= AppConstants.offscreenMinCropDimensionPx,
              height >= AppConstants.offscreenMinCropDimensionPx else {
            return nil
        }
        return CGRect(x: minX, y: minY, width: width, height: height)
    }

    /// 按可选目标组件标识过滤离屏 DOM 体检缺陷，保留目标组件自身及与其碰撞的条目。
    public nonisolated static func filterDOMIssues(
        _ issues: [DOMVisualIssue],
        for targetWidgetId: String?
    ) -> [DOMVisualIssue] {
        guard let targetWidgetId else {
            return issues
        }
        return issues.filter { issue in
            issue.widgetId == targetWidgetId
                || (issue.kind == .domOverlap && issue.detail.contains(targetWidgetId))
        }
    }

    /// 通过受超时守卫的异步参数化脚本安全查询单个目标组件的边界矩形 JSON。
    private func queryWidgetBoundingRectJSON(
        widgetId: String,
        on webView: WKWebView,
        startMs: Int64
    ) async -> String? {
        guard let timeoutMs = remainingStepTimeoutMs(
            maxStepMs: AppConstants.offscreenScriptTimeoutMs,
            startMs: startMs
        ) else {
            return nil
        }
        let arguments: [String: Any] = [AppConstants.offscreenArgWidgetId: widgetId]
        return await runWithTimeout(timeoutMs: timeoutMs, fallback: nil) { [weak self] finish in
            webView.callAsyncJavaScript(
                AppConstants.offscreenWidgetRectScript,
                arguments: arguments,
                in: nil,
                in: .page
            ) { result in
                let outcome = Self.extractOptionalStringOutcome(result)
                Task { @MainActor [weak self] in
                    if let reason = outcome.errorReason {
                        self?.logger.warning("Offscreen widget rect query failed: \(reason, privacy: .public)")
                    }
                    finish(outcome.text)
                }
            }
        }
    }

    /// 从异步脚本结果中安全提取可选字符串值与可选失败原因文本。
    private nonisolated static func extractOptionalStringOutcome(
        _ result: Result<Any, any Error>
    ) -> (text: String?, errorReason: String?) {
        switch result {
        case let .success(value):
            (value as? String, nil)
        case let .failure(error):
            (nil, error.localizedDescription)
        }
    }
}

/// 映射离屏 DOM 查询返回的小组件视口边界矩形结构。
private struct DOMBoundingBox: Decodable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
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
